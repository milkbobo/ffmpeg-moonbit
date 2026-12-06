# 交接：concat、seek、ASF、remux、HLS 与 DASH

写于 2026-12-05。接手人从这里继续，不要重新侦察。

## 1. 基线与工作树

- 现行 FFmpeg 上游：`D:\project\FFmpeg`（`n9.0.3`）。
- MoonBit 仓库落脚目录：`D:\project\FFmpeg-n9.0.2\moonbit`；`FFmpeg-n9.0.2` 目录里的 C 源码不是现行迁移依据，不要修改。
- 工具链：`moon 0.1.20261126`、`moonc v1.0.0-rc1+3c0520448`、`moonbitlang/x 0.5.9`。
- 当前分支：`master`；远端：`origin`。
- 本文件最初覆盖自 `34ed60c` 之后、§700–§713 的改动，已随提交 `2847b24` 推送；§720–§747 的 remux、HLS、DASH、HEVC HLS、AES-128、Opus/MP3 remux、Opus HLS、Opus DASH、AC-3/E-AC-3 DASH、AC-3/E-AC-3 MP4/TS/MKV remux、AC-3/E-AC-3 HLS TS/fMP4 与 DASH CENC 已随 `0842dd1` 推送；§764 进一步扩展 TS/MKV remux 到 MP3/Opus/FLAC，当前未提交。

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
| MP4 remux | H.264/HEVC + AAC/Opus/MP3/AC-3/E-AC-3，保留 B 帧 CTS/DTS、priming/pre-skip、文件标签和章节 | §720、§732、§740 |
| TS/MKV HEVC remux | H.264/HEVC + AAC/AC-3/E-AC-3 自动分派，保留 MKV discard padding | §722、§742 |
| TS/MKV 音频 remux | TS 增加 MP3/Opus；MKV 增加 MP3/Opus/FLAC，保留 registration/DVB 配置、CodecPrivate、CodecDelay、SeekPreRoll 与 BitDepth | §764 |
| HLS 写入 | MP4 H.264/HEVC+AAC/Opus/AC-3/E-AC-3 → TS/fMP4、AES-128 与 VOD playlist | §724、§728、§730、§734、§744、§746 |
| DASH 写入 | MP4 H.264/HEVC+AAC/Opus/AC-3/E-AC-3 → MPD/fMP4，保留 priming/负 DTS，支持 CENC | §726、§736、§738、§747 |

主要新增文件：

- `libavformat/concat.mbt`
- `libavformat/asf_remux.mbt`
- `libavformat/remux.mbt`
- `libavformat/mp4_remux.mbt`
- `libavformat/hls_write.mbt`
- `libavformat/dash_write.mbt`
- `cmd/write-hls/`
- `cmd/write-dash/`
- `cmd/remux-asf/`
- `cmd/remux/`
- `libavformat/asf_video_mux_wbtest.mbt`
- `libavformat/asf_remux_wbtest.mbt`
- `libavformat/playback_audio_seek_wbtest.mbt`
- `libavformat/playback_mkv_ts_video_wbtest.mbt`
- `libavformat/remux_wbtest.mbt`

## 3. 验证结果

最终状态：

- `moon test libavformat --target wasm-gc --no-render`：**1367/1367** 通过。
- `moon check --target wasm-gc --no-render`：**0 error**，只有仓库既有 warning。
- `git diff --check`：无错误。
- 全仓 `moon test --target wasm-gc --no-render` 已多次尝试，但在测试命令生成阶段失败：`CreateProcessW: 文件名或扩展名太长`，没有进入测试执行。**不能宣称全仓测试通过。**

Docker `ffmpeg-903-ref:n9.0.3` 对拍：

- concat CLI：两个 WAV 拼成 0.2 秒文件，probe/dump/decode 正确。
- MKV/TS 视频 seek：`--seek 0.55` 定位到 0.5 秒关键帧；抽取 YUV MD5 与 FFmpeg 完全一致。
- ASF H.264/MJPEG 重封装：逐帧 `framemd5` 与源一致，`-ss 0.2` seek 一致。
- ASF 元数据：title/artist/comment/genre/encoder 标签重封装后与源一致。
- 通用 remux：真实 H.264+AAC MKV/TS 重封装后，FFmpeg 逐帧哈希序列与源一致。
- MP4 remux：真实 H.264/HEVC+AAC/Opus/MP3/AC-3/E-AC-3 MP4 重封装后，FFmpeg `framemd5`（含时间戳）逐行完全一致。
- TS/MKV HEVC remux：真实 B 帧 HEVC+AAC TS/MKV 重封装后，FFmpeg `framemd5`（含时间戳）逐行完全一致。
- TS/MKV AC-3/E-AC-3 remux：真实 H.264/HEVC + AC-3/E-AC-3 TS/MKV 重封装后，四组 TS 与四组 MKV 的 FFmpeg `framemd5`（含时间戳）均逐行完全一致。
- TS/MKV MP3/Opus/FLAC remux：真实 44.1/22.05 kHz MP3 TS、Opus TS，以及 MP3/Opus/FLAC MKV 重封装后，六组 FFmpeg `framemd5`（含时间戳）均与源逐行完全一致。
- HLS 写入：真实 B 帧 H.264/HEVC+AAC MP4 生成 TS/fMP4 HLS，FFmpeg 跨分片解码成功，20 帧视频哈希序列与源一致。
- HLS Opus：真实 H.264+Opus fMP4 HLS 经 FFmpeg 解码成功，20 帧视频和 101 帧音频哈希序列与源一致。
- HLS AES-128：真实 H.264+AAC TS/fMP4 经 FFmpeg `-allowed_extensions ALL` 解密解码成功，20 帧视频哈希序列与源一致。
- HLS AC-3/E-AC-3：真实 H.264/HEVC + AC-3/E-AC-3 MP4 生成 HLS TS，四组 FFmpeg `framemd5`（含时间戳）与 HLS 参考逐行一致。
- HLS fMP4 AC-3/E-AC-3：真实 H.264/HEVC + AC-3/E-AC-3 MP4 生成 HLS fMP4，四组 FFmpeg `framemd5`（含时间戳）与 HLS 参考逐行一致。
- DASH 写入：真实 H.264/HEVC+AAC DASH 经 FFmpeg 解码成功，视频哈希序列与 FFmpeg DASH 参考一致。
- DASH Opus：真实 H.264+Opus DASH 经 FFmpeg 解码成功，前 101 帧音频哈希与源一致，21 帧视频哈希与 FFmpeg DASH 参考一致；FFmpeg 参考同样会重复读取最后音频分片。
- DASH AC-3/E-AC-3：真实 H.264+AC-3/E-AC-3 DASH 经 FFmpeg 解码成功，前 63 帧音频和 21 帧视频均与 FFmpeg DASH 参考一致。
- DASH CENC：真实 H.264/HEVC + AAC/Opus/AC-3/E-AC-3 五组 CENC DASH 经 FFmpeg `-cenc_decryption_key` 解密后，`framemd5`（含时间戳）与同参数明文 DASH 逐行一致。
- 参考镜像名虽为 `ffmpeg-903-ref:n9.0.3`，当前容器实际报告 FFmpeg 9.0.2；上游基线仍是 9.0.3。

