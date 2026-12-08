# MoonFFmpeg 受限源码

本目录是受限构建的源码边界。完整构建可以复用这些包，受限构建的仓库内
依赖均位于此目录。

| 包 | 用途 |
| --- | --- |
| `image_decode` | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF（解复用与解码）、JPEG 2000、DDS、JPEG/MJPEG/JPEG-LS 解码、FLAC 解码、PCM DVD/Blu-ray LPCM/S302M/PCM DAUD 解码、MP1/MP2/MP3 解码、Opus（CELT/Silk/Hybrid）解码、Vorbis 解码、G.711 A-law/µ-law 与 G.722/G.726/G.723.1 解码、GSM 06.10（含 WAV49）解码、Speex 解码、MACE 解码、通用 ADPCM（IMA/MS/Yamaha/OKI/CT/Apple/Argo/ALP/Duck/MTF 等）与 DPCM 家族（RoQ/Xan/SOL/WS SND1/Gremlin/DERF/WADY/8SVX/SDX2/_DERF 等）解码及 zlib 解压 |
| `image_encode` | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、MJPEG（baseline）、FLAC、S302M/Blu-ray LPCM/PCM DAUD、MP1/MP2/MP3、Opus、Vorbis、G.711 A-law/µ-law、G.722/G.726/GSM 06.10、RoQ DPCM、Flash/SWF ADPCM、IMA WAV/WS/SSI/APM/QuickTime/ALP/Argo 编码及 zlib 压缩 |
| `wav_decode` | RIFF/WAVE 整数 PCM 读取 |
| `wav_encode` | RIFF/WAVE 整数 PCM 写入 |
| `lossless_dsp_v128` | 无损音频 DSP 公共件（FLAC 等使用，SIMD 版） |
| `mpegaudiodsp_v128` | MPEG 音频 DSP 公共件（MP1/2/3 合成滤波/MDCT/子带，SIMD 版） |
| `opusdsp_v128` | Opus DSP 公共件（PVQ 搜索/重叠合成/后滤波，SIMD 版） |
| `float_dsp_v128` | 浮点 DSP 公共件（向量乘加/窗口/限幅，SIMD 版） |
| `vorbisdsp_v128` | Vorbis DSP 公共件（迭代式逆 FFT，SIMD 版） |
| `g722_dsp_v128` | G.722 QMF 滤波公共件（编解码双向使用，SIMD 版） |
| `shared` | 框架类型、校验和（CRC/MD5）、BitReader/TtaBits、Base64、格式表、读写共用代码、Blu-ray LPCM 声道表、MP1/2/3 DSP 与码表、MPA 帧头、Opus 头/包解析与 PVQ 缓存/CELT 数学与码表、朴素 MDCT、Bessel、JPEG 公共件与 IDCT/DCT 公共件（含 SIMD 版）、ADPCM 预测状态/码表/限幅帮手、G.722 子带预测器与 QMF 公共件、GSM LAR/APCM 公共件与定点乘 |
| `cli`、`cmd/restricted` | 受限命令行工具 |

在模块根目录构建。

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
```

发布快照以 `restricted/source-files.txt` 为准，另随附模块配置、
分发说明、格式分发清单及许可证。CI 在独立源码快照中构建，逐项比对
`restricted/compiled-packages.txt`，并分别构建读取包和写入包以核对各自
的依赖。某个格式只纳入解码时，加入读取实现和它所需的共用代码。

这里记录的是技术构建范围。目标市场的分发结论应按具体格式、实现和读写方向分别核对。
