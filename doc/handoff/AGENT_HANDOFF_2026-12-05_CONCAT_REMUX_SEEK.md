# 交接：concat、seek、ASF 元数据与通用 remux

写于 2026-12-05。接手人从这里继续，不要重新侦察。

## 1. 基线与工作树

- 现行 FFmpeg 上游：`D:\project\FFmpeg`（`n9.0.3`）。
- MoonBit 仓库落脚目录：`D:\project\FFmpeg-n9.0.2\moonbit`；`FFmpeg-n9.0.2` 目录里的 C 源码不是现行迁移依据，不要修改。
- 工具链：`moon 0.1.20261126`、`moonc v1.0.0-rc1+3c0520448`、`moonbitlang/x 0.5.9`。
- 当前分支：`master`；远端：`origin`。
- 本文件覆盖工作树中自 `34ed60c` 之后、§700–§713 的全部未提交改动。没有发现无关用户改动。

## 2. 已完成内容

| 方向 | 内容 | 记录 |
| --- | --- | --- |
| concat | ffconcat 探测/解析、跨文件时间轴、inpoint/outpoint、safe 路径、API 与 CLI 本地资源读取 | §700、§704 |
| MKV/TS 视频 | 真实宽高、H.264/HEVC/VP9/AV1 关键帧、统一视频 seek | §701、§708 |
| fMP4/HLS | A/V 单轨分片边界、HLS `EXT-X-MAP` version 7 | §702 |
| ASF 写入 | H.264/MJPEG 视频-only 与视频+WMA、simple index | §705 |
| ASF 重封装 | `remux-asf`、音频/视频/A-V 重写、PTS/关键帧保留 | §707 |
| 音频 seek | `MediaFile::seek_audio`、`decode-audio --seek`、音频流 dump seek | §710 |
| ASF 元数据 | Content Description / Extended Content Description 读写 | §711 |
| 通用 remux | `cmd/remux`，支持 ASF、MPEG-TS、Matroska | §712 |

主要新增文件：

- `libavformat/concat.mbt`
- `libavformat/asf_remux.mbt`
- `libavformat/remux.mbt`
- `cmd/remux-asf/`
- `cmd/remux/`
- `libavformat/asf_video_mux_wbtest.mbt`
- `libavformat/asf_remux_wbtest.mbt`
- `libavformat/playback_audio_seek_wbtest.mbt`
- `libavformat/playback_mkv_ts_video_wbtest.mbt`
- `libavformat/remux_wbtest.mbt`

## 3. 验证结果

最终状态：

- `moon test libavformat --target wasm-gc --no-render`：**1236/1236** 通过。
- `moon check --target wasm-gc --no-render`：**0 error**，只有仓库既有 warning。
- `git diff --check`：无错误。
- 全仓 `moon test --target wasm-gc --no-render` 已多次尝试，但在测试命令生成阶段失败：`CreateProcessW: 文件名或扩展名太长`，没有进入测试执行。**不能宣称全仓测试通过。**

Docker `ffmpeg-903-ref:n9.0.3` 对拍：

- concat CLI：两个 WAV 拼成 0.2 秒文件，probe/dump/decode 正确。
- MKV/TS 视频 seek：`--seek 0.55` 定位到 0.5 秒关键帧；抽取 YUV MD5 与 FFmpeg 完全一致。
- ASF H.264/MJPEG 重封装：逐帧 `framemd5` 与源一致，`-ss 0.2` seek 一致。
- ASF 元数据：title/artist/comment/genre/encoder 标签重封装后与源一致。
- 通用 remux：真实 H.264+AAC MKV/TS 重封装后，FFmpeg 逐帧哈希序列与源一致。

参考产物都在被 Git 忽略的 `scratch/` 下，包括 `av.mkv`、`av.ts`、`tagged.wmv`、`h264.wmv`、`mjpeg.wmv` 及重封装结果。

## 4. 已知边界

- **concat**：内存物化实现；不支持嵌套 concat、`stream`/`exact_stream_id`、自动 H.264 Annex B 转换。CLI 只读取清单所在目录的本地资源。
- **seek**：`MediaFile::seek` 支持 concat/MKV/TS 视频关键帧；`seek_audio` 支持 concat/MKV/TS 音频包。其他容器尚未接入。
- **ASF**：整文件字节布局不与 FFmpeg 逐字节相同；元数据只保留 Unicode 字符串，二进制元数据跳过。其他视频编码（如 WMV2）仍只解复用。
- **通用 remux**：ASF 支持 H.264/MJPEG + WMA；TS/MKV 当前只支持一条 H.264 视频和一条 AAC 音频。MP4、HEVC、多音轨和更多编码尚未接入。
- **MKV**：封装器时间单位为毫秒，极短/非整毫秒时长可能有量化；当前真实夹具的帧内容对拍一致。
- **全仓测试**：Windows 命令行长度限制仍未解决。

## 5. 下一步候选

1. 扩展 `cmd/remux` 到 MP4（先支持 H.264/HEVC + AAC/Opus，明确 B 帧和 edit list 口径）。
2. 扩展 TS/MKV remux 到 HEVC、多音轨和更多音频编码。
3. 为 HLS/DASH 增加写入 CLI，复用现有 fMP4/TS 封装器。
4. 解决 Windows 全仓测试命令过长问题，或改为按包分组执行并汇总结果。

## 6. 提交与推送

本文件随本轮提交一起推送到 `origin/master`。提交前已检查工作树，提交范围仅包含本交接所述代码、测试和文档。
