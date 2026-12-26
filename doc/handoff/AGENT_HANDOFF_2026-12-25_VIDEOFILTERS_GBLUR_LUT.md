# 视频滤镜扩展：gblur / lut / lutrgb / lutyuv（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `gblur`（BSD 风格许可，保留完整上游 BSD 声明）与 `lut`/`lutrgb`/`lutyuv`（LGPL-2.1-or-later）到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra3.mbt` | `gblur`（`vf_gblur.c`/`gblur.h`/`vf_gblur_init.h`：递归高斯 IIR，单精度系数与运算、水平/垂直递归、边界缩放、`postscale * postscaleV` 裁剪与 `lrintf` 取整；`sigma` 0–1024、`steps` 1–6、`planes` 掩码、`sigmaV`，支持 8–16-bit 平面 YUV/YUVA（含 8-bit `yuvj`）、平面 GBR/GBRA 8–16-bit 与 packed gray 8–16-bit；`sigma=0` 经 `isnormal` 回退为恒等）与 `lut`/`lutrgb`/`lutyuv`（`vf_lut.c`：每分量 65536 项 LUT，表达式变量 `w`/`h`/`val`/`maxval`/`minval`/`negval`/`clipval`，函数 `clip`/`gammaval`/`gammaval709`，按格式计算 studio/全范围并逐项裁剪；位置参数仅 `c0`–`c3`，命名参数别名 `y/u/v/r/g/b/a`，命名后拒绝后续位置参数，与 FFmpeg `ff_filter_opt_parse` 一致；支持平面 YUV/YUVA 8–16-bit、平面 GBR/GBRA、packed RGB/RGBA 8/16-bit 与 gray 8–16-bit）。 |
| `restricted/media/video_filters_extra3_wbtest.mbt` | 2 项白盒测试：16 组 FFmpeg 9.0.2（`-cpuflags 0`）参考输出逐字节比对（gblur yuv420p、planes/sigmaV、gbrp、gray8、gray16le、yuv444p10le、sigma=0 恒等；lutrgb rgb24/gamma/rgba/rgb48le、lut gbrp/gray8/gray16le、lutyuv yuv420p/yuv420p10le/yuvj420p）及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoGBlurOptions`/`VideoLutOptions`，`VideoTransform` 增加 `GBlur`/`Lut`/`LutRgb`/`LutYuv` 变体，解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 28 个视频滤镜并说明新滤镜选项/格式范围；`restricted/source-files.txt` 新增 2 个文件（共 775 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra3.mbt` 的上游路径、版权、BSD 声明与 LGPL-2.1-or-later 检查。 |

## 验证记录

- 新增测试：`moon test --target wasm-gc --target-dir _build/extra3-test restricted/media -f "*gblur*"`、`-f "*lut matches*"`、`-f "*gblur and lut reject*"` 均通过；wasm target 的 FFmpeg 参考向量 6/6 通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra3-full restricted/media` → **708/708 通过**。
- 新测试（wasm target）：`moon test --target wasm --target-dir _build/extra3-test-wasm restricted/media -f "*FFmpeg 9.0.2 references*"` → 6/6 通过；`-f "*gblur*"` 2/2、`-f "*lut matches*"` 1/1 通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra3-cli restricted/cmd/restricted` → exit 0；CLI 冒烟 `y4m-filter ... "gblur=sigma=1:steps=2,lutyuv=y=negval"` exit 0。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra3-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1107 files)**；`restricted/source-files.txt` 775 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra3_ref/gen.py` 生成（不提交），gblur 使用 `-cpuflags 0` 走 C 路径，覆盖 yuv420p、gbrp、gray8、gray16le、yuv444p10le、rgb24、rgba、rgb48le、yuv420p10le、yuvj420p。

## 已知边界与后续

1. **gblur 浮点格式未接入**：上游还支持 `GBRPF32`/`GBRAPF32`/`GRAYF32`，本移植仅覆盖整数格式（8–16-bit）；现有布局缺少 `gbrapf32`/`grayf32`。
2. **gblur 精度**：系数计算按 C 的 float/double 混合规则（`sigma*sigma` 为 float，`lambda` 及 `pow`/`sqrt` 为 double，存储回 float），递归运算为 float32；参考向量以 `-cpuflags 0` 的 C 路径生成，与 x86 SIMD 实现可能有末位差异。
3. **lut 表达式求值次数**：按上游对每个分量计算完整 65536 项 LUT（8-bit 格式也完整求值，以保持 NaN 错误行为一致）；每帧重建 LUT，未缓存跨帧结果。
4. **lut 格式范围**：严格按上游 `YUV_FORMATS`/`RGB_FORMATS`/`GRAY_FORMATS` 列表（含仅 `*le` 深度格式，`lutrgb` 不支持 `RGB0`/`BGR48` 等，`lut` 不支持 `gbrap9`/`gbrap14`），未列出的格式直接报错。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补充 `curves`、`overlay`/`blend` 等常用滤镜或 `eq` 等价实现（注意 `vf_eq.c`/`vf_boxblur.c` 为 GPL，需避开或另核许可），同时保持真实样本与许可声明同步。
