# 受限源码、读写隔离与发布审计交接

审计日期为 2026-12-09，北京时间。基线为 `master` 的 `44a535b`（隔离游戏音频与容器专用逻辑）。工程位于 `D:/project/FFmpeg-n9.0.2/moonbit`，移植对照为 `D:/project/FFmpeg` 的 `n9.0.3`。本轮完成代码与构建审计，下面的迁移、修复和发布工作仍待执行。分发判断沿用现有仓库规则，涉及目标市场、用途和方向的授权结论以分发清单中的证据为准。 [项目约定](../../AGENT.md) · [格式分发清单](../FORMAT_DISTRIBUTION.md)

本文汇总已实现代码的遗漏。历史迁移结果和真正尚未实现的编解码功能见原有交接。 [门面迁移交接](AGENT_HANDOFF_2026-12-09_FACADE_MIGRATION.md) · [容器迁移交接](AGENT_HANDOFF_2026-12-09_CONTAINER_MIGRATION.md) · [专利资料与未移植功能](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md)

## 优先修复受限源码快照

四个游戏音频解码器已进入受限源码白名单，对应容器读取已放在 `pending_review/format_decode`。按现有归类，将这四个实际解码实现迁入 `pending_review/audio_decode`，更新完整版的导出与调用，再从受限源码白名单移除原路径。保留公开 API 和原有播放入口。 [源码白名单](../../restricted/source-files.txt) · [完整版导出](../../libavcodec/still_image/exports.mbt) · [播放分派](../../libavformat/playback.mbt)

| 功能 | 当前实现 | 已在待核包的读取入口 |
| --- | --- | --- |
| RSD RADP IMA ADPCM 解码 | [adpcm_ima_rad.mbt](../../restricted/audio_decode/adpcm_ima_rad.mbt) | [rsd.mbt](../../pending_review/format_decode/rsd.mbt) |
| Loki SMJPEG IMA ADPCM 解码 | [adpcm_ima_smjpeg.mbt](../../restricted/audio_decode/adpcm_ima_smjpeg.mbt) | [smjpeg_audio.mbt](../../pending_review/format_decode/smjpeg_audio.mbt) |
| Pro Pinball Cunning IMA 解码 | [adpcm_ima_cunning.mbt](../../restricted/audio_decode/adpcm_ima_cunning.mbt) | [pp_bnk.mbt](../../pending_review/format_decode/pp_bnk.mbt) |
| Gremlin GDV DPCM 解码 | [gremlin_dpcm.mbt](../../restricted/audio_decode/gremlin_dpcm.mbt) | [gdv_audio.mbt](../../pending_review/format_decode/gdv_audio.mbt) |

受限版 JPEG／PNG 静帧 MP4 的通用构造器固定写入 `avc1` 兼容品牌。按实际轨道选择品牌，或由调用方提供品牌。回归检查应验证 JPEG／PNG 静帧输出的 `ftyp` 和轨道格式，并保留 AVC 输出的既有识别行为。 [静帧调用点](../../restricted/format_encode/mp4_still_mux.mbt) · [`mp4_video_document`](../../restricted/format_encode/mp4_box_core.mbt) · [完整版视频调用点](../../patented/format_encode/mp4_video_mux.mbt)

## 拆除只读构建的编码依赖

`patented/mpeg12_decode` 为两个 IDCT 调用导入整个 `libavcodec`。在空目录单独编译这个解码包得到 65 个 `.core`，包含 `patented/audio_encode`、`pending_review/ac3_encode`、`pending_review/opus_encode` 等。`restricted/shared` 已提供同名的 `ff_simple_idct_put_int16_8bit` 和 `ff_simple_idct_add_int16_8bit`。先让 MPEG-1/2 解码直接引用公共实现，再独立构建并验证 MPEG-1/2 解码回归和包闭包。 [MPEG-1/2 依赖](../../patented/mpeg12_decode/moon.pkg) · [IDCT 调用点](../../patented/mpeg12_decode/mpeg12_dec_mc.mbt) · [公共 IDCT](../../restricted/shared/idct.mbt)

