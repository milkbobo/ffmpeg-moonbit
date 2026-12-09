# 门面专用逻辑迁移交接（第四至第十二批）

交接日期为 2026-12-09，北京时间。第 9 批从本地 `f1942d4` 接手。该提交以前的代码基线为 `5a3a0af`。工程位于 `D:\project\FFmpeg-n9.0.2\moonbit`，上游对照库为 `D:\project\FFmpeg` 的 `n9.0.3`。

本文汇总 [专利交接](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md) 三组之后的门面迁移：把 `libavformat` 门面中已实现格式的专用逻辑按 [格式分发清单](../FORMAT_DISTRIBUTION.md) 第 1–4 章的归类落位到 `restricted/`、`pending_review/`、`patented/` 子包。迁出的门面公共 API 经 `restricted_format_exports.mbt`、`pending_format_exports.mbt`、`patented_format_exports.mbt`、`format_shared_exports.mbt` 的 `pub using` 保持原入口。第 4 批引入的 Ogg/FLAC 方法签名回退在第 9 批修复。

## 迁移总账

| 批 | 提交 | 内容 | 落位 |
| --- | --- | --- | --- |
| 4 | `b60824c` | Ogg 页写入共享层、Ogg/Opus 与 CAF Opus 封装、Ogg/Vorbis 与 Ogg/FLAC 写入、Ogg/FLAC 解封装 | 页层与 Vorbis/FLAC 写入入 `restricted/format_encode`；Opus 侧入 `pending_review/format_encode`；FLAC 解封装入 `restricted/format_decode` |
| 5 | `3b29c8d` | IEC 61937 残留：`SpdifBurst`/preamble/字节序/MAT 几何常量、MPEG 音频 burst 校验与类型判定、TrueHD MAT 解封装 | 共享描述入 `restricted/format_shared/spdif_burst.mbt`；读侧入 `restricted/format_decode`；TrueHD MAT **写路径留门面**（依赖门面 burst 写入器与 `audio_decode` 的 MLP 长度解析，迁移净收益为负） |
| 6 | `1145268` | 清单第 1 章点名的无专利音频容器 demux 12 个：VOC、Sierra SOL、DERF/WADY、Musepack SV7/SV8、GSM、8SVX、QOA、TTA、SBC、RoQ 音频、DSD（DSF/DFF） | `restricted/format_decode`；`wav_fourcc`/`wav_u64` 下沉 `restricted/format_shared` |
| 7 | `9f05a0b` | 清单第 4 章待核游戏与主机容器 10 个：THP/MCA/RedSpark、Sega FILM、Gremlin GDV、IMA 游戏/KVAG/APM、Nintendo AST、NSP、PP-BNK、Loki SMJPEG、FWSE、CRI ADX | `pending_review/format_decode`，与既有 AIX/BRSTM/FSB/GENH 等 10 个凑齐整组 |
| 8 | `5a3a0af` | Westwood VQA/SIFF 全量、Yamaha SMAF、MAUD、AVR demux；Sun AU 的 `AuMuxer`、WavPack 的 `WvMuxer`/APE 标签写入 | demux 入 `restricted/format_decode`；写入入 `restricted/format_encode`；WavPack 块头解析组（`WvHeader`/`av_wv_parse_header`/常量）下沉 `restricted/format_shared/wv_header.mbt` 供读写共享 |

第 1–3 批（AC-3/E-AC-3 探测与 CAF/TS/MKV 封装、DVB Opus 控制头、HEVC hvcC 与 TS IDR/IRAP 判断，含 AC-3 裸流切分器提升 `ac3_shared`、RealMedia 通用写入器入 `restricted/format_encode`）见 [专利交接](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md) 的执行记录，提交 `6f63249`。

## 已确认的通则（后续迁移照此执行）

