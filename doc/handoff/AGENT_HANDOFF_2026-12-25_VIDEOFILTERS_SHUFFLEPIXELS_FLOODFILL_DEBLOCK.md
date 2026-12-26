# 视频滤镜扩展：shufflepixels / floodfill / deblock（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `shufflepixels`（`libavfilter/vf_shufflepixels.c`）、`floodfill`（`libavfilter/vf_floodfill.c`）与 `deblock`（`libavfilter/vf_deblock.c`）3 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 72 增至 75。

同时修正一处既有兼容表差异：`neighbor` 系列的 `video_pixel_neighbor` 之前误用 `allow_alpha_12=false`，与上游 `vf_neighbor.c` 的 YUVA422P12/YUVA444P12 表不符；现已改为允许 4:2:2/4:4:4 的 12-bit alpha，并同步修正 README 描述。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra17.mbt` | `shufflepixels`（定向/模式/块大小与 AVLFG 种子映射，horizontal/vertical/block 的 forward/inverse 置换）、`floodfill`（按 x/y 种子连通区域替换，`s0`–`s3` 为 -1 时读取种子像素，栈式四邻域填充）、`deblock`（weak/strong 水平/垂直块边界滤波、`alpha`/`beta`/`gamma`/`delta` 缩放阈值与 planes 掩码）。 |
| `restricted/media/video_filters_extra17_wbtest.mbt` | 4 项白盒测试：7 组 shufflepixels（yuv444p/gbrp/gbrap/yuv444p10le/gray）、5 组 floodfill（yuv444p/gbrap/gray/yuv444p10le 含种子不匹配路径）、6 组 deblock（yuv420p/gbrp/yuv444p10le/yuva444p 与 weak/strong、block 4/8）参考向量及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoShufflePixelsOptions`/`VideoFloodfillOptions`/`VideoDeblockOptions`、`ShufflePixels`/`Floodfill`/`Deblock` 三个 `VideoTransform` 变体；扩展 `VideoFrameFilterState` 的 `shuffle_maps`（每操作按尺寸缓存种子映射）；补解析器、像素分发和像素滤镜链检测。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 75 个视频滤镜并修正 neighbor 12-bit alpha 说明；`restricted/source-files.txt` 新增 2 个文件（共 803 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra17.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **761/761 通过**；wasm target 通过 `-f "*shufflepixels*"`、`-f "*floodfill*"`、`-f "*deblock*"` 覆盖新增 4 项测试（每次均 2/2，含共享拒绝路径测试），均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra17-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（shufflepixels yuv444p horizontal、shufflepixels gbrp block inverse、floodfill yuv444p pick、floodfill gbrap pick、deblock yuv420p weak）输出均与参考逐字节一致（144/72/72/96/384 字节）。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra17-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1121 files)**；`restricted/source-files.txt` 803 项且排序校验通过；`video_filters_extra17.mbt` 无编译器诊断。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra17_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **shufflepixels**：按 `vf_shufflepixels.c` 表只接受非浮点、非大端的平面 4:4:4 YUV/YUVA（无 `yuvj`）、GBR/GBRA 与 packed gray，排除 12-bit gray、YUV 12-bit alpha、float 与大端；GBRAP 支持 8/10/12/16-bit。`seed=-1`/未指定时受限实现使用确定性回退种子 123457（上游会取随机种子），显式给出种子时与参考逐字节一致。映射按操作索引与尺寸缓存在 `VideoFrameFilterState.shuffle_maps`；horizontal/vertical 的块数为 ceil 除法，block 模式为 floor 网格，未覆盖的剩余像素使用零初始化映射（与上游 `av_calloc` 一致）；方向位 0 为 forward（默认）、1 为 inverse，模式 0/1/2 为 horizontal/vertical/block。
2. **floodfill**：格式表与 shufflepixels 相同。`x`/`y` 范围为 0–65535，种子不在帧内、种子像素不等于 `s0`–`s3` 或源值已全部等于目标值时不改变帧；`s0`–`s3` 为 -1 时从种子像素读取对应平面值；`d0`–`d3` 写入时按样本字节截断（与上游赋值一致）。四邻域使用与上游相同顺序（右、左、下、上）入栈的 LIFO 填充；帧宽或高超过 65536 时拒绝（对应上游 `UINT16_MAX + 1` 检查）。`yuvj444p` 等全范围格式被拒绝。
3. **deblock**：按 `vf_deblock.c` 表接受非浮点、非大端 8–16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray（`yuvj` 8-bit 无 alpha 可用；alpha 支持 8/9/10/12/16-bit，12-bit 仅 4:2:2/4:4:4）。`filter` 默认 strong（1）/weak（0），`block` 范围 4–512（默认 8），`alpha`/`beta`/`gamma`/`delta` 范围 0–1（默认 0.098/0.05/0.05/0.05），阈值按 `trunc(float * ((1 << depth) - 1))` 缩放；水平/垂直滤波顺序、块行循环与边界（顶部块行先做垂直边界、中间块行先水平后垂直、末块行只做垂直）均按上游实现。对紧打包帧在边界列/行缺少 padding 时会跳过超出平面范围的滤波（上游依赖 linesize padding），测试尺寸均为块大小的整数倍。
4. **neighbor 兼容修正**：`neighbor` 系列现允许 YUVA422P12/YUVA444P12 等 12-bit alpha 布局（与上游 `vf_neighbor.c` 一致），README 的格式限制已同步修正；既有 neighbor 测试仍全部通过。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `tonemap`（`gbrpf32le`/`gbrapf32le` 空间色调映射）、`elbg`（posterize，需移植 `libavcodec/elbg.c`）、或扩展流式缓冲模型以支持 `dedot`/`deflicker`/`shuffleframes`；多输入 `premultiply`/`unpremultiply` 仍需 framesync 模型。