`patented/format_decode/video_packet` 经 `mpeg12_decode` 继承上述依赖，基线独立构建得到 66 个 `.core`。它还直接依赖 HEVC／AV1 双向包，`h264_raw` 直接依赖 H.264 双向包。分别核对这些读取入口实际调用的分包、码流解析和参数计算，将读取所需逻辑下沉到读取或公共包后复验。编码器内部对重建核的复用是独立的设计约束。 [video_packet 依赖](../../patented/format_decode/video_packet/moon.pkg) · [h264_raw 依赖](../../patented/format_decode/h264_raw/moon.pkg) · [视频目录归类](../FORMAT_DISTRIBUTION.md)

## 完整版中的容器归位清单

保留 `libavformat` 的公共入口、轨道组装与通用容器遍历。将下表中的专用实现和实际字节处理按方向归位。`DecodedAudio::to_*` 方法继续由类型所属包公开，内部调用迁移后的写入实现。

| 方向 | 已实现的剩余工作 | 建议归位 |
| --- | --- | --- |
| 游戏容器写入 | CRI ADX 写头、补齐和结束标记；Nintendo AST 的 `STRM`／`BLCK` 写入；Loki SMJPEG PCM 的 `sndD` 等块写入；Argonaut CVG 写头、校验与载荷。目前前三项在门面，CVG 在待核读取包。 [ADX](../../libavformat/adx_demux.mbt) · [AST](../../libavformat/ast_audio.mbt) · [SMJPEG](../../libavformat/smjpeg_audio.mbt) · [CVG](../../pending_review/format_decode/dcstr_musx_cvg_demux.mbt) | `pending_review/format_encode` |
| 视频读取 | MXF 的 H.264／HEVC NAL 与关键帧判定；TS 的 VP9／AV1 关键帧判定；AVI 的 H.264 Annex B 首包识别；FLV 的 H.264／HEVC 有符号 24 位组成时间偏移读取。FLV 视频标签头已有独立解析器。 [MXF](../../libavformat/mxf_demux.mbt) · [TS](../../libavformat/playback_ts.mbt) · [AVI](../../libavformat/avi_demux.mbt) · [FLV 门面](../../libavformat/flv_av.mbt) · [FLV 视频头](../../patented/format_decode/flv_video.mbt) | `patented/format_decode` 或对应的专用读取子包 |
| AAC 容器读取 | WAV／Wave64 的 ADTS 与裸帧识别、配置合成；AVI 的 AAC 重分帧与配置合成；CAF 的 AAC 包时长校验。 [WAV／Wave64](../../libavformat/wav.mbt) · [AVI](../../libavformat/avi_demux.mbt) · [CAF](../../libavformat/caf.mbt) | `patented/format_decode`。保留门面的容器索引和类型转换 |
| 待核音频读取 | FLV 的 AC-3／E-AC-3 帧大小、类型和时长判定，以及 Nellymoser 的采样率与块时长；RealMedia 的 Cook／ATRAC3 `genr` 去交织及所需轨道参数。`genr` 是两种载荷共用的去交织，需保留两种路径的回归。 [FLV](../../libavformat/flv_audio.mbt) · [RealMedia 载荷](../../libavformat/realmedia_packets.mbt) · [RealMedia 轨道头](../../libavformat/realmedia_header.mbt) | `pending_review/format_decode`，通用轨道遍历留门面 |
| Opus 封装 | Matroska A/V 门面直接写入 Opus 专用 80 ms `SeekPreRoll`，独立 Opus 写入器也实现了该规则。DVB Opus 载荷读写已在待核包，PMT 的 Opus 描述符仍在 `patented` 的 TS 读写包。 [Matroska A/V](../../libavformat/mkv_av_mux.mbt) · [独立 Opus 写入](../../pending_review/format_encode/webm_opus_write.mbt) · [TS 读取](../../patented/format_decode/mpegts.mbt) · [TS 写入](../../patented/format_encode/ts_mux.mbt) | Matroska 专用写入归待核写入包。按 Opus 整组开关时，将 Opus 描述符按方向提取，通过 TS 容器接入 |

## 分发清单与发布交接

