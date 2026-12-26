# 视频滤镜扩展：dctdnoiz（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_dctdnoiz.c` 移植 `dctdnoiz`（LGPL-2.1-or-later）到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 93 增至 94。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra23.mbt` | `dctdnoiz` 实现：`rgb24`/`bgr24`/`gbrp` 8-bit 输入；8 点/16 点 FDCT/IDCT 1D 变换与二维块滤波，`sigma` 模式按 `th = sigma * 3`（float）清零小系数，`expr` 模式按表达式 `c`（系数绝对值）缩放系数；颜色去相关/相关矩阵（`DCT3X3_*` 常量），`n` 3/4 选择 8/16 块，`overlap` 默认 `bsize-1`、`pr_width`/`pr_height` 按 `step` 取整并保留边缘原像素，重叠块按计数倒数加权平均。 |
| `restricted/media/video_filters_extra23_wbtest.mbt` | 2 项白盒测试：7 组 FFmpeg 9.0.2 参考向量（`gbrp` 默认/sigma=2/expr=0.5/overlap=3 20x20/n=4 overlap=0 32x32、`rgb24` sigma=1、`bgr24` sigma=1）与解析/格式/`overlap` 越界/`expr` 解析失败拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoDctDnoizOptions` 与 `DctDnoiz` `VideoTransform` 变体，解析器 `extract_parse_dctdnoiz`（`sigma`/`s`、`overlap`、`expr`/`e`、`n`，位置参数顺序 sigma/overlap/expr/n），像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 94 个视频滤镜并补充 `dctdnoiz` 语法与行为说明；`restricted/source-files.txt` 新增 2 个文件（813→815 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra23.mbt` 的上游路径与 LGPL/版权声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra23-test restricted/media -f "*dctdnoiz matches*"`、`-f "*dctdnoiz rejects*"` 各 1/1 通过（共 2/2 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra23-full restricted/media` → **784/784 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra23-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（dctdnoiz 默认 gbrp 16x16、`sigma=2` gbrp 16x16、`sigma=1` rgb24 16x16、`sigma=1` bgr24 16x16、`expr=0.5` gbrp 16x16）输出均与 FFmpeg 9.0.2 参考逐字节一致（各 768 字节）。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra23-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1127 files)**；`restricted/source-files.txt` 815 项且排序校验通过；`moon check` 无 `video_filters_extra23` 相关诊断（仓库既有 `scratch/ffv1_cmp/drv/cmp3.mbt` 22 个错误保持不变）。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra23_ref/gen.py` 与 `make_test.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **格式与尺寸**：仅支持 `rgb24`、`bgr24`、`gbrp` 8-bit（与上游 `pix_fmts` 一致）；`overlap` 必须在 `-1..bsize-1`（`-1` 取默认 `bsize-1`），否则拒绝；`pr_height / ((bsize-1)*2) == 0` 的尺寸按上游返回错误（因此 n=3 需要高度 ≥14，n=4 需要高度 ≥30）。未处理边缘区域（右侧 `hpad`/底部 `vpad`）按上游保留输入像素。
2. **线程与数值**：按 `-filter_threads 1` 的单 slice 语义实现（与参考生成一致）；FDCT/IDCT 使用单精度 float 与上游同一运算顺序和常量，颜色去相关/相关矩阵使用同一 `DCT3X3_*` 常量与运算顺序。
3. **表达式模式**：`expr`/`e` 以 FFmpeg 表达式变量 `c`（`fabsf` 后的 float 系数）求值，结果按 C 的 `*b *= double` 语义转回 float；支持常量、变量与现有表达式求值器的函数。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `pseudocolor`（表达式 + 预设曲线，静态）、`fftdnoiz`（默认静态路径），或评估 `vf_colorspace`/`minterpolate` 等较大滤镜；继续避开 GPL 滤镜（`histeq`、`eq`、`boxblur`、`hqdn3d`、`smartblur`、`sab`、`colormatrix`、`delogo`、`perspective`、`mcdeint`、`tinterlace` 等）与多输入 framesync/需要 EOF flush 的时序滤镜。
