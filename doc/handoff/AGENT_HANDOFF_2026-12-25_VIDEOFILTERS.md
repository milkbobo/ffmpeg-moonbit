# 视频滤镜扩展：pad / rotate / median / fade（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 LGPL-2.1-or-later 源文件移植 4 个常用视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra.mbt` | `pad`（`vf_pad.c`，表达式尺寸/位置、居中回退、色度对齐、FFmpeg `drawutils.c`/`colorspace.c` 调色与 RGB→YUV 矩阵）与 `rotate`（`vf_rotate.c`，角度/尺寸表达式、`rotw`/`roth`、整数 sin/cos、bilinear/nearest、填充色；8–16-bit 平面 YUV/RGB 与 8-bit packed RGB/gray）。 |
| `restricted/media/video_filters_extra2.mbt` | `median`（`vf_median.c` + `median_template.c`，radius/radiusV/percentile/planes、FFmpeg 的逐平面半径裁剪与粗/细直方图滚动，8–16-bit 平面 YUV/RGB 与 packed gray）与 `fade`（`vf_fade.c`，按帧/按时间淡入淡出、alpha-only、填充色、studio black level 与 Y4M 帧率时基换算）。 |
| `restricted/media/video_filters_extra_wbtest.mbt` | 8 项白盒测试，使用 FFmpeg 9.0.2 参考输出逐字节比对：`pad`（yuv420p 红色/白色表达式 + rgb24）、`rotate`（yuv420p rotw/roth、90° 简单旋转、nearest/none、rgb24、yuv444p10le）、`median`（yuv420p 默认与 radiusV/percentile、gbrp planes 掩码、yuv444p10le）、`fade`（5 帧 Y4M 淡入/淡出/按时间淡入、rgb24 淡入白色、yuva420p alpha-only、yuv444p10le）、选项解析与拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoTransform` 变体与选项结构、解析器、像素信息 `full_range` 字段、滤镜状态（帧序号/时间/帧率、fade 状态数组）与分发接线。 |
| 文档/清单 | `README` 相关滤镜文档（`restricted/browser/README.md`）、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 24 个视频滤镜；`restricted/source-files.txt` 新增 3 个文件；`scripts/check_port_notices.py` 为两个生产文件登记来源、版权与 `LGPL-2.1-or-later` 检查。 |

## 验证记录

- 新测试（wasm-gc 与 wasm 两个 target）：8/8 通过（其中 FFmpeg 参考向量 6 项、解析拒绝 1 项、fade 白/alpha 1 项）。
- 原有视频相关测试：`moon test --target wasm-gc restricted/media -f "*video*"` → 59/59 通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc restricted/media` → **705/705 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra-filter-cli restricted/cmd/restricted` → exit 0。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra-filter-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1106 files)**。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra_ref/gen.py` 生成（不提交），覆盖 yuv420p、rgb24、gbrp、yuv444p10le 和 Y4M 多帧。

## 已知边界与后续

1. **fade 非黑色在 YUV 输入上的色彩路径**：FFmpeg 滤镜图在非黑色 fade 时会把 YUV 自动转换为 RGB 再回写；受限入口直接在输入像素格式上向目标 YUV 颜色插值，与 FFmpeg CLI 的自动插入转换可能不同；黑色/alpha/按 RGB 输入的路径已与 FFmpeg 对拍。
2. **pad 与奇数/未对齐尺寸**：按 FFmpeg 的 `ff_draw_round_to_sub` 向下对齐到色度子采样；常规偶数对齐样本已对拍，奇数尺寸输入未单独建样本。
3. **rotate 的表达式**：支持 angle 表达式、数值 `out_w`/`out_h` 及 `rotw(EXPR)`/`roth(EXPR)`；`__builtin` 之外的其它 FFmpeg 自定义函数未提供。
4. **median 性能**：按上游单线程直方图逻辑移植，正确性优先；大分辨率/16-bit 高 radius 使用较大临时数组，可后续优化内存复用。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补充 `gblur`、`eq`（注意 `vf_eq.c`/`vf_boxblur.c` 为 GPL，需避开或另核许可）及多输入 `overlay`/`blend` 等常用工具，同时保持真实样本与许可声明同步。
