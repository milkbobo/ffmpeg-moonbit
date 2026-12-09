# 待核格式目录（Pending Review）

本目录集中存放全球市场下**专利证据不足、存在立场冲突或涉及技术保护措施（DRM）审查**的
编解码器与容器实现。按保守原则，本目录默认排除在受限快照（`restricted/`）之外，
待逐项查清目标市场依据后再迁入 `restricted/` 或 `patented/`。详细公开依据见
[doc/FORMAT_DISTRIBUTION.md](../doc/FORMAT_DISTRIBUTION.md) 第 2 章与第 4 章。

## 方向隔离原则

解码/解复用包与编码/复用包**互不依赖**，仅共用 `pending_review/shared/` 与无专利基础工具
（`restricted/shared/`、`restricted/format_shared/`）：

| 目录 | 方向 | 当前内容 | 审查备注 |
| --- | --- | --- | --- |
| `ac3_{decode,encode,shared}`、`opus_{decode,encode,shared}` | 编解码分别构建 | AC-3 / E-AC-3 和 Opus，以及专用 SIMD 子包。Opus 包头、声道映射与帧时长解析放在 `opus_shared` | 依据和适用范围见格式分发清单 |
| `pending_review/shared/` | 双向公共件 | aptX HD 子带表/核心、Nellymoser 公共表、CRI ADX 系数 | 仅放双向共用数据结构与纯数学 |
| `pending_review/audio_decode/` | 仅解码 | DTS 核心（DCA）、AMR-NB、**aptX HD 解码**、Nellymoser 解码、Cook、SIPR、TAK、游戏私有 ADPCM/ADX（PSX/THP/AFC/RSD/ADX、ISS、ALP、APM/KVAG、MTF、Argonaut） | aptX HD 解码与高通商业池立场冲突，暂留待核 |
| `pending_review/audio_encode/` | 仅编码 | **aptX HD 编码**、Nellymoser、CRI ADX、ALP、APM/KVAG 和 Argonaut 编码（**零依赖 `audio_decode`**） | aptX HD 编码器已于 2023-03 以 Apache-2.0 进入 AOSP（有条件免版税），与解码物理分离 |
| `pending_review/format_decode/` | 仅解复用 / 读取 | **Audible AA / AAX**（含 TEA 加密审查）、DTS 核心解复用、TAK 解复用、Ogg/Opus、RealMedia/SIPR 去交织、SWF/Nellymoser 提取、CAF AC-3/Opus 包校验及游戏/主机私有音频容器（AIX、BRSTM/BFSTM/BCSTM、DCSTR/MUSX/CVG、FSB、GENH、MSF/VAG、PSX、RSD、SCD 等） | Audible AA/AAX 除专利外还需核对地区 DRM/技术保护措施法规 |
| `format_encode/`、`opus_mp4_write/` | 仅复用 / 写入 | Opus 的 Ogg、MP4、CAF、WebM/Matroska 封装，FLV/Nellymoser、DVB Opus、APM/KVAG 和 Argonaut ASF 等 | 通用 Ogg、MP4 和 EBML 容器字节写入工具继续复用 `restricted/` |
| `pending_review/dcadsp_v128/`、`takdsp_v128/` | 仅解码 SIMD DSP | DTS / TAK SIMD 核 | 跟随 `pending_review/audio_decode` |
