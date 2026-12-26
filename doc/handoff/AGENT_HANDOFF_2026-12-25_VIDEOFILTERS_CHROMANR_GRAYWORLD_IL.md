# 视频滤镜扩展：chromanr / grayworld / il（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `chromanr`（`libavfilter/vf_chromanr.c`）、`grayworld`（`libavfilter/vf_grayworld.c`）与 `il`（`libavfilter/vf_il.c`）3 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 60 增至 63。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra14.mbt` | `chromanr`（按窗口/步长与 Y/U/V 距离阈值平均色度的色度去噪，Manhattan/Euclidean、`threy`/`threu`/`threv` 额外阈值与按位深倍数截断阈值）、`grayworld`（`gbrpf32le`/`gbrapf32le` 的 RGB→Lab→去平均 a/b→RGB 灰度世界校正并复制 alpha）、`il`（luma/chroma/alpha 的 none/interleave/deinterleave 模式与 swap 行重排）。 |
| `restricted/media/video_filters_extra14_wbtest.mbt` | 4 项白盒测试、8 组 chromanr + 2 组 grayworld + 11 组 il 参考向量逐字节比对（覆盖 yuv420p/yuvj420p/yuv444p10le/yuva420p/gbrpf32le/gbrapf32le/yuva420p/gbrp/gray/rgb24/rgba），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoChromaNROptions`/`VideoIlOptions`、`ChromaNR`/`GrayWorld`/`Il` 三个 `VideoTransform` 变体，以及解析器、像素分发和像素滤镜链检测接线。无需新增格式解析或跨帧状态。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 63 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 797 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra14.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **748/748 通过**；wasm target 通过 `-f "*chromanr*"`、`-f "*grayworld*"`、`-f "*il matches*"` 共覆盖新增 4 项测试（2/2、2/2、1/1），拒绝路径 `-f "*reject*"` 为 99/99 通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra14-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（chromanr yuv420p、chromanr yuv444p10le、grayworld gbrpf32le、il yuv420p deinterleave、il gbrp）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra14-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1118 files)**；`restricted/source-files.txt` 797 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra14_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **chromanr**：只接受非浮点、非大端的平面 YUV/YUVA 布局（`vf_chromanr.c` 表：8-bit yuvj 无 alpha 411/420/422/440/444；普通 8/10/12/14/16-bit 的 alpha/采样组合按上游表筛选，拒绝 `yuv410p`、RGB、gray 与 `gbrpf32le`）。阈值统一按 `thres * (1 << (depth - 8))` 截断为整数；`threy`/`threu`/`threv` 任一小于 200 时启用额外分支，要求 Y/U/V 差值同时严格小于对应阈值；Manhattan 模式比较 `dy + du + dv < thres`，Euclidean 模式对整数平方和开方后与 `thres` 比较；Y 采样位置为窗口内第 `yy * chroma_h` 行、`xx * chroma_w` 列；只更新 U/V，均值用 `(sum + (count >> 1)) / count` 整数舍入。
2. **grayworld**：仅支持 `gbrpf32le`/`gbrapf32le`，不接受任何选项；RGB→LMS→Lab 的 `logf` 对非正值回退为 `-1024`，减去平均 `a`/`b` 后用 `expf` 回转 RGB，alpha 平面保持不变；常量与运算保持单精度以逐字节匹配 9.0.2。
3. **il**：接受所有非 paletted 的受限布局（`Indexed` 拒绝），选项支持长名 `luma_mode`/`chroma_mode`/`alpha_mode`、`luma_swap`/`chroma_swap`/`alpha_swap` 与短别名 `l`/`c`/`a`、`ls`/`cs`/`as`，默认全为 `none` 且不交换。重排按 `height >> 1` 配对，奇数高度最后一行不参与重排（受限输出初始化为 0）；色度循环为 `1..<chroma_limit`（有 alpha 时排除最后一平面），alpha 平面高度用 `frame.height`；打包带 alpha 格式只有一个平面，上游会先跑 luma 再跑 alpha（后一次覆盖前者），本实现保持相同顺序。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补单输入视频滤镜，候选包括 `premultiply_dynamic`（需确认 rawvideo color_range/alpha_mode 语义）、`dedot`（多帧延迟）、`deflicker`/`denoise`（时间窗口）、`shuffleframes`（时间）或 `bitplanenoise`/`signalstats`（元数据输出）；继续避开 GPL 滤镜与多输入滤镜。