- WMA v1 已有可用编码器和与 FFmpeg 逐字节对照的测试。分发清单只登记了 v2 编码，应补记 v1 的实际能力。 [编码实现](../../restricted/audio_encode/wma_encode.mbt) · [测试](../../restricted/audio_encode/wma_encode_wbtest.mbt) · [格式分发清单](../FORMAT_DISTRIBUTION.md)
- Sony OMA 读写都在受限快照外。分发清单分别登记了可分发的 ATRAC3／ATRAC3plus OMA 重封装和待核的 OMA 容器，需要明确各条目覆盖的读写路径。Cryo APC 已被清单明确允许受限读取，本次未列为迁移项。 [OMA 实现](../../libavformat/oma.mbt) · [分发清单](../FORMAT_DISTRIBUTION.md)
- 当前 CI 已从白名单生成临时源码快照并独立构建。审计时本地和 `origin` 无 tag，仓库内也未找到受限 npm 包配置或 `npm pack` 内容校验流程。先处理受限白名单问题，再从审查后的快照生成独立源码提交，让受限 tag 指向该快照提交。核对 `git archive` 与 `npm pack --dry-run` 的实际文件清单，并随包附上适用的许可证和上游声明。 [快照 CI](../../.github/workflows/moonbit.yml) · [项目发布约定](../../AGENT.md) · [源码分发政策](../../LICENSE.md)

## 验证基线与验收

基线实际核对了 378 个受限源码路径，独立快照的 CLI、只读、只写构建分别生成 11、16、11 个 `.core`，路径逐项匹配白名单。相关包的 Wasm GC 回归有 1,401 项通过。最后一轮重新跑了 FLV A/V 与 Matroska Opus 重封装定向测试，共 10 项通过。移植署名脚本检查了其覆盖的 51 个文件。白名单通过只验证当前记录与实际构建一致，这正是四个已列入白名单的解码器能够通过 CI 的原因。 [CI 命令与包清单比对](../../.github/workflows/moonbit.yml) · [署名检查](../../scripts/check_port_notices.py)

1. 优先迁出四个受限解码器，修正静帧 MP4 品牌。复验完整版的对应公开入口，并从独立快照重新执行受限 CLI、只读和只写三次 Wasm 构建。根据实际变化更新源码和 `.core` 白名单。
2. 切断 `mpeg12_decode` 对 `libavcodec` 的依赖。分别用空的构建输出目录编译 `patented/mpeg12_decode`、`patented/format_decode/video_packet` 和 `patented/format_decode/h264_raw`，逐项验收生成的包。第一步应消除通过 `libavcodec` 拉入的音频编码包，视频读取包自身的双向依赖另行验收。
3. 按表迁移容器读写逻辑，使用现有测试覆盖播放、重封装和公开入口。对于写入迁移，比较输出容器头、包时长和重封装后的码流与原行为。补齐分发清单后，核对最终 Git 快照与 npm 源码包内容。

## 执行进度（2026-12-09 后续会话）

### 已完成：验收第 1 条（提交 `8987c6f`）

- 四个解码器迁入 `pending_review/audio_decode`（`adpcm_ima_rad`、`adpcm_ima_smjpeg`、`adpcm_ima_cunning`、`gremlin_dpcm`），文件头标注 `// Moved to pending_review/audio_decode on 2026-12-09.`。`pending_review/audio_decode/imports.mbt` 增补 `adpcm_ima_expand`/`adpcm_ima_expand_multiply`（两文件仍用受限公共层的 IMA 展开）。
- 完整版导出：`libavcodec/still_image/exports.mbt` 四个符号从 `@audio_decode` 块移到 `@pending_audio_decode` 块；根桥 `libavcodec/still_image_exports.mbt`、`libavformat/playback.mbt`（RSD/SMJPEG/PP-BNK/GDV 分派）与 `wasm_probe` 表面零改动。
- `restricted/source-files.txt` 移除四条路径，378 → 374，与 `git ls-files -- restricted` 逐项一致；`compiled-packages.txt` 无需改动。
- 静帧 MP4 品牌：`mp4_video_document` 新增 `brands~` 参数（默认 `isom/iso2/avc1/mp41`），`mp4_still_mux` 按样本条目选 `isom/iso2/mp41`。回归在 `libavformat/container_codec_matrix_realdata_test.mbt`：JPEG/PNG 断言 `ftyp` 主品牌与兼容品牌不含 `avc1`，新增用例断言 H.264 输出仍写 `avc1`。
- 分发清单第 5.2 章 `pending_review/audio_decode` 行补记 RADP/SMJPEG APCM/PP-BNK/GDV DPCM。