参考产物都在被 Git 忽略的 `scratch/` 下，包括 `av.mkv`、`av.ts`、`tagged.wmv`、`h264.wmv`、`mjpeg.wmv` 及重封装结果。

## 4. 已知边界

- **concat**：内存物化实现；不支持嵌套 concat、`stream`/`exact_stream_id`、自动 H.264 Annex B 转换。CLI 只读取清单所在目录的本地资源。
- **seek**：`MediaFile::seek` 支持 concat/MKV/TS 视频关键帧；`seek_audio` 支持 concat/MKV/TS 音频包。其他容器尚未接入。
- **ASF**：整文件字节布局不与 FFmpeg 逐字节相同；元数据只保留 Unicode 字符串，二进制元数据跳过。其他视频编码（如 WMV2）仍只解复用。
- **通用 remux**：ASF 支持 H.264/MJPEG + WMA；TS 支持一条 H.264/HEVC 视频和一条 AAC/AC-3/E-AC-3/MP3/Opus 音频；MKV 支持一条 H.264/HEVC 视频和一条 AAC/AC-3/E-AC-3/MP3/Opus/FLAC 音频；MP4 支持一条 H.264/HEVC 视频和一条 AAC/Opus/MP3/AC-3/E-AC-3 音频。多音轨和跨格式转封装尚未接入。
- **MP4 remux**：保留文件级标签和章节，不保留流级标签；输出时间轴归零到首个可显示帧；加密轨和字幕轨拒绝。
- **HLS 写入**：支持 MP4 H.264/HEVC+AAC/Opus/AC-3/E-AC-3；TS 接受 AAC/AC-3/E-AC-3，fMP4 接受 AAC/Opus/AC-3/E-AC-3；支持 AES-128，TS 可按序号生成 IV，fMP4 init/media 共用显式 IV；不做字幕或多音轨；AAC priming/末帧填充按源样本保留，Opus pre-skip 写入 dOps，AC-3/E-AC-3 priming 写入 elst；混合 timescale DTS 在公共时间基归一化。
- **DASH 写入**：支持 MP4 H.264/HEVC+AAC/Opus/AC-3/E-AC-3；支持 CENC AES-CTR（`encv`/`enca`、`sinf`/`tenc`、`pssh`、`senc`/`saiz`/`saio`、MPD `ContentProtection`），不做 DRM 许可证协商、字幕、多音轨或直播；AAC 仅修剪完整启动帧，部分帧 priming 拒绝；Opus 保留全部样本、dOps pre-skip 与原始负 DTS；AC-3/E-AC-3 使用 dac3/dec3 init 和 priming edit list；MPD 首段扣除 priming；HEVC codecs 标签使用通用值。
- **MKV**：封装器时间单位为毫秒，极短/非整毫秒时长可能有量化；当前真实夹具的帧内容对拍一致。
- **全仓测试**：Windows 命令行长度限制仍未解决。

## 5. 下一步候选

1. 扩展 DASH/HLS 到更多音频编码和多音轨。
2. 为 MP4/TS/MKV 增加多音轨，并继续补充其他常用音频编码。
3. 为 DASH 增加精确 HEVC codecs 标签，并为 HLS/DASH 增加更灵活的 priming 处理。
4. 解决 Windows 全仓测试命令过长问题，或改为按包分组执行并汇总结果。

## 6. 提交与推送

§700–§713 已随 `2847b24` 推送到 `origin/master`。§720–§747 的 remux、HLS、DASH、HEVC HLS、AES-128、Opus/MP3 remux、Opus HLS、Opus DASH、AC-3/E-AC-3 DASH、AC-3/E-AC-3 MP4/TS/MKV remux、AC-3/E-AC-3 HLS TS/fMP4 与 DASH CENC 已随 `0842dd1` 推送。§764 的 TS/MKV MP3/Opus/FLAC remux 当前未提交。`scratch/` 下的真实对拍产物不纳入提交。
