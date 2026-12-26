# 视频滤镜扩展：curves / colorcontrast / vibrance / colorize（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `curves`（`vf_curves.c`）、`colorcontrast`（`vf_colorcontrast.c`）、`vibrance`（`vf_vibrance.c`）和 `colorize`（`vf_colorize.c`）4 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra4.mbt` | `curves`（点列表解析、全部预设、`all`、`master` 组合、自然三次样条与 PCHIP 插值、`av_strtod` 数值/SI 后缀解析、8/16-bit LUT；拒绝 `psfile`/`plot` 文件选项）、`colorcontrast`（RC/GM/BY 对比度与权重、可选 preserve lightness，8/16-bit 单精度处理）、`vibrance`（intensity、RGB balance、亮度系数、alternate、FFSIGN 语义）、`colorize`（HSL→RGB 单精度计算、double RGB→YUV 常量、U/V 写入与 Y 平面混合；支持 8–16-bit 平面 YUV/YUVA，含 8-bit `yuvj`，alpha 保持不变）。 |
| `restricted/media/video_filters_extra4_wbtest.mbt` | 3 项白盒测试、16 组 FFmpeg 9.0.2（`-cpuflags 0`）参考向量逐字节比对：`curves`（rgb24 预设/自定义/PCHIP、gbrp master 组合、rgb48le all、gbrp10le PCHIP）；`colorcontrast` 与 `vibrance`（rgb24、gbrp、gbrp10le、rgb48le）；`colorize`（yuv420p、yuv444p10le、yuvj420p、yuva420p）；以及解析/格式拒绝路径和 `colorcontrast` 默认恒等。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoCurvesOptions`/`VideoColorContrastOptions`/`VideoVibranceOptions`/`VideoColorizeOptions`、`VideoTransform` 四个变体、解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 32 个视频滤镜并说明新滤镜选项/格式范围；`restricted/source-files.txt` 新增 2 个文件（共 777 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra4.mbt` 的上游路径、版权与 LGPL-2.1-or-later 检查。 |

## 验证记录

- 新增测试（wasm-gc）：`moon test --target wasm-gc --target-dir _build/extra4-test restricted/media -f ...` → 3/3 测试通过。
- 新增测试（wasm target）：上述 3 项测试均 1/1 通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra4-full restricted/media` → **711/711 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra4-cli restricted/cmd/restricted` → exit 0；冒烟 `y4m-filter ... "gblur=sigma=1:steps=2,colorize=hue=120:saturation=0.7:lightness=0.4:mix=0.5"` 与 `filter-video-frame rgb24 8 6 ... "curves=preset=vintage,colorcontrast=...,vibrance=intensity=0.5"` 均 exit 0。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra4-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1108 files)**；`restricted/source-files.txt` 777 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra4_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **curves 文件选项**：`psfile` 与 `plot` 需要本地文件读写，受限构建没有文件访问能力，出现即报错；其余预设、点列表、`all`、`master`、`natural`/`pchip` 均已实现。
2. **curves 点校验时机**：与 FFmpeg 一样按当前像素格式位深的量化 x 轴校验坐标范围与严格递增，因此在像素滤镜内核（格式已知时）报错。
3. **RGB/YUV 格式范围**：`curves`/`colorcontrast`/`vibrance` 共用上游 RGB 格式列表（packed RGB/RGBA/BGR/0RGB/RGB0 8/16-bit 与平面 GBR/GBRA 整数位深，拒绝大端和浮点）；`colorize` 按上游平面 YUV/YUVA 列表（8–16-bit，含 8-bit `yuvj`，拒绝大端与 14-bit alpha 等上游未列组合）。
4. **精度参考**：参考向量以 `-cpuflags 0` 生成，按 C 单/双精度运算顺序逐操作移植；未使用 x86 SIMD 路径。
5. **性能**：`curves` 每帧重建最多 4 张 LUT（16-bit 各 65536 项），未缓存跨帧结果；`colorcontrast`/`vibrance`/`colorize` 逐像素单线程处理。
6. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
7. **下一步建议**：可继续补 `selectivecolor`、`huesaturation`、`colortemperature`、`threshold`、`gradfun`/`deband` 等单输入滤镜，或评估 `overlay`/`blend` 这类需要多输入的滤镜接入方式；继续避开 GPL 滤镜（如 `eq`、`histeq`、`smartblur`、`vf_boxblur.c`、`vf_hqdn3d.c`）。
