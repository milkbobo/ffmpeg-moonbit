# 交接：无专利常用视频解码迁移（2026-12-16）

本轮接着无专利音频与容器迁移，开始补 `restricted/` 常用的无专利视频解码。
上游仍为 `D:/project/FFmpeg` n9.0.3。本片全部改动未提交。

## 已交付

| 包 | 解码器 | 覆盖 | 测试 |
| --- | --- | --- | --- |
| `restricted/video_decode/h261` | `H261Decoder` | H.261 QCIF/CIF、I/P、半像素 MC、环路滤波 | `moon test restricted/video_decode/h261 --target wasm-gc` 5/5 |
| `restricted/video_decode/h263` | `H263Decoder` / `H263Decoder::new_flv1()` | H.263 基线（I/P、8-bit 4:2:0、半像素 MC、UMV、modified quant、loop filter、GOB resync）与 FLV1 Sorenson Spark | `moon test restricted/video_decode/h263 --target wasm-gc` 5/5 |
| `restricted/video_decode/legacy` | `CinepakDecoder` / `QtrleDecoder` / `RpzaDecoder` / `SmcDecoder` / `MsrleDecoder` / `Msvideo1Decoder` / `TsccDecoder` / `EightBpsDecoder` | Cinepak v1/v4 码本与矢量、QTRLE 1/2/4/8/16/24/32 bpp、RPZA RGB555 块、SMC PAL8 块、MSRLE 4/8/24 bpp（含共享 RLE 引擎）、MSVideo1 8/16 bpp、TSCC/Camtasia zlib+MS RLE 8/16/24/32 bpp、8BPS 平面 RGB 8/24/32 bpp；统一输出 rgb24 | `moon test restricted/video_decode/legacy --target wasm-gc` 13/13 |
| `restricted/video_decode/mpeg4` | `Mpeg4Decoder` | MPEG-4 Part 2 Visual SP/ASP 常用子集：VOL/VOP、I/P/B、MPEG/H.263 量化、DC/AC 预测、16x16/8x8 半像素 MC、B direct；输出 yuv420p | `moon test restricted/video_decode/mpeg4 --target wasm-gc` 9/9 |
| `restricted/video_decode/dv` | `DvDecoder` | DV25/DV50/DV100 全部 9 个 profile：8-bit yuv411p/yuv420p/yuv422p、2x4x8 IDCT、2x4x8/8x8 量化权重、跨块/跨宏块/跨 segment DV 位流池 | `moon test restricted/video_decode/dv --target wasm-gc` 5/5 |
| `restricted/video_decode/theora` | `TheoraDecoder` / `TheoraDecoder::new_vp3()` | Theora 8-bit yuv420p/yuv422p/yuv444p 与 On2 VP3（版本 0/1，yuv420p）：Xiph 头/Setup 解析（Huffman/量化/环路滤波表/基础矩阵）、Hilbert 块映射、DC 预测、半像素 MC、golden/last 参考帧；拒绝 VP4/10-bit | `moon test restricted/video_decode/theora --target wasm-gc` 6/6 |
| `restricted/video_decode/wmv` | `WmvDecoder`（`new_wmv1` / `new_wmv2` / `new_msmpeg4v1/v2/v3`） | MSMPEG4 v1/v2/v3、WMV7（WMV1）与 WMV8（WMV2）：8-bit 4:2:0 I/P、DC/AC 预测、半像素与 WMV2 mspel MC、WMV2 8x4/4x8 ABT（自带 partial IDCT）、可选 h263 环路滤波；拒绝 WMV2 IntraX8（j_type） | `moon test restricted/video_decode/wmv --target wasm-gc` 7/7 |
| `restricted/video_decode/realvideo` | `RvDecoder`（`new_rv10` / `new_rv20`）、`Rv34Decoder`（`new_rv30` / `new_rv40`） | RealVideo 1.0（RV10 v1/v3 DC 差分 VLC）与 RealVideo 2.0（RV20，AIC 帧内 DC/AC 预测、modified quant、H.263 环路滤波、B 帧 direct/前向/后向/双向）：8-bit 4:2:0 I/P/B、切片表、RPR 分辨率切换、半像素 MC；RealVideo 3.0/4.0（RV30/RV40）：rv34 帧内 16x16/4x4/8x8 DC 预测与 AIC 模式 VLC、I/P/B、16x16/16x8/8x16/8x8 分区、B direct/前向/后向/双向与加权预测、RV30 三分像素 / RV40 四分之一像素 MC、RV30 weak / RV40 adaptive 环路滤波、RPR；拒绝 RV10 OBMC、4MV、PB 帧 | `moon test restricted/video_decode/realvideo --target wasm-gc` 15/15 |

