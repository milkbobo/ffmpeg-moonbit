# 受限白名单功能完整性审计

核对日期为 2026-12-10。主分支基线为 `fb6d351`，受限发布 tag 为 `restricted-source-9.0.3`（`70ddff1`）。本文核对现有源码、库入口、命令行和容器读写的覆盖。专利和授权分类沿用仓库当前分发清单。 [分发清单](FORMAT_DISTRIBUTION.md) · [项目约定](../AGENT.md) · [已完成的上轮迁移](handoff/AGENT_HANDOFF_2026-12-09_DISTRIBUTION_AUDIT.md)

## 结论

**受限源码快照和方向隔离已做好，受限产品的功能覆盖仍不完整。** 374 条白名单路径已经全部进入 tag，tag 的 `restricted/` 与主分支逐文件一致。受限 CLI、只读库和只写库各自能从这份快照独立构建。实际缺口主要在高级入口、容器层和命令行接线。例如，FLAC、MP3 和 WMA 的音频核心在白名单里，但其完整版文件封装功能和统一命令行并未随核心进入受限快照。 [源码白名单](../restricted/source-files.txt) · [验证工作流](../.github/workflows/moonbit.yml)

## 源码、编译与可用入口

| 层级 | 验证结果与实际范围 |
| --- | --- |
| 源码 tag | 374 个受限路径。加上模块元数据、文档、许可和 npm manifest 共 382 个文件。tag 的受限源码与主分支一致。 [源码清单](../restricted/source-files.txt) |
| 受限 CLI | 11 个 `.core`，包含文件系统依赖、图像读写、整数 WAV 读写及共享件。没有加载 `audio_decode`、`audio_encode`、`format_decode`、`format_encode` 四个库包。 [CLI 编译清单](../restricted/compiled-packages.txt) |
| 只读库 | 16 个 `.core`。根包为 `image_decode`、`audio_decode`、`wav_decode`、`format_decode`，其余是共享及读取所需 DSP。 [只读清单](../restricted/decode-packages.txt) |
| 只写库 | 11 个 `.core`。四个根包分别是 `image_encode`、`audio_encode`、`wav_encode`、`format_encode`。 [只写清单](../restricted/encode-packages.txt) |
| CLI 可执行功能 | `probe`、`decode` 接受 PNG、QOI、PNM 和 RIFF/WAVE 整数 PCM。`encode-image` 接受 PNG、QOI。`encode-wav` 写整数 PCM。APNG 库支持多帧，CLI 没有单独的多帧导入、逐帧导出或 APNG 编码命令。 [CLI 实现](../restricted/cli/cli.mbt) |
| npm 包 | `ffmpeg-moonbit-restricted@9.0.3` 的 tag 提供 MoonBit 源码。仓库发布约定是精简版编译 WASM 发 npm、完整版仅发源码；只读、只写和 CLI 三组构建仍由下游按需执行。 [发布交接](handoff/AGENT_HANDOFF_2026-12-09_DISTRIBUTION_AUDIT.md) · [发布政策](../LICENSE.md) |

## 音视频编解码与字幕

下表按库包和真实入口记录方向。文件格式能否自动探测、播放、导出，要继续看下一节的容器与门面。

