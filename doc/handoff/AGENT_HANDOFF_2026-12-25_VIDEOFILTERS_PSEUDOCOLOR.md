# 视频滤镜扩展：pseudocolor（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_pseudocolor.c` 移植 `pseudocolor`（LGPL-2.1-or-later）到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 94 增至 95。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra24.mbt` | `pseudocolor` 实现：按上游 `pix_fmts` 校验 8–16-bit 平面 YUV/YUVA（仅 420/422/444，含 alpha 的位深/子采样限制，拒绝 `yuvj`）、GBR/GBRA 与 packed gray；非预设模式下解析 4 个分量表达式（变量 `w`/`h`/`val`/`ymin`/`umin`/`vmin`/`amin`/`ymax`/`umax`/`vmax`/`amax`，默认 `val` 直填 LUT，NaN 拒绝），预设模式下按 21 个命名预设（14 条多项式曲线 + `limit`/`solarfun`/`coolfun*`/`heatfun*`/`fieryfun*`/`helixfun*` 包装、8 组范围表、4 组填充表）填充 LUT，保留 `av_rescale_rnd(..., AV_ROUND_UP)` 区间端点与 `poly_eval` 幂次顺序，完成 BT.709 RGB↔YUV 转换（曲线 `yuv` 标志与输入 `rgb` 标志组合）；按 `index` 平面与 4:2:0/4:2:2 子采样映射（`_11`/`_10`/`_11d`/`_10d` 等价坐标）对每个平面执行 `PCLIP`（`v` 截断到 int、`0..max` 检查、float 线性插值后截断写回），支持 8-bit 与 16-bit 小端读写。 |
| `restricted/media/video_filters_extra24_wbtest.mbt` | 2 项白盒测试：14 组 FFmpeg 9.0.2 参考向量（yuv420 默认/magma/range1/solar/cool/index1、yuv422 magma、yuva444 heat、gbrp magma/cool/range2、gray8 表达式+opacity、yuv444p10le magma、yuv420p16le nominal）与解析/格式/`index` 越界/表达式解析失败拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoPseudoColorOptions` 与 `PseudoColor` `VideoTransform` 变体，解析器 `extract_parse_pseudocolor`（`c0`–`c3`、`index`/`i`、`preset`/`p` 含全部预设名、`opacity`，以及位置参数顺序），像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 95 个视频滤镜并补充 `pseudocolor` 语法与行为说明；`restricted/source-files.txt` 新增 2 个文件（815→817 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra24.mbt` 的上游路径与 LGPL/版权声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra24-test restricted/media -f "*pseudocolor matches*"`、`-f "*pseudocolor rejects*"` 各 1/1 通过（共 2/2 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra24-full restricted/media` → **786/786 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra24-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（pseudocolor yuv420p 默认 36 字节、yuv420p preset=magma 36 字节、gbrp preset=cool 72 字节、gray8 `c0=255-val:opacity=0.5` 24 字节、yuv444p10le preset=magma 72 字节）输出均与 FFmpeg 9.0.2 参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra24-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1128 files)**；`restricted/source-files.txt` 817 项且排序校验通过；`moon check` 无 `video_filters_extra24` 相关诊断（仓库既有 `scratch/ffv1_cmp/drv/cmp3.mbt` 22 个错误保持不变）。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra24_ref/gen.py`、`extract.py` 与 `make_test.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **格式表**：严格按上游 `vf_pseudocolor.c` 的 `pix_fmts` 校验：8/9/10/12/14/16-bit 平面 YUV（仅 4:2:0/4:2:2/4:4:4，拒绝 `yuvj`、大端与 float）与 GBR/GBRA（alpha 9-bit 不可用，YUV alpha 在 12-bit 仅 4:2:2/4:4:4、14-bit 无 alpha）、packed gray 8–16-bit；packed RGB 拒绝。
2. **LUT 范围**：非预设表达式对每个实际使用的平面计算 `0..max` 的 LUT（上游固定计算 65536 项）；`val` 默认表达式直接填表。预设按 `max+1` 与 `av_rescale_rnd(..., AV_ROUND_UP)` 计算每段起点/终点，未覆盖项保持 0。
3. **子采样映射**：按上游 4:2:0/4:2:2 的 `pseudocolor_filter_11`/`_10`/`_11d`/`_10d` 坐标规则从 `index` 平面取值（8-bit 与 16-bit 版本逻辑一致），`index` 越界在运行期拒绝。
4. **表达式**：使用现有受限表达式求值器，变量顺序与上游一致，解析/求值错误与 NaN 拒绝；表达式中的逗号/冒号需遵循现有过滤器链拆分规则（与其它表达式滤镜一致）。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续评估 `fftfilt`/`fftdnoiz`（已有 `AvTxFloat` RDFT 基础，静态默认路径）或 `vf_colorspace`，以及需要延迟/EOF flush 模型扩展的时序滤镜；继续避开 GPL 滤镜与多输入 framesync 滤镜。