### 已完成：验收第 2 条前半（提交 `b74a8e1`、`80b2272`）

| 包 | 基线 `.core` | 现在 | 处理 |
| --- | --- | --- | --- |
| `patented/mpeg12_decode` | 65 | 5 | 两个 IDCT 调用改引 `restricted/shared` 同名实现，`moon.pkg` 不再导入 `libavcodec` |
| `patented/format_decode/h264_raw` | 37 | 15 | `h264_hevc_config.mbt` 整文件下沉 `patented/video_shared`（只走共享 SPS 解析器），`format_decode` 用 `pub using` 继续导出；`h264_raw` 改导 `video_shared` |
| `patented/format_decode/video_packet` | 66 | 23 | 仅因上游 `mpeg12_decode` 修复而下降，自身双向依赖未动 |

- `mpeg12_decode` 现有闭包：`mpeg12_decode`、`restricted/shared`、`g722_dsp_v128`、`mpegaudiodsp_v128`、`ttadsp_v128`（后三者随 `shared` 的 SIMD 导入），不再出现任何 `*_encode`。
- `h264_raw` 现有闭包 15 个，已无 `format_decode`、`pending_review/audio_decode`、`ac3_shared`、`opus_shared`；余下为 `patented/h264` 及其 SIMD（编码器复用的双向包）。
- 验证：`moon check --target wasm` 0 errors（223 warnings，与改动前一致）；`patented/video_shared` 35/35、`patented/format_decode` 5/5、`patented/mpeg12_decode` 3/3、`libavformat` 1374/1374；受限快照 CLI/只读/只写 11/16/11 逐项匹配；署名检查 51 个文件通过。

### 已完成：视频读取包的双向依赖（提交 `17ba32f`）

| 包 | 基线 `.core` | 现在 | 处理 |
| --- | --- | --- | --- |
| `patented/format_decode/video_packet` | 66 | 13 | HEVC 访问单元分组整文件迁入 `patented/video_shared/hevc_au.mbt`（连 `hevc_is_irap`/`hevc_is_idr`/`hevc_ceil_log2` 三个帮手）；AV1 序列头解析从 `av1.mbt` 抽成 `video_shared/av1_seq.mbt`（`Av1SequenceParameters`、`av1_leb128`、颜色配置、OBU 遍历、`av1_parse_sequence_header`）；两个双向包依赖删除 |

- `hevc`、`av1` 各以 `pub using @video_shared` 继续导出原符号，`hevc_slice.mbt` 与 av1 编解码器改用公共包实现；`libavcodec/patented_exports.mbt`、`wasm_probe` 表面与 `libavformat` 调用点零改动。
- `video_packet` 现有闭包只剩 `video_shared`、`video_decode`、`mpeg12_decode` 与 VP9 解码 SIMD。
- `h264_raw` 维持 15 个：访问单元分组要与解码器共用切片头指纹，`H264SliceHeader`/`ff_h264_decode_slice_header` 位于 `h264_slice.mbt`（解码器核心），按审计「编码器内部对重建核的复用是独立的设计约束」保留双向包依赖。
- 验证：`moon check --target wasm` 0 errors；`patented/hevc` 204/204、`patented/av1` 27/27、`patented/video_shared` 35/35、`patented/format_decode` 5/5、`libavformat` 1374/1374；署名检查 51 个文件通过。

### 已完成：容器归位表第 1 行（游戏容器写入）

| 实体 | 原位置 | 现位置 |
| --- | --- | --- |
| CRI ADX 头（54 字节）与结束块 | `libavformat/adx_demux.mbt` 的 `DecodedAudio::to_adx` | `pending_review/format_encode/game_container_write.mbt` 的 `adx_write_container` |
| Nintendo AST `STRM`/`BLCK` 写入 | `libavformat/ast_audio.mbt` | 同文件的 `ast_write_container`（带本地 round-to-nearest-even 量化，字节不变） |
| Loki SMJPEG `_SND`/`sndD` 写入 | `libavformat/smjpeg_audio.mbt` | 同文件的 `smjpeg_pcm_write` |
| Argonaut CVG 头、校验和与载荷 | `pending_review/format_decode/dcstr_musx_cvg_demux.mbt` | 同文件的 `av_argo_cvg_mux`（读取包不再持有写入器） |

