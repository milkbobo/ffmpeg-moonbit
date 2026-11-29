# 提案：接入 Vivo（`.viv`）容器的 Siren 音频轨

## 能力面闸门

**触发场景**：wasm 端 `decode-audio` / 统一播放路径接收 `.viv` 文件（Vivo
ActiveX 插件时代的游戏/教学音频，扩展名就是 `.viv`）。目前本仓已有 Siren
解码核心（`libavcodec/siren*.mbt`，上一提交），但只能读 WAV 标签 `0x028E`；
VIVO 容器未接入，README 明确写着「VIVO 容器尚未接入」。用户上传 `.viv` 时
会被判为未知格式，而这类文件里最常见的音频正是 Siren。

不做会坏掉什么：`.viv` 文件完全无法播放；做了以后能复用已逐位验证过的
Siren 核心，新增能力只是容器层。

## 范围（首轮）

- **只支持 version >= 2 的音频轨**（`AV_CODEC_ID_SIREN`）。version 1 的音轨
  是 G.723.1，本仓无解码器，明确拒绝并给出错误串。
- 视频轨（H.263）跳过，不解码；但包遍历要正确跳过，不能把视频包喂给 Siren。
- 解析文本头（Version / Duration / SamplingFrequency 等），建立音频 stream；
  8 kHz 单声道、16 bit、block_align=40、bit_rate=6400。
- 包聚合：同 sequence 且同类型的连续 audio 包合并为一个 Siren packet
  （上游 `vivo_read_packet` 的 while 循环语义）。
- 接入 `MediaFile` / `AudioDecoder` / `decode-audio` / JSON probe 路径。

## 不在本轮范围

- G.723.1 / H.263 解码。
- 写入端 muxer（FFmpeg 本身也没有 vivo muxer）。
- 多音频轨 / 元数据完整导出（只做必要的 stream 信息）。

## 验收向量

FFmpeg 无 vivo muxer，须手工构造 `.viv`：把本仓已有的 Siren FATE 样本
（`msnsiren2.wav` 的 data 块 8160 字节 = 204 帧 × 40 字节）按 VIVO packet
头封装成 version=2 的 `.viv`，音频包 sequence 交替 0/1 使每包独立不聚合。

**验收分两层**（因为 `msnsiren` 码流喂给 FFmpeg 的 `siren` 解码器会有
74/204 帧报 "Invalid data"，FFmpeg 无法产出完整 PCM 参考）：

1. **容器层（本切片的责任）**：以 `ffprobe -show_packets` 为权威，逐包对齐
   `pts/duration/pos/size`。实测 204 个 audio packet：每包 40 字节、
   duration=320、pts 递增 320、pos 从 83 起每 41 字节一个。
2. **解码层（既有能力，不重复验证）**：demux 出的 payload 逐字节等于源
   WAV data 块；本仓 Siren 核心对该 payload 的输出已由上一提交的
   `siren` wbtest 钉死（与 FFmpeg 参考最大 1 LSB）。
3. **接线验证**：`decode_audio_file` 对该 `.viv` 必须选到 `siren` 解码器；
   因为源 payload 是 MSN Siren 码流而非 Vivo v2 的 Siren 码流，解码器会
   报 `invalid vector data`，这正证明容器已正确把 codec 和 packet 送到了
   解码层（FFmpeg 同样对其中 74/204 帧报 "Invalid data"）。

构造脚本与 ffprobe 生成命令写进 wbtest 文件头，向量内嵌、不手抄。

**实测结果**：`libavformat/vivo_playback_wbtest.mbt` 4/4 通过
（probe + 元数据、204 包逐包对齐、payload MD5、解码接线）。
