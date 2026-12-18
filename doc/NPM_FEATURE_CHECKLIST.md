# npm 功能接入清单

以 npm 9.0.7、当前工作区和 [受限源码目录](../restricted/README.md) 为基线。**已发布**指该版本已有用户可调用入口。**本地**指已有接线，仍需随新安装包验收。**待补**按读写方向登记，完成后在本表记录入口、样本和版本。

| 类别 | 已发布 9.0.7 | 本地已接入 | 待补与接法 |
| --- | --- | --- | --- |
| 静态图像解码 | PNG、APNG 默认图、QOI、PNM、BMP、PCX、DPX、Sun Raster、SGI、HDR、TIFF、GIF 首帧、JPEG 2000 Part 1、DDS | 基线 + JPEG/MJPEG 单图、JPEG-LS 2–16 位、显式 TGA。JS `decode`、`decodeImageAs`；CLI `decode`、`decode-image-as`。 | 已核对 JPEG 4:2:0/4:2:2/4:4:4 和 JPEG-LS 手写夹具（见记录）。TIFF 多页、MJPEG 文件流逐帧、DDS/JPEG 2000 等其余像素布局与位深仍需逐夹具核对。 |
| 静态图像编码 | PNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、HDR、TIFF | 基线 + JPEG/MJPEG 单帧：`encodeImage` 的 `format: "jpeg"` 或 `"mjpeg"`，`pixelFormat` 为 `rgb24`/`gray`/`yuvj420p`/`yuvj444p`，质量固定 85；CLI `encode-image jpeg ...`。 | 已用 FFmpeg 读回四种布局。JPEG 质量等编码参数尚未开放；其余编码器选项和布局待逐项核对。 |
| 动画 | APNG 默认图、GIF 首帧 | APNG/GIF 多帧读写：JS `decodeAnimation`、`encodeApng`、`encodeGif`；CLI `decode-animation`、`encode-apng`、`encode-gif`。帧接口返回全画布合成像素、时间、循环和帧元数据。 | 已验证 GIF 真实样本（anim/alpha/local/a.gif）、APNG 无损往返、静态 PNG 单帧解码、GIF 编码经 FFmpeg 回读逐字节一致。APNG 非零偏移/blend/dispose 复杂样本、GIF 透明与 disposal 全组合、时基边界和浏览器实测待补。 |
| 基础音频解码 | 原生 FLAC、整数 PCM WAV | MP1/MP2/MP3 裸流、单逻辑流 Ogg Vorbis、Ogg FLAC、Ogg Speex 转 WAV：JS `mpegAudioToWav`、`oggVorbisToWav`、`oggFlacToWav`、`oggSpeexToWav`；CLI `mpeg-audio-to-wav`、`ogg-vorbis-to-wav`、`ogg-flac-to-wav`、`ogg-speex-to-wav`。 | MP1/MP2/MP3、Vorbis、Ogg FLAC 已交叉比对（见记录）。MP3 的 Xing/Info 编码延迟与尾部填充元数据未应用；Speex 保留全部解码样本（含 lookahead），不按最终 granule 裁剪；Ogg Speex 编码未提供；Vorbis 多声道和更多 granule 样本待补。 |
| PCM、电话与分块音频 | 整数 PCM WAV | G.711 A-law/mu-law、G.722、G.726（2/3/4/5 位，大端/小端）、GSM 06.10（33 字节帧与 65 字节 WAV49 块）、DFPWM1a、SBC/mSBC、经典 aptX、SMPTE 302M（16/20/24 位，2/4/6/8 声道）、Blu-ray LPCM（16/24 位，48/96/192 kHz，2–8 声道布局）、D-Cinema DAUD（5.1/96 kHz 分帧）、planar s16le/s16be 的裸流编解码；JS `alawToWav` 等、`sbcToWav`/`wavToSbc`、`aptxToWav`/`wavToAptx`、`s302mToWav`/`wavToS302m`、`blurayLpcmToWav`/`wavToBlurayLpcm`、`daudToWav`/`wavToDaud`、`planarS16leToWav`/`planarS16beToWav`；CLI 对应连字符命令。裸流显式收声道、采样率、码宽、端序；WAV 输入（含 WAVE_FORMAT_EXTENSIBLE）转 16 位或按目标位深重缩放后编码。另含 AIFF-C MACE3/MACE6（经 `aiffToWav` 解为 16 位 WAV）与 WAVE_FORMAT_MSNSIREN WAV（`msnsirenToWav`/CLI `msnsiren-to-wav`）。 | 已与参考/FFmpeg 交叉比对（见记录）。G.723.1 解码已并入无损/归档行；MACE 与 MSN Siren 经 FFmpeg FATE 夹具验证（见记录）。其余待补：DVD LPCM、容器内轨道参数读取及更多编码参数选项（SBC bitpool/码率、20 位 Blu-ray LPCM、32 位 DAUD 等）。 |
| 无损、归档及旧音频解码 | 原生 FLAC | WavPack、TTA、Shorten、QOA、APE、Musepack SV7/SV8、MLP/TrueHD、G.723.1、DSD（DSF/DFF 及 DST 压缩 DFF→float32 WAV）整文件解码到 WAV：JS `wavpackToWav`、`ttaToWav`、`shortenToWav`、`qoaToWav`、`apeToWav`、`mpc7ToWav`、`mpc8ToWav`、`mlpToWav`、`truehdToWav`、`g7231ToWav`、`dsfToWav`、`dffToWav`、`cafAlacToWav`、`mp4AlacToWav`、`mkvAlacToWav`、`ra144ToWav`、`ra288ToWav`、`atrac3ToWav`、`omaAtrac3ToWav`、`realmediaAtrac3ToWav`、`wmaToWav`、`wmavoiceToWav`、`wmaproToWav`、`wmalosslessToWav`；CLI `wavpack-to-wav`、`tta-to-wav`、`shorten-to-wav`、`qoa-to-wav`、`ape-to-wav`、`mpc7-to-wav`、`mpc8-to-wav`、`mlp-to-wav`、`truehd-to-wav`、`g7231-to-wav`、`dsf-to-wav`、`dff-to-wav`、`caf-alac-to-wav`、`mp4-alac-to-wav`、`mkv-alac-to-wav`、`ra144-to-wav`、`ra288-to-wav`、`atrac3-to-wav`、`oma-atrac3-to-wav`、`realmedia-atrac3-to-wav`、`wma-to-wav`、`wmavoice-to-wav`、`wmapro-to-wav`、`wmalossless-to-wav`。保留源采样率、声道与位深（WavPack/TTA >16 位左对齐为 32 位 WAV）。 | 已与 FFmpeg 交叉比对（见记录）：WavPack/TTA/APE/Shorten/MLP/TrueHD/G.723.1 逐字节，Musepack ±1 舍入，QOA 内部一致。WMA 全系列（ASF 的 v1/v2/Pro/Lossless/Voice 与 WAV 容器的 Pro/Lossless）已接入；ATRAC1（AEA）已接入并与 FFmpeg 逐字节比对；RealAudio 14.4/28.8 裸流已接入；ATRAC3（WAV、OMA/AA3 与 RealMedia genr 容器）已接入，ATRAC3AL/ATRAC3+ 等仍在门外。 |
| 音频编码 | 原生 FLAC、整数 PCM WAV | 基线 + Ogg FLAC（`wavToOggFlac`）、Ogg Vorbis（`wavToOggVorbis`，仅立体声、质量 8）；TTA（`wavToTta`）、WavPack（`wavToWavpack`）、QOA（`wavToQoa`）、RoQ DPCM（`wavToRoqDpcm`）、ADPCM WAV（`wavToAdpcmWav`，IMA/MS/Yamaha 编码；`adpcmWavToWav` 另支持 OKI/CT/DK3/DK4 解码）、MP2（`wavToMp2`）、MP3（`wavToMp3`，可选 CBR Info/Xing 帧与 ID3v2.4 title/artist/album 标签，CLI `wav-to-mp3-tagged`）；G.711 A-law/mu-law、G.722、G.726（2–5 位）、GSM 06.10（原生/WAV49）、DFPWM1a；SBC/mSBC（`wavToSbc` 可设 bitRate/maxDelay/bitpool；CLI `wav-to-sbc` 可选三参数）、经典 aptX、SMPTE 302M、Blu-ray LPCM、D-Cinema DAUD；CAF ALAC（`wavToCafAlac`，单声道/立体声 16/24/32 位）；CLI 对应命令。 | 已做往返及 FFmpeg/参考比对（见记录）。TTA/WavPack/QOA/MP2/MP3 输出完整文件或裸流；ADPCM WAV 自带 `adpcmWavToWav` 解码；RoQ DPCM 自带 `roqDpcmToWav`。其余待补：WMA v1/v2 编码已接入（xWMA 容器，见记录）；MP3 VBR（当前编码器仅 CBR；Info/Xing 与 ID3v2 已接入）、ADPCM 其余变体；Blu-ray 20 位等高级参数暂用默认值或固定选项。Vorbis 编码仅支持 2 声道。 |
| 视频解码 | Ogg Theora 逐帧 | H.263 与 H.261 逐帧：JS `decodeH263Frame`/`decodeH261Frame`、CLI `h263-decode`/`h261-decode`；裸 ES 按 FFmpeg 解析器同样的起始码切图（H.263 `00 00 80`、H.261 `00 01 0X`），有状态逐图喂入，输出平面 yuv420p 与 picture_type/keyframe/droppable/frame_count。另含 ASF WMV1/WMV2 与 MSMPEG4 v2/v3 批量取帧：JS `decodeWmvFrames`、CLI `wmv-decode-frames`，解析 ASF 视频流与 WMV2 extradata，输出 yuv420p 帧与 format/codec/width/height/frame_count。另含 QuickTime/MOV 视频轨批量取帧：JS `decodeMovFrames`、CLI `mov-decode-frames`，解析 moov/trak/stbl 的 stsd（宽高、depth、QuickTime 调色板）与样本表，调用受限 legacy 解码器输出 rgb24 帧与 format/codec/width/height/frame_count（QTRLE/Cinepak/MSVideo1/RPZA/SMC/8BPS）。另含 RIFF/AVI 视频轨批量取帧：JS `decodeAviFrames`、CLI `avi-decode-frames`，解析 hdrl/strl 的 strh/strf（BITMAPINFOHEADER 宽高/位深/压缩 tag 与调色板，跳过尾部 `BottomUp\0`）与 movi 列表（含 LIST rec、非零流号和 AVIX），调用受限解码器输出帧与 format/codec/width/height/frame_count（MSRLE 4/8 位与 TSCC 8/16/24/32 位输出 rgb24；VP31/VP30 即 VP3 与 MPG4/MP41 即 MSMPEG4 v1 输出 yuv420p）。另含 RealMedia RealVideo 视频轨取帧：JS `decodeRmFrames`、CLI `rm-decode-frames`，解析 `.RMF` 的 PROP/MDPR/DATA 与 `VIDO` 视频头（宽高、fourcc、extradata），DATA 记录按切片表（`rm_assemble_video_frame`，含 `remaining_len` 续帧与多 slice 表）拼帧，调用受限 RealVideo 解码器输出 yuv420p 帧与 format/codec/width/height/frame_count（RV10/RV20/RV30/RV40）。另含裸 DV（`.dv`）基本流取帧：JS `decodeDvFrames`、CLI `dv-decode-frames`，按帧头 DSF/video_stype/PAL/APT 字段推断 120000/144000/240000/288000/480000/576000 字节帧长并逐帧调用受限 DV 解码器，输出 yuv411p/yuv420p/yuv422p 帧与 format/codec/width/height/frame_count（覆盖 DV25/DV50/DV100 profile；仅裸 `.dv` 线性 DIF 帧，AVI/MOV 容器内 DV 未接）。另含 FLV 容器 FLV1（Sorenson H.263）视频轨取帧：JS `decodeFlvFrames`、CLI `flv-decode-frames`，最小 FLV 解封装解析头部与标签（校验 PreviousTagSize，跳过音频/脚本标签），将 codec ID 2 视频标签交给受限 H.263 FLV1 模式解码，输出 yuv420p 帧与 format/codec/width/height/frame_count（frame_type 5 命令帧跳过，其余 FLV 视频编解码器明确拒绝）。 | 已与 FFmpeg 解码帧逐字节比对（见记录）。另含批量取帧：Theora `decodeVideoFrames` 与 CLI `decode-video-frames`，H.263/H.261 `decodeH263Frames`/`decodeH261Frames` 与 CLI `h263-decode-frames`/`h261-decode-frames`，ASF WMV1/WMV2 与 MSMPEG4 v2/v3 `decodeWmvFrames` 与 CLI `wmv-decode-frames`，MOV legacy 视频 `decodeMovFrames` 与 CLI `mov-decode-frames`，AVI 视频（MSRLE/TSCC/VP3/MSMPEG4 v1）`decodeAviFrames` 与 CLI `avi-decode-frames`，RealMedia 视频 `decodeRmFrames` 与 CLI `rm-decode-frames`，DV 视频 `decodeDvFrames` 与 CLI `dv-decode-frames`，FLV 视频 `decodeFlvFrames` 与 CLI `flv-decode-frames`。其余待补：MPEG-4 Part 2（FFmpeg 编码器恒输出含 quarter-pel/GMC 的 ASP 流，受限移植明确拒绝，需 simple-profile 源或补特性）、FLV 容器内其余视频编解码器（VP6/Screen/AVC/HEVC 等；AVI 的 MSRLE/TSCC/VP3/MSMPEG4 v1、RealMedia 的 RV10/RV20/RV30/RV40、裸 DV `.dv` 与 FLV 容器 FLV1 已接入；AVI/MOV 容器内 DV 未接）。 |
| 音频容器 | 整数 PCM WAV 读写、Wave64 探测 | 基线 + Wave64 读写（`w64ToWav`/`wavToW64`，含 float64 解码与多声道/float 写入）、AIFF/AIFF-C 解码（`aiffToWav`，含 AIFC IMA4/MACE3/MACE6/SDX2/CBD2/ADP4/GSM/G.722/G.726/fl32/fl64）、AIFF 写入（`wavToAiff`，含 float32/float64 AIFC `fl32`/`fl64`）、AU 解码与写入（`auToWav` 含 float32/float64/G.722/G.726LE，`wavToAu` 含 float32/float64）、MP4/M4A/MOV 音轨解码（`mp4AlacToWav` 解 ALAC、`movIma4ToWav` 解 Apple IMA4；CLI `mp4-alac-to-wav`、`mov-ima4-to-wav`）、Matroska ALAC 解码（`mkvAlacToWav`；CLI `mkv-alac-to-wav`）、OMA/AA3 ATRAC3 解码（`omaAtrac3ToWav`；CLI `oma-atrac3-to-wav`）、RealMedia ATRAC3 genr 解码（`realmediaAtrac3ToWav`；CLI `realmedia-atrac3-to-wav`）、IRCAM（`ircamToWav`/`wavToIrcam`）、SoX（`soxToWav`/`wavToSox`）、NIST SPHERE（`sphereToWav`/`wavToSphere`）、AVR（`avrToWav`）、Psion WVE（`wveToWav`/`wavToWve`）、Yamaha SMAF MMF（`mmfToWav`）、Sierra SOL（`solToWav`，PCM 与 DPCM 1–3 模式）、CRYO APC（`apcToWav`）、Amiga MAUD（`maudToWav`，pcm_s16be/pcm_u8/A-law/mu-law）、Xilam DERF / Marble WADY（`derfToWav`/`wadyToWav`）、VOC（`vocToWav`，pcm_u8/s16le/G.711）、PVF（`pvfToWav`，8/16/32 位大端）、EPAF（`epafToWav`）、Amiga 8SVX/16SV（`svxToWav`，含 FIB/EXP delta）、WSD（`wsdToWav`→float32 DSD）、MIDI SDS（`sdsToWav`）、SIFF 纯音频（`siffAudioToWav`，pcm_u8）、LXF 音轨（`lxfAudioToWav`，16/24/32 位平面 LE）、VQA 音轨（`wsvqaAudioToWav`，SND0 PCM/SND1 DPCM/SND2 IMA WS）、SWF 音轨（`swfAudioToWav`，MP3 逐帧解码并按容器 skip_samples 裁剪、pcm_u8/s16le、SWF ADPCM）、SWF 音频写入（`wavToSwf`，`codec: "mp3"|"adpcm"`，FWS v4/v9，CLI `wav-to-swf` 与 `wav-to-swf adpcm`）、Ogg FLAC 读写与重封装（`flacToOggFlac`）、Ogg Speex 解码、Ogg Vorbis 写入与重封装（`oggVorbisRemux`，可保留或替换 Vorbis comment）；CLI 对应连字符命令。 | 整数 PCM 与 G.711/float32 的已核对范围见记录；SIFF/SWF/LXF/VQA 音轨与 VOC/PVF/EPAF/16SV 均 FFmpeg 逐字节（8SVX 有符号差异与 VQA SND2、SDS/WSD 无外部对照已记录）。待补：Ogg Speex 编码、AEA 音频入口（xWMA 解码已接入，见记录）、SIFF/LXF/VQA 视频轨。 |
| 视频容器与重封装 | MP4 Fast Start、Ogg Theora 帧读取 | 基线 + Y4M 读写（`y4mDecode`/`y4mEncode`）、IVF 读写（`ivfDecode`/`ivfEncode`）、MP4/MKV 静帧轨（`imagesToMp4`/`imagesToMkv`，PNG/MJPEG，长度前缀帧包 `packFrames`/`still_unpack_frames`）、字幕封装（`subtitlesToMp4` → tx3g、`subtitlesToMkv` → Matroska 文本轨，SRT/VTT 输入）；image2pipe 拆分（`image2Split`，串联 PNG/MJPEG/DPX 图片流，自动探测 codec）；音频-only Matroska FLAC/Vorbis/MP3/ALAC 封装（`flacToMkv`/`wavToMkvFlac`/`vorbisToMkv`/`wavToMkvVorbis`/`mp3ToMkv`/`wavToMkvMp3`/`wavToMkvAlac`，CLI 对应命令）；CLI `decode-y4m`、`encode-y4m`、`decode-ivf`、`encode-ivf`；Ogg/Theora 重封装写入（`oggTheoraRemux`，CLI `ogg-theora-remux`，复用受限 Theora muxer，可保留或替换 Vorbis comment，不提供 Theora 编码器）。 | Y4M/IVF 仅做容器层，不编码视频码流；Y4M 帧为原生 planar 布局，IVF 帧为原始编码包并保留 PTS/时基。静帧轨与字幕封装已接入并经 FFmpeg 往返验证（见记录）。待补：Matroska/WebM 其余编解码器封装（FLAC/Vorbis/MP3/ALAC 音频轨已接入）、LXF、MXF 标签。 |
| 工具、字幕和处理 | zlib 压缩/解压、SRT ↔ WebVTT、MP4 Fast Start | 探测：`probe`（JS）与 CLI `probe` 已扩为 ffprobe 风格，覆盖 VOC、PVF、EPAF、SVX、QOA、WavPack、APE、Shorten、TTA、FLAC、Ogg（FLAC/Vorbis/Speex）、MLP、TrueHD、DSF/DFF、WSD、SDS、AEA、xWMA、SIFF（纯音频）、LXF 音轨、SWF 音轨、VQA 音轨、Y4M、IVF 共 24 类容器，WavPack/Ogg 附带元数据标签；无魔数裸流（GSM/SBC/G.723.1）有意不探测以防误判。校验和：纯 MoonBit `md5`/`crc32`（JS+CLI，RFC/Node 交叉验证）。字幕：SRT↔WebVTT 互转、SRT/VTT → MP4 tx3g 与 Matroska 文本轨（FFmpeg 回提取一致）。静帧：PNG/MJPEG → MP4/MKV 静帧轨。批量取帧：Theora/H.263/H.261、ASF WMV1/WMV2/MSMPEG4 与 MOV QTRLE/Cinepak/MSVideo1/RPZA/SMC/8BPS 全帧解码（`decodeVideoFrames`/`decodeH263Frames`/`decodeH261Frames`/`decodeWmvFrames`/`decodeMovFrames` 与对应 CLI）。Ogg Vorbis 重封装：`oggVorbisRemux` / CLI `ogg-vorbis-remux`；FLAC→Ogg FLAC 重封装：`flacToOggFlac` / CLI `flac-to-ogg-flac`。RIFF/WAV INFO 标签读写：JS `wavReadTags`/`wavSetTags` 与 CLI `wav-read-tags`/`wav-set-tags`；FLAC VORBIS_COMMENT 标签读写：JS `flacReadTags`/`flacSetTags` 与 CLI `flac-read-tags`/`flac-set-tags`。zlib 与 MP4 Fast Start 沿用基线。 | 待盘点：更多容器到容器重封装（复制码流）、MXF 标签写入、滤镜与 DSP 路径逐项核对。 |