- 三个 `DecodedAudio::to_*` 方法留在门面（类型归属门面，方法不能跨包）：保留原有的声道/采样率校验与 `@swr` 转换，ADX 仍在门面调用 `@libavcodec.encode_adx_blocks`，其余把参数交给写入包。错误文本原样透传。
- SMJPEG 文件签名下沉 `pending_review/shared/smjpeg_shared.mbt`，读包用 `pub using @pending_shared` 继续导出，写包直接引用，两个方向包互不依赖。
- `libavformat/pending_format_exports.mbt` 新增 `@pending_format_encode` 导出块，`av_argo_cvg_mux` 从读包块移入，公开入口名不变。
- 验证：`moon check --target wasm` 0 errors；`libavformat` 1374/1374（含 ADX/AST/SMJPEG/CVG 与 FFmpeg 样本的逐字节回环）、`pending_review/format_encode` 2/2、`pending_review/format_decode` 3/3；两个方向包独立构建闭包互不包含对方；署名检查 51 个文件通过。

### 已完成：容器归位表第 2 行（视频读取）

| 实体 | 原位置 | 现位置 |
| --- | --- | --- |
| FLV H.264／HEVC 有符号 24 位组成时间偏移 | `libavformat/flv_av.mbt` | `patented/format_decode/flv_video.mbt` 的 `flv_video_cts` |
| AVI H.264 Annex B 首包识别 | `libavformat/avi_demux.mbt` | `patented/format_decode/avi_video.mbt` 的 `avi_h264_annexb_payload` |
| MXF 首个 VCL NAL 关键帧判定（H.264／HEVC）与 MPEG-1/2 图像类型 | `libavformat/mxf_demux.mbt` 的 `mxf_is_keyframe` | `patented/format_decode/video_packet/video_keyframe.mbt` 的 `mxf_essence_keyframe` |
| TS 的 H.264 IDR、HEVC IRAP 判定 | `patented/format_decode/h264_hevc_probe.mbt` | 同上的 `ts_h264_is_idr`、`ts_hevc_is_irap` |
| TS 的 VP9／AV1 关键帧判定 | `libavformat/playback_ts.mbt` 直接调 `@libavcodec` | 同上的 `ts_video_keyframe` |

- TS 视频包的关键帧规则集中到 `ts_video_keyframe`：H.264 查 IDR、HEVC 查 IRAP、VP9 用 `patented/video_decode` 的帧头解析、AV1 用新增的 `patented/video_shared` 的 `av1_frame_is_keyframe`。MPEG-1/2 仍取解复用器自身的 `is_keyframe`，这段索引数据留门面。
- AV1 帧类型读取放进共享包而不是 `patented/av1`：`av1_frame_is_keyframe` 只读 `uncompressed_header` 的头两个字段（reduced still-picture 序列恒为关键帧、`show_existing_frame` 与解码器解析一致按帧类型 0 处理、其余看 `frame_type == KEY_FRAME`）。`video_packet` 闭包维持 13 个 `.core`，没有把 AV1 编解码包拉回读取侧，此前「删除两个双向包依赖」的结论不被回退。
- `patented/format_decode` 只剩 `hevc_hvcc_paramsets`、`hevc_is_annexb` 两个纯码流帮手，不再持有任何关键帧判定。
- 回归：`patented/format_decode/video_packet` 新增 `video_keyframe_wbtest.mbt`（H.264 IDR／非 IDR、HEVC IRAP／TRAIL、MXF 首个 VCL NAL 与「其余编解码一律关键帧」）；`libavformat/codec_headers_wbtest.mbt` 新增 VP9（IVF 参考流首帧）与 AV1（WebM 首帧／次帧）的 TS 规则用例。
- 验证：`moon check --target wasm` 0 errors（223 warnings，与改动前一致）；`libavformat` 1375/1375、`patented/format_decode` 5/5、`patented/format_decode/video_packet` 5/5、`patented/video_shared` 35/35、`patented/av1` 27/27；`video_packet` 独立构建 13 个 `.core`；署名检查 51 个文件通过。

### 已完成：容器归位表第 3 行（AAC 容器读取）