| 功能组 | 已进受限快照 | 仍缺或需注明的方向 |
| --- | --- | --- |
| 双向图像 | PNG/APNG、QOI、PNM/PAM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、baseline JPEG/MJPEG、DEFLATE。 | CLI 只覆盖上表列出的子集。TIFF、JPEG 等按实现支持的压缩方式和 profile 使用。 [图像读取包](../restricted/image_decode) · [图像写入包](../restricted/image_encode) |
| 图像仅读 | JPEG-LS、JPEG 2000 Part 1、DDS/DXT 等。 | 如需编码，属于新增实现。ICO 是另一项不完整迁移，见容器表。 [图像读取包](../restricted/image_decode) |
| 双向无损与采样 | FLAC、ALAC、WavPack、TTA、QOA、DFPWM；G.711、G.722、G.726、GSM 06.10/WAV49 相关核心；PCM 与 Blu-ray LPCM、S302M、DAUD 等已支持的方向。 | 物理库能处理这些采样或码流，多数没有受限 CLI 入口。DVD LPCM 及各载体按实际提供的方向使用，Blu-ray LPCM 与 S302M 的完整 TS 封装仍在完整版。 [音频读取包](../restricted/audio_decode) · [音频写入包](../restricted/audio_encode) · [S302M TS 写入](../libavformat/s302m_mux.mbt) · [Blu-ray LPCM TS 写入](../libavformat/bluray_lpcm_mux.mbt) |
| 有损双向核心 | MP2、MP3、Vorbis、WMA v1/v2、SBC/mSBC、经典 aptX。Vorbis 编码按现有清单标为实验性。 | MP1 在快照里只有解码；分发清单的 MP1/MP2/MP3 合并行易被理解为 MP1 也有编码。受限 README 还把 WMA 编码只写成了 v2，v1 实际已经存在。 [MP2 编码](../restricted/audio_encode/mpa_encode.mbt) · [MP3 编码](../restricted/audio_encode/mp3_encode.mbt) · [WMA v1/v2](../restricted/audio_encode/wma_encode.mbt) · [受限 README](../restricted/README.md) |
| ADPCM／DPCM | MS、IMA WAV、Yamaha、QuickTime IMA、SWF、Westwood IMA 等已有的通用解码/编码分支及 RoQ DPCM 双向路径。其他已纳入读取的变体包括 Dialogic OKI、Creative、Duck DK3/DK4、Sierra SOL、DERF/WADY、Xan。 | 每个变体的方向以实际入口为准。RADP、SMJPEG APCM、PP-BNK 与 GDV 已迁到待核组。 [ADPCM 读取](../restricted/audio_decode/adpcm.mbt) · [ADPCM 写入](../restricted/audio_encode/adpcm_wav_encode.mbt) · [待核现状](FORMAT_DISTRIBUTION.md#52-待核目录pending_review排除在受限快照外) |
| 音频仅读或以读为主 | G.723.1、Speex、MACE、APE、Shorten、Musepack SV7/SV8、MLP/TrueHD、DSD/DST、WMA Pro/Lossless/Voice、MSN Siren、RealAudio 14.4/28.8。 | 解码已纳入。容器写入和生成新码流是不同能力，例如 TrueHD 已有 MAT 重封装，但该写入路径仍在完整版。Siren 核心已迁，Vivo 容器入口仍在完整版。 [读取包](../restricted/audio_decode) · [Vivo 容器](../libavformat/vivo_demux.mbt) · [MAT 写入](../libavformat/spdif_mat.mbt) |
| 文本字幕及裸视频 | SRT、WebVTT 读写，Y4M 读写，以及 MP4／Matroska 字幕写入。 | 完整 MOV/Matroska 读取及统一字幕轨调度在完整版。 [字幕读](../restricted/format_decode/subtitle_decode.mbt) · [字幕写](../restricted/format_encode/subtitle_encode.mbt) · [MP4 字幕](../restricted/format_encode/mp4_subtitle_mux.mbt) · [Matroska 字幕](../restricted/format_encode/mkv_subtitle_mux.mbt) |

## 容器和文件级功能缺口

| 功能 | 受限快照已有 | 已实现但仍在完整版，或快照仅有部分接口 |
| --- | --- | --- |
| WAV／Wave64 | 整数 WAV 双向，WAV 通用写入及浮点样本写入接口；Wave64 的 chunk 遍历、标签和写入器。 | Wave64 完整打开、通用 WAV 音轨探测和混合编码分派仍由完整版提供。仅有受限快照时，不能复用完整版 `av_w64_open` 或通用 WAV 播放入口。 [受限 WAV 写入](../restricted/format_encode/wav_mux.mbt) · [Wave64 标签](../restricted/format_decode/w64_tags.mbt) · [Wave64 写入](../restricted/format_encode/w64_write.mbt) · [完整版 Wave64](../libavformat/w64.mbt) · [完整版 WAV](../libavformat/wav.mbt) |
| AIFF/AIFF-C、AU | AIFF/AU 读取、AIFF/AIFF-C 与 AU 写入；写入器可由库直接调用。 | `DecodedAudio::to_*` 的 PCM 转换、编码调度和部分格式适配仍在完整版。优先复用已有容器 API，抽取 PCM 核心时保留原方法兼容。 [AIFF 读](../restricted/format_decode/aiff.mbt) · [AIFF 写](../restricted/format_encode/aiff_write.mbt) · [AU 读](../restricted/format_decode/au.mbt) · [AU 写](../restricted/format_encode/au_mux.mbt) · [AIFF 导出](../libavformat/aiff_mux.mbt) · [AU 导出](../libavformat/au_mux.mbt) |
| IRCAM、SoX、NIST SPHERE | 各自的读取和写入头构造。 | 输出整文件所需的采样转换、载荷组织仍在 `DecodedAudio` 的完整版实现。 [写入公共文件头](../restricted/format_encode/pcm_container_write.mbt) · [IRCAM 导出](../libavformat/ircam_audio.mbt) · [SoX 导出](../libavformat/sox_audio.mbt) · [SPHERE 导出](../libavformat/sphere_audio.mbt) |
| DFPWM、WVE、WavPack | DFPWM 裸流读、编解码和 RIFF 包装；WVE 读、A-law 包装；WavPack 解复用、编解码和写入。 | 编码、采样转换与包装串成统一导出的方法仍在完整版。它们比只有文件头的 IRCAM 等更接近独立使用。 [DFPWM 包装](../restricted/format_encode/dfpwm_wave.mbt) · [WVE 写入](../restricted/format_encode/wve_write.mbt) · [WavPack 写入](../restricted/format_encode/wv_mux.mbt) · [DFPWM 导出](../libavformat/dfpwm.mbt) · [WVE 导出](../libavformat/wve_audio.mbt) · [WavPack 导出](../libavformat/wv_mux.mbt) |
| 原生 FLAC 与 MP3 文件写入 | FLAC、MP3 编解码，FLAC 读取和公共标签代码。FLAC 编码器可直接输出基础文件。 | FLAC 高级 muxer 的图片、seektable、标签与整体导出，以及 MP3 muxer 的文件写入与标签封装仍在完整版。 [FLAC 编码](../restricted/audio_encode/flac_encode.mbt) · [FLAC 文件封装](../libavformat/flac_mux.mbt) · [MP3 文件封装](../libavformat/mp3_mux.mbt) |
| Ogg | Vorbis、FLAC 的容器读写，Speex 读取，以及通用 Ogg 页写入。 | 完整播放、PCM 经 Vorbis 编码到 Ogg 的统一入口仍依赖完整版。Opus 的读写按待核规则留在快照外。 [Ogg/FLAC 读](../restricted/format_decode/ogg_flac.mbt) · [Ogg/FLAC 写](../restricted/format_encode/ogg_flac_write.mbt) · [Ogg/Vorbis 写](../restricted/format_encode/ogg_vorbis_mux.mbt) · [统一 Vorbis 导出](../libavformat/ogg_vorbis_mux.mbt) |
| CAF、FLV | CAF 有通用写入辅助。FLV 有共享音频 tag 写入辅助。 | CAF 基础读取和 PCM、ALAC、FLAC、GSM、MPEG 音频等整文件写入在完整版；FLV 通用读取和 FLAC/ADPCM 等整文件写入也在完整版。只抽取所需基础载体路径，专用 AAC、Opus、Dolby 等分支各归原分类。 [CAF 读取](../libavformat/caf.mbt) · [CAF PCM 写](../libavformat/caf_sample_mux.mbt) · [CAF FLAC 写](../libavformat/caf_flac_mux.mbt) · [FLV 读取](../libavformat/flv_audio.mbt) · [FLV ADPCM 写](../libavformat/flv_adpcm_mux.mbt) |
| MP4/MOV、Matroska/WebM、IVF | MP4 静帧、字幕、faststart 和通用 box；Matroska 静帧、字幕、索引、音频封装公共件；IVF 通用分包和写入。 | 完整 MOV、Matroska 读取和音视频入口仍在完整版。通用 IVF 可以复制已有载荷和写 FourCC，VP9/AV1 专用关键帧识别和 AV1 包预处理另有落位。 [MOV](../libavformat/mov.mbt) · [Matroska](../libavformat/matroska.mbt) · [IVF 库读](../restricted/format_decode/ivf_demux.mbt) · [IVF 库写](../restricted/format_encode/ivf_mux.mbt) · [IVF 完整入口](../libavformat/ivf_mux.mbt) |
| AVI、ASF/WMA、NUT、MXF、RealMedia | MXF 标签写入辅助、RealMedia 通用音频写入器，以及共享标签表。WMA v1/v2 编码核心已纳入。 | AVI、ASF、NUT 的通用读写，MXF 的通用读写入口，RealMedia 的通用读侧仍在完整版。ASF/WMA 文件级输出缺少受限入口。迁移这些容器需要逐方向剥离专用载荷和索引逻辑。 [AVI 读](../libavformat/avi_demux.mbt) · [AVI 写](../libavformat/avi_mux.mbt) · [ASF 读](../libavformat/asf.mbt) · [ASF 写](../libavformat/asf_mux.mbt) · [NUT 读](../libavformat/nut_demux.mbt) · [NUT 写](../libavformat/nut_mux.mbt) · [MXF 读](../libavformat/mxf_demux.mbt) · [MXF 写](../libavformat/mxf_mux.mbt) · [RealMedia 读](../libavformat/realmedia.mbt) · [RealMedia 库写](../restricted/format_encode/rm_write.mbt) |
| ICO、ffconcat、GXF | ICO 所用 PNG 等核心可单独使用，当前无完整受限 ICO 容器 API。 | ICO 读写、ffconcat 解析与文件调度、GXF 读取都已有完整版实现。GXF 的通用 PCM 路径如需纳入，应和 AC-3 载荷路径分别处理。 [ICO](../libavformat/ico.mbt) · [ffconcat](../libavformat/concat.mbt) · [GXF](../libavformat/gxf_demux.mbt) |
| VOC、SVX、AVR、MAUD、SMAF/MMF、Westwood | 对应容器读侧已迁入受限包。Westwood VQA/SIFF、APC 等也已有受限读取入口。 | VOC、SVX、AVR、MAUD、SMAF/MMF 和 Westwood WSAUD 的文件级写入仍在完整版。WSAUD 的写入范围不能自动延伸到 VQA/SIFF。 [读取包](../restricted/format_decode) · [VOC](../libavformat/voc_mux.mbt) · [SVX](../libavformat/svx_mux.mbt) · [AVR](../libavformat/avr_audio.mbt) · [MAUD](../libavformat/maud_audio.mbt) · [MMF](../libavformat/mmf_audio.mbt) · [WSAUD](../libavformat/wsaud_mux.mbt) |
| 其他已有读取与写入缺口 | G.723.1、MLP/Shorten、DSF/DFF/WSD、xWMA、APE、LXF、SDS/PVF/EPAF、QOA/TTA/SBC/GSM 裸流、SOL、RoQ、DERF/WADY、IVF、SWF、image2 等已有库读取能力。SWF 已有受限写入器。 | RSO 读写、裸 G.722/G.726 的门面读取与导出、Vivo 读取、通用 IEC 61937 包装及 TrueHD MAT 写入仍在完整版。SOL/SIFF 等若缺写入实现则按新功能评估。 [读取包](../restricted/format_decode) · [SWF 写入](../restricted/format_encode/swf_mux.mbt) · [RSO](../libavformat/rso_audio.mbt) · [裸语音](../libavformat/telephony_demux.mbt) · [IEC 61937](../libavformat/spdif_mux.mbt) · [TrueHD MAT](../libavformat/spdif_mat.mbt) |

## 明确留在快照外的项目

- MPEG‑1 视频解码已实现，当前和 MPEG‑2 共用 `patented/mpeg12_decode`，未进入受限包。分发清单单独列出 MPEG‑1 视频；若扩大覆盖，应拆出 MPEG‑1 的路径并验证不会带入 MPEG‑2 和 Systems 容器。 [分发清单](FORMAT_DISTRIBUTION.md) · [实现](../patented/mpeg12_decode)
- AC‑3/E‑AC‑3、Opus、DTS 核心、aptX HD 与其他待核载荷维持现有落位。H.264、HEVC、AV1、VP9、AAC 与 HLS/DASH 等当前保守排除路径也维持各自归类。通用 WAV、MP4、IVF 等能写标签或复制载荷不等于编入对应编解码器。 [待核与专利分类](FORMAT_DISTRIBUTION.md)
- Sony OMA 的已实现读写仍在完整版，分发清单对 OMA 容器和内部 ATRAC 载荷分别记录。Cryo APC 已按当前清单收录受限读取。 [OMA](../libavformat/oma.mbt) · [APC](../restricted/format_decode/apc.mbt)

## 后续优先级与验收

1. 如果目标是让受限 CLI 可用性接近库覆盖，先接入已独立存在的图像读写、FLAC/MP3 音频以及受限 WAV 路径，并按命令入口运行读写冒烟测试。只做 CLI 接线时，白名单变化主要是 CLI 的传递包清单。
2. 如果目标是补齐白名单文件级 API，优先迁经典 FLAC/MP3 整文件写入、Wave64 完整受限读取、已有基础音频载体写侧。语义最清楚的纯 PCM 路径可先独立迁并逐字节对照。保留完整版公开兼容入口。
3. ASF、AVI、Matroska、MOV、NUT、MXF、CAF、FLV 等按基础容器与载荷、解复用和复用逐项拆。验收时要从实际源码 tag 打包，重新生成源码清单和三组 `.core` 清单，并用受限目录单独运行端到端样本。
4. 更新受限 README 和分发总表，补 WMA v1 编码及 Ogg/FLAC 读取，明确 MP1 只有解码，分别列明 CLI 入口、容器库与编解码库。库级已有能力与后续新增编码需求应分别记录。

### 本轮验证记录

- 比对 `git ls-files -- restricted` 与源码白名单，374 路径逐项匹配。`git diff restricted-source-9.0.3 HEAD -- restricted` 为空，主分支和 tag 的受限树一致。
- 在 tag 独立归档里用新的构建目录执行 Wasm release，CLI／只读／只写 `.core` 与清单逐项匹配，包数为 11／16／11。运行受限 CLI 的帮助和 PNM 解码、QOI 编码、QOI 回读。回读的像素与输入逐字节相同。
- 在 tag 独立归档内对图像、音频、容器和 WAV 八个受限方向包分别运行 Wasm 和 Wasm GC 测试，每个后端 68 项通过。此计数覆盖的是快照自带用例，完整格式互操作样本由各回归包补充。 [验证命令](../.github/workflows/moonbit.yml) · [完整版互操作入口](../libavformat)

## 续办迁移

- Wave64 新增独立 PCM 读取接口，支持常见整数 PCM、IEEE 浮点和 G.711，包含标准 PCM 子格式 GUID。完整版复用同一套块扫描和填充判定，仍提供原来的混合编解码分派。 [读取源码](../restricted/format_decode/w64_audio.mbt) · [完整版桥接](../libavformat/w64.mbt)
- IRCAM、SoX、NIST SPHERE 新增写入整文件的受限 API。输入为已按目标格式和字节序打包的交错载荷。完整版保留现有 `DecodedAudio::to_*` 接口，量化后的数据由同一受限写入器封装。 [写入源码](../restricted/format_encode/pcm_container_write.mbt)
- 上面的表和数字记录原发布 tag 的审计基线。续办给主分支候选源码清单新增一条 Wave64 文件路径。CLI 接线、FLAC/MP3 高级文件写入和其他容器缺口仍见上表。
- 候选快照的 375 条源码路径及 CLI／只读／只写的 11／16／11 个编译包逐项匹配。独立快照的容器包通过 8 项测试，完整版及受限容器包通过 1,387 项测试，署名检查覆盖的 52 个文件通过。