分发资格以 [格式分发清单](FORMAT_DISTRIBUTION.md) 为准。HLS、DASH、MPEG-TS、MPEG-PS 保持在本次受限范围之外。涉及待核功能或容器所载编解码器时，按现有中美审查记录逐项核实。

## 2026-12-18 本地接入与验证记录

本轮基于 npm 9.0.7 之后的工作区（尚未提交、尚未发布新版本）。以下新增项均属于**本地已接入**，还没有经过独立受限快照、干净目录 tarball 安装和 npm registry 复验，因此不写入“已发布 9.0.7”列。

### 构建与回归测试

```sh
moon build --target wasm --release --target-dir _build/lead-cli restricted/cmd/restricted
moon build --target wasm-gc --release --target-dir _build/lead-browser restricted/browser
moon test --target wasm-gc --target-dir _build/lead-test restricted/browser restricted/media
```

测试结果：`Total tests: 139, passed: 139, failed: 0`。browser 包 9 项：原有 5 项继续通过，新增 4 项回归覆盖 Wave64/AIFF/AU/Ogg FLAC 往返、APNG/GIF 往返、Y4M/IVF 往返、立体声 Vorbis 往返；media 包 130 项（含 `caf_alac_wbtest.mbt` 4 项：真实 FFmpeg CAF 夹具解码、编码往返×2 与畸形输入拒绝）：`animation_wbtest.mbt` 6 项、`audio_containers_wbtest.mbt` 33 项、`ogg_audio_wbtest.mbt` 7 项、`telephony_audio_wbtest.mbt` 5 项、`block_audio_wbtest.mbt` 7 项、`audio_encoders_wbtest.mbt` 13 项（TTA/WavPack 无损往返、QOA、RoQ DPCM、ADPCM IMA/MS/Yamaha、MP2/MP3）与 `video_containers_wbtest.mbt` 13 项（Y4M 帧尺寸/往返/拼接/拒绝非法输入，IVF 包与时间戳往返、length-prefixed 等价、fourcc 别名与拒绝非法输入）。（`video_containers_wbtest.mbt` 由并行代理扩至 10 项并全部保留；新增 `archival_audio2_wbtest.mbt` 4 项：MLP/TrueHD/G.723.1/DSF 畸形输入拒绝、G.723.1 SID 帧 240 样本成块、内联合成 DSF 单/双声道 float32 WAV 解码、DFF DST 解出与 FFmpeg FATE 参考 md5 相同的 float32 WAV（见记录））。新增 `pcm_containers_wbtest.mbt` 19 项：PVF 大端转小端 WAV、手工 VOC type-9 头（8000 Hz pcm_u8）解码与截断拒绝、SDS/WSD 空输入拒绝；新增 `avi_video_wbtest.mbt` 3 项：MSRLE 4 位与 TSCC 24 位 AVI 夹具参考帧 md5 及拒绝用例；合成 VP3 32×32 与 MSMPEG4 v1 16×16 AVI 解码及四字符 tag 变体/畸形负载/非法尺寸拒绝；新增 `realmedia_video_wbtest.mbt` 2 项：RV20 夹具参考帧 md5 与拒绝用例；新增 `dv_video_wbtest.mbt` 3 项：合成 NTSC/PAL DV 帧解码为平坦 128、畸形/截断/不支持 profile/混合 profile 拒绝、损坏 AC/缺失 EOB 拒绝；新增 `flv_video_wbtest.mbt` 2 项：合成 FLV1 关键帧与音视频/脚本标签跳过、畸形/不支持 codec/无视频/命令帧/损坏 FLV1 包拒绝。

### 静态图像

- **JPEG 解码**：`scratch/lead-verify/j420.jpg`、`j422.jpg`、`j444.jpg`（FFmpeg 生成）经 `decode` 得到 `yuvj420p`/`yuvj422p`/`yuvj444p`；与 FFmpeg `-f rawvideo -pix_fmt yuvj420p|yuvj422p|yuvj444p` 输出逐字节相同（长度分别为 4608/6144/9216，最大差 0）。`jgray.jpg` 实际由该 FFmpeg 编码成 `yuvj444p`，也逐字节相同；真正的灰度 JPEG 样本未取得，不能据此声称已测灰度 JPEG 编码。
- **JPEG-LS 位深**：`scratch/jls_ref/hand/` 下 44 个带 MD5 期望的 `.jls` 夹具全部匹配 `expect.txt`，覆盖 2/3/4/5/6/7/8/9/10/12/14/16 位、near-lossless、LSE、point transform、restart、RGB 平面/交织等。示例：`h_g2.jls`→`gray`，`h_g12.jls`/`h_g16.jls`→`gray16le`，`h_rgb_planes.jls`→`rgb24`；其余 17 个文件未在 `expect.txt` 提供期望或 `list.txt` 标为 FAIL，未计入通过数。
- **TGA 显式解码**：`scratch/targa_ref/enc/e_bgr24_0.tga`、`e_bgra_0.tga`、`e_gray_0.tga` 经 `decodeImageAs(..., {format:"tga"})` 得到 `bgr24`/`bgra`/`gray8`，与 FFmpeg rawvideo 输出逐字节相同（最大差 0）。
- **JPEG 编码**：`encodeImage` 四种布局均用 FFmpeg 读回：`rgb24` 32×24 最大差 42、均值 3.24；`gray` 64×48 最大差 22、均值 1.36；`yuvj420p` 最大差 33、均值 9.93；`yuvj444p` 最大差 33、均值 8.92。CLI `encode-image jpeg rgb24 32 24 frame_rgb24.raw out.jpg` 输出 1365 字节，FFmpeg 可解码回 2304 字节 RGB。

### 动画

- `encodeApng` 编码 3 帧 32×24 RGBA，`decodeAnimation` 返回 `format=apng, frame_count=3, loop_count=0`，三帧与输入逐字节相同；延迟 `[1/10, 2/10, 3/10]` 保留为 `delay_num/delay_den`，总时长 600 ms。
- `encodeGif` 编码同一组帧，延迟 `[20,30,40]` 厘秒、`loopCount=3`；解码得到 `frame_count=3`、`loop_count=3`、延迟 200/300/400 ms，颜色相对源 RGBA 的最大量化误差 64（中点 3-3-2 调色板，最坏为纯白蓝通道；其余通道误差约 ≤32）。FFmpeg 解码该 GIF 为 3 帧 32×24 BGRA，逐字节与 MoonBit 解码一致。
- 真实样本 `scratch/gif_ref/anim.gif`（3 帧 600 ms）、`alpha.gif`（2 帧 400 ms）、`local.gif`（3 帧 600 ms）、`scratch/coverage/a.gif`（1 帧 1000 ms）均能解码并返回全画布帧，帧数与元数据一致。

### 音频与容器

- **Ogg FLAC**：`scratch/lead-verify/base.wav`（44.1 kHz 立体声 16 位，0.5 s）经 `wavToOggFlac` 输出 6433 字节，FFmpeg 可解码为 88200 字节 PCM，与原始解码逐字节相同；FFmpeg 生成的 `oggflac.oga` 经 `oggFlacToWav` 解码后也与原始 PCM 逐字节相同。解码 88244 字节 WAV 头与样本完全匹配。
- **Ogg Vorbis 编码**：`wavToOggVorbis(base.wav)` 输出 6121 字节，FFmpeg 识别为 Vorbis 44.1 kHz 立体声、时长 0.50 s；`oggVorbisToWav` 往返得到 44100 个 S16 值（22050 帧，与输入等长），最大差 93、均值 7.96（有损编码）。
- **Ogg Vorbis 解码**：FFmpeg 生成的 `vorbis.ogg`（0.5 s）经 `oggVorbisToWav` 得到 22050 帧；FFmpeg 解码得到 22080 帧（多 30 帧）。公共前缀 44100 个 S16 值最大差 1、均值 0.00018。修复了 `decode_stream_trimmed` 此前把 granule 再减去首块长度导致少输出的问题：现在按最终 granule 裁剪，编码输出 granule 也恢复为标准呈现长度。
- **Ogg Speex 解码**：`speex.spx`（FFmpeg `libspeex` 生成，16 kHz 单声道 0.5 s）经 `oggSpeexToWav` 得到 8000 个 S16 样本，与 FFmpeg 解码长度相同。两者按 1 个样本偏移对齐时平均绝对差约 77（最大约 600，满量程 32768），来自 MoonBit 固定点解码器与 FFmpeg 链接的 libspeex 浮点解码器的舍入/延迟差异；未宣称逐样本一致。编码器未提供。
- **MP1/MP2/MP3**：MP1 使用 `restricted/audio_decode/mpa_layer12_realdata_wbtest.mbt` 中 `mp1_mono_32_192_b64`、`mp1_jstereo_44_256_b64` 解出的 864/828 字节夹具，经 `mpegAudioToWav` 与 FFmpeg 解码逐字节相同（1152/2304 个 S16，最大差 0）。`mp2_192.mp2` 解码 46080 个 S16，与 FFmpeg 最大差 0。`mp3_noxing.mp3`（无 Xing）48384 个 S16，与 FFmpeg 最大差 0。带 Xing 的 CBR 128k 与 VBR 样本各输出 48384 个 S16，FFmpeg 输出 46174 个；按 2210 个样本延迟对齐后公共部分最大差 0，说明解码一致，差异来自未应用 Xing/LAME 的编码延迟与尾部填充元数据。ID3v2 头由 FFmpeg 样本覆盖。
- **Wave64**：FFmpeg 生成的 `w64.w64` 经 `w64ToWav` 与原始 PCM 逐字节一致；`wavToW64(base.wav)` 输出 88304 字节，FFmpeg 可读回 88200 字节 PCM 且逐字节一致。
- **AIFF/AIFF-C**：`aiff.aiff`（AIFF PCM s16be）和 `aiffc_sowt.aiff`（AIFC sowt 小端）经 `aiffToWav` 与原始 PCM 逐字节一致；`wavToAiff(base.wav)` 输出 88254 字节，FFmpeg 读回 88200 字节 PCM 逐字节一致。
- **AU**：`au.au`（PCM s16be）经 `auToWav` 逐字节一致；`wavToAu(base.wav)` 输出 88224 字节，FFmpeg 读回 88200 字节 PCM 逐字节一致。

### 无损与归档音频（本轮新增）

