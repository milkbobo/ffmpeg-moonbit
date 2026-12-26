# 视频滤镜扩展：shear / maskfun / epx（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `shear`（`libavfilter/vf_shear.c`）、`maskfun`（`libavfilter/vf_maskfun.c`）与 `epx`（`libavfilter/vf_epx.c`）3 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 63 增至 66。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra15.mbt` | `shear`（水平/垂直错切、nearest/bilinear、背景色填充）、`maskfun`（低/高阈值二值化、选定平面求和整帧填充）、`epx`（8-bit 打包 RGBA/BGRA/ARGB/ABGR 的 EPX 2×/3× 放大）。 |
| `restricted/media/video_filters_extra15_wbtest.mbt` | 4 项白盒测试、7 组 shear + 7 组 maskfun + 3 组 epx 参考向量逐字节比对（覆盖 yuv420p/gbrp/gray/yuv444p10le/yuva420p/rgba/bgra，含 epx 输出尺寸检查），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoShearOptions`/`VideoMaskFunOptions`/`VideoEpxOptions`、`Shear`/`MaskFun`/`Epx` 三个 `VideoTransform` 变体，以及解析器、像素分发和像素滤镜链检测接线。无需新增格式解析或跨帧状态。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 66 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 799 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra15.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **752/752 通过**；wasm target 通过 `-f "*shear*"`、`-f "*maskfun*"`、`-f "*epx*"` 共覆盖新增 4 项测试（每次均 2/2，含共享拒绝路径测试），均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra15-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（shear yuv420p bilinear、shear gbrp、maskfun yuv420p planes=1、maskfun yuv444p10le、epx rgba n=3）输出均与参考逐字节一致，epx 输出尺寸为 12×9。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra15-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1119 files)**；`restricted/source-files.txt` 799 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra15_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **shear**：接受 `vf_shear.c` 的非浮点、非大端 8–16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray 格式；除了共享格式表外还保留 10-bit 4:4:0 无 alpha（`vf_shear.c` 的 YUV440P10）分支。填色复用 `ff_draw_color` 的 SMPTE 170M 矩阵与 MPEG/JPEG 范围规则；参考 9.0.2 对 gray 使用全范围 luma（white=255、red=76），本实现按此处理。`fillcolor=none` 关闭填充，未写入区域在受限实现中保持 0（上游为未初始化缓冲）；`c` 为 `fillcolor` 别名；`shx`/`shy` 范围为 [-2, 2]，`interp` 为 nearest/bilinear（默认 1），双线性输出用 `lrintf` 语义取整并裁剪到位深范围。
2. **maskfun**：先按输入像素对 `planes` 选定平面求和（`sum >= sum_opt * 选定像素总数` 时触发，逐行提前返回）；触发时整帧所有平面填充 `fill`（按位深上限截断，默认 fill=0）。不触发时只处理选定平面：`value <= low` 置 0、`value > high` 置位深最大值、否则保持原值；未选平面原样复制。`planes=0` 不触发且整帧不变；`sum=0` 且存在选定平面时触发填充；`low`/`high`/`fill`/`sum` 范围为 0–65535，直接作用于原始样本值而不按位深缩放。
3. **epx**：仅接受 8-bit 打包且带 alpha 槽的 `rgba`/`bgra`/`argb`/`abgr`（`Packed(4)` 与 `RgbModel` + `alpha`，拒绝 `rgb0`/`bgr0` 等无 alpha 打包格式及非 4 字节格式）；`n` 为 2 或 3（默认 3），输出宽高为输入的 n 倍；比较按 32-bit 像素 token 进行，因此四种字节序配置输出字节一致。该滤镜会改变输出尺寸，可经 `filterVideoFrame` 的 `info` 读取新宽高，Y4M 入口不接受打包 RGBA 像素格式。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补有状态但无延迟的视频滤镜，如 `backgroundkey`（首帧背景 + scene-change 阈值）、`lagfun`（逐帧衰减状态）；或补 `neighbor` 的 `erosion`/`dilation`/`deflate`/`inflate` 四个邻域形态学滤镜；需要多帧缓冲/重排的 `dedot`、`shuffleframes` 可留待后续扩展流式状态模型。