| 实体 | 原位置 | 现位置 |
| --- | --- | --- |
| WAV／Wave64 的 ADTS 与裸帧（RAW_AAC1）识别、ADTS 重分帧 | `libavformat/wav.mbt` 的 `wav_read_header` 分支 | `patented/format_decode/container_aac_read.mbt` 的 `wav_aac_layout` |
| WAV／AVI 的 AudioSpecificConfig 合成 | `libavformat/wav.mbt` 与 `libavformat/playback_adts.mbt` 直接调 `@libavcodec.ff_adts_header_parse_buf` + `ts_adts_to_asc` | 同文件的 `adts_frame_asc` |
| CAF 的 AAC 包时长校验 | `libavformat/caf.mbt` 的内联取模判断 | 同文件的 `caf_check_aac_packet` |

- `wav_aac_layout` 一次返回 `(track, asc, raw_whole)`：ADTS 头可解析时把数据块交给 `av_adts_open` 重分帧，并用首帧头合成 ASC；`RAW_AAC1` 无 ADTS 头时整块仍是一包。AVI 的 `adts_open(for_playback=true)` 与 SBR/PS 呈现分析、WAV 的容器索引与类型转换都留在门面。
- 新增 `container_aac_read_wbtest.mbt`：ASC 合成、带偏移的 ADTS 重分帧、无 ADTS 头的 RAW_AAC1 分支、CAF 时长校验。`libavformat` 的 WAV/ADTS、AVI、CAF 用例保持原状。
- 验证：`moon check --target wasm` 0 errors；`libavformat` 1375/1375、`patented/format_decode` 10/10；署名检查 51 个文件通过。

### 已完成：容器归位表第 4 行（待核音频读取）

| 实体 | 原位置 | 现位置 |
| --- | --- | --- |
| FLV 的 AC-3／E-AC-3 帧大小、bitstream_id 类型与时长 | `libavformat/flv_audio.mbt` | `pending_review/format_decode/flv_audio_read.mbt` 的 `flv_dolby_parameters` |
| FLV 的 Nellymoser 采样率与块时长 | `libavformat/flv_audio.mbt` | 同文件的 `flv_nellymoser_parameters` |
| RealMedia 的 `genr` 参数校验与子包落位 | `libavformat/realmedia_header.mbt`、`realmedia_packets.mbt` | `pending_review/format_decode/realmedia_genr.mbt` 的 `rm_check_genr_params`、`rm_deinterleave_genr` |

- `genr` 是 Cook 与 ATRAC3 共用的去交织：落位公式只写一份，通过 `read_full(dest_offset, size)` 回调承接 I/O；轨道状态、序列头记账与通用遍历留在门面。错误文本逐字保持原样。
- 新增 `flv_audio_read_wbtest.mbt`（Nellymoser 四种速率、残块、AC-3 头错误）与 `realmedia_genr_wbtest.mbt`（整除校验、y=0/1/2 三行落位）。`libavformat` 的 Cook 端到端解码与 Nellymoser 用例保留；尚未找到 ATRAC3 载荷的端到端素材，只有共享落位公式的单元回归。
- 验证：`moon check --target wasm` 0 errors（225 warnings）；`libavformat` 1375/1375、`pending_review/format_decode` 8/8；署名检查 51 个文件通过。

### 已完成：容器归位表最后一行（Opus 封装，提交 `c93c904`）

| 实体 | 原位置 | 现位置 |
| --- | --- | --- |
| PMT 的 DVB Opus 扩展描述符（0x7F／0x80 通道配置）读取 | `patented/format_decode/mpegts.mbt` 的 `ts_parse_descriptors` 0x7F 分支 | `pending_review/opus_shared/ts_pmt.mbt` 的 `ts_opus_descriptor_config` |
| PMT 的 DVB Opus 扩展描述符合成 | `patented/format_encode/ts_mux.mbt` 的内联 4 字节 | 同上 `ts_pmt.mbt` 的 `ts_opus_pmt_descriptor` |
| Opus 专用 80 ms `SeekPreRoll`（0x56BB） | `libavformat/mkv_av_mux.mbt` 的内联写入 | `pending_review/format_encode/webm_opus_write.mbt` 的 `webm_opus_seek_preroll`，独立 Opus 写入器与 A/V Matroska 门面共用 |