样本与脚本：`scratch/lead-verify/test_archival_gen.mjs`、`cmp_archival.mjs`、`an_mpc7.mjs`、`an_mpc8.mjs`、`cmp_arch_cli_js.mjs`。对每个样本先由 JS API 解码为 WAV，再用 FFmpeg 把该 WAV 转成与参考解码相同的 raw 格式后逐字节比对；参考输出由同一 FFmpeg 直接解码源文件得到。

| 编码 | 样本 | 我们的输出 | FFmpeg 参考 | 结果 |
| --- | --- | --- | --- | --- |
| WavPack 16 位 | `wv.wv`（FFmpeg 编码）、`wavcheck/wv_s16_mono.wv`、`wv_s16_stereo.wv` | 16 位 WAV | s16le | 三个样本 s16 逐字节相同（88200/33436/80000 字节，最大差 0） |
| WavPack 24/32 位 | `wavcheck/wv_s24_stereo.wv`、`wv_s32_stereo.wv` | 32 位 WAV | s32le | 160000/70560 字节逐字节相同（24 位左对齐 32 位经 FFmpeg 读回一致） |
| TTA 8/16/24 位 | `wavcheck/tta_stereo8.tta`、`tta_mono16.tta`、`tta_stereo16.tta`、`tta_stereo24.tta` | 8/16/16/32 位 WAV | u8/s16le/s16le/s32le | 40000/33436/80000/160000 字节逐字节相同 |
| Shorten | `.scratch/shorten-fate.shn`（1 MB 截断 FATE 样本） | 16 位 WAV，允许截断块 | s16le | 1586176 字节逐字节相同 |
| APE | `.scratch/audio-audit-ape380.ape`、`.scratch/ape_dl/luckynight.ape`（6.5 MB） | 16 位 WAV | s16le | 36864/10668672 字节逐字节相同（`decode_frame` 按块循环直到 `packet_done`） |
| Musepack SV7 | `.scratch/musepack-sv7.mpc` | 16 位立体声 WAV | s16le | 长度同为 2101248 字节；107985 个 S16 差异全部为 ±1（最大绝对差 1，均值 0.10），属浮点/定点舍入 |
| Musepack SV8 | `.scratch/musepack-sv8.mpc` | 16 位立体声 WAV，按头部总采样数裁剪 | s16le | 公共前缀 1048554 个 S16 与 FFmpeg 差均 ≤1；FFmpeg 额外输出填充尾帧（1050624 vs 1048554 个 S16） |
| QOA | `.scratch/qoa-migration/mono-moon.qoa` / `mono-ref.qoa` / `stereo-moon.qoa` / `stereo-ref.qoa` | 16 位 WAV | 无 FFmpeg 支持 | 22050 Hz；mono 16736 字节、stereo 33428 字节；moon 与 ref 两组解码结果分别逐字节相同 |

CLI 验证：`moonrun restricted.wasm -- wavpack-to-wav/tta-to-wav/shorten-to-wav/qoa-to-wav/ape-to-wav/mpc7-to-wav/mpc8-to-wav` 七个命令均以退出码 0 完成，且与对应 JS 输出逐字节相同（`cmp_arch_cli_js.mjs`）。

说明：APE 的每一帧需要反复调用 `decode_frame` 直到 `packet_done` 为真，本轮已修复只解出首个 4608 采样块的问题；Shorten 的 FATE 样本本身被截断，解码器像 FFmpeg 一样保留已完成的块。Musepack 的 ±1 差异已在手册记录，不宣称逐样本一致。
### PCM、电话与分块音频（本轮新增）

输出/参考生成：`scratch/lead-verify/test_telephony.mjs` 用 JS API 解码/编码为 WAV 与裸流；FFmpeg N-78313 生成或解码参考 PCM（`ref_*.pcm`），再由 FFmpeg 将我方 WAV 转为同一 raw 格式后逐字节/逐样本比较（`cmp_telephony.mjs`、`cmp_g722.mjs`、`test_dfpwm48.mjs`）。输入为 `base.wav`（44.1 kHz 立体声 0.5 s）重采样得到的 8 kHz 单声道 `base8k.wav`、16 kHz 单声道 `base16k.wav` 与 48 kHz 单声道 `base48k.wav`。

| 编解码 | 样本 / 输入 | 我方输出 | 结果 |
| --- | --- | --- | --- |
| G.711 A-law 编码 | `base8k.wav` → 4000 字节 | `alaw.raw`（FFmpeg 同输入） | 4000 字节与 FFmpeg 编码逐字节相同 |
| G.711 A-law 解码 | `alaw.raw`（4000 字节） | 8 kHz 单声道 s16 WAV（4000 样本） | 与 FFmpeg 解码 PCM 逐样本相同（最大差 0） |
| G.711 mu-law 编/解码 | 同上 | 4000 字节 / 4000 样本 | 编码逐字节相同，解码逐样本相同 |
| G.722 编码 | `base16k.wav`（8000 样本）→ 4000 字节 | `g722.raw`（FFmpeg 同输入） | 4000 字节与 FFmpeg 编码逐字节相同 |
| G.722 解码 | `g722.raw`（4000 字节） | 16 kHz 单声道 s16 WAV（8000 样本） | 与 FFmpeg 解码 PCM 逐样本相同（最大差 0） |
| G.726 编码 | `base8k.wav`，2/3/4/5 位 | 1000/1500/2000/2500 字节 | 四种码宽均与 FFmpeg 编码裸流逐字节相同 |
| G.726 解码 | FFmpeg 生成的 2/3/4/5 位 G.726 WAV 中提取的裸载荷 | 8 kHz 单声道 s16 WAV（各 4000 样本） | 四种码宽均与 FFmpeg 解码 PCM 逐样本相同（最大差 0）；小端模式 `wavToG726(le)`→`g726ToWav(le)` 长度与往返正常（旧 FFmpeg 无小端编码器，未做外部逐字节比对） |
| GSM 06.10 解码 | `.scratch/ima-game/gsm-export-gsm.gsm`（1089 字节，33 帧） | 8 kHz 单声道 s16 WAV（5280 样本） | 与 `gsm-export-gsm-ff.pcm` 逐样本相同（最大差 0） |
| GSM 06.10 编码 | `base8k.wav`（4000 样本）→ 25 帧 825 字节 | `tel_gsm.gsm` | FFmpeg 原始 GSM 解复用并解码我方输出得到的 PCM，与我方 `gsmToWav` 输出逐样本相同（最大差 0）；GSM 为有损语音编码，合成单音往返 SNR 约 4 dB 属正常，未据此判定缺陷 |
| GSM WAV49 | `base8k.wav` → 13 块 845 字节（末块补零） | `tel_gsm49.gsm` | `gsmToWav(..., {wav49:true})` 往返长度 4160 样本（13×320，含补零），非补零部分正常；旧 FFmpeg 不提供 WAV49 裸块编码/解复用，未做外部比对 |
| DFPWM 编码/解码 | `base8k.wav` → 500 字节；`base48k.wav`（24017 样本）→ 3000 字节 | 8 位单声道 WAV | 48 kHz 正弦输入解码输出 24000 个 u8 样本，计入解码器固定群延迟后 SNR 约 19.7 dB；8 kHz 不适用（1 位编解码未针对低频采样率设计），仅验证字节数与往返非静音 |

CLI 验证：16 条命令（`alaw-to-wav`、`mulaw-to-wav`、`wav-to-alaw`、`wav-to-mulaw`、`g722-to-wav`、`wav-to-g722`、`g726-to-wav`、`wav-to-g726`、`gsm-to-wav`、`gsm49-to-wav`、`wav-to-gsm`、`wav-to-gsm49`、`dfpwm-to-wav`、`wav-to-dfpwm` 等）均退出码 0，解码 WAV 与编码裸流均与 JS API 输出逐字节相同（`cmp_telephony_cli_js.mjs`）。GSM 补零、G726 非法码宽、G722/GSM/DFPWM 立体声输入拒绝等边界在 `telephony_audio_wbtest.mbt` 中回归。
### 块/分组音频与对应编码（本轮新增）

样本与脚本：`scratch/lead-verify/test_block.mjs`、`cmp_block2.mjs`、`test_multich.mjs`、`cmp_block_cli_js.mjs`；输入 `base48s.wav`（48 kHz 立体声 16 位）、`base48s24.wav`（48 kHz 立体声 24 位，FFmpeg 生成 WAVE_FORMAT_EXTENSIBLE）、`base48_4ch/6ch/8ch.wav`、`base16k.wav`、`base.wav`，以及仓库既有夹具 `.scratch/refdk/sbc/out_s16_1.sbc`、`.scratch/wavcheck/test.aptx` 与 `ref_test.aptx.pcm`、`.scratch/ima-game/daud-input.wav` / `daud-ref.302` / `daud-ref.pcm`。

| 编解码 | 样本 / 参数 | 结果 |
| --- | --- | --- |
| SBC 解码 | `out_s16_1.sbc`（5120 字节） | 解出 40 帧 16 kHz 单声道 WAV，10240 字节 PCM；帧循环与帧头一致 |
| SBC / mSBC 编码+解码 | `base48s.wav` → SBC 8041 字节；`base16k.wav` → mSBC 3762 字节（66×57） | 自往返：SBC 23936 帧、mSBC 7920 样本；按编解码器固有延迟对齐（SBC 146 样本、mSBC 73 样本）后 SNR 分别 63.62 dB / 61.97 dB。仅输出完整帧。 |
| 经典 aptX 解码 | `test.aptx`（8000 字节） | 32 位立体声 WAV 数据 64000 字节，与 `ref_test.aptx.pcm` **逐字节相同** |
| 经典 aptX 编码+解码 | `base.wav`（44.1 kHz 立体声 16 位，22050 帧）→ 22052 字节（补齐至 4 帧块） | 解码 22052 帧 s32 立体声；按 QMF 延迟 180 样本对齐后 SNR 45.04 dB；单声道输入被拒绝 |
| SMPTE 302M | `base48s.wav` 16 位 → 120024 字节；`base48s24.wav` 24 位 → 168024 字节；20 位 → 144024 字节 | 16/24 位编解码往返 PCM **逐字节相同**；16 位 4/6/8 声道与 24 位 2 声道均逐字节相同；24 位输入编成 20 位再解码 SNR 76.53 dB；单声道被拒绝 |
| Blu-ray LPCM | `base48s.wav` 16 位 → 96024 字节；`base48s24.wav` 24 位 → 144024 字节 | 16/24 位往返 PCM **逐字节相同**；4/6/8 声道 16 位亦逐字节相同；44.1 kHz 输入被拒绝 |
| D-Cinema DAUD 编码 | `.scratch/ima-game/daud-input.wav`（6 声道 96 kHz 16 位，FFmpeg EXTENSIBLE WAV） | 输出 93666 字节，与 FFmpeg `-f daud` 生成的 `daud-ref.302` **逐字节相同**（2000 帧/包：36000、36000、21654 字节载荷） |
| D-Cinema DAUD 解码 | `daud-ref.302` | 解出 6 声道 96 kHz 16 位 WAV，62436 字节 PCM 与 `daud-ref.pcm` **逐字节相同**；自身编码往返与输入 PCM 逐字节相同；非 6 声道输入被拒绝 |
| planar s16le / s16be | 由 `base48s.wav` 拆出的 2 声道 planar LE/BE 裸流 | 交织后的 WAV PCM 与原始交错 PCM **逐字节相同**；截断输入被拒绝 |

说明：FFmpeg 2016 构建没有 raw `s302m` / `pcm_bluray` 解复用器，因此这两项以编解码往返逐字节一致性验证（S302M、Blu-ray LPCM 的编码器与解码器为仓库内已移植实现）；aptX 以仓库既有 FFmpeg s32 参考 PCM 逐字节验证解码；DAUD 以 FFmpeg `-f daud` 输出逐字节验证；SBC 的编码器/解码器端口在仓库既有测试中已与 FFmpeg 对照，本轮补充端到端往返 SNR 与帧长度验证。

CLI 验证：13 条新增命令（`sbc-to-wav`、`wav-to-sbc`、`wav-to-msbc`、`aptx-to-wav`、`wav-to-aptx`、`s302m-to-wav`、`wav-to-s302m`、`bluray-lpcm-to-wav`、`wav-to-bluray-lpcm`、`daud-to-wav`、`wav-to-daud`、`planar-s16le-to-wav`、`planar-s16be-to-wav`）均退出码 0，13 组输出与 JS API 逐字节相同（`cmp_block_cli_js.mjs`）。`wav_to_daud` 默认按 D-Cinema 5.1/96 kHz 校验；`daud_to_wav` 的 `channels`/`sampleRate` 默认 6/96000。
### 音频编码（本轮新增）

样本与脚本：`scratch/lead-verify/test_encoders.mjs`、`gen_ours_dec.mjs`、`cmp_encoders.mjs`、`an_adpcm.mjs`、`an_mp3.mjs`、`cmp_enc_cli_js.mjs`；输入 `base.wav`（44.1 kHz 立体声 16 位）、`base48s24.wav`（48 kHz 立体声 24 位 EXTENSIBLE）、`base48s32.wav`（48 kHz 立体声 32 位）、`base8bit.wav`、`base8k.wav`、`base48k.wav`。参考输出由 FFmpeg N-78313 解码我方生成文件得到。

| 编码 | 样本 / 输出 | 结果 |
| --- | --- | --- |
| TTA 编码 | `base.wav`→`enc_out.tta`（10212 字节）；24 位→`enc_out24.tta`；8 位→`enc_out8.tta` | 我方 `ttaToWav` 与 FFmpeg 解码我方 `.tta` 的 PCM 对 8/16/24 位均**逐字节相同**（44100/88200/192000 字节）；8/16 位自往返 PCM 逐字节相同；24 位解码为 32 位左对齐 WAV；32 位输入拒绝 |
| WavPack 编码 | `base.wav`→`enc_wv16.wv`；24 位→`enc_wv24.wv`；32 位→`enc_wv32.wv` | 我方 `wavpackToWav` 与 FFmpeg 解码我方 `.wv` 的 PCM 对 16/24/32 位均**逐字节相同**（88200/192000/192000 字节）；16/32 位自往返逐字节相同；24 位左对齐 s32 与源一致；无损耗 |
| QOA 编码 | 8 kHz 单声道 4000 样本→1632 字节；48 kHz 单声道→9728 字节；44.1 kHz 立体声→17856 字节 | `qoaToWav` 往返样本数一致；对齐后 SNR：8 kHz 单声道 52.74 dB、48 kHz 单声道 68.15 dB、44.1 kHz 立体声 68.31 dB；`qoaf` 头与参考文件一致 |
| RoQ DPCM 编码/解码 | 44.1 kHz 立体声→44284 字节；8 kHz 单声道→4418 字节 | 立体声往返 30×735 帧对齐 SNR 50.33 dB；单声道 6×735 帧补零后对齐 SNR 43.29 dB；解码长度按 735 帧块补齐；非法声道数拒绝 |
| ADPCM WAV 编码 | IMA WAV / MS / Yamaha × blockSize 256、1024，`base.wav` | 生成合法 RIFF/WAVE（fmt tag 0x0011/0x0002/0x0020，fact 记录原始 22050 帧），FFmpeg 全部可解码；FFmpeg 解码的 MS/Yamaha PCM 与我方 `adpcmWavToWav` **逐字节相同**（最大差 0）；SNR：MS/Yamaha 44.84–44.89 dB、IMA 约 42 dB；FFmpeg 会输出补齐块的尾部（如 IMA-256 多 444 字节），我方按 fact 裁剪到 88200 字节 |
| ADPCM WAV 解码 | 上表自产 WAV | 三种编码、两种块大小均解出 16 位 PCM；IMA 实现与 FFmpeg 有细微差异（两者互比 SNR 45.18–46.29 dB，最大差 33 LSB；FFmpeg 对源 44.80 dB、我方 42.40 dB @256 块），不宣称逐样本相同 |
| MP2 编码 | `base.wav`→`enc_mp2_192.mp2`（12538 字节）、`enc_mp2_128.mp2`（8359 字节） | 我方 `mpegAudioToWav` 解码 46080 个 S16（=20×1152 帧立体声），与 FFmpeg 解码我方文件的 PCM **逐字节相同**；对齐后 SNR：192 kbit/s 42.41 dB、128 kbit/s 30.73 dB（延迟 962 样本） |
| MP3 编码 | `base.wav`→`enc_mp3_128.mp3`（8360 字节）、`enc_mp3_192.mp3`（12539 字节） | FFmpeg 可正常解码（46080 个 S16）；我方解码与 FFmpeg 解码我方文件：192 kbit/s 逐字节相同，128 kbit/s 仅 1022/46080 个样本差 ≤2 S16；对齐后相对源 SNR 15.32 dB（延迟 1512 样本）。同源 libmp3lame 参考 MP3 也仅 15.98 dB，符合 MP3 对纯音的编码特性；未写 ID3/Xing，非法码率被拒绝 |

