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
| 完整构建可纳入 | 来源明确且与项目分发许可相容的实现。完整 CLI 由 `moon build --target wasm --release --target-dir _build/full` 构建。通用 `libavcodec`、`libavformat` 和播放层，以及 H.264、HEVC、AV1、VP9、AAC、MP3、Opus、JPEG 2000 等功能在这个范围。浏览器 Demo 的单文件版和分包版也使用完整功能。 |
| 受限构建可纳入 | 以 `cmd/restricted` 为入口。当前仓库包清单为 `cmd/restricted`、`libavcodec/still_image`、`libavcodec/pngdsp_v128`、`libavformat/pcm_wav`、`libavutil`。功能范围为 PNG/APNG、QOI、PNM、zlib 和整数 PCM WAV，CLI 的具体读写范围见 [README.md](README.md#本地构建)。外部文件 I/O 使用 `moonbitlang/x/fs`。 |
| 两种构建均不纳入 | 分发条款与本项目不兼容或来源、许可尚未确认的代码、数据及依赖。构建拆包本身无法解决源码分发的许可问题。 |

受限版之外的媒体功能保留在完整构建中。受限版按功能和依赖清单划分，包内文件继续遵循各自的版权与许可证，专利评估另按使用地区和用途进行。

新增或移动代码时，先检查所属包和传递依赖，再决定入口。受限构建允许使用的共享包也要检查，避免通过共享包或同包文件引入清单外的功能。需要扩大受限范围时，同步更新 `moon.pkg`、README 和 CI 包清单。用 `moon build --target wasm --release --target-dir _build/restricted cmd/restricted` 在干净的目标目录验证实际编译范围。