- 描述符读写成对落 `pending_review/opus_shared`（Opus 整组共享层）：`patented/format_encode` 不能反向依赖 `pending_review/format_encode`（现有依赖是待核写侧引专利 TS 写入器），读写两方向共用一份布局定义；patented 的 TS 读写包各加 `opus_shared` 导入接入。
- `av_ts_mux_opus`（待核 TS 写入）经 `audio_opus_config: Some(channels)` 复用同一合成，行为不变。
- 验证：`moon check --target wasm` 0 errors（225 warnings，与基线一致）；`opus_shared` 6/6（新增描述符读写往返用例）、`patented/format_decode` 10/10、`patented/format_encode` 1/1、`pending_review/format_encode` 2/2、`pending_review/format_decode` 8/8、`libavformat` 1375/1375（含 TS Opus 读→写→读往返与 Matroska Opus 重封装）；空目录独立构建：`patented/format_decode` 28 个 `.core`（新增 `opus_shared`，无任何 `*_encode`）、`patented/format_encode` 17、`pending_review/format_encode` 19、`pending_review/format_decode` 23；署名检查 51 个文件通过。

### 已完成：分发清单补记（提交 `fad8bbb`）

- WMA：第 1.2 章 WMA v1/v2 行改「解码 + v1/v2 编码」，`restricted/audio_encode/` 行补 `WMA v1/v2`（`wma_encode_wbtest.mbt` 已有与 FFmpeg wmav1 逐字节对照的测试）；第 5.2 章 `audio_{decode,encode}` 与 WMA v1/v2 归位行口径本就一致，未动。
- OMA：ATRAC3/ATRAC3plus 行改「读取 + 写入（OMA 容器重封装）」，写明读侧 7 种 codec 识别、写侧 5 种重封装；第 4 章待核容器行注明 oma 的读写实现都在门面、未入受限快照，所载编码按各自条目归类。

### 已完成：发布侧本地核对

- 白名单一致性复验通过（374 路径与 `git ls-files -- restricted` 逐项一致；Windows 本地需 `--strip-trailing-cr`，CI 的 Linux diff 无此问题）。按 CI 步骤复现快照：381 个文件 = 374 白名单 + `moon.mod`、`LICENSE.md`、`LEGAL.md`、`COPYING.LGPLv2.1`、`COPYING.LGPLv3`、`doc/FORMAT_DISTRIBUTION.md` + 根 `README.md`。
- 在快照内模拟「独立源码提交」：`git init` + 提交后 `git archive` 导出清单与快照 381 个文件一致；`npm pack --dry-run`（`files: ["**"]`）连同起草的 `package.json` 共 382 个文件与 archive 一致；374 个受限文件与工作区逐字节一致（`cmp` 全量），署名检查覆盖的 15 个 `restricted/` 文件全部在快照内，LICENSE/LEGAL/COPYING 齐全。核对产物只在 `.scratch/release_check_20261209/`，`package.json` 草稿未入主仓。
- 剩余动作需要发布授权：定受限 npm 包名与版本号，把审查后的快照生成为孤儿提交，受限 tag 指向该提交；包名与版本未定前，`package.json` 保持核对草稿。

### 已完成：受限快照孤儿提交与 tag（tag `restricted-source-9.0.3` → 提交 `70ddff1`）

- 快照改用 `git archive master` 生成（git 入库形态、LF，与 CI 的 Linux 快照同源；上一节核对版取自 Windows 工作区 tar，为 CRLF 版）：374 白名单路径 + 模块级文件 + 根 `README.md`，孤儿提交 `3bce7bb` 共 381 个文件，提交信息注明基线 `master` 哈希与仅源码发布政策。
- 其上追加 npm manifest 提交 `70ddff1`（`ffmpeg-moonbit-restricted@9.0.3`，`files: ["**"]`），tag `restricted-source-9.0.3` 指向该提交（仓库此前无任何 tag）。复验：`git archive restricted-source-9.0.3` 382 个文件与 npm pack 清单完全一致（源码 381 + `package.json`）；npm 包压缩包 988.2 kB / 解包 3.6 MB。
- tag 已随 `master`（`44a535b..286b6c0`）推送 `origin`。npm 包名沿用草稿默认 `ffmpeg-moonbit-restricted`、版本 `9.0.3`；改名或改版只需重打 tag 强推。`npm publish` 本身待账号凭证与明确指令。
- 注意：tag 树不含 `.github/workflows/`（白名单本就不含 CI 配置），因此 tag push 不触发 GitHub Actions；tag 内容的验证覆盖来自 `master` push 的全量 CI（其中受限快照三连构建每次都跑），发布前确认对应 `master` 提交的 CI 通过即可。