接入：
- `libavformat/playback.mbt`：新增 `VideoDec::H261` / `VideoDec::H263` /
  `VideoDec::Cinepak` / `VideoDec::Qtrle` / `VideoDec::Rpza` / `VideoDec::Smc` /
  `VideoDec::Mpeg4` / `VideoDec::Dv` / `VideoDec::Theora` / `VideoDec::Wmv` / `VideoDec::Rv` / `VideoDec::Rv34`，
  `VideoDecoder::open` 识别 `h261`、`h263`/`h263p`、`flv1`、`cinepak`、`qtrle`、`rpza`、`smc`、`mpeg4`、`dvvideo`、`theora`、`vp3`、`wmv1`、`wmv2`、`msmpeg4v1`、`msmpeg4v2`、`msmpeg4v3`、`rv10`、`rv20`、`rv30`、`rv40`；
  H.261/H.263/MPEG-4/VP3/RealVideo（含 RV30/RV40）输出 yuv420p Raw 帧，Theora 输出 yuv420p/yuv422p/yuv444p，DV 输出 yuv411p/yuv420p/yuv422p，legacy 八个解码器输出 rgb24 Raw 帧；
  `finish_video` 对 MPEG-4 与 RV10/RV20/RV30/RV40 调用 `flush` 输出延迟参考帧。
  Theora `parse_extradata` 解析 Xiph 打包的三段头，解码器同时支持包流内嵌的识别/Setup 头包重配；
  `finish_video` 对 MPEG-4 调用 `flush` 输出 B 帧重排后延迟的参考帧。
