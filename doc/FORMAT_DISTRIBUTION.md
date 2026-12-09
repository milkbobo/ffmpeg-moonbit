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
| DTS-HD 扩展 | 有专利问题 | 有专利问题 | IEC 61937 Type IV 读取时提取核心，写入时可携带已有扩展子流（EXSS） | DTS 自营许可计划。 |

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
| AC-3 / E-AC-3 | AC-3 解码与定点编码，E-AC-3 解码 | Dolby 2026 年 10-K 披露 DD/DD+ 仍有相关专利适用。按实现功能、市场与分发用途核对，编解码实现移入 `pending_review/ac3_{decode,encode,shared}`。[Dolby 10-K](https://www.sec.gov/Archives/edgar/data/1308547/000130854726000017/dlb-20260925.htm) |
| Opus | 解码与编码 | IETF 实现许可与 Vectis 专利池分别评估。Vectis 表示其计划不针对脱离硬件独立分发的开源软件、应用和内容。编解码实现移入 `pending_review/opus_{decode,encode,shared}`，容器所需的包头、包时长解析与复用仍按容器方向登记。[Opus 项目许可](https://opus-codec.org/license/) · [Vectis 专利池](https://www.opuspool.com/home) |
| DTS 核心 | 仅解码 + 重封装 | 证据冲突：[Wattenberg 逐件核查](https://leo.wattenberg.dk/2026/codecs-patents/)判全地区 FREE；社区另有美国专利 2027-02-06 到期主张（[doom9](https://forum.doom9.org/showthread.php?t=175103)），Sonos 曾引用 2019 年到期说法；Xperi 持续全球主张。冲突期默认受限。 |
| AMR-NB | 解码已实现；编码未实现，支持重封装 | [VoiceAge 许可总览页](https://voiceage.com/Overview-lic.html)仍将 AMR-NB 列为可授权 IPR，但无公开在效专利清单；核心专利 1996–1999 申请、理论 2016–2019 到期，[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)判全地区 FREE。与 AMR-WB 分开登记。 |
| Nellymoser | 解码 + 编码已实现 | 专有格式，曾商业授权给 Macromedia/Flash（[Wikipedia](https://en.wikipedia.org/wiki/Asao_%28codec%29)）；2006 年公开询问无果、2011–2012 年仍有商业解码许可报价，按申请期推算约 2020–2021 到期但无公开专利清单（[FFmpeg 邮件列表](https://ffmpeg.org/pipermail/ffmpeg-user/2012-June/006861.html)）。 |
| aptX HD | 解码 + 编码已实现 | 编码：有条件免版税——2023-03 编码器以 Apache-2.0 进入 AOSP（[Android Police](https://www.androidpolice.com/qualcomm-aptx-hd-open-source)）。解码：待核——高通对耳机侧仍按计划收费，[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)判 Classic 与 HD 全地区 FREE，立场冲突。 |
| Cook、SIPR | 仅解码 | Cook 1997–2000 申请推算约 2017–2020 到期，但 RealNetworks 从未公开专利清单；SIPR（ACELP.NET）的 [VoiceAge 组合页](https://voiceage.com/Patent-Portfolio.html)已不含 ACELP.NET。[Wattenberg 表](https://leo.wattenberg.dk/2026/codecs-patents/)对 RealAudio 全族判「美国 Probably free?、其余 FREE」。均为「无主张记录」而非已证实。 |
| TAK | 仅解码 | 作者仅 freeware 分发（[TAK 官网](http://thbeck.de/Tak/Tak.html)），无官方专利声明、无主张记录、未做逐件检索，默认受限。 |
| 游戏与主机私有格式 | 解码为主，个别双向 | CRI ADX、Sony VAG/PSX ADPCM、Nintendo THP/AFC/RSD、FMOD FSB、AIX/AAX、MCA、RedSpark、STR/MUSX/CVG 等及其容器。无公开专利主张记录，逐项核对成本高，默认留在受限快照之外。 |
| Audible AA | 仅解复用（含 TEA 解密） | 除专利外还涉及技术保护措施法规（如绕过 DRM 的地区性限制），单独核对。 |

## 5 物理目录分类映射（专利归类 × 解码 / 编码）

本节把第 1–4 章的全球市场专利结论落到仓库物理目录树。编解码器按
「**无专利（`restricted/`）/ 待核（`pending_review/`）/ 有专利（`patented/` + `libavcodec/`）**」
三级隔离，每级内部均按「**`shared/`（公共件）/ `*_decode/`（仅解码）/ `*_encode/`（仅编码）**」
物理分包，且**编码包与解码包严格互不依赖**。`libavcodec/` 通过
`still_image_exports.mbt`、`pending_exports.mbt`、`patented_exports.mbt`
保持既有外部 API 零破坏兼容。

### 5.1 受限源码快照 `restricted/`

| 物理目录 | 方向 | 覆盖格式与组件 |
| --- | --- | --- |
| `restricted/shared/` | 双向公共件 | 框架类型、CRC/MD5/Base64/Bessel、BitReader/BitWriter/TtaBits/VlcBook、DEFLATE、IDCT/DCT、JPEG/GIF 公共件、MP1-3/Vorbis/ADPCM/G.711/G.722/G.726/GSM/ALAC/QOA/TTA/WavPack/DFPWM/SBC/WMA/经典 aptX 核心件与表、Opus 包头与时长解析、AVLFG、KBD 窗及 `gsm.COPYRIGHT` |
| `restricted/image_decode/` | 仅解码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、JPEG/MJPEG、JPEG-LS、JPEG 2000 Part 1、DDS 及 zlib 解压 |
| `restricted/image_encode/` | 仅编码 | PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、TIFF、GIF、MJPEG（baseline）及 zlib 压缩（**零依赖 `image_decode`**） |
| `restricted/audio_decode/` | 仅解码 | FLAC、PCM 家族（DVD/Blu-ray LPCM/S302M/DAUD/planar s16be & s16le）、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726/G.723.1、GSM 06.10（含 WAV49）、Speex、MACE、通用 ADPCM & DPCM、ALAC、WavPack、TTA、Shorten、Musepack SV7/SV8、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM、WMA v1/v2/Pro/Lossless/Voice、MSN Siren、SBC/mSBC、**经典 aptX 解码**、RealAudio 14.4/28.8 |
| `restricted/audio_encode/` | 仅编码 | FLAC、PCM 家族（S302M/Blu-ray LPCM/DAUD）、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726、GSM 06.10、通用 ADPCM/RoQ DPCM、ALAC、WavPack、TTA、QOA、DFPWM、WMA v2、SBC/mSBC、**经典 aptX 编码**（**零依赖 `audio_decode`**） |
| `restricted/wav_decode/`、`wav_encode/` | 读 / 写分离 | RIFF/WAVE 整数 PCM（8/16/24/32 位） |
| `restricted/format_shared/` | 双向容器公共件 | 字节序读写、ProbeData、UTF-8、RawAudioFrame/Track（ID3v2/MP3 帧扫）、ID3v2/Vorbis/FLAC/WAV/BEXT 标签、RIFF/MOV 标签表、Y4M/字幕结构 |
| `restricted/format_decode/` | 仅解复用 / 读取 | AIFF、AU、FLAC、Ogg（Vorbis/Speex/Opus）、G.723.1、MLP/Shorten、PCM 容器、WavPack、xWMA、APE、APC、IVF、LXF、SWF、image2、Y4M 读取、SRT/WebVTT 解析（**零依赖 `format_encode`**） |
| `restricted/format_encode/` | 仅复用 / 写入 | ISO BMFF/MP4 通用 box 核、EBML/WebM 通用核、IVF、SWF、WAV、Matroska 索引/静帧/字幕、MXF 标签、MP4 faststart/Opus/静帧/字幕、Y4M 写入、SRT/WebVTT 生成（**零依赖 `format_decode`**） |
| `restricted/*_v128/`、`wmavoice_tx_simd/` | 分方向 SIMD DSP | 解码侧：`alacdsp`、`float_dsp`、`lossless_audiodsp`、`mlpdsp`、`vorbisdsp`、`wmavoice_tx_simd`；编码侧：`sbcdsp`；双向：`g722_dsp`、`lossless_dsp`、`mpegaudiodsp`、`ttadsp` |
| `restricted/cli/`、`cmd/restricted/` | 受限入口 | 独立 CLI 入口与快照白名单（`source-files.txt`、`compiled-packages.txt`、`decode-packages.txt`、`encode-packages.txt`） |

### 5.2 待核目录：`pending_review/`（排除在受限快照外）

| 物理目录 | 方向 | 覆盖格式 | 备注 |
| --- | --- | --- | --- |
| `pending_review/ac3_{decode,encode,shared}`、`pending_review/opus_{decode,encode,shared}` | 编解码分包 | AC-3 / E-AC-3 和 Opus | 专用 SIMD 一并移入待核目录 |
| `pending_review/shared/` | 双向公共件 | aptX HD 表与核心、Nellymoser 公共表、CRI ADX 系数 | 仅放双向共用数据结构与纯数学 |
| `pending_review/audio_decode/` | 仅解码 | DTS 核心（DCA）、AMR-NB、**aptX HD 解码**、Nellymoser 解码、Cook、SIPR、TAK、游戏私有 ADPCM/ADX（PSX/THP/AFC/RSD/ADX） | aptX HD 解码因高通商业池与逐件核查冲突暂留待核 |
| `pending_review/audio_encode/` | 仅编码 | **aptX HD 编码**、Nellymoser 编码、CRI ADX 编码（**零依赖 `audio_decode`**） | aptX HD 编码器 2023-03 已以 Apache-2.0 进入 AOSP，与解码物理分离 |
| `pending_review/format_decode/` | 仅解复用 / 读取 | **Audible AA / AAX**（含 TEA 加密/DRM 审查）、DTS 核心解复用、TAK 解复用、10 个游戏/主机私有容器（AIX、BRSTM、DCSTR/MUSX/CVG、FSB、GENH、MSF/VAG、PSX、RSD、SCD 等）、(E-)AC-3 裸流开包与 IEC 61937 的 AC-3/E-AC-3/DTS 核心突发校验 | 纯读取，不进受限快照 |
| `pending_review/format_encode/` | 仅复用 / 写入 | (E-)AC-3 的 MP4 `ac-3`/`dac3` 与 `ec-3`/`dec3` sample entry、AC-3/E-AC-3/Opus 的 fMP4 初始化段、IEC 61937 的 AC-3/E-AC-3/DTS 核心突发类型选择与帧组合 | AC-3/E-AC-3 帧头来自 `ac3_shared`，IEC 61937 帧索引由门面传入。独立写入包无需读包或解码器。通用 MP4 box 核与 fMP4 初始化段骨架复用 `restricted/format_encode` 与 `patented/format_encode`。 |
| `pending_review/dcadsp_v128/`、`takdsp_v128/` | 仅解码 SIMD DSP | DTS / TAK SIMD 核 | 跟随 `pending_review/audio_decode` |

### 5.3 有专利问题与区域例外：`patented/`

| 物理目录 | 方向 | 覆盖格式 | 专利池 / 区域说明 |
| --- | --- | --- | --- |
| `patented/shared/` | 音频双向公共件 | AAC 码表、MPEG-4 Audio Config、AAC-LC ASC/PCE 声道配置、ADTS 头、窗口/PNS 常量 | ASC/PCE 供解码与封装共用 |
| `patented/audio_decode/` | 仅解码 | **AMR-WB 解码**、**AAC-LC + HE-AAC v1/v2（SBR/PS）解码** | AMR-WB 有 VoiceAge 活跃诉讼；HE-AAC v1/v2 美/巴专利至 2027-10/12；AAC-LC 仍被 VIA LA 名义列管 |
| `patented/audio_encode/` | 仅编码 | **AAC-LC 编码**（**零依赖 `audio_decode`**） | VIA LA 计划页仍名义列入 LC，与解码物理分离 |
| `patented/video_decode/` | 仅解码 | **VP9 解码**（无编码器） | Sisvel 第三方 VP9 专利池活跃 |
| `patented/mpeg12_decode/` | 仅解码（区域例外） | **MPEG-1 / MPEG-2 视频解码** | MPEG-1 全球无专利；MPEG-2 除马来西亚个别专利（TS 专利至 2035-09-08）外全球无专利，面向全球市场保守留在 `restricted/` 外 |
| `patented/video_shared/` | 视频双向公共件 | CABAC、H.264/HEVC NAL 解析与 VUI、**H.264 SPS/PPS 与 HEVC VPS/SPS/PPS 参数集解析及 avcC/hvcC extradata 入口**、ITU-T T.35、H264Rbsp、码控 QP 步长 | H.264 / HEVC / AV1 共用；容器读取包可直接依赖而不拉入编解码器 |
| `patented/h264/`、`hevc/`、`av1/` | 双向闭环视频 | **H.264/AVC**（含 `video_encoder`）、**HEVC/H.265**、**AV1** | 活跃池（VIA LA/Access Advance）或第三方池（Sisvel）覆盖双向，且编码器内部闭环复用重构核 |
| `patented/format_shared/` | 容器双向公共件 | HLS ByteRange / AES-128 / IV 公共件 | 供流媒体读/写共用 |
| `patented/format_decode/` | 仅解复用 / 读取 | **HLS**、**MPEG-DASH**（MPD/XML/分片）、**DTS-HD**、**MPEG-PS/VOB 与 MPEG-TS**、**AAC ADTS 与 LOAS/LATM**、FLV 的 H.264/HEVC/AV1/VP9 视频标签、H.264/HEVC 裸流探测、H.264/HEVC 容器参数桥接（首个 SPS 的 profile/尺寸/帧率/SAR）、CENC 读取侧样本解密（`cenc`/`cbc1`/`cens`/`cbcs`） | MPEG-PS 与 TS 归入项目的 MPEG-2 Systems 保守分发范围。FLV 视频标签随所载编码归类 |
| `patented/format_encode/` | 仅复用 / 写入 | **HLS**、**MPEG-DASH**、**MPEG-PS/VOB 与 MPEG-TS**、**AAC ADTS、LOAS/LATM 与 CAF**、AAC 专用 MP4 sample entry、**H.264/HEVC/AV1/VP9 MP4/MKV/WebM 专属复用**、H.264/HEVC/AAC 专用 FLV、Matroska A/V 组合轨的默认 AAC CodecPrivate（**零依赖 `format_decode`**） | 与 `format_decode` 互不依赖 |
| `patented/*_v128/`、`av1_mc_core/` | SIMD / 核心子包 | AAC/HE-AAC、VP9、AV1、HEVC、H.264 的 21 个 SIMD/核心子包 | 分别跟随各自编解码包 |
| `libavcodec/`（根包） | 纯兼容门面 | 仅保留 `still_image/`、`pending_exports.mbt`、`patented_exports.mbt`、`aptx.mbt` 分发与黑盒回归测试（及已下线的 `x264/` 桩） | 无未归类编解码本体 |

H.264、HEVC、AV1、VP9、AAC 以及 H.264/HEVC 音视频组合的 fMP4 初始化段位于 `patented/format_encode`，包括初始化段的 CENC sample entry 和 `pssh`。AAC 的 FLV 标签解析与写入分别位于 `patented/format_decode` 和 `patented/format_encode`。通用 FLV 音频标签写入位于 `restricted/format_encode`，供 ADPCM、FLAC 等音频写入共用。

AAC 的 IEC 61937（S/PDIF）突发包按读写方向放在 `patented/format_decode` 和 `patented/format_encode`，AAC 专用包头规则位于 `patented/format_shared`。AAC 的 Matroska 单音轨写入位于 `patented/format_encode`，与 FLAC、ALAC 等共用的 Matroska 音频序列化位于 `restricted/format_encode`。AC-3/E-AC-3/DTS 核心的 IEC 61937 突发校验、类型选择与帧组合同样按读写方向拆分，落在 `pending_review/format_decode` 和 `pending_review/format_encode`；共用的前导码、载体字序与外层分发仍由完整构建门面负责。

DTS-HD 的 IEC 61937 Type IV 读取、写入和共用包头规则分别位于 `patented/format_decode`、`patented/format_encode` 和 `patented/format_shared`。DTS 核心仍按待核归类，共用帧边界规则位于 `pending_review/shared`。写入包通过完整构建门面取得核心帧信息，可独立于核心解码包编译。

MP4 转 MPEG-TS 的 H.264/HEVC Annex B 重打包、音频流类型选择和 AAC ADTS 配置位于 `patented/format_encode`。HLS 的 MPEG-TS 分片在同一包中复用 Annex B 参数集转换。完整构建门面负责读取 MP4 轨道、提取样本与调度时间戳。

HLS VOD 的资源命名、AES-128 加密、初始化段打包和 M3U8 组装位于 `patented/format_encode`。完整构建门面负责从 MP4 选择样本并生成 TS 或 fMP4 分片，再交给 HLS 写入包。

DASH VOD 的分片索引 `sidx`、资源命名、时间线统计和 MPD 组装位于 `patented/format_encode`。普通及 CENC fMP4 媒体分片也在写入包生成，共用 `styp`、`moof` 和 `mdat` 序列化代码。CENC 按样本执行 AES-CTR 加密并写入 `senc`、`saiz` 和 `saio`。CENC 的读取侧（`schm`/`tenc`/`senc`/`saiz`/`saio` 解析保留在门面 atom 遍历中）样本解密核心位于 `patented/format_decode`。完整构建门面负责读取 MP4、切分轨道样本与传递时间戳。

MP4/MOV 的 AAC AudioSpecificConfig 和 PCE 解析、以及 CAF 的 AAC cookie 提取位于 `patented/format_decode`。通用 MP4 描述符遍历和 CAF 数据块读取由完整构建门面负责。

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
| `libavformat/` 待核容器（oma、aa/aax、游戏与主机容器） | 待核 |
| `cmd/encode-h264`、`encode-hevc`、`encode-av1` | 有专利问题 |
| `cmd/encode-image`、`remux*` | 无专利问题（容器级） |
| `cmd/write-hls`、`write-dash` | 有第三方池主张，见 3.2 |
| `cmd/probe`、`decode-audio`、`extract-frame`、`stream-audio` | 混合，跟随所载编码 |
| `demo/`、`wasm_probe/` | 混合，跟随所含功能 |
| `restricted/` | 独立受限源码树，见第 6 章 |
| `pending_review/` | 待核独立目录树（解/编物理隔离），见 5.2 |
| `patented/` | 有专利独立目录树（解/编物理隔离），见 5.3 |

### 5.5 迁移批次总账（已全部完成）

| 批次 | 内容 | 状态 | 物理落位 |
| --- | --- | --- | --- |
| 1 | 图像全家（PNG/APNG/QOI/PNM/BMP/TGA/PCX/TIFF/DPX/HDR/SGI/SunRaster/GIF/JPEG/MJPEG/JPEG-LS/J2K/DDS）+ WAV 整数 PCM | 已完成 | `restricted/image_{decode,encode}`, `wav_{decode,encode}`, `shared` |
| 2 | FLAC、PCM 家族、MP1/MP2/MP3、Opus、Vorbis | 已完成 | `restricted/audio_{decode,encode}`, `shared` + 5 个 DSP 子包 |
| 3 | G.711/G.722/G.726/G.723.1、GSM、Speex、MACE、通用 ADPCM/DPCM | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `g722_dsp_v128` |
| 4 | ALAC、WavPack、TTA、Shorten、Musepack、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `alacdsp`/`ttadsp`/`mlpdsp`/`lossless_audiodsp` |
| 5 | WMA 全家、MSN Siren、AC-3/E-AC-3、SBC/mSBC、**经典 aptX**、RealAudio 14.4/28.8 | 已完成 | `restricted/audio_{decode,encode}`, `shared` + `sbcdsp`/`wmavoice_tx_simd` |
| 6 | 待核与有专利物理分区（含 aptX HD 解/编拆包、AAC/HE-AAC 解/编拆包、VP9 纯解码） | 已完成 | `pending_review/{shared,audio_decode,audio_encode}`、`patented/{shared,audio_decode,audio_encode,video_decode}` |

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
