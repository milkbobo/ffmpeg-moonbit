# FFmpeg 移植源码与编译归类

## 随源码分发的上游声明

- 对直接翻译、复制或改编自 FFmpeg 的代码、汇编和数据表，逐个核对真实来源。记录上游仓库、提交或标签和源文件路径。当前移植基线是 `D:/project/FFmpeg` 的 `n9.0.3`，历史文件按实际来源登记。
- 在对应 MoonBit 文件中保留所使用上游代码的版权持有人、年份、许可、无担保和第三方署名声明。一个移植文件包含多个来源时，保留每个适用来源的声明。记录本项目的修改和日期，移植者署名单独列出。
- 例如，[Matroska 移植](libavformat/matroska.mbt) 中的 FFmpeg 上游声明和 [Adler-32 移植](libavutil/adler32.mbt) 中的 Mark Adler 声明，均随对应源码分发。
- 发布源码时随附 [LICENSE.md](LICENSE.md)、[LEGAL.md](LEGAL.md) 和所有适用的许可证正文。测试样本、生成表和外部依赖也按各自来源及条款核对。现有署名回归检查可运行 `python scripts/check_port_notices.py`。
- 新移植涉及 GPL-only 文件、`nonfree` 组合、额外许可条件或来源不明时，先核对源文件和依赖的实际条款。条款与当前分发方式不兼容，或尚未确认来源与分发依据的内容，留在正式源码发布和两种构建之外。[FFmpeg 许可说明](https://ffmpeg.org/legal.html)

## 完整构建与受限构建

| 归类 | 当前内容和入口 |
| --- | --- |
| 完整构建可纳入 | 来源明确且与项目分发许可相容的实现。完整 CLI 由 `moon build --target wasm --release --target-dir _build/full` 构建。`libavcodec`（纯兼容门面）与 `libavformat`（统一探测/播放/重封装门面）汇总 `restricted/`、`pending_review/` 与 `patented/` 三棵目录树。浏览器 Demo 的单文件版和分包版也使用完整功能。 |
| 受限构建可纳入 | 源码物理集中在 `restricted/`，按介质与方向拆分为 `image_{decode,encode}`、`audio_{decode,encode}`、`wav_{decode,encode}`、`format_{shared,decode,encode}`、`shared` 及配套 SIMD DSP 子包，读取包与写入包互不依赖。`restricted/cmd/restricted` 是快照的独立入口，`cmd/restricted` 兼容原有本地构建命令。具体方向及公开资料见 [格式分发清单](doc/FORMAT_DISTRIBUTION.md)。 |
| 待核目录（`pending_review/`） | 证据不足、存在立场冲突或涉及 DRM 审查的格式。编解码按方向隔离，容器读取与写入分别位于 `format_decode`、`format_encode`。AC-3/E-AC-3 帧头解析位于 `ac3_shared`，IEC 61937 写入包接收完整构建门面提供的帧索引。待核目录默认排除在受限快照之外。 |
| 有专利目录（`patented/`） | 活跃许可计划、第三方池主张或尚未满足中美迁移条件的实现：`shared`/`audio_decode`/`audio_encode`（AMR-WB、AAC/HE-AAC 解/编分离，AAC ASC 与封装共享）、`video_decode`（VP9）、`mpeg12_decode`（MPEG-1/2 共用解码包）、`video_shared`/`h264`/`hevc`/`av1`、以及 `format_{shared,decode,encode}`（HLS/DASH、MPEG-PS/VOB/TS、AAC ADTS/LOAS、AMR 存储格式与 DTS-HD IEC 61937 Type IV 按读写分离，另含 AMR 3GP 与 AAC CAF 写入和专用视频封装）。 |
| 两种构建均不纳入 | 分发条款与本项目不兼容或来源、许可尚未确认的代码、数据及依赖。构建拆包本身无法解决源码分发的许可问题。 |

## 新增功能的分类

1. 目录归类只核查 **美国和中国大陆**。按格式及 profile、方向和用途登记，分别核对相关专利权项及源码版权在两地的状态与期限。探测／解封装、解码、编码／封装及容器所载编解码分别登记，并记录源码许可证、依赖、公开依据和审查日期。
2. 查阅 [格式分发清单](doc/FORMAT_DISTRIBUTION.md)。待核功能迁入受限目录前，应确认两地相关专利权项和所迁源码版权都已到期。任一项缺少依据时继续待核。源码许可与项目相容的待核功能可以保留在完整版。其他地区的情况可以作为背景记录。
3. 按包放置受限实现。解码及解封装放入读取包，编码及封装放入写入包；两边只共享经过审查的数据结构与基础算法。读取包和写入包互不依赖，受限包的仓库内传递依赖全部位于 `restricted/`。某格式只通过解码审查时，只引入该格式的读取实现及必要依赖。专用容器代码也按方向归类，例如 fMP4 的编码专用初始化段，以及 FLV 和 IEC 61937 的 AAC 读写。AAC 专用包头规则放在同级 `format_shared`，通用容器序列化可独立保留在 `restricted/format_encode`。
4. 扩大受限范围时，同时更新格式记录、`moon.pkg`、[源码白名单](restricted/source-files.txt) 和 [编译包白名单](restricted/compiled-packages.txt)。从独立源码快照执行 `moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted`，核对实际源码与 `.core` 产物。CI 白名单检查负责构建范围，市场审查负责分发结论。
   检查受限包内的专用路径时，也要看源码中的包头解析、访问单元处理、封装和 SIMD 辅助函数。Opus 写入和包解析的落位见[格式分发清单](doc/FORMAT_DISTRIBUTION.md#52-待核目录pending_review排除在受限快照外)。
5. 为每次分发使用已审查的源码快照及其 Git tag。精简版从 `restricted/` 快照编译 WASM 发 npm 并核对压缩包清单；完整版仅发源码，构建验证产生的 Wasm、二进制和中间文件留在本地或 CI 构建目录。[发布政策](LICENSE.md#distribution-policy--发布政策)

跨容器重封装时，统一门面负责读取输入并选择样本，目标写入包负责目标格式的专用打包。例如，MP4 转 MPEG-TS 与 HLS 分片共用 `patented/format_encode` 的 H.264/HEVC Annex B 参数集转换。


## npm 发布功能范围

npm 发布目标覆盖符合中美专利及版权审查条件的全部已实现功能，包括视频和音频编解码、图像、容器、滤镜和工具。为用户提供可运行的 JavaScript 或 CLI 入口，并为每项功能记录输入输出、参数、示例、支持范围和限制。源码快照中的库还需要接线、打包和验证，才能计入 npm 可调用功能。按格式、profile、方向及依赖核对分发清单，并对未完成的接线和验证如实记录。

发布前逐项对照功能清单、npm 导出、CLI 帮助、实际构建产物、用法和测试。按格式核对解码、编码和容器方向，记录尚未接线的项目。源码存在和构建成功不能代替可调用接口的验证，发布说明须明确当前缺口。
