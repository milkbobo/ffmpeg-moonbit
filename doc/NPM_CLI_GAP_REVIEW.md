# CLI 与 npm 接入复查清单

本轮重新获取了远端，当前 `master` 和 `origin/master` 均为 `24bac982`，包含这一批功能补齐。重新从当前源码构建 CLI 和浏览器 Wasm，两份二进制与本地候选安装包逐字节一致，候选包中的 JavaScript 入口和 README 也与源码一致。从 npm registry 重新安装 `@milkbobo/ffmpeg.wasm@9.0.7`，并与本地候选 `9.0.8-audit.53` 的实际安装内容比较。registry 的 `latest` 仍指向 `9.0.7`。

| 检查项 | registry 9.0.7 | 本地候选 9.0.8-audit.53 |
| --- | ---: | ---: |
| CLI 帮助中可见的命令 | 11 | 338 |
| Node.js 实际暴露的方法 | 12 | 322 |
| JavaScript 调用的不同 Wasm 操作 | 12 | 333 |
| Wasm `ff_*` 导出 | 13 | 338 |

候选的 338 个 CLI 命令都有分发分支，333 个 JavaScript 调用都有导出。另有加载器使用的 `edition` 和四个已有选项版替代的导出（MP3、MP3 VBR、Ogg Vorbis、SBC）。README 能检索到每个命令和方法名。这一检查覆盖接线和名称，参数文档与实际样本覆盖见下面的清单。CLI 与 JS 入口数量受批量调用、格式别名和返回类型设计影响。

## 已有双端入口的主要补齐项

| 功能 | CLI / npm 入口与已覆盖范围 |
| --- | --- |
| 视频滤镜 | `y4m-filter` / `y4mFilter` 与 `filter-video-frame` / `filterVideoFrame`，覆盖 20 个已迁移滤镜。 |
| 音频滤镜 | `wav-filter` / `wavFilter`，覆盖 116 个滤镜名称，包括多输入、命名多输出、IR/HRIR 和结构化分析结果。 |
| 媒体工具 | `extract-cover` / `extractCover` 支持 Matroska、MP4、FLAC 封面。`remux` / `remux(input, route)` 提供 58 条路线：原有 IVF↔WebM、Ogg Vorbis/Speex/Theora 与 MPEG-1/2→LXF 6 条，加上 52 条既有单格式转换（MJPEG/DV/WAV→LXF，MPEG-1/2/MPEG-4→Matroska，Matroska→M4V/MJPEG/PNG，FLAC/Ogg FLAC/MOV FLAC/Matroska FLAC 互转，Matroska 音频轨提取，ALAC、IMA4 与 PCM 的 CAF/M4A/MOV/AIFF/Matroska/裸流提取）。`dump-packets` / `dumpPackets(input, format)` 支持 IVF、WebM、Ogg（Vorbis/Speex/Theora/FLAC）、MXF OP1a（首流顶层字段及 `streams` 全轨数组，`mxf:N` 按轨道索引选择）与 Matroska（首轨顶层字段及 `tracks` 全轨数组，`codec` 为 Matroska CodecID，`mkv:N` 按 TrackNumber 选择，laced 帧逐一报告且缺时长时 `pts` 为 `null`）。`wav-to-avi` / `wavToAvi` 将整数 PCM（8/16/24/32 位）或 IEEE float32/64 WAV 封装为仅音频 AVI（`pcm_u8`/`pcm_s16le`/`pcm_s24le`/`pcm_s32le`/`pcm_f32le`/`pcm_f64le`，1024 帧 `movi` 块与 `idx1`，可选 `LIST INFO` 标签）。`mjpeg-to-avi` / `mjpegToAvi`、`mpeg4-to-avi` / `mpeg4ToAvi`、`mpeg-to-avi` / `mpegToAvi`、`dv-to-avi` / `dvToAvi` 将 MJPEG、MPEG-4 Part 2、MPEG-1/2、DV 码流复制为仅视频 AVI（`MJPG`/`FMP4`/`mpg1`/`mpg2`/`dvsd`、`00dc` 块与 `idx1`，帧周期由参数或码流头写入 `strh`）；`wav-video-to-avi` / `wavVideoToAvi` 将整数 PCM 或 float32/64 WAV 与上述视频交错封装（视频 `00dc`、音频 `01wb`，可选 `LIST INFO` 标签）。 |
| 音频与容器 | WavPack 标签读写、Ogg Vorbis 质量 1–10，以及 AU、CAF、MOV、WAV/Wave64、Matroska 等新增写入路线。Matroska A_MS/ACM 的 WMA v1/v2、G.711、G.722、G.726、GSM 和多个 ADPCM 变体已有写入与解码入口。受限包新增仅音频 AVI 封装（`wav-to-avi`/`wavToAvi`，PCM u8/s16le/s24le/s32le/f32le/f64le、可选 `LIST INFO` 标签）。 |
| 视频与 MXF | MPEG-1/2 到 LXF、Matroska 的流复制写入和 WMV2 IntraX8 I 帧解码已接入。MXF 已提供 Primer 标签表、结构元数据和 PCM 音轨提取，以及 `dv-to-mxf`/`dvToMxf`、`mpeg2-to-mxf`/`mpeg2ToMxf` 的 DV/DVCPRO、MPEG-2 流复制 OP1a 写入（可选 48 kHz 16/24 位 PCM，NTSC 分块按编辑单元对齐）。 |

