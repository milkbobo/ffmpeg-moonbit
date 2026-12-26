# 视频滤镜扩展：huesaturation / colortemperature / selectivecolor（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `huesaturation`（`vf_huesaturation.c`）、`colortemperature`（`vf_colortemperature.c`）和 `selectivecolor`（`vf_selectivecolor.c`）3 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra5.mbt` | `huesaturation`（FP32 4×4 identity/colorscale/saturation/x-y-z rotate/shear 矩阵、`lightness` 剪切路径、`colors` 标志与 `strength` 分段/全像素路径、`get_triplet` int64 16.16 运算、8/16-bit `lerpi` 与 packed RGB 支持）、`colortemperature`（Kelvin→RGB `logf`/`powf` 增益、`mix`/`pl` 与 8/16-bit packed/planar RGB 处理）、`selectivecolor`（9 个颜色范围 × CMYK 调整、absolute/relative、RGB/CMY/白/中性/黑范围 scale、`comp_adjust` 单精度 + `lrintf`、8/16-bit packed RGB；拒绝 `psfile` 文件选项）。 |
| `restricted/media/video_filters_extra5_wbtest.mbt` | 2 项白盒测试、9 组 FFmpeg 9.0.2（`-cpuflags 0`）参考向量逐字节比对：`huesaturation`（rgb24 lightness/colors/strength 变体 3 组、rgb48le 1 组）、`colortemperature`（rgb24、rgb48le、gbrp 各 1 组）、`selectivecolor`（12×1 特殊颜色 rgb24 absolute 与 rgb48le relative 各 1 组），以及解析/格式拒绝路径和默认恒等。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoHueSaturationOptions`/`VideoColorTemperatureOptions`/`VideoSelectiveColorOptions`、`VideoTransform` 三个变体、解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 35 个视频滤镜并说明新滤镜选项/格式范围；`restricted/source-files.txt` 新增 2 个文件（共 779 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra5.mbt` 的上游路径、版权与 LGPL-2.1-or-later 检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：`*huesaturation, colortemperature and selectivecolor*` 两项测试均通过（每个 target 2/2）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra5-full restricted/media` → **713/713 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra5-cli restricted/cmd/restricted` → exit 0；冒烟 `filter-video-frame rgb24 12 1 ... "colortemperature=...,huesaturation=...,selectivecolor=..."` exit 0。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra5-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1109 files)**；`restricted/source-files.txt` 779 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra5_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **huesaturation 与 FFmpeg 9.0.2 的已知源码差异**：本移植按 FFmpeg n9.0.3（`D:/project/FFmpeg`）源码，`transform_point()` 已无旧版的 `x = y;` 行；参考二进制 FFmpeg 9.0.2 仍含该行，因此 `lightness=1` 且 `rw != gw` 的输出会与该二进制不同。对拍向量在 `lightness=1` 时使用 `rw == gw`（或使用 `lightness=0`）以同时匹配两者；核心矩阵逻辑已按 n9.0.3 的 Python 逐操作 f32 模拟核对。
2. **RGB 格式范围**：`huesaturation` 与 `selectivecolor` 按上游仅支持 packed RGB/RGBA/0RGB/RGB0/BGR 8/16-bit（不包含平面格式，拒绝大端）；`colortemperature` 复用共享 RGB 格式集（packed 与平面 GBR/GBRA 整数 8–16-bit），未支持上游的 `GBRPF32`/`GBRAPF32` 浮点格式（受限布局也缺少 `gbrapf32`）。
3. **selectivecolor 文件选项**：`psfile` 需要本地文件读写，受限构建出现即报错；其余颜色范围、CMYK 字符串与 absolute/relative 均已实现。
4. **选项解析**：`huesaturation` 的 `colors` 支持 `r/y/g/c/b/m/a`（及 `all`/数值）以及 `+`/`-` 组合；`colortemperature` 支持 `pl` 别名；`selectivecolor` 支持 `correction_method=absolute|relative` 并校验活动范围调整值在 [-1,1]。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `colorcorrect`（含 analyze 模式）、`gradfun`、`deband`、`exposure`（需浮点/GBRPF32 布局）或 `geq`（表达式逐像素滤镜），继续避开 GPL 滤镜（如 `eq`、`histeq`、`smartblur`、`vf_boxblur.c`、`vf_hqdn3d.c`）与需要多输入的滤镜（`overlay`/`blend`）。
