# 视频滤镜扩展：swaprect / shuffleplanes / guided（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `swaprect`（`libavfilter/vf_swaprect.c`）、`shuffleplanes`（`libavfilter/vf_shuffleplanes.c`）与 `guided`（`libavfilter/vf_guided.c`）3 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 53 增至 56。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra12.mbt` | `swaprect`（`w`/`h`/`x1`/`y1`/`x2`/`y2` 表达式、`w`/`h`/`a`/`n`/`t`/`sar`/`dar` 变量、裁剪与逐行交换、平面跳过行为）、`shuffleplanes`（`map0`–`map3` 平面校验与重排/复制）、`guided`（basic/fast 导向滤波、浮点 box blur、`radius`/`eps`/`sub`/`planes`、fast 半径缩放与单输入 `guidance=off`）。 |
| `restricted/media/video_filters_extra12_wbtest.mbt` | 4 项白盒测试、12 组 swaprect + 7 组 shuffleplanes + 11 组 guided 参考向量逐字节比对（覆盖 yuv420p/yuv444p10le/yuva420p/gbrp/gbrap/gray/rgb24），以及解析/格式/尺寸拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoSwapRectOptions`/`VideoShufflePlanesOptions`/`VideoGuidedOptions`、三个 `VideoTransform` 变体，以及解析器、像素分发和像素滤镜链检测接线。无需新增格式解析或跨帧状态。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 56 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 793 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra12.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **740/740 通过**；wasm target 通过 `-f "*swaprect*"`、`-f "*shuffleplanes*"`、`-f "*guided*"` 共覆盖新增 4 项测试，均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra12-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（swaprect yuv420p/gbrp、shuffleplanes yuv420p、guided yuv420p/gbrap）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra12-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1116 files)**；`restricted/source-files.txt` 793 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra12_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **swaprect**：按上游逐帧解析表达式并截断为整数，`n` 使用首帧 0 起计帧索引（与参考 `sr_n_expr` 一致），`t` 使用 Y4M/单帧状态时间；表达式在解析阶段校验。保留上游 `ph==ah && pw==aw` 判定：矩形被边界裁剪导致平面尺寸变化时跳过该平面（`sr_yuv420_clip` 与参考完全一致）。支持除 `pal8` 外的所有受限打包/平面格式（含大端与 16-bit）。
2. **shuffleplanes**：按上游 query_formats 要求四个 `map` 索引都必须小于格式平面数（因此 3 平面格式需显式给出 `map3 < 3`，默认 `shuffleplanes` 在 yuv420p 上会被拒绝），并检查有子采样格式时平面 1/2 映射到平面 1/2；输出平面从源平面复制，源/目标平面尺寸不一致时拒绝。
3. **guided**：仅支持上游 `guidance=off` 单输入路径（`guidance=on` 明确拒绝）；接受与 `bilateral` 相同的非浮点、非大端 8/9/10/12/14/16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray 格式；basic 模式强制 `sub=1`，fast 模式按 `radius >= sub ? radius/sub : 1` 缩放半径并保持给定 `sub` 进行子采样；缓冲索引与输出映射、浮点运算顺序按上游实现，测试向量与 9.0.2 逐字节一致。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `premultiply_dynamic`（单输入 inplace alpha 路径，需确认 rawvideo color_range/alpha_mode 语义）、`dedot`（需扩展多帧延迟模型）、`deflicker`（时间窗口）或先扩展链路输入模型以支持 `threshold`/`lut2` 等多输入滤镜；继续避开 GPL 滤镜与多输入滤镜。