### 本轮提交序列

| 提交 | 内容 |
| --- | --- |
| `8987c6f` | 迁出受限快照的游戏音频解码、修正静帧 MP4 品牌 |
| `b74a8e1` / `80b2272` / `750b088` | 切断 MPEG-1/2 对 `libavcodec` 的依赖、H.264/HEVC 容器参数下沉、进度记录 |
| `17ba32f` / `37e9439` | HEVC/AV1 读取侧解析下沉、双向依赖收敛记录 |
| `81dec29` | 游戏容器写入迁入待核写入包 |
| `6458a81` | FLV 组成时间偏移与 AVI Annex B 首包识别 |
| `64ca6a3` | MXF 与 TS 的视频关键帧判定 |
| `afb2054` | AAC 容器读取的识别与配置合成 |
| `f1d17df` | FLV 与 RealMedia 的待核音频读取 |
| `c93c904` | Opus 的 PMT 描述符与 MKV SeekPreRoll 移入 Opus 组 |
| `fad8bbb` | 分发清单补记 WMA v1 编码与 OMA 读写路径 |

全部在本地 `master`，尚未推送。

### 未完成（下一步）

1. `npm publish` 待 npm 账号凭证与明确指令；发布前按同法复验 `npm pack --dry-run` 清单（tag 树与压缩包清单已核验一致）。
2. 分发落地时按 [AGENT.md 发布约定](../../AGENT.md)为每次分发使用对应审查快照的 tag。

## 2026-12-10 续办与回审

- 基线 `3ab95ca`。上面各容器归位已有提交，`master` 与 `origin/master` 一致。E-AC-3 最新进展见对应交接的「续办结果」，早期差异记录保留为排查历史。本轮重新运行了 AC-3／E-AC-3 编码包的 16 项测试。 [E-AC-3 交接](AGENT_HANDOFF_2026-12-09_EAC3_ENCODE.md)
- 完成剩余的 H.264 裸流读取隔离。把切片头 parser、访问单元分组及解码器共用的访问单元比较移到 `patented/video_shared`。原 H.264 公开符号通过重导出保留。独立 Wasm release 构建从 15 降至 7 个 `.core`，产物包括读取入口、视频公共包、`libavutil` 及其受限公共依赖。 [裸流依赖](../../patented/format_decode/h264_raw/moon.pkg) · [分组](../../patented/video_shared/h264_access_unit.mbt) · [切片头](../../patented/video_shared/h264_slice.mbt)
- 修复 MXF 关键帧识别的 12 个 NAL 扫描上限。以前，当 IDR 前有 13 个非 VCL NAL 时会漏标。现在扫描到首个受支持的 VCL NAL 或输入末尾，并测试长前缀后的 IDR 与非 IDR。 [实现](../../patented/format_decode/video_packet/video_keyframe.mbt) · [回归](../../patented/format_decode/video_packet/video_keyframe_wbtest.mbt)
- 本地对照树位于 FFmpeg `n9.0.3` 的 `76c070aa05`。回核了 H.264 Annex B 分帧、MXF 读侧索引、RealMedia `genr` 去交织和 TS 的 E-AC-3／Opus 类型与描述符路径。H.264 现有访问单元分组规则随迁保留。测试通过 229 项 H.264、42 项视频公共和裸流相关用例、1,421 项容器与命令行用例，以及 16 项 Dolby 编码用例。
- 全仓 Wasm 类型检查和 release 构建通过，移植署名检查覆盖的 51 个文件通过。远端 `restricted-source-9.0.3` 仍指向 `70ddff1`。重新从该 tag 导出归档，受限 CLI、只读、只写构建分别匹配 11、16、11 个白名单包，`npm pack --dry-run` 的 382 个路径与 tag 树逐项一致，当前主分支的 `restricted/` 与 tag 树内容一致。npm 发布仍待授权。