CLI 验证：9 条新增命令（`wav-to-tta`、`wav-to-wavpack`、`wav-to-qoa`、`wav-to-roq-dpcm`、`roq-dpcm-to-wav`、`wav-to-adpcm-wav`、`adpcm-wav-to-wav`、`wav-to-mp3`、`wav-to-mp2`）全部退出码 0，9 组输出与 JS API 逐字节相同（`cmp_enc_cli_js.mjs`）。`--help` 已列出全部命令。
### 无损语音与 DSD 解码（本轮新增）

样本与脚本：`scratch/lead-verify/test_archival2.mjs`、`cmp24_final.mjs`、`cmp_arch2_cli_js.mjs`、`gen_dsf.mjs`、`chk_dsf.mjs`；MLP/TrueHD 夹具 `.scratch/_mlp_check/mlp16.mlp`/`mlp24.mlp`/`thd_51.thd`/`thd_stereo.thd`（FFmpeg 9.0.2 原生编码，FFmpeg 参考 PCM 同目录），G.723.1 夹具 `.scratch/g7231_dl/g7231.wav`（6.3k 裸流 2444 字节），DSF 为 `gen_dsf.mjs` 合成的单/双声道文件（本机 FFmpeg N-78313 无 DSF 支持，无法外部对照，以头部字段与解码一致性自验）。

| 解码 | 样本 | 结果 |
| --- | --- | --- |
| MLP 16 位 | `mlp16.mlp`（19672 字节） | 16 位 44.1 kHz 立体声 WAV，PCM 数据 44160 字节与 FFmpeg `mlp` 解码**逐字节相同** |
| MLP 24 位 | `mlp24.mlp`（41304 字节） | 24 位 96 kHz 立体声 WAV，28800 个样本与 FFmpeg s32 参考逐样本一致（`>>8` 对齐） |
| TrueHD 5.1 | `thd_51.thd`（83380 字节） | 24 位 48 kHz 6 声道 WAV，57600 个样本与 FFmpeg 参考逐样本一致 |
| TrueHD 立体声 | `thd_stereo.thd`（44322 字节） | 24 位 48 kHz 立体声 WAV，24000 个样本一致；畸形输入拒绝 |
| G.723.1 | `g7231.wav` 裸流（6.3k/5.3k/SID 混合） | 单声道 8 kHz 16 位 WAV 26400 个样本，与 FFmpeg `g723_1` 解码**逐字节相同**；SID 帧 4 字节成帧正确（wbtest 内联 SID 帧 2×240 样本） |
| DSD/DSF | 合成单声道（1000 字节 DSD、LSB/MSB=8、块 4096）与双声道（2×512 字节） | float32 WAV：单声道 1000 个样本、双声道交错 2048 个样本，采样率 352800（2822400/8），DSF 平面分块与末块 padding 处理正确；畸形/截断输入拒绝 |

CLI 验证：5 条新增命令（`mlp-to-wav`、`truehd-to-wav`、`g7231-to-wav`、`dsf-to-wav`、`dff-to-wav`）退出码 0；7 组样本（含两个 DSF）CLI 与 JS 输出逐字节相同（`cmp_arch2_cli_js.mjs`）。`Dff` 与 `Dsf` 共用同一条解码路径（`dsd_file_to_wav`），DFF 仅缺可交叉的样本文件，接线一致。

补：DFF DST 压缩解码——`dffToWav` / CLI `dff-to-wav` 对 `DST ` 压缩 DSDIFF（`DSTF` 帧）逐帧经受限 `DstDecoder`（DST 滤波器组 + DSD 合成滤波）解码为同样的 float32 WAV；FFmpeg FATE `dst-64fs44-2ch.dff` 夹具（4836 字节）解出 4704 帧×2 声道，PCM 数据 37632 字节 md5 `c8f5f98c983ef30f8b4a8c6f17c3e4b3` 与 FFmpeg 9.0.3 参考一致；CLI↔JS 逐字节相同（37688 字节，`cmp_dff_dst.mjs`）；畸形 DST 帧计数按 `DECODE_ERROR` 拒绝（`archival_audio2_wbtest.mbt` 新增 1 项，总 98）。本机 FFmpeg N-78313 不支持 DST 解码（报 not yet implemented），故以 FATE 参考 md5 核对。

补：SWF 音轨提取——FFmpeg `-c:a libmp3lame -f swf` 写出 `gen.swf`（9059 字节，MP3 44.1 kHz 立体声），`swfAudioToWav` 解出 48384 个样本并按容器 skip_samples 裁剪后与 FFmpeg 解码（96768 字节 PCM）**逐字节相同**；CLI↔JS 逐字节相同（96812 字节含头）。pcm_u8/s16le/SWF ADPCM 路径为内部一致性验证（FFmpeg 封装仅写 MP3）。畸形 SWF 按 `DECODE_ERROR` 拒绝（wbtest 1 项，总 68）。### 其余音频容器解码（本轮新增）

补：SIFF 纯音频——脚本按 siff.c 头格式合成 `gen.siff`（4036 字节，pcm_u8 8000 Hz，FFmpeg 可读），`siffAudioToWav` 解出 4000 个样本与 FFmpeg s16 参考**逐字节相同**（8000 字节）；CLI↔JS 逐字节相同；wbtest 内联头构造覆盖正/负样本映射与截断拒绝（总 69 项）。VBV1 视频+音频形态未接。
样本与脚本：`scratch/lead-verify/gen_pcm_containers.mjs`、`cmp_pcm_containers.mjs`、`cmp_pcm_containers_cli_js.mjs`；VOC 由 FFmpeg `-f voc` 写出（pcm_u8、10989 Hz——FFmpeg 对 11025 的 VOC 量化率，两侧公式一致），PVF/EPAF/8SVX/16SV 由脚本合成（FFmpeg N-78313 均可读取并给出参考 s16le PCM）。
补：LXF 音轨——脚本按 lxfdec.c 构造 `gen.lxf`（1040 字节：元数据包 + 音频包，含 LEITCH 同步、包头 4 字节反码校验和、fields@32/40 偏移），FFmpeg 识别为 pcm_s16le_planar 48 kHz 立体声；`lxfAudioToWav` 解出 200 帧×2 声道与 FFmpeg s16 参考**逐字节相同**（800 字节）；CLI↔JS 逐字节相同；20 位 pcm_lxf 变体明确 `DECODE_ERROR`（wbtest 1 项，总 70）。视频包路径未接。


补：VQA 音轨——脚本按 westwood_vqa.c 构造 gen_vqa_snd0/snd1/snd2.vqa（VQHD+FINF+音频块）。SND0（pcm_u8）与 FFmpeg s16 参考**逐字节相同**（8000 字节）；SND2（IMA WS）样本数一致（16000）但解码值与 FFmpeg 有差异（已记录的解码语义偏差，CLI 与 JS 一致）；SND1 的合成参考 FFmpeg 亦无法解码（无外部对照），使用本包自带解码器。畸形/空输入拒绝（wbtest 1 项，总 71）。视频流未接。
| 容器 | 样本 | 结果 |

补：探测扩展——probe/probe_media 覆盖上述容器（CLI 与 JS 输出一致）；验证抽查：VOC/PVF/EPAF/SIFF/SWF/LXF/VQA/16SV 合成或 FFmpeg 写样本全部返回正确 format/codec/rate/channels/duration；FLAC/APE/MPC/TTA/WV/THD 用真实样本验证；QOI/JPEG 图像回退保持不变（回归测试覆盖）。
| --- | --- | --- |

补：校验和工具——纯 MoonBit 实现 MD5（RFC 1321）与 CRC-32（IEEE/zlib 多项式），
estricted/media/checksums.mbt + 2 项 wbtest（七条 RFC 向量全对、CRC 校验值 0xCBF43926 与 Node zlib.crc32 一致）。JS md5/crc32、CLI md5/crc32 接线完成；与 Node crypto/zlib 交叉验证一致（base.wav md5=f5d741fe...、gen.voc crc32=37ed180f）。总 73 项。
| VOC | `gen.voc`（5554 字节，FFmpeg 写） | 16 位 10989 Hz 单声道 WAV，11026 字节 PCM 与 FFmpeg 解码**逐字节相同**；VOC 率量化公式两侧一致 |

补：标签封装修正——带 tags 的 envelope 重建保留 {ok, probe:{format+tags, streams}} 结构（此前误把内层平铺，JS .probe 访问丢失 wrapper，已修正并经 gen.ogg encoder 标签验证）；原生 FLAC 的 Vorbis 注释暂不解析（tags 恒空，待补）。


补：静帧与字幕封装——imagesToMp4（PNG 2×500 ms）FFmpeg 识别 png 轨、imagesToMkv 识别 mpng 轨（各 1139/1573 字节）；subtitlesToMp4/subtitlesToMkv（SRT 两条 cue）FFmpeg 回提取 SRT 文本与时间戳**完全一致**（subs.mp4 tx3g、subs.mkv subrip）；muxer 校验空文本/乱序/重叠 cue。CLI/JS 全部接线（总测试 73 不变，封装走既有 subtitle muxer 测试）。
补：探测元数据标签——probe 封装对 WavPack/Ogg(FLAC/Vorbis/Speex) 附带 format.tags（如 gen.ogg 的 encoder=Lavc57.24.101 libvorbis 已验证）；原生 FLAC 解封装器暂未解析 Vorbis 注释（tags 恒空，已记录）；envelope 的 ok 字段在带标签重建后保留。
| PVF | `gen.pvf`（合成 s16be 8000 Hz） | 字节交换后与 FFmpeg **逐字节相同**（8000 字节） |

补：ATRAC1（AEA）——eaToWav / CLI ea-to-wav 解码 MD STUDIO AEA 到 float32 WAV（44.1 kHz，512 样本/声单元）；FFmpeg 对照 	est_tones_small.aea 的 236544 个 float **逐字节相同**（0 差异），CLI↔JS 逐字节一致（946232 字节）；trac_audio_wbtest.mbt 1 项（畸形/空输入拒绝）。总 74 项。
| EPAF | `gen.epaf`（合成 le s16le 8000 Hz） | 直通 16 位 WAV 与 FFmpeg **逐字节相同**（5976 字节） |

补：WMA 编码——wavToWma / CLI wav-to-wma 输出 RIFF/XWMA 容器（dpds 为累计解码字节数，修正后 FFmpeg 识别 duration 0.51s / 129 kb/s）；编码器包字节与 FFmpeg 9 固定向量一致，FFmpeg 2016 可解码但对齐 SNR 12.74 dB（旧解码器版本差异，已记录）；CLI↔JS 逐字节一致（8281 字节）；wma_enc_container_wbtest.mbt 1 项（版本/码率拒绝）。总 75 项。
| 8SVX | `gen_8svx.form`（合成 s8 单声道） | 解码正常；FFmpeg 按**无符号** u8 读未压缩 8SVX，本包按 IFF 规范**有符号**解码，故两者在高位置位字节处不同（已记录的语义差异）；16SV 路径无歧义 |

补：xWMA 解码——xwmaToWav / CLI xwma-to-wav 解 WMA v1/v2 到 16 位 WAV；对齐/舍入修正（不加 flush 帧、不 skip 开头）后与 FFmpeg 解码 45056 样本**差异全部 <= 1 LSB**（SNR 68.85 dB），CLI↔JS 逐字节一致（90156 字节）；xwma_audio_wbtest.mbt 1 项（畸形/空输入拒绝）。总 76 项。

补：CAF/ALAC 解码——cafAlacToWav / CLI caf-alac-to-wav 解析 CAF 的 desc、kuki（旧式 frmaalac+36 字节 atom 与新式 24 字节 cookie）、pakt（MP4 变长包长表）与 data，经受限 ALAC 解码器输出 16 位或左对齐 32 位 WAV；FFmpeg 样本 caf_alac16.caf（8 kHz 单声道 16 位，含 remainder 裁剪）、caf_alac_st44.caf（44.1 kHz 立体声）、caf_alac_s16.caf（48 kHz 16 位）、caf_alac_s24.caf（48 kHz 24 位）的 WAV PCM 数据与 FFmpeg 参考**逐字节相同**（0 差异）；CLI↔JS 逐字节一致（cmp_caf_alac_cli_js.mjs）；caf_alac_wbtest.mbt 内联 331 字节 FFmpeg 夹具（80 样本）并拒绝非 CAF/畸形输入。总 78 项。

补：CAF/ALAC 编码——wavToCafAlac / CLI wav-to-caf-alac 将单声道/立体声 16/24/32 位整数 PCM WAV 编码为完整 CAF v1（desc+kuki+data+pakt，MP4 变长包长表）；FFmpeg 解码我方 CAF 与原始 WAV PCM 逐字节相同（16 位单声道 2000 帧、16 位立体声 13230 帧、24 位立体声 14400 帧、32 位单声道 14400 帧，均 0 差异）；我方解码器解码结果与原始/FFmpeg 逐字节一致（24/32 位按 FFmpeg s32 左对齐比对）；CLI↔JS 逐字节一致（cmp_caf_alac_enc_cli_js.mjs）；caf_alac_wbtest.mbt 增 2 项编码往返（跨 4096 包边界单声道、立体声）。总 80 项。

补：SWF MP3 音频封装——wavToSwf / CLI wav-to-swf 将 11025/22050/44100 Hz 单/立体声 WAV 编为 MP3 帧并写入 FWS（v4；avm2 选项写 v9+FileAttributes）的 SoundStreamHead2/SoundStreamBlock 标签；FFmpeg 识别为 swf/mp3 并可解码（44.1 kHz 立体声 128 kbit/s、22.05 kHz 单声道 64 kbit/s），我方 swfAudioToWav 解码 PCM 与 FFmpeg 解码**逐字节相同**（含 avm2 共 3 组，0 差异）；CLI↔JS 逐字节一致（cmp_swf_cli_js.mjs，3 组）；audio_encoders_wbtest.mbt 新增 FWS/v9 往返与 16 kHz 拒绝测试。总 81 项。

补：附加 PCM 容器——IRCAM、SoX、NIST SPHERE、AVR、Psion WVE 读写接线（JS `ircamToWav`/`soxToWav`/`sphereToWav`/`avrToWav`/`wveToWav`、`wavToIrcam`/`wavToSox`/`wavToSphere`/`wavToWve`；CLI 对应连字符命令）。FFmpeg 交叉验证：FFmpeg 生成的 IRCAM（s16le）与 SoX（s32le）文件我方解码与 FFmpeg 解码**逐字节相同**；我方写的 IRCAM（s16le/alaw）、SoX（le/be 32 位）、NIST SPHERE（s16le）、WVE（A-law 8 kHz）与合成 AVR（s16be 头）经 FFmpeg 解码的 PCM 均与原始/参考**逐字节相同**（0 差异）；CLI↔JS 逐字节一致（cmp_pcm_more_cli_js.mjs）；pcm_containers_wbtest.mbt 新增 IRCAM/SoX/SPHERE 往返与 WVE 往返/拒绝测试。总 83 项。

