# MoonFFmpeg 受限源码

本目录是受限构建的物理源码边界：仓库内所有传递依赖均位于 `restricted/` 下，
不依赖 `libavcodec/`、`libavformat/`、`libavutil/`、`pending_review/` 或 `patented/`。
完整构建通过 `libavcodec/still_image` 与 `libavformat/restricted_format_exports.mbt`
等兼容桥复用这些包。

## 目录与方向隔离

读取（解码 / 解复用）包与写入（编码 / 复用）包**严格互不依赖**，双向共用的数据结构、
码表和纯算法集中在 `restricted/shared/` 与 `restricted/format_shared/`。任一方向都可
独立编译，不会夹带另一方向的代码。

| 包 | 方向 | 覆盖格式 |
| --- | --- | --- |
| `image_decode` | 仅解码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF（解复用与解码）、JPEG/MJPEG、JPEG-LS、JPEG 2000 Part 1、DDS 及 zlib 解压 |
| `image_encode` | 仅编码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、MJPEG（baseline）及 zlib 压缩 |
| `audio_decode` | 仅解码 | FLAC、PCM 家族（DVD/Blu-ray LPCM、S302M、DAUD、planar s16be/s16le）、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726/G.723.1、GSM 06.10（含 WAV49）、Speex、MACE、通用 ADPCM & DPCM 家族、ALAC、WavPack、TTA、Shorten、Musepack SV7/SV8、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM、WMA v1/v2/Pro/Lossless/Voice、MSN Siren、SBC/mSBC、经典 aptX、RealAudio 14.4/28.8、ATRAC1、ATRAC3、ATRAC3AL 基础层 |
| `audio_encode` | 仅编码 | FLAC、PCM 家族（S302M/Blu-ray LPCM/DAUD）、MP2/MP3、Vorbis、G.711/G.722/G.726、GSM 06.10、通用 ADPCM/RoQ DPCM、ALAC、WavPack、TTA、QOA、DFPWM、WMA v1/v2、SBC/mSBC、经典 aptX |
| `wav_decode`、`wav_encode` | 读 / 写分离 | RIFF/WAVE 整数 PCM（8/16/24/32 位） |
| `format_shared` | 双向容器公共件 | 字节序读写、ProbeData、UTF-8、RawAudioFrame/Track（ID3v2/MP3 帧扫）、ID3v2/Vorbis/FLAC/WAV/BEXT 元数据、RIFF/MOV 标签表、RawVideo/Y4M 与文本字幕数据结构 |
| `video_decode/h261`、`video_decode/h263` | 仅视频解码 | H.261、H.263（基线/H.263+ 常用模式）与 FLV1（Sorenson Spark）8-bit 4:2:0 解码，输出 yuv420p 平面 |
| `video_encode/h261` | 仅视频编码 | H.261 QCIF/CIF 8-bit 4:2:0 I/P 编码：picture/GOB 头、MBA/MTYPE、8-bit intra DC、run-level AC VLC 与 escape；P 帧为零运动残差/运动补偿宏块，共享 IDCT 维护重构参考帧，GQUANT 1..=31，GOP 1..=1024 |
| `video_decode/legacy` | 仅视频解码 | Cinepak（v1/v4 码本与矢量）、QuickTime Animation（QTRLE 1/2/4/8/16/24/32 bpp）、RPZA（RGB555 块）、SMC（PAL8 块）、Microsoft RLE（4/8/24 bpp）、Microsoft Video 1（8/16 bpp）、TechSmith TSCC/Camtasia（zlib + MS RLE，8/16/24/32 bpp）、QuickTime 8BPS（8/24/32 bpp 平面 RGB），输出 rgb24 |
| `video_decode/mpeg4` | 仅视频解码 | MPEG-4 Part 2 Visual（Simple/Advanced Simple Profile 常用子集）：VOL/VOP、视频包重同步、I/P/B、MPEG/H.263 量化、DC/AC 预测、16x16/8x8 MC、B direct，输出 yuv420p |
| `video_decode/dv` | 仅视频解码 | DV/DVCPRO（DV25/DV50/DV100）：全部 9 个 profile，8-bit yuv411p/yuv420p/yuv422p，含 2x4x8 IDCT 与多级 DV 位流池 |
| `video_decode/theora` | 仅视频解码 | Theora（8-bit yuv420p/yuv422p/yuv444p）与 On2 VP3（版本 0/1，yuv420p）：识别/Setup 头、Huffman/量化/环路滤波表、Hilbert 块映射、DC 预测、半像素 MC 与 golden/last 参考帧；拒绝 VP4 与 10-bit Theora |
| `video_decode/ffv1` | 仅视频解码 | FFV1 版本 0/1/2/3/4，整数 YUV/RGB、v4 浮点重映射和 RGGB Bayer，逐切片 CRC 与损伤区域复制。 |
| `video_decode/wmv` | 仅视频解码 | Microsoft MPEG-4 v1/v2/v3（MSMPEG4/DivX 3）、WMV7（WMV1）与 WMV8（WMV2）：8-bit 4:2:0 I/P、DC/AC 预测、半像素/四分之一像素 mspel MC、WMV2 8x4/4x8 ABT 与可选环路滤波，以及 WMV2 IntraX8（j_type）I 帧子解码器 |
| `video_decode/realvideo` | 仅视频解码 | RealVideo 1.0（RV10 v1/v3）与 RealVideo 2.0（RV20，含 AIC、modified quant、H.263 环路滤波与 B 帧 direct/双向预测）：8-bit 4:2:0 I/P/B、切片表、RPR 分辨率切换；以及 RealVideo 3.0/4.0（RV30/RV40，rv34：AIC 帧内模式、I/P/B 分区与加权预测、RV30 三分像素 / RV40 四分之一像素 MC、RV30 weak / RV40 adaptive 环路滤波、RPR）；拒绝 RV10 OBMC、4MV 与 PB 帧 |
| `format_decode` | 仅解复用 / 读取 | AIFF、AU、FLAC、Ogg（Vorbis/Speex）、G.723.1、MLP/Shorten、PCM 容器、WavPack、xWMA、APE、APC、AEA（ATRAC1）、通用 IVF、LXF、SWF（PCM、Flash ADPCM、MP3）、image2、Y4M 读取、SRT/WebVTT 解析 |
| `format_encode` | 仅复用 / 写入 | ISO BMFF/MP4 通用 box 核、EBML/WebM 通用核、通用 IVF、SWF、WAV、Matroska 索引/静帧/字幕、MXF 标签、MP4 faststart/静帧/字幕、Y4M 写入、SRT/WebVTT 生成 |
| `shared` | 双向编解码公共件 | 框架类型、CRC/MD5/Base64/Bessel、BitReader/BitWriter/TtaBits/VlcBook、DEFLATE、IDCT/DCT、JPEG/GIF 公共件、各音频核心件与码表、AVLFG、KBD 窗及 `gsm.COPYRIGHT` |
| `alacdsp_v128`、`float_dsp_v128`、`lossless_audiodsp_v128`、`mlpdsp_v128`、`vorbisdsp_v128`、`wmavoice_tx_simd` | 仅解码 SIMD DSP | 跟随 `audio_decode` |
| `tx_float` | 仅解码 DSP | 浮点 FFT 与逆 MDCT（ATRAC 族共用），跟随 `audio_decode` |
| `sbcdsp_v128` | 仅编码 SIMD DSP | 跟随 `audio_encode` |
| `g722_dsp_v128`、`lossless_dsp_v128`、`mpegaudiodsp_v128`、`ttadsp_v128` | 双向 SIMD DSP | 编解码共用 |
| `cli`、`cmd/restricted` | 受限入口 | 受限命令行工具 |

