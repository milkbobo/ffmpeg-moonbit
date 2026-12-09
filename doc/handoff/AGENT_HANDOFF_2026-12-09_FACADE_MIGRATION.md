# 门面专用逻辑迁移交接（第四至第八批）

交接日期为 2026-12-09，北京时间。代码基线为 `5a3a0af`（含当日全部六个提交，**均未推送**：`6f63249`、`b60824c`、`3b29c8d`、`1145268`、`9f05a0b`、`5a3a0af`）。工程位于 `D:\project\FFmpeg-n9.0.2\moonbit`，上游对照库为 `D:\project\FFmpeg` 的 `n9.0.3`。

本文汇总 [专利交接](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md) 三组之后继续的五批门面迁移：把 `libavformat` 门面中已实现格式的专用逻辑按 [格式分发清单](../FORMAT_DISTRIBUTION.md) 第 1–4 章的归类落位到 `restricted/`、`pending_review/`、`patented/` 子包。门面公共 API 全程零破坏：所有迁出符号经 `restricted_format_exports.mbt`、`pending_format_exports.mbt`、`patented_format_exports.mbt`、`format_shared_exports.mbt` 的 `pub using`（或门面私有 `using`）保持原裸调可见。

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
5. **读写包互不依赖**：`restricted/format_decode` 与 `restricted/format_encode` 零依赖对方（CI 快照清单校验）；共享解析工具下沉 `restricted/format_shared`。`pending_review` 的读写包同样互不依赖，共享件在 `pending_review/ac3_shared`。

## 验证（每批同一套）

- `moon check --target wasm --no-render`：0 错误，警告不高于既有基线（152±）。
- `moon test libavformat restricted/format_decode restricted/format_encode restricted/format_shared pending_review/format_decode patented/format_decode --target wasm-gc --no-render`：**1379 通过 / 0 失败**（第 8 批口径）。
- CI 快照三连本地复现：`restricted/source-files.txt` 与 `git ls-files` 一致（新文件按字母序登记）；受限 CLI 构建 `.core` 清单与 `compiled-packages.txt` 一致；decode/encode 方向独立构建与各自清单一致。本五批均零差异。
- `pending_review` 读写包独立构建互不拉入对方 `.core`。

## 剩余候选（下一批可继续）

1. **restricted 读写混合大文件**：Wave64（`w64.mbt`+`w64_tags.mbt`，含标签）、IRCAM（`ircam_audio.mbt`）、SoX（`sox_audio.mbt`）、DFPWM（`dfpwm.mbt`）——按 demux/encode 分段拆分，模式同第 8 批的 MMF/MAUD。
2. **simple mux 侧**：AIFF mux（`aiff_mux.mbt`，含 `@swr` 需拆）、VOC mux（`voc_mux.mbt`，纯 `DecodedAudio` 方法整文件留门面，已确认无实体可迁）、SVX mux（同前，纯方法）。
3. **待甄别组**：`avr`/`iss`/`alp`/`maud`/`wve`/`wsd`/`nsp` 等小容器需对照 FFmpeg 上游逐个确认归类（本批已迁 AVR/MAUD/MMF/NSP）。
4. **大块通用容器层**（`mov.mbt` 3594 行、Matroska/AVI/ASF/NUT/MXF 通用解析）：属交接文档所说「通用容器写入可留门面」范畴，继续拆分前需按 FFmpeg 注册表做方向级对照，建议单独立项。

## 交接注意

- 六个提交全部在本地 master，**推送前先复核**（推送命令待尧哥确认后执行）。
- `moon fmt` 按新版规则会重排全仓近千文件（已知漂移坑），本五批**未跑全仓 fmt**；新文件为手写格式，与仓库基线一致。不要在合入前跑全仓 fmt。
- 交接文档的历史批次记录在 [专利交接](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md) 的「执行记录」三节，本文承接其后续批次。