补：Yamaha SMAF（MMF）——mmfToWav / CLI mmf-to-wav 解析 MMMD/ATR 轨与 Awa 波形块，用受限 Yamaha ADPCM 解码器输出 16 位 WAV；FFmpeg 生成的 1116 字节 MMF（8 kHz 单声道）我方解码 PCM 与 FFmpeg 解码**逐字节相同**（4096 字节，0 差异）；CLI↔JS 逐字节一致（cmp_mmf_cli_js.mjs）；pcm_containers_wbtest.mbt 新增畸形输入拒绝测试。总 84 项。

补：MACE（AIFC MAC3/MAC6）与 MSN Siren（WAV 0x028e）——aiffToWav 扩展支持 AIFC MACE3/MACE6（受限 MaceDecoder 逐组解码为 16 位 WAV），FFmpeg FATE AIFC 夹具 md5 与参考完全一致（mace3 405ea765…、mace6 d1b7bf8a…，各 8160 字节 PCM）；msnsirenToWav / CLI msnsiren-to-wav 支持 Microsoft Siren mono WAV（40 字节帧，float→s16 用 FFmpeg lrintf 舍入规则），FATE msnsiren2 夹具 65280 样本与参考最大差 1 LSB（仅 11 个样本差 1）；CLI↔JS 逐字节一致（cmp_siren_mace_cli_js.mjs）；pcm_containers_wbtest.mbt 新增 Siren 拒绝测试。总 85 项。

补：RealAudio 14.4/28.8 裸流解码——ra144ToWav / CLI ra144-to-wav 与 ra288ToWav / CLI ra288-to-wav（显式 SAMPLE_RATE，默认 8000）；FFmpeg FATE 夹具（ra_144 2400 字节 → 1920 样本/包共 19200 样本，ra_288 380 字节 → 160 样本/包共 1600 样本）对照：RA14.4 PCM **逐字节相同**（38400 字节），RA28.8 最大差 1 LSB（仅 5 个样本差 1，符合现有参考容差）；CLI↔JS 逐字节一致（cmp_ra_cli_js.mjs）；pcm_containers_wbtest.mbt 新增畸形输入拒绝测试。总 86 项。

补：ATRAC3（WAV 容器）——atrac3ToWav / CLI atrac3-to-wav 解析 WAV fmt tag 0x0270 与 14 字节 codec data，按 block_align 包驱动受限 Atrac3Decoder 输出 16 位 WAV；FFmpeg FATE WAV 066 夹具（17 帧、192 字节包）解码后按参考 stride=23 抽样 1514 点与参考 **最大差 0**（全部一致）；CLI↔JS 逐字节一致（cmp_at3_cli_js.mjs）；pcm_containers_wbtest.mbt 新增拒绝测试。总 87 项。

补：Sierra SOL——solToWav / CLI sol-to-wav 解码 pcm_u8、pcm_s16le 与 DPCM 模式 1–3（受限 SolDpcmDecoder 跨包保持预测器，pcm_u8 提升为 16 位 WAV）；按 FFmpeg FATE 合成用例生成 5 个 SOL 样本（4108 字节负载、多种 magic/flags），我方 PCM 与 FFmpeg 解码**逐字节相同**，且与既有参考 md5（b39081ec…、16d898a3…、584de01b…、b5a6a26c…、6486162b…）全部 MATCH；CLI↔JS 逐字节一致（cmp_sol_cli_js.mjs）；pcm_containers_wbtest.mbt 新增畸形拒绝测试。总 88 项。

补：CRYO APC——apcToWav / CLI apc-to-wav 解析 32 字节头与 ADPCM IMA APC 包，用 offset 20 的 8 字节初始 predictor 初始化受限 ADPCM 解码器并保持跨包状态；按 FFmpeg FATE 合成用例生成的单/双声道 APC 样本（4103 字节负载），我方 PCM 与 FFmpeg 解码**逐字节相同**且与参考 md5（a4bd1454…、289fc340…）MATCH；CLI↔JS 逐字节一致（cmp_apc.mjs）；pcm_containers_wbtest.mbt 新增拒绝测试。总 89 项。

补：MP3 ID3/Xing 封装——wavToMp3 扩展选项 xing/title/artist/album（wav_to_mp3_tagged / CLI wav-to-mp3-tagged），xing=true 前插 CBR Info 帧（符合 MPEG 帧头，frames/bytes/TOC/quality 字段，解析自真实首帧；低码率帧容不下时拒绝），非空标签写入 ID3v2.4；FFmpeg 正确识别并显示 title/artist/album，解码 PCM 与未封装裸流**逐字节相同**（我方与 FFmpeg 均如此，3 组）；CLI↔JS 逐字节一致（cmp_mp3_tag_cli_js.mjs）；audio_encoders_wbtest.mbt 新增 Info/ID3 保持 PCM 一致测试。总 90 项。

补：Amiga MAUD——maudToWav / CLI maud-to-wav 解码 IFF FORM/MAUD 的 MHDR/MDAT（pcm_s16be、pcm_u8、A-law、mu-law，8 位提升为 16 位 WAV）；合成 4 种编码的 MAUD 文件经我方与 FFmpeg 解码 PCM **逐字节相同**（各 4000 字节，0 差异）；CLI↔JS 逐字节一致（cmp_maud.mjs）；pcm_containers_wbtest.mbt 新增拒绝测试。总 91 项。

补：Matroska 音频封装（FLAC）——flacToMkv / wavToMkvFlac 与 CLI flac-to-mkv / wav-to-mkv-flac 使用受限 EBML 写入器输出 audio-only Matroska（A_FLAC，CodecPrivate=fLaC+STREAMINFO，每 FLAC 帧一个 block，时间戳由样本位置换算）；FFmpeg 解码我方 MKV 得到 PCM 与原始 WAV **逐字节相同**（52920 字节，0 差异），两种入口输出 MKV 字节相同；CLI↔JS 逐字节一致（cmp_mkv_cli_js.mjs）；audio_encoders_wbtest.mbt 新增 EBML/A_FLAC 与畸形拒绝测试。总 92 项。

补：Matroska Vorbis 音频封装——vorbisToMkv / wavToMkvVorbis 与 CLI vorbis-to-mkv / wav-to-mkv-vorbis 构造 Xiph-laced 三头 CodecPrivate，按 Ogg demux 的包 pts/duration 写 block（`A_VORBIS`）；FFmpeg 解码我方 MKV 得到的 PCM 与解码源 Ogg Vorbis **逐字节相同**（53248 字节，0 差异），两个入口输出 MKV 字节相同；CLI↔JS 逐字节一致（cmp_mkv_cli_js.mjs，含 flac 共 4 组）；audio_encoders_wbtest.mbt 新增 EBML/A_VORBIS 与畸形拒绝测试。总 93 项。

补：Matroska MP3 音频封装——mp3ToMkv / wavToMkvMp3 与 CLI mp3-to-mkv / wav-to-mkv-mp3 使用 av_mp3_open 跳过后缀标签/Info 帧，按帧时间戳写 `A_MPEG/L3` block；FFmpeg 解码我方 MKV 的 PCM 与解码 raw MP3 **逐字节相同**（55296 字节，0 差异；raw/tagged/直接 wav 转 MKV 三组 MKV 字节相同）；CLI↔JS 逐字节一致（cmp_mkv_cli_js.mjs，含前 4 组共 7 组）；audio_encoders_wbtest.mbt 新增 EBML/A_MPEG/L3 与畸形拒绝测试。总 94 项。

补：Matroska ALAC 音频封装——wavToMkvAlac / CLI wav-to-mkv-alac 将 16/24/32 位单/立体声 WAV 经受限 ALAC 编码器写入 `A_ALAC`（CodecPrivate 为 24 字节 ALACSpecificConfig）；FFmpeg 解码 16 位立体声 MKV ALAC PCM 与源 WAV **逐字节相同**（52920 字节），24 位单声道解码结果与 CAF ALAC 的 FFmpeg s32 参考**逐字节相同**（115200 字节，0 差异）；CLI↔JS 逐字节一致（cmp_mkv_cli_js.mjs，含前 7 组共 9 组）；audio_encoders_wbtest.mbt 新增 EBML/A_ALAC 与拒绝测试。总 95 项。

补：Xilam DERF / Marble WADY——derfToWav / wadyToWav 与 CLI derf-to-wav / wady-to-wav 解析 DERF/WADY 头并用受限 DerfWadyDecoder（WADY 取 offset 5 的 scale）跨包解码为 16 位 WAV；按 FFmpeg FATE 合成用例生成的 4 个样本（单/双声道 × DERF/WADY）我方 PCM md5 与参考全部 MATCH（cab3a702…、4ae3c60f…、196268cd…、f52c5a89…）；CLI↔JS 逐字节一致（cmp_dw.mjs）；pcm_containers_wbtest.mbt 新增拒绝测试。总 96 项。

补：AIFC IMA4——aiffToWav / CLI aiff-to-wav 新增 `ima4` 解码分支（受限 AdpcmImaQtDecoder 逐 34×channels 字节块解码，按 COMM 采样数裁剪为 16 位 WAV）；FFmpeg 生成的 44.1 kHz 单声道 AIFC IMA4 样本我方解码 PCM 与 FFmpeg **逐字节相同**（8832 字节，0 差异）；CLI↔JS 逐字节一致（cmp_ima4.mjs）；audio_containers_wbtest.mbt 新增静音块解码测试。总 97 项。

补：AIFC SDX2/CBD2/ADP4——aiffToWav 新增 sdx2_dpcm/cbd2_dpcm（AiffDpcmDecoder）与 adpcm_ima_ws（Westwood IMA ADP4）分支，按包解码并裁剪为 16 位 WAV；FFmpeg FATE 的 6 个 AIFC 夹具（单/双声道 × SDX2/CBD2/ADP4）我方解码 PCM md5 与参考全部 MATCH（3c8e0a4f…、5009a72e…、7ec0cbff…、0a85d7f8…、241bd3d5…、952274cc…）；CLI↔JS 逐字节一致（cmp_aifc_dpcm.mjs）。总 97 项（无新增单元测试）。

补：AIFC GSM / G.722 / G.726——aiffToWav 新增 gsm（GsmDecoder）、adpcm_g722（G722Decoder，逐包保持状态）与 adpcm_g726le（G726Decoder 5 位小端）分支，按 COMM/可用块数裁剪为 16 位 WAV；用受限编码器生成 raw GSM/G.722/G.726 负载并封装为 AIFC 后，AIFC 解码结果与 raw 解码参考 PCM **逐字节相同**（分别为 4160/8000/4000 字节）；CLI↔JS 逐字节一致（cmp_aifc_tel.mjs）。总 97 项。

补：WAV RIFF INFO 标签写入——新增 `wavSetTags(input, { title, artist, album, comment, date, genre, copyright, language, track, encoder, encodedBy, timecode })` 与 CLI `wav-set-tags INPUT OUTPUT [KEY=VALUE ...]`，复用受限 `wav_add_tags` 重建 `LIST`/`INFO` 块（保留 `fmt `/`data` 等其他块并重写 RIFF/RF64 大小，空值跳过，空列表移除 INFO，未知泛型/4CC 键拒绝）；真实样本 `base.wav` 写入 12 个标签后 FFmpeg N-78313 读回全部 metadata，解码 PCM 与输入 **逐字节相同**（88200 字节），替换/清空标签后 PCM 仍一致；CLI↔JS 输出逐字节相同（88466 字节，`cmp_wav_tags.mjs`）；`audio_containers_wbtest.mbt` 新增替换/清空/未知 key/非 RIFF 拒绝测试。总 99 项。

补：FLAC VORBIS_COMMENT 标签写入——新增 `flacSetTags(input, { KEY: value })` 与 CLI `flac-set-tags INPUT OUTPUT [KEY=VALUE ...]`，复用受限 `flac_add_tags` 替换 Vorbis comment 块（保留 STREAMINFO/SEEKTABLE/PADDING 与音频帧，空对象移除 comment 块，key 含 `=`/NUL 拒绝）；在 FFmpeg 生成与受限编码器生成的 FLAC 上都写入 9 个字段（TITLE/ARTIST/ALBUM/DATE/GENRE/TRACKNUMBER/DESCRIPTION/ALBUMARTIST/CUSTOM），FFmpeg N-78313 读回全部字段且解码 PCM 与未加标签输入 **逐字节相同**（88200 字节）；两组 CLI↔JS 输出逐字节相同（14621/6358 字节，`cmp_flac_tags.mjs`）；`audio_containers_wbtest.mbt` 新增写入/替换/清空/非法 key/非 FLAC 拒绝测试。总 100 项。

补：Ogg/Theora 写入（重封装）——新增 `oggTheoraRemux(input, { tags } = {})` 与 CLI `ogg-theora-remux INPUT OUTPUT [KEY=VALUE ...]`，复用受限 Ogg/Theora muxer：从 `av_ogg_theora_open` 取三头 extradata 与逐帧 data/pts/keyframe 重写识别/注释/设置头包和数据页（保留原 serial；不提供 Theora 编码器，输入为既有 Ogg/Theora 逻辑流，多路音频逻辑流丢弃）；`tags` 省略时保留输入 Vorbis comment，传入对象或 CLI KEY=VALUE 时替换，空对象清空；FFmpeg libtheora 生成的 32×32 5fps 3 帧样本重封装后 FFmpeg 解码 yuv420p 原始帧与源 **逐字节相同**（4608 字节），注释头 `TITLE=Remux`/`ARTIST=Band` 被本树 demuxer 读回且再次保留重封装逐字节相同；CLI↔JS 逐字节相同（保留 4305 字节、带标签 4300 字节，`cmp_theora_remux.mjs`）；`video_containers_wbtest.mbt` 新增真实夹具重封装/标签/清空/畸形拒绝测试。总 101 项。

补：ADPCM WAV 更多变体解码——`adpcmWavToWav` 新增 WAV format tag 0x0010/0x0017（`adpcm_ima_oki`）、0x0200（`adpcm_ct`）、0x0061（`adpcm_ima_dk4`）、0x0062（`adpcm_ima_dk3`）到受限 `AdpcmDecoder` 的映射（沿用现有 block_align 分块循环与 fact 裁剪；DK3 保持仅立体声约束）；与 FFmpeg N-78313 用 7 组合成 WAV（OKI 单/双声道、CT 单/双声道、DK4 单/双声道、DK3 双声道）逐字节比对全部一致（PCM 512/512/512/512/484/968/512 字节，md5 与参考相同）；CLI↔JS 输出逐字节相同（`cmp_adpcm_var.mjs`）；`audio_encoders_wbtest.mbt` 新增合成夹具 md5 断言与 DK3 单声道/未知 tag 拒绝测试。总 102 项。