## 独立构建与方向校验

库调用可通过 `format_decode.w64_pcm_open` 独立读取 Wave64 的整数 PCM、浮点 PCM 和 G.711。已有编码载荷可通过 `format_encode` 的 `ircam_write_pcm`、`sox_write_pcm` 和 `sphere_write_pcm` 生成完整文件。这些接口属于库，CLI 入口见 `restricted --help`。

在模块根目录执行：

```sh
# 完整受限 CLI
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted

# 仅解码 / 解复用方向（零编码/复用 .core）
moon build --target wasm --release --target-dir _build/decode \
  restricted/image_decode restricted/audio_decode restricted/wav_decode \
  restricted/format_decode restricted/video_decode/dv restricted/video_decode/h261 \
  restricted/video_decode/h263 restricted/video_decode/legacy restricted/video_decode/mpeg4 \
  restricted/video_decode/theora restricted/video_decode/wmv \
  restricted/video_decode/realvideo

# 仅编码 / 复用方向（零解码/解复用 .core）
moon build --target wasm --release --target-dir _build/encode \
  restricted/image_encode restricted/audio_encode restricted/wav_encode restricted/format_encode restricted/video_encode/ffv1 restricted/video_encode/h261
```

发布快照以 `restricted/source-files.txt` 为准，CI 在独立源码快照中构建并逐项比对
`compiled-packages.txt`、`decode-packages.txt` 与 `encode-packages.txt`。