- `libavformat/mov_palette.mbt`、`libavformat/mov.mbt`：从 `libavformat/qtpalette.c` 移植默认 QuickTime 调色板与 `ff_get_qtpalette`；视频 sample entry 解析 depth、`color_table_id` 与内联 colour table，`Mp4Track` 携带 `palette` 与有效 `bits_per_sample`。
- `libavformat/playback.mbt`：`StreamInfo` 新增 `bits_per_coded_sample` 与 `palette`，facade 将深度和调色板传入 QTRLE/SMC/MSRLE/MSVideo1/TSCC/8BPS/Cinepak；AVI demux 从 BITMAPINFOHEADER 取 `biBitCount` 并按 `avidec.c` 从 strf extra 提取 RGBQUAD 调色板（含尾部 `BottomUp\0` 处理）；Matroska `V_MS/VFW/FOURCC` 从 BITMAPINFOHEADER 取 `bits_per_coded_sample`，新增 H.263/H.261 fourcc 映射。
- `libavformat/matroska_track.mbt`、`libavformat/codec_parameters.mbt`：新增 `V_QUICKTIME` 视频 sample 描述处理（`get_qt_codec` 对以 fourcc 开头的非规范 CodecPrivate 补 4 字节大小前移、MOV 视频 fourcc 解析、depth 与 `ff_get_qtpalette` 调色板写入 `MkvTrack.palette`/`bits_per_coded_sample`）；`V_MS/VFW/FOURCC` 补充 RIFF 别名与 MOV 回退 fourcc（cinepak/qtrle/rpza/smc/camtasia/8bps/flv1/h263/h261/mjpeg 等）；`mkv_track_codec_parameters` 识别 fixup 后直接存放的 codec 名称（`MkvTrack.codec_resolved`）。另新增 `A_QUICKTIME` 音频 sample 描述处理（`get_qt_codec` 音频 fourcc、零 fourcc 的 `raw `/`twos` 回退、8-bit `twos`/`sowt` 转 `pcm_s8`）。新增 `A_MS/ACM`：用 `wav_parse_fmt` 解析 WAVEFORMATEX/WAVEFORMATEXTENSIBLE，设置解析后的 codec、声道与 bits，并按 `mkv_parse_tracks` 保留 `cbSize` 或 offset 18 之后的 extradata。`V_MS/VFW/FOURCC` 对所有 codec 剥离 40 字节 BITMAPINFOHEADER 作为 extradata（含奇数 padding 修正），并补充 H.264/MPEG-4/MPEG-1/2/VP3/Theora/VP9/AV1/DV fourcc 映射。WAVEFORMATEX 的 `nBlockAlign` 存入 `MkvTrack.block_align`；`MediaFile::audio_decoder` 新增 `Mkv` 分支把 block_align 与 bits 传入 `adpcm_decoder_new`。Matroska VfW H.264 无外置 extradata 时，用首个 Annex B 包做 seed（同 AVI 路径）。新增 `restricted/format_decode/ogg_theora.mbt` 与 `libavformat/playback_ogg.mbt` 的 Ogg/Theora 分支（`Source::OggTheora`、`playback_ogg_open_theora`）。新增 `restricted/format_encode/ogg_theora_mux.mbt`（`OggTheoraMuxer`：Xiph 头拆分、重建 VorbisComment、oggenc.c 的 Theora 粒度与关键帧/时间戳跳变/1 秒页刷新、EOS 末页），经 `restricted_format_exports.mbt` 导出；同步修正 `ogg_theora.mbt` 的页内时间戳（Theora 粒度记录结束帧，最后一包帧号取 `gptopts - 1`，与 oggenc.c 和 theora_gptopts 一致）。扩展 `MkvAvMuxer` 支持 VP9/AV1 视频（`V_VP9`/`V_AV1`，AV1 写 av1C CodecPrivate，VP9 可无 CodecPrivate）与 `A_VORBIS` 音频（Xiph CodecPrivate）；MP4→Matroska 新增 VP9/AV1 视频（VP9 不写 vpcC），Matroska 重封装新增 VP9/AV1 视频与 Vorbis 音频支持；Matroska/WebM 中的 `A_VORBIS` 复用现有 Xiph 私有头解码路径。扩展 `WebmAvMuxer` 支持 Vorbis 音频（`A_VORBIS` + Xiph CodecPrivate + 源采样率；不写 OpusHead/CodecDelay/SeekPreRoll），Matroska/WebM→WebM 重封装接受 `A_VORBIS` 音轨（保持 CodecPrivate/采样率/语言；Vorbis 不保留 DiscardPadding，纯音频仍仅 Opus）。新增 `libavformat/matroska_webm_remux.mbt`（`av_matroska_to_webm`，Matroska/WebM 的 VP9/AV1 视频 + 可选 Opus 音轨或纯 Opus 音轨写出 WebM，保留 av1C/OpusHead/CodecDelay/DiscardPadding/语言，纯音频用 `WebmOpusMuxer::finish_trimmed` 保持 pre-skip 与尾部裁剪；`av_remux_to` 的 `webm` 分支按探测接受 Matroska/WebM 输入）。新增 `libavformat/mp4_webm_remux.mbt`（`av_mp4_to_webm`，VP9/AV1 视频与可选 Opus 音频，保留 av1C、Opus pre-skip/DiscardPadding、语言与时间轴归零；`WebmAvMuxer` 新增 `video_codec`/`av1c` 参数支持 AV1+Opus，`av_remux_to` 的 `webm` 分支接受 MP4 输入，`remux` CLI 支持 `.webm`）。新增 `libavformat/mp4_mkv_remux.mbt`（`av_mp4_to_matroska`）：将单/双轨 MP4（H.264/HEVC + 可选 AAC/Opus/MP3/AC-3/E-AC-3）流复制为 Matroska（`MkvAvMuxer` 新增纯视频构造 `mkv_video_muxer_new` 与可选音轨，`av_remux_to` 对 Matroska 输出按输入探测分派 MP4 或 MKV），保留码包/关键帧/B 帧 pts、CodecDelay/DiscardPadding、标签与章节；`decode_audio_file` 的 Matroska CodecDelay/DiscardPadding 裁剪从仅 AAC/Opus 扩展到所有音频解码器。`MediaFile::seek` 新增 `OggTheora` 关键帧定位，`MediaFile::seek_audio` 新增 Ogg Opus/Vorbis/FLAC/Speex 音频包定位，`MediaFile::start_time_seconds` 新增 Ogg/Theora 首包时间。多流 Ogg：`libavformat/playback_ogg.mbt` 新增 `PlaybackOggAudioDemux`、`OggAvDemux` 与 `playback_ogg_open_multiplexed`（`playback_ogg_scan` 按 serial 拆页并识别 Theora/Vorbis/FLAC/Speex/Opus 逻辑流，逐流送入现有 demuxer；`Source::OggAv` 按 BOS 页顺序暴露视频与音频两条流，音视频包按时间戳合并，支持 `next_packet`/`seek`（视频关键帧）/`seek_audio`/`start_time_seconds`/`duration_seconds`/`stream_timebase`，`decode_audio_file` 为多流 Ogg 保留 Opus pre-skip/end trim、Vorbis 尾部裁剪与 Opus/FLAC 声道掩码）。`MkvTrack` 另存 WAVEFORMATEX `bit_rate`；`MediaFile::audio_decoder` 的 `Mkv` 分支通过 `playback_mkv_audio_decoder` 打开 ADPCM、G.726（bits 按 bit_rate/sample_rate 推导）、ATRAC3 以及 WMA v1/v2/Pro/Lossless/Voice；G.723.1 等由通用 `AudioDecoder::open` 处理。
- `restricted/format_decode/ogg_vorbis.mbt`：Ogg Vorbis 解复用按 FFmpeg `vorbis_parser.c`/`oggparsevorbis.c` 为每个包计算时间戳——从识别头取两块 block size，从 Setup 头末尾反向解析 mode 表（与 `parse_setup_header` 相同的 97-bit framing/mode 搜索），按 `av_vorbis_parse_frame_flags` 的 `(previous + current) >> 2` 计算时长；非 EOS 页按页 granule 回溯每包起点（零 granule 且时长非零的首页按 `AV_NOPTS_VALUE` 记为 -1），EOS 页从上一页 granule 顺推并按结束 granule 截断末包时长；`OggVorbisPacket` 新增 `pts`/`duration` 字段（保留原 `granule`），parser 初始化失败时回退旧的页 granule 时间戳。`libavformat/playback.mbt` 的 Ogg Vorbis `next_packet`/`seek_audio` 与 `playback_ogg.mbt` 的 `OggAv` 音频包改用每包 `pts`（负值按 0 呈现）。
- `libavformat/avi_demux.mbt`、`restricted/format_shared/codec_tags.mbt`、
  `libavformat/playback.mbt`：
  AVI/MOV fourcc（H261、H263/M263/U263/L263/S263、FLV1、CVID/cvid、RLE/rle、RPZA/rpza、SMC/smc、
  MP4 `mp4v`、AVI FMP4/XVID/DIVX/DX50、Matroska `V_MPEG4/ISO/{ASP,AP,SP}`）映射到 `mpeg4`；
  DV 的 AVI fourcc（dv25/dv50/dvsd/dvhd/cdvc/CDVH/CDV5 等）与 MOV fourcc（dvcp/dvc /dvpp/dv5p/dv5n/AVdv/AVd1/dvhq/dvhp/dvh2..6 等）映射到 `dvvideo`；
  Theora/VP3 的 AVI fourcc（VP31/VP30/theo）、Matroska `V_THEORA`/`V_VP3` 映射到 `theora`/`vp3`（Matroska CodecPrivate 透传 Xiph 头）；
  MSRLE（mrle 及 AVI 标签 1/2）、MSVideo1（msvc/CRAM/WHAM）、TSCC/Camtasia（tscc）、8BPS 的 AVI/MOV/Matroska VFW fourcc 映射到 `msrle`/`msvideo1`/`camtasia`/`8bps`；
  MSMPEG4/WMV 的 AVI/MOV/Matroska fourcc（WMV1、WMV2/GXVE、MPG4/MP41、MP42/DIV2、MP43/DIV3/DIV4/DIV5/DIV6/DVX3/AP41/COL0/COL1/3IVD）映射到 `wmv1`/`wmv2`/`msmpeg4v1`/`msmpeg4v2`/`msmpeg4v3`；Matroska `V_MPEG4/MS/V3` 已映射，`V_MS/VFW/FOURCC` 解析 BITMAPINFOHEADER fourcc 后对 WMV/MSMPEG4 轨道剥离前 40 字节作为 extradata（含奇数长度修正），其他 VfW 轨道保留原始 CodecPrivate；
  RealVideo RV10/RV20/RV30/RV40 的 AVI/MOV fourcc（RV10/RV20/RV30/RV40 及小写）映射到对应 codec 名；RealMedia demuxer 给出 rv10/rv20/rv30/rv40 轨道与 extradata，Matroska `V_REAL/RV10`、`V_REAL/RV20`、`V_REAL/RV30`、`V_REAL/RV40` 已在 `ff_mkv_codec_id` 映射；facade 对 rv10/rv20/rv30 要求 extradata（缺失则 UnsupportedCodec），rv40 的 extradata 可缺省。