补：AU IEEE float 与 G.72x 解码——`au_to_wav` / JS `auToWav` / CLI `au-to-wav` 新增 tag 6（pcm_f32be）、tag 7（pcm_f64be）、tag 24（G.722）与 tag 23/25/26/0x37323632（G.726LE 2–5 位）；float32 输出 32 位 IEEE float WAV，float64 输出 WAVE_FORMAT_EXTENSIBLE 64 位 float WAV（WavMuxer 新增 64 位 float 支持），G.72x 输出 16 位 WAV（G.726 每字节 2–5 位、G.722 每字节 2 样本）；FFmpeg N-78313 生成的 AU float32/float64/G.722 与合成的 G.726 2/4 位 AU 解码 PCM 与 FFmpeg **逐字节相同**（f32 16000、f64 32000、g722 8000 字节；g726 2/4 位 8000 字节），G.726 3/5 位输出 8000 字节与既有 raw g726le 参考 `ref_g726_{3,5}.pcm` 逐字节相同（旧 FFmpeg 的 AU 路径对 3/5 位丢末样本并告警，以 raw 参考核对）；CLI↔JS 7 组输出逐字节相同（16056/32080/8044/8044×4 字节，`cmp_au_ext.mjs`）；`audio_containers_wbtest.mbt` 新增 float32/float64/G.722/G.726LE 与立体声 G.722 拒绝测试。总 103 项。

补：AIFC float64 解码——`aiff_to_wav` / JS `aiffToWav` / CLI `aiff-to-wav` 新增 `fl64`（pcm_f64be）分支，输出 WAVE_FORMAT_EXTENSIBLE 64 位 IEEE float WAV（复用 `acw_float64_wav_from_bits`）；FFmpeg N-78313 生成的 8 kHz 单声道 AIFC fl64 样本（32072 字节）经我方解码后由 FFmpeg 读为 f64le 的原始数据与直接解码该 AIFC 的 FFmpeg 参考 **逐字节相同**（32000 字节）；CLI↔JS 输出逐字节相同（32080 字节，`cmp_aifc_f64.mjs`）；`audio_containers_wbtest.mbt` 新增 fl64 -> 64 位 float WAV 头与数据字节测试，原“未知 AIFC 压缩拒绝”改测未知标签。总 104 项。

补：Wave64 float 与多声道——`w64_to_wav` 支持 pcm_f64le（输出 WAVE_FORMAT_EXTENSIBLE 64 位 float WAV）；`wav_to_w64` 支持 IEEE float32/float64 WAV 输入及 1–64 声道，>2 声道与 64 位 float 写 WAVE_FORMAT_EXTENSIBLE（W64Muxer 增加 channel_mask/扩展头与 raw bytes 写入）；FFmpeg N-78313 生成/解码交叉验证：w64 f64→wav、f32/f64 wav→w64、自写 w64 f64 往返与 6 声道 wav↔w64 往返解码 PCM 与 FFmpeg **逐字节相同**（f64 32000、f32 16000、6ch s16 105840 字节）；CLI↔JS 6 组输出逐字节相同（`cmp_w64_ext.mjs`）；`audio_containers_wbtest.mbt` 新增 float32/float64/6 声道 roundtrip 测试并把 >2 声道拒绝测试改为畸形输入拒绝。总 105 项。

补：批量取帧——新增 `decodeVideoFrames(input)`（Ogg Theora）、`decodeH263Frames(input)`、`decodeH261Frames(input)` 一次性解码全部帧返回 `{info, frames}`，以及 CLI `decode-video-frames`、`h263-decode-frames`、`h261-decode-frames` 写出 `PREFIX.N.raw` 并打印汇总 JSON；Theora 3 帧夹具每帧与单帧 `decodeVideoFrame` 完全一致；H.263/25 帧与 H.261/25 帧每帧与单帧结果一致且 H.263 与 FFmpeg framemd5 全部 25 个哈希匹配（旧 rawvideo 在 H.263 时间戳缺口处重复一帧，故以 framemd5 核对；H.261 raw 拼接逐字节相同 3801600 字节）；CLI↔JS 3 组逐帧输出逐字节相同（`cmp_video_batch.mjs`）；`video_containers_wbtest.mbt` 与 `video_codecs_wbtest.mbt` 各新增测试。总 107 项。

补：Ogg Vorbis 重封装——新增 `oggVorbisRemux(input, { tags } = {})` 与 CLI `ogg-vorbis-remux INPUT OUTPUT [KEY=VALUE ...]`，复用受限 Ogg Vorbis muxer 复制 id/comment/setup 头与全部音频包（按 packet duration+end_trim 重建 granule 并按 total_samples 裁剪末包；tags 省略保留原 comment 字节，传入对象/KEY=VALUE 重建注释头，空对象清空）；真实 `vorbis.ogg` 重封装（保留与替换 TITLE/ARTIST）后 FFmpeg 解码 s16le PCM 与源 **逐字节相同**（88320 字节），FFmpeg 读回 TITLE/ARTIST 流元数据；CLI↔JS 2 组输出逐字节相同（6430/6418 字节，`cmp_vorbis_remux.mjs`）；`ogg_audio_wbtest.mbt` 新增包头/包数据保留、标签替换/清空与畸形拒绝测试。总 108 项。

补：SBC 高级参数——`wavToSbc` / JS 新增 `{ bitRate, maxDelay, bitpool }` 选项（`wavToSbc(input, { msbc, bitRate, maxDelay, bitpool })`），CLI `wav-to-sbc [BIT_RATE MAX_DELAY BITPOOL] INPUT OUTPUT` 支持显式三参数，底层复用受限 `SbcEncoder::new(bit_rate/max_delay/bitpool)`；真实 44.1 kHz 立体声 `base.wav` 编码：默认 bitpool 17（8084 字节）、`bitRate=256000,maxDelay=13000,bitpool=40` 得 bitpool 40（15824 字节）、`bitRate=192000` 得 bitpool 29（12040 字节），CLI↔JS 3 组逐字节相同（`cmp_sbc_opts.mjs`），三组输出经本树 SBC 解码均为 88108 字节 WAV；越界 bitpool=256 按 `ENCODE_ERROR` 拒绝，非法负值由 JS `RangeError` 拒绝；`block_audio_wbtest.mbt` 新增 bitpool 帧头/长度/往返/越界测试。本机 FFmpeg N-78313 无 SBC 编解码器，SBC 仍无外部对照。总 109 项。

补：image2pipe 拆分——新增 `image2Split(input, { codec = "auto" } = {})` 与 CLI `image2-split auto|png|mjpeg|dpx INPUT OUTPUT_PREFIX`（写 `PREFIX.N.img` 并打印 info），复用受限 `av_image2_sniff`/`av_image2_split` 拆分串联 PNG/MJPEG/DPX；FFmpeg N-78313 生成的 3 帧 32×24 PNG/JPEG image2pipe 流（1146/3354 字节）拆分后每帧与 CLI 输出逐字节一致，CLI↔JS 全部一致，拆分帧拼接回输入逐字节相同，info 报告 codec/frame_count；`video_containers_wbtest.mbt` 新增合成 2 帧 PNG/MJPEG 拆分/自动探测/不支持 codec/畸形拒绝测试。总 110 项。

补：原生 FLAC→Ogg FLAC 重封装——新增 `flacToOggFlac(input)` 与 CLI `flac-to-ogg-flac INPUT.flac OUTPUT.oga`，复用受限 `av_flac_open_with_metadata`/`OggFlacMuxer` 拷贝 STREAMINFO、全部 metadata blocks（Vorbis comment 提前并修正 last-block 标志）与 CRC 校验过的音频帧，无 metadata 时补空 VORBIS_COMMENT；FFmpeg N-78313 生成带 title/artist 标签的 FLAC 重封装后 FFmpeg 解码 s16le PCM 与源 FLAC **逐字节相同**（88200 字节），FFmpeg 读回 TITLE/ARTIST；本树 `oggFlacToWav` 与 `flacToWav` 输出逐字节相同（88244 字节）；CLI↔JS 输出逐字节相同（14799 字节，`cmp_flac_ogg.mjs`）；`ogg_audio_wbtest.mbt` 新增帧/标签保留、无 metadata 空 comment 与畸形拒绝测试。总 111 项。

补：RIFF/FLAC 标签读取——新增 `wavReadTags(input)` / `flacReadTags(input)`（返回标签对象）与 CLI `wav-read-tags`/`flac-read-tags` 打印 JSON，复用 `wav_read_tags`/`flac_read_tags`；对真实写入样本 `wav_tags_cli.wav` 读回 12 个字段、FFmpeg 生成的带标签 FLAC 读回 title/artist/encoder 三字段，CLI↔JS JSON 完全一致（`cmp_tags_read.mjs`）；畸形输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增读取与 JSON 构造测试。总 112 项。

补：AIFF-C/AU float 写入——`wav_to_aiff` / CLI `wav-to-aiff` 对 IEEE float32/float64 WAV 写出 AIFC `fl32`/`fl64` 容器，`wav_to_au` / CLI `wav-to-au` 写出 AU tag 6/7（AuMuxer 增加 pcm_f32/pcm_f64 与 raw bytes 写入）；用本树解码得到的 float32 `au_f32.wav`（16000 字节 PCM）与 float64 `our_aifc_f64.wav`（32000 字节 PCM）编码后，FFmpeg N-78313 解码各自的 AIFF/AU 输出与源 WAV 的 f32le/f64le 原始数据 **逐字节相同**；CLI↔JS 4 组输出逐字节相同（16072/32072/16024/32024 字节，`cmp_aiff_au_float.mjs`）；`audio_containers_wbtest.mbt` 新增 float32/float64 AIFF-C/AU roundtrip 测试。总 113 项。

补：SWF ADPCM 编码——`wavToSwf` 新增 `codec: "adpcm"` 选项（默认 `"mp3"`）与 CLI `wav-to-swf adpcm [avm2] INPUT OUTPUT`，用受限 `encode_swf_adpcm` 生成 4 位 Shockwave ADPCM（每通道 4096 样本/块，末块零填充）并由 `av_swf_mux_adpcm` 写入 FWS v4/v9 的 `SoundStreamHead2`（format 1，samples_per_frame=4096）与原始 `SoundStreamBlock`（无 MP3 4 字节块头）；FFmpeg N-78313 识别为 swf/adpcm_swf 并解码 5 组输出（44.1 kHz 立体声 98304 字节、22.05 kHz 单声道 24576 字节、11.025 kHz 立体声 32768 字节，含 avm2 变体）与 `swfAudioToWav` 输出**逐字节相同**；CLI↔JS 5 组输出及解码 WAV 逐字节相同（SWF 24684/24690/6207/6213/8248 字节，`cmp_swf_adpcm.mjs`），未知 codec 按 JS `RangeError`、16 kHz 按 `ENCODE_ERROR` 拒绝；`audio_encoders_wbtest.mbt` 新增单/双声道往返、块头、avm2 与 16 kHz/3 声道拒绝测试。总 114 项。

补：MP4/MOV 音轨解码（ALAC 与 IMA4）——新增最小 ISO BMFF 音轨解封装（`restricted/media/mov_audio.mbt`：解析 moov/trak/mdia/minf/stbl 的 stsd/stsc/stsz/stco/co64，支持 64 位偏移与 `alac` 嵌套 magic cookie）及 `mp4AlacToWav` / `movIma4ToWav` 与 CLI `mp4-alac-to-wav` / `mov-ima4-to-wav`；FFmpeg N-78313 生成的 ALAC M4A（faststart 与 moov 在尾各一，base.wav 44.1 kHz 立体声）解码 WAV 数据与 FFmpeg s16le **逐字节相同**（88200 字节），MOV IMA4 立体声 44.1 kHz 与单声道 22.05 kHz 也逐字节相同（88320/22144 字节）；参考夹具 `mp4_alac_demux_realdata`（22266 字节）解出 88200 字节 PCM，md5 `38fb308079b63baf40e49bd051d22bc8` 与参考相同，`ima_qt_realdata` 单/双声道（4951/9201 字节）解出 16000/32000 字节，md5 `609afae1fe37262395be41c9bc9f1a16`/`2db50b2d8fd489a9ad0e5e009b140377` 均与参考相同；CLI↔JS 7 组输出逐字节相同（`cmp_mov_audio.mjs`），错轨/垃圾/空输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 FFmpeg 生成的 0.1 s 单声道 ALAC M4A 与 IMA4 MOV 夹具测试（输出 md5 `bb4ace65825c321a6829f0a8756739de`/`330d61d962f0d510b33b5cd353b3e6e8` 及错轨/畸形拒绝）。总 115 项。

补：Matroska ALAC 解码——新增最小 EBML/Matroska 音轨读取（`restricted/media/mkv_alac.mbt`：解析 EBML header/Segment/Tracks/Cluster 的 SimpleBlock 与 BlockGroup，支持 Xiph/fixed/EBML lacing、未知长度 Segment/Cluster，以及 24 字节或 36 字节 `alac` CodecPrivate 归一化）及 `mkvAlacToWav` / CLI `mkv-alac-to-wav`；FFmpeg N-78313 生成的 16 位立体声 `ff_mkv_alac.mka`、24 位立体声 `ff_mkv_alac24.mka`（输出 32 位 WAV）与受限 muxer 生成的 `our_mkv_alac.mka` 解码 PCM 与 FFmpeg s16le/s32le **逐字节相同**（88200/176400/88200 字节）；参考夹具 `mkv_alac_real`（22209 字节）解出 88200 字节，md5 `38fb308079b63baf40e49bd051d22bc8` 与参考相同；CLI↔JS 5 组（含 0.1 s 单声道夹具）输出逐字节相同（`cmp_mkv_alac.mjs`），垃圾/空输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 FFmpeg 0.1 s 单声道 MKV ALAC 夹具测试（md5 `bb4ace65825c321a6829f0a8756739de`）与受限 muxer 往返、FLAC-only MKV 与畸形拒绝。总 116 项。

补：ASF WMA v1/v2 解码——新增最小 ASF 解封装与 `wmaToWav` / CLI `wma-to-wav`（`restricted/media/asf_wma.mbt`：解析 File Properties 包大小、WAVEFORMATEX 音频流属性、Data Object 纠错标志/分段/多负载/replicated data，按块拼接媒体对象；解码调用受限 WMA v1/v2 解码器并按 FFmpeg 9.0.3 参考的两帧延迟与 EOF flush 语义输出）；参考夹具 `asf_mono44h`/`asf_stereo44`（6942 字节）解出 20480/40960 字节 PCM，与参考逐字节同长且最大差 **1 s16 LSB**；FFmpeg N-78313 生成的 44.1 kHz 立体声 wmav2、22.05 kHz 单声道 wmav2 与 44.1 kHz 单声道 wmav1 解码结果按 2 帧延迟对齐后与 FFmpeg 输出最大差 1 LSB（两版 FFmpeg 起止延迟帧约定不同）；CLI↔JS 7 组输出逐字节相同（`cmp_asf_wma.mjs`），非法/截断/非 ASF 输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 0.1 s 单声道 wmav2 夹具测试（md5 `9bfe5832663a4b5837be28b013cd0e2d`）及错误格式 tag/垃圾/空/截断拒绝。总 117 项。

补：ASF WMV1/WMV2 视频解码——扩展最小 ASF 解封装解析视频 Stream Properties（BITMAPINFOHEADER 宽高、WMV1/WMV2 fourcc、WMV2 extradata）并复用 Data Object 报文拼接，新增 `wmvDecodeFrames` / CLI `wmv-decode-frames`（`restricted/media/asf_wmv.mbt`），调用受限 WmvDecoder 输出 yuv420p 原始帧与 format/codec/width/height/frame_count 汇总；FFmpeg N-78313 生成的 4 帧 160×120 WMV1（`ff_wmv1.asf`）与 FFmpeg 解码逐帧**逐字节相同**（4×28800 字节，0 差异）；4 帧 WMV2（`ff_wmv2.asf`）每帧 28800 字节，与 FFmpeg 解码逐像素最大差 **1 LSB**；参考音视频 ASF 夹具 `asf_ref_wmv2_wma`（26493 字节，含 WMA 音轨）解出 10 帧 160×120 yuv420p（与参考测试 10 帧一致；FFmpeg N-78313 重复首帧输出 11 帧），帧数据与 FFmpeg 最大差 1 LSB；CLI↔JS 3 组逐帧输出逐字节相同（`cmp_wmv.mjs`），纯音频 ASF/垃圾/空/截断输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 16×16 两帧 WMV2 夹具测试（帧 md5 `2388533ef5f6dc1fb6bb66c013fb6699`/`b9509cac7c132bcfe417c0d6f6ca93ec`）与拒绝用例。总 118 项。

