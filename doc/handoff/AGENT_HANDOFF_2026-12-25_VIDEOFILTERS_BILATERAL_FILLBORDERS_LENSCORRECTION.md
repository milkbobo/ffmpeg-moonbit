# 视频滤镜扩展：bilateral / fillborders / lenscorrection（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `bilateral`（`libavfilter/vf_bilateral.c`，MIT）、`fillborders`（`libavfilter/vf_fillborders.c`，LGPL-2.1-or-later）与 `lenscorrection`（`libavfilter/vf_lenscorrection.c`，LGPL-2.1-or-later）3 个视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 50 增至 53。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra11.mbt` | `bilateral`（float `range_table`、`sigmaS`/`sigmaR`/`planes`、水平/垂直可分离双边权重、`lrintf` 输出、未选平面复制）、`fillborders`（`left`/`right`/`top`/`bottom` 与 `smear`/`mirror`/`fixed`/`reflect`/`wrap`/`fade`/`margins` 七种模式、色度位移与边界校验、CCIR 颜色转换、8–16-bit 平面路径）、`lenscorrection`（`cx`/`cy`/`k1`/`k2`/`i`/`fc`、二次畸变表与 nearest/bilinear 采样、BT.709 颜色转换、平面 GBR/GBRA 颜色映射）。 |
| `restricted/media/video_filters_extra11_wbtest.mbt` | 4 项白盒测试、8 组 bilateral + 13 组 fillborders + 12 组 lenscorrection 参考向量逐字节比对（覆盖 yuv420p/yuv444p10le/yuva420p/gbrp/gbrap/gray，固定/渐变/自定义颜色与位置参数），以及解析/格式/尺寸拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoBilateralOptions`/`VideoFillBordersOptions`/`VideoLensCorrectionOptions`、三个 `VideoTransform` 变体，以及解析器、像素分发和像素滤镜链检测接线。无需新增格式解析或跨帧状态。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 53 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 791 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra11.mbt` 的上游路径、版权、MIT 与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **736/736 通过**；wasm target 通过 `-f "*bilateral*"`、`-f "*fillborders*"`、`-f "*lenscorrection*"` 共覆盖新增 4 项测试，均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra11-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（bilateral yuv420p、fillborders margins yuv420p、fillborders fixed gbrp、lenscorrection bilinear+fill yuv420p、lenscorrection gray bilinear）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra11-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1115 files)**；`restricted/source-files.txt` 791 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra11_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **fillborders margins 的 9.0.2 行为**：参考二进制 9.0.2 的 `margins_borders8/16` 在顶部/底部边界使用固定的 8 元素拷贝（`width - 8` 偏移、8/16 字节长度），而 D:/project/FFmpeg n9.0.3 源码已改为 `tail_width = FFMIN(width, 8)`。本移植按参考向量保留 9.0.2 行为（窄色度平面时会产生跨行/跨平面尾部复制），因此 `fb_margins_yuv420` 与 9.0.2 逐字节一致；若后续只对照 n9.0.3，需要按 `tail_width` 调整此段。
2. **bilateral**：按上游使用 float `expf`/`sqrtf` 与 65536 项 `range_table`；仅接受非浮点、非大端的 8/9/10/12/14/16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray（12-bit alpha 不允许，与 vf_bilateral.c 一致），未选平面原样复制；`sigmaS`/`sigmaR`/`planes` 范围 0–512、0–1、0–15。
3. **fillborders / lenscorrection**：仅接受非浮点、非大端的 8/9/10/12/14/16-bit 平面格式；`fillborders` 支持 12-bit alpha 但仅 422/444，`lenscorrection` 颜色使用 BT.709 转换，`fillborders` 颜色使用 CCIR 转换；`lenscorrection` 的 bilinear 权重按上游 `du`/`dv` 公式（含 `add` 舍入项）实现。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `premultiply_dynamic`（单输入 inplace alpha 路径）、`dedot`（需扩展多帧延迟模型）、`deflicker`（时间窗口）或先扩展链路输入模型以支持 `threshold`/`lut2` 等多输入滤镜；继续避开 GPL 滤镜与多输入滤镜。