1. **`DecodedAudio::to_*` 导出方法必须留门面**：类型归属门面，方法不能跨包。混合文件一律「demux/probe 随包迁、导出方法留门面」。
2. **含 `@swr`（libswresample）或 `libavutil` 的写入逻辑留门面**：restricted 包的依赖闭包必须 ⊆ `restricted/` 目录（受限快照只打包该目录），实测任何越界依赖都会让快照构建失败。涉及重采样的导出方法（MAUD、AIFF、Westwood mux 等）因此留门面。
3. **待核包（`pending_review`）不得引用门面类型**：`SpdifTrack`、`MediaPacket` 一律改为自由函数返回元组、门面组装薄壳，错误文本透传保证测试断言不变。
4. **跨包私有符号**：迁出后凡被门面 probe 注册表、playback 分派、兄弟容器调用的 helper/常量一律 `pub` 化并 re-export；`ProbeEntry` 只接受 `ProbeData -> Int32`，收 `Bytes` 的探测函数在注册表处包一层。
5. **读写包互不依赖**：`restricted/format_decode` 与 `restricted/format_encode` 零依赖对方（CI 快照清单校验）；共享解析工具下沉 `restricted/format_shared`。`pending_review` 的读写包同样互不依赖，共享件按格式放在 `pending_review/ac3_shared`、`pending_review/opus_shared` 等目录。

## 第 4–8 批验证

- `moon check --target wasm --no-render`：0 错误，警告不高于既有基线（152±）。
- `moon test libavformat restricted/format_decode restricted/format_encode restricted/format_shared pending_review/format_decode patented/format_decode --target wasm-gc --no-render`：**1379 通过 / 0 失败**（第 8 批口径）。
- CI 快照三连本地复现：`restricted/source-files.txt` 与 `git ls-files` 一致（新文件按字母序登记）；受限 CLI 构建 `.core` 清单与 `compiled-packages.txt` 一致；decode/encode 方向独立构建与各自清单一致。本五批均零差异。
- `pending_review` 读写包独立构建互不拉入对方 `.core`。

## 第 9 批迁移与复核

| 归属 | 实体 |
| --- | --- |
| `restricted/format_decode` | Wave64 chunk 遍历和标签读取，IRCAM、SoX、NIST SPHERE、Psion WVE 和 WSD 读取，以及裸 DFPWM 索引 |
| `restricted/format_encode` | PCM、浮点和 G.711 的 Wave64 写入，AIFF/AIFF-C 写入，DFPWM 的 RIFF/WaveFormat 写入，IRCAM、SoX 和 NIST SPHERE 文件头写入，以及 Psion WVE 的 A-law 封装 |
| 共享层 | Wave64、WVE、IRCAM、SPHERE 和 DFPWM 的公共字段，FLAC 帧头解析，以及 IEC 61937 MPEG burst 类型判定 |
| `pending_review` | CAF OpusHead 生成移至 `opus_shared`。Funcom ISS 和 ALP 探测/解封装入 `format_decode`，ALP 封装入 `format_encode`，沿用游戏私有容器待核规则。底层 ADPCM 的归类单独记录。 |

对照本地 FFmpeg n9.0.3 后还修复了三处行为。Ogg/FLAC 恢复原有 `write_packet(packet) -> Result[Unit, String]`，从共享 FLAC 帧头获取 granule 所用样本数。Wave64 标签读取检查实际剩余长度，使用 UTF-16LE 保留补充平面字符。旧版 WSD 自动探测按读取器的版本字段识别固定偏移，覆盖掉 FFmpeg 探测器根据文件魔数首字节判断版本的行为。

### 第 9 批验证

- 完整 Wasm release 构建通过，`moon check --target wasm` 为 0 错误。
- 容器、相关编解码和共享包的 Wasm GC 回归通过 1437 项，`libavcodec` 的 FLAC 定向回归另通过 8 项。
- 受限快照的 388 条源码路径与 Git 工作树一致。从独立快照构建的 CLI、只读、只写分别生成 11、16、11 个 `.core`，与各自白名单一致。
- `pending_review` 的读取和写入包可分别构建，构建产物不含对向包。上游声明检查覆盖 48 个文件。

## 第 10 批专用逻辑迁移

