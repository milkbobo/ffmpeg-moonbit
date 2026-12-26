# 视频滤镜扩展：greyedge / copy / null（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_colorconstancy.c`、`libavfilter/vf_copy.c` 与 `libavfilter/vf_null.c` 移植 `greyedge`（滤镜名沿用上游 `greyedge`）、`copy` 与 `null` 3 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 90 增至 93。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra22.mbt` | `greyedge` 实现：`gbrp` 8-bit 平面 RGB，按 `difford`（0–2）、`minknorm`（0–20，0 为最大值）与 `sigma` 构造高斯核（保留上游 `filtersize = 2*floor(3*sigma+0.5)+1`、`GINDX = i - (filtersize >> 2)`、`difford>0` 时 `floor(3*sigma+0.5)>0` 拒绝），逐平面执行水平/垂直高斯导数卷积（边界钳制）与 Frobenius 归一化，按 `<255` 阈值累加/取最大值得到各平面照明向量，归一化后以 `src / (white * 1.73205080757)` 与 `(int)(temp + 0.5)` 裁剪输出。 |
| `restricted/media/video_filters_extra22_wbtest.mbt` | 3 项白盒测试：9 组 `greyedge` 参考向量（默认、`difford=0/1/2`、`minknorm=0/1/2/3`、`sigma=0/0.2/0.5/1/1.5`、5x3/6x4）、4 组 `copy`/`null` 帧保持测试（yuv420p/gbrp/链式 `copy,null`/pal8 indexed 直接 `video_transform`）与 1 项解析/格式/运行时参数拒绝测试。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoGreyEdgeOptions`、`GreyEdge`/`CopyFrame`/`NullFrame` 三个 `VideoTransform` 变体；`CopyFrame`/`NullFrame` 作为几何恒等变换处理（`video_transform_one` 直接返回原帧，可保留 pal8 indexed 帧字节）；新增 `extract_parse_greyedge`（difford/minknorm/sigma，位置参数顺序同上）及 `copy`/`null` 无选项校验；像素分发与像素滤镜链检测接入 `GreyEdge`。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 93 个视频滤镜并补充行为/限制说明；`restricted/source-files.txt` 新增 2 个文件（811→813 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra22.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra22-test restricted/media -f "*greyedge matches*"`、`-f "*copy and null preserve*"`、`-f "*greyedge, copy and null reject*"` 各 1/1 通过（共 3/3 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra22-full restricted/media` → **782/782 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra22-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（greyedge 默认 gbrp 6x4 72 字节、`difford=2:minknorm=2:sigma=1` 72 字节、`difford=0:minknorm=1:sigma=0.2` 5x3 45 字节、copy yuv420p 8x6 72 字节、null gbrp 6x4 72 字节）输出均与 FFmpeg 9.0.2 参考/原帧逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra22-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1126 files)**；`restricted/source-files.txt` 813 项且排序校验通过；`moon check` 无 `video_filters_extra22` 相关诊断（仓库既有 `scratch/ffv1_cmp/drv/cmp3.mbt` 22 个错误保持不变）。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra22_ref/gen.py` 与 `make_test.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **`greyedge` 范围与数值细节**：仅接受 `gbrp`（8-bit 平面 RGB，无 alpha、非 float、非大端）。保留上游 `filtersize` 与 `GINDX`（`filtersize >> 2`）偏移、`sigma=0` 时仅 `gauss[0][0]=1` 的特例、`difford>0` 且 `floor(3*sigma+0.5)==0` 的拒绝、单线程（nb_jobs=1）逐平面累积与 `<255` 阈值，高斯核使用 `av_exp`/`av_pow` 与单精度无关的 double 运算。`minknorm=0` 走最大值分支。
2. **`copy` / `null`**：FFmpeg 中为无选项恒等/元数据型滤镜；受限端口作为几何恒等变换直接返回原帧，保留所有布局（含 `pal8` indexed 帧及几何链中的位置），不要求像素格式信息；带选项的 `copy=...`/`null=...` 在解析期拒绝。二者不进入像素滤镜链检测，因此可与几何/像素滤镜任意串联。
3. **状态模型**：本轮三个滤镜均无跨帧状态，未改动 `VideoFrameFilterState`；`greyedge` 无状态、`copy`/`null` 恒等。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续考虑 `dctdnoiz`（8×8/16×16 DCT 去噪，纯静态但 float 运算较繁）、`pseudocolor`（表达式 + 预设曲线，静态）、`fftdnoiz`（默认静态路径），或 `tmix` 以外的时序滤镜需先扩展延迟/EOF flush 模型；继续避开 GPL 滤镜（`histeq`、`eq`、`boxblur`、`hqdn3d`、`smartblur`、`sab`、`colormatrix`、`delogo`、`perspective`、`mcdeint`、`tinterlace` 等）与多输入 framesync（`blend`、`mix`、`threshold`、`masked*`、`morpho` 等）。