## 浏览器 Wasm

从受限源码构建 `restricted/browser`，完整仓库则可构建 `demo/api`。两种单模块产物都能用同一个 [JavaScript 加载器](browser/client.mjs) 调用，需要支持 WasmGC 和 JS String Builtins 的运行时。

```sh
moon build --target wasm-gc --release restricted/browser
moon build --target wasm-gc --release demo/api
```

部署时为加载器传入构建输出里的 `browser.wasm` 或 `api.wasm`。用 `edition` 和 `supports(operation)` 决定界面开放项。操作名对应 Wasm 导出名去掉 `ff_` 前缀。

```js
import { loadMediaWasm, decodeMediaBytes } from "./client.mjs";

const media = await loadMediaWasm("./browser.wasm");
const input = new Uint8Array(await file.arrayBuffer());
const { probe } = media.call("probe", input);
// ffprobe-style report (format + streams, packets for the containers
// `probe_packets` indexes) in any ffprobe writer:
// media.call("ffprobe", input, "-of", "json")
// media.call("ffprobe", input, "-show_packets", "-of", "compact")
// media.call("ffprobe", input, "-show_chapters", "-of", "json")
// media.call("ffprobe", input, "-show_entries", "stream=codec_name,width", "-of", "csv=p=0")
const { wav } = media.call("decode_audio", input, 0);
const output = decodeMediaBytes(wav);
```

受限浏览器与 CLI 入口的图像、音频及文件工具见 [npm 使用手册](browser/README.md)。源码包的各方向编解码器、容器、字幕和基础工具的 MoonBit 调用方式见 [源码使用手册](USAGE.md)。

其余专利归类目录：
- **待核（证据不足或立场冲突，含 aptX HD 解/编拆包、Audible AA/AAX DRM 容器与游戏私有容器）**：见 [pending_review/README.md](../pending_review/README.md)
- **有专利问题（AMR-WB、AAC/HE-AAC 解/编拆包、VP9/MPEG-1&2 纯解码、H.264/HEVC/AV1、HLS/DASH 读写拆包、MPEG-TS 与专利编码封装）**：见 [patented/README.md](../patented/README.md)
- **全量专利与方向核查依据**：见 [doc/FORMAT_DISTRIBUTION.md](../doc/FORMAT_DISTRIBUTION.md)


## npm 发布目标

npm 包应覆盖通过中美审查的已实现视频、音频、图像、容器、滤镜与工具，提供 JavaScript 或 CLI 可运行入口，并为每项功能提供详细用法。现有版本的实际接口以其 npm 手册为准，源码包中的功能需要完成接线、构建及验证才能作为 npm 功能交付。