- `patented/format_decode/flv_video.mbt`：FLV legacy codec id 2 识别为 `flv1`，payload 直接跟在 flags 字节后。
- `libavformat/flv_av_wbtest.mbt`：原「Sorenson 拒绝」用例改用 VP6 id 4。
- `libavformat/mpeg4_video_playback_wbtest.mbt`：MPEG-4 facade 解码与 flush、MOV/AVI 标签映射用例。
- `libavformat/dv_video_playback_wbtest.mbt`：DV facade 解码（PAL 420 / NTSC 411）、MOV/AVI 标签映射用例。
- `libavformat/theora_video_playback_wbtest.mbt`：Theora/VP3 facade 解码（Xiph 头 + 合成关键帧）与 Matroska/AVI 标签映射用例。
- `libavformat/ogg_theora_wbtest.mbt`：Ogg/Theora demux、StreamInfo 与 facade 解码用例。
- `libavformat/ogg_theora_mux_wbtest.mbt`：Ogg/Theora 封装页面布局（BOS/头部页/关键帧刷新页/1 秒页/EOS）与 demux+facade 解码回环、长流粒度与损坏 extradata 拒绝用例。
- `libavformat/playback_ogg_av_wbtest.mbt`：多流 Ogg（Theora+Vorbis 与音频 BOS 在前的 Theora+Opus）的流表、时间基、合并包顺序与单调性、视频关键帧解码、`decode_audio_file` 裁剪一致性与视频/音频 seek 用例。
- `libavformat/mp4_mkv_remux_wbtest.mbt`：MP4→Matroska 重封装（真实 H.264+AAC / HEVC+AAC MP4 的码包、标签、音频 PCM 与视频帧一致、Opus/MP3 与 AC-3/E-AC-3 的 CodecPrivate/priming/解码、纯视频 MP4 与不支持编码拒绝）。
- `libavformat/mp4_webm_remux_wbtest.mbt`：MP4→WebM 重封装（真实 AV1+Opus 与合成 VP9+Opus MP4 的 av1C/OpusHead、码包、pts、视频帧与 PCM 一致，纯视频 VP9/AV1 MP4，以及 H.264/非 Opus 音轨/非 MP4 输入拒绝）。
- `libavformat/matroska_webm_remux_wbtest.mbt`：Matroska/WebM→WebM 重封装（VP9+Opus 含 pre-skip/discard padding、AV1+Opus 含 av1C、Matroska 纯视频 VP9/AV1、Matroska/WebM 纯 Opus 音轨的 pre-skip 与裁剪一致、解码帧/PCM 一致，以及 HEVC/多声道 Opus/非 Matroska 输入拒绝）；并覆盖 Matroska VP9+Vorbis→WebM 的 Vorbis CodecPrivate/采样率/码包/PCM 与 WebmAvMuxer Vorbis 参数校验。
- `libavformat/mkv_codec_remux_wbtest.mbt`：Matroska 封装/重封装的 VP9、AV1 视频与 Vorbis 音频（MkvAvMuxer VP9/AV1 + Opus 与 WebM 解码一致、MP4 VP9+Opus 与 AV1+AAC 转 MKV 保留 av1C/OpusHead 及解码一致、MKV 重封装 VP9/AV1 + Opus 与 H.264 + Vorbis 的码包/CodecPrivate/Vorbis PCM 一致）。
- `libavformat/ogg_vorbis_mux_wbtest.mbt`：新增 Ogg Vorbis 每包时间戳用例（编码输出单包页的起始 pts/EOS 末包时长截断、`ogg_write_page_multi` 多包页回溯、零 granule 首页 -1 与解码长度回读）。
- `libavformat/wmv_video_playback_wbtest.mbt`：WMV1/MSMPEG4v2/v3 与 WMV2 facade 解码、AVI/MOV/MKV 标签映射，以及 ASF WMV2 真实样本（10 帧 160x120、画面非均匀）解码冒烟用例。
- `libavformat/rv_video_playback_wbtest.mbt`：RV10/RV20 facade 解码、AVI/MOV/MKV 标签映射，以及 RealMedia RV20（16 帧 320x240）与 RV10（22 帧 160x112）真实样本解码冒烟用例（画面非均匀）。
- `libavformat/rv34_video_playback_wbtest.mbt`：RV30/RV40 合成 I16x16 帧 facade 解码（含 flush 延迟输出）与 AVI/MOV/MKV 标签映射用例。
- `libavformat/mov_palette_wbtest.mbt`：Qt palette 解析、MOV depth/palette 进入 StreamInfo、facade 调色板解码、AVI palette 提取、Matroska VfW H.263/H.261 fourcc 与 fixup depth、`V_QUICKTIME` 规范/非规范 sample 描述与默认调色板、`A_QUICKTIME` 音频 sample 描述、`A_MS/ACM` 的 codec/声道/extradata/ADPCM block_align/G.726 bits/WMA v2/ATRAC3/G.723.1 解码打开、VfW 40 字节头剥离与 H.264 avcC 打开、以及 Matroska VfW H.264 Annex B 首包 seed 用例。
- `restricted/video_decode/realvideo/realvideo_rv34*.mbt`：RV30/RV40 移植（rv34 核心、VLC/系数、帧内预测、DSP、环路滤波、运动矢量/补偿、白盒测试）。
- `restricted/source-files.txt`、`restricted/decode-packages.txt`、CI workflow decode 方向构建、`restricted/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`README.md`、`scripts/check_port_notices.py` 已同步。

验证：
- `moon check --target wasm-gc`：0 错误。
- `moon test libavformat --target wasm-gc --no-render`：1455/1455（含 4 个 legacy、14 个 mov palette、3 个 mpeg4、2 个 dv、3 个 theora、4 个 wmv、6 个 realvideo facade 用例，4 个 Ogg/Theora 封装页面/回环用例、3 个 Ogg/Theora 与 Ogg 音频 seek 用例、2 个多流 Ogg 音视频用例、2 个 Ogg Vorbis 每包时间戳用例、6 个 MP4→Matroska 重封装用例、4 个 MP4→WebM 重封装用例、6 个 Matroska/WebM→WebM 重封装用例与 4 个 Matroska VP9/AV1/Vorbis 重封装用例）。
- 新包测试：h261 5/5、h263 5/5、legacy 13/13、mpeg4 9/9、dv 5/5、theora 6/6、wmv 7/7、realvideo 15/15。
- `restricted` decode 方向 release 构建：25 个 `.core` 与 `restricted/decode-packages.txt` 完全一致；
  受限 CLI release 构建：12 个 `.core` 与 `restricted/compiled-packages.txt` 完全一致。

## 已知限制

- H.263 拒绝 OBMC/4MV、AIC、PB 帧、H.263+ B 帧、slice structured、RPS/ISD、alt_inter_vlc；这些模式会返回空帧并计数错误，不输出错误画面。
- legacy 八个解码器输出 rgb24；调色板接口为 256×3 字节 RGB，未给时用灰度渐变。QTRLE/MSRLE/MSVideo1/TSCC/8BPS 位深由构造参数指定，facade 从 `StreamInfo.bits_per_coded_sample` 传入（缺失时默认：QTRLE 24 bpp、MSRLE 8 bpp、MSVideo1 8 bpp、TSCC 8 bpp、8BPS 24 bpp）；调色板从 `StreamInfo.palette` 传入（MOV `ctab`/inline colour table、AVI BITMAPINFOHEADER RGBQUAD；Matroska VfW 仅带 depth，不提取调色板，与 FFmpeg matroskadec 一致）。
- MSRLE/MSVideo1/TSCC/8BPS 解码器按 FFmpeg 9.0.3 的块/RLE/pixel 布局实现；TSCC 的 zlib inflate 从 `restricted/image_decode/inflate.mbt` 复制到 legacy 包（仅依赖 core 与 shared），TSCC 的 Z_DATA_ERROR「空帧」语义简化为错误计数并返回空帧；8BPS 32bpp 的 alpha 平面解码后丢弃，输出 RGB24。测试为自造 RLE/块/平面流与 stored-zlib 流，无真实参考向量。
- Cinepak 的索引（bits_per_coded_sample==8）模式可通过 `CinepakDecoder::new_palette` 使用；facade 在 depth==8 时走该路径并传入调色板，其余走 RGB 码本路径。
- 无码流参考向量（本机 docker daemon 与 ffmpeg 不可用）；测试为自造码流与表/解析不变量验证。后续可用 ffmpeg 生成 FLV1/H.263/MPEG-4/Cinepak/QTRLE 样本补真实流回归。
- `restricted` 快照的 `compiled-packages.txt` 未变化（受限 CLI/browser 没有挂视频解码 API）；`decode-packages.txt` 已加八个 `.core`（dv、h261、h263、legacy、mpeg4、realvideo、theora、wmv）。
- MPEG-4 Part 2 仅支持 8-bit 4:2:0 矩形 progressive SP/ASP 常用子集；拒绝 studio profile、binary/gray shape、静态 sprite/GMC、quarter-pel、data partitioning、RVLC、scalability、newpred 与 OBMC。未实现多 slice/resync 标记与错误隐藏；每个包只解析第一个 VOP（常规 MP4/AVI 一帧一包足够，packed B 帧多 VOP 未支持）。B 帧 direct 依赖 future P 的 8x8/16x16 标记。
- MPEG-4 测试为自造码流（VOL/VOP I/P/B、VLC 表回环、RL/escape、B 帧重排与 flush），无 FFmpeg/C 参考向量可比对。
- DV 解码每包一完整帧（120000/144000/240000/288000/480000/576000 字节）；实现 FFmpeg 全部 9 个 profile 与 8-bit yuv411p/yuv420p/yuv422p 输出，未移植 FFmpeg 的错误隐藏重试，损坏 segment 会报错并计数。DV 测试为自造 DC-only 帧与 AC/IDCT 单测，无真实 DV 参考向量。
- MOV `dvh1` 仍保留既有 HEVC 映射，未按 sample 内 `dvcC`/Dolby Vision 信息细分；其余 DV MOV fourcc 已映射到 `dvvideo`。
- Theora/VP3 支持 8-bit Theora（yuv420p/yuv422p/yuv444p）与 On2 VP3 版本 0/1（yuv420p）；拒绝 VP4（version>=2）与 10-bit Theora。实现了识别/Setup 头解析、Setup Huffman 表与 VP3 固定 bias 表 VLC、量化矩阵/qr 表、Hilbert 块映射、DC 预测、半像素 MC、golden/last 参考帧与环路滤波；未移植错误隐藏。`playback_ogg` 已接入 Ogg/Theora 视频（`restricted/format_decode/ogg_theora.mbt` 解析 Ogg 页、三头与 Theora 粒度时间戳，按 FFmpeg 的 BE16 尺寸 Xiph 打包生成 extradata，`MediaFile` 通过新增 `OggTheora` 源播放），Ogg Vorbis/FLAC/Speex/Opus 音频保持原样；Theora 仍通过 Matroska `V_THEORA` CodecPrivate（Xiph lacing）接入，VP3 通过 Matroska `V_VP3` 与 AVI `VP31`/`VP30` 接入。Theora 测试为自造 Xiph 头/Setup Huffman/关键帧与 VP3 DC-only 合成帧及 IDCT 单测，环路滤波/帧间 MC 路径无真实参考向量覆盖。新增 `OggTheoraMuxer`（`restricted/format_encode/ogg_theora_mux.mbt`）按 oggenc.c 写识别/重建评论/Setup 头页与 Theora 粒度数据页（关键帧/时间戳跳变/1 秒刷新、EOS），测试覆盖页面标志与粒度及 demux 回环、关键帧 seek 与 Ogg 音频包 seek，无 FFmpeg 二进制对拍。MP4→Matroska 重封装受 `MkvAvMuxer` 单 Cluster 限制（时间戳需在 32 秒内），只支持单视频轨（H.264/HEVC）加可选单音轨（AAC/Opus/MP3/AC-3/E-AC-3），输出 Matroska 的标签名按 Matroska 惯例在读回时转成大写键（如 `ENCODER`）。MP4→WebM 与 Matroska/WebM→WebM 重封装同样受单 Cluster 32 秒限制，支持单个 VP9/AV1 视频轨（H.264/HEVC 拒绝）加可选 Opus/Vorbis 音轨（仅单声道/立体声；MP4 输入仅 Opus，Matroska/WebM 支持 Opus 与 Vorbis），或纯 Opus 音轨（纯音频重封装按 Opus 包时长顺序重排、忽略非连续 pts；纯 Vorbis 音频-only 输出不支持，Vorbis 不保留 DiscardPadding）；VP9 不写 vpcC（与 FFmpeg matroskaenc 一致）；WebM 输出接受 MP4 或 Matroska/WebM 输入，其他输入返回错误。Matroska 封装现在支持 VP9/AV1 视频（VP9 不写 CodecPrivate，AV1 写 av1C）与 A_VORBIS 音频（Xiph CodecPrivate）；MP4→MKV 支持 VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3，MKV 重封装支持 VP9/AV1 + AAC/AC-3/E-AC-3/MP3/Opus/FLAC/Vorbis；Matroska Vorbis 解码复用 Ogg 的 Xiph 私有头路径，但 MKV 路径不做尾部 granule 裁剪（仅 Ogg 路径按 total_samples 裁剪）。多流 Ogg 播放取每条逻辑流的首个 BOS 页拆页后送入现有单流 demuxer，支持一个 Theora 视频流加一个 Vorbis/Opus/FLAC/Speex 音频流；链式或含多个音频/视频逻辑流时回退到原有单流分支（只看首个 logical stream），音视频包按呈现时间合并而不是按 Ogg 页内实际交错顺序，多流测试为进程内构造后按页交错的合成文件。Ogg Vorbis 每包时间戳的 mode 表反推沿用 FFmpeg `vorbis_parser` 的启发式（Setup 头反向搜索，最多 63 个 mode）；识别失败时退化为页 granule 时间戳。
- WMV/MSMPEG4 仅支持 8-bit 4:2:0 I/P 帧（MSMPEG4 v1/v2/v3、WMV1、WMV2）；WMV2 IntraX8（`j_type`）未移植，遇到时计数错误并返回空帧。未移植错误隐藏；MSMPEG4 v1 起始码/切片按 FFmpeg 规则解码，V1/V2/V3 帧尾 ext header 在 I 帧解码后读取。WMV2 支持 mspel 四分之一亮度插值、8x4/4x8 ABT（partial IDCT 位于 wmv_dsp.mbt）与 extradata 中可选的 h263 环路滤波；WMV1/WMV2 使用 wmv1 DC scale 表，V3 使用 MPEG-4 DC scale 表。WMV2 需要 4 字节 extradata（AVI/MATROSKA VfW 提供；缺失/无效则 facade 报错）。合成测试覆盖 MSMPEG4 v2/v3、WMV1/WMV2 的 I 帧与 P 跳过/零运动帧；真实回归只验证 ASF `wmv2` 样本 10 帧 160x120 解码与画面非均匀，未比对 FFmpeg 像素 MD5。
- RealVideo 仅支持 8-bit 4:2:0 RV10/RV20/RV30/RV40（RV10 支持 version 1/v3 DC 差分 VLC；RV20 支持 AIC、modified quant、H.263 环路滤波、B 帧 direct/前向/后向/双向与 RPR 分辨率切换；RV30/RV40 支持 rv34 帧内预测与 AIC 模式、I/P/B、16x16/16x8/8x16/8x8 分区、B direct/前向/后向/双向与加权预测、三分像素/四分之一像素 MC、RV30 weak 与 RV40 adaptive 环路滤波、RPR；低延迟关闭时延迟一帧输出并在 flush 输出剩余参考帧）；拒绝 RV10 OBMC（extradata micro 版本 2）、H.263 4MV、PB 帧，以及未来参考为 8x8 帧间的 B direct（均计数错误并返回空帧）。RV30/RV40 未移植 FFmpeg 错误隐藏（损坏 slice 计数错误并返回空帧），且未复刻 `rv34` parser 的时间戳重写。测试为合成码流（VLC/变换/预测/MC/环路滤波单测、I16x16 残差、I/P skip、B forward 与 RV30/RV40 facade）与 RealMedia 真实样本回归（RV20 16 帧 320x240、RV10 22 帧 160x112，仅验证帧数/尺寸/画面非均匀），未比对 FFmpeg 像素 MD5。

- Matroska `A_MS/ACM` 的 PCM/G.711/G.723.1 等直接按 codec 名解码；ADPCM（`adpcm_ms`/`adpcm_ima_wav`/`adpcm_ima_dk3`/`adpcm_ima_dk4`）、G.726、ATRAC3 与 WMA v1/v2/Pro/Lossless/Voice 通过 `MkvTrack.block_align`/`bit_rate`/extradata 打开；其余 WAV ACM codec 走通用 `AudioDecoder::open`。

- Matroska VfW H.264 优先用 CodecPrivate 中剥离 40 字节头后的 avcC/Annex B extradata；无外置 extradata 时用首个以起始码开头的包做 Annex B seed（若首包不含起始码则无 seed）。

## 下一批候选（均为未完成）

优先级按常用程度：
1. MPEG-4 Part 2 Visual（DivX/Xvid）：已在本轮完成 SP/ASP 常用子集（见上表与限制），最后一件专利于 2026-07-19 到期。
2. DV/DVCPRO（DV25/DV50/DV100）：已在本轮完成全部 9 个 profile（见上表与限制）。
3. Theora/VP3（`vp3.c` 约 3180 行，Xiph 明确免专利）：已在本轮完成（见上表与限制）。
4. WMV7/WMV8（MSMPEG4 v1-v3/WMV1/WMV2）：已在本轮完成（含 WMV2 mspel/ABT/loop filter，见上表与限制）。
5. RealVideo RV30/RV40（`rv34.c`/`rv40.c`/`rv30.c`）——已完成（见上表与限制）。
6. 其余旧解码器：TSCC、MSRLE、MSVideo1、8BPS 已在本轮完成（Cinepak/QTRLE/RPZA/SMC 之前已完成）。
7. 容器侧：Matroska `V_MS/VFW/FOURCC` 的 H.263/H.261 fourcc 与 depth、MOV `ctab` 调色板与 sample depth、AVI BITMAPINFOHEADER 调色板/深度、Matroska `V_QUICKTIME` 视频与 `A_QUICKTIME` 音频 sample 描述（含 `ff_get_qtpalette`）、`A_MS/ACM`（WAVEFORMATEX）、VfW 全 codec 40 字节头剥离与 H.264/MPEG-4/MPEG-1/2/VP3/Theora/DV 等 fourcc 已在本轮完成；MP4 `mp4v` 已接入 MPEG-4。暂未列新的明确待做项，后续按需补充其他容器/标签细节。