补：ASF MSMPEG4 v2/v3 视频解码——ASF 视频流 fourcc 映射扩展 `MP42`/`DIV2`→`msmpeg4v2`、`MP43`/`DIV3`–`DIV6`→`msmpeg4v3`，复用 `decodeWmvFrames` / CLI `wmv-decode-frames` 与受限 WmvDecoder 的 MSMPEG4 模式；FFmpeg N-78313 生成的 4 帧 160×120 msmpeg4v2 与 msmpeg4v3 ASF 解码与 FFmpeg rawvideo yuv420p **逐帧逐字节相同**（各 4×28800 字节，最大差 0）；CLI↔JS 2 组逐帧一致（`cmp_wmv.mjs`，累计 5 组）；`audio_containers_wbtest.mbt` 新增 16×16 两帧 msmpeg4v2 夹具测试（帧 md5 `4fb1c4a2356feea514bcb7118102ee4c`/`d1a6d6045f9642ecdf59205e1b0f7879`）。总 119 项。

补：MOV legacy 视频轨解码（QTRLE/Cinepak/MSVideo1）——新增最小 ISO BMFF 视频轨读取与 `decodeMovFrames` / CLI `mov-decode-frames`（`restricted/media/mov_video.mbt`：解析 VisualSampleEntry 宽高/深度/QuickTime 调色板（含默认 Mac 调色板与内联颜色表）及 stsz/stsc/stco/co64 样本表，调用受限 legacy QtrleDecoder/CinepakDecoder/Msvideo1Decoder 输出 rgb24 帧与 format/codec/width/height/frame_count）；FFmpeg N-78313 生成的 64×48 QTRLE（24 位 4 帧、32 位 4 帧、pal8/灰度 depth 40 各 2 帧）、Cinepak 4 帧、MSVideo1 4 帧解码帧与 FFmpeg rawvideo rgb24 **逐字节相同**（各帧最大差 0）；CLI↔JS 6 组逐帧一致（`cmp_mov_video_cli.mjs`）；音频-only MOV、垃圾、空与截断输入按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 16×16 单帧 QTRLE/Cinepak/MSVideo1 夹具（帧 md5 `9c1ea82ec2fb433e88d5e14be01b9fa7`/`b237e500aeaeffa831e06342e4b2f5e8`/`75bbb5e5555eb89bdae466afba6ea13c` 及拒绝用例）。总 122 项。

补：ATRAC3 OMA/AA3 容器解码——新增 `restricted/media/oma_atrac3.mbt` 与 `omaAtrac3ToWav` / CLI `oma-atrac3-to-wav`：解析可选 `ea3` ID3v2 前缀与 96 字节 EA3 头（加密 id `0xFFFF`/`0xFF80`、codec tag 0 ATRAC3、采样率索引、8 字节单位帧长、joint-stereo 标志），按 FFmpeg `omadec.c` 合成 14 字节 ATRAC3 extradata 并复用受限 Atrac3Decoder/`atrac3_raw_to_wav`；以 FATE WAV 066 负载封装 3 组 OMA（带/不带 `ea3` 前缀全量 17 帧、3 帧小夹具），FFmpeg N-78313 识别为 `oma`/`atrac3` 并成功解码，全量 OMA 的 FFmpeg 解码结果与其解码原 WAV 逐字节相同（3 帧夹具解码前缀）（旧版 FFmpeg 与本树解码存在既有最大 13 LSB 偏差）；本树 OMA 输出与 WAV 路径逐字节相同，按 FATE 参考 stride=23 抽样 1514 点与 `at3_pcm_066` **最大差 0**；CLI↔JS 3 组输出逐字节一致（`cmp_oma.mjs`），加密头/非 ATRAC3 codec tag/截断/不完整包/垃圾/空输入按 `DECODE_ERROR` 拒绝；`pcm_containers_wbtest.mbt` 新增 682 字节 3 帧 OMA 夹具测试（输出 WAV 12332 字节、PCM md5 `9aa2fa21860b0359d921e82ba4ba07dc`、去 `ea3` 前缀输出一致与拒绝用例）。总 123 项。

补：MOV 其余 legacy 视频轨解码（RPZA/SMC/8BPS）——扩展 `restricted/media/mov_video.mbt` 的 fourcc 映射（`rpza`、`smc `、`8BPS`）与解码分支（受限 RpzaDecoder/SmcDecoder/EightBpsDecoder），复用 `decodeMovFrames` / CLI `mov-decode-frames`；由 16×16 QTRLE MOV 模板重写 stsz/stco/stsd/tkhd 构造 1 帧容器夹具（4×4 RPZA 单色红、4×4 SMC 索引 200 走默认 Mac 调色板、2×2 8BPS 三平面），FFmpeg N-78313 均可识别并解码，本树解码 rgb24 帧与 FFmpeg rawvideo **逐字节相同**（最大差 0）；CLI↔JS 3 组逐字节一致（`cmp_mov_legacy.mjs`）；`audio_containers_wbtest.mbt` 新增 3 夹具测试（帧 md5 `1a3b5d0c6d431c21a94c2a22d56155c5`/`a685121e71ae8a9c7d718903c2c7e16d`/`6106e4d54f594989ecba84b33b514f30`）。总 124 项。

补：ASF WMA Voice 解码——ASF 音频流格式 tag 增加 `0x000A`→`wmavoice`，新增 `restricted/media/asf_wmavoice.mbt` 与 `wmavoiceToWav` / CLI `wmavoice-to-wav`（复用 ASF 解封装，调用受限 WmaVoiceDecoder，逐包喂入至耗尽、每个 480 样本 superframe 用 FFmpeg lrintf 舍入转 s16、EOF 空包排空缓存）；FATE 7K ASF 夹具（13651 字节，8 kHz 单声道，46 字节 extradata，block_align=150）解出 132007 个样本（264014 字节 PCM），与 FFmpeg 9.0.3 默认 SIMD 参考 **逐字节相同**（0 差异；与纯 C 参考仅在 87 个样本上差 1 LSB，与参考 SIMD vs C 自身差异一致）；2 包截断夹具（3211 字节）解出的 5760 个样本与完整参考前缀最大差 0；CLI↔JS 逐字节一致（`cmp_wmavoice.mjs`），WMA v1/v2 与 WMA Voice 入口互拒、垃圾/空/截断按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 3211 字节 2 包夹具测试（WAV 11564 字节、PCM md5 `3d5fcd21d77fd75a975c2abee125820e` 及拒绝用例）。总 125 项。

补：ASF WMA Pro 解码——ASF 音频流格式 tag 增加 `0x0162`→`wmapro`，新增 `restricted/media/asf_wmapro.mbt` 与 `wmaproToWav` / CLI `wmapro-to-wav`（复用 ASF 解封装，调用受限 WmaProDecoder，按包步进至耗尽、平面 float 帧按参考 `.round()` 转 s16 交织，短尾包如 FFmpeg 丢弃且不做 EOF flush）；FATE Beethovens（2ch/48 kHz/24 valid bits，100000 字节 ASF）解出 44×2048 样本/声道（PCM 360448 字节，md5 `1beb880b60666b4b678bffbeb4e66713`），FATE latin 5.1（6ch/48 kHz，30000 字节 ASF）解出 102×2048 样本/声道（PCM 2506752 字节，md5 `a2623b9bc41bfd0993f06393a69f4c6e`）；按参考抽样与逐帧 |x| 和核对：样本最大差 0（1858/4994 点），帧和最大差 2（容限 2048）；CLI↔JS 逐字节一致（`cmp_wmapro.mjs`），WMA Voice 入口互拒、垃圾/空/截断按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增 latin 单包截断夹具（10734 字节，6ch/48 kHz/16 位，33 帧，405504 个交织样本，WAV 811052 字节，PCM md5 `1fbde19afef5b8af0ceea0029fc84e5e` 及拒绝用例）。总 126 项。

补：ASF WMA Lossless 解码——ASF 音频流格式 tag 增加 `0x0163`→`wmalossless`，新增 `restricted/media/asf_wmalossless.mbt` 与 `wmalosslessToWav` / CLI `wmalossless-to-wav`（复用 ASF 解封装与受限 WmaLosslessDecoder：按包步进至耗尽、`used==0` 且有产出时继续、EOF 调 `flush` 排空缓存；16 位流输出 16 位 WAV，24 位流把解码器左对齐 32 位样本 `>>8` 输出 24 位 WAV，保留采样率/声道/位深）；4 组 FATE ASF 夹具（`luckynight-partial` 16 位 44.1 kHz 立体声部分流、`master_audio_2.0_24bit` 48 kHz 24 位、`Mega_Weird_Audio_Test_24bit` 48 kHz 24 位、`g2_24bit` 44.1 kHz 24 位）逐字节 PCM md5 与 1024 字节前缀全部匹配参考（`ab45f262b22030e908cb03f2cc8e89b5`、`9ade91f506bc025854f6ffea0d635bc6`、`908ec5c16f497bf7d5658d2689d125c8`、`337592f38a2218a5bc95ceb9b5e72c8b`）；`luckynight-partial` 因 flush 多出 2048 样本/声道，与参考一致且前 428032 样本 md5 匹配；CLI↔JS 逐字节一致（`cmp_wmalossless.mjs`），WMA Pro/Lossless 入口互拒、垃圾/空/截断按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增最小 4 包截断夹具（13106 字节，24 位 2ch/48 kHz，10240 样本/声道，WAV 61484 字节，PCM md5 `ca85cf21f9ad89617aa49d5b26d7ce57` 及拒绝用例）。总 127 项。

补：WMA Pro/Lossless 的 RIFF/WAVE 容器入口——新增 `restricted/media/wav_wma.mbt` 解析 `fmt `/`data` 块（WAVEFORMATEX + 18 字节扩展、按 `block_align` 切包），`wmaproToWav` / `wmalosslessToWav` 按 RIFF/WAVE 魔数分派到 WAV 路径并复用同一解码管线；WMA Pro FATE latin WAV 夹具（24640 字节，6ch/48 kHz/24 valid bits，3×8192 包）解出 102×2048 样本/声道（PCM 2506752 字节，md5 `a2623b9bc41bfd0993f06393a69f4c6e`，与 ASF 输出相同），参考抽样 4994 点最大差 0、帧和最大差 2；WMA Lossless FATE `master_audio_2.0_24bit-wav` 夹具（73838 字节，2ch/48 kHz/24 位，6×12288 包）解出 92160 样本/声道（PCM 552960 字节，md5 `9ade91f506bc025854f6ffea0d635bc6`，与 ASF 输出相同）；CLI↔JS 逐字节一致（`cmp_wma_wav.mjs`）；跨 codec/普通 WAV/截断 WAV 按 `DECODE_ERROR` 拒绝；`audio_containers_wbtest.mbt` 新增最小 WAV 夹具测试（WMA Pro WAV 8256 字节→输出 md5 `1fbde19afef5b8af0ceea0029fc84e5e`；WMA Lossless WAV 12352 字节→输出 md5 `ca85cf21f9ad89617aa49d5b26d7ce57`；与对应 ASF 小幅夹具输出一致及拒绝用例）。总 128 项。
补：RealMedia ATRAC3（genr）解码——新增 `restricted/media/realmedia_atrac3.mbt` 与 `realmediaAtrac3ToWav` / CLI `realmedia-atrac3-to-wav`（解析 `.RMF` 的 PROP/CONT/MDPR/DATA 块与 `.ra` 版本 5 音频头：`genr` 交织、`atrc` 编解码器、10 字节 ATRAC3 extradata，按 `sub_packet_h`/`sub_packet_size`/`audio_framesize` 还原 genr 分组并以 `sub_packet_size` 为 block_align 交给受限 ATRAC3 RealMedia 解码路径，允许带 `mlti` 的截断尾组）；FFmpeg FATE `at3_rm` 夹具（32768 字节，2ch/44.1 kHz，`sub_packet_h=5`，`audio_framesize=2048`，`sub_packet_size=512`）解出 61440 样本/声道，WAV 245804 字节（PCM md5 `040fa20e48900fbffddcce943c5f89f0`），与 FATE 参考 `at3_rm_pcm` 按 stride=127 抽样 968 点最大差 0；junk/空/普通 WAV/截断头及未知 interleaver/非 `atrc` 编解码器按 `DECODE_ERROR` 拒绝；CLI↔JS 逐字节一致（`cmp_rm_at3.mjs`）；`pcm_containers_wbtest.mbt` 新增最小单组 genr 夹具（796 字节，`sub_packet_h=1`，512 字节数据）解码 WAV 4140 字节（PCM md5 `620f0b67a91f7f74151bc5be745b7110`）及上述拒绝用例。总 129 项。
补：AVI 视频轨解封装（MSRLE/TSCC）——新增 `restricted/media/avi_video.mbt` 与 `decodeAviFrames` / CLI `avi-decode-frames`（解析 RIFF `AVI`/`AVIX` 的 hdrl/strl `strh`+`strf` BITMAPINFOHEADER 与调色板、跳过 `BottomUp\0` 尾标记，按 movi 列表顺序（含 `LIST rec`）收集目标视频流 `##dc`/`##db` 块，支持非零流号与多流头；映射 BI_RLE8/BI_RLE4/`mrle` 为 `msrle`、`tscc` 为 `tscc`）；自建 8 组 AVI 夹具（MSRLE 4 位 8×4 2 帧、MSRLE 8 位 16×12 2 帧、`mrle` fourcc 8 位、音频前导 stream 1 + `LIST rec` 的 MSRLE 8 位、TSCC 8 位调色板 2 帧、TSCC 16 位 RGB555、TSCC 24 位 deflate 2 帧、TSCC 32 位）均被 FFmpeg N-78313 识别为对应 `msrle`/`tscc` 解码器，本树 rgb24 帧与 FFmpeg rawvideo 逐字节相同，CLI↔JS 逐字节一致（`cmp_avi.mjs`，8 组全 true）；junk/空/普通 WAV/截断/不支持编解码器或位深/无视频流/损坏 TSCC zlib 按 `DECODE_ERROR` 拒绝；`avi_video_wbtest.mbt` 2 项（MSRLE 4 位 332 字节夹具与 TSCC 24 位 348 字节夹具参考帧 md5 及拒绝用例）。总 131 项。
补：RealMedia/RealVideo 视频轨解码——新增 `restricted/media/realmedia_video.mbt` 与 `decodeRmFrames` / CLI `rm-decode-frames`（解析 `.RMF` 的 PROP/MDPR/DATA，按 MDPR 的 `VIDO` 视频流读取宽高、fourcc（RV10/RV20/RVTR/RV30/RV40）与 extradata；按 `rm_assemble_video_frame` 处理 kind1/2/3 与 8 字节 slice 表，补齐 `remaining_len` 续帧（同一记录内多帧连续解析）与多 slice 拼接；修复受限 `realvideo` 解码器 `RvBits::sbits` 未推进位位置导致 RV20 逃逸系数后位流失步的缺陷）；生成夹具 4 组（FFmpeg N-78313 RV20 32×24 2 帧、RV20 64×48 5 帧、RV10 48×32 4 帧、RV20 32×24 纯色 2 帧）yuv420p 帧与 FFmpeg rawvideo 逐字节相同（前 3 组 md5 `8c3bf5c6855995c8f76cda185bfa2800`/`36f92ca029e630cdb21561ac0bcfab9f`、`0eee08660056bc0a87f83d55196589be` 等、`2af2e3b0ecb9a5a11d38b6e01f57c051` 等）；FATE/RM 参考夹具：RV20 320×240 解出 16 帧、RV10+SIPR 音频 160×112 解出 22 帧（与受限 facade 参考测试帧数一致），RV30 352×240 解出 28 帧、RV40 576×320 解出 45 帧（与旧版 FFmpeg N-78313 帧序一致但存在版本解码差异，按受限解码器输出）；截断参考夹具上的可恢复逐包解码错误不中止输出（与受限 facade 行为一致）；junk/空/普通 WAV/截断头/纯音频 RM/未知 fourcc 按 `DECODE_ERROR` 拒绝；CLI↔JS 逐字节一致（`cmp_rm_video.mjs`，4 组生成夹具与 4 组 FATE 均 true）；`realmedia_video_wbtest.mbt` 2 项（1238 字节 RV20 夹具参考帧 md5 与拒绝用例）。总 133 项。