重新使用候选安装包跑了 52 条新增 `remux` 路由的接线检查和 47 条真实输入路线、Ogg/MXF/Matroska 分包样本和 Chromium 复验，CLI、Node.js、Chromium 均通过。每条实际 `remux` 路线的输出与对应独立 CLI 逐字节一致，音频路线另比对了 FFmpeg 解码 PCM；FFmpeg framecrc 对 Vorbis（外部样本与 libvorbis 编码）、Theora、Ogg FLAC、MXF 视频与 PCM 双轨以及 Matroska 的 FLAC/Vorbis/PCM/MP3/ALAC/TTA/WavPack 音频轨、MPEG-2/MJPEG 视频轨和双轨样本的包数、时间基、PTS 和大小逐项一致（Matroska WavPack 在容器内为去掉 20 字节 `wvpk` 头的 stripped block，`dumpPackets` 报告容器 payload 大小，FFmpeg demux 后补齐块头，包数/PTS 仍一致）。README 概览中的 Vorbis 固定质量、通用 remux 未接线与 FLV/LXF 聚合说明已与后文逐项对齐。audit.51 候选包新增 `wav-to-avi`/`wavToAvi` 仅音频 AVI 封装的源码级验证（1706/1706，10 组输入含 8/16/24/32 位与 float32/64 WAV，RIFF/`movi`/`idx1` 结构、FFmpeg 识别与解码 PCM 逐字节对照、`LIST INFO` 标签）与安装包 `verify-videofilters51.mjs`（1130/1130）、`run-verify51.mjs` 33 脚本、Chromium `avi51` 复验。audit.52 候选包新增 MJPEG/DV/MPEG-4 Part 2 视频 AVI 与 WAV+视频 AVI 封装的源码级验证（1622/1622，结构/流复制字节/FFmpeg 识别与解码逐字节对照/标签/24 位与 float32 音频/拒绝路径）与安装包 `verify-videofilters52.mjs`（1619/1619）、`run-verify52.mjs` 34 脚本、Chromium `avi52` 复验。audit.53 候选包新增 MPEG-1/2 AVI 封装与 AVI 探针 `mpg1`/`mpg2` 映射的源码级验证（1210/1210，MPEG-1 25fps、MPEG-2 29.97/30fps/4:2:2 与 fixture 的流复制/framecrc/FFmpeg 解码逐字节对照、WAV+MPEG 交错与标签）与安装包 `verify-videofilters53.mjs`（1208/1208）、`run-verify53.mjs` 35 脚本、Chromium `avi53` 复验。其余能力的既有样本记录见[上一轮验收](NPM_CLI_REMAINING.md#本轮工具接入与验证)和[集成审计](NPM_CLI_INTEGRATION_AUDIT.md)。

## 剩余事项

| 优先级 | 漏项 | 当前行为 | 怎么补和验收 |
| --- | --- | --- | --- |
| 高 | npm 正式版内容 | 相对候选，`9.0.7` 少 327 个 CLI 命令和 310 个 JavaScript 方法。受影响的包括大量音视频编解码、容器、滤镜、封面、重封装和分包工具。 | 从白名单源码构建最终 tarball，核对导出与文件，安装候选逐项验证。发布后按精确版本新装，再核对 registry tarball 完整性和三端测试结果。 |
| 高 | npm 发布元数据 | 包内有 `restricted.wasm`，已可通过 `moonrun` 使用。候选的 `homepage` 仍指向旧标签。 | 正式包绑定对应版本的源码标签和手册，并复验安装后的 CLI 命令。 |
| 中 | AVI 其他视频编解码器封装 | 双端已提供 MJPEG、DV、MPEG-1/2 与 MPEG-4 Part 2 的仅视频 AVI（`mjpeg-to-avi`/`mjpegToAvi`、`mpeg4-to-avi`/`mpeg4ToAvi`、`mpeg-to-avi`/`mpegToAvi`、`dv-to-avi`/`dvToAvi`）与 WAV+视频 AVI（`wav-video-to-avi`/`wavVideoToAvi`），支持 `MJPG`/`FMP4`/`mpg1`/`mpg2`/`dvsd`、`00dc`/`01wb` 块与 `idx1`；完整树 `AviMuxer` 可写其他视频轨（如 H.264），但受限包不纳入 H.264/AAC 等专有编解码器，其他视频 AVI 组合未接入。 | 按分发清单核对允许写入的其它视频编解码器与比特流格式，补样本后再双端接线并验证独立工具读取、帧和音频同步。 |
| 中 | MXF OP1a 画面格式 | 受限源码的 CLI 和 JS 已支持 DV/DVCPRO、MPEG-2 流复制及可选 48 kHz PCM。FFmpeg 9.0.3 读取了两种输出，视频码流与输入逐字节一致，MPEG-2 含 B 帧的解码结果一致。 | MJPEG 仍需确认可互操作的 OP1a 映射和参考样本。现有 BMX 的 Avid MJPEG 采用 clip wrapping。 |
| 中 | Ogg Speex 编码 | 可读、解码、重封装及与 Matroska 互转。仓库缺 PCM→Speex 编码器。 | 实现编码器并复用现有 Ogg 路径；以真实语音验收码率、采样率、末尾长度和独立解码。 |
| 中 | LXF、RealMedia 的更多组合 | LXF 已接 PCM、MJPEG、DV、MPEG-1/2 流复制写入及对应的同步封装入口；仍缺 rawvideo 封装，MPEG-1/2 写入与同容器解码的覆盖需单独列。RealMedia 已接 RA144 写入，其余组合涉及缺少编码器或待审的依赖。 | 逐个登记格式与读写方向，先补有受限实现的组合。测试多轨、NTSC 音画同步和 EOF 刷新。 |
| 中 | MPEG-4 Part 2 高级解码 | 常用 SP/ASP 双端已接，GMC 和 studio 等缺底层实现或样本。 | 先准备覆盖目标工具的独立样本，再移植并用 FFmpeg 逐帧比对。 |
| 中 | OMA/FLV 未覆盖组合与分发边界 | OMA 目前支持 ATRAC3、MP3、LPCM、ATRAC3AL 基础层；拒绝 ATRAC3+、ATRAC3PAL、AAC 及加密内容。其它 FLV 视频组合、VP8/VP9 解码、HLS/DASH、MPEG-TS/PS 应结合分发清单核对；IVF/WebM/Matroska 分包与流复制是单独能力。 | 待审组合先登记具体编解码器、容器操作和依赖。对已批准组合加正例，对明确排除的组合保留拒绝测试。 |
| 中 | 全量真实样本验收与防漏 | 本地候选已验证 52 条新增 remux 路由中的 47 个真实输入案例以及 Ogg/MXF/Matroska 分包样本，其他轮次也有样本记录。现有资料还没有覆盖 338 个命令、322 个方法及其 profile 的统一验收表。 | 建立操作×格式/profile×方向的清单，记录输入来源、参数、期望结果及 CLI、Node.js、Chromium 三端结果。加入发布时的入口回归、包内文件差异和精确版本重装检查。 |

相关记录：[上一轮剩余项与实际样本](NPM_CLI_REMAINING.md)、[集成审计](NPM_CLI_INTEGRATION_AUDIT.md)、[格式分发清单](FORMAT_DISTRIBUTION.md)。