- Ogg/Opus 解封装、Opus 包头和包时长解析、MP4/Opus 写入移出受限源码。通用 Ogg 页、MP4 box 和 EBML 工具由受限层提供。
- `WebmOpusMuxer`、`av_webm_mux_opus` 和 FLV/Nellymoser 写入进入 `pending_review/format_encode`，RealMedia/SIPR 去交织进入 `pending_review/format_decode`。现有 PCM 导出经完整版门面接线。
- AVC 裸流轨道读取、MXF 的 AVC 帧解析及 IVF 的 AV1/VP9 专用处理进入 `patented/format_decode` 和 `patented/format_encode`。AC-3 的两段 SIMD 逻辑及回归测试进入 `pending_review/ac3dsp_v128`。
- 独立受限快照的 384 条源码路径、CLI/只读/只写编译包清单和待核容器读写包的方向隔离均已复验。
- 完整 Wasm release 构建通过。容器和相关 Opus 包的 Wasm GC 回归通过 1423 项，最后针对 WebM/Matroska、MP4 Opus 和 IVF 定向复验 17 项。AC-3 与无损 DSP 的 Wasm 回归通过 14 项。

## 第 11 批读写隔离收口

- RealMedia 的编解码标签、默认帧长和 `dnet` 字节序处理已移出受限写入器。通用 RealMedia 包装继续由受限层提供。
- 读取侧的 MP4 `dOps`、DVB/FLV Opus 读包、DTS-CD 探测、aptX HD 裸流索引，按现有归类放入 `pending_review/format_decode`。AAC ADTS 分包、RealMedia AAC 子包长度、AMR/MPEG-1/2 探测、MPEG-1/2 和 HEVC 分帧、TS 视频参数及 MOV CENC 元数据解析进入 `patented/format_decode`。
- 写入侧的 MP4 AAC、AC-3/E-AC-3 构造器与编码准备移入各自的写入包。PCM 转 Opus、AAC、AC-3 的分帧与编码调度随各自编码器落位；AAC MDCT 从 `libavcodec` 移至 `patented/aac_mdct_tx`。
- `libavformat` 保留统一入口、媒体类型组装和容器遍历；既有调用者仍可使用原公开入口。
- 受限快照的 385 条源码路径和 CLI、独立读、独立写三份编译包清单均匹配。容器及相关编解码 Wasm GC 回归通过 1468 项。

## 第 12 批游戏音频与剩余容器专用逻辑

- Funcom ISS 解码、ALP 编解码及其共用预测器归入 `pending_review`。APM/KVAG 编解码和封装、MTF 解码，以及 Argonaut ASF 读写与 ADPCM 编解码一并调整。通用 IMA 和 QuickTime 量化仍位于受限公共层。
- SWF/Nellymoser 音轨提取由待核读取包接入。DVB Opus 的 MPEG-TS 写入和首尾样本裁剪位于待核写入包。CAF 的 AC-3 声道布局和 Opus 时长校验位于待核读取包。
- MOV 的 AVC 重排序估计、HEVC CRA 索引和开放 GOP 寻址判定归入 `patented/format_decode`。门面负责读取容器和组装轨道，完整版公开入口保持兼容。
- 完整 Wasm release 构建通过。相关 Wasm GC 回归 1458 项全部通过，覆盖 SWF 默认读取器与待核适配器的 Nellymoser 分发边界。独立受限快照包含 378 条源码路径，CLI、只读和只写分别生成 11、16、11 个白名单包。待核读写包分别构建成功，构建产物不含相反方向的待核包。

## 剩余范围

- Wave64 完整读取入口复用 WAV 混合码流分派。IRCAM、SoX、NIST SPHERE、DFPWM、AIFF、ALP 和 WVE 等由 `DecodedAudio` 提供的采样转换或重采样入口仍由完整门面提供。
- VOC 和 SVX 的导出代码为 `DecodedAudio` 方法。TrueHD MAT 写入仍复用门面的 burst 写入器与 MLP 帧长解析。
- MOV、Matroska、AVI、ASF、NUT 和 MXF 的通用层需要单独按上游输入/输出格式注册表逐方向对照。本文覆盖交接列出的容器拆分及其回归验证。

## 交接注意

- 第 4–8 批的六个提交及交接文档提交 `f1942d4` 已随 `ce9b892` 推送。
- 第 9 批只格式化新增 MoonBit 文件。