补：DV（裸 `.dv`）视频解码——修复受限 DV 解码器 `restricted/video_decode/dv/dv.mbt` 的 `dv_decode_ac`：当块固定位预算耗尽（`avail <= 0`）时 FFmpeg 保存零待续位并保持 `pos < 64`，交由宏块/视频段位池继续解析；原移植返回失败导致所有真实 DV 帧解码失败，修复后既有合成与真实流均通过。新增 `restricted/media/dv_video.mbt` 与 `dv_decode_frames` / JS `decodeDvFrames` / CLI `dv-decode-frames`：按帧头 DSF/video_stype/PAL/APT 推断帧长并逐帧喂给受限 DV/DVCPRO 解码器（9 个 FFmpeg profile，输出 yuv411p/yuv420p/yuv422p，非连续维度或错误计数拒绝）。真实样本验证（FFmpeg N-78313）：`dv_ntsc_411.dv`（6 帧 720×480 yuv411p，720000 字节）与 `dv_pal_420.dv`（5 帧 720×576 yuv420p，720000 字节）用 `-cpuflags 0`（纯 C simple IDCT）参考逐字节相同（6×518400/5×622080 字节，0 差异；NTSC 帧 md5 `ee2b66fc1338c3c6a4e7373a0af5ca62` 等，PAL 帧 md5 `5a60d97a9f0004c5784f384a1f362d94` 等；默认 x86 SIMD 参考仅在 PAL 色度 4–6 个像素差 1 LSB，与 FFmpeg 自身 SIMD/C 差异一致）；另用 `ffmpeg -f dv` 生成 2 帧 720×480 testsrc2 样本，我方解码与 FFmpeg `-cpuflags 0` 逐字节相同（2×518400 字节，0 差异），确认裸 `.dv`（线性 DIF 帧）直接可解；CLI↔JS 逐字节一致（`cmp_dv.mjs`，两夹具全 true）；junk/空/截断头/截断帧/不支持 profile/混合 profile/全零 AC 体/损坏 AC 与缺失 EOB 按 `DECODE_ERROR` 拒绝；`dv_video_wbtest.mbt` 3 项（合成 NTSC/PAL 平坦 128 帧与拒绝用例）。总 136 项。

补：FLV 容器 FLV1（Sorenson H.263）视频轨解码——新增 `restricted/media/flv_video.mbt` 与 `flv_decode_frames` / JS `decodeFlvFrames` / CLI `flv-decode-frames`：解析 FLV v1 头与标签流（校验每个 PreviousTagSize），跳过音频/脚本元数据标签，将 video tag（frame_type 1–4）中 codec ID 2 的 Sorenson H.263 负载交给受限 `H263Decoder::new_flv1()` 解码，输出 yuv420p 帧与 format/codec/width/height/frame_count（frame_type 5 命令帧跳过；VP6/Screen/AVC 等其余 codec ID 明确拒绝；流内分辨率变化拒绝）。真实样本验证（FFmpeg N-78313 `-f flv`，样例 `flv1_128x96.flv` 5 帧 16839 字节、`flv1_128x96_2.flv` 2 帧、`flv1_64x48_2.flv` 2 帧 2965 字节、`flv1_176x144_audio.flv` 4 帧含 MP3 音轨 27528 字节）：全部 yuv420p 帧与 FFmpeg `-cpuflags 0 -vsync 0` rawvideo 参考逐字节相同（5×18432/2×18432/2×4608/4×38016 字节，0 差异；64x48 两帧 md5 `3a9c11b3fea9d7a5eac8491694c1d90e`、`9aeb89bcb36e97ab2d62d483045c858f`），含音频样本正确跳过音频标签；CLI↔JS 逐字节一致（`cmp_flv.mjs`，4 组全 true）；junk/空/错误签名/截断头/截断标签头或负载/错误 PreviousTagSize/不支持 codec（VP6 id4）/无视频流/仅命令帧/损坏 FLV1 包/混合分辨率按 `DECODE_ERROR` 拒绝；`flv_video_wbtest.mbt` 2 项（合成 128×96 两帧平坦 96/127 与拒绝用例）。总 138 项。

补：AVI 视频轨扩展 VP3 与 MSMPEG4 v1——扩展 `restricted/media/avi_video.mbt` 的 AVI 压缩 tag 映射与解码分支：按 FFmpeg 标签表将 `VP31`/`VP30`（及小写）映射为 `vp3`，调用受限 `TheoraDecoder::new_vp3(width, height)`；将 `MPG4`/`MP41`（及小写）映射为 `msmpeg4v1`，调用受限 `WmvDecoder::new_msmpeg4v1(width, height)`；两者输出平面 yuv420p 帧，原有 MSRLE/TSCC 保持 rgb24 输出，`avi_find_video_track` 对这两个编码器不再限制位深。修复受限 Theora/VP3 解码器 `restricted/video_decode/theora/theora_decode.mbt` 的 `unpack_vlcs` 越界：畸形 `zero_run` 使 `coeff_index + zero_run >= 64` 时 FFmpeg 的裁剪仍会写 `num_coded_frags[plane][64]`（MoonBit 数组越界触发 wasm trap），改为返回 -1 计入解码错误并按 `DECODE_ERROR` 拒绝。真实样本验证（FFmpeg FATE，N-78313 `-cpuflags 0 -vsync 0` rawvideo 参考）：`fate_vp31.avi`（634880 字节，640×272，VP31，114 帧）解出 114×261120 字节 yuv420p 与 FFmpeg **逐字节相同**（0 差异，首/末帧 md5 `feb86ba891fd6622c4f619ea0a6bec60`/`cfb73289325de951adf85ef02207a69c`）；`fate_mpg4.avi`（317440 字节，352×240，MPG4，50 帧）解出 50×126720 字节与 FFmpeg **逐字节相同**（0 差异，首/末帧 md5 `a3f6adc165e06675e8cee1a4ea411958`/`44fb571a468f38d8090b47f0768d892f`）；CLI↔JS 逐字节一致（`cmp_avi_fate.mjs`，两组均 true）；原有 8 组 MSRLE/TSCC 夹具复跑仍全部一致（`cmp_avi.mjs`）；截断文件与损坏首帧负载按 `DECODE_ERROR` 拒绝（修复前损坏 VP3 会触发 wasm trap）；`avi_video_wbtest.mbt` 新增 1 项（共 3 项）：合成 VP3 与 MSMPEG4 v1 AVI 解码到 yuv420p、四种 AVI tag 变体映射、损坏负载与非法尺寸拒绝；同步复跑 Theora 包 7 项测试全部通过。总 139 项。
| 16SV | `gen_16sv.form`（合成 s16be 平面立体声） | 平面交织后与 FFmpeg **逐字节相同**（8000 字节） |
| SDS/WSD | 无 FFmpeg 对照（N-78313 无解封装器） | 已接线（SDS→24/32 位 WAV，WSD→float32 DSD），仅内部一致性验证，记“本地已接入（无外部对照）”；畸形/空输入按 `DECODE_ERROR` 拒绝（wbtest 覆盖） |

CLI 验证：6 条新增命令（`voc-to-wav`、`pvf-to-wav`、`epaf-to-wav`、`svx-to-wav`、`wsd-to-wav`、`sds-to-wav`）退出码 0；5 组可对照样本 CLI 与 JS 输出逐字节相同（`cmp_pcm_containers_cli_js.mjs`）。
### H.263 / H.261 逐帧解码（本轮新增）

样本与脚本：`scratch/lead-verify/sc2.mjs`、`probe_vdec*`、`cmp_video_cli_js.mjs`；FFmpeg N-78313 编码：`vh.h263`（`-f lavfi testsrc=duration=1:size=352x288:rate=25 -c:v h263 -q:v 6`，44945 字节，25 图）、`v1.h261`（`-c:v h261 -q:v 6`，44535 字节，25 图）；参考帧 `ref_h263_{0,10}.raw`、`ref_h261_{0,10}.raw` 为 FFmpeg 同流解码的 yuv420p 原始平面（各 152064 字节）。

| 解码 | 喂入 | 结果 |
| --- | --- | --- |
| H.263 逐帧 | 按 `00 00 80` 起始码切 25 片，每片一次 `decode()` | 25 帧、0 错误；frame0（I）与 frame10（P）与 FFmpeg 解码**逐字节相同**（哈希一致）；frame24 正常解出（GOP 尾）；`flush()` 无额外帧 |
| H.261 逐帧 | 按 `00 01 0X`（顶 nibble 为 0）切 25 片，群头 `00 01 GX` 留在片内 | 25 帧、0 错误；frame0/frame10 与 FFmpeg 解码**逐字节相同** |
| 错误路径 | 无起始码数据/负索引 | `DECODE_ERROR`，JS 与 CLI 行为一致 |

已排查但未接入：MPEG-4 Part 2——FFmpeg 编码器恒输出含 quarter-pel/GMC 的 ASP 流，移植按文档拒绝这些特性，全部 VOP 计错误；保留在“待补”。（DV 原排查结论有误：修复 `dv_decode_ac` 位预算耗尽分支后，FFmpeg `-f dv` 输出的裸线性 DIF 帧可直接解码，已按上项接入；FLV1 原排查的“需 FLV 解封装路径”已由新增 `flv_video.mbt` 接入，见上项；VP3 与 MSMPEG4 v1 原先因 FFmpeg 2016 无编码器未生成夹具，本轮改用 FATE `vp31.avi`/`mpg4.avi` 真实样本接入 AVI 路径，见上项。）

CLI 与 JS：`h263-decode`/`h261-decode` 各 3 个索引与 JS `decodeH263Frame`/`decodeH261Frame` 输出逐字节相同（`cmp_video_cli_js.mjs`，6 组全 true）。`--help` 已更新；旧的 `dv-decode`/`mpeg4-decode` 命令与对应 JS 方法已按上述排查结论移除（不再暴露不可用路径）；本轮新增裸 DV 批量入口 `dv-decode-frames` / `decodeDvFrames`（旧单帧 `dv-decode` 仍不恢复），以及 FLV1 批量入口 `flv-decode-frames` / `decodeFlvFrames`。
### 原始视频容器

- **Y4M**：`y4m.y4m`（64×48，10 fps，5 帧 yuv420p，FFmpeg 生成）经 `y4mDecode` 返回 5 帧、每帧 4608 字节 planar；`y4mEncode` 再编码得到 23126 字节，解码后每帧与源帧逐字节相同，帧率/尺寸/像素格式一致。CLI `encode-y4m yuv420p 64 48 10 1 y4m_frames.raw out.y4m` 同样可被 FFmpeg 读回。
- **IVF**：`.scratch/vp9_basic.ivf`（VP9，160×144，时间基 1/10，3 帧，PTS 0/1/2）经 `ivfDecode` 得到 3 个原始码流包和 PTS；用 `ivfEncode` 按原 PTS 重封装后再次解码，包逐字节一致、PTS 与元数据一致（输出 12130 字节）。CLI `encode-ivf vp9 160 144 1 10 0,1,2 packets.pack rebuilt.ivf` 与 JS 输出逐字节一致。IVF 只做容器层，未做 VP9 解码。

### CLI 与 JS 一致性

`scratch/lead-verify/cmp_cli_js.mjs` 逐字节比较 CLI（`moonrun restricted.wasm -- ...`）与 JS（`createFFmpeg()`）输出：Ogg FLAC、Vorbis、W64、AIFF、AU、Y4M、IVF、GIF、APNG 全部一致。`--help` 已列出所有新增命令；CLI 各新增命令在真实样本上均以退出码 0 完成。

### 本轮未完成（继续按清单推进）

- 音频：DVD LPCM（受限范围不含 MPEG-PS demux，仅余裸入口/容器问题）；Blu-ray 20 位 LPCM、DAUD 32 位与其余高级参数；ATRAC3AL/ATRAC3+ 等其余封装；MP3 VBR、Ogg Speex 编码。
- 视频：MPEG-4 Part 2（需 simple-profile 源或补 quarter-pel/GMC）、FLV 容器内其余视频编解码器（VP6/Screen/AVC/HEVC 等，MOV 的 QTRLE/Cinepak/MSVideo1/RPZA/SMC/8BPS、AVI 的 MSRLE/TSCC/VP3/MSMPEG4 v1、RealMedia 的 RV10/RV20/RV30/RV40、裸 DV `.dv` 与 FLV 容器 FLV1 已接入；AVI/MOV 容器内 DV 未接）；Matroska/WebM 其余编解码器封装；SIFF/LXF/VQA 视频轨。
- 容器/工具/滤镜：更多容器到容器重封装（复制码流）、LXF/MXF 标签写入、滤镜与 DSP 路径逐项核对。
- 发布：尚未做独立受限源码快照、tarball 干净安装、浏览器真实文件运行和 npm registry 完整性复验；完成前上述新功能只能计入“本地已接入”。新增 media 文件已补入 `restricted/source-files.txt` 白名单（`compiled-packages.txt` 未新增包，无需变更），提交时需与 `git ls-files -- restricted` 一并核对。

## 实施顺序

1. 先验收本地接口。补 MP1、MP2、JPEG-LS 位深、Vorbis 裁剪和浏览器的真实文件测试。Vorbis 已测样本的匹配部分最大差 1 个 S16 采样值，FFmpeg 额外输出 128 个采样值，需用 Ogg granule 和时间轴解释差异。
2. 补能复用现成解析器的文件路径。先做 Ogg FLAC/Speex、Wave64、AIFF/AIFF-C、Y4M/IVF 和 APNG/GIF，再按依赖推进剩余音频、视频、容器和工具。
3. 同类操作在 [media](../restricted/media/media.mbt) 复用同一实现，经 [Wasm 导出](../restricted/browser/api.mbt) 提供给 [JavaScript](../restricted/browser/index.mjs)，同时接到 [CLI](../restricted/cli/cli.mbt)。新增轨道读取和编码器时接通完整文件流程，避免只验证底层函数或导出名称。
4. 每项在 [npm 使用手册](../restricted/browser/README.md) 写清函数或命令、输入容器与编解码器、参数、输出布局、限制和可运行示例。编码与解码分别验证，有条件时用 FFmpeg 交叉读取并比对采样、像素、时间戳或误差。
5. 发布前用独立受限快照构建 CLI 与 WasmGC，核对源码、编译和 tarball 白名单。在干净目录从 tarball 安装，按清单逐项跑 Node.js、浏览器和 CLI，再从 npm registry 复验确切版本及完整性。只有已接线、已文档化且通过安装包验证的行才标为已发布。
