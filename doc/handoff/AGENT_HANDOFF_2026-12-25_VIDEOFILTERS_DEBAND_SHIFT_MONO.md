# 视频滤镜扩展：deband / chromashift / rgbashift / monochrome（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `deband`（`libavfilter/vf_deband.c`，MIT）、`chromashift` 与 `rgbashift`（`libavfilter/vf_chromashift.c`，LGPL-2.1-or-later）、`monochrome`（`libavfilter/vf_monochrome.c`，LGPL-2.1-or-later）4 个滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 37 增至 41。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra7.mbt` | `deband`（`frand` 伪随机参考偏移、四邻域均值、逐平面 threshold、`range`/`direction`/`blur`/`coupling`、8/16-bit 路径与上游格式表）、`chromashift`（U/V 平面水平/垂直移位、smear/wrap 边缘）、`rgbashift`（平面 G/B/R/A 移位、smear/wrap 边缘，保留上游 alpha-wrap 行索引行为）、`monochrome`（chroma 色彩点 `expf` 滤波、软 envelope、高光混合与 U/V neutral 清零）。 |
| `restricted/media/video_filters_extra7_wbtest.mbt` | 4 项白盒测试、13 组 FFmpeg 9.0.2（`-cpuflags 0 -filter_threads 1`）参考向量逐字节比对：`deband` 4 组（yuv420p blur/noblur、gbrp coupling、gbrp10le 16-bit）、`chromashift`/`rgbashift` 6 组（yuv420p smear、yuv444p10le wrap、yuva420p wrap、gbrp smear/wrap、gbrap wrap alpha）、`monochrome` 3 组（yuv420p、yuv444p10le、yuva420p），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoDebandOptions`/`VideoChromaShiftOptions`/`VideoRgbaShiftOptions`/`VideoMonochromeOptions`、`VideoTransform` 四个变体、解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 41 个视频滤镜并补充选项/格式/行为说明；`restricted/source-files.txt` 新增 2 个文件（共 783 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra7.mbt` 的上游路径、版权、MIT 与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm target 针对 `video_filters_extra7_wbtest.mbt` 运行 **4/4 通过**；wasm-gc 包含在完整套件中通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra7-full restricted/media` → **720/720 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra7-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（deband yuv420p、chromashift yuv420p、rgbashift gbrp、rgbashift gbrap alpha wrap、monochrome yuv420p）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra7-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1111 files)**；`restricted/source-files.txt` 783 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra7_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **deband 许可与格式**：`vf_deband.c` 为 MIT 许可，文件头保留完整 MIT 权限/免责声明；其余三个滤镜为 LGPL-2.1-or-later。`deband` 严格按上游格式表实现：packed gray 8–16-bit、平面 YUV/YUVA 8–16-bit（含 8-bit `yuvj`，其中非 alpha 10-bit YUV 与 alpha 12-bit 等上游未列出的组合被拒绝）、GBRP 8–16-bit 与 GBRAP 仅 8/16-bit；`coupling=1` 仅允许 4:4:4/平面 RGB。`frand` 与参考偏移使用 `av_sinf`/`av_cosf` 与参考二进制 `-cpuflags 0` 对照通过。
2. **chromashift 的 alpha 行为**：上游 `chromashift` 的 `filter_frame()` 只复制 luma 并写入 U/V，未写 alpha 平面；参考二进制中 yuva420p 的 alpha 输出为零。受限移植同样在 YUVA 格式把 alpha 平面清零，以匹配上游与参考向量（不是透明通道保留过滤器）。
3. **rgbashift 的 alpha wrap 行为**：上游 `rgbawrap_slice()` 计算 alpha 行索引时使用 `(x - av) % h` 而不是 `(y - av) % h`；本移植按上游行为复现，并用 `gbrap` wrap alpha 参考向量覆盖。
4. **格式范围**：`chromashift` 按上游列表支持平面 YUV/YUVA 8–16-bit（无 YUVA9，yuvj 不接受 alpha/410）；`rgbashift` 支持 GBRP 8/9/10/12/14/16-bit 与 GBRAP 8/10/12/16-bit；`monochrome` 支持平面 YUV/YUVA 8–16-bit 与 8-bit `yuvj`（alpha 9-bit 仅 444，符合上游表）。均拒绝浮点与大端布局。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `exposure`（上游仅支持 GBRPF32/GBRAPF32，需先补受限 `gbrapf32` 布局并核对浮点路径）、`noise`（LFG 随机序列）、`removegrain`（多模式邻域公式）或 `geq`（表达式逐像素滤镜，复用已有表达式求值器）；继续避开 GPL 滤镜与多输入滤镜。
