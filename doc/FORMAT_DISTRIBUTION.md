# 格式与功能分发清单

目录归类的审查范围为 **美国和中国大陆**。本文按格式、方向及用途登记专利与源码版权依据。仓库实现情况以 README 的支持范围表为准。基础资料始于 2026-12-08，本轮中美复核日期为 2026-12-14。

- 「无专利问题」：受限版的现有专利归类。表中保留原有分类依据。待核功能迁入受限目录时，须确认相关专利权项及所迁源码版权在美国和中国大陆均已到期。专利按逐件期限调整与实际法律状态核对。 [USPTO](https://www.uspto.gov/patents/laws/patent-term-calculator.html) · [中国《专利法》第四十二条](https://english.cnipa.gov.cn/art/2022/10/13/art_3068_179273.html)
- 「有专利问题」：存在活跃许可计划或第三方专利主张的方向。
- 「待核」：证据不足。默认按有专利问题处理，保留在受限快照之外。
- 探测、解封装、重封装不执行编解码过程，专利风险通常低于解码与编码，
  但本清单仍逐方向登记，不自动放行。
- 目录结论限于美国和中国大陆，其他地区的专利信息作为背景资料。
  [专利地域性](https://www.wipo.int/en/web/patents/faq_patents)

## 1 无专利问题

### 1.1 视频与图像（解码与编码均无问题）

| 格式 | 仓库方向 | 公开依据 |
| --- | --- | --- |
| MPEG-1 视频 | 解码 | 专利池早已全部到期，无活跃许可计划。 |
| H.261 | 解码 + 编码 | 1988/1990 年 ITU-T 建议；运动估计相关专利已到期，无活跃许可计划（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/) 列为 US/EU/JP/其他 FREE）。编码器移植自 FFmpeg `libavcodec/h261enc.c` 与 `h261data.c`（LGPL-2.1-or-later），覆盖 QCIF/CIF 8-bit 4:2:0 I/P 编码，P 帧为零运动残差编码与运动补偿跳过宏块。 |
| H.263 / H.263+ / FLV1（Sorenson Spark） | 解码 | 1996/1998/2002 年标准与 Flash 实现；所逐件核对的视频编码专利已到期，Wattenberg 表列为 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。FLV1 走 H.263 解码核。 |
| Cinepak / QuickTime Animation（QTRLE）/ RPZA / SMC / MSRLE / MSVideo1 / TSCC / 8BPS | 解码 | 1990 年代至 2000 年代初 QuickTime/AVI/Windows 旧式帧内、块与 RLE 编码格式，无活跃专利池或授权计划，相关专利已过期；早期格式在 Wattenberg 表列为 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| MPEG-4 Part 2 Visual（Simple/Advanced Simple Profile） | 解码 | 最后一组视频编码专利于 2026-07-19 到期，已无活跃许可计划；本实现覆盖 SP/ASP 常用子集（VOL/VOP、I/P/B、量化、预测、MC、B direct），不含 GMC/四分之一像素/数据分区/RVLC/可分级等高级工具。 |
| DV / DVCPRO（DV25/DV50/DV100） | 解码 | 1990 年代 DV 格式与 SMPTE 314M/370M 规范；所核对的视频编码专利已过期，无活跃许可计划。 |
| Theora / On2 VP3 | 解码 | Xiph.Org 以 BSD 风格许可发布 Theora/VP3 规范与参考实现并声明不主张专利；VP3 为 On2 捐赠给 Xiph 的基底格式，Theora 为其后继。 |
| MSMPEG4 v1/v2/v3、WMV7（WMV1）、WMV8（WMV2） | 解码 | 1990 年代末至 2000 年代初 Microsoft MPEG-4 变体与 Windows Media Video 7/8 早期格式；所核对的视频编码专利已到期，无活跃许可计划。本实现覆盖 MSMPEG4 v1/v2/v3 与 WMV1/WMV2 的 I/P、DC/AC 预测、MC、WMV2 ABT 与可选环路滤波，并含 WMV2 IntraX8（j_type）I 帧子解码器。 |
| RealVideo 1.0–4.0（RV10 / RV20 / RV30 / RV40） | 解码 | 1996–2004 年 RealNetworks 视频格式；所核对的视频编码专利已到期，无活跃许可计划（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。本实现覆盖 RV10/RV20 的 8-bit 4:2:0 I/P（RV20 含 B 帧）、AIC、modified quant、环路滤波与 RPR，以及 RV30/RV40（rv34 帧内预测与 AIC 模式、I/P/B、分区/加权预测、三分像素与四分之一像素 MC、RV30/RV40 环路滤波、RPR），不含 RV10 OBMC、4MV 与 PB 帧。 |
| FFV1 | 解码 + 编码 | [RFC 9043](https://www.rfc-editor.org/rfc/rfc9043) 定义的无损视频编码，另支持实验性 v4 的浮点重映射、RGGB Bayer 和两遍范围编码。 |
| Ut Video | 解码 | Ut Video 无损视频格式（FFmpeg 上游实现为 LGPL-2.1-or-later，Copyright (c) 2011 Konstantin Shishkov）；本仓库从 FFmpeg 9.0.3 移植其解码器（`utvideodec.c`/`utvideodsp.c`/`lossless_videodsp.c`）并沿用同一许可，覆盖经典 8-bit、Pro 10-bit、打包 8-bit 与 AVI 封装读取；无编码器。 |
| HuffYUV / FFVH | 解码 | HuffYUV（`HFYU`）与 FFmpeg HuffYUV（`FFVH`）无损视频格式（FFmpeg 上游实现为 LGPL-2.1-or-later，Copyright (c) 2002-2014 Michael Niedermayer）；本仓库从 FFmpeg 9.0.3 移植其解码器（`huffyuvdec.c`/`huffyuv.c`/`huffyuvdsp.c`/`lossless_videodsp.c`）并沿用同一许可，覆盖 v0–v3 经典 12/16/24/32 bpp、8–16 bit 平面 YUV/Gray/RGB/Alpha、LEFT/PLANE/MEDIAN 预测、逐行/隔行与 context 动态表及 AVI 封装读取；无编码器。 |
| Flash Screen Video v1/v2 | 解码 | 2004–2006 年 Macromedia Flash Video 屏幕录制视频编码（FLV codec id 3/6）；FFmpeg 上游 `flashsv.c` 为 LGPL-2.1-or-later（Copyright (C) 2004 Alex Beregszaszi, Copyright (C) 2006 Benjamin Larsson），本仓库移植其解码器（含默认 128 色调色板与 hybrid 模式）并沿用同一许可；基于 zlib/deflate 与块差分，无活跃专利池或授权计划。 |
| JPEG / MJPEG（baseline） | 解码 + 编码 | 基础 JPEG 专利在 1990 年代到期；编码器为原创实现。 |
| JPEG-LS | 解码 | HP 的核心专利已到期。 |
| GIF | 解码 + 编码 | LZW 专利 2003–2004 年到期。 |
| BMP、TGA、PCX、ICO、SGI、Sun Raster | 解码 + 编码 | 无压缩或简单行程格式，无专利主张记录。 |
| TIFF（未压缩 / PackBits / LZW / Deflate） | 解码 + 编码 | LZW 专利与 GIF 相同到期；Deflate 见下一节 zlib。 |
| DPX、Radiance HDR | 解码 + 编码 | SMPTE 与开放规范，无专利主张记录。 |
| PNM（PBM/PGM/PPM/PAM/PGMYUV） | 解码 + 编码 | [Netpbm 格式资料](https://netpbm.sourceforge.net/doc/)描述基本格式。 |
| DDS（DXT1–DXT5、BC1–BC5 与未压缩） | 解码 | S3TC 核心专利约 2015 年到期，末件 2017-10（[Wikipedia：S3 Texture Compression](https://en.wikipedia.org/wiki/S3_Texture_Compression)）。 |
| JPEG 2000 Part 1 | 解码 | 标准化时约 20 家权利人提交免版税声明（[LoC](https://www.loc.gov/preservation/digital/formats/fdd/fdd000138.shtml)、[jpeg.org](https://jpeg.org/jpeg2000)）；专利池随最后专利约 2015 年终止。HTJ2K 与编码未实现。 |

### 1.2 音频与语音（解码与编码均无问题）

| 格式 | 仓库方向 | 公开依据 |
| --- | --- | --- |
| 整数与浮点 PCM 全家族 | 解码 + 编码 | 采样格式无专利主张。含 WAV/Wave64、AIFF/AIFF-C、Sun AU、CAF、IRCAM、SoX、SDS/SDX、D-Cinema DAUD、SMPTE 302M、Blu-ray LPCM、DVD LPCM 等载体。 |
| A-law / μ-law | 解码 + 编码 | ITU-T G.711（1972），专利早已到期。 |
| 通用 ADPCM / DPCM 家族 | 解码 + 编码 | 专利早已到期或从未存在主张。含 MS、IMA WAV、Dialogic OKI、Yamaha、QuickTime、Flash、Creative、Westwood、Sierra SOL、DERF/WADY、Xan、RoQ、DFPWM 等。 |
| G.722、G.726 | 解码 + 编码 | ITU-T 标准（1988/1990），专利到期。 |
| GSM 06.10 与 WAV49 | 解码 + 编码 | 核心专利到期，无活跃计划。 |
| MACE 3:1 / 6:1 | 解码 | Apple 1990 年代简单压缩，无主张记录。 |
| MP1 / MP2 / MP3 | MP1 解码，MP2 和 MP3 编解码 | [Fraunhofer 的历史资料](https://www.mp3-history.com/en/timeline.html)记录该计划最后一项核心 MP3 专利于 2017 年到期。 |
| ATRAC1 / ATRAC3 / ATRAC3plus | ATRAC1 解码与 AEA 读取；ATRAC3 解码与 OMA 重封装；ATRAC3plus 的 OMA 读取与重封装 | 索尼 ATRAC 族专利按 20 年期全部到期。[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)把 1992 / 1999 / 2003 年推出的 ATRAC1 / ATRAC3 / ATRAC3plus 列为各地区 FREE（所引同族专利 WO1995016333A1 / EP0612159B1）。ATRAC1 和 ATRAC3 解码器位于 `restricted/`。ATRAC3 的 WAV、OMA、RealMedia 解封装接线位于完整门面，OMA 容器归类见第 4 章待核容器行。 |
| G.723.1 | 解码 | 池内专利到期后，2017-01-01 起剩余权利人（AudioCodes、Orange、Sherbrooke）改按免版税授权（[Wikipedia：G.723.1](https://en.wikipedia.org/wiki/G.723.1)）。 |
| aptX 经典 | 解码 + 编码 | 核心专利（1980 年代末申请）到期；高通 2023 年开源了 aptX 与 aptX HD 编码器（[Android Police](https://www.androidpolice.com/qualcomm-aptx-hd-open-source)）。aptX HD 见第 2 章。 |
| ALAC | 解码 + 编码 | Apple 参考实现以 Apache-2.0 开源，含专利授予（[alac LICENSE](https://github.com/macosforge/alac/blob/master/LICENSE)）；无第三方主张记录。 |
| MLP / TrueHD | 解码；重封装为 Dolby MAT | 核心 MLP 压缩专利（[US 6,611,212](https://patents.google.com/patent/US6611212/en) 等）2010 年代中后期到期（[Wikipedia](https://en.wikipedia.org/wiki/Meridian_Lossless_Packing)）；Dolby 现存相关专利针对播放处理特性，不覆盖码流格式。 |
| SBC / mSBC | 解码 + 编码 | 专利人对蓝牙应用免版税，蓝牙 SIG 采用者签 [PCLA](https://www.bluetooth.com/wp-content/uploads/2019/03/PCLA-ESign-Version-Version-11.pdf) 后免版税（[Wikipedia](https://en.wikipedia.org/wiki/SBC_%28codec%29)）。非蓝牙用途逐项核对。 |
| WMA v1/v2 | 解码 + v1/v2 编码 | MSAudio 族专利 1996–1999 申请、20 年期全部到期（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）；微软仅有已停发的收费授权计划与 DRM 许可，与编解码专利无关。 |
| WMA Pro、WMA Lossless、WMA Voice | 解码 | 各族按 20 年期到期：Pro 2002–2003 申请、Lossless 1998–2003、Voice 核心 US 6,658,383 约 2021 到期（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）。WMA10 Pro LBR 模式（约 2005–2007 申请）未逐件核实，落地前补查。 |
| MSN Siren、Vivo v2（G.722.1 渊源） | 解码 | G.722.1 经 ITU 采纳时附免版税框架，Polycom 2008 年全面开放（[Wikipedia：G.722.1](https://en.wikipedia.org/wiki/G.722.1)）；核心专利 1995–1998 申请。 |
| RealAudio 14.4 / 28.8 | 解码 | 1994–1996 申请按 20 年期到期，RA14.4 基于 1989 年 VSELP（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| APE（Monkey's Audio） | 解码 | 无已知专利主张；参考实现 2023 年起改 [BSD](https://www.monkeysaudio.com/license.html)。 |
| zlib / DEFLATE | 解压 + 压缩 | [RFC 1950](https://www.rfc-editor.org/rfc/rfc1950.html) 和 [RFC 1951](https://www.rfc-editor.org/rfc/rfc1951.html)说明规范可采用避开专利覆盖的实现。 |
| FLAC | 解码 + 编码 | [Xiph/FLAC 开发者声明](https://xiph.org/flac/)：规范与参考实现均免专利、免版税。 |
| Vorbis | 解码 + 实验性编码 | [Xiph 免版税声明](https://www.xiph.org/vorbis/)。 |
| Speex | 解码 | BSD 参考实现，无主张记录。 |
| TTA、WavPack、Shorten、Musepack | 解码 + 编码（Shorten 与 Musepack 仅解码） | 开放实现与规范，无已知主张记录；Musepack 基于 MPEG-1 Layer II，相关专利已到期。 |
| DSD / DST（SACD 无损压缩） | 解码 | DSD（1-bit ΔΣ 调制）：[LoC FDD 000230](https://www.loc.gov/preservation/digital/formats/fdd/fdd000230.shtml) 指出调制本身无专利许可主张。DST：Philips 公开的 SACD 必要专利清单（2009-03 末版）中最晚申请日不晚于 1999-12，按 20 年期已于 2019 年底全部到期，且 Philips 现行许可目录已无 SACD 计划（[逐件核查分析](https://coseac.swiss/blog/the-codec-nobody-rewrote/)）。 |
| QOA（Quite OK Audio） | 解码 + 编码 | 规范与实现以 MIT 许可公开。 |
| QOI | 解码 + 编码 | [QOI 规范](https://qoiformat.org/)以 CC0 提供文档；无专利主张记录。 |

### 1.3 容器与字幕（规范公开、无已知专利主张）

容器结论不覆盖其中携带的编码。编码的专利状态按本文其余章节登记。

| 容器 | 仓库方向 | 公开依据 |
| --- | --- | --- |
| WAV、Wave64、AIFF/AIFF-C、Sun AU、CAF、IRCAM、SoX | 读取 + 写入 | 简单文件格式规范公开，无专利主张记录。 |
| Ogg、Matroska/WebM、IVF、NUT、FLAC 原生 | 读取 + 写入 | 各项目公开规范并声明免版税；NUT 为 FFmpeg 开放格式。 |
| MP4 / MOV / 3GP（基础 ISO BMFF） | 读取 + 写入 | 基础封装无已知专利主张；加密、专用 box 等扩展逐项核对。 |
| MXF（OP1a）、GXF、LXF | 读取 + 写入（部分方向） | SMPTE/广电规范公开；实现工具的商业授权属版权范畴。 |
| FLV、SWF、GIF、image2pipe、Y4M | 读取 + 写入 | Adobe 与社区公开规范，无专利主张记录。 |
| ASF（基础容器）、RealMedia | 读取 + 写入 | 逐件核查判容器层全地区 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）；ASF 曾有微软商业授权计划，容器专利按期已到期。所载 WMA/VC-1/AC-3 族按各自条目登记。 |
| SRT、WebVTT、mov_text、ffconcat | 解析 + 生成 | 文本格式，无专利主张记录。 |

## 2 方向不对称与跨代差异

本节分别记录解码、编码与分发的证据。跨代和不同实现按各自授权范围评估。

| 格式 | 解码 | 编码 | 说明 |
| --- | --- | --- | --- |
| AAC-LC | 核心到期证据较强，受限分发仍排除 | 核心到期证据较强，受限分发仍排除 | 历史分析指向部分核心专利到期。Via LA 当前仍将 AAC-LC 列在计划范围内。项目现有实现留在 `patented`，按实现、市场、交付形态和专利权项复核。 [AAC-LC 历史讨论](https://law.stackexchange.com/questions/96133/when-will-the-baseline-patents-for-encoding-decoding-the-aac-format-expire) · [Via LA AAC 计划](https://www.via-la.com/licensing-programs/aac/) |
| MP3 | 维持受限版现有归类 | 维持受限版现有归类 | Fraunhofer 记录其 MP3 相关专利及软件授权计划于 2017-04-23 终止。该记录描述该计划的终止时间。 [Fraunhofer 官方博客](https://www.audioblog.iis.fraunhofer.com/mp3-software-patents-licenses) |
| DTS 核心 → DTS-HD | 核心待核，扩展排除在受限版之外 | 两者目前均仅重封装 | Xperi 的公开 DTS 清单覆盖多项技术及司法辖区。本次未取得能逐项区分本仓库核心路径和 HD 扩展的权项映射。仓库目前只将内嵌核心解码为 PCM。 [Xperi DTS 专利清单](https://xperi.com/dts-patents/) |
| aptX 经典 → aptX HD | 经典维持现有归类，HD 待核 | 经典维持现有归类，HD 待核 | AOSP 的 aptX HD 编码器包声明 Apache-2.0。该许可第 3 节的专利授予限于贡献者可许可且因贡献必然涉及的权项。仓库 HD 编码器的源码声明指向 FFmpeg `aptxenc.c`，其分发授权需独立确认。 [AOSP 编码包](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/refs/heads/main/system/embdrv/encoder_for_aptxhd/Android.bp) · [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) |

## 3 有专利问题

### 3.1 有活跃许可计划

| 格式 | 解码 | 编码 | 仓库方向 | 公开依据 |
| --- | --- | --- | --- | --- |
| AVC/H.264 | 有专利问题 | 有专利问题 | 双向均已实现 | Via LA 的 2026 年 11 月清单列有中美专利记录，包括第 18 页的 CN 116320403、CN 116320404 和 US 12,341,961。项目所用 profile 和具体实现的权项覆盖需逐件确认。 [Via LA AVC 计划](https://www.via-la.com/licensing-programs/avc-h-264/) · [专利清单第 18 页](https://www.via-la.com/wp-content/uploads/2026/11/Final-November-1-2026-AVC-Attachment-1.pdf#page=18) |
| HEVC/H.265 | 有专利问题 | 有专利问题 | 双向均已实现 | 原 Via LA HEVC/VVC 计划于 2025-12-15 宣布转让，现由 Access Advance 旗下 VCL Advance 运营，与 HEVC Advance 池并存。 [转让公告](https://accessadvance.com/2025/12/15/access-advance-and-via-licensing-alliance-announce-hevc-vvc-program-acquisition/) · [VCL Advance 计划](https://accessadvance.com/licensing-programs/vcl-advance/) |
| Apple ProRes | 有许可与认证计划 | 有许可与认证计划 | 仅完整树提供标准 ProRes 解码（`patented/prores_decode/`，不含 ProRes RAW，无编码器） | Apple 对 ProRes / ProRes RAW 设有授权与认证计划，并公开提示未授权实现（点名 FFmpeg 及衍生实现）可能带来解码错误、性能下降、不兼容和不稳定。本实现按保守原则不进入受限快照。 [Apple 授权产品](https://support.apple.com/zh-cn/118584) · [Apple ProRes White Paper](https://www.apple.com/final-cut-pro/docs/Apple_ProRes.pdf) |
| VVC / H.266 | 有公开许可计划 | 有公开许可计划 | 部分容器能识别流类型，编解码均未移植 | 许可方公开方案分别覆盖 VVC 解码器与编码器。 [Access Advance VVC 许可范围](https://accessadvance.com/vvc-advance-patent-pool-what-and-whom-do-we-license/) |
| MPEG-2 Video 与 MPEG-2 Systems | 中美到期条件待确认 | 中美到期条件待确认 | Video 解码已实现，编码已移植 MPEG-2 8-bit 4:2:0 逐行 I/P 子集（`patented/mpeg12_encode/`，P 帧零运动矢量、无 B 帧）；PS/TS 支持读取和写入 | Via LA 公布池内最后一件美国专利于 2018-02-13 到期。现有实现的源码版权及其他相关权项见第 4.1 节。 [MPEG-2 Video](https://www.via-la.com/licensing-programs/mpeg-2/) · [MPEG-2 Systems](https://www.via-la.com/licensing-programs/mpeg-2-systems/) |
| HE-AAC v1/v2（SBR、PS） | 有公开许可计划 | 有公开许可计划 | 解码已实现，编码未移植 | Via LA 分别列出两个 profile。具体市场和有效期按权项逐件核对。 [Via LA AAC 计划](https://www.via-la.com/licensing-programs/aac/) |
| xHE-AAC / USAC | 有公开许可计划 | 有公开许可计划 | 编解码均未移植 | Via LA 在 AAC 计划中单列 xHE-AAC。 [Via LA AAC 计划](https://www.via-la.com/aac/) |
| AMR-WB（G.722.2） | 保守排除 | 保守排除 | 解码和重封装已实现，编码未移植 | VoiceAge 的 AMR-WB 组合公开了专利编号，按标准的表另列预计到期年，目标市场的权项与有效状态仍须核查。2025 年 OnePlus 案诉状所列六件专利针对 EVS，已从本条 AMR-WB 依据中移除。 [AMR-WB 组合](https://voiceage.com/Patent-Portfolio-Essential.html) · [按标准列示](https://voiceage.com/Patent-Portfolio.html) · [起诉状](https://ai-lab.exparte.com/documents/dct/4569357/2-25-cv-00460_txed_complaint_exparte.pdf#page=1) |
| VC-1 | 有专利问题 | 有专利问题 | 仅解封装（ASF 视频标签） | [VIA LA VC-1 计划](https://www.via-la.com/licensing-programs/vc-1/)活跃（专利清单 2026-11 更新）；逐件核查：美国专利到 2028-05-19、巴西到 2030-11-10，欧洲日本已 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| DTS-HD 扩展 | 按 DTS 的公开主张保守排除 | 按 DTS 的公开主张保守排除 | 只解码内嵌核心，可重封装已有 EXSS；扩展编解码未移植 | 权利人 DTS 技术清单提供后续逐件核查线索。 [Xperi DTS 专利清单](https://xperi.com/dts-patents/) |

### 3.2 名义免版税但有第三方池主张

权利人授予免版税许可，但存在不在该授予范围内的第三方专利池主张。

| 格式 | 解码 | 编码 | 公开依据 |
| --- | --- | --- | --- |
| AV1 | AOM 授予有条件免版税；存在第三方池主张 | 同左 | [AOMedia Patent License 1.0](https://aomedia.org/license/patent-license/) 免版税但附防御终止条款，仅约束 AOM 成员；[Sisvel AV1 池](https://www.sisvel.com/licensing-programmes/audio-and-video-coding-decoding/video-coding-platform-av1)活跃（21 家权利人、1900+ 专利、64 家被许可人，2025 年宣称覆盖约半数成品市场）；Access Advance 2026-08 起探索 AV1/AV2 池。诺基亚等非 AOM 成员持有必要专利、无公开池参与记录。仓库双向均已实现。 |
| VP9 | Google 授予有条件免版税；存在第三方池主张 | 同左 | [WebM 项目免版税承诺](https://www.webmproject.org/about/faq)仅约束 Google 与参与方；[Sisvel VP9 池](https://www.sisvel.com/licensing-programmes/audio-and-video-coding-decoding/video-coding-platform/)活跃（18 家权利人，整机 EUR 0.24/台，明确排除 Google–MPEG LA 2013 协议覆盖专利）。仓库仅解码；封装可写入已有码流。 |
| HLS / MPEG-DASH | 无权利人收费立场；存在第三方池主张 | 同左 | [Sisvel 的 HLS & DASH 池](https://www.sisvel.com/licensing-programmes/)（2021 年起，3M、Ericsson、Philips、Verimatrix 等）；MPEG-LA 的 DASH 池 2018 年设立、2023 年并入 Sisvel。加密方案与所载编码另计。仓库支持分片读取与写入。 |

## 4 待核（默认按有专利问题处理）

| 格式 | 仓库方向 | 待核范围 |
| --- | --- | --- |
| AC-3 / E-AC-3 | AC-3 解码与定点编码，E-AC-3 解码与浮点编码，支持 E-AC-3 裸流和 MPEG-TS 输出 | Dolby 2026 年 10-K 表示 DD/DD+ 部分相关专利已到期或将到期，仍有其他专利适用。按 AC-3 基础码流、E-AC-3 功能、目标市场和分发方式核对。保留 `pending_review/ac3_{decode,encode,shared}`，专用封装保留在 `pending_review/format_encode`。 [Dolby 10-K](https://www.sec.gov/Archives/edgar/data/1308547/000130854726000017/dlb-20260925.htm) |
| Opus | 解码与编码 | Opus 项目公布有条件免版税授予。Vectis 的计划公告面向硬件，载明其公开目标范围不针对开源软件等。Via 另于 2026-09-10 宣布拟在云端媒体处理计划涵盖 Opus，公告所述场景是服务端。独立 npm 软件、含硬件产品和云服务分别核对，现有编解码留在 `pending_review/opus_{decode,encode,shared}`。 [Opus 项目许可](https://opus-codec.org/license/) · [Vectis 公告](https://www.vectis.com/media/vectis-ip-announces-call-for-patents-essential-to-the-opus-codec) · [Via 公告](https://www.via-la.com/via-licensing-alliance-formally-launches-first-patent-pool-in-the-datacenter-space-with-signed-licensors-in-its-dram-memory-program-announces-plans-for-another/) |
| DTS 核心 | 解码、重封装已实现，编码未移植 | Xperi 列有 DTS 技术可能适用的专利，目前缺少针对 DCA 核心、具体权项状态与目标市场的映射。过往到期日期说法留作检索线索。 [Xperi 清单](https://xperi.com/dts-patents/) |
| AMR-NB | 解码与重封装已实现，编码未移植 | VoiceAge 的 AMR-NB 独立页面仍列有 IPR 授权联系人，本次未找到按市场列出的在效权项清单。AMR-WB 和 EVS 的资料分别处理。 [VoiceAge AMR-NB](https://voiceage.com/AMR-NB.AMR.html) |
| Nellymoser | 解码与编码已实现 | 目前可核实的是历史商业许可讨论，尚缺权利人的现行专利清单、有效期或覆盖项目实现的授权声明。 [FFmpeg 历史邮件](https://ffmpeg.org/pipermail/ffmpeg-user/2012-June/006861.html) |
| aptX HD | 解码与编码已实现 | AOSP 公开编码器包的 Apache-2.0 声明已核对。项目的 FFmpeg 来源实现及解码方向仍分别核对，继续保留在待核目录。 [AOSP 编码包](https://android.googlesource.com/platform/packages/modules/Bluetooth/+/refs/heads/main/system/embdrv/encoder_for_aptxhd/Android.bp) · [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) · [仓库编码器来源](../pending_review/audio_encode/aptx_hd_encode.mbt) |
| Cook、SIPR | 仅解码 | 美国国会图书馆将 Cook 和 ACELP-NET/SIPR 记录为不同的 RealAudio 编码。RealNetworks 历史文档载有 ACELP-NET 授权声明。本次未找到可确认两者现行权项状态的资料，分别保留待核。 [LoC RealAudio](https://www.loc.gov/preservation/digital/formats/fdd/fdd000055.shtml) · [RealNetworks 历史文档](https://homepages.cwi.nl/~dcab/TPG/G2/prodguideg2b1.pdf#page=2) |
| TAK | 仅解码 | 社区资料记录作者的闭源 freeware 与 FFmpeg 解码器。仍缺专利授予或有效期的权威依据。 [Hydrogenaudio TAK](https://wiki.hydrogenaudio.org/index.php?title=TAK) |
| 游戏与主机私有格式 | 解码为主，个别双向 | FMOD 文档将 FSB 描述为承载编码样本的专有容器。FSB、ADX、VAG、THP 等按容器与内部编码逐项核对。当前资料未覆盖该组逐格式的专利权项。 [FMOD FSB 术语](https://fmod.com/docs/2.04/api/glossary.html) |
| Audible AA / AAX | 解复用；部分读取路径处理受保护内容 | 继续待核。分别登记容器、所载编码、服务许可和目标市场的技术保护措施规则。 [Audible 使用许可](https://www.audible.com/legal/license-agreement) · [美国版权局 §1201 周期审查](https://www.copyright.gov/1201/2024/) |

以上为待核项目。中美复核结论见第 4.1 节，技术缺口见 [专利相关功能交接](handoff/AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md)。

### 4.1 中美到期条件复核（2026-12-14）

本轮按美国和中国大陆复核。目录迁移以相关专利权项与所迁源码的版权均已到期为条件。源码来源、版权期限、开源许可和专利权项分别核验。以 MPEG-1/2 为例，Via LA 公布其池内最后一件美国专利于 2018-02-13 到期，并称池内现行专利位于马来西亚。仓库 MPEG-1/2 解码与表移植保留上游版权和 LGPL 声明，本轮未取得所迁源码在中美两地版权均已到期的依据。 [MPEG-2 Video](https://www.via-la.com/licensing-programs/mpeg-2/) · [MPEG-2 Systems](https://www.via-la.com/licensing-programs/mpeg-2-systems/) · [MPEG-1/2 解码源码](../patented/mpeg12_decode/mpeg12_dec.mbt) · [美国版权局](https://copyright.gov/help/faq/faq-duration.html) · [中国《计算机软件保护条例》第十四条](https://tfs.mofcom.gov.cn/fgsjk/flfg/zscq/zzq/art/2024/art_d071637de09e4ca88b627f924a7280c3.html)

AAC、AVC、AV1、VP9 和 HLS/DASH 继续按公开许可计划及权利人主张登记。AMR、DTS、AC-3/E-AC-3 和 Opus 的资料仍需按实际实现、方向、适用权项和分发形态逐件落到两地法域。其余待核项目沿用本节各项记录。本轮未确认任何候选满足双到期条件，源码位置及快照白名单保持现有归类。 [Via LA AAC](https://www.via-la.com/licensing-programs/aac/) · [Via LA AVC](https://www.via-la.com/licensing-programs/avc-h-264/) · [Sisvel 计划](https://www.sisvel.com/licensing-programmes/) · [VoiceAge 专利组合](https://voiceage.com/Patent-Portfolio.html) · [Xperi DTS](https://xperi.com/dts-patents/) · [Dolby 10-K](https://www.sec.gov/Archives/edgar/data/1308547/000130854726000017/dlb-20260925.htm) · [Opus 许可](https://opus-codec.org/license/) · [USPTO 专利期限](https://www.uspto.gov/patents/laws/patent-term-calculator.html) · [中国《专利法》第四十二条](https://english.cnipa.gov.cn/art/2022/10/13/art_3068_179273.html)

技术复核以 `e840a56` 为基线。受限源码清单与 Git 一致，独立快照构建的 CLI、解码和编码产物分别匹配原白名单。快照中 112 个 Wasm 测试和 3 个 WasmGC 浏览器测试均通过。补齐 `anequalizer`、`anlmdn` 及相关 CLI 文件的上游署名，并补录数学实现的第三方声明后，102 个登记文件的声明检查通过。 [受限快照 CI](../.github/workflows/moonbit.yml) · [移植声明检查](../scripts/check_port_notices.py)

整仓 Wasm 类型检查通过。除单独运行的 `libavcodec`、受限浏览器和已下线的 `ffref` 外，155 个包共运行 3,256 个 Wasm 测试，全部通过。`libavcodec` 的 544 个 Wasm 黑盒用例分 10 组运行，逐一确认结果，无遗漏和失败。另有 54 个 WasmGC 白盒用例与 3 个受限浏览器用例通过。

MPEG-1/2 裸流和 PS/TS 的 20 个向量测试通过，重新运行 FFmpeg 9.0.3 后，8 个样本的 181 帧哈希与基线相符。音频滤镜初次对拍发现的 `acrossover` 差异来自分频后的 s16 WAV 转换。修正后，48 kHz 输入、24/30 kHz 分频、20 阶和常规 10 阶配置均与 FFmpeg 的各频带 WAV `fmt ` 和 `data` 块一致。重测覆盖自动和双精度，以及 31 帧单声道和双声道的尾部转换。 [MPEG-1/2 向量生成说明](../scripts/mpeg12/README.md)

独立快照 CLI 的 WAV 解码、WAV 编码和 QOI 编码均通过样本对拍，完整 CLI 的 FLAC 解码也通过。PNG 解码用带 PNG 支持的 FFmpeg 9.0.2 对拍，其余四项用 FFmpeg 9.0.3。比较的是解码后的 PCM 或 RGB 字节。

另重跑覆盖 `afade`、`stereotools`、`asoftclip`、分频滤波和动态处理等的 24 组命令行配置。所有 WAV `fmt ` 和 `data` 块均与 FFmpeg 9.0.3 一致。

用 FFmpeg 9.0.3 的 `libavutil` 重新编译参考探针，抽查三组复数 FFT 和两组 RDFT，输出字全部与现有参考向量相同。近期 glibc 和 CORE-MATH 的数学实现及表也已复核来源，补录许可证与上游署名。 [第三方数学函数声明](../LICENSE.md#gnu-c-library-and-core-math-notices--第三方数学函数声明)

另用 FFmpeg 9.0.3 生成 48 kHz 双声道 AAC-LC、AC-3、E-AC-3 和 Ogg/Opus 各一条码流，再用双方 CLI 解码。按交错的 s16 样本统计，四组样本数均一致，分别有 8/22528、12/21504、14/21504、10/19200 个样本相差 1，最大绝对差均为 1。

编码方向用完整 CLI 从同一 48 kHz 双声道 WAV 分别生成 ADTS/AAC-LC、AC-3、E-AC-3、Ogg/Opus 和 ASF/WMA v1。FFmpeg 9.0.3 均可在 `-xerror` 下解码到文件结尾。

与 FFmpeg n9.0.3 的注册表对照，AMR-NB/WB 编码仍是已知缺口；MPEG-2 Video 编码已覆盖 8-bit 4:2:0 逐行 I/P 帧（P 帧为零运动矢量、跳宏块、帧内刷新），B 帧、运动估计与其余像素格式仍待补。音频滤镜中除 7 个外部库/模型滤镜（`asr`、`bs2b`、`ladspa`、`lv2`、`rubberband`、`sofalizer`、`whisper`）及框架/多输入输出/时间元数据类外，信号处理滤镜均已接入本仓库的音频滤镜入口；视频滤镜已支持 crop/hflip/vflip/transpose 及 `negate`、`limiter`、`lumakey`、`hue`、`vignette`、`colorbalance`、`colorchannelmixer`、`colorkey`、`drawbox`、`drawgrid`、`edgedetect`、`unsharp`、`swapuv`、`colorlevels`、`chromakey`、`convolution`、`pad`、`rotate`、`median`、`fade`、`gblur`、`lut`/`lutrgb`/`lutyuv`、`curves`、`colorcontrast`、`vibrance`、`colorize`、`huesaturation`、`colortemperature`、`selectivecolor`、`colorcorrect`、`gradfun`、`deband`、`chromashift`、`rgbashift`、`monochrome`、`pixelize`、`exposure`、`geq`、`avgblur`、`cas`、`dblur`、`scroll`、`removegrain`、`noise`、`bilateral`、`fillborders`、`lenscorrection`、`swaprect`、`shuffleplanes`、`guided`、`despill`、`yaepblur`、`hsvkey`、`hsvhold`、`chromanr`、`grayworld`、`il`、`shear`、`maskfun`、`epx`、`backgroundkey`、`lagfun`、`erosion`、`dilation`、`deflate`、`inflate`、`shufflepixels`、`floodfill`、`deblock`、`tonemap`、`normalize`、`nlmeans`、`xbr`、`premultiply`、`unpremultiply`、`premultiply_dynamic`、`prewitt`、`sobel`、`roberts`、`kirsch`、`scharr`、`hqx`、`field`、`tmix`、`greyedge`、`copy`、`null`、`dctdnoiz`、`pseudocolor`、`fftfilt` 滤镜（共 96 个视频滤镜）。其中 `pad`/`rotate` 移植自 LGPL-2.1-or-later 的 `vf_pad.c`/`vf_rotate.c`/`drawutils.c`/`colorspace.c`，`median`/`fade` 移植自同许可的 `vf_median.c`/`median_template.c`/`vf_fade.c`，`gblur` 移植自 BSD 风格许可的 `vf_gblur.c`/`gblur.h`/`vf_gblur_init.h`（保留上游 BSD 声明），`lut`/`lutrgb`/`lutyuv` 移植自 LGPL-2.1-or-later 的 `vf_lut.c`，`curves`、`colorcontrast`、`vibrance`、`colorize` 移植自同许可的 `vf_curves.c`/`vf_colorcontrast.c`/`vf_vibrance.c`/`vf_colorize.c`，`huesaturation`、`colortemperature`、`selectivecolor` 移植自同许可的 `vf_huesaturation.c`/`vf_colortemperature.c`/`vf_selectivecolor.c`，`colorcorrect`、`gradfun` 移植自同许可的 `vf_colorcorrect.c`/`vf_gradfun.c`/`gradfun.h`，`chromashift`/`rgbashift` 移植自 LGPL-2.1-or-later 的 `vf_chromashift.c`，`monochrome` 移植自同许可的 `vf_monochrome.c`，`deband` 移植自 MIT 许可的 `vf_deband.c`（保留 MIT 权限与免责声明），`pixelize`、`exposure`、`geq` 移植自同许可的 `vf_pixelize.c`/`vf_exposure.c`/`vf_geq.c`，`avgblur` 移植自 MIT 许可的 `vf_avgblur.c`（保留 MIT 权限与免责声明），`cas`、`dblur` 移植自同许可的 `vf_cas.c`/`vf_dblur.c`，`scroll`、`removegrain`、`noise` 移植自 LGPL-2.1-or-later 的 `vf_scroll.c`/`vf_removegrain.c`/`vf_noise.c`/`vf_noise.h`，`bilateral` 移植自 MIT 许可的 `vf_bilateral.c`（保留 MIT 权限与免责声明），`fillborders`、`lenscorrection` 移植自同许可的 `vf_fillborders.c`/`vf_lenscorrection.c`，`swaprect`、`shuffleplanes`、`guided` 移植自同许可的 `vf_swaprect.c`/`vf_shuffleplanes.c`/`vf_guided.c`，`despill`、`yaepblur`、`hsvkey`/`hsvhold` 移植自同许可的 `vf_despill.c`/`vf_yaepblur.c`/`vf_hsvkey.c`，`chromanr`、`grayworld`、`il` 移植自 LGPL-2.1-or-later 的 `vf_chromanr.c`/`vf_grayworld.c`/`vf_il.c`，`shear`、`maskfun`、`epx` 移植自同许可的 `vf_shear.c`/`vf_maskfun.c`/`vf_epx.c`，`backgroundkey`、`lagfun`、`erosion`/`dilation`/`deflate`/`inflate` 移植自同许可的 `vf_backgroundkey.c`/`vf_lagfun.c`/`vf_neighbor.c`，`shufflepixels`、`floodfill`、`deblock` 移植自同许可的 `vf_shufflepixels.c`/`vf_floodfill.c`/`vf_deblock.c`，`tonemap`、`normalize`、`nlmeans` 移植自同许可的 `vf_tonemap.c`/`vf_normalize.c`/`vf_nlmeans.c`/`vf_nlmeans_init.h`，`xbr`、`premultiply`/`unpremultiply`/`premultiply_dynamic` 移植自同许可的 `vf_xbr.c`/`vf_premultiply.c`，`prewitt`/`sobel`/`roberts`/`kirsch`/`scharr` 移植自同许可的 `vf_convolution.c`/`convolution.h`，`hqx` 移植自 ISC 许可的 `vf_hqx.c`（保留上游 ISC 声明），`field`、`tmix` 移植自同许可 LGPL-2.1-or-later 的 `vf_field.c`/`vf_mix.c`，`greyedge` 移植自同许可的 `vf_colorconstancy.c`，`copy`/`null` 移植自同许可的 `vf_copy.c`/`vf_null.c`，`dctdnoiz` 移植自同许可的 `vf_dctdnoiz.c`，`pseudocolor` 移植自同许可的 `vf_pseudocolor.c`，`fftfilt` 移植自同许可的 `vf_fftfilt.c`。现有浮点 FFT/RDFT 是音频滤镜的基础组件。 [编解码器注册表](https://github.com/FFmpeg/FFmpeg/blob/n9.0.3/libavcodec/allcodecs.c) · [滤镜注册表](https://github.com/FFmpeg/FFmpeg/blob/n9.0.3/libavfilter/allfilters.c) · [本仓库滤镜入口](../cmd/decode-audio/audio_sample_edits.mbt)

## 5 物理目录分类映射（专利归类 × 解码 / 编码）

本节记录第 1–4 章所列功能的当前包位置。编解码器按
「**无专利（`restricted/`）/ 待核（`pending_review/`）/ 有专利（`patented/` + `libavcodec/`）**」
三级隔离，每级内部均按「**`shared/`（公共件）/ `*_decode/`（仅解码）/ `*_encode/`（仅编码）**」
物理分包，且**编码包与解码包严格互不依赖**。`libavcodec/` 通过
`still_image_exports.mbt`、`pending_exports.mbt`、`patented_exports.mbt`
保持既有外部 API 零破坏兼容。

### 5.1 受限源码快照 `restricted/`

| 物理目录 | 方向 | 覆盖格式与组件 |
| --- | --- | --- |
| `restricted/shared/` | 双向公共件 | 框架类型、CRC/MD5/Base64/Bessel、BitReader/BitWriter/TtaBits/VlcBook、DEFLATE、IDCT/DCT、JPEG/GIF 公共件、MP1-3/Vorbis/ADPCM/G.711/G.722/G.726/GSM/ALAC/QOA/TTA/WavPack/DFPWM/SBC/WMA/经典 aptX 核心件与表、FLAC 帧头样本数、AVLFG、KBD 窗及 `gsm.COPYRIGHT` |
| `restricted/image_decode/` | 仅解码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、JPEG/MJPEG、JPEG-LS、JPEG 2000 Part 1、DDS 及 zlib 解压 |
| `restricted/image_encode/` | 仅编码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、MJPEG（baseline）及 zlib 压缩（**零依赖 `image_decode`**） |
| `restricted/audio_decode/` | 仅解码 | FLAC、PCM 家族（DVD/Blu-ray LPCM/S302M/DAUD/planar s16be & s16le）、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726/G.723.1、GSM 06.10（含 WAV49）、Speex、MACE、通用 ADPCM & DPCM、ALAC、WavPack、TTA、Shorten、Musepack SV7/SV8、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM、WMA v1/v2/Pro/Lossless/Voice、MSN Siren、SBC/mSBC、**经典 aptX 解码**、RealAudio 14.4/28.8、ATRAC1、ATRAC3、ATRAC3AL 基础层 |
| `restricted/video_decode/h261`、`h263` | 仅解码 | H.261（QCIF/CIF，loop filter）；H.263 / H.263+ 常用模式与 FLV1（Sorenson Spark）8-bit 4:2:0（半像素 MC、UMV、modified quant、loop filter）；输出 yuv420p |
| `restricted/video_encode/h261/` | 仅编码 | H.261 QCIF/CIF 8-bit 4:2:0 I/P 编码：picture/GOB 头、MBA/MTYPE、8-bit intra DC、run-level AC VLC 与 escape；P 帧使用零运动矢量，残差宏块（CBP）或零残差运动补偿宏块，基于共享 IDCT 维护重构参考帧；GQUANT 1..=31，GOP 1..=1024，无运动估计、B 帧与环路滤波控制。 |
| `restricted/video_decode/legacy` | 仅解码 | Cinepak、QTRLE、RPZA、SMC、MSRLE、MSVideo1、TSCC/Camtasia、8BPS 旧式 QuickTime/AVI 解码器；输出统一转 packed RGB24（调色板与位深由构造参数指定；facade 从 MOV `ctab`/depth、AVI BITMAPINFOHEADER 与 Matroska VfW depth 传入，缺失时调色板默认灰度、位深取默认值） |
| `restricted/video_decode/mpeg4` | 仅解码 | MPEG-4 Part 2 Visual SP/ASP 常用子集：VOL/VOP 头、视频包重同步、I/P/B 帧、MPEG 与 H.263 量化、帧内 DC/AC 预测、16x16/8x8 半像素 MC、B 帧 direct 模式；输出 yuv420p |
| `restricted/video_decode/dv` | 仅解码 | DV/DVCPRO（DV25/DV50/DV100）全部 9 个 profile，8-bit yuv411p/yuv420p/yuv422p；含 2x4x8 IDCT 与 DV 位流池 |
| `restricted/video_decode/theora` | 仅解码 | Theora（8-bit 4:2:0/4:2:2/4:4:4）与 On2 VP3（版本 0/1，4:2:0）：识别/Setup 头、Huffman/量化/环路滤波表、Hilbert 块映射、DC 预测、半像素 MC；拒绝 VP4 与 10-bit Theora |
| `restricted/video_decode/wmv` | 仅解码 | MSMPEG4 v1/v2/v3、WMV7（WMV1）与 WMV8（WMV2）：8-bit 4:2:0 I/P，DC/AC 预测，半像素与 WMV2 mspel MC，WMV2 8x4/4x8 ABT 与可选 h263 环路滤波；含 WMV2 IntraX8（j_type）I 帧子解码器 |
| `restricted/video_decode/realvideo` | 仅解码 | RealVideo 1.0–4.0：RV10/RV20 的 8-bit 4:2:0 I/P/B、RV10 DC 差分 VLC、RV20 AIC/modified quant/H.263 环路滤波/B direct 与双向/RPR；RV30/RV40 的 rv34 帧内预测与 AIC 模式、I/P/B 分区与加权预测、RV30 三分像素 / RV40 四分之一像素 MC、RV30 weak / RV40 adaptive 环路滤波、RPR；拒绝 RV10 OBMC、4MV、PB 帧 |
| `restricted/video_decode/ffv1` | 仅视频解码 | FFV1 版本 0/1/2/3/4，整数 YUV/RGB、v4 浮点重映射和 RGGB Bayer，逐切片 CRC 与损伤区域复制。 |
| `restricted/video_decode/utvideo` | 仅视频解码 | Ut Video 解码器（FFmpeg 9.0.3 `utvideodec.c`/`utvideodsp.c`/`lossless_videodsp.c` 移植，LGPL-2.1-or-later）：经典 8-bit（`ULY*`/`ULH*`/`ULRG`/`ULRA`）、Pro 10-bit（`UQ*`）、打包 8-bit（`UM*`），none/left/gradient/median 预测、逐行/隔行恢复与 RGB 平面去相关；输出 yuv420p/yuv422p/yuv444p/gbrp/gbrap 及 10-bit 对应格式。 |
| `restricted/video_decode/huffyuv` | 仅视频解码 | HuffYUV/FFVH 解码器（FFmpeg 9.0.3 `huffyuvdec.c`/`huffyuv.c`/`huffyuvdsp.c`/`lossless_videodsp.c` 移植，LGPL-2.1-or-later）：v0–v3 经典 12/16/24/32 bpp、8–16 bit 平面 YUV/Gray/RGB/Alpha（`yuv420p`/`yuv422p`/`yuv444p`/`yuv411p`/`yuv440p`/`yuv410p`、`gray`/`gray16le`、`gbrp*`/`gbrap`、`yuva*`、`bgr0`/`bgra` 等），LEFT/PLANE/MEDIAN 预测、逐行/隔行恢复与 context 动态 Huffman 表。 |
| `restricted/video_decode/flashsv` | 仅视频解码 | Flash Screen Video v1/v2 解码器（FFmpeg 9.0.3 `flashsv.c` 移植，LGPL-2.1-or-later），输出 `bgr24`：v1 块 zlib，v2 块差分、默认 128 色调色板/15-bit hybrid、keyframe 块历史字典 `zlibprime_prev`；拒绝 `zlibprime_curr`、自定义调色板与 iframe 标志；由完整树接入 FLV 播放。 |
| `restricted/audio_encode/` | 仅编码 | FLAC、PCM 家族（S302M/Blu-ray LPCM/DAUD）、MP2/MP3、Vorbis、G.711/G.722/G.726、GSM 06.10、通用 ADPCM/RoQ DPCM、ALAC、WavPack、TTA、QOA、DFPWM、WMA v1/v2、SBC/mSBC、**经典 aptX 编码**（**零依赖 `audio_decode`**） |
| `restricted/video_encode/ffv1/` | 仅编码 | FFV1 版本 1/3/4，整数 YUV/RGB、v4 浮点重映射和 RGGB Bayer、两遍范围编码与逐切片 CRC。 |
| `restricted/wav_decode/`、`wav_encode/` | 读 / 写分离 | RIFF/WAVE 整数 PCM（8/16/24/32 位） |
| `restricted/format_shared/` | 双向容器公共件 | 字节序读写、ProbeData、UTF-8、RawAudioFrame/Track（ID3v2/MP3 帧扫）、ID3v2/Vorbis/FLAC/WAV/BEXT 标签、RIFF/MOV 标签表、Wave64/IRCAM/SPHERE/DFPWM/WVE 公共字段、IEC 61937 burst 描述与 MPEG 类型判定、Y4M/字幕结构 |
| `restricted/format_decode/` | 仅解复用 / 读取 | AIFF、AU、FLAC、Wave64 PCM/G.711 读取、chunk 遍历与标签、IRCAM、SoX、NIST SPHERE、DFPWM 裸流、WVE、DSD（DSF/DFF/WSD）、Ogg（Vorbis/Speex）、G.723.1、MLP/Shorten、PCM 容器、WavPack、xWMA、APE、APC、AEA（ATRAC1）、通用 IVF、LXF、SWF、image2、Y4M 读取、SRT/WebVTT 解析（**零依赖 `format_encode`**） |
| `restricted/format_encode/` | 仅复用 / 写入 | ISO BMFF/MP4 通用 box 核、EBML/WebM 通用核、通用 IVF、SWF、WAV、Wave64、AIFF/AIFF-C、IRCAM/SoX/NIST SPHERE 完整 PCM 文件写入、DFPWM RIFF、WVE、Ogg/FLAC、Matroska 索引/静帧/字幕、MXF 标签与 OP1a 封装核（DV/MPEG-2 流复制 + PCM 的格式标签与包拆分在 `restricted/media`）、MP4 faststart/静帧/字幕、Y4M 写入、SRT/WebVTT 生成（**零依赖 `format_decode`**） |
| `restricted/*_v128/`、`wmavoice_tx_simd/` | 分方向 SIMD DSP | 解码侧：`alacdsp`、`float_dsp`、`lossless_audiodsp`、`mlpdsp`、`vorbisdsp`、`wmavoice_tx_simd`、`tx_float`（浮点 FFT 与逆 MDCT）；编码侧：`sbcdsp`；双向：`g722_dsp`、`lossless_dsp`、`mpegaudiodsp`、`ttadsp` |
| `restricted/cli/`、`cmd/restricted/` | 受限入口 | 独立 CLI 入口与快照白名单（`source-files.txt`、`compiled-packages.txt`、`decode-packages.txt`、`encode-packages.txt`） |

### 5.2 待核目录：`pending_review/`（排除在受限快照外）

| 物理目录 | 方向 | 覆盖格式 | 备注 |
| --- | --- | --- | --- |
| `pending_review/ac3_{decode,encode,shared}`、`pending_review/opus_{decode,encode,shared}` | 编解码分包 | AC-3 / E-AC-3 和 Opus | 专用 SIMD 一并移入待核目录。Opus 包头、声道映射与帧时长解析位于 `opus_shared` |
| `pending_review/shared/` | 双向公共件 | aptX HD 表与核心、Nellymoser 公共表、CRI ADX 系数 | 仅放双向共用数据结构与纯数学 |
| `pending_review/audio_decode/` | 仅解码 | DTS 核心（DCA）、AMR-NB、**aptX HD 解码**、Nellymoser 解码、Cook、SIPR、TAK、游戏私有 ADPCM/ADX（PSX/THP/AFC/RSD/ADX、RADP、SMJPEG APCM、PP-BNK、GDV DPCM、ISS、ALP、APM/KVAG、MTF、Argonaut） | aptX HD 解码的权项与授权范围仍待核 |
| `pending_review/audio_encode/` | 仅编码 | **aptX HD 编码**、Nellymoser、CRI ADX、ALP、APM/KVAG 和 Argonaut 编码（**零依赖 `audio_decode`**） | 项目 aptX HD 编码源自 FFmpeg，AOSP 编码器的授权范围见第 2 节 |
| `pending_review/format_decode/` | 仅解复用 / 读取 | **Audible AA / AAX**（含 TEA 加密/DRM 审查）、DTS 核心解复用、TAK 解复用、Ogg/Opus、MP4 `dOps` 和 DVB Opus 索引、DTS-CD 探测、SWF/Nellymoser 提取、CAF 的 AC-3 与 Opus 包校验、RealMedia/SIPR 去交织、aptX HD 裸流索引、游戏/主机私有容器（AIX、BRSTM、DCSTR/MUSX/CVG、FSB、GENH、MSF/VAG、PSX、RSD、SCD、Funcom ISS、ALP 等）、(E-)AC-3 裸流开包与 IEC 61937 的 AC-3/E-AC-3/DTS 核心突发校验 | 纯读取，不进受限快照 |
| `pending_review/format_encode/` | 仅复用 / 写入 | (E-)AC-3 的 MP4 `ac-3`/`dac3` 与 `ec-3`/`dec3` sample entry、AC-3/E-AC-3/Opus 的 fMP4 初始化段、Opus 的 Ogg、MP4、CAF、WebM/Matroska 封装，RealMedia `dnet`、FLV/Nellymoser、DVB Opus、ALP、APM/KVAG 与 Argonaut ASF 封装、IEC 61937 的 AC-3/E-AC-3/DTS 核心突发类型选择与帧组合、游戏私有容器写入（CRI ADX 头与结束块、Nintendo AST `STRM`/`BLCK`、Loki SMJPEG `sndD`、Argonaut CVG 头与校验和） | AC-3/E-AC-3 帧头来自 `ac3_shared`，CAF OpusHead 生成在 `opus_shared`，IEC 61937 帧索引由门面传入，SMJPEG 文件签名在 `pending_review/shared`。独立写入包无需读包或解码器；`DecodedAudio::to_*` 导出方法仍由门面持有，内部调用本包实现。通用 MP4 box 核与 fMP4 初始化段骨架复用 `restricted/format_encode` 与 `patented/format_encode`。 |
| `pending_review/dcadsp_v128/`、`takdsp_v128/` | 仅解码 SIMD DSP | DTS / TAK SIMD 核 | 跟随 `pending_review/audio_decode` |

### 5.3 有专利问题或待确认迁移条件：`patented/`

| 物理目录 | 方向 | 覆盖格式 | 专利池 / 区域说明 |
| --- | --- | --- | --- |
| `patented/shared/` | 音频双向公共件 | AAC 码表、MPEG-4 Audio Config、AAC-LC ASC/PCE 声道配置、ADTS 头、窗口/PNS 常量 | ASC/PCE 供解码与封装共用 |
| `patented/audio_decode/` | 仅解码 | **AMR-WB 解码**、**AAC-LC + HE-AAC v1/v2（SBR/PS）解码** | AMR-WB 维持保守归类；AAC-LC 和 HE-AAC 仍列于 Via LA 计划。证据见第 2、3 节。 |
| `patented/audio_encode/` | 仅编码 | **AAC-LC 编码**（**零依赖 `audio_decode`**） | VIA LA 计划页仍名义列入 LC，与解码物理分离 |
| `patented/video_decode/` | 仅解码 | **VP9 解码**（无编码器） | Sisvel 第三方 VP9 专利池活跃 |
| `patented/mpeg12_decode/` | 仅解码 | **MPEG-1 / MPEG-2 视频解码** | MPEG-1 与 MPEG-2 共用现有包，迁移条件见第 4.1 节。 |
| `patented/mpeg12_encode/` | 编码 | **MPEG-2 视频 I/P 帧编码**（8-bit 4:2:0、逐行、默认矩阵、MPEG-1 帧内 VLC；P 帧零运动矢量、跳宏块、帧内刷新） | 仅完整树提供，不含 B 帧、运动估计、隔行与自定义量化矩阵。 |
| `patented/prores_decode/` | 仅解码 | **Apple ProRes 标准码流解码**（Proxy/LT/Standard/HQ/4444/4444 XQ；10/12-bit 4:2:2/4:4:4、8/16-bit alpha、逐行/隔行；不含 ProRes RAW） | Apple 活跃授权/认证计划；默认不进入受限快照，仅在完整树接入 MOV 播放。 |
| `patented/video_shared/` | 视频双向公共件 | CABAC、H.264/HEVC NAL 解析与 VUI、**H.264 SPS/PPS 与 HEVC VPS/SPS/PPS 参数集解析及 avcC/hvcC extradata 入口**、ITU-T T.35、H264Rbsp、码控 QP 步长 | H.264 / HEVC / AV1 共用；容器读取包可直接依赖而不拉入编解码器 |
| `patented/h264/`、`hevc/`、`av1/` | 双向闭环视频 | **H.264/AVC**（含 `video_encoder`）、**HEVC/H.265**、**AV1** | 活跃池（VIA LA/Access Advance）或第三方池（Sisvel）覆盖双向，且编码器内部闭环复用重构核 |
| `patented/format_shared/` | 容器双向公共件 | HLS ByteRange / AES-128 / IV 公共件 | 供流媒体读/写共用 |
| `patented/format_decode/` | 仅解复用 / 读取 | **HLS**、**MPEG-DASH**（MPD/XML/分片）、**DTS-HD**、**MPEG-PS/VOB 与 MPEG-TS**、**AAC ADTS 与 LOAS/LATM**、FLV 的 H.264/HEVC/AV1/VP9 与 FlashSV v1/v2 视频标签、H.264/HEVC 裸流探测、H.264/HEVC 容器参数桥接（首个 SPS 的 profile/尺寸/帧率/SAR）、CENC 读取侧样本解密（`cenc`/`cbc1`/`cens`/`cbcs`） | MPEG-PS 与 TS 归入项目的 MPEG-2 Systems 保守分发范围。FLV 视频标签随所载编码归类 |
| `patented/format_encode/` | 仅复用 / 写入 | **HLS**、**MPEG-DASH**、**MPEG-PS/VOB 与 MPEG-TS**、**AAC ADTS、LOAS/LATM 与 CAF**、AAC 专用 MP4 sample entry、**H.264/HEVC/AV1/VP9 MP4/MKV/WebM 专属复用**、H.264/HEVC/AAC 专用 FLV、Matroska A/V 组合轨的默认 AAC CodecPrivate（**零依赖 `format_decode`**） | 与 `format_decode` 互不依赖 |
| `patented/*_v128/`、`av1_mc_core/` | SIMD / 核心子包 | AAC/HE-AAC、VP9、AV1、HEVC、H.264 的 21 个 SIMD/核心子包 | 分别跟随各自编解码包 |
| `libavcodec/`（根包） | 纯兼容门面 | 仅保留 `still_image/`、`pending_exports.mbt`、`patented_exports.mbt`、`aptx.mbt` 分发与黑盒回归测试（及已下线的 `x264/` 桩） | 无未归类编解码本体 |

H.264、HEVC、AV1、VP9、AAC 以及 H.264/HEVC 音视频组合的 fMP4 初始化段位于 `patented/format_encode`，包括初始化段的 CENC sample entry 和 `pssh`。AAC 的 FLV 标签解析与写入分别位于 `patented/format_decode` 和 `patented/format_encode`。通用 FLV 音频标签写入位于 `restricted/format_encode`，供 ADPCM、FLAC 等音频写入共用。

AAC 的 IEC 61937（S/PDIF）突发包按读写方向放在 `patented/format_decode` 和 `patented/format_encode`，AAC 专用包头规则位于 `patented/format_shared`。AAC 的 Matroska 单音轨写入位于 `patented/format_encode`，与 FLAC、ALAC 等共用的 Matroska 音频序列化位于 `restricted/format_encode`。AC-3/E-AC-3/DTS 核心的 IEC 61937 突发校验、类型选择与帧组合同样按读写方向拆分，落在 `pending_review/format_decode` 和 `pending_review/format_encode`；共用的前导码、载体字序与外层分发仍由完整构建门面负责。

DTS-HD 的 IEC 61937 Type IV 读取、写入和共用包头规则分别位于 `patented/format_decode`、`patented/format_encode` 和 `patented/format_shared`。DTS 核心仍按待核归类，共用帧边界规则位于 `pending_review/shared`。写入包通过完整构建门面取得核心帧信息，可独立于核心解码包编译。

MP4 转 MPEG-TS 的 H.264/HEVC Annex B 重打包、音频流类型选择和 AAC ADTS 配置位于 `patented/format_encode`。HLS 的 MPEG-TS 分片在同一包中复用 Annex B 参数集转换。完整构建门面负责读取 MP4 轨道、提取样本与调度时间戳。

HLS VOD 的资源命名、AES-128 加密、初始化段打包和 M3U8 组装位于 `patented/format_encode`。完整构建门面负责从 MP4 选择样本并生成 TS 或 fMP4 分片，再交给 HLS 写入包。

DASH VOD 的分片索引 `sidx`、资源命名、时间线统计和 MPD 组装位于 `patented/format_encode`。普通及 CENC fMP4 媒体分片也在写入包生成，共用 `styp`、`moof` 和 `mdat` 序列化代码。CENC 按样本执行 AES-CTR 加密并写入 `senc`、`saiz` 和 `saio`。CENC 的 `tenc`、样本 IV、子样本表和 `saiz`/`saio` 辅助参数解析及样本处理位于 `patented/format_decode`。MOV 门面负责 atom 遍历、轨道绑定和偏移定位。完整构建门面负责读取 MP4、切分轨道样本与传递时间戳。

MP4/MOV 的 AAC AudioSpecificConfig 和 PCE 解析、以及 CAF 的 AAC cookie 提取位于 `patented/format_decode`。通用 MP4 描述符遍历和 CAF 数据块读取由完整构建门面负责。

通用 RealMedia 写入器接收已解析的 FourCC、样本长度和包转换函数。AC-3 `dnet` 的收发字节序转换放在 `pending_review/ac3_shared`，格式和默认帧长选择位于 `pending_review/format_encode`。受限源码保留通用写入器。

AAC 的 ADTS 分包和 MP4 音轨写入分别位于 `patented/format_decode`、`patented/format_encode`。未压缩 PCM 转 AAC、AC-3、Opus 的分帧与编码调度随编码器归包。AAC 所用的 MDCT 实现位于 `patented/aac_mdct_tx`，也供 Nellymoser 编码复用。

MOV 的 AVC 重排序估算、HEVC CRA 样本选择和开放 GOP 寻址判定位于 `patented/format_decode`。受限 SWF 读取器支持 PCM、Flash ADPCM 和 MP3。完整版在待核读取包中为通用 SWF 读取器接入 Nellymoser 音轨，保留原有调用入口。

IVF 的容器头和分包保留在受限层。TS 的 AV1/VP9 关键帧识别与 MXF 的读侧关键帧识别位于 `patented/format_decode/video_packet`。AV1 时间分隔符补写与 MXF 写侧 H.264 索引和 SPS 处理位于 `patented/format_encode`。H.264 裸流轨道读取位于 `patented/format_decode/h264_raw`，依赖 `patented/video_shared` 中的切片头解析和访问单元分组。

AV1 的 `av1C` 和 VP9 的 `vpcC` 配置解析位于 `patented/format_decode`。MP4/MOV 和 Matroska/WebM 的轨道参数接口可复用这些解析器，MOV 的 `vpcC` 版本检查也由读取包负责。

`.awb` 的 AMR-WB 裸流读取和 AMR 专用 `.3gp` 写入分别位于 `patented/format_decode` 和 `patented/format_encode`。`.amr` 的 AMR-NB 路径与 AMR-WB 共用存储格式代码。AMR-NB 解码仍按第 4 章归类。

### 5.4 libavformat 与其他目录

容器外壳文件按第 1.3 节与第 4 章的容器条目归类；编码专属封装文件跟随
对应编码条目（例：`mp4_hevc_mux`、`mkv_h264_mux`、`caf_aac_mux`、
`adts_mux`、`loas_mux` 跟随 H.264/HEVC/AAC 的结论）。

| 位置 | 归类 |
| --- | --- |
| `libavutil/`、`libswscale/`、`libswresample/`、`libavfilter/` | 通用工具、缩放、重采样与滤镜，无编解码格式主张 |
| `libavformat/` 基础容器（aiff、au、caf、flac、ogg、matroska、nut、ivf、image2、pcm_wav、mp4/mov、asf、rm/rmvb 等；GIF 与 WAV 整数 PCM 已迁入 `restricted/`） | 按容器基础格式分类。专用封装、解封装、播放和导出由门面接入相应方向的实现 |
| `libavformat/` 待核容器（oma、aa/aax、游戏与主机容器） | 待核；`oma` 的读取（ATRAC3/ATRAC3+/AAC/MP3/LPCM/ATRAC3AL/PAL）与 OMA 重封装写入都在门面、未入受限快照，所载编码按各自条目归类 |
| `cmd/encode-h264`、`encode-hevc`、`encode-av1`、`encode-mpeg2` | 有专利问题 |
| `cmd/encode-image`、`remux*` | 无专利问题（容器级） |
| `cmd/write-hls`、`write-dash` | 有第三方池主张，见 3.2 |
| `cmd/probe`、`decode-audio`、`extract-frame`、`stream-audio` | 混合，跟随所载编码 |
| `demo/`、`wasm_probe/` | 混合，跟随所含功能 |
| `restricted/` | 独立受限源码树，见第 6 章 |
| `pending_review/` | 待核独立目录树（解/编物理隔离），见 5.2 |
| `patented/` | 有专利独立目录树（解/编物理隔离），见 5.3 |

### 5.5 已完成的目录拆分批次

| 批次 | 内容 | 状态 | 物理落位 |
| --- | --- | --- | --- |
| 1 | 图像全家（PNG/APNG/QOI/PNM/BMP/TGA/PCX/TIFF/DPX/HDR/SGI/SunRaster/GIF/JPEG/MJPEG/JPEG-LS/J2K/DDS）+ WAV 整数 PCM | 已完成 | `restricted/image_{decode,encode}`, `wav_{decode,encode}`, `shared` |
| 2 | FLAC、PCM 家族、MP1/MP2/MP3、Opus、Vorbis | 已完成 | `restricted/audio_{decode,encode}`, `shared` + 5 个 DSP 子包。Opus 已迁入 `pending_review/`。 |
| 3 | G.711/G.722/G.726/G.723.1、GSM、Speex、MACE、通用 ADPCM/DPCM | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `g722_dsp_v128` |
| 4 | ALAC、WavPack、TTA、Shorten、Musepack、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `alacdsp`/`ttadsp`/`mlpdsp`/`lossless_audiodsp` |
| 5 | WMA 全家、MSN Siren、AC-3/E-AC-3、SBC/mSBC、**经典 aptX**、RealAudio 14.4/28.8 | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `sbcdsp`/`wmavoice_tx_simd` |
| 6 | 待核与有专利物理分区（含 aptX HD 解/编拆包、AAC/HE-AAC 解/编拆包、VP9 纯解码） | 已完成 | `pending_review/{shared,audio_decode,audio_encode}`、`patented/{shared,audio_decode,audio_encode,video_decode}` |
| 7 | ATRAC1 解码 + AEA 读取 + 共用浮点变换（`tx_float`） | 已完成 | `restricted/audio_decode`、`restricted/format_decode`、`restricted/tx_float` |
| 8 | ATRAC3 解码及 WAV / OMA / RealMedia 门面接线 | 已完成 | `restricted/audio_decode`、`libavformat` |

## 6 受限源码范围

「受限快照」指可从 `restricted/` 独立编译构建且列入当前技术白名单的源码集合。
读取包（`*_decode`）与写入包（`*_encode`）完全互不依赖，由 CI 逐项校验白名单：

- 源码白名单：[source-files.txt](../restricted/source-files.txt)
- 受限 CLI 产物白名单：[compiled-packages.txt](../restricted/compiled-packages.txt)
- 仅解码方向产物白名单：[decode-packages.txt](../restricted/decode-packages.txt)
- 仅编码方向产物白名单：[encode-packages.txt](../restricted/encode-packages.txt)

| 格式及配置 | 探测、读取或解码 | 编码或写入 | 公开依据及结论边界 |
| --- | --- | --- | --- |
| 普通 PNG / APNG | `restricted/image_decode` | `restricted/image_encode` | [W3C PNG 第三版](https://www.w3.org/TR/png-3/)免专利背景。 |
| zlib / DEFLATE | `restricted/image_decode` | `restricted/image_encode` | [RFC 1950](https://www.rfc-editor.org/rfc/rfc1950.html) / [RFC 1951](https://www.rfc-editor.org/rfc/rfc1951.html)。 |
| QOI / PNM / BMP / PCX / DPX / TGA / SunRaster / SGI / HDR / TIFF / GIF | `restricted/image_decode` | `restricted/image_encode` | 开放规范或 LZW 专利已于 2003–2004 到期。 |
| JPEG / MJPEG（baseline） | `restricted/image_decode` | `restricted/image_encode` | 基础 JPEG 专利 1990 年代到期。 |
| JPEG-LS / JPEG 2000 Part 1 / DDS | `restricted/image_decode` | 未纳入（仅实现解码） | HP/J2K/S3TC 核心专利均已到期或免版税声明。 |
| RIFF/WAVE 整数 PCM | `restricted/wav_decode` | `restricted/wav_encode` | `WAVE_FORMAT_PCM` 8/16/24/32 位整数 PCM。 |
| FLAC / PCM 载体家族 / MP1-3 / Vorbis | `restricted/audio_decode` | `restricted/audio_encode` | 开放免版税声明或 MP3 最后专利 2017-04 到期。 |
| G.711 / G.722 / G.726 / GSM 06.10 / 通用 ADPCM & DPCM | `restricted/audio_decode` | `restricted/audio_encode` | ITU-T 早期标准与通用 ADPCM，专利早已到期（附 `gsm.COPYRIGHT`）。 |
| G.723.1 / Speex / MACE | `restricted/audio_decode` | 未纳入（仅实现解码） | 权利人免版税声明 / BSD / 无主张记录。 |
| ALAC / WavPack / TTA / QOA / DFPWM | `restricted/audio_decode` | `restricted/audio_encode` | Apache-2.0（含专利授予）/ MIT / 开放实现无主张记录。 |
| Shorten / Musepack / APE / MLP & TrueHD / DSD & DST | `restricted/audio_decode` | 未纳入（仅实现解码） | 开放实现、核心 MLP 专利到期、Philips SACD/DST 专利 2019 年底全部到期。 |
| WMA v1/v2 / SBC & mSBC / 经典 aptX | `restricted/audio_decode` | `restricted/audio_encode` | 核心专利全部到期或蓝牙 SIG PCLA 免版税；**aptX HD 已物理剥离至 `pending_review/`**。 |
| WMA Pro / Lossless / Voice / MSN Siren / RealAudio 14.4 & 28.8 | `restricted/audio_decode` | 未纳入（仅实现解码） | 逐件核查专利均已到期（WMA10 Pro LBR 落地前补查）。 |
| ATRAC1（AEA 读取） | `restricted/audio_decode` + `restricted/format_decode` | 未纳入（仅实现解码） | 索尼 ATRAC 族专利按 20 年期全部到期（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| ATRAC3（含 ATRAC3AL 基础层） | `restricted/audio_decode` | 未纳入（仅实现解码） | 沿用本表的 ATRAC3 分类，WAV / OMA / RealMedia 门面位于 `libavformat`。 |

## 7 新增格式与更新流程

1. 按 **格式及 profile、方向、用途** 登记美国和中国大陆的审查结果。分开记录探测／解封装、解码、编码／封装及容器所载编解码。分别核对两地的专利权项和源码版权状态。
2. 先归入第 4 章待核，取得公开依据后再移入对应章节。源码许可证、标准
   文档、某个专利池的名单或某项专利到期各自只支持其声明范围，不互相外推。
3. 扩大受限范围时，同时更新第 6 章的目录表、`moon.pkg`、
   [源码白名单](../restricted/source-files.txt) 和
   [编译包白名单](../restricted/compiled-packages.txt)。从独立源码快照执行
   `moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted`，
   核对实际源码与 `.core` 产物。
4. 源码版权与专利是两项记录。新增受限方向时，记录源码来源与许可、实现包、
   中美两地的公开依据、分发形态和审查日期，再更新两份白名单。
   上游声明要求见 [AGENT.md](../AGENT.md)。
5. 为每次分发使用已审查的源码快照及其 Git tag。精简版编译为 WASM 发 npm，完整版仅发源码，
   见 [README 的发布形态与专利说明](../README.md#发布形态与专利说明--distribution-and-patent-notice)。
