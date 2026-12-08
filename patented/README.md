# 有专利问题与区域例外目录（Patented）

本目录按「介质 × 解码/编码（读/写）方向」存放全球市场存在**活跃许可计划、第三方专利池主张
或区域专利例外**的编解码器与容器实现。详细专利来源、到期日与地区差异见
[doc/FORMAT_DISTRIBUTION.md](../doc/FORMAT_DISTRIBUTION.md) 第 2 章与第 3 章。

## 目录与方向隔离

凡可按方向拆离的音频、流媒体与容器包，**读取/解码与写入/编码严格互不依赖**：

| 目录 | 方向 | 覆盖格式 | 专利池 / 区域概况 |
| --- | --- | --- | --- |
| `patented/shared/` | 音频双向公共件 | AAC 码表、MPEG-4 Audio Config、ADTS 头、窗口/PNS 常量 | 仅放头解析与码表 |
| `patented/audio_decode/` | 仅解码 | **AMR-WB**、**AAC-LC + HE-AAC v1/v2（SBR/PS）解码** | AMR-WB 有 VoiceAge 活跃诉讼；HE-AAC v1/v2 美/巴专利至 2027-10/12；AAC-LC 仍被 VIA LA 名义列管 |
| `patented/audio_encode/` | 仅编码 | **AAC-LC 编码**（**零依赖 `audio_decode`**） | VIA LA 计划页仍名义列入 LC，与解码物理分离 |
| `patented/video_decode/` | 仅解码 | **VP9 解码**（无编码器） | Sisvel 第三方 VP9 专利池活跃 |
| `patented/mpeg12_decode/` | 仅解码（区域例外） | **MPEG-1 / MPEG-2 视频解码** | MPEG-1 全球无专利；MPEG-2 除马来西亚（TS 专利至 2035-09-08）外全球无专利 |
| `patented/video_shared/` | 视频双向公共件 | CABAC 核与表、H.264/HEVC NAL 解析与 VUI、ITU-T T.35、H264Rbsp、码控 QP 步长 | 供 H.264 / HEVC / AV1 共用 |
| `patented/h264/` | 双向闭环视频 | **H.264/AVC 解码与编码**（含 `video_encoder` 门面） | VIA LA AVC 计划合并覆盖解码与编码（美国末件约 2030-11） |
| `patented/hevc/` | 双向闭环视频 | **HEVC/H.265 解码与编码** | VIA LA / Access Advance 多池活跃覆盖双向 |
| `patented/av1/` | 双向闭环视频 | **AV1 解码与编码** | AOM 免版税但 Sisvel AV1 池活跃、Access Advance 探索新池 |
| `patented/format_shared/` | 容器双向公共件 | HLS ByteRange / AES-128 / IV 公共件 | 供 `format_decode` 与 `format_encode` 共用 |
| `patented/format_decode/` | 仅解复用 / 读取 | **HLS 读取**（清单/解密/字幕）、**MPEG-DASH 读取**（MPD/XML/分片）、**DTS-HD 解复用**、**MPEG-TS 解复用** | Sisvel HLS & DASH 池；Xperi DTS-HD；MPEG-TS 马来西亚专利至 2035-09 |
| `patented/format_encode/` | 仅复用 / 写入 | **HLS 写入**、**MPEG-DASH 写入**、**H.264/HEVC/AV1/VP9 MP4/MKV/WebM 专属复用**、**MPEG-TS 复用**（**零依赖 `format_decode`**） | Sisvel HLS & DASH 池、对应专利视频封装与 MPEG-TS 马来西亚例外 |
| `patented/*_v128/`、`av1_mc_core/` | SIMD / 核心子包 | AAC/HE-AAC、VP9、AV1、HEVC、H.264 的 21 个 SIMD/核心子包 | 分别跟随各自编解码包 |
