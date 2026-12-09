# 专利相关功能迁移交接

复核日期为 2026-12-09，北京时间。代码基线为 `7c17828`。工程位于 `D:\project\FFmpeg-n9.0.2\moonbit`，上游对照库为 `D:\project\FFmpeg` 的 `n9.0.3`。本轮补充的是公开资料和迁移清单。此前的容器迁移及回归结果见 [容器迁移交接](AGENT_HANDOFF_2026-12-09_CONTAINER_MIGRATION.md)，分发归类以 [格式分发清单](../FORMAT_DISTRIBUTION.md) 为准。

公开资料复核覆盖许可计划、来源许可及分发场景。判断特定 npm 分发是否有权实施，还需按格式/profile、编解码方向、目标市场和实际产品逐项核对有效权项。硬件产品、独立软件库与云端服务分别登记。 [WIPO 专利地域和授权范围](https://www.wipo.int/en/web/patents/faq_patents)

## 已实现，三组专用逻辑已完成迁移（2026-12-09 执行记录）

基线 `de3e4d1` 之后，下表三组已全部按方向迁出 libavformat 门面，公共 API 通过 `pending_format_exports.mbt` / `patented_format_exports.mbt` / `restricted_format_exports.mbt` 的 `pub using` 保持不变。

| 组 | 迁移结果 |
| --- | --- |
| 1 | AC-3/E-AC-3 探测（`probe_ac3_eac3`/`probe_ac3`/`probe_eac3`）入 `pending_review/format_decode/ac3_probe.mbt`；CAF/TS/RM 重封装（`av_caf_mux_ac3`/`av_ts_mux_ac3`/`av_rm_mux_ac3`）与 MKV 的 `MkvAc3Muxer` 入 `pending_review/format_encode`；RM 通用写入器 `RmAudioMuxer` 入 `restricted/format_encode/rm_write.mbt`（已登记 `restricted/source-files.txt`）；`ac3_channel_mask` 与 (E-)AC-3 裸流切分器 `ac3_open` 入 `pending_review/ac3_shared`，使读取包与写入包保持互不依赖。 |
| 2 | DVB Opus 控制头解析与 OpusHead 合成（`ts_opus_control`/`ts_opus_head`/`TsOpusControl`）入 `pending_review/format_decode/ts_opus.mbt`；access-unit 头生成（`ts_opus_access_unit`）入 `pending_review/format_encode/ts_opus.mbt`。TS 包处理与音轨索引接线留在门面。 |
| 3 | HEVC `hvcC` 参数集提取、Annex B 判断与 TS 的 H.264 IDR / HEVC IRAP 纯码流判断入 `patented/format_decode/h264_hevc_probe.mbt`，NAL 拆分走 `patented/video_shared`，读取构建不拉入编解码器 `.core`。 |

验证：`moon check`（0 错误，警告为既有基线）；`moon test libavformat patented/format_decode{,/latm} pending_review/format_decode pending_review/format_encode restricted/format_encode patented/video_shared pending_review/ac3_shared --target wasm-gc` **1423 通过 / 0 失败**；CI 快照三连通过（`source-files.txt` 一致、受限 CLI 构建与 `compiled-packages.txt` 一致、decode/encode 方向独立构建与包清单一致）；`pending_review/format_decode` 与 `format_encode` 独立构建互不拉入对方 `.core`。

## 第四批：Opus / Ogg 容器剩余专用逻辑（2026-12-09 续）

基线 `6f63249` 之后：

| 项 | 迁移结果 |
| --- | --- |
| Ogg 页写入层 | `ogg_mux_*` 页封装（CRC、页头、lacing、续页）改名 `ogg_write_*` 入 `restricted/format_encode/ogg_write.mbt`（pub），三个 codec writer 共享。 |
| Ogg/Opus writer | `OggOpusMuxer` 全家与 `ogg_opus_tags` 入 `pending_review/format_encode/ogg_opus_mux.mbt`；`serialize` 留私有，backward-EOS 白盒测试随迁该包（test-only 导入读取包）。 |
| CAF Opus | `av_caf_mux_opus` 与 `caf_opus_head` cookie 入 `pending_review/format_encode/caf_opus_mux.mbt`（CAF 读取侧同样使用 cookie，经 re-export 可见）。 |
| Ogg/Vorbis writer | `OggVorbisMuxer` 入 `restricted/format_encode/ogg_vorbis_mux.mbt`；编码驱动 `av_ogg_encode_vorbis` 留门面（调 Vorbis 编码器）。 |
| Ogg/FLAC | demux（`av_ogg_flac_open`/`OggFlacDemux`/`ogg_flac_bits`）入 `restricted/format_decode/ogg_flac.mbt`；writer（`OggFlacMuxer`）入 `restricted/format_encode/ogg_flac_write.mbt`。`write_packet` 改为调用方传帧样本数（与 Vorbis writer 模式一致），避免写入包依赖 audio_decode 拉入 8 个解码侧 `.core`。 |

验证：第 4 批相关包 `moon test … --target wasm-gc` **1382/1382**；`moon check --target wasm --no-render` 0 错误；快照三连复现通过（`source-files.txt` 登记 4 个新文件，encode/decode 方向包清单零变化）；`pending_review` 读写包互不依赖复验通过。

## 第五批：SPDIF/IEC 61937 残留（2026-12-09 续）

基线 `b60824c` 之后：

| 项 | 迁移结果 |
| --- | --- |
| 共享 burst 描述 | `SpdifBurst`（pub(all)）、`spdif_preamble_endian`、`spdif_mat_endian`、`spdif_swap_words` 与 TrueHD MAT 几何常量入 `restricted/format_shared/spdif_burst.mbt`；门面经私有 `using` 引入，公共 API 面不变。 |
| MPEG 音频 burst | `spdif_mpeg_burst`（读侧校验）与 `spdif_mpeg_kind`（写侧类型判定）入 `restricted/format_decode/spdif_mpeg.mbt`，基于 `restricted/shared` 的 MPEG 音频头解析。 |
| TrueHD MAT demux | `SpdifMatData` 视图、`spdif_mat_packet_data` 与 burst 索引入 `restricted/format_decode/spdif_mat_demux.mbt`；索引函数改名 `spdif_mat_index` 返回五元组（不再依赖门面 `SpdifTrack`），门面留薄壳组装轨道类型并透传错误文本。 |
| 留门面 | `spdif_mat.mbt` 的 TrueHD MAT 写路径（依赖门面私有 burst 写入器与 audio_decode 的 MLP 访问单元长度解析，迁移净收益为负）与 `av_spdif_mux` 跨类别调度；`mpegps_mux.mbt` 确认为纯 `DecodedAudio` 壳（PS 通用 muxer 已在 `patented/format_encode`），无需迁移。 |

验证：`moon test libavformat restricted/format_decode restricted/format_shared --target wasm-gc` **1380/1380**；`moon check --target wasm --no-render` 0 错误、警告维持基线；快照三连通过（登记 3 个新文件，decode/encode/compiled 包清单零差异）。

## 第六批：清单点名的无专利音频容器 demux（2026-12-09 续）

基线 `3b29c8d` 之后，按 [格式分发清单](../FORMAT_DISTRIBUTION.md) 第 1 章点名归属 `restricted/` 的音频容器，12 个 demux 从门面迁入 `restricted/format_decode`：VOC（Creative Voice）、Sierra SOL、DERF/WADY、Musepack SV7/SV8、GSM 裸流、8SVX、QOA、TTA、SBC/mSBC、RoQ 音频、DSD（DSF/DFF）。混合文件（QOA/TTA/SBC/RoQ/GSM）的 `DecodedAudio::to_*` 编码导出留在门面，demux 与 probe 随包迁移；`wav_fourcc`/`wav_u64` 两个通用 RIFF 工具下沉 `restricted/format_shared`。DSD 的 DST 帧计时与 QOA/TTA/SBC 的帧头解析分别引用 `audio_decode` 的既有实现。 probe 注册表与 playback 分派经 `restricted_format_exports.mbt` 的 re-export 保持裸调不变。

验证：`moon test libavformat restricted/format_decode restricted/format_shared --target wasm-gc` **1380/1380**；`moon check --target wasm --no-render` 0 错误；快照三连通过（登记 12 个新文件，三份包清单零差异——全部容器依赖既有 restricted 包）。剩余同类：Wave64/IRCAM/SoX/SPHERE 的读写混合文件与 AU/AIFF/WavPack/SVX/VOC mux 侧、MXF/ASF/NUT/Matroska 通用层，以及第 4 章"待核"游戏容器（THP、IMA 游戏、Sega FILM、GDV、Westwood、AST、NSP、PP-BNK 等，应入 `pending_review/format_decode`）。

## 第七批：待核游戏与主机私有容器（2026-12-09 续）

基线 `1145268` 之后，按清单第 4 章"游戏与主机私有格式逐项核对"，10 个容器从门面迁入 `pending_review/format_decode`，与既有的 AIX/BRSTM/DCSTR/FSB/GENH/MSF-VAG/PSX/RSD/SCD 十个凑齐整组：Nintendo THP + MCA + RedSpark（`thp_mca_demux`，483 行）、Sega FILM（含内部 CRI ADX 载荷）、Gremlin GDV、IMA 游戏/KVAG/APM、Nintendo AST、NSP、Pro Pinball PP-BNK、Loki SMJPEG PCM、FWSE、CRI ADX（帧头解析引用 `pending_review/audio_decode`）。混合文件的 `DecodedAudio::to_*` 编码导出留在门面。

一处接口调整：PP-BNK 的 `PpBnk::next_packet` 改为自由函数 `pp_bnk_next_packet` 返回四元组（`MediaPacket` 是门面播放层类型，待核包不可引用），门面在播放分派处组装并保持返回类型不变。

验证：`moon test libavformat pending_review/format_decode --target wasm-gc` **1374/1374**；`moon check --target wasm --no-render` 0 错误、警告低于基线。剩余同类：Westwood（WSAUD/VQA/SIFF）、Yamaha SMAF（MMF）、MAUD、AVR 等清单第 1 章点名的 restricted 组，以及 Wave64/IRCAM/SoX/SPHERE 读写混合文件与 AU/AIFF/WavPack/SVX/VOC mux 侧。

## 涉及许可或待核，功能尚未移植

| 格式 | 缺口与建议落位 | 上游路径或公开依据 |
| --- | --- | --- |
| VVC / H.266 | TS 和 PS 能标识部分 VVC 流。完整解码器及编码器尚未移植。按 `patented` 单独登记读、写、解码、编码。 | 本地 FFmpeg 有 VVC 解码器，编码入口为 `libvvenc` 包装。 [Access Advance VVC](https://accessadvance.com/vvc-advance-patent-pool-what-and-whom-do-we-license/) |
| VC-1 / WMV3 | 已有 ASF 等容器的识别能力，尚缺视频解码。项目也无编码器，编码方向的参考实现与工作量单独核对。 | FFmpeg 注册 `ff_vc1_decoder` 和 `ff_wmv3_decoder`。 [Via LA VC-1](https://www.via-la.com/licensing-programs/vc-1/) |
| VP9 | 已有 Profile 0–3 解码和已有码流的 MP4/WebM 封装，缺纯 MoonBit 编码器。 | 上游 CPU 编码可参考 `libvpx-vp9` 路径，外部库及其授权单独核对。 [Sisvel VP9](https://www.sisvel.com/licensing-programmes/audio-and-video-coding-decoding/video-coding-platform/) |
| HE-AAC v1/v2 | SBR、PS 解码已实现，缺 HE-AAC 编码。和已有 AAC-LC 编码分开实施与验收。 | FFmpeg 可接入 `libfdk_aac`，项目仍按纯 MoonBit Wasm 范围评估实现。 [Via LA AAC](https://www.via-la.com/licensing-programs/aac/) |
| xHE-AAC / USAC | 编解码均未移植，先独立导入 USAC 解码并核对容器接线。 | 本地 FFmpeg 的 `libavcodec/aac/aacdec.c` 有 `AOT_USAC` 路径。 [Via LA xHE-AAC 范围](https://www.via-la.com/aac/) |
| DTS-HD 扩展 | DTS-HD 文件和 IEC 61937 Type IV 可提取内嵌核心或重封装已有 EXSS，扩展编解码尚缺。DTS 核心编码另列待核。 | FFmpeg 的 DCA 解码器是扩展解码参考。 [Xperi DTS 专利清单](https://xperi.com/dts-patents/) |
| E-AC-3 | 已支持解码与重封装，缺编码器。仍放 `pending_review`，保持与 AC-3 和扩展功能的验收分开。 | FFmpeg 注册 `ff_eac3_encoder`。 [Dolby 10-K](https://www.sec.gov/Archives/edgar/data/1308547/000130854726000017/dlb-20260925.htm) |
| AMR-NB / AMR-WB | 两者均可解码和重封装，编码未移植。NB 与 WB 分开登记。 | 上游对应编码依赖分别为 `libopencore_amrnb` 和 `libvo_amrwbenc`。 [VoiceAge AMR-NB](https://voiceage.com/AMR-NB.AMR.html) · [AMR-WB 专利组合](https://voiceage.com/Patent-Portfolio-Essential.html) |
| MPEG-2 Video | 解码已实现，缺编码器。Video 与 PS/TS 的 Systems 层分别登记。项目维持马来西亚例外的保守归类。 | FFmpeg 注册 `ff_mpeg2video_encoder`。 [Via LA MPEG-2](https://www.via-la.com/licensing-programs/mpeg-2/) · [MPEG-2 Systems](https://www.via-la.com/licensing-programs/mpeg-2-systems/) |
| AV1 目标码率控制 | 现有 AV1 编解码均可用。README 仍把目标码率控制列为缺口，按编码器增强独立跟踪。 | [README 支持范围](../../README.md#编解码支持范围) · [AOMedia 专利许可](https://aomedia.org/license/patent-license/) · [Sisvel AV1](https://www.sisvel.com/licensing-programmes/audio-and-video-coding-decoding/video-coding-platform-av1) |

上表是本次可确认的优先范围。要统计全量差距，需以本地 FFmpeg 的注册表、配置与实际可运行入口建立方向级对照。注册表列出的外部库包装、硬件编解码和原生 C 算法分列。

## 待核条目的公开资料复核

| 条目 | 本次确认与仍缺的证据 | 分发落位 |
| --- | --- | --- |
| AC-3 / E-AC-3 | Dolby 年报说明 DD/DD+ 相关专利有到期也有继续适用者。尚需获取目标市场的专利编号、有效状态和权项，区分 AC-3 基础码流、E-AC-3 和附加功能。 [Dolby 10-K](https://www.sec.gov/Archives/edgar/data/1308547/000130854726000017/dlb-20260925.htm) | 继续待核 |
| Opus | Opus 项目公开有条件免版税授予，Vectis 公开的计划目标是硬件。Via 另宣布拟覆盖云端媒体处理的 Opus 场景。本次未确认这些计划是否覆盖本仓库的独立 Wasm/npm 源码分发，硬件和云端部署需分别核对。 [Opus 许可](https://opus-codec.org/license/) · [Vectis 公告](https://www.vectis.com/media/vectis-ip-announces-call-for-patents-essential-to-the-opus-codec) · [Via 云端计划公告](https://www.via-la.com/via-licensing-alliance-formally-launches-first-patent-pool-in-the-datacenter-space-with-signed-licensors-in-its-dram-memory-program-announces-plans-for-another/) | 继续待核 |
| DTS 核心 | Xperi 的 DTS 总表有多个辖区的编号，本次未确定哪些在效权项覆盖当前 DCA 核心，仍需与 HD/EXSS 功能分开核查。 [Xperi DTS 专利清单](https://xperi.com/dts-patents/) | 继续待核 |
| AMR-NB | VoiceAge 的 AMR-NB 独立页面仍提供 IPR 授权联系人，未列出可确认当前分发方向的在效权项。原清单援引的 2025 年 OnePlus 案诉状所列专利属于 EVS；AMR-WB 另用自己的组合和权项日期核对。 [AMR-NB 页面](https://voiceage.com/AMR-NB.AMR.html) · [AMR-WB 组合](https://voiceage.com/Patent-Portfolio-Essential.html) · [起诉状](https://ai-lab.exparte.com/documents/dct/4569357/2-25-cv-00460_txed_complaint_exparte.pdf#page=1) | NB 继续待核，WB 维持保守排除 |
| aptX HD | AOSP 的 HD 编码器包声明 Apache-2.0。当前仓库编码器注释标明来源是 FFmpeg `aptxenc.c`。按该实际实现核实贡献者授予范围，解码单独核对。 [AOSP 编码包](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/refs/heads/main/system/embdrv/encoder_for_aptxhd/Android.bp) · [Apache-2.0 第 3 节](https://www.apache.org/licenses/LICENSE-2.0) · [当前编码器](../../pending_review/audio_encode/aptx_hd_encode.mbt) | 编码、解码都继续待核 |
| Nellymoser | 查到历史商业许可讨论。当前可用公开资料未给出有效权项清单或覆盖该源码实现的授权声明。 [FFmpeg 历史邮件](https://ffmpeg.org/pipermail/ffmpeg-user/2012-June/006861.html) | 继续待核 |
| Cook、SIPR | Cook 与 SIPR/ACELP-NET 是不同编码。RealNetworks 的历史资料有 ACELP-NET 授权声明，当前有效权项与应用范围仍待查。 [LoC RealAudio](https://www.loc.gov/preservation/digital/formats/fdd/fdd000055.shtml) · [RealNetworks 历史文档](https://homepages.cwi.nl/~dcab/TPG/G2/prodguideg2b1.pdf#page=2) | 两者分别待核 |
| TAK | 社区记录作者的闭源 freeware 和 FFmpeg 解码器。尚缺专利状态或明确授权声明。 [Hydrogenaudio TAK](https://wiki.hydrogenaudio.org/index.php?title=TAK) | 继续待核 |
| 游戏及主机私有格式 | FMOD 资料证实 FSB 是承载编码样本的专有容器。具体权项仍需按 FSB、ADX、VAG、THP 等及其负载逐项查。 [FMOD 文档](https://fmod.com/docs/2.04/api/glossary.html) | 继续待核 |
| Audible AA / AAX | 按容器、所载编码、服务许可和技术保护措施分项核对。美国版权局的周期性豁免有具体适用范围，各分发市场需单独判断。 [Audible 使用许可](https://www.audible.com/legal/license-agreement) · [美国版权局 §1201](https://www.copyright.gov/1201/2024/) | 继续待核 |

本轮未调整 `restricted/` 源码和编译白名单。此后同一日的第五至第八批门面迁移（IEC 61937 残留、无专利音频容器、待核游戏容器、Westwood 与 AU/WavPack 写入）调整了 `restricted/` 白名单并全部通过快照三连，见 [门面迁移交接](AGENT_HANDOFF_2026-12-09_FACADE_MIGRATION.md)。后续若某一方向取得新的授权依据，记录对应的国家、专利编号及状态、实现和分发形态后更新 [分发清单](../FORMAT_DISTRIBUTION.md)。代码目录拆分以新包独立构建、原入口回归和受限快照比对为验收条件。 [项目约定](../../AGENT.md) · [CI 快照检查](../../.github/workflows/moonbit.yml)
