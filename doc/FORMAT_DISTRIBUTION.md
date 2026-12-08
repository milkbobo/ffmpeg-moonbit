# 格式与功能分发清单

公开资料核对日期为 2026-12-08。本文面向全球市场，把仓库涉及的技术按
「专利问题 × 方向」分类。仓库实现情况以 README 的支持范围表为准。

- 「无专利问题」：有公开依据支持全球分发的方向。依据是权利人的公开免版税
  授予、核心专利到期，或规范自由公开且无已知专利主张。多数「到期」判断是
  20 年专利期推算加逐件核查与无主张记录的组合；美国个别续案可能多延 1–3 年。
- 「有专利问题」：存在活跃许可计划或第三方专利主张的方向。
- 「待核」：证据不足。默认按有专利问题处理，保留在受限快照之外。
- 探测、解封装、重封装不执行编解码过程，专利风险通常低于解码与编码，
  但本清单仍逐方向登记，不自动放行。
- 结论是分发前的初步判断。专利有地域性，落地前按目标市场与用途逐项核对。
  [专利地域性](https://www.wipo.int/en/web/patents/faq_patents)

## 1 无专利问题

### 1.1 视频与图像（解码与编码均无问题）

| 格式 | 仓库方向 | 公开依据 |
| --- | --- | --- |
| MPEG-1 视频 | 解码 | 专利池早已全部到期，无活跃许可计划。 |
| MPEG-2 视频、MPEG-2 Systems（PS/TS） | 解码已实现；封装可原样写入 | 池已基本终结：最后一件美国专利 2018-02-13 到期；[VIA LA 页面](https://www.via-la.com/licensing-programs/mpeg-2/)仍声明个别专利在马来西亚活跃（视频 $0.35/台、系统层 $0.25/台），[逐件核查](https://leo.wattenberg.dk/2026/codecs-patents/)给出马来西亚一件 TS 专利到 2035-09-08。除马来西亚外无专利问题。 |
| PNG / APNG | 解码 + 编码 | [W3C PNG 第三版](https://www.w3.org/TR/png-3/)说明格式设计的免专利背景。 |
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
| MP1 / MP2 / MP3 | 解码 + 编码 | [Fraunhofer 的历史资料](https://www.mp3-history.com/en/timeline.html)记录该计划最后一项核心专利 2017 年到期。 |
| AC-3（Dolby Digital） | 解码 + 定点编码 | 最后两件核心专利 2017-03-14/20 到期（[当年报道](https://www.avsforum.com/threads/dolbys-last-patent-related-to-ac-3-expired-today-3-20-17.2789001)）；Dolby 现行专利许可页已无音频计划。商标认证另计。 |
| E-AC-3（Dolby Digital Plus） | 解码部分实现；重封装 | 最后已知专利 US 7,516,064 调整后 2026-01-30 到期（[Phoronix](https://www.phoronix.com/news/Dolby-Digital-Plus-E-AC3-2026)），逐件核查判全地区 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。Dolby 未发布官方全清单确认，商标认证另计。 |
| ATRAC3 / ATRAC3plus | 重封装（OMA 容器） | 索尼 ATRAC 族专利按 20 年期全部到期（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。仓库仅头解析与重封装，未实现编解码。 |
| G.723.1 | 解码 | 池内专利到期后，2017-01-01 起剩余权利人（AudioCodes、Orange、Sherbrooke）改按免版税授权（[Wikipedia：G.723.1](https://en.wikipedia.org/wiki/G.723.1)）。 |
| aptX 经典 | 解码 + 编码 | 核心专利（1980 年代末申请）到期；高通 2023 年开源了 aptX 与 aptX HD 编码器（[Android Police](https://www.androidpolice.com/qualcomm-aptx-hd-open-source)）。aptX HD 见第 2 章。 |
| ALAC | 解码 + 编码 | Apple 参考实现以 Apache-2.0 开源，含专利授予（[alac LICENSE](https://github.com/macosforge/alac/blob/master/LICENSE)）；无第三方主张记录。 |
| MLP / TrueHD | 解码；重封装为 Dolby MAT | 核心 MLP 压缩专利（[US 6,611,212](https://patents.google.com/patent/US6611212/en) 等）2010 年代中后期到期（[Wikipedia](https://en.wikipedia.org/wiki/Meridian_Lossless_Packing)）；Dolby 现存相关专利针对播放处理特性，不覆盖码流格式。 |
| SBC / mSBC | 解码 + 编码 | 专利人对蓝牙应用免版税，蓝牙 SIG 采用者签 [PCLA](https://www.bluetooth.com/wp-content/uploads/2019/03/PCLA-ESign-Version-Version-11.pdf) 后免版税（[Wikipedia](https://en.wikipedia.org/wiki/SBC_%28codec%29)）。非蓝牙用途逐项核对。 |
| WMA v1/v2 | 解码 + WMA v2 编码 | MSAudio 族专利 1996–1999 申请、20 年期全部到期（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）；微软仅有已停发的收费授权计划与 DRM 许可，与编解码专利无关。 |
| WMA Pro、WMA Lossless、WMA Voice | 解码 | 各族按 20 年期到期：Pro 2002–2003 申请、Lossless 1998–2003、Voice 核心 US 6,658,383 约 2021 到期（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）。WMA10 Pro LBR 模式（约 2005–2007 申请）未逐件核实，落地前补查。 |
| MSN Siren、Vivo v2（G.722.1 渊源） | 解码 | G.722.1 经 ITU 采纳时附免版税框架，Polycom 2008 年全面开放（[Wikipedia：G.722.1](https://en.wikipedia.org/wiki/G.722.1)）；核心专利 1995–1998 申请。 |
| RealAudio 14.4 / 28.8 | 解码 | 1994–1996 申请按 20 年期到期，RA14.4 基于 1989 年 VSELP（[逐件核查汇总](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| APE（Monkey's Audio） | 解码 | 无已知专利主张；参考实现 2023 年起改 [BSD](https://www.monkeysaudio.com/license.html)。 |
| zlib / DEFLATE | 解压 + 压缩 | [RFC 1950](https://www.rfc-editor.org/rfc/rfc1950.html) 和 [RFC 1951](https://www.rfc-editor.org/rfc/rfc1951.html)说明规范可采用避开专利覆盖的实现。 |
| FLAC | 解码 + 编码 | [Xiph/FLAC 开发者声明](https://xiph.org/flac/)：规范与参考实现均免专利、免版税。 |
| Vorbis | 解码 + 实验性编码 | [Xiph 免版税声明](https://www.xiph.org/vorbis/)。 |
| Opus（含 CELT） | 解码 + 编码 | [Opus 许可及披露](https://opus-codec.org/license/)：权利人组合授予免版税许可，前提是实现符合规范。 |
| Speex | 解码 | BSD 参考实现，无主张记录。 |
| TTA、WavPack、Shorten、Musepack | 解码 + 编码（Shorten 与 Musepack 仅解码） | 开放实现与规范，无已知主张记录；Musepack 基于 MPEG-1 Layer II，相关专利已到期。 |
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

「同一技术解码无版权问题、编码就有」的已知案例集中在这里。仓库中
未发现「编码自由、解码受限」的案例；若今后出现，按待核处理。

| 格式 | 解码 | 编码 | 说明 |
| --- | --- | --- | --- |
| AAC-LC | 无 | 无（附注） | 解码：最后一批美国专利 2022-04 到期（[Mozilla 提案](https://connect.mozilla.org/t5/ideas/native-aac-lc-decoding-patents-expired/idi-p/33929)、[法律社区分析](https://law.stackexchange.com/questions/96133/when-will-the-baseline-patents-for-encoding-decoding-the-aac-format-expire)）。编码：两份独立逐件核查均判 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)；[VIA LA 2026Q3 池清单](https://www.via-la.com/licensing-programs/aac)内已无 1996–2002 年代 LC 核心专利），但 VIA LA 计划页仍名义列入 LC、无官方清空声明——分发前与计划方核对。曾是最典型的「解码自由、编码收费」案例。 |
| MP3 | 无问题 | 无问题（历史上有问题） | 解码一直自由；编码授权计划随最后一件核心专利 2017-04-23 终止（[Fraunhofer 官方博客](https://www.audioblog.iis.fraunhofer.com/mp3-software-patents-licenses)）。历史案例注记。 |
| DTS 核心 → DTS-HD | 待核（偏自由）→ 有专利问题 | 重封装为主 | 核心（DCA）证据冲突：[Wattenberg 逐件核查](https://leo.wattenberg.dk/2026/codecs-patents/)判全地区 FREE，但社区另有美国专利 2027-02-06 到期的主张（[doom9 讨论](https://forum.doom9.org/showthread.php?t=175103)），且 Xperi 在全球持续主张 DTS 专利。DTS-HD 扩展仍在 [Xperi/DTS 专利计划](https://xperi.com/dts-patents)内。仓库只解出内嵌核心。 |
| aptX 经典 → aptX HD | 无 → 待核（偏自由） | 无 → 有条件免版税 | 经典 aptX 核心专利（1988 年申请，欧洲件被异议撤销）到期，高通 2023 年开源编码器（[Android Police](https://www.androidpolice.com/qualcomm-aptx-hd-open-source)）。aptX HD：编码器 2023-03 以 Apache-2.0 进入 AOSP；解码高通仍按计划收费，而 [Wattenberg 逐件核查](https://leo.wattenberg.dk/2026/codecs-patents/)判 Classic 与 HD 全地区 FREE——立场冲突，解码默认受限。 |

## 3 有专利问题

### 3.1 有活跃许可计划

| 格式 | 解码 | 编码 | 仓库方向 | 公开依据 |
| --- | --- | --- | --- | --- |
| AVC/H.264 | 有专利问题 | 有专利问题 | 双向均已实现 | [VIA LA AVC 计划](https://www.via-la.com/licensing-programs/avc-h-264/)活跃（专利清单 2026-11 更新），解码器与编码器合并计费；美国最后专利约 2030-11-26（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| HEVC/H.265 | 有专利问题 | 有专利问题 | 双向均已实现 | HEVC 多池收费：[VIA LA HEVC](https://www.via-la.com/licensing-programs/hevc) 池 2025-12-15 起移交 Access Advance 子公司继续运营，与 Access Advance 主池并存。 |
| AAC-HE / HE-AAC v1/v2（SBR、PS） | 有专利问题（美国、巴西） | 有专利问题（美国、巴西） | 解码已实现，编码未实现 | [VIA LA AAC 计划](https://www.via-la.com/licensing-programs/aac/)活跃（2026Q3 清单 580 件美国专利，以 2005 年后世代为主）；逐件核查：v1 美国专利到 2027-10-24、v2 到 2027-12-27，巴西到 2027-11/12，欧洲与日本已 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。xHE-AAC 未实现，同计划核对。 |
| AMR-WB（G.722.2） | 有专利问题 | 有专利问题 | 解码已实现；编码未实现，支持重封装 | [VoiceAge 的 AMR-WB 组合页](https://voiceage.com/Patent-Portfolio-Essential.html)（© 2026 在线）列 150 件授权专利、6 个专利族；2020 年诉 Apple、2025 年再诉 OnePlus。[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)判 FREE，证据冲突期按有专利问题处理。 |
| VC-1 | 有专利问题 | 有专利问题 | 仅解封装（ASF 视频标签） | [VIA LA VC-1 计划](https://www.via-la.com/licensing-programs/vc-1/)活跃（专利清单 2026-11 更新）；逐件核查：美国专利到 2028-05-19、巴西到 2030-11-10，欧洲日本已 FREE（[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)）。 |
| DTS-HD 扩展 | 有专利问题 | 有专利问题 | 仅解封装并解出核心 | DTS 自营许可计划。 |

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
| DTS 核心 | 仅解码 + 重封装 | 证据冲突：[Wattenberg 逐件核查](https://leo.wattenberg.dk/2026/codecs-patents/)判全地区 FREE；社区另有美国专利 2027-02-06 到期主张（[doom9](https://forum.doom9.org/showthread.php?t=175103)），Sonos 曾引用 2019 年到期说法；Xperi 持续全球主张。冲突期默认受限。 |
| AMR-NB | 解码已实现；编码未实现，支持重封装 | [VoiceAge 许可总览页](https://voiceage.com/Overview-lic.html)仍将 AMR-NB 列为可授权 IPR，但无公开在效专利清单；核心专利 1996–1999 申请、理论 2016–2019 到期，[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)判全地区 FREE。与 AMR-WB 分开登记。 |
| Nellymoser | 解码 + 编码已实现 | 专有格式，曾商业授权给 Macromedia/Flash（[Wikipedia](https://en.wikipedia.org/wiki/Asao_%28codec%29)）；2006 年公开询问无果、2011–2012 年仍有商业解码许可报价，按申请期推算约 2020–2021 到期但无公开专利清单（[FFmpeg 邮件列表](https://ffmpeg.org/pipermail/ffmpeg-user/2012-June/006861.html)）。 |
| aptX HD | 解码 + 编码已实现 | 编码：有条件免版税——2023-03 编码器以 Apache-2.0 进入 AOSP（[Android Police](https://www.androidpolice.com/qualcomm-aptx-hd-open-source)）。解码：待核——高通对耳机侧仍按计划收费，[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)判 Classic 与 HD 全地区 FREE，立场冲突。 |
| Cook、SIPR | 仅解码 | Cook 1997–2000 申请推算约 2017–2020 到期，但 RealNetworks 从未公开专利清单；SIPR（ACELP.NET）的 [VoiceAge 组合页](https://voiceage.com/Patent-Portfolio.html)已不含 ACELP.NET。[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)对 RealAudio 全族判「美国 Probably free?、其余 FREE」。均为「无主张记录」而非已证实。 |
| TAK | 仅解码 | 作者仅 freeware 分发（[TAK 官网](http://thbeck.de/Tak/Tak.html)），无官方专利声明、无主张记录、未做逐件检索，默认受限。 |
| 游戏与主机私有格式 | 解码为主，个别双向 | CRI ADX、Sony VAG/PSX ADPCM、Nintendo THP/AFC/RSD、FMOD FSB、AIX/AAX、MCA、RedSpark、STR/MUSX/CVG 等及其容器。无公开专利主张记录，逐项核对成本高，默认留在受限快照之外。 |
| Audible AA | 仅解复用（含 TEA 解密） | 除专利外还涉及技术保护措施法规（如绕过 DRM 的地区性限制），单独核对。 |

## 5 目录分类映射

本节把第 1–4 章的分类落到仓库源码位置。libavcodec 与 libavformat 是
单一大包，格式代码按文件名前缀混放；扩大受限范围时按前缀整组搬运。
测试文件（`*_wbtest`、`*_test`、`*_tx`、`*_vectors/`）跟随所属前缀。

### 5.1 libavcodec：无专利问题

| 前缀 / 子包 | 覆盖 |
| --- | --- |
| `mp3_*`、`mpa_*`、`mpegaudiodsp_v128/` | MP1/MP2/MP3 解码与编码——解码/编码本体与 `mpegaudiodsp_v128/` 已迁入 `restricted/`（见第 6 章），MPA 帧头在 `restricted/shared/mpa_headers.mbt` 并经桥转发 |
| `pcm_daud`、`pcm_dvd`、`bluray_lpcm*`、`s302m*` | PCM 家族 |
| `adpcm_*`（5.3 所列除外）、`aiff_dpcm`、`derf_wady_dpcm`、`gremlin_dpcm`、`roq_dpcm`、`sol_dpcm`、`ws_snd1`、`xan_dpcm`、`retro_audio` | 通用 ADPCM/DPCM（含 Amiga 8SVX）——解码/编码本体已迁入 `restricted/`（见第 6 章），预测状态/码表/限幅帮手在 `restricted/shared/adpcm_core.mbt`；根包 `libavcodec/adpcm_core.mbt` 缩编副本供 thp/psx/afc/rsd 留守用户 |
| `g711`、`g722*`、`g722_dsp_v128/`、`g726*` | G.7xx——解码/编码本体与 `g722_dsp_v128/` 已迁入 `restricted/`（见第 6 章），G.722 子带预测器与 QMF 公共件在 `restricted/shared/g722_core.mbt` |
| `gsm*` | GSM 06.10 / WAV49——解码/编码本体已迁入 `restricted/`（见第 6 章），LAR/APCM 公共件与定点乘在 `restricted/shared/gsm_core.mbt` |
| `mace*` | MACE——解码本体已迁入 `restricted/`（见第 6 章） |
| `ac3*` | AC-3 与 E-AC-3（E-AC-3 仅解码 + 重封装） |
| `flac_*`、`flac_frame_extent` | FLAC |
| `vorbis*`、`vorbisdsp_v128/` | Vorbis——解码/编码本体与 `vorbisdsp_v128/` 已迁入 `restricted/`（见第 6 章）；`float_dsp_v128/` 子包同步迁入（wma/speex/siren/ra288/nellymoser/cook 等根包待核用户经根包 import 重指向、零改动）；根包 `libavcodec/vorbis_bitwriter.mbt` 为 TTA 保留 `VorbisBitWriter` 副本 |
| `opus_*` | Opus / CELT——解码/编码本体与 `opusdsp_v128/` 已迁入 `restricted/`（见第 6 章）；Opus 头/包解析与 PVQ 缓存、CELT 数学与码表在 `restricted/shared/` 并经桥转发；测试 vector 包留在 `libavcodec/opus_encode_vectors` 与 `libavcodec/opus_hybrid_pcm_vectors`（经桥做黑盒回归） |
| `wma*`、`wmapro*`、`wmavoice*`、`wmalossless*`、`siren*`、`wmavoice_tx_simd/` | WMA 全家、MSN Siren |
| `ra144`、`ra288`、`realaudio_tables` | RealAudio 14.4 / 28.8 |
| `speex_*` | Speex——解码本体已迁入 `restricted/`（见第 6 章） |
| `tta*`、`ttadsp_v128/` | TTA |
| `wavpack*` | WavPack |
| `ape`、`lossless_dsp_v128/` | APE 与无损音频共用 DSP（TAK 见 5.3） |
| `shorten`、`musepack*`、`qoa*`、`dfpwm` | Shorten、Musepack、QOA、DFPWM |
| `alac*`、`alacdsp_v128/` | ALAC |
| `mlp_decode`、`mlpdsp_v128/` | MLP / TrueHD 解码 |
| `sbc*`、`sbcdsp_v128/` | SBC / mSBC |
| `dsd`、`dst` | DSD / DST |
| `bmp`、`dpx*`、`pcx*`、`sgi`、`sunrast`、`targa`、`tiff*`、`hdr` | 免专利图像——BMP/PCX/DPX/TGA/SunRaster/SGI/HDR/TIFF 已迁入 `restricted/`（见第 6 章），`restricted/shared/` 收各格式结构体与公共件 |
| `jpegls*`、`mjpeg*`（均已迁入 `restricted/`）、`still_image/`（受限包转发层）、`pngdsp_v128/` | JPEG / MJPEG / JPEG-LS / PNG 基线 |
| `dds*` | DDS 纹理（DXT/BC 与未压缩） |
| `jpeg2000*` | JPEG 2000 Part 1 解码 |
| `g7231*` | G.723.1 解码——解码本体已迁入 `restricted/`（见第 6 章） |
| `bitstream`、`huffman`、`idct*`、`dctref`、`float_dsp_v128/` | 通用位流与浮点 DSP |

### 5.2 libavcodec：有专利问题（活跃许可计划或第三方池主张）

| 前缀 / 子包 | 覆盖 |
| --- | --- |
| `h264_*`、`h264_*_v128/`、`cabac`、`h2645_parse`、`itut35` | H.264/AVC 双向（cabac、h2645_parse 与 HEVC 共用） |
| `hevc_*`、`hevc_*_v128/` | HEVC 双向 |
| `aac_*`、`aac_mdct_tx/`、`aacenc_dsp_v128/`、`ps_dsp_v128/`、`sbr_dsp_v128/`、`latm`、`mpeg4audio`、`audio_headers` | AAC 家族：LC 编码 + HE-AAC 解码（audio_headers 另含 MPEG 音频头，后者随 5.1） |
| `amrwb*` | AMR-WB 解码（活跃诉讼，见 3.1） |
| `av1_*`、`av1_dsp_v128/`、`me_cmp_v128/` | AV1 双向（第三方池主张，见 3.2） |
| `vp9_*`、`vp9_*_v128/` | VP9 解码（第三方池主张，见 3.2） |
| `x264/` | 已下线的 libx264 绑定桩（wasm 构建不编入） |

### 5.3 libavcodec：待核（查证后移入 5.1 或 5.2）

| 前缀 / 子包 | 覆盖 |
| --- | --- |
| `dca_*`、`dcadsp_v128/` | DTS 核心 |
| `amr*`、`amr_tables`（不含 `amrwb*`） | AMR-NB 解码 |
| `aptx*` | 经典 aptX 已定无专利问题（见第 1 章）；aptX HD 解码待核。同组前缀，搬运时按文件拆分 |
| `nellymoser*` | Nellymoser |
| `cook`、`sipr*` | Cook、SIPR |
| `tak*`、`takdsp_v128/` | TAK |
| `adpcm_psx`、`adpcm_thp`、`adpcm_afc`、`adx*`、`rsd_dsp` | 游戏私有 ADPCM（PSX/VAG、THP/AFC、CRI ADX、RSD） |

### 5.4 libavformat 与其他目录

容器外壳文件按第 1.3 节与第 4 章的容器条目归类；编码专属封装文件跟随
对应编码条目（例：`mp4_hevc_mux`、`mkv_h264_mux`、`caf_aac_mux`、
`adts_mux`、`loas_mux` 跟随 H.264/HEVC/AAC 的结论）。

| 位置 | 归类 |
| --- | --- |
| `libavutil/`、`libswscale/`、`libswresample/`、`libavfilter/` | 通用工具、缩放、重采样与滤镜，无编解码格式主张 |
| `libavformat/` 基础容器（aiff、au、caf、flac、ogg、matroska、nut、ivf、image2、pcm_wav、mp4/mov、asf、rm/rmvb、mpegps/mpegts 系统层等；GIF 已迁入 `restricted/`） | 无专利问题（MPEG-2 TS 有马来西亚专利到 2035-09） |
| `libavformat/` 待核容器（oma、aa/aax、游戏与主机容器） | 待核 |
| `cmd/encode-h264`、`encode-hevc`、`encode-av1` | 有专利问题 |
| `cmd/encode-image`、`remux*` | 无专利问题（容器级） |
| `cmd/write-hls`、`write-dash` | 有第三方池主张，见 3.2 |
| `cmd/probe`、`decode-audio`、`extract-frame`、`stream-audio` | 混合，跟随所载编码 |
| `demo/`、`wasm_probe/` | 混合，跟随所含功能 |
| `restricted/` | 受限基线，见第 6 章 |

### 5.5 受限扩展候选

第 1 章全部条目均有资格进入受限构建。按下述批次推进，每批独立可构建；
并入时按第 7 章流程更新 `moon.pkg` 与两份白名单，并核对快照产物。

| 批次 | 内容 | 主要依赖 |
| --- | --- | --- |
| 1 | 图像全家：JPEG/MJPEG、JPEG-LS、GIF、BMP/TGA/PCX/TIFF/DPX/Radiance/SGI/SunRaster、JPEG 2000、DDS | 复用受限 zlib/CRC |
| 2 | MP1/MP2/MP3（含编码）、FLAC（含编码）、Opus（含编码）、Vorbis、PCM 家族编码（s302m、bluray_lpcm、pcm_dvd、daud） | 通用 idct/float_dsp |
| 3 | 电话语音：G.711/G.722/G.726、GSM、G.723.1、Speex、MACE、通用 ADPCM/DPCM 家族 | 无额外依赖 |
| 4 | 无损音频：ALAC（含编码）、WavPack、TTA、Shorten、Musepack、QOA、APE、MLP/TrueHD、DSD/DST | lossless_dsp |
| 5 | WMA 全家（含 v2 编码）、AC-3/E-AC-3、ASF 与 RealMedia 容器、SBC/mSBC、aptX 经典、RealAudio 14.4/28.8 | 各自 DSP 子包 |

不进入受限构建：第 3 章全部条目（含 AMR-WB、HE-AAC、DTS-HD、HLS/DASH），以及
第 4 章待核条目（含 DTS 核心、AMR-NB、aptX HD 解码、TAK、Cook/SIPR、Nellymoser、
游戏私有格式、Audible AA 容器）。

## 6 受限源码范围

「受限基线」指独立构建中已有的技术范围。受限快照按目录组织，
全部落在第 1 章的无专利问题范围：

| 目录 | 职责 | 覆盖格式 |
| --- | --- | --- |
| `restricted/shared/` | 公共工具：CRC、MD5、BitReader、DEFLATE、PNG/PNGdsp、PNM、QOI、PCM 采样转换、Blu-ray LPCM 声道表 | 各图像、WAV 与 PCM 条目共用 |
| `restricted/image_decode/` | 图像与音频解码 | PNG、APNG（动画帧与默认图像）、PNM、QOI、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF（解复用与解码）、JPEG 2000、DDS、JPEG/MJPEG/JPEG-LS、FLAC、PCM DVD、Blu-ray LPCM、S302M、PCM DAUD、MP1/MP2/MP3、Opus、Vorbis、G.711 A-law/µ-law、G.722、G.726、G.723.1、GSM 06.10（含 WAV49）、Speex、MACE、通用 ADPCM（IMA WAV/MS/Yamaha/OKI/CT/SSI/APM/APC/MTF/WS/DK3/DK4/Duck/QuickTime/ALP/Argo/ISS/SMJPEG/RAD/SWF）与 DPCM 家族（AIFF DPCM、DERF/WADY、Gremlin、RoQ、SOL、Xan、8SVX/SDX2 等兜底解码 `retro_audio`、WS SND1） |
| `restricted/image_encode/` | 图像与音频编码 | PNG、APNG 动画、PNM（P4/P5/P6）、QOI、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、MJPEG（baseline）、FLAC、S302M、Blu-ray LPCM、PCM DAUD、MP1/MP2/MP3、Opus、Vorbis、G.711 A-law/µ-law、G.722、G.726、GSM 06.10（含 WAV49）、RoQ DPCM、Flash/SWF ADPCM、IMA WAV/WS/SSI/APM/QuickTime/ALP/Argo |
| `restricted/shared/`（新增） | 公共件扩容：`idct.mbt`/`idct_v128.mbt`（SIMD IDCT 与 JPEG 正向 DCT）、`dctref.mbt`、`jpeg_common.mbt`（zigzag 与派生 Huffman 表）、`mjpeg_default_huffman.mbt`、`gif_lzw.mbt`、`md5.mbt`（FLAC STREAMINFO）、`base64.mbt`（仅解码，测试用）、`bit_reader.mbt`、`bluray_lpcm.mbt`（声道表/mask/order/slot）、`mp3_dsp.mbt`/`mp3_tables.mbt`/`mpa_layer12_tables.mbt`（MP1/2/3 双向 DSP 与码表）、`mpa_headers.mbt`（MPA 帧头，根包经桥转发）、`opus_head.mbt`/`opus_packet.mbt`（Opus 头/包解析，mux/demux 双向）、`opus_celt_math.mbt`/`opus_celt_tables.mbt`/`opus_pvq_tables.mbt`（CELT 数学/码表/PVQ 缓存）、`bessel.mbt`（Opus 重采样用），各格式结构体；批次 3 增补：`adpcm_core.mbt`（ADPCM 预测状态/码表/限幅帮手）、`g722_core.mbt`（G.722 子带预测器/QMF，编解码双向）、`gsm_core.mbt`（GSM LAR/APCM 公共件与定点乘）、`bit_reader.mbt` 增 `TtaBits`（LSB 位读取器，GSM WAV49 用）；根包保留 `clip_uint8`/`clip_uintp2` 与定点小帮手（`libavcodec/mp3_dsp.mbt` 缩编版）给 AAC/AC-3/ADX/Opus/QOA/SBC/HEVC 等，`libavcodec/adpcm_core.mbt` 缩编副本（`AdpcmChannel`/`adpcm_clip_int16`/`adpcm_clip`/`adpcm_sign16`）给 thp/psx/afc/rsd/adx/qoa 留守用户 |
| `restricted/mpegaudiodsp_v128/` | MPEG 音频 DSP 公共件（SIMD 版），自 `libavcodec/mpegaudiodsp_v128/` 整体迁入 | MP1/MP2/MP3 |
| `restricted/opusdsp_v128/` | Opus DSP 公共件（SIMD 版），自 `libavcodec/opusdsp_v128/` 整体迁入 | Opus |
| `restricted/float_dsp_v128/` | 浮点 DSP 公共件（SIMD 版），自 `libavcodec/float_dsp_v128/` 整体迁入；根包 import 已重指向，wma/speex/siren/ra288/nellymoser/cook 等待核用户零改动 | Vorbis（wma/cook 等待批次 5 并入后改走本包） |
| `restricted/vorbisdsp_v128/` | Vorbis DSP 公共件（SIMD 版），自 `libavcodec/vorbisdsp_v128/` 整体迁入 | Vorbis |
| `restricted/g722_dsp_v128/` | G.722 QMF 滤波公共件（SIMD 版），自 `libavcodec/g722_dsp_v128/` 整体迁入；`restricted/shared/g722_core.mbt` 的 `g722_apply_qmf` 在 native/wasm 下调用 | G.722 |
| `restricted/lossless_dsp_v128/` | 无损音频 DSP 公共件（SIMD 版），自 `libavcodec/lossless_dsp_v128/` 整体迁入；FLAC 使用，ALAC/TAK/APE/WavPack 待批次 4 并入 | FLAC |
| `restricted/wav_decode/` | WAV 读取 | `WAVE_FORMAT_PCM` 整数 PCM，8/16/24/32 位 |
| `restricted/wav_encode/` | WAV 写入 | 同一整数 PCM 范围 |
| `restricted/cli/`、`restricted/cmd/restricted/` | 受限构建入口 | 上述全部 |

范围白名单：[source-files.txt](../restricted/source-files.txt) 与
[compiled-packages.txt](../restricted/compiled-packages.txt)。

| 格式及配置 | 探测、读取或解码 | 编码或写入 | 公开依据及结论边界 |
| --- | --- | --- | --- |
| 普通 PNG | 受限基线 | 受限基线 | [W3C PNG 第三版](https://www.w3.org/TR/png-3/)说明格式设计的免专利背景。 |
| APNG | 受限基线，动画解码和 PNG 默认图像读取 | 受限基线，动画编码库 | [W3C PNG 第三版](https://www.w3.org/TR/png-3/)纳入 APNG。按动画扩展及实现分别核对。 |
| zlib / DEFLATE | 受限基线，解压 | 受限基线，压缩 | [RFC 1950](https://www.rfc-editor.org/rfc/rfc1950.html)和 [RFC 1951](https://www.rfc-editor.org/rfc/rfc1951.html)说明规范可采用避开专利覆盖的实现。 |
| QOI | 受限基线，RGB/RGBA | 受限基线，RGB/RGBA | [QOI 规范](https://qoiformat.org/)公开并将规范文档以 CC0 提供。该声明覆盖文档版权。 |
| PNM | 受限基线，PBM/PGM/PPM/PAM 和仓库已有 PGMYUV 变体 | 受限基线，仓库已有 P4/P5/P6 写入 | [Netpbm 格式资料](https://netpbm.sourceforge.net/doc/)描述基本格式。按仓库实际支持的样本布局记录。 |
| RIFF/WAVE 整数 PCM | 受限基线，`WAVE_FORMAT_PCM`，8/16/24/32 位 | 受限基线，同一整数 PCM 范围 | [Microsoft WAVEFORMATEX](https://learn.microsoft.com/windows/win32/api/mmreg/ns-mmreg-waveformatex)明确整数 PCM 标签。WAV 中的其他编码单独分类。 |
| FLAC | 受限扩展，解码（含 STREAMINFO/帧解析） | 受限扩展，编码 | [Xiph/FLAC 开发者声明](https://xiph.org/flac/)：规范与参考实现均免专利、免版税。 |
| PCM 载体家族（SMPTE 302M、Blu-ray LPCM、DVD LPCM、D-Cinema DAUD） | 受限扩展，解码 | 受限扩展，编码 | 第 1 章结论：整数 PCM 采样格式与各线性 PCM 载体无专利主张，见 1.2 节。 |
| MP1 / MP2 / MP3 | 受限扩展，定点解码（Layer I/II/III） | 受限扩展，编码（Layer II/III） | 第 1.2 节结论：解码一直自由；编码授权计划随 Fraunhofer 最后一件核心专利 2017-04-23 终止（[官方博客](https://www.audioblog.iis.fraunhofer.com/mp3-software-patents-licenses)）。 |
| Opus（CELT/Silk/Hybrid） | 受限扩展，解码 | 受限扩展，编码 | 第 1.2 节结论：[权利人组合授予免版税许可](https://opus-codec.org/license/)，前提是实现符合规范。 |
| Vorbis | 受限扩展，解码 | 受限扩展，编码 | 第 1.2 节结论：[Xiph 免版税声明](https://www.xiph.org/vorbis/)。 |
| G.711（A-law/µ-law） | 受限扩展，解码 | 受限扩展，编码 | 第 1 章结论：ITU-T G.711 标准（1972），表驱动转换无专利主张。 |
| G.722 / G.726 / G.726LE | 受限扩展，解码 | 受限扩展，编码 | 第 1 章结论：ITU-T G.722（1988）/G.726（1990）标准，专利已到期。 |
| GSM 06.10（含 WAV49） | 受限扩展，解码 | 受限扩展，编码 | 第 1 章结论：GSM 06.10 RPE-LTP，专利全部到期；实现按 libgsm 许可随附版权文件。 |
| G.723.1 | 受限扩展，解码 | 未纳入（无编码实现） | 第 1 章结论：G.723.1 语音编码专利由权利人组合声明免版税（[ITU 专利声明](https://www.itu.int/oth/T0A0A00001B/en)），解码纳入。 |
| Speex | 受限扩展，解码 | 未纳入（无编码实现） | 第 1 章结论：[Xiph Speex 免版税声明](https://speex.org/)（BSD 许可参考实现）。 |
| MACE | 受限扩展，解码 | 未纳入（无编码实现） | 第 1 章结论：MACE 3/6 无专利主张记录（Apple QuickTime 时代格式）。 |
| 通用 ADPCM / DPCM 家族 | 受限扩展，解码 | 受限扩展，编码（WAV/IMA/QT/ALP/Argo/SWF/RoQ/G.726 外的编码见各格式） | 第 1 章结论：专利早已到期或从未存在主张（含 MS、IMA、Yamaha、OKI、Creative、Westwood、Sierra、DPCM 家族）。 |

## 7 新增格式与更新流程

1. 按 **格式及 profile、方向、用途、分发地区** 登记。至少分开探测／解封装、
   解码、编码／封装。容器与其中携带的编解码器分别登记。版权许可与专利
   授权分别核对。全球覆盖需要覆盖计划分发的全部市场及该项用途的依据。
2. 先归入第 4 章待核，取得公开依据后再移入对应章节。源码许可证、标准
   文档、某个专利池的名单或某项专利到期各自只支持其声明范围，不互相外推。
3. 扩大受限范围时，同时更新第 6 章的目录表、`moon.pkg`、
   [源码白名单](../restricted/source-files.txt) 和
   [编译包白名单](../restricted/compiled-packages.txt)。从独立源码快照执行
   `moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted`，
   核对实际源码与 `.core` 产物。
4. 源码版权与专利是两项记录。新增受限方向时，记录源码来源与许可、实现包、
   目标市场、分发形态、公开依据和审查日期，再更新两份白名单。
   上游声明要求见 [AGENT.md](../AGENT.md)。
5. 为每次分发使用已审查的源码快照及其 Git tag。项目当前采用仅源码发布政策，
   见 [README 的分发声明](../README.md#源码分发与专利声明--source-only-distribution-and-patent-notice)。
