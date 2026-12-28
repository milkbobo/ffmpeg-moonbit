# MoonFFmpeg

用 MoonBit 从零移植 FFmpeg n9.0.3 的核心媒体处理能力，主要面向 WebAssembly。项目可以探测媒体信息、解码与编码音视频、处理图像、转封装容器，并提供与 ffprobe/ffmpeg 兼容的命令行入口和统一播放门面。精简版以预编译 WASM 发布到 npm，完整版只提供源码；两种形态共用这份 README。

## 项目目标

- 以 MoonBit 为主要实现语言，保持纯 MoonBit 源码、可构建、可测试；
- 覆盖常用媒体处理路径：探测、解码、编码、滤镜、重封装、HLS/DASH 打包与浏览器播放；
- 同时提供库 API（`libavcodec` / `libavformat` / `libavutil` / `libavfilter` 等）和可运行 CLI（`cmd/*`）；
- 完整版仅以源码发布，精简版编译为 WASM 发布到 npm，并遵守 LGPL-2.1-or-later 与上游 FFmpeg 的许可证和署名要求。

当前上游对标基线为 FFmpeg 官方 `n9.0.3`（<https://github.com/FFmpeg/FFmpeg/releases/tag/n9.0.3>）。历史章节中的 `n9.0.2` 记录仅作历史参考，不再作为现行迁移依据。

需要 MoonBit 工具链，`moonc` 版本不低于 `1.0.0-rc3`。SIMD 实现使用 `moonbitlang/core/simd`，各包在 `moon.pkg` 中通过 `"allow-experimental-packages"` 显式声明依赖。

开发与验证所用的版本组合：

| 组件 | 版本 | 记录位置 |
| --- | --- | --- |
| `moon` / `moonrun` | `0.1.20261218`（2026-12-18） | 当前验证环境 |
| `moonc` | `v1.0.0-rc3+59b6157b9`（2026-12-22） | 当前验证环境 |
| `moonbitlang/x` | `0.5.9` | `moon.mod`（精确版本） |

`moon` 没有依赖锁文件，版本由 `moon.mod` 里的精确版本号固定；工具链本身也没有版本 pin 字段，需要复现构建时请对照上表。

## 安装

### 安装 MoonBit 工具链

按官方文档安装 MoonBit（`moon`、`moonc`、`moonrun`）：

```sh
curl -fsSL https://cli.moonbitlang.com/install/unix.sh | bash
# Windows 见 https://www.moonbitlang.com/download/
moon version --all
```

确认 `moonc` 不低于 `v1.0.0-rc3`。

### 作为 Mooncakes 依赖使用

模块已发布到 mooncakes.io：<https://mooncakes.io/docs/milkbobo/ffmpeg-moonbit>。

在已有的 MoonBit 模块中执行：

```sh
moon add milkbobo/ffmpeg-moonbit
```

然后在目标包的 `moon.pkg` 中按需导入，例如：

```moonbit
import {
  "milkbobo/ffmpeg-moonbit/libavformat" @avf,
  "milkbobo/ffmpeg-moonbit/libavutil" @avutil,
}
```

精简版（不含 H.264/HEVC/AV1/VP9/AAC/Opus/AC-3）的 npm 包为 [`@milkbobo/ffmpeg.wasm`](https://www.npmjs.com/package/@milkbobo/ffmpeg.wasm)，浏览器调用说明见 `restricted/browser/README.md`。

### 从源码构建

```sh
git clone https://github.com/milkbobo/ffmpeg-moonbit.git
cd ffmpeg-moonbit
moon update
moon check --target wasm
moon build --target wasm --release --target-dir _build/full
```

完整版只提供源码，构建产物不随仓库发布；精简版构建命令见[本地构建](#本地构建)。

## 最小可运行示例

`examples/minimal` 是一个使用公开 API 的最小可运行示例，读取并探测媒体文件，并可选地重封装：

```sh
moon run --target wasm examples/minimal -- demo/sample.mp4
moon run --target wasm examples/minimal -- demo/sample.mp4 --remux matroska /tmp/sample.mkv
```

第一条命令输出 `demo/sample.mp4` 的 JSON 探测结果（`format` 与 `streams`），第二条命令把它重封装为 Matroska。示例源码见 [`examples/minimal/main.mbt`](examples/minimal/main.mbt)，更多用法见 [`examples/README.md`](examples/README.md)。CI 会在每次提交时运行这个示例。

## 测试与持续集成

- `moon check --target wasm` 检查所有 MoonBit 包；
- `moon test --target wasm -p <package>` 运行指定包测试；`scripts/_run_pkg_tests.sh` 与 `scripts/_run_libavcodec_tests.sh` 用于分批运行完整测试集；
- GitHub Actions 工作流 [`.github/workflows/moonbit.yml`](.github/workflows/moonbit.yml) 在 push、pull request 和手动触发时执行检查、构建（含受限版独立快照构建）、测试、浏览器 Demo 测试、`libavcodec` 黑白盒测试，以及最小示例冒烟测试。

## 两种发布形态

本仓库同时对应两种发布物，共用这份 README。

| 形态 | 发布物 | 编解码器 |
| --- | --- | --- |
| 精简版 | 从 `restricted/` 源码编译的 WASM，发布到 npm | 不含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 等 |
| 完整版 | 仅源码，不提供编译产物 | 含本仓库移植的全部编解码器 |

npm 正式版 [`@milkbobo/ffmpeg.wasm@9.0.8`](https://www.npmjs.com/package/@milkbobo/ffmpeg.wasm/v/9.0.8) 对应 [`lite-9.0.8`](https://github.com/milkbobo/ffmpeg-moonbit/tree/lite-9.0.8)。下表列出的近期功能已接入精简版源码，使用时请从当前源码构建。 [本地构建](#本地构建)

## 近期进度

| 功能 | 当前源码 |
| --- | --- |
| FFV1 无损视频 | 支持 Matroska FFV1 解码、整数 Y4M 编码，以及 v4 浮点和 RGGB Bayer 裸帧编码。CLI 提供 `ffv1-y4m-to-mkv`、`ffv1-raw-to-mkv` 和 `ffv1-decode-frames`，JavaScript 提供对应方法。范围编码可启用两遍模式。 |
| LXF 原始视频 | Tag 7 ARGB8888 可在 25 fps 下封装，可选交错写入 48 kHz PCM WAV。提取时提供原始宽高，像素和 alpha 字节原样返回。CLI 提供 `argb-to-lxf` 和 `lxf-decode-argb-frames`。 |
| MXF OP1a | 精简版支持 DV/DVCPRO、MPEG-2 码流写入和可选的 48 kHz 16/24 位 PCM。MPEG-2 索引保留 B 帧的呈现顺序。 |
| Ogg Speex 与 MPEG-4 Part 2 | Ogg Speex 支持 8/16/32 kHz 单声道和立体声 CBR 编码。MPEG-4 Part 2 解码新增 1/3 点 GMC 和 8/10 位 Studio 子集。 |

FFV1 浮点和 Bayer 样本、LXF ARGB 样本均已做 CLI、Node.js、Chromium 对拍，并用 FFmpeg 9.0.3 核对解码或解复用输出。 [CLI 与 JavaScript 用法](restricted/browser/README.md) · [剩余缺口](doc/NPM_CLI_GAP_REVIEW.md)

## 五分钟上手

在仓库根目录执行。仓库自带的 `demo/sample.mp4` 是一段 4 秒的 H.264 + AAC 样片。以下命令使用完整构建。精简版 WASM 不含 H.264、AAC，无法解这个样片的音视频轨。

```sh
moon run --target wasm cmd/probe -- -show_format -show_streams demo/sample.mp4
moon run --target wasm cmd/probe -- -show_entries stream=codec_name,width,height,sample_rate -of json demo/sample.mp4
moon run --target wasm cmd/extract-frame -- demo/sample.mp4 --format rgb24 --scale 96:54 --output frame.rgb
moon run --target wasm cmd/encode-image -- png rgb24 96 54 frame.rgb frame.png
moon run --target wasm cmd/decode-audio -- demo/sample.mp4 --output audio.wav --rate 48000
moon run --target wasm cmd/remux -- demo/sample.mp4 --output rewritten.mp4
```

以上命令会显示媒体信息，生成一张 PNG、48 kHz WAV 和重写后的 MP4。`remux` 也可将 H.264/HEVC MP4 换封装为 MPEG-TS 或 Matroska（纯音频 AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 亦可换封装为纯音频 Matroska，纯音频单音轨 AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 也可重写为纯音频 MP4，H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 也可重写为 MP4（VP9 由规范化 vpcC 字段重建，默认 BT.709 色彩字段），H.264/HEVC/VP9/AV1 的纯视频 MP4 也可原地重写为纯视频 MP4，纯音频 AAC-LC/AC-3/E-AC-3/Opus 的 MP4 亦可换封装为纯音频 MPEG-TS，纯音频 AAC/AC-3/E-AC-3/MP3/Opus 的 MPEG-TS 也可重写为纯音频 MPEG-TS），将 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 的 Matroska/WebM 换封装为 MPEG-TS（纯音频 AAC/AC-3/E-AC-3/MP3/Opus 的 Matroska/WebM 亦可），纯音频 AAC/AC-3/E-AC-3/MP3/Opus/Vorbis/FLAC 的 Matroska/WebM 也可换封装为 Matroska，将 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 的 MPEG-TS 换封装为 Matroska（纯视频 H.264/HEVC 或纯音频 Opus/AAC/AC-3/E-AC-3/MP3 的 MPEG-TS 亦可），将 H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3 的 Matroska/WebM 换封装为 MP4（纯音频 AAC/Opus/MP3/AC-3/E-AC-3 或纯视频 H.264/HEVC/VP9/AV1 的 Matroska/WebM 亦可），将 H.264/HEVC + AAC/MP3/Opus（Opus 为 Enhanced FLV）的 FLV（或纯音频 AAC/MP3/Opus 的 FLV）换封装为 MP4、Matroska 或 MPEG-TS（VP9/AV1 + Opus 的 Enhanced FLV 还可换封装为 MP4 或 Matroska；纯视频 H.264/HEVC/VP9/AV1 的 FLV 还可换封装为 MP4 或 Matroska，MP4 不保留 onMetaData 标签），FLV 也可原地重写为 FLV（H.264/HEVC/VP9/AV1 + AAC/MP3/Opus、纯音频 AAC/MP3/Opus 或纯视频 H.264/HEVC/VP9/AV1），将 H.264/HEVC + AAC/MP3/Opus 的 MPEG-TS 换封装为 FLV（Opus 为 Enhanced FLV），纯音频 AAC/MP3/Opus 的 MP4、Matroska 或 MPEG-TS 也可换封装为纯音频 FLV（Opus 为 Enhanced FLV），将 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 的 MPEG-TS 换封装为 MP4（纯视频 H.264/HEVC 或纯音频 Opus/AAC/AC-3/E-AC-3/MP3 的 MPEG-TS 亦可），将 VP9/AV1 + Opus/Vorbis 的 MP4、Matroska/WebM 或 Enhanced FLV（VP9/AV1 + 可选 Opus，纯音频 Opus 的 MP4 或 Enhanced FLV 亦可）换封装为 WebM，也支持把 Ogg Opus/Vorbis 音频换封装为 WebM 或 Matroska，Ogg Opus 音频还可换封装为 MP4、纯音频 MPEG-TS 或纯音频 Enhanced FLV；MP4 或 Matroska 的 H.264/HEVC/VP9/AV1 + AAC/MP3/Opus 还可换封装为 FLV（Opus 与 VP9/AV1 写 Enhanced FLV：VP9/AV1 序列头带 vpcC/av1C）；H.264 + AAC/MP3 或纯视频 H.264 的 MP4、Matroska/WebM、MPEG-TS 或 FLV 还可换封装为 AVI（纯音频 AAC/MP3 的 MP4、Matroska/WebM、MPEG-TS 或 FLV 亦可换封装为纯音频 AVI）；AVI 本身也可原地重写为 AVI（H.264 + 可选 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，保留 INFO 标签、视频 fourcc 与帧率）；AVI 的 H.264 + AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3 也可换封装为 MP4、Matroska、FLV 或 MPEG-TS；纯音频 Opus 的 MP4、Matroska/WebM、Enhanced FLV 或 MPEG-TS 也可换封装为 Ogg Opus（Ogg Opus 本身也可重写；保留 pre-skip、输入采样率与呈现长度，评论标签不保留）。纯音频 Vorbis 的 Matroska/WebM 或 Ogg Vorbis 也可换封装为 Ogg Vorbis（Ogg Vorbis 本身也可写回；保留识别/评论/Setup 三头、评论标签、包载荷与呈现长度，仅支持单声道/立体声）。原生 FLAC 文件、纯 FLAC 音轨的 Matroska 或 Ogg FLAC 也可换封装为 Ogg FLAC（Ogg FLAC 本身也可写回；保留 STREAMINFO、元数据块与评论标签、码流帧与呈现长度），Ogg FLAC 音频还可换封装为 Matroska（保留 STREAMINFO 与元数据块）。MP4 → Matroska 支持 H.264/HEVC 视频与可选 AAC/Opus/MP3/AC-3/E-AC-3 音频；WebM 输出支持 VP9/AV1 视频与可选 Opus/Vorbis 音频，纯音频也支持 Opus 与 Vorbis。通过 `write-hls` 和 `write-dash` 打包 HLS 和 DASH。视频文件转码、裁剪和拼接可在下方的浏览器 Demo 中试用。

## 本地构建

| 构建 | 命令 | 产物与用途 |
| --- | --- | --- |
| 完整 | `moon build --target wasm --release --target-dir _build/full` | `_build/full/wasm/release/build/cmd/` 下各 CLI 的 Wasm，包含常见音视频编解码、封装和图像处理。仅本地构建，不随项目发布 |
| 受限（精简版） | `moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted` | `_build/restricted/wasm/release/build/restricted/cmd/restricted/restricted.wasm`，即发布到 npm 的精简版 WASM，使用下表的显式功能清单 |
| 浏览器 Demo | `bash scripts/build_demo.sh --split` | `demo/wasm/` 下的五个 WasmGC 模块，按需加载 |
| 浏览器单模块 | `moon build --target wasm-gc --release demo/api restricted/browser` | 生成完整 `api.wasm` 和受限 `browser.wasm`，两者使用同一个加载器。 [浏览器调用说明](restricted/README.md#浏览器-wasm) |

受限入口的仓库源码集中在 `restricted/`，图像和 PCM WAV 的读写分属独立包。CI 从受限源码白名单导出快照后构建，精简版 npm 包由这份快照编译。完整构建提供通用 `libavcodec`、`libavformat` 与播放层，覆盖 H.264、HEVC、AV1、VP9、AAC、MP3、Opus、JPEG 2000 及 MP4、MKV、MPEG-TS 等功能，只在本地产出，不随项目发布编译产物。

| 功能 | 受限命令 | 独立 MoonBit 包 |
| --- | --- | --- |
| PNG、QOI | 探测、导出原始像素、用原始像素编码 | `restricted/image_decode`、`restricted/image_encode` |
| PNM（PBM、PGM、PPM、PAM） | 探测、导出原始像素 | `restricted/image_decode`，`restricted/image_encode` 提供库级写入 |
| APNG 与 zlib | PNG 兼容的默认图像可作为 PNG 读取 | `restricted/image_decode`、`restricted/image_encode` 提供动画及压缩格式的库级读写 |
| RIFF/WAVE 整数 PCM | 探测、提取原始采样、将采样写成 WAV，支持 8/16/24/32 位，格式标签为 1 | `restricted/wav_decode`、`restricted/wav_encode` |

直接运行受限产物，或使用 `moon run --target wasm restricted/cmd/restricted --` 调用同样的子命令。下例使用快速上手生成的图片和 WAV。

```sh
moonrun _build/restricted/wasm/release/build/restricted/cmd/restricted/restricted.wasm probe frame.png
moonrun _build/restricted/wasm/release/build/restricted/cmd/restricted/restricted.wasm decode audio.wav audio.pcm
moonrun _build/restricted/wasm/release/build/restricted/cmd/restricted/restricted.wasm encode-wav 1 48000 16 audio.pcm roundtrip.wav
```

受限构建的技术范围及编解码方向见[格式分发清单](doc/FORMAT_DISTRIBUTION.md)。目录迁移核查美国和中国大陆两地的相关专利及源码版权。精简版 WASM 由受限构建产出并发布到 npm；完整构建只在本地产出，不随项目发布编译产物。发布形态与专利说明见文末。

## 编解码支持范围

当前源码中主要格式的支持范围如下。

| 格式 | 解码 | 编码 |
| --- | --- | --- |
| H.264、HEVC（H.265） | 已实现 I/P/B 帧；H.264 支持裸 Annex B（`.h264`/`.264`/`.avc`）探测、按访问单元分包和抽帧 | 已实现，可输出 MP4 |
| AV1 | 已实现关键帧、帧间帧及 film grain 等工具 | 已实现关键帧、帧间帧、多参考帧、per-SB 64x64/32x32 分割与 NEARMV 栈复用，目标码率控制待实现 |
| MPEG-1/2 视频 | 已实现 8 位 4:2:0/4:2:2/4:4:4、帧/场图像、I/P/B。裸流（`.m1v`、`.m2v`）、MPEG-PS/VOB、MPEG-TS、AVI 和逐帧封装的 MPEG-2 MXF OP1a 可直接播放和抽帧 | 已实现 MPEG-2 8-bit 4:2:0 逐行 I/P 编码（`cmd/encode-mpeg2 --gop N`，P 帧为零运动矢量、跳宏块和帧内刷新，无 B 帧与运动估计，输出裸 `.m2v`）；封装器可原样写入已有码流 |
| H.261 | 已实现 QCIF/CIF、I/P 帧、半像素运动补偿与环路滤波 | 已实现 QCIF/CIF 8-bit 4:2:0 I/P 编码（`restricted h261-encode`，GQUANT 1..=31，支持 DC 8-bit 编码、run-level AC 与 escape；P 帧为零运动残差编码/运动补偿跳过宏块，支持 `GOP` 指定 I 帧间隔；无运动估计、B 帧与环路滤波控制） |
| H.263 / FLV1（Sorenson Spark） | 已实现基线 H.263 与 FLV1 8-bit 4:2:0（I/P 帧、半像素运动补偿、UMV、modified quant、loop filter；不含 OBMC/4MV、AIC、PB/B 帧） | 未实现 |
| Cinepak / QTRLE / RPZA / SMC / MSRLE / MSVideo1 / TSCC / 8BPS | 已实现 Cinepak（v1/v4）、QuickTime Animation（1/2/4/8/16/24/32 bpp）、RPZA、SMC、Microsoft RLE、Microsoft Video 1、TechSmith TSCC/Camtasia（zlib）、QuickTime 8BPS，输出 rgb24；MOV `ctab` 与 AVI BITMAPINFOHEADER 的调色板/位深传入解码器 | 未实现 |
| MPEG-4 Part 2 Visual（DivX/Xvid） | 支持常用 SP/ASP I/P/B 帧、MPEG/H.263 量化、帧内 DC/AC 预测、半像素和四分之一像素运动补偿、B 帧 direct、1/3 点 GMC，以及 8/10 位 Studio DPCM/IDCT 子集。数据分区、RVLC、形状编码、可伸缩编码和错误隐藏待补。 | 未实现 |
| FFV1 | 支持版本 0/1/2/3/4、整数 YUV/RGB 和 v4 浮点、RGGB Bayer。 | 支持版本 1/3/4、两遍范围编码和 Matroska 写入。Y4M 用于整数输入，浮点和 Bayer 用裸帧输入。 |
| Ut Video | 支持经典 8-bit（`ULY0`/`ULH0`/`ULY2`/`ULH2`/`ULY4`/`ULH4`/`ULRG`/`ULRA`）、Pro 10-bit（`UQY0`/`UQY2`/`UQRG`/`UQRA`）与打包 8-bit（`UMY2`/`UMH2`/`UMY4`/`UMH4`/`UMRG`/`UMRA`）解码，覆盖 none/left/gradient/median 预测、逐行/隔行恢复与 RGB 平面去相关；AVI 经统一 `MediaFile::open` 与受限 `decodeAviFrames` 播放。 | 未实现 |
| HuffYUV / FFVH | 支持 `HFYU`（HuffYUV）与 `FFVH`（FFmpeg HuffYUV）v0–v3 解码：经典 12/16/24/32 bpp，8–16 bit 平面 YUV/Gray/RGB/Alpha（按 FFmpeg 9.0.3 像素格式映射），LEFT/PLANE/MEDIAN 预测、逐行/隔行恢复与 context 动态 Huffman 表。AVI 经统一 `MediaFile::open` 与受限 `decodeAviFrames` 播放。 | 未实现 |
| Apple ProRes | 支持标准 ProRes（`apco`/`apcs`/`apcn`/`apch`/`ap4h`/`ap4x`）解码：10/12-bit 4:2:2/4:4:4、8/16-bit alpha、逐行与隔行，MOV 经完整版 `MediaFile::open` 播放。位于 `patented/prores_decode`，不进入受限快照；不含 ProRes RAW 与编码器。 | 未实现 |
| Flash Screen Video（FlashSV v1/v2） | 支持 FLV 视频轨 FlashSV v1（codec id 3）与 FlashSV v2（codec id 6）解码，输出 `bgr24`：v1 块 zlib、v2 块差分、默认调色板/15-bit hybrid 以及 keyframe 块历史字典 `zlibprime_prev`，经统一 `MediaFile::open` 播放。不含 `zlibprime_curr`、自定义调色板与编码器。 | 未实现 |
| DV / DVCPRO（DV25/DV50/DV100） | 已实现 FFmpeg 全部 9 个 DV profile：8-bit yuv411p/yuv420p/yuv422p，含 2x4x8 IDCT 与跨块/跨宏块 DV 位流池；错误隐藏重试未实现 | 未实现 |
| Theora / On2 VP3 | 已实现 8-bit Theora（yuv420p/yuv422p/yuv444p）与 VP3（版本 0/1，yuv420p）：识别/Setup 头、Huffman/量化/环路滤波表、Hilbert 块映射、DC 预测、半像素 MC 与 golden/last 参考帧；支持 Matroska `V_THEORA`/`V_VP3` 与 AVI VP3，支持 Ogg/Theora 视频解复用、播放、Ogg 封装写入（`OggTheoraMuxer`）与 `MediaFile::seek` 关键帧定位；同一 Ogg 文件内的 Theora 视频与 Vorbis/Opus/FLAC/Speex 音频可多流播放（`Source::OggAv`，按时间戳合并音视频包、分别定位视频关键帧与音频包）；未实现 VP4 与 10-bit Theora | 未实现 |
| MSMPEG4 v1/v2/v3、WMV7（WMV1）、WMV8（WMV2） | 已实现 8-bit 4:2:0 I/P、DC/AC 预测、半像素与 WMV2 mspel 运动补偿、WMV2 8x4/4x8 ABT 与可选环路滤波；支持 AVI/MOV/Matroska 标签与 Matroska VfW extradata，未实现 WMV2 IntraX8 | 未实现 |
| RealVideo 1.0–4.0（RV10 / RV20 / RV30 / RV40） | 已实现 8-bit 4:2:0 RV10（v1/v3 DC）、RV20（AIC、modified quant、H.263 环路滤波、B 帧 direct/双向预测、RPR）与 RV30/RV40（rv34：16x16/4x4/8x8 DC 帧内预测与 AIC 模式 VLC、I/P/B、16x16/16x8/8x16/8x8 分区、B direct/前向/后向/双向与加权预测、RV30 三分像素与 RV40 四分之一像素 MC、RV30 weak / RV40 adaptive 环路滤波、RPR）；支持 RealMedia 切片表与 AVI/MOV/Matroska 标签，未实现 RV10 OBMC、4MV 与 PB 帧 | 未实现 |
| VP9 | 已实现 Profile 0–3 | 未实现 |
| MJPEG、PNG/APNG | 已实现，MJPEG 支持部分格式 | 已实现 8 位 baseline MJPEG，以及 8/16 位 PNG 和全画幅 APNG |
| AAC | 裸 ADTS（`.aac`、`.adts`）、MPEG-TS、WAV、Wave64 和 IEC 61937 支持播放单原始数据块的 AAC-LC 和 HE-AAC v1/v2。MP4、CAF 和 Matroska 支持 AAC-LC。裸 LOAS（`.loas`、`.latm`）、WAV 标签 `0x1602` 和 MPEG-TS 类型 `0x11` 支持 AAC-LC LATM | 支持 AAC-LC 编码和 MP4、CAF、Matroska、FLV、ADTS、LOAS 及 MPEG-TS 导出，可将连续 ADTS 帧重封装为 `.spdif` |
| AMR-NB / AMR-WB | 已实现：裸 `.amr`/`.awb` 流与 3GP/MP4 中的 `samr`/`sawb` 轨（单声道；多声道与 SID 舒适噪声帧不支持）。对 FATE 的 17 个样本，AMR-NB 与 FFmpeg 自带浮点解码器的偏差不超过 2 LSB，AMR-WB 不超过该解码器自身的偏差 | 编码器未实现；支持将已编码 AMR-NB/AMR-WB 帧封装写入 RFC 3267 裸 `.amr`/`.awb` 与 3GPP `.3gp`（`ftyp` `3gp4` + `samr`/`sawb` + `damr`） |
| MPEG 音频 Layer I/II/III | 支持裸 MP1、MP2、MP3、MPEG-TS 音轨（PMT 类型 `0x03`、`0x04`）和 IEC 61937 音频（裸 `.spdif`、WAV、Wave64）。裸 MP3 读取 Xing/Info 中的 LAME 延迟与填充信息，导出 PCM 时裁掉首尾填充 | 支持 MP2 和 MP3 编码：MP3 可导出带 Xing/Info 帧（含 LAME 延迟与填充）和可选 ID3v2.3/2.4 标签、封面、ID3v1 尾标签的 `.mp3` 文件，MP2 导出为裸流；MP1、MP2 和 MP3 连续帧可重封装为 `.spdif` |
| FLAC | 支持原生 `.flac`、WAV 和 Wave64（标签 `0xF1AC`）的逐帧解复用与 CRC 校验（含 `PICTURE` 封面与 Vorbis 评论读取），也支持 Ogg、MP4 和 Matroska 等容器内的 FLAC 音轨解码 | 支持原生 `.flac` 容器封装写入（`FlacMuxer` / `DecodedAudio::to_flac`，含 `STREAMINFO` 回填、`VORBIS_COMMENT`、内嵌 `PICTURE` 封面、`SEEKTABLE` 与 `PADDING`，经 FFmpeg 9.0.3 验证无损逐字节一致），也可导出 16/24/32 位 CAF、Ogg、WAV、Wave64、MP4 和 Matroska FLAC |
| ALAC | 支持 MP4、CAF 和 Matroska 解码 | 支持 16/24/32 位单声道或立体声 MP4、CAF 和 Matroska 导出 |
| Opus | 支持 Ogg 和 MPEG-TS 中的单声道、立体声及标准多声道映射，保留 5.1、7.1 的 WAV 声道布局。支持 WebM 和 Matroska 回读 | 支持单声道和立体声编码，导出 Ogg、CAF、WebM、Matroska 或 MPEG-TS；支持 Opus-in-MP4 写出（`Mp4OpusMuxer`，dOps pre-skip 与 `edts`/`elst` 精确裁剪）与 Ogg Opus 换封装为 MP4/WebM/Matroska |
| APE（Monkey's Audio） | 支持读取 v3.80–3.99 文件及解码 | 未实现 |
| TTA（True Audio） | 支持未加密的原生 `.tta`，8/16/24 位无损解码，可校验文件头、寻址表和压缩帧的 CRC | 支持写入 8/16/24 位原生 `.tta` |
| TAK（Tom's lossless Audio Kompressor） | 支持原生 `.tak` 的 16 位单声道和立体声无损解码，可校验元数据、帧头与帧负载 CRC；FATE `luckynight-partial.tak` 与 FFmpeg PCM 逐字节一致 | 未实现 |
| WMA v1/v2 | 支持从 ASF/WMA 与 Microsoft xWMA（`.xwm`）文件解码 | 已实现编码器，可写入 ASF 容器的 `.wma` 文件（元数据写入内容描述和扩展内容描述对象），文件与 FFmpeg 9.0.3 逐字节一致 |
| WMA Pro | 支持从 ASF/WMA、WAV（标签 0x0162）与 Microsoft xWMA（`.xwm`）解码；对 FATE 的立体声与 5.1 样本，输出与参考 PCM 的偏差不超过 1 LSB | 未实现 |
| WMA Lossless | 支持 ASF/WMA 与 WAV（标签 0x0163）中的 16/24 位单声道和立体声解码，覆盖跨包 reservoir、CDLMS/MCLMS、AC filter、V3RTM 与 EOF 延迟帧；4 份 FATE 样本及 WAV 重封装样本与 FFmpeg PCM 逐字节一致 | 未实现 |
| WMA Voice | 支持 ASF/WMA 与 WAV（标签 `0x000A`）中的 8/16 kHz 单声道解码，覆盖跨包 superframe cache 与 EOF 冲刷；3 份 FATE CBR 样本的完整 PCM 与**默认 ffmpeg（AVX2 SIMD FFT）逐字节一致**，其中 FFT-64 由 `wmavoice_tx_simd/` 按 lane 转写上游 AVX2 codelet（含融合 FMA） | 未实现 |
| MSN Siren | 支持 WAV 标签 `0x028E` 的 16 kHz 单声道解码；FATE `msnsiren2.wav` 完整 PCM 与 FFmpeg 9.0.3 的最大差异为 1 LSB。标准 Siren 解码核心已提供，VIVO 容器已接入 | 未实现 |
| Vivo（`.viv`） | 支持 Vivo v1 的单声道 G.723.1 音轨与 v2 的单声道 Siren 音轨：文本头解析、type 3/4 音频包按序列与奇偶聚合；probe 与 packet 的 `pts`/`pos`/`size`/`duration` 对齐 FFmpeg | 未实现 |
| G.723.1 | 支持裸 `.tco`/`.rco`、WAV（标签 `0x0042` / `0x0111` / `0xA100`）与 Vivo v1 的 6.3k/5.3k 单声道解码，含 SID/DTX、丢帧隐藏和基音/共振峰后置滤波（默认开，可关）。FATE 的 8 条 `.tco` 流在两种 postfilter 口径下的完整 PCM 与 FFmpeg 9.0.3 逐字节一致，三个容器端到端同样一致 | 未实现 |
| DTS | 支持裸 `.dts`、`.spdif`、Matroska、MPEG-TS/M2TS、WAV 和 Wave64 中的 DTS 核心解码，含 DTS-CD 和 IEC 61937。类型 IV 可播放 DTS-HD 的内嵌核心，WAV 导出可保留环绕声布局 | 支持将 DTS 核心帧重封装为 `.spdif`，也可将带核心的 DTS-HD 裸流封装为 IEC 61937 类型 IV |
| AIFF / AIFF-C | 支持 8/16/24/32 位有符号 PCM（含 `sowt`、`in24`、`in32`）、`raw ` 无符号 8 位 PCM、32/64 位浮点 PCM、G.711、Apple IMA4、MACE、GSM、G.722、单声道 5 位 G.726LE、SDX2、CBD2 和 ADP4 | 支持写入 PCM AIFF，以及 G.711、Apple IMA4、ADP4、单声道 GSM、G.722 和 5 位 G.726LE AIFF-C |
| CAF | 支持 ALAC、AAC-LC、FLAC、单声道或立体声 Opus、MPEG 音频 Layer I/II/III、AC-3、AMR-NB，以及 PCM、G.711、MACE、Apple IMA4、WAV IMA／Microsoft ADPCM、GSM 和 WAV49 | 支持写入 ALAC、AC-3、16/24/32 位 FLAC、单声道或立体声 AAC-LC、Opus、MP2 和 MP3、整数和浮点 PCM、G.711、GSM、WAV49，以及单声道或立体声的三种 ADPCM。可重封装 MPEG 音频 Layer I/II/III |
| MOV 音轨 | 支持 G.711 A-law/μ-law 及 `fl32`/`fl64` 大端和小端浮点 PCM | 见各编码器的封装支持 |
| AVI 音轨 | 支持 RIFF AVI / AVIX 音轨解复用（含 `idx1`、OpenDML `indx`、非交错模式与 `LIST INFO` 标签），覆盖 PCM、IMA/MS ADPCM、MP2/MP3、AC-3、DTS、WMA v1/v2/Pro/Lossless/Voice 等 `WAVEFORMATEX` 音频格式 | 支持写入单/多音轨 RIFF AVI（`hdrl`/`strh`/`strf` WAVEFORMATEX、`LIST INFO` 元数据、`movi` 块与 `idx1` 索引），覆盖 PCM、ADPCM、MP2/MP3、AC-3、WMA、AAC 等，输出可通过 FFmpeg 9.0.3 反向解码对拍 |
| AVI 视频轨 | 支持带视频的 AVI 经统一 `MediaFile::open` 播放：MJPEG、Ut Video（`ULY*`/`ULH*`/`UQ*`/`UM*`/`ULRG`/`ULRA`）、HuffYUV（`HFYU`/`FFVH`），以及不带配置头的 H.264（Annex B，参数集取自首个访问单元）；视频包的大小、关键帧标记与 FFmpeg 9.0.3 的 `ffprobe` 一致 | `AviMuxer` 可在音频流之前写一条视频流（如 MJPEG、H.264），输出可由 FFmpeg 读回，视频帧与音频和原文件一致 |
| ASF / WMV 视频轨 | 支持带视频的 ASF（`.wmv`/`.asf`）经统一 `MediaFile::open` 播放：视频流属性（BITMAPINFOHEADER，extradata 为 Annex B 参数集）与负载扩展系统（跳过其数据，识别 PTS 扩展）；H.264、MJPEG 可解码，其余标签（如 WMV2）只解复用；视频包与音频包的流号、DTS、大小、关键帧标记与 FFmpeg 9.0.3 的 `ffprobe` 一致 | `AsfMuxer` 支持音频-only、视频-only（H.264/MJPEG）和音视频封装，写 BITMAPINFOHEADER、关键帧标记与 simple index；输出经 FFmpeg 9.0.3 反向解码对拍 |
| MPEG-PS / VOB 音视频 | 支持 H.264/HEVC 视频轨（重组裸流并按访问单元切分后接入 `MediaFile::open`）、MPEG-1/2 视频轨（重组裸流后按图片切分，经 `Mpeg12Decoder` 解码）与 MPEG-1/2 Program Stream（`.mpg`、`.mpeg`、`.vob`）解复用，含 Pack/System/PSM/PES 解析、`0xC0–0xDF`（MP1/MP2/MP3/AAC）与 Private Stream 1（AC-3、DTS、MLP/TrueHD 及 16/20/24 位 DVD LPCM `pcm_dvd`） | 支持写入 MPEG-2 Program Stream / VOB 视频（H.264/HEVC/MPEG-1/2，PTS+DTS）与音频（Pack/System/PES + 90 kHz PTS + `PROGRAM_END_CODE`），覆盖 MP1/MP2/MP3、AC-3、DTS 及 16/24 位 DVD LPCM（`DecodedAudio::to_mpegps_lpcm`），输出经 FFmpeg 9.0.3 反向解码逐字节一致 |
| NUT 音视频 | 支持 FFmpeg 原生 `.nut` 解复用（视频 H.264/HEVC/MJPEG/VP9 经 `MediaFile::open` 播放），含 main/stream/info/index/syncpoint 解析、CRC-32 校验、frame_code 表与 header elision 还原，覆盖 PCM、FLAC、MP2/MP3、AC-3、Opus、AAC、WavPack 等音频流 | 支持视频（H.264/HEVC/MJPEG/VP9，`NutVideoStreamConfig`）+ 单/多音轨 NUT v3 封装写入（MAIN/STREAM/INFO/SYNCPOINT/INDEX + CRC-32 + `DecodedAudio::to_nut_pcm`），覆盖 PCM、FLAC、MP2/MP3、AC-3、Opus 等，输出经 FFmpeg 9.0.3 反向解码零报错且逐字节一致 |
| MXF（OP1a） | 支持结构元数据、按轨分包、PCM 提取和索引表。完整版的 `MediaFile::open` 还支持播放已接入的 MXF 视频轨。 | 精简版支持 `dv-to-mxf` 和 `mpeg2-to-mxf`，可选 48 kHz 16/24 位 PCM。完整版 `MxfMuxer` 还支持 H.264 和 PCM。 |
| Microsoft xWMA | 支持 RIFF `XWMA`（`.xwm`）解复用，含 `fmt `、`dpds` 累计解码字节索引表、WMAv2 假码率规范化与 WMAv2/WMAPro 缺省 extradata 合成，接入 `MediaFile::open` 端到端解码 | 未实现 |
| Sony OMA（OpenMG Audio） | 支持未加密 `.oma`/`.omg`/`.aa3` 解复用，含 `ea3`（ID3v2 变体）标签解析与 96 字节 `EA3` 头。ATRAC3、ATRAC3AL 基础层、AAC、MP3 与 LPCM 可经门面解码，ATRAC3+ 和 ATRAC3PAL 可解复用 | 支持写入 `ea3`（ID3v2.3）+ 96 字节 `EA3` 头与音频负载，覆盖 ATRAC3/ATRAC3+、AAC、MP3 与 LPCM（`DecodedAudio::to_oma_lpcm`），重封装及 LPCM 导出经 FFmpeg 9.0.3 校验逐字节一致 |
| ATRAC1 | 支持原生 `.aea`（MD STUDIO）解复用与 1–8 声道解码（32/128/256 点逆 MDCT 与 QMF 合成）；FATE `test_tones_small.aea` 与 `chirp_tone_10-16000.aea` 的 s16 输出与 FFmpeg 9.0.3 参考最大相差 1 LSB | 未实现 |
| ATRAC3 | 支持 WAV/AT3、未加密 OMA 和 RealMedia 解码，含独立声道与联合立体声。每帧每声道输出 1024 个样本 | 未实现 |
| FLV 音轨 | 支持传统 FLV 的 AAC-LC、MP3、Nellymoser、8/16 位 PCM、G.711 和 Flash ADPCM，以及单音轨 Enhanced FLV 的 AAC-LC、MP3、Opus、FLAC、AC-3 和 E-AC-3 | 支持纯音频 Flash ADPCM、AAC-LC、Nellymoser 和 Enhanced FLV FLAC |
| FLV 视频轨 | 支持音视频 FLV 解复用：传统 FLV 的 FlashSV v1/v2 与 H.264，以及 Enhanced FLV 的 `avc1` / `hvc1` / `av01` / `vp09`，含 AAC 等音轨，经统一 `MediaFile::open` 播放；包边界、时间戳与 FFmpeg 9.0.3 的 `ffprobe` 逐包一致 | 支持 H.264 或 HEVC 视频轨加 AAC-LC 音轨的 FLV 封装（`FlvAvMuxer`），把 FFmpeg 生成的文件解复用后重写，输出逐字节一致；也支持 H.264/HEVC + AAC/MP3 的 FLV 换封装为 MP4（`av_flv_to_mp4`） |
| Flash ADPCM | 支持 FLV 和 WAV（标签 `0x5346`）中的 2/3/4/5 位单声道及立体声音轨 | 支持写入单声道和立体声 4 位 Flash ADPCM FLV |
| WAV ADPCM | 支持 IMA WAV、Microsoft、Yamaha、Dialogic OKI 及单声道和立体声 Creative ADPCM（标签 `0x0200`） | 支持单声道和立体声 IMA WAV、Microsoft 和 Yamaha ADPCM |
| Duck IMA ADPCM | 支持 WAV 中的立体声 DK3（`0x0062`）及单声道和立体声 DK4（`0x0061`） | 未实现 |
| Xan DPCM | 支持 WAV（标签 `0x594A`）中的单声道和立体声音轨 | 未实现 |
| Sun AU / SND | 支持整数和浮点 PCM、A-law、µ-law 及单声道 G.722 和 G.726LE | 支持写入整数 PCM、A-law、µ-law 和单声道 G.722、G.726LE |
| Sony Wave64 | 复用 WAV 解码路径，支持整数和浮点 PCM、G.711、WAV IMA、Microsoft 和 Yamaha ADPCM 等 | 支持写入 8/16/24/32 位整数 PCM、32/64 位浮点 PCM、G.711 及上述三种 ADPCM |
| G.722 | 支持 48/56/64 kb/s 字节对齐的裸 `.g722`、`.722`，以及 Sun AU、WAV 和 AIFF-C 中的单声道 64 kb/s 码流 | 支持写入 16 kHz 单声道 64 kb/s 裸流和 WAV |
| G.726 | 支持裸 `.g726`、`.g726le`，以及 WAV 中的 G.726 和 Sun AU 中的 G.726LE，覆盖单声道 2/3/4/5 位码字 | 支持导出 8 kHz 单声道裸 `.g726`、`.g726le` 和 G.726 WAV，覆盖同样的四种码宽 |
| aptX / aptX HD | 支持立体声裸 `.aptx` 和 `.aptxhd`，默认 48 kHz，可指定输入采样率 | 支持 8、16、24、32、44.1 和 48 kHz 立体声裸流 |
| CRI ADX | 支持未加密的类型 3 裸 `.adx`，1–6 声道 | 支持写入未加密的类型 3 单声道或立体声 ADX |
| Amiga 8SVX / 16SV | 支持单声道和立体声平面 PCM，以及 8SVX 的 Fibonacci 和指数差分 | 支持写入单声道和立体声平面 PCM |
| Amiga MAUD | 支持 8 位无符号 PCM、16 位大端 PCM 和 G.711 | 支持按上述编码导出单声道和立体声 |
| Computerized Speech Lab NSP | 支持单声道及立体声 16 位小端 PCM | 未实现 |
| Audio Visual Research AVR | 支持单声道及立体声 8/16 位有符号和无符号 PCM | 支持写入相同的四种 PCM 编码 |
| Creative VOC | 支持 PCM、G.711、Sound Blaster Pro 和 Creative Technology ADPCM，含续块和扩展声道参数 | 支持写入 8 位无符号 PCM、16 位小端 PCM 和 G.711 |
| Westwood AUD | 支持 `.aud` 中的单声道或立体声 Westwood IMA，以及单声道 SND1 | 支持 8–48 kHz 单声道或立体声 Westwood IMA |
| CRYO APC | 支持单声道及立体声 APC IMA ADPCM，读取头部的初始预测值 | 未实现 |
| Capcom FWSE | 支持 v2 和 v3 的单声道及立体声 MT Framework IMA ADPCM | 未实现 |
| Sierra SOL | 支持旧版和新版 8 位 DPCM、16 位 DPCM，以及无符号 8 位和有符号 16 位小端 PCM | 未实现 |
| DERF / WADY | 支持 Xilam DERF（`.adp`）和 Marble WADY（`.way`）的单声道及立体声 DPCM | 未实现 |
| Gremlin GDV | 支持提取单声道或立体声音轨，覆盖 Gremlin DPCM、无符号 8 位 PCM 和有符号 16 位小端 PCM | 未实现 |
| Pro Pinball 音效库 | 支持 Cunning IMA 的独立单声道音轨和成对立体声音乐轨 | 未实现 |
| Funcom ISS | 支持单声道和立体声 IMA ADPCM | 未实现 |
| Loki SMJPEG | 支持单声道和立体声 APCM、16 位小端 PCM 音轨 | 支持写入纯音频 16 位小端 PCM |
| Sega FILM / CPK | 支持有符号 8 位 PCM、16 位大端平面 PCM 及未加密的类型 3 ADX 音轨 | 未实现 |
| SoX 原生格式 | 支持有符号 32 位大小端 PCM | 支持写入两种端序的 32 位 PCM |
| Yamaha SMAF | 支持 `.mmf` 单声道和立体声 Yamaha ADPCM 波形轨 | 支持写入单声道和立体声 `.mmf` |
| IRCAM / CARL | 支持大小端 8/16/24/32 位有符号 PCM、32/64 位浮点 PCM 和 G.711 | 支持写入小端 IRCAM，覆盖同样的采样编码 |
| D-Cinema DAUD | 支持 `.302` 和 `.daud` 的 96 kHz 5.1 PCM | 支持输出 96 kHz 六声道 DAUD，尾包无填充 |
| Nintendo AST | 支持 16 位大端平面 PCM 和 1–6 声道 AFC ADPCM | 支持写入无循环的 16 位大端平面 PCM |
| LEGO Mindstorms RSO | 支持单声道 8 位无符号 PCM | 支持写入单声道 8 位无符号 PCM |
| Psion 3 WVE | 支持 8 kHz 单声道 G.711 A-law | 支持写入 8 kHz 单声道 G.711 A-law |
| NIST SPHERE | 支持 `.sph`／`.nist` 的大小端 8/16/24/32 位有符号 PCM 和 G.711 | 支持写入相同的 PCM 与 G.711 编码 |
| RoQ DPCM | 支持纯音频和音视频混合 `.roq` 文件中的 22.05 kHz 单声道及立体声音轨 | 支持写入 22.05 kHz 单声道或立体声的纯音频 `.roq` |
| ALP IMA ADPCM | 支持 `.tun` 和 `.pcm` 文件中的单声道及立体声 | 支持写入 22.05 kHz TUN 和最高 44.1 kHz 的 ALP PCM |
| KVAG / APM | 支持 `.vag` 中的 SSI IMA ADPCM 和 Rayman 2 `.apm` 中的 IMA ADPCM，含单声道及立体声 | 支持写入 KVAG 和 APM，默认沿用输入采样率 |
| Argonaut ASF | 支持单音频块的单声道及立体声 ADPCM，按文件签名识别，并按 22.05 kHz 播放 v1.1 | 支持写入 v2.1 |
| QOA（Quite OK Audio） | 支持带总样本数、采样率和声道数固定的原生 `.qoa` | 支持写入 1–8 声道 QOA，保留原始样本数 |
| GameCube RSD | 支持单声道、立体声 RADP、XADP、VAG、WADP 与 16 位大小端 PCM，也支持单声道 GADP | 未实现 |
| Nintendo BRSTM / BFSTM / BCSTM | 支持 `.brstm`（`RSTM`）、`.bfstm`/`.bcstm`（`FSTM`/`CSTM`）大小端流音频解复用，覆盖 `pcm_s8_planar`、`pcm_s16be_planar`、`pcm_s16le_planar` 与通用 `adpcm_thp`/`adpcm_thp_le`（含 `ADPC`/`SEEK` 历史表、尾块截断与 `loop_start` 元数据），接入统一播放管线，输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| FMOD Sample Bank（FSB） | 支持 FSB3（`pcm_s16le`、`adpcm_ima_wav`、`adpcm_psx`、`adpcm_thp`）与 FSB4（`adpcm_thp` 解码与 `xma2` 头解析），含多声道 2 字节交织 THP 解包与系数表提取，输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Sony PlayStation MSF / VAG | 支持 PS3 `.msf`（`pcm_s16be`/`pcm_s16le`/`adpcm_psx`/`mp3` 及 `atrac3` 头解析）与 PS2 `.vag`（单/双声道 `adpcm_psx` 及 `0x1000` 块交织），接入统一播放管线，输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| DTS-HD（`.dtshd`） | 支持 `DTSHDHDR`、`AUPR-HDR`（采样率/帧数/声道掩码/padding）、`FILEINFO` 元数据与 `STRMDATA` 解复用，复用 `DcaCoreDecoder` 端到端出 PCM，裸流提取与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Flash SWF（`.swf`） | 支持非压缩 `FWS` 与 zlib 压缩 `CWS` 音频解复用（`SoundStreamHead/Block` 与 `DefineSound`），覆盖 `mp3`、`adpcm_swf`、`nellymoser`、`pcm_s16le`、`pcm_u8` | 支持纯音频非压缩 `FWS` v4 / `AVM2` v9 MP3 写入（`av_swf_mux`），v4 输出与 FFmpeg 9.0.3 `swfenc.c` 逐字节一致 |
| EPAF / PVF / SDS | 支持 Ensoniq Paris Audio（`.paf`/`.fap`，大小端 `pcm_s16` 与 `pcm_s8`）、Portable Voice Format（`.pvf`，`pcm_s8`/`pcm_s16be`/`pcm_s32be`）与 MIDI Sample Dump Standard（`.sds`，8–28 位 `pcm_u32le`），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| GXF | 支持 SMPTE 360M GXF（多轨 `pcm_s16le`/`pcm_s24le`/`ac3`、样本窗口裁剪与时间码元数据）。 | 未实现 |
| LXF | 支持 v0/v1 包头、多声道 PCM、DV 和 MJPEG 解码，以及按给定尺寸提取 tag 7 ARGB。 | 支持 PCM、DV、MJPEG、MPEG-1/2 码流和 tag 7 ARGB 封装，支持与 48 kHz PCM WAV 交错写入。 |
| GENH / CRI AIX | 支持 Generic Header（`.genh`，覆盖 `adpcm_psx`/`adpcm_thp` 含系数表与双字节交织重排/`adpcm_ima_wav`/`adpcm_ima_qt`/`adpcm_ima_ws`/交织与平面 PCM）与 CRI AIX（`.aix`，多流 `adpcm_adx` 含 `AIXE` 分段跳过），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| PlayStation ADS / VPK / SVAG / XVAG | 支持 PS2 ADS/SS2（`adpcm_psx`/`pcm_s16le_planar`）、PS2 VPK（含末块多声道去填充）、Konami PS2 SVAG 与 PS3 XVAG（自动识别大小端，支持 `adpcm_psx` 与 MP3 帧切分），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| CRI AAX / Square Enix SCD | 支持 CRI AAX（`@UTF` 表解析与多段无缝 `adpcm_adx`）与 Square Enix SCD（`SEDBSSCF` v3 多轨轮询，`pcm_s16be`/`mp3` 及循环元数据），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Nintendo THP / Capcom MCA / RedSpark | 支持 GameCube/Wii THP（v1.1 链式帧头与 `adpcm_thp`）、Capcom MCA（`MADP` v1–v5，`adpcm_thp_le` 系数表与循环元数据）与 RedSpark（4KB XOR 滚码解密头与 `adpcm_thp`），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Square SVS / Black Ops BOA / SDX | 支持 Square SVS（`pitch` 采样率换算与 `adpcm_psx`）、Black Ops BOA（2096B 头与 `adpcm_ms`）与 Sample Dump eXchange SDX（8/16/24/32 位无符号小端 PCM），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Audible AA / NUV / SGI MV | 支持 Audible AA（16 轮 TEA 密钥派生与解密、章节表、字典元数据、`mp332`/`acelp85`/`acelp16`）、MythTV/NuppelVideo NUV（`X` 扩展头、`pcm_s16le`/`mp3`）与 SGI MV（v2/v3 `pcm_s16be`/`pcm_s8`），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Westwood VQA / Beam SIFF | 支持 Westwood VQA（`FORM`/`WVQA` 的 `SND0`/`SND1`/`SND2` 覆盖 PCM/`ws_snd1`/`adpcm_ima_ws`）与 Beam Software SIFF（`SOUN` 与 `VBV1` `pcm_u8`），输出与 FFmpeg 9.0.3 逐字节一致 | 未实现 |
| Dreamcast STR / MUSX / Argonaut CVG | 支持 Sega Dreamcast STR（`pcm_s16le_planar`/`adpcm_aica`）、Eurocom MUSX（v4–v10/v201 `adpcm_psx`/`adpcm_ima_dat4`）与 Argonaut CVG（`adpcm_psx` 与校验和元数据），输出与 FFmpeg 9.0.3 逐字节一致 | Argonaut CVG（`av_argo_cvg_mux` 含 `loop`/`reverb` 与逐字节校验和，与 FFmpeg 9.0.3 `-f argo_cvg` 逐字节一致） |
| DFPWM1a | 支持 48 kHz 单声道裸 `.dfpwm`，以及采样率由头部指定的单声道 WAV 和 Wave64 | 支持导出单声道裸 `.dfpwm`、WAV 和 Wave64 |
| Blu-ray LPCM | 支持 HDMV MPEG-TS/M2TS 中的 16/24 位 LPCM，48/96/192 kHz，最多 8 声道 | 支持写入同规格的纯音频 HDMV MPEG-TS |
| SMPTE 302M | 支持 MPEG-TS 的 `BSSD` PCM 音轨，48 kHz、16/20/24 位、2/4/6/8 声道 | 支持写入同规格的纯音频 MPEG-TS |
| GSM 06.10 | 支持裸 `.gsm`、MOV、AIFF-C 和 CAF 的单声道音轨，以及 WAV、Wave64 和 CAF 中的 WAV49（65 字节块） | 支持写入裸 `.gsm`、MOV、AIFF-C 和 CAF 的原生 GSM，以及 WAV、Wave64 和 CAF 中的 WAV49 |
| MACE 3:1 / 6:1 | 支持 MOV、AIFF-C 和 CAF 中的单声道及立体声 `MAC3`、`MAC6` 音轨 | 未实现 |
| SBC / mSBC | 支持裸 `.sbc`、`.msbc`，含 4/8 子带、单声道、双声道和联合立体声 | 支持导出裸 `.sbc`（16/32/44.1/48 kHz 单声道或立体声）和 16 kHz 单声道 `.msbc`，码流与 FFmpeg 逐字节一致 |
| Nellymoser | 支持 FLV 中的 8/11.025/16/22.05/44.1 kHz 单声道音轨 | 支持导出纯音频 FLV（8/11.025/16/22.05/44.1 kHz 单声道），码流和时间戳与 FFmpeg 一致 |
| Speex | 支持 Ogg Speex 8/16/32 kHz NB/WB/UWB、单声道和立体声，覆盖 CBR/VBR/ABR、多帧包和 Vorbis 评论 | 支持单声道和立体声 Ogg Speex CBR，采样率 8/16/32 kHz，质量 0–10。 |
| DSD | 支持 `.dsf`、未压缩 `.dff`（DSDIFF）与 `.wsd`（Wideband Single-bit Data，含版本 1.0/1.1+、SMPTE `playback_time`、声道掩码与 10 项文本元数据，输出与 FFmpeg 9.0.3 逐字节一致），输出采样率为 DSD 位率的 1/8 | 未实现 |
| DST | 支持 `.dff` 中采用共享分段的算术编码 DST，复用 DSD 滤波器输出 PCM | 未实现 |
| MLP、TrueHD | 支持独立 `.mlp`/`.thd` 探测与按访问单元解复用（接入统一 `MediaFile::open`），以及 Matroska、MPEG-PS 和蓝光 M2TS 解码；读取裸 `.spdif`、WAV、Wave64 和 RIFX 中的 Dolby MAT TrueHD | 可将从主同步单元开始的 TrueHD 裸流封装为 Dolby MAT `.spdif` |
| Vorbis | 支持 Ogg 与 Matroska/WebM（`A_VORBIS`）解码；Ogg 解复用按 FFmpeg `vorbis_parser` 的 mode 块大小计算每包时长，并从页 granule 回溯每包起始时间戳（供播放、`dump-packets` 与音频 seek 使用） | 支持实验性立体声 Ogg 导出，首包与 FFmpeg 原生编码器逐字节一致；支持 `A_VORBIS` 纯音频 Matroska/WebM 写出（`MkvVorbisMuxer`，可选 WebM DocType 与尾部 DiscardPadding）与 Ogg Vorbis 换封装 |
| AC-3、E-AC-3 | 支持裸码流、Matroska、MPEG-TS、RealMedia（`dnet`）、WAV 和 Wave64 解码。IEC 61937（S/PDIF）支持裸 `.spdif` 及 WAV 和 Wave64 封装。E-AC-3 支持部分独立子流模式 | AC-3 定点编码支持裸码流、CAF、MPEG-TS 与 RealMedia（`.rm` `dnet`，`RmAudioMuxer` / `av_rm_mux_ac3` / `DecodedAudio::to_rm_ac3`）。E-AC-3 浮点编码支持裸码流与 MPEG-TS（`decode-audio --format eac3` / `ts_eac3`）。Docker 对拍覆盖 32/44.1/48 kHz、1/2/3/6 块及单声道、立体声、5.1，八组 E-AC-3 和三组 AC-3 定点向量与 FFmpeg 逐字节一致。支持将 AC-3 和独立 E-AC-3 帧重封装为 `.spdif` |
| WavPack | 支持原生 `.wv` 容器探测与块级解复用（含多声道拼块、自定义采样率、APEv2 标签），单声道和立体声 16/24/32 位无损整数解码 | 支持 16、24、32 位单声道和立体声无损编码及 `.wv` 容器封装写入（含首块总样本数回填与 APEv2 标签），重封装与 FFmpeg 9.0.3 逐字节一致 |
| Shorten | 支持独立 `.shn` 探测与头解析（接入统一 `MediaFile::open`）及无损整数解码，可用 `decode-audio` 转 WAV | 未实现 |
| Musepack | 支持 SV7 立体声和 SV8 单声道、立体声 `.mpc` 解码，可用 `decode-audio` 转 WAV | 未实现 |
| Cook（RealAudio G2） | 支持从 RealMedia 容器解码单声道、立体声和联合立体声 | 未实现 |
| RealAudio 14.4 / 28.8 | 支持从 RealMedia 容器解码；RA 14.4 整文件输出与 FATE 参照位级一致 | 未实现 |
| SIPR（RealAudio SIPR / ACELP.NET） | 支持从 RealMedia 容器解码 5k0、6k5、8k5、16k 四种模式 | 未实现 |
| ADPCM（MS、IMA WAV、IMA OKI、Yamaha、IMA QuickTime） | 已实现：WAV 中的 MS（1–6 声道）、IMA WAV（2/3/4/5 位码）、Dialogic OKI、Yamaha，MOV/MP4 中的 `ms\x00\x02` / `ms\x00\x11` / `ima4`。解码输出与 FFmpeg 9.0.3 的 `adpcm.c` 位级一致 | 未实现 |

**容器和工具**　支持读取 MP4/MOV/3GP、MKV/WebM、MPEG-TS、MPEG-PS/VOB、AVI、NUT、MXF（OP1a，H.264）、IVF（AV1、VP9）、Y4M、GIF、SRT / WebVTT、image2pipe（PNG/JPEG 序列）、ffconcat 虚拟拼接清单、GXF、LXF、Audible AA（`.aa` TEA 解密）、MythTV/NuppelVideo NUV（`.nuv`）、SGI MV（`.mv`）、Westwood VQA（`.vqa`）、Beam SIFF（`.son`/`.vb`）、WavPack（`.wv`）、MLP/TrueHD（`.mlp`/`.thd`）、Shorten（`.shn`）、Microsoft xWMA（`.xwm`）、Sony OMA（`.oma`/`.aa3`）、MD STUDIO AEA（`.aea`）、WSD（`.wsd` 1-bit DSD）、Nintendo BRSTM/BFSTM/BCSTM/THP、Capcom MCA（`.mca`）、RedSpark（`.rsd`）、Sega Dreamcast STR（`.str`）、Eurocom MUSX（`.musx`）、Argonaut CVG（`.cvg`，支持读写）、FMOD FSB（`.fsb`）、GENH（`.genh`）、CRI AIX/AAX（`.aix`/`.aax`）、Square Enix SCD/SVS、Black Ops BOA、Sony MSF/VAG/ADS/VPK/SVAG/XVAG、DTS-HD（`.dtshd`）、Flash SWF（`.swf` `FWS`/`CWS`）、EPAF（`.paf`/`.fap`）、PVF（`.pvf`）、MIDI SDS/SDX（`.sds`/`.sdx`）、WAV、FLAC、Ogg、ASF/WMA/WMV、RealMedia（RM/RA）等容器，可写入 MP4/3GP、WebM、MPEG-TS、MPEG-PS/VOB（H.264/HEVC + 音频）、FLV（H.264/HEVC + AAC）、AVI（音视频）、NUT（视频 + 音频）、MXF（OP1a，H.264 + PCM）、FLAC（原生 `.flac` 含封面/评论/寻址表）、RealMedia（`.rm` 音频）、Flash SWF（`.swf` MP3 音频）、WavPack（`.wv`）、Sony OMA（`.oma`）、Argonaut CVG（`.cvg`）、AMR（`.amr`/`.awb`）、WAV、MP3、WMA 等格式，也支持 HLS/DASH 分片读取、图像缩放和音频重采样。

### ffprobe 兼容的 `cmd/probe`

`cmd/probe` 按 FFmpeg 9.0.3 的 `ffprobe` 输出：`-show_format`、`-show_streams`、`-show_chapters`、`-show_packets`、`-count_packets`、`-show_entries`、`-select_streams`、`-print_filename`，输出格式 `-of default|compact|csv|flat|ini|json|xml`（各 writer 自己的选项写法同上游，如 `-of compact=nk=1`、`-of json=c=1`）。`-show_frames`/`-count_frames` 解码每一帧并报告帧小节，同时给出 streams 的 `coded_width`/`coded_height`/`refs`；`-show_programs` 报告 MPEG-TS 的节目表；packets 与 frames 同开时合为一个 `packets_and_frames` 数组，与上游一致。不带 `-show_*` 选项时不输出，与上游一致。对 `demo/sample.mp4` 的全量报告（含 packets、封面封包包、`skip_samples` side data）在七种格式下与参考 ffprobe 逐行一致。对任何输入都会先读一遍包来补探测信息（无 codec private data 的 H.264/HEVC 流从首个访问单元提取 SPS/PPS，无索引容器的帧率、起始时间，MPEG-TS/ADTS 音频的码率）。另支持 `-show_versions`、`-show_error`、`-show_data`、`-show_data_hash <算法>`、`-read_intervals`、`-sections`、`-o <文件>`；MPEG-4 part 2 视频头和 WAV/FLAC/Ogg/AVI/MP4/MKV/FLV 的 metadata 标签也已对齐上游。其他容器的已知差异见 `doc/handoff/AGENT_HANDOFF_2026-12-26_FFPROBE.md`。精简版 CLI 为 `restricted ffprobe INPUT [-of FORMAT] [-show_entries SPEC] [-show_format] [-show_streams] [-show_packets] [-count_packets]`，输出精简版 `probe_media` 能给出的 format/streams 字段，不带 `-show_*` 时两节都输出；`-show_packets`/`-count_packets`/`-show_chapters` 靠 `restricted/media/probe_packets.mbt`（WAV、FLAC、Ogg、AVI）、`probe_mkv.mbt`（Matroska）和 `probe_mov.mbt`（MP4/MOV）的包与章节索引；这些容器的包与参考 ffprobe 逐行一致（节顺序同上游：包、流、章节、格式；MP4 的包按上游的交错规则合并，含封面封包和跳过采样），Matroska/MP4 的章节也是逐行一致，其他容器请求时报错退出；完整版 `cmd/probe` 另有 `-formats/-demuxers/-muxers/-codecs/-decoders/-encoders/-filters/-pix_fmts/-sample_fmts/-layouts/-protocols/-devices/-bsfs` 列表（只列本移植实现的内容）和 `-data_dump_format base64`。

`cmd/ffmpeg` 是 ffmpeg 命令行的第一步，只做不重编码的容器转换：`moon run --target wasm cmd/ffmpeg -- -i input.mp4 -c copy output.mkv`（`-f FORMAT` 指定容器，`-y` 覆盖已存在的输出，输出格式默认按扩展名推断）。加 `-c:v h264`（也写作 `libx264`）可把视频重编码为 H.264 并输出 MP4，音频流原样复制（只接受 AAC，其他音频会报错）：`moon run --release --target wasm cmd/ffmpeg -- -c:v h264 -i input.mkv output.mp4`。加 `-c:v mjpeg -an` 可把视频编成 MJPEG 并输出 MP4（只有视频，画面从有限范围扩到全范围）。两种视频编码都要求源视频是 8 位 4:2:0，输出跟随源的时间戳（每帧时长按源包的时间戳间隔换算）；H.264 固定 QP 26、无 B 帧，编码器的参数还不能指定；不加 `--release` 的 wasm 构建每帧要数秒。音频可单独重编码（`-c:a flac|mp3|mp2|vorbis|alac|pcm_s16le`，或只给音频容器让编码器随扩展名）：`moon run --release --target wasm cmd/ffmpeg -- -i input.mp4 -vn output.mp3`，输出扩展名决定格式（flac、ogg、mp3、mp2、wav、mka/caf）。Vorbis 编码器只接受立体声。`-an` 在视频转码时丢掉音频。`-ss`、`-t`、`-map` 和其他编码器暂不支持，会报错退出。

### concat 虚拟拼接

`MediaFile::open` 支持 `ffconcat version 1.0` 清单，通过 `fetch` 回调读取 `file` 指定的资源；支持 `duration`、`inpoint`、`outpoint` 和安全路径检查。拼接后的 packet 时间轴、流参数校验与 seek 由 `ConcatDemux` 提供。`probe`、`dump-packets`、`decode-audio`、`extract-frame` 和 `extract-cover` 会自动从清单所在目录读取引用的本地文件。

```sh
moon run --target wasm cmd/probe -- -show_format -show_streams list.ffconcat
moon run --target wasm cmd/dump-packets -- list.ffconcat --limit 10
moon run --target wasm cmd/decode-audio -- list.ffconcat --output joined.wav
```

库调用也可显式注入 `media_fetch_from_map` 或自定义 `MediaFetch`，运行时保持纯 MoonBit。

MKV/WebM 与 MPEG-TS 的视频流现在会显示真实宽高；H.264、HEVC、VP9、AV1 的 TS 关键帧与 Ogg/Theora 关键帧可用于 `MediaFile::seek`；多流 Ogg 文件的 Theora 视频与 Vorbis/Opus/FLAC/Speex 音频同时暴露为两条流。fMP4 的 A/V 分片允许某一轨在分片边界没有样本，HLS 写入 `EXT-X-MAP` 时使用与 FFmpeg 9.0.3 一致的 playlist version 7。

### 重封装与按时间 seek

`remux` 可在不重编码的情况下重写 ASF/WMV、MPEG-TS、Matroska 和 MP4：ASF 支持 H.264/MJPEG + WMA，TS 支持 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus，MKV 支持 H.264/HEVC/VP9/AV1 + AAC/AC-3/E-AC-3/MP3/Opus/FLAC/Vorbis，MP4 支持 H.264/HEVC + AAC/Opus/MP3/AC-3/E-AC-3；Matroska/WebM 的 H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3 也可换封装为 MP4（纯音频单音轨 AAC/Opus/MP3/AC-3/E-AC-3 或纯视频单音轨 H.264/HEVC/VP9/AV1 亦可，保留 B 帧 CTS/DTS、音频 priming 与尾部裁剪、文件级标签与章节，视频帧时长由时间戳间隔推导；纯音频 Opus 保留 dOps 原 InputSampleRate）；MPEG-TS 的 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 也可换封装为 MP4（H.264/HEVC 参数集写 avcC/hvcC、Annex B 转长度前缀、AAC 剥 ADTS 写 ASC、MP3 按帧头拆帧、Opus 解析 DVB access unit 并按首尾 trim 写 dOps 与编辑列表（尾部长度的 1 ms 编辑列表取整可能多留不足 1 ms 样本），纯视频 H.264/HEVC 或纯音频 Opus/AAC/AC-3/E-AC-3/MP3 的 MPEG-TS 亦可，视频帧时长取 DTS 间隔，保留 B 帧 composition offset，MP4 时间轴从零开始，AAC priming/尾部裁剪不能表达）；FLV 的 H.264/HEVC/VP9/AV1 + AAC/MP3/Opus（或纯音频 AAC/MP3/Opus，或纯视频 H.264/HEVC/VP9/AV1）同样可换封装为 MP4（保留 B 帧 CTS/DTS、onMetaData 标签与解码 PCM，AAC 帧长按 1024，Opus 写 dOps pre-skip 与编辑列表；VP9 写 vpcC（缺失时用默认 v1 vpcC），AV1 写 av1C；纯视频 FLV 写出单视频轨 MP4，不保留 onMetaData 标签），也可换封装为 Matroska（H.264/HEVC/VP9/AV1 视频 + 可选 AAC/MP3/Opus 音频，或纯音频 AAC/MP3/Opus，支持纯视频与纯音频 FLV，保留 B 帧呈现时间、onMetaData 标签与解码 PCM，AAC 帧长按 1024，Opus 写 OpusHead 与 CodecDelay，长时间轴自动分多个 Cluster），还可换封装为 MPEG-TS（H.264/HEVC 视频转 Annex B 并在关键帧前置参数集，可选 AAC（ADTS 封装）、MP3 或 Opus（DVB access unit 与 pre-skip）音频，或纯音频 AAC/MP3/Opus，MP3 按采样率选 0x03/0x04，保留 B 帧 PTS/DTS 与 1.4 秒 TS lead-in，支持纯视频与纯音频 FLV）。Matroska/WebM 的 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 也可换封装为 MPEG-TS（视频转 Annex B，AAC 封装 ADTS，Opus 写 DVB access unit 并保留 pre-skip/尾部裁剪，AC-3/E-AC-3 与 MP3 原样拷贝，支持纯视频；纯音频单音轨 AAC/AC-3/E-AC-3/MP3/Opus 亦可，时间戳从最早包归零且无 1.4 秒 lead-in，AAC 封装 ADTS、Opus 写 DVB trim、AC-3/E-AC-3/MP3 原样拷贝）。FLV 输出接受 MP4、Matroska、MPEG-TS、Ogg 或 AVI 输入（Ogg 仅 Opus；AVI 输入为 H.264 + 可选单声道/立体声 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3；MP4/Matroska/MPEG-TS 输入为单 H.264/HEVC 视频轨 + 可选单声道/立体声 AAC/MP3/Opus 音轨，MP4/Matroska 还支持 VP9/AV1 视频轨，写 Enhanced FLV 序列头 vpcC/av1C，也可为无视频轨的单声道/立体声 AAC/MP3/Opus 纯音频输入。写纯音频 FLV 时不写 onMetaData：AAC 写 ASC 序列头，Opus 写 Enhanced FLV 的 `Opus` 序列头（OpusHead）、多声道配置与 CodedFrames 标签，MP3 写经典音频标签，pre-skip 写在 OpusHead；FLV 无编辑列表，AAC priming/尾部裁剪与 Opus 尾部丢弃不能表达并保留在拷贝样本中。含视频时 Opus 写 Enhanced FLV 的 `Opus` 序列头（OpusHead）、多声道配置与 CodedFrames 标签，MPEG-TS 输入参数集写 avcC/hvcC、Annex B 转长度前缀、AAC 剥 ADTS 写 ASC、Opus 解析 DVB access unit 并保留 OpusHead pre-skip，去 TS lead-in，AAC priming/尾部裁剪与 Opus 尾部裁剪不能表达，保留 avcC/hvcC、B 帧 PTS/DTS（composition time）与 onMetaData 标签；AVI 输入按 strh 固定帧率顺序定时，INFO 标签写入 onMetaData）。TS 的 MP3 按采样率选择 `0x03`/`0x04`，Opus 保留 `Opus` registration 与 DVB 声道配置；MKV 保留 Opus CodecPrivate/CodecDelay/SeekPreRoll 和 FLAC STREAMINFO/BitDepth；MP4 输入也可换封装为 MKV（H.264/HEVC/VP9/AV1 + 可选 AAC/Opus/MP3/AC-3/E-AC-3，单视频轨 MP4 写成纯视频 MKV，纯音频 AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 写成纯音频 MKV），保留 B 帧呈现时间、音轨 priming（CodecDelay/DiscardPadding）、文件级标签与章节，时间轴归零到最早呈现时间，长时间轴按 16 位块时间码自动分多个 Cluster；单轨 H.264/HEVC Matroska 写出器同样按 16 位块时间码自动分多个 Cluster。纯音频单音轨 AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 也可重写为纯音频 MP4（保留源 ASC、OpusHead/dOps pre-skip 与 input rate，AAC/AC-3/E-AC-3/Opus 保留 priming 与尾部裁剪；MP3 路径不保留 priming/discard，仅保留样本时长与载荷；文件级标签与章节不保留）。H.264/HEVC/VP9/AV1 + AAC/Opus/MP3/AC-3/E-AC-3 的 MP4 也可原地重写为 MP4（保留视频 CTS/DTS、AAC/AC-3/E-AC-3 priming 与尾部裁剪、Opus pre-skip、标签与章节；VP9 由规范化 vpcC 字段重建 v1 `vpcC`，颜色字段默认 BT.709）。H.264/HEVC/VP9/AV1 的纯视频 MP4 也可原地重写为纯视频 MP4（保留 CTS/DTS、帧时长与语言，文件级标签与章节不保留；VP9 同样重建 v1 `vpcC`）。MP4 会保留 B 帧 CTS/DTS、AAC/AC-3/E-AC-3 priming、Opus pre-skip、文件级标签和章节，并把时间轴归零到首个可显示帧；流级标签暂不保留。MP4、Matroska/WebM 或 Enhanced FLV 的 VP9/AV1 视频与 Opus/Vorbis 音频也可换封装为 WebM（Enhanced FLV 仅本仓自造用例覆盖，需 onMetaData 宽高，标签不保留，Opus 仅单/双声道，纯音频 Enhanced FLV 仅 Opus，保留 OpusHead pre-skip/input rate；MP4 纯音频仅单音轨 Opus，保留 dOps pre-skip/input rate 与编辑列表尾部裁剪（写为 DiscardPadding））（纯视频输入写成纯视频 WebM，保留 av1C、Vorbis CodecPrivate、语言与 Opus pre-skip/discard padding）；Matroska/WebM 的纯 Vorbis 音轨也可写出为 WebM（保留 Xiph CodecPrivate、时间戳与语言，不保留源 DiscardPadding）；Ogg Opus 与 Ogg Vorbis 音频可换封装为 WebM 或 Matroska（保留 Opus pre-skip 与尾部裁剪、Vorbis Xiph 头与时间戳，Ogg Vorbis 的末尾裁剪写成 DiscardPadding；Ogg 评论标签不保留，Opus 仅支持单声道/立体声）；Ogg Opus 音频还可换封装为纯音频 MP4（`Opus`/`dOps`，pre-skip 与尾部裁剪写成 `edts`/`elst` 编辑列表）；Ogg Opus 也可换封装为纯音频 MPEG-TS（`Opus` registration 与 DVB 声道配置，pre-skip 与尾部裁剪写成 DVB Opus access unit 的 start/end trim）；Ogg Opus 还可换封装为纯音频 Enhanced FLV（`Opus` 序列头（OpusHead）、多声道配置与 CodedFrames 标签，pre-skip 写在 OpusHead，尾部裁剪不能表达）；纯音频 Opus 的 MP4、Matroska/WebM、Enhanced FLV 或 MPEG-TS 也可换封装为 Ogg Opus（`ogg`/`oga`/`opus` 输出；保留 OpusHead pre-skip/input rate 与包载荷，Ogg EOS granule 写尾部裁剪，MPEG-TS 的 DVB start/end trim 还原为 pre-skip/裁剪，Enhanced FLV 只能保留 pre-skip 而保留尾部样本；Ogg 评论标签不保留）；纯音频 Vorbis 的 Matroska/WebM 或 Ogg Vorbis 也可换封装为 Ogg Vorbis（`ogg`/`oga` 输出；保留识别/评论/Setup 三头、评论标签、包载荷与呈现长度，Ogg Vorbis 写回原样保留头部，仅支持单声道/立体声，拒绝非零 Matroska CodecDelay、非末包的 DiscardPadding、负 DiscardPadding 或超过末包的尾部裁剪）；原生 FLAC 文件、纯 FLAC 音轨的 Matroska 或 Ogg FLAC 也可换封装为 Ogg FLAC（`ogg`/`oga` 输出；保留 STREAMINFO、元数据块与评论标签、码流帧与总样本数，Ogg FLAC 写回原样保留元数据块，拒绝非零 Matroska CodecDelay/DiscardPadding），Ogg FLAC 音频还可换封装为 Matroska（保留 STREAMINFO/元数据块与码流帧）；WebM 输出接受 MP4、Matroska/WebM、Ogg 或 Enhanced FLV 输入，Matroska 输出接受 MP4、Matroska/WebM、FLV、MPEG-TS、Ogg 或 AVI 输入（Matroska/WebM 纯音频单音轨 AAC/AC-3/E-AC-3/MP3/Opus/Vorbis/FLAC 亦可，保留 CodecPrivate/CodecDelay/DiscardPadding，Vorbis 拒绝源 DiscardPadding，AC-3/E-AC-3/MP3/FLAC 不保留 CodecDelay/DiscardPadding；MPEG-TS 支持 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus、纯音频 Opus/AAC/AC-3/E-AC-3/MP3 或纯视频 H.264/HEVC，参数集写 avcC/hvcC、Annex B 转长度前缀、AAC 剥 ADTS 写 ASC、Opus 解析 DVB access unit 并按首尾 trim 写 CodecDelay/DiscardPadding，去 TS lead-in，AAC priming/尾部裁剪不能表达；AVI 输入支持 H.264 + 可选 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，Annex B 集齐 SPS/PPS 写 avcC 并剥除参数集转长度前缀样本，strf avcC 的长度前缀样本直接复制，AAC 取 ASC、MP3 按帧头拆帧，视频按 strh 固定帧率定时、无 B 帧重排，INFO 标签写入 Matroska Tags），MPEG-TS 输出接受 MPEG-TS、MP4、Matroska/WebM、FLV、Ogg 或 AVI 输入（MPEG-TS 输入可重写 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 或纯音频单音轨 AAC/AC-3/E-AC-3/MP3/Opus，纯音频时间戳按最小合法 PTS 归零、AAC 重新封装 ADTS、Opus 写回 DVB start/end trim、AC-3/E-AC-3/MP3 按帧拆分；MP4 支持 H.264/HEVC + AAC-LC/AC-3/E-AC-3/Opus 与纯音频 AAC-LC/AC-3/E-AC-3/Opus，纯音频 AAC 封装 ADTS、AC-3/E-AC-3 原样拷贝，Opus 按编辑列表的 pre-skip/尾部丢弃写 DVB access unit 的 start/end trim；Ogg 仅 Opus；AVI 输入支持 H.264 + 可选 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，视频按 strh 固定帧率顺序定时并转 Annex B 前置参数集，AAC 封装 ADTS、MP3 按帧头拆帧，A/V 与纯视频带 1.4 秒 lead-in，纯音频从零开始），FLV 输出接受 MP4、Matroska、MPEG-TS、Ogg、FLV 或 AVI 输入（单 H.264/HEVC/VP9/AV1 视频轨 + 可选 AAC/MP3/Opus 音轨或纯音频 AAC/MP3/Opus，纯音频 Ogg 仅 Opus，Opus 用 Enhanced FLV，MP4/Matroska/FLV 输入的 VP9/AV1 写 Enhanced FLV 序列头（vpcC/av1C）与无 composition time 的 CodedFrames；FLV 输入可原地重写 H.264/HEVC/VP9/AV1 + AAC/MP3/Opus、纯音频 AAC/MP3/Opus 或纯视频 H.264/HEVC/VP9/AV1，保留包/时间戳与 onMetaData 标签；AVI 输入支持 H.264 + 可选单声道/立体声 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，按 strh 固定帧率定时，INFO 标签写入 onMetaData），MP4 输出接受 MP4、Matroska/WebM、FLV、MPEG-TS、Ogg 或 AVI 输入（MP4 输入可重写 H.264/HEVC/VP9/AV1 视频 + 音频、纯音频单音轨 AAC/Opus/MP3/AC-3/E-AC-3 或纯视频 H.264/HEVC/VP9/AV1，MPEG-TS 仅 H.264/HEVC + AAC/AC-3/E-AC-3/MP3/Opus 或纯音频 Opus/AAC/AC-3/E-AC-3/MP3，参数集写 avcC/hvcC、Annex B 转长度前缀、AAC 剥 ADTS 写 ASC、MP3 按帧头拆帧、Opus 解析 DVB access unit 并写 dOps/编辑列表，去 TS lead-in，AAC priming/尾部裁剪不能表达；Ogg 仅 Opus；AVI 输入支持 H.264 + 可选 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，Annex B 集齐 SPS/PPS 写 avcC 并剥除参数集，strf avcC 的长度前缀样本直接复制，AAC 取 ASC、MP3 按帧头拆帧，视频按 strh 固定帧率顺序定时、无 B 帧重排，INFO 标签按 MP4 支持的键写入）。AVI 输出接受 MP4、Matroska、MPEG-TS、AVI 或 FLV 输入（MP4/Matroska/MPEG-TS/FLV 输入为单 H.264 视频轨 + 单 AAC/MP3 音轨，或无音轨的纯视频 H.264 单轨，或无视频轨的纯音频 AAC/MP3 单轨；H.264 样本转 Annex B 并在每帧前置参数集，AAC 写入 AudioSpecificConfig 与原始帧，MP3 保持帧边界并用 MPEGLAYER3WAVEFORMAT；纯视频路径仅写 `00dc` 视频块，纯音频路径仅写 `00wb` 音频块，MP4/Matroska/FLV 输入保留 INFO 标签、MPEG-TS 路径不写标签；FLV 输入宽高取 onMetaData（缺失时 SPS），帧率取 onMetaData 或视频时间戳最小间隔，onMetaData 标签转小写写入 INFO；AVI 输入可原地重写 H.264 + 可选 AAC/MP3、纯视频 H.264 或纯音频 AAC/MP3，保留 INFO 标签、视频 fourcc/帧率与载荷，MP3 按帧头重新分帧，带 avcC 的 H.264 样本转 Annex B，无 ASC 的 AAC 拒绝，流级标题不保留；AVI 无时间戳和编辑列表，B 帧呈现时间与 AAC priming/尾部裁剪不能表达，视频帧率按首帧时长或 DTS/时间戳最小间隔推导，音视频按时间交错）。ASF 重封装会保留标题、作者、评论、流派等元数据。`dump-packets`、`extract-frame` 和 `decode-audio` 的 `--seek` 使用相对文件起点的秒数；MPEG-TS 的 1.4 秒 PTS 偏移会自动处理，音频 seek 使用音频包而不是视频关键帧；Ogg Vorbis/FLAC/Speex/Opus 音频包与 Ogg/Theora 关键帧也支持 seek，其中 Vorbis 按回溯得到的每包起始时间戳定位。

```sh
moon run --target wasm cmd/remux -- input.mkv --output output.mkv
moon run --target wasm cmd/remux -- input.ts --output output.ts
moon run --target wasm cmd/remux -- input.mp4 --output output.mp4
moon run --target wasm cmd/remux -- input.mp4 --output output.ts
moon run --target wasm cmd/remux-asf -- input.wmv --output output.wmv
moon run --target wasm cmd/dump-packets -- input.mkv --seek 0.5 --stream 0 --limit 1
moon run --target wasm cmd/extract-frame -- input.ts --seek 0.5 --index 0 --format yuv --output frame.yuv
moon run --target wasm cmd/decode-audio -- input.mkv --seek 1.0 --output tail.wav
```

MP4 → MPEG-TS 支持一条 H.264 或 HEVC 视频轨和可选的一条 AAC-LC、AC-3 或 E-AC-3 音轨。视频转为 Annex B，AAC-LC 加上 ADTS 头，压缩数据保持不变。输出为 188 字节包的 MPEG-TS，保留 B 帧 PTS/DTS 差值和音视频相对时序。输入需未加密，视频从关键帧开始，字幕和多音轨组合暂未支持。

### HLS 写入

`write-hls` 把 H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 打包为 HLS VOD 目录：MPEG-TS 分片支持 AAC、AC-3 或 E-AC-3，fMP4 分片支持 AAC、Opus、AC-3 或 E-AC-3。分片从视频关键帧开始，按 `--segment-time` 目标时长切分；fMP4 会生成 `init.mp4` 和 version 7 播放列表，HEVC 使用 `hvc1` init，Opus 使用 `dOps` 并保留 pre-skip，AC-3/E-AC-3 使用 `dac3`/`dec3` 和 priming edit list，TS 的 HEVC/AC-3/E-AC-3 PMT stream type 分别为 `0x24`/`0x81`/`0x87`。

```sh
moon run --target wasm cmd/write-hls -- input.mp4 --output-dir hls-ts --format ts --segment-time 2
moon run --target wasm cmd/write-hls -- input.mp4 --output-dir hls-fmp4 --format fmp4 --segment-time 2
moon run --target wasm cmd/write-hls -- input.mp4 --output-dir hls-aes --format fmp4 --key-file key.bin --iv 000102030405060708090a0b0c0d0e0f
```

`--key-file` 必须是 16 字节 AES-128 密钥，输出目录会包含播放列表引用的 `key.bin`（可用 `--key-uri` 改名）。TS 未指定 `--iv` 时按 `--media-sequence` 生成逐分片 IV；fMP4 的 init 与 media 必须共用显式 IV，因此未指定时会使用 sequence 0 的固定 IV 并写入 `EXT-X-KEY`。用 FFmpeg 验证本地密钥时需加 `-allowed_extensions ALL`。

当前只支持单 H.264/HEVC 视频和单音频，不做字幕或多音轨；TS 接受 AAC/AC-3/E-AC-3，fMP4 接受 AAC/Opus/AC-3/E-AC-3。AAC priming 与末帧填充按源样本保留，Opus pre-skip 写入 `dOps`，AC-3/E-AC-3 priming 写入 `elst`；音视频 DTS 在公共时间基归一化后再分别换算，避免混合 timescale 造成整体偏移。

### DASH 写入

`write-dash` 把 H.264/HEVC+AAC/Opus/AC-3/E-AC-3 MP4 打包为静态 DASH VOD 目录，生成 `manifest.mpd`、视频/音频 init segment 和带 `sidx` 的 fMP4 分片。分片从视频关键帧开始，MPD 使用 `SegmentTimeline`；AAC 启动延迟按完整帧修剪，Opus 保留全部样本并在 `dOps` 中写入 pre-skip，AC-3/E-AC-3 使用 `dac3`/`dec3` init 和 priming edit list，同时保留原始负 DTS。可选 CENC AES-CTR 加密会写入 `encv`/`enca`、`sinf`/`tenc`、`pssh`、`senc`/`saiz`/`saio` 和 MPD `ContentProtection`。

```sh
moon run --target wasm cmd/write-dash -- input.mp4 --output-dir dash --segment-time 2
moon run --target wasm cmd/write-dash -- input.mp4 --output-dir dash-cenc --segment-time 2 \
  --key-file key.bin --kid 101112131415161718191a1b1c1d1e1f
```

`--key-file` 必须是 16 字节 AES-128 密钥，`--kid` 必须是 16 字节十六进制 KID，两者需同时提供。当前只支持单视频和单 AAC/Opus/AC-3/E-AC-3 音频，不做 DRM 许可证协商、字幕、多音轨或直播；HEVC 的 MPD codecs 标签使用通用 `hvc1.1.6.L93.B0`。

IEC 61937 支持读写大端与小端裸 `.spdif`。也可读取 WAV、Wave64 的小端封装和 RIFX 的大端封装。

**其他边界**　H.264 SP/SI、硬件加速、完整滤镜图和 DRM 密钥协商均未覆盖。各格式的具体限制和验证样例见[移植记录](doc/PORTING_HISTORY.md)。

### 裸 H.264 Annex B

`probe`、`dump-packets` 和 `extract-frame` 可直接读取 `.h264`、`.264`、`.avc` 等裸 Annex B 流。分包以访问单元为单位，时间戳沿用 FFmpeg 裸视频解复用器的默认 25 fps；码流自带 SPS/PPS 时无需额外 extradata 文件。

```sh
moon run --target wasm cmd/probe -- -show_format -show_streams input.h264
moon run --target wasm cmd/dump-packets -- input.h264 --limit 10
moon run --target wasm cmd/extract-frame -- input.h264 --index 0 --output frame.yuv
```

### 音频淡入、淡出与交叉淡化

`decode-audio` 支持 `--fade-in 秒[:曲线]`、`--fade-out 秒[:曲线]` 和 `--crossfade 文件 秒[:淡出曲线[:淡入曲线]]`。曲线采用 FFmpeg 的名称，例如 `tri`、`qsin`、`hsin`，默认 `tri`。交叉淡化要求两段音频的声道布局一致，第二段会重采样到第一段的输出采样率。

```sh
moon run --target wasm cmd/decode-audio -- intro.wav --crossfade track.wav 1:qsin:qsin --fade-out 0.5:hsin --output joined.wav
```

默认将两段音频的尾部和头部交叠。加上 `--crossfade-no-overlap` 后，两段各自淡化再首尾拼接。若同时指定首尾淡化，则在拼接后的结果上执行。

### 静音检测

`decode-audio --silencedetect 秒[:阈值]` 在 JSON 摘要中输出静音区间，包含起止样本、起止秒数和持续时间。阈值可用线性幅度或 dB，默认幅度为 0.001，即 −60 dB。默认合并判定各声道，`--silencedetect-mono` 则逐声道报告，声道编号从 0 开始。检测使用重采样和音频滤镜处理后的 PCM，时间从结果的首个样本算起。

```sh
moon run --target wasm cmd/decode-audio -- input.wav --silencedetect "0.5:-60dB" --silencedetect-mono
```

### 响度测量与标准化

```sh
moon run --target wasm cmd/decode-audio -- input.wav --loudness
moon run --target wasm cmd/decode-audio -- input.wav --af "loudnorm=I=-20:TP=-1:LRA=12" --loudness --output normalized.wav
```

`--loudness` 在 JSON 摘要中输出整体响度（LUFS）、响度范围（LU）、相对门限（LUFS）和估算真实峰值（dBTP）。测量针对执行完滤镜后的 PCM，支持单声道和立体声，真实峰值通过升采样到 192 kHz 估算。没有通过门限的音频会报告 `integrated_lufs: null`。

`loudnorm` 默认先测量当前音频，符合峰值和响度范围约束时，在原采样率施加恒定增益。也可直接传入 FFmpeg 的 `measured_I`、`measured_TP`、`measured_LRA` 和 `measured_thresh`。`dual_mono=1` 按双扬声器播放的方式计量单声道输入。

恒定增益无法满足约束时，会切换到动态增益和真峰限制。也可用 `linear=0` 直接进入动态模式。动态模式支持单声道和立体声，输出采样率为 192 kHz，可通过后续的 `aresample` 改写：

```sh
moon run --target wasm cmd/decode-audio -- input.wav --af "loudnorm=I=-16:TP=-2:LRA=7:linear=0,aresample=48000" --output normalized.wav
```

### 多轨混音

```sh
moon run --target wasm cmd/decode-audio -- voice.wav --mix music.wav --mix room.wav --amix "weights=1 0.25 0.15:duration=first" --output mix.wav
```

`--mix` 可以重复使用。附加音轨从第一个样本开始与主轨对齐，并转换为主轨的采样率与声道布局。混音在交叉淡化之后、`--af` 之前执行。

- `duration` 默认取最长音轨，也可以用 `shortest` 取最短音轨，或用 `first` 跟随主轨。
- `weights` 按输入顺序用空格分隔，主轨在前。未逐一指定时，后续轨道沿用最后一个权重。默认各轨权重为 1。
- 默认按有效权重归一化，负权重反相。`normalize=0` 按权重的绝对值直接相加，与 FFmpeg 的行为一致。
- `dropout_transition` 默认 2 秒，设为 0 可在音轨结束时立即重新分配增益。非零过渡按样本平滑更新，FFmpeg 按输出帧更新，因此过渡区的 PCM 可能有差异。

### 音频裁切、延迟与补静音

`decode-audio --af` 按顺序执行逗号分隔的音频滤镜。每项以当前 PCM 的起点和采样率为准，滤镜链在交叉淡化之后、首尾淡化和静音检测之前执行。

```sh
moon run --target wasm cmd/decode-audio -- input.wav --af "atrim=start=1.25:end=4.5,adelay=80|120,apad=whole_dur=4" --output edited.wav
```

- `atrim` 按半开区间保留样本。用 `start_sample`、`end_sample` 指定样本位置，或用 `start`、`end` 指定时间。`duration` 可代替结束位置。
- `adelay` 用 `|` 分隔各声道延迟。默认单位为毫秒，也接受 `ms`、整数秒的 `s` 和整数样本的 `S`。`all=1` 将最后一个延迟值用于剩余声道。
- `apad` 用 `pad_len` 或 `pad_dur` 指定追加量，也可用 `whole_len` 或 `whole_dur` 指定补齐后的最短长度。
- `areverse` 倒放整段音频，保持声道顺序。
- `aloop=loop=2:size=8000:start=0` 从样本 0 开始取最多 8000 个样本，额外播放两遍，再继续播放余下的音频。当前支持有限次数和样本位置。实现按完整 PCM 缓冲区定位片段，当 `start` 位于 FFmpeg 输入音频帧内部时，输出可能与上游不同。
- `afade=t=out:st=2:d=0.5:c=tri` 从当前 PCM 的第 2 秒开始做 0.5 秒线性淡出。也可用 `ss` 和 `ns` 指定起始样本和长度。曲线可沿用 `--fade-in` 和 `--fade-out` 支持的名称。
- `acrossfade=inputs=2:nb_samples=44100:duration=…:overlap=1:curve1=tri:curve2=tri` 在 `--af` 中把主输入与 `--sidechain FILE` 提供的额外输入依次交叉淡化（`inputs` 等于主输入加 sidechain 文件数，须一致；一次链只允许一个 acrossfade，不能与其他使用 `--sidechain` 的滤镜同用）。`nb_samples`/`ns` 是交叉样本数（1–214748364，默认 44100）；`duration`/`d` 为时间（最大 60 秒，非 0 时覆盖 `nb_samples`）；`overlap=0` 时分别淡出/淡入后拼接而不重叠；`curve1`/`curve2` 是淡出/淡入曲线（24 个名字或 -1–22）。额外输入会先重采样到主输入当前采样率，要求声道数和布局一致。多输入时中段短于两倍交叉长度的部分按上游队列规则保留后半段给下一次淡出。
- `aecho=0.8:0.9:60|120:0.3|0.2` 添加两次回声，延迟单位为毫秒，每个延迟对应一个衰减系数。输出会保留最后的回声尾音。
- `highpass=f=80,lowpass=f=3500` 衰减 80 Hz 以下的低频和 3500 Hz 以上的高频。支持一阶或二阶（`p=1` 或 `p=2`）、带宽类型和数值（`t`、`w`）、混合比例（`m`）和系数归一化（`n`）。使用双精度、直接 I 型，对全部声道处理。
- `equalizer=f=2500:t=q:w=1:g=4` 提升 2500 Hz 附近的频段，`g` 指定增益（dB）。`bandreject=f=50:t=h:w=8` 用陷波滤镜抑制 50 Hz 附近的交流嗡声。两者均为二阶，支持与高通、低通相同的带宽、混合及归一化选项。
- `bandpass=f=1500:t=h:w=800` 保留中心频率附近的频段，`csg=1` 可启用固定裙边增益。`allpass=f=1000:order=1` 调整相位，默认 `mix=1` 时保持各频率的幅度，支持一阶和二阶。两个滤镜均使用双精度直接 I 型，处理全部声道。
- `bass=f=120:g=4,treble=f=3500:g=-3` 提升低频并削减高频。`f` 指定搁架的过渡频率，`g` 指定增益（dB）。默认使用二阶滤波，可用 `p=1` 切换为一阶。`lowshelf` 和 `highshelf` 的选项相同，搁架边缘的算法不同。
- biquad 类滤镜（`bass`、`treble`、`lowshelf`、`highshelf`、`tiltshelf`、`biquad`、`highpass`、`lowpass`、`equalizer`、`bandpass`、`bandreject`、`allpass`）用 `r`/`precision` 选计算精度：`s16`、`s32`、`f32`、`f64`，用 `a`/`transform` 选差分方程的形式：`di`、`dii`、`tdi`、`tdii`、`latt`、`svf`、`zdf`（默认 `di`）。用 `b`/`blocksize`（0 到 32768）开启分块模式：每块先正向滤波，再和前一块一起反向滤波，第一个块的输出被丢弃，流结束时补上最后一块的后半段，所以样本数不变。`allpass` 没有这个选项。不写时按 FFmpeg 的格式协商决定：滤镜用它输入链接上的采样格式，这个格式由整条链上各滤镜支持的格式、自动插入的格式转换和输出格式一起定下来（同一个邻居放在前面或后面，结果可能不同）。本实现按 `avfiltergraph.c` 的合并、归约、调序、选取四步照做，输出格式按 `s16` 算。
- `tiltshelf=f=3000:w=0.5:g=6` 是倾斜搁架：低频提升 `g` dB、高频衰减 `g` dB（直流幅度增益 `10^(g/20)`，奈奎斯特增益为其倒数），`p=1` 或 `2`、带宽、混合、归一化、精度、变换和分块选项与 `bass`/`treble` 相同，边缘算法沿用 `treble` 同组搁架但 `A=10^(g/20)` 并在归一化后再把分子系数除以 `A`。
- `biquad=a0=1:a1=0:a2=0:b0=1:b1=0:b2=0` 直接给定二阶 IIR 系数（默认 `a0=1`，其余为 0，范围 ±2^31），按 `a0` 归一化；`mix`、`normalize`、`precision`、`transform`、`blocksize` 与上述 biquad 类滤镜相同。`transform=zdf` 时与上游一致，直接使用原始 `a0..b2`（不归一化也不受 `normalize` 影响）。
- `acompressor=threshold=-18dB:ratio=3:attack=10:release=150` 压缩超过阈值的音量峰值。`agate=threshold=-40dB:range=0.05` 衰减阈值以下的底噪。两者使用当前音频作检测输入，所有声道共用同一个增益包络，`attack` 和 `release` 的单位为毫秒。`agate` 的 `mode=upward` 需要正的线性阈值。
- `--sidechain voice.wav --af "sidechaincompress=threshold=-24dB:ratio=4:attack=10:release=200"` 用旁白控制主轨音量。`sidechaingate` 用同一输入方式控制门限。`level_sc` 只调整检测音轨的增益。检测音轨保留自身声道布局，自动转换到滤镜当前采样率，从第一个样本与主轨对齐。输出保留两路重叠的全部样本，FFmpeg 的流式滤镜有时会在输入结束时提前截断。
- `extrastereo=m=1.5` 放大左右声道的差异，`m=0` 消除声道差异，`m=-1` 交换左右声道。`stereowiden=delay=20:feedback=0.3:crossfeed=0.3:drymix=0.8` 使用延迟和交叉馈送拓宽声场，`delay` 的单位是毫秒。两个滤镜都将输入转换为双声道后处理。
- `alimiter=limit=0.8:attack=5:release=50:level=0:latency=1` 使用前瞻限制各声道的采样峰值。`level=0` 关闭自动增益，`latency=1` 补偿前瞻延迟并保留尾部样本。`attack` 和 `release` 的单位是毫秒。
- `silenceremove=start_periods=1:start_threshold=-50dB:stop_periods=-1:stop_duration=0.25:stop_threshold=-50dB` 去掉开头静音，并在检测到持续静音时停止输出，恢复有声后继续。支持 `rms`、`avg`、`peak` 三种检测方式，以及 `any`、`all` 声道判定。输出使用连续时间轴。
- `pan=stereo|FL=FR|FR=FL` 交换左右声道，`pan=mono|c0<FL+FR` 将左右声道等权混合成单声道。`=` 使用指定增益，`<` 按该行增益绝对值之和归一化。可用声道名或 `c0`、`c1` 等索引指定输入，分配的输出声道布局会随音频导出。16 位加权混音使用 FFmpeg 标量路径的系数精度，增益较大时可能与 FFmpeg 的 SIMD 路径产生低位差异。
- `dcshift=shift=-0.05` 将所有声道的采样值下移 0.05，用于修正已知的直流偏移。`asoftclip=type=tanh:threshold=0.8:oversample=4` 使用双精度软削波平滑峰值，并做 4 倍过采样。支持 `hard`、`tanh`、`atan`、`cubic`、`exp`、`alg`、`quintic`、`sin` 和 `erf` 曲线。
- `tremolo=f=5:d=0.6` 让音量以 5 Hz 周期起伏。`vibrato=f=6:d=0.4` 用周期变化的分数延迟产生音高颤动。两者的 `f` 单位为 Hz，`d` 取 0 至 1。`vibrato` 以静音填充起始延迟，深度为 0 时延迟保持固定。
- `chorus=0.6:0.9:40|60:0.4|0.3:0.25|0.4:2|3` 叠加两路缓慢摆动的回声。两组 `in_gain`、`out_gain` 之后，`delays`、`decays`、`speeds`、`depths` 四个列表用 `|` 分隔，长度必须相同，单位依次为毫秒、系数、Hz、毫秒。输出保留最长摆动长度的尾音。摆动长度按 FFmpeg 的单精度除法计算。
- `flanger=delay=5:depth=5:regen=50:width=71:speed=2:shape=t:phase=50:interp=quadratic` 用带反馈的摆动延迟做镶边。`regen` 和 `width` 为百分比，`phase` 是相邻声道的相位差百分比，`shape` 取 `t` 或 `s`，`interp` 取 `linear` 或 `quadratic`。全程双精度。
- `aphaser=in_gain=0.9:out_gain=0.74:delay=3:decay=0.4:speed=0.5:type=s` 让一系列陷波在频谱上移动。`delay` 单位为毫秒，`type` 取 `t` 或 `s`。整数 PCM 的输出按 FFmpeg 的做法在整数单位上截断，反馈过强溢出时回绕到采样格式的范围。
- `haas=middle_source=mid:middle_phase=0:level_in=1:level_out=1:side_gain=1` 延迟两侧信号来加宽立体声，输入会先转换为双声道。`middle_source` 取 `left`、`right`、`mid`、`side`；左右各有 `delay`（毫秒）、`balance`、`gain`、`phase` 四个选项可调，前缀为 `left_` 和 `right_`。五声道输入先按浮点下混到双声道，与 FFmpeg 自动插入的重采样一致。
- `compand=attacks=0.05:decays=0.2:points=-80/-80|-15.1/-15.1|0/-3.3:soft-knee=6:gain=-3.1:delay=0.005` 按传输函数压缩或扩展动态范围。`points` 是以 dB 表示的输入电平到输出电平的对应关系，用 `|` 分隔（也可用空格），输入电平必须递增，最外侧的点可写成 `-inf` 或 `inf`。`attacks` 和 `decays` 是各声道的启动与释放时间，单位为秒，长度必须相同，最后一个值覆盖其余声道。`soft-knee` 是拐点宽度，`gain` 是整体增益（dB），`volume` 是检测器的初始电平（dB），`delay` 是前瞻延迟（秒）。带 `delay` 时输出长度与输入相同。
- `amerge=inputs=2:layout_mode=legacy` 把多路输入的声道拼成一路多声道。`layout_mode` 取 `legacy`、`reset` 或 `normal`：`legacy` 按声道编号排序，编号重复时改用声道数的默认布局；`reset` 不指定输出布局；`normal` 保留输入顺序，只有声道编号递增时才给出原生布局，否则输出是无掩码的自定义布局。主文件是第 1 路输入，每个 `--mix` 文件依次是第 2、3… 路，`inputs` 必须与输入总数相等。
- `join=inputs=2:channel_layout=5.1:map=1.0-BL|1.1-BR` 按映射把各路输入的声道送到指定输出声道。`map` 的每一项写成 `输入流.输入声道-输出声道`，输入声道可用名字（`FR`）或从 0 开始的序号，输出声道用名字。多项用 `|` 分隔。自动映射先完成所有同名匹配，再用剩余输入声道填补空位。`channel_layout` 接受布局名或 `FL+FR+FC` 这样的写法。`5.1` 指后置环绕，侧环绕写作 `5.1(side)`。`amerge` 和 `join` 必须写在 `--af` 的第一位，且不能与 `--amix` 同时使用。
- `channelmap=map=FR|FL:channel_layout=stereo` 交换立体声的左右声道。按输出顺序列出输入，或写成 `0-FR|1-FL` 这样的显式映射。也可用 `channelmap=channel_layout=mono` 选取首个声道，或用 `channelmap=map=0|0` 把它复制到两个声道。布局沿用项目的 32 位声道掩码。
- `stereotools=mode=lr>ms:level_in=0.8:balance_in=-0.4:slev=0.6:mlev=1.5:base=0.5:delay=5:phase=30` 对双声道做电平、平衡、中侧矩阵、静音、反相、声场基准、延迟和相位的组合处理，输入会先转换为双声道。`mode` 取 `lr>lr`、`lr>ms`、`ms>lr`、`lr>ll`、`lr>rr`、`lr>l+r`、`lr>rl`、`ms>ll`、`ms>rr`、`ms>rl`、`lr>l-r`；`delay` 单位为毫秒，正值延迟右声道；`softclip=1` 配合 `sclevel` 做软削波；`bmode_in`、`bmode_out` 取 `balance`、`amplitude` 或 `power`。
- `crossfeed=strength=0.2:range=0.5:slope=0.5` 把对侧声道的一部分混入本侧，让耳机听感接近音箱，输入会先转换为双声道。`strength` 设定高频的衰减量（`strength × 30` dB），`range` 设定声场宽度（过渡频率为 `2100 × (1 - range)` Hz），`slope` 设定搁架边缘。只支持默认的 `block_size=0`。
- `deesser=i=0.5:m=0.5:f=0.5:s=o` 用两个交替的检测器衰减齿音。`i` 是强度，`m` 是最大衰减，`f` 是检测频率，`s` 取 `i`（原样输出）、`o`（处理后）或 `e`（只输出被去掉的部分）。三个数值都取 0 至 1。
- `speechnorm=peak=0.95:expansion=2:compression=2` 把安静的片段放大、响亮的片段压低，让语音音量更均匀。输入按符号相同的连续采样分段，每段一个增益，增益在段与段之间按 `raise`、`fall` 限速变化；`threshold` 配合 `invert=1` 可以只处理低于阈值的部分，`rms` 设定目标均方根电平。按上游默认的单精度路径计算；链里出现 biquad、`alimiter`、`acompressor`、`tremolo`、`vibrato`、`stereotools`、`crossfeed`、`deesser`、`flanger`、`haas`、`compand` 或 `dynaudnorm` 时改走双精度路径，后一组里的 `alimiter`、`acompressor`、`tremolo`、`stereotools`、`crossfeed`、`haas` 只有写在 `speechnorm` 前面才算。`link=1` 让各声道共用增益并在段内渐变，但它的结果取决于参考实现的分帧长度，本实现按整段处理，会有少量采样相差几个 LSB。`channels` 只接受 `all`。
- `dynaudnorm=framelen=500:gausssize=31:peak=0.95:maxgain=10` 按固定长度的帧做动态响度归一化：每帧算出所需增益，用高斯窗平滑后渐变施加。`framelen` 是帧长（毫秒），`gausssize` 是平滑窗长度（会取成奇数），`targetrms` 设定目标均方根电平，`maxgain` 限制最大放大倍数，`overlap` 让相邻帧重叠，`coupling=0` 让各声道独立，`correctdc=1` 去直流，`compress` 启用软压缩，`threshold` 让峰值不超过它的帧保持原增益。`channels` 只接受 `all`，`curve` 不支持。
- `anull` 和 `acopy` 原样输出输入，用于占位或调试。`asetnsamples=n=1024:p=1` 在 FFmpeg 里调整每帧的采样数；本实现按整段 PCM 处理，帧边界不保留，所以只有 `p=1`（默认）有效果：输入末尾补静音到 `n` 的整数倍，`p=0` 时原样输出。
- `crystalizer=i=2:c=1` 用相邻采样的差值做噪声锐化：`i` 是强度（-10 到 10，负值反向），`c=0` 关闭到 ±1 的裁剪。强度为正按上游默认的单精度路径计算，链里在它之前出现 biquad、`alimiter`、`acompressor`、`tremolo`、`vibrato`、`stereotools`、`crossfeed`、`deesser`、`flanger`、`haas`、`compand`、`dynaudnorm` 或双精度路径的 `speechnorm` 时改走双精度。
- `acontrast=contrast=33` 用 `sin(d + contrast · sin(4d))` 做无状态动态范围整形，`contrast` 取 0 到 100，实际系数是它除以 750。与参考有约万分之四个采样相差 1 LSB，来自单精度 `sinf` 与 glibc 的末位差。
- `aderivative` 输出相邻采样的一阶差分，`aintegral` 输出累加和。差分按上游协商的格式计算：s16 输入走带裁剪的 16 位差，s24/s32 输入走饱和的 32 位差，浮点输入走单精度，链在双精度域（如前面有 `dynaudnorm`）时走双精度；积分只有单、双精度两条路，默认单精度。
- `earwax` 用两组 32 抽头 FIR 交叉馈送加宽立体声，只支持 16 位双声道 44100 Hz：输入会先重采样到 44100 并转换为双声道，再按 16 位整数算卷积，输出带上游的单采样延迟。
- `virtualbass=cutoff=250:strength=3` 从立体声中合成一条虚拟低音 LFE：输入先转换为双声道，输出变为 FL、FR、LFE 三声道（2.1），左声道在 `cutoff` 处低通后经 `vb_fun` 整形并以 `strength` 决定的速率调制。双精度计算。
- `compensationdelay=mm=5:cm=34:m=12:dry=0:wet=1:temp=20` 按声音在指定温度下走过给定距离的时间延迟信号：`m`、`cm`、`mm` 是距离三段，`temp` 是摄氏温度（-50 到 50），`dry`、`wet` 混合原信号与延迟信号（0 到 1）。双精度计算。
- `acrusher=level_in=1:level_out=1:bits=8:mix=0.5:mode=lin:dc=1:aa=0.5:samples=1:lfo=0:lforange=20:lforate=0.3` 降低比特分辨率：`bits` 是量化位数，`mode` 取 `lin` 或 `log`，`aa` 让量化台阶之间做正弦过渡，`samples` 让每 N 个采样保留一个（采样保持），`lfo=1` 用 `lforate`（Hz）在 `samples ± lforange/2` 范围内摆动保留间隔，`dc` 在量化前后缩放电平。双精度计算，取整照上游走单精度 `roundf`。
- `atilt=freq=10000:slope=0:width=1000:order=5:level=1` 把频谱按 `slope`（-1 到 1）倾斜：`order` 个一阶节铺在 `freq` 到 `freq + width` 之间，系数双精度设计后按上游默认的单精度路径级联；链在双精度域（如前面有 `dynaudnorm`）时改走双精度。
- `aemphasis=level_in=1:level_out=1:mode=reproduction:type=cd` 施加或去除历史重放曲线的预/去加重。`mode=production` 是预加重，`reproduction` 是去加重；`type` 取 `col`、`emi`、`bsi`（78 转唱片）、`riaa`、`cd`（默认）、`50fm`、`75fm`、`50kf`、`75kf`。前六类是二阶节加砖墙低通，两个 FM-KF 是 RBJ 高搁架。双精度计算。
- `adecorrelate=stages=6:seed=-1` 用每声道级联的随机延迟全通节打散声道相关性。`stages` 取 1 到 16，`seed=-1` 在参考里是随机种子（两次运行结果不同），本实现固定用 0x1234ABCD；要与参考逐字节对拍就显式写 `seed=N`。双精度计算。
- `asupercut=cutoff=20000:order=10:level=1` 切掉截止频率以上的超高频，`order` 取 3 到 20（奇数时含一阶节），截止到达奈奎斯特时原样输出。`asubcut=cutoff=20` 用同一结构切次声；`asuperpass=centerf=1000:order=4:qfactor=1` 和 `asuperstop` 是 Butterworth 带通与带阻，`qfactor` 控制谐振。系数双精度设计，运算按上游默认的单精度；链在双精度域时改走双精度。
- `apulsator=level_in=1:level_out=1:mode=sine:amount=1:offset_l=0:offset_r=0.5:width=1:timing=hz:hz=2` 用两个低频振荡器在左右声道间摆动声像，`mode` 取 `sine`、`triangle`、`square`、`sawup`、`sawdown`；`timing=bpm`、`ms`、`hz` 选择 `bpm=`、`ms=`、`hz=` 哪个生效。只收立体声，其他布局会先转成立体声。双精度计算。
- `asubboost=dry=1:wet=1:boost=2:decay=0:feedback=0.9:cutoff=100:slope=0.5:delay=20:channels=all` 用反馈梳状滤波器提升低频，`delay` 是梳状延迟的毫秒数，`boost` 是增益上限。`channels` 取布局名（如 `stereo`、`3.0`）时只处理这些声道。双精度计算。
- `aexciter=level_in=1:level_out=1:amount=1:drive=8.5:blend=0:freq=7500:ceil=9999:listen=0` 给 `freq` 以上的频段添加谐波，`drive` 控制谐波量，`listen=1` 只听谐波。双精度计算。
- `afreqshift=shift=0:level=1:order=8` 把整个频谱平移 `shift` 赫兹，`aphaseshift=shift=0:level=1:order=8` 给信号加固定相移（`shift` 取 -1 到 1）。两条全通链默认单精度，链在双精度域时改走双精度。
- `adynamicsmooth=sensitivity=2:basefreq=22050` 做自适应平滑：信号的高频成分越多，截止频率升得越高（`sensitivity` 控制升幅，`basefreq` 是静止时的截止频率）。双精度计算。
- `adynamicequalizer=threshold=0:dfrequency=1000:dqfactor=1:tfrequency=1000:tqfactor=1:attack=20:release=200:ratio=1:makeup=0:range=50:mode=cutbelow:dftype=bandpass:tftype=bell:auto=off:precision=auto` 是动态均衡：检测频段（`dfrequency`、`dqfactor`、`dftype`）的响度越过 `threshold`（dB）时，按 `ratio` 削减或提升目标频段（`tfrequency`、`tqfactor`、`tftype`）。`mode` 取 `listen`、`cutbelow`、`cutabove`、`boostbelow`、`boostabove`；`auto` 取 `disabled`、`off`、`on`、`adaptive`，其中 `adaptive` 每帧（最多 4096 个采样）按最近一秒的峰值重设阈值。默认单精度，`precision=double` 或链在双精度域时走双精度。
- `mcompand=0.005;0.1 6 -47/-40;-34/-34;-17/-33 100|0;0.025 6 -38/-31;-28/-28;-0/-25 0` 是多频段 compand：频段用 `|` 分开，每个频段依次是「起音,衰减（多声道可给多对） 软拐点半径 传输曲线点 交叉频率 [延迟秒数 [初始检测电平 dB]]」，交叉频率为 0 的频段吃掉剩余的全部高频。因为滤镜链用逗号分隔，参数串里的逗号要写成英文分号。不带参数时用上游的默认五频段。双精度计算。
- `amultiply` 把主输入和 `--sidechain 文件` 给的第二路逐采样相乘，无选项。`axcorrelate=size=256:algo=best` 算两路在每个 `size` 窗口上的皮尔逊相关系数，窗口逐采样滑动；`algo` 取 `slow`（逐窗去均值）、`fast`（平方和增量，结果限幅到 ±1）或 `best`（增量均值加平方和，限幅，默认）。两路长度相同；本实现输出完整的 N 个采样，窗口越过末尾按静音算。
- `anlms=order=256:mu=0.75:eps=1:leakage=0:out_mode=o` 是归一化最小均方自适应滤波，`anlmf` 改用误差的三次方更新权重。第二个输入（期望信号）用 `--sidechain 文件` 提供。`out_mode` 取 `i`（输入）、`d`（期望信号）、`o`（期望减估计）、`n`（输入减估计）或 `e`（滤波器的估计值）。单精度计算；`precision` 键只检查取值是否合法，因为 n9.0.3 的参考实现对任何取值都按单精度运行。
- `aap=order=16:projection=2:mu=0.0001:delta=0.001` 是仿射投影自适应滤波（NLMS 的多投影推广，`projection` 是每次更新投影掉的过去误差个数，1 等价于 NLMS）。第二个输入（期望信号）用 `--sidechain 文件` 提供；`out_mode` 与 anlms 同义。`precision` 取 `auto`/`float`/`double`，`auto` 按协商出的格式走：单精度走 float 路径，双精度走 double 路径。FIR 点积按参考二进制的 x86-64 FMA 汇编逐位对齐。注意一处上游隐藏状态：LU 分解交换的是通道级持久的行指针数组，交换后不恢复，后续每个采样的消元都沿用交换过的行序，本实现照搬。位置参数按 order、projection、mu、delta 的顺序填。
- `arls=order=16:lambda=1:delta=2` 是递归最小均方自适应滤波，用逆协方差矩阵（`delta` 是其对角线初值）按 `lambda` 遗忘因子递推更新，收敛比 NLMS 快。第二个输入用 `--sidechain 文件` 提供；`out_mode` 与 `precision` 的语义和 aap 相同。位置参数按 order、lambda、delta 的顺序填。上游 FIR 游标从 `kernel_size-1` 起步、order 小于 kernel 时首个采样会从系数缓冲区前方的零页读入，本实现照搬。
- `hdcd=process_stereo=1:cdt_ms=2000:force_pe=0:analyze_mode=off:bits_per_sample=16` 是 HDCD 解码：从 16 位或 32 位整型 PCM 的最低位读控制码，按码做最多 6 dB 的增益和峰值延展。输入要协商成 s16/s32（否则报错），输出固定 s32。`bits_per_sample` 只对 32 位输入有意义，指明有效位数 16/20/24，最低位在 `32-bits_per_sample` 处。`analyze_mode` 的 lle/pe/cdt/tgm 用 300 Hz 提示音替换音频，在幅度上标出对应信息，用于检查解码。两处上游怪癖照搬：`process_stereo=0` 时每个声道读的是交织流（从本声道起逐样本读），双声道文件在这种模式下检不出码；`disable_autoconvert` 默认 1，本命令行从不自动转换，所以接受并忽略。没有码的 16 位输入只是左移 15 位，输出是输入的两倍。
- `volumedetect` 统计 16 位采样的直方图，音频原样通过，统计行按上游格式写到 stderr（`[Parsed_volumedetect] n_samples: …`、`mean_volume`、`max_volume`、`histogram_Ndb`）。输入协商成 s16，之后的滤波器仍在 s16 上。上游找最大值时会越界读一格，这里按语义处理；低于 −91 dB 的采样上游写越界且从不打印，这里直接不计入。
- `asdr`、`asisdr`、`apsnr` 比较主输入和 `--sidechain 文件`，每通道输出一行到 stderr（`SDR ch0: … dB`、`SI-SDR ch0: …`、`PSNR ch0: …`），主输入原样通过。只统计两路共有的帧和通道。精度按协商结果：链上出现双精度才走双精度，其余按单精度（乘积收窄到 float），所以 s16 和 f32 源都走单精度。
- `drmeter=length=3` 按块统计动态范围，每通道一行（`Channel 1: DR: …`）加一行 `Overall DR: …` 写到 stderr，音频原样通过。`length` 是块长（秒，0.01 到 10）。全程单精度。不足三块时 `last` 为零，输出 `-nan`；采样数恰好是整块数时输出 `No data, dynamic range not measurable`。
- `astats=length=0.05:measure_perchannel=…:measure_overall=…` 做时域统计，每通道一段加一段 `Overall` 写到 stderr（`[Parsed_astats] Channel: 1`、`DC offset: …`、`Bit depth: …` 等），音频原样通过。结果取决于进入滤镜的采样格式（位深、整数怎么归一化），按链上的格式协商决定。`measure_*` 用 `+`、`-` 增减测量项，名字同上游（`none`、`all`、`Min_level`、`RMS_peak` …）；只选 `Min_level`、`Max_level`、`Peak_level` 时走上游「只看最值」的捷径，整数格式的电平是原始整数。`metadata=1` 和非 0 的 `reset` 依赖帧，命令行没有帧，会报错。
- `ashowinfo` 按帧打印 `n:`、`pts:`、`pts_time:`、`fmt:`、`chlayout:`、`nb_samples:` 和 adler32 校验和到 stderr（每帧一行 `[Parsed_ashowinfo] …`），音频原样通过。CLI 没有帧，这里按 FFmpeg 解封装器的规则分帧：WAV 是 `采样率/10` 向下取 2 的整数次幂个样本（44100 Hz 是 4096），CAF 是 4096 字节。只支持 PCM 源和这两个容器；压缩源的帧由解码器决定，遇到会报错。校验和按链上协商出的采样格式的字节计算。
- `silencedetect=noise=0.001:duration=2:mono=0` 是只记录、不改变音频的静音检测滤镜：在 `--af` 中使用时与 `--silencedetect` 的 JSON 统计相互独立，处理后在 stderr 打印 `[Parsed_silencedetect] silence_start: …` 和 `silence_end: … | silence_duration: …`。`noise`/`n` 是线性幅度阈值（默认 0.001），`duration`/`d` 是最短静音时间（秒，最大 24 小时，默认 2 秒），`mono`/`m=1` 按声道分别检测（日志带 `channel: N | `）。
- `replaygain` 做 ReplayGain 扫描，结束时打两行到 stderr（`track_gain = -9.54 dB`、`track_peak = 1.000000`），音频原样通过。窗口是 50 ms（`采样率/20` 个样本）。只支持表里的 20 档采样率（8000 到 192000），其它采样率报错，先 `aresample`；不是立体声的输入按默认重映射规则转成立体声再算。
- `channelsplit` 是多输出滤镜，必须放在链的最后，并要求 `--output`：每路输出写一个单声道文件，文件名在扩展名前加声道名（`out.wav` 得到 `out_FL.wav`、`out_FR.wav`）。`channel_layout`（默认 `stereo`）是输入的布局，`channels`（默认 `all`）是要取的声道，写法有布局名、`FL+FR` 这样的声道列表、`0x3` 掩码、`2c` 声道数；位置参数先填 `channel_layout`。输入布局不同时先按默认规则混音（u8 输入的混音除外，见移植历史 §804）。同一个声道取两次报错。
- `acrossover` 把音频按分频点分成几个频带，也是多输出：必须放在链的最后，并要求 `--output`，每个频带写一个文件，文件名在扩展名前加频带序号（`out.wav` 得到 `out_0.wav`、`out_1.wav`…，低频在前）。`split` 是分频点（空格或竖线分隔，最多 16 个，要递增），`order` 是阶数（`2nd` 到 `20th`），`level` 是输入增益，`gain` 是各频带增益（可带 `dB`），`precision` 是 `auto`、`float` 或 `double`。不能和 `--fade-in`、`--fade-out` 一起用。
- `afwtdn=sigma=0:levels=10:wavet=sym10:percent=85:profile=0:adaptive=0:samples=8192:softness=1` 用快速小波变换做双精度音频降噪。支持全部 7 种小波（`sym2`、`sym4`、`rbior68`、`deb10`、`sym10`、`coif5`、`bl3`）、1–12 级分解（按帧长和小波长度自动钳制）、噪声采样（`profile`）与自适应噪声估计（`adaptive`），分帧延迟、重叠相加和尾帧冲洗与 FFmpeg n9.0.3 一致。
- `anlmdn=strength=0.00001:patch=2ms:research=6ms:output=o:smooth=11` 用非局部均值做单精度降噪。用 `output=i` 输出延迟后的原信号，用 `output=n` 输出估计的噪声。
- `anequalizer=c0 f=1000 w=100 g=-6 t=0` 为指定声道设置参数均衡。声道从 0 编号，多个频段用 `|` 分隔。命令行支持音频输出，曲线视频输出尚未接入。
- `adeclick=w=55:o=75:a=2:t=2:b=2:m=add` 用自回归模型找出并修补脉冲噪声（咔哒声）。`window`/`w` 是分析窗口的毫秒数，`overlap`/`o` 是窗口重叠的百分比，`arorder`/`a` 是自回归阶数（窗口长度的百分比），`threshold`/`t` 是检测门限，`burst`/`b` 把相邻的检出点连成一段一起修补，`method`/`m` 选 `add`（重叠相加，默认）或 `save`（重叠保留）。位置参数按 window、overlap、arorder、threshold、burst、method 的顺序填。
- `adeclip=w=55:o=75:a=8:t=10:n=1000:m=add` 用同样的模型修补削波：把直方图里堆积的电平当作削波电平，默认的阶数和门限比 `adeclick` 高。`hsize`/`n` 是直方图的格数；它没有 `burst`，位置参数的第五个是 hsize。两个滤镜只处理双精度平面，结束时在标准错误上报告 `Detected clicks in N of M samples (P%).`。
- `afftdn=nr=12:nf=-50:nt=w:rf=-38:om=o:ad=0.5:fo=1:nl=min:bm=1.25:gs=0` 用 FFT 做谱减法降噪。`noise_reduction`/`nr` 是降噪量，`noise_floor`/`nf` 是本底噪声（dB），`noise_type`/`nt` 选 `w`白噪、`v`黑胶、`s`虫胶或 `c`自定义（频带值用 `band_noise`/`bn` 给，`|` 或空格分隔，最多 15 个），`residual_floor`/`rf` 与 `track_residual`/`tr` 跟踪残余噪声，`track_noise`/`tn` 跟踪本底并用 `noise_link`/`nl`（`none`/`min`/`max`/`average`）在各声道间取统一值。`output_mode`/`om` 的 `i`/`o`/`n` 分别输出原信号、降噪后信号和被去掉的噪声；`adaptivity`/`ad`、`floor_offset`/`fo`、`band_multiplier`/`bm`、`gain_smooth`/`gs` 调节增益估计，`sample_noise`/`sn` 只接受静态值 `start`/`stop`。位置参数按 noise_reduction、noise_floor、noise_type、band_noise、residual_floor、track_noise、track_residual、output_mode、adaptivity、floor_offset、noise_link、band_multiplier、sample_noise、gain_smooth 的顺序填。16 位等输入走单精度、f64 输入走双精度，和上游一致。
- `afir=dry=1:wet=1:length=1:irnorm=1:irlink=1:irgain=1:irfmt=input:maxir=30:minp=8192:maxp=8192` 用第二个输入（`--sidechain FILE`）的脉冲响应做有限冲激响应滤波（分区重叠相加，变换是 `av_tx` 的实数 DFT）。`dry`/`wet` 是干湿增益；`length` 按比例截短脉冲响应；`irnorm` 选归一化（`-1` 不归一化、`0` 按采样和、其余是幂范数），`irlink` 让各声道用同一个增益，`irgain` 再乘一个增益；`irfmt=input` 时单声道脉冲响应先按主输入的布局上混（每路 -3 dB），`irfmt=mono` 保持单声道；`maxir` 是脉冲响应的最大时长（秒），`minp`/`maxp` 是最小/最大分区长度（各自取 2 的幂），`precision` 选单精度或双精度平面。位置参数按 dry、wet、length、gtype 的顺序填。已知差异：f64 的脉冲响应和主输入采样率不同、又走单精度时，参考用双精度重采样，这里的重采样器只有单精度路径，结果差浮点末位。
- `afftfilt=real=re:imag=im:win_size=4096:win_func=hann:overlap=0.75` 在 STFT 频域按表达式修改每个频点：`real`/`imag` 用 `|` 分隔各声道表达式（不足时沿用最后一个），可用 `sr`（采样率）、`b`/`nb`（频点与半窗长）、`ch`/`chs`（声道号与声道数）、`pts`（帧首样本位置）、`re`/`im`（当前频点），以及函数 `real(x,ch)`/`imag(x,ch)`。`win_func` 支持上游 21 种窗名（`rect`、`hann`、`hamming`、`blackman`、…、`kaiser`）或编号 0–20，`overlap=1` 使用所选窗的默认重叠。`--af` 链以逗号分隔，表达式内的逗号写成 `\,`（例如 `real=if(gt(re\,0)\,re\,0)`）。输出长度与输入相同；`win_size` 目前只接受 2 的幂（上游还接受 48、1000 等合成长度）。
- `adrc=transfer=p:attack=50:release=100:channels=all` 用短时傅里叶变换做频谱动态范围控制：`transfer` 把每个频点的输入功率（dB，变量 `p`）映射为目标电平（dB），表达式还可用 `ch`、`sn`（帧首样本位置）、`nb_channels`、`t`（秒）、`sr` 和 `f`（Hz）。`attack`/`release` 是包络时间常数（毫秒，1–1000 与 5–2000），`channels` 接受声道布局名、声道列表（`FL+FR`）、掩码或 `2c` 写法，未列入的声道原样通过。窗长按采样率自动取 256/512/1024（hop 为窗长的四分之一），单精度 FFT。上游在末尾不足一个 hop 的帧会越界读取缓冲（同一输入两次运行结果不同）；本实现把缺失的尾样本按 0 补齐。
- `superequalizer=1b=1:2b=1:…:18b=1` 是 18 段 FIR 均衡器：固定 17 个分频点（65.4 Hz 到 16744 Hz，最后一段到奈奎斯特频率），`1b`–`18b` 分别是各段增益（0–20，默认 1），位置参数按此顺序填。滤波器的冲激响应由加窗 sinc 频带叠加生成，经 16384 点单精度 RDFT 做 8191 样本分块重叠相加；输入按单精度平面处理，输出长度与输入相同。
- `dialoguenhance=original=1:enhance=1:voice=2` 做对白增强：输入必须是立体声（其他布局会先按默认混音转成立体声），输出 FL、FR、FC 三声道。`original`（0–1）是保留的中心成分，`enhance`（0–3）是增强量，`voice`（2–32）控制语音检测灵敏度；窗长按采样率取 2048/4096/8192（hop 为四分之一），按协商结果走单精度或双精度 RDFT。
- `apsyclip=level_in=1:level_out=1:clip=1:diff=0:adaptive=0.5:iterations=10:level=0` 做心理声学削波：在单精度 FFT 上用 Hann 窗分帧，依据掩蔽曲线迭代削掉超过 `clip` 的峰值并限制频谱失真，再做重叠相加。`level_in`/`level_out`（0.015625–64）是输入/输出增益，`clip`（0.015625–1）是削波阈值，`diff=1` 只输出滤波后的削波差值，`adaptive`（0–1）控制每轮掩蔽曲线的自适应放宽，`iterations`（1–20）是迭代次数，`level=1` 输出时乘 `1/clip` 自动电平。窗长按采样率取 256/512/1024（hop 为四分之一）。位置参数按上述顺序填。上游对末尾不足一个 hop 的短帧会越界读取缓冲；本实现把缺失尾样本补 0。
- `aeval=exprs=n|val(0):channel_layout=stereo` 按表达式重写音频：`exprs` 用 `|` 分隔各输出声道的表达式（表达式内的逗号写成 `\,`），可用变量 `ch`（输出声道号）、`n`（从 0 开始的样本号）、`nb_in_channels`、`nb_out_channels`、`t`（秒，`n/s`）、`s`（采样率）和函数 `val(ch)`（读取输入声道，按上游截断并向最后一个输入声道钳位）。`channel_layout` 可省略（按表达式数量取默认布局）、写 `same` 保留输入布局，或写布局名/声道列表/掩码/`Nc`；表达式少于声道数时重复最后一个，多于声道数报错。输出按双精度平面计算；本实现只含输入表达式滤镜 `aeval`，不包含音频源 `aevalsrc`。
- `aspectralstats=win_size=2048:win_func=hann:overlap=0.5:measure=all` 计算逐帧频谱统计（`mean`、`variance`、`centroid`、`spread`、`skewness`、`kurtosis`、`entropy`、`flatness`、`crest`、`flux`、`slope`、`decrease`、`rolloff`），音频原样通过（走 FltP 链路，按单精度窄化）。`measure` 取 `all`/`none` 或用 `+`/`-` 组合上述名字；`win_size` 32–65536，`win_func` 同 `afftfilt` 的窗名/编号，`overlap` 0–1（`1` 用窗默认重叠）。上游把统计写到帧 metadata，命令行不接 metadata，只保留音频输出；非 2 的幂 `win_size` 目前会报错。
- `firequalizer=gain=gain_interpolate(f):gain_entry=…:delay=0.01:accuracy=5:wfunc=hann:multi=0:scale=linlog:fft2=0:min_phase=0` 是 FIR 均衡器：用表达式 `gain`（变量 `f`、`sr`、`ch`、`chid`、`chs`、`chlayout`，函数 `gain_interpolate(f)`/`cubic_interpolate(f)`，`gain_entry` 里以 `entry(freq,gain)` 按频率递增登记点）生成频响，经单精度 RDFT 合成 FIR；`delay` 秒决定 `fir_len=max(2*int(delay*sr)+1,3)`，输出比输入多 `fir_len-1` 个尾部样本。`wfunc` 取 `rectangular/hann/hamming/blackman/nuttall3/mnuttall3/nuttall/bnuttall/bharris/tukey` 或 0–9；`scale` 取 `linlin/linlog/loglin/loglog`（`linlog` 默认把曲线当 dB，`log*` 把变量 `f` 换成 `log2(0.05f)`）；`multi=1` 按声道分别生成 kernel；`fft2=1` 用双声道复数 FFT 卷积；`min_phase=1` 走倒谱最小相位并取消中心延迟。`fixed`/`zero_phase` 只影响帧边界/时间戳，`dumpfile`/`dumpscale` 只影响调试转储，命令行接受但不产生这些效果。
- `surround=chl_out=5.1:chl_in=stereo:level_in=1:level_out=1:lfe=1:lfe_low=128:lfe_high=256:lfe_mode=add:smooth=0:angle=90:focus=0` 在单精度 RDFT 的 STFT 上把立体声、2.1、3.0、5.0(side)、5.1(side) 或 5.1(back) 上混到多声道（5.x 输入必须输出 7.1）。`chl_in`/`chl_out` 接受布局名、`FL+FR` 列表、掩码或 `Nc`；输出布局取上游白名单（mono、stereo、2.1、3.0、3.1、4.0、quad、quad(side)、5.0、5.1、6.0、6.1、7.0、7.1、octagonal 等）。`lfe_low`/`lfe_high`（0–256 / 0–512，且 low < high）是以频点计的 LFE 交叉频带，`lfe_mode` 取 `add`/`sub`；`allx`/`ally`（-1–15，非负时覆盖全部声道）与 `fcx`…`bcy`（0.06–15，默认 0.5）是 x/y 扩散指数；`fc_in`…`lfe_out`（0–10，默认 1）按声道覆盖输入/输出电平（和上游一样会覆盖 `level_in`/`level_out` 的默认 1）。`win_size` 1024–65536（当前只接受 2 的幂），`win_func` 同 `afftfilt` 的 21 种窗名/编号，`overlap` 0–1（`1` 用窗默认重叠）。输出长度与输入相同，首个 hop 是上游 STFT 的延迟零样本；末尾不足一个 hop 的输入补零处理（上游按整 hop 消费，会丢弃余数）。位置参数按上游选项顺序填。
- `headphone=map=FL|FR:gain=0:lfe=0:type=freq:size=1024:hrir=stereo` 用外部 HRIR 做双耳空间化（单精度 FFT 或时域卷积），输出固定立体声。`map` 必填，用 `|` 分隔声道名（至少覆盖输入声道数，非法/重复名按上游跳过）；`--sidechain FILE` 可重复，默认 `hrir=stereo` 时按 `map` 顺序每个条目给一个立体声 HRIR 文件，`hrir=multich` 时给一个多声道文件（声道数至少为输入声道数的两倍）。`gain`/`lfe`（dB，-20–40，默认 0）是全声道增益与 LFE 直通增益；`type` 取 `time`/`freq`（默认 `freq`），`size` 1024–96000 是每次处理的帧长。主输入布局由源或默认布局给出；命令行会把 HRIR 重采样到主输入采样率。输出长度与输入相同；末尾不足 `size` 的输入按实际长度处理（上游只消费整 `size` 帧，会丢弃余数）。裁剪切样会在 stderr 输出 `N of M samples clipped. Please reduce gain.`；FFT 长度取 `ir_len+size` 的严格下一个 2 的幂，超过 131072 时报错。
- `arnndn=model=FILE:mix=1` 是 RNNoise 语音降噪（48 kHz、逐帧 480 样本、单精度 960 点 FFT）。`model` 必填，指向 `rnnoise-nu model file version 1` 文本模型文件（仓库不附带模型文件，请自行获取并注意其许可）；`mix`（-1–1，默认 1）混合处理结果与上一帧原信号（`imix=1-max(mix,0)`，因此首个 480 样本是延迟的原信号）。输入固定 48 kHz，命令行会自动在滤镜前插入 48 kHz 重采样。模型解析支持输入 Dense 与三个 GRU（vad/noise/denoise）及输出 Dense，GRU 权重按上游 `FFALIGN(...,4)` 对齐，激活为 tanh/sigmoid/relu，`vad_output` 必须为 1 个神经元。输出长度与输入相同，末尾不足 480 的尾帧补零（上游只消费整 480 帧，会丢弃余数）；各声道独立处理，不改变声道布局，`disabled`/时间线未建模。
- 数学函数和参考平台逐位相同：`sin`、`cos`、`exp`、`pow`、`log`、`log10`、`log2`、`tan`、`atan`、`atan2`、`asin`、`acos`、`sinh`、`tanh`、`hypot`、`cbrt` 按 glibc 2.43 的算法移植（`libavutil/glibc_math.mbt`，接口 `av_sin`、`av_cos`、`av_exp`、`av_pow`、`av_log`、`av_log10`、`av_log2_double`、`av_tan`、`av_atan`、`av_atan2`、`av_asin`、`av_acos`、`av_sinh`、`av_tanh`、`av_hypot`、`av_cbrt`），音频滤镜用到的双精度数学函数都是它们。MoonBit 自带的 `@math` 版本有百分之几到一半的参数差 1 个最低位，双精度系数会带进样本。`sin`、`cos` 的参数不小于 105414350、`tan` 的参数不小于 1 亿时走 `@math`。单精度路径用到的 12 个函数（`sinf`、`cosf`、`tanf`、`atanf`、`tanhf`、`expf`、`exp2f`、`logf`、`log2f`、`log10f`、`powf`、`erff`）同样按 glibc 2.43 / CORE-MATH 移植（`libavutil/glibc_math_f32.mbt`，接口 `av_sinf` 等），`acontrast`、`afreqshift`、`adynamicequalizer`、`asoftclip` 的单精度路径已全部接入。
- `aiir=zeros=1+0i 1-0i:poles=1+0i 1-0i:gains=1|1` 用给定的系数做无限冲激响应滤波。`format`/`f` 选系数格式：`zp`（默认，z 平面零极点对 `实+虚i`）、`pr`/`pd`（极坐标弧度/角度，`半径+角r`、`半径+角d`）、`sp`（s 平面零极点对）、`tf`/`sf`（数字/模拟传输函数，实系数按空格分隔）、`ll`（格型梯形，poles 是梯函数系数，zeros 是反射系数）。`process`/`r` 选处理方式：`s` 串行二阶节（默认）、`p` 并行分解、`d` 直接差分方程；传输函数与格型只有直接方式。`precision`/`e` 定采样格式：`dbl`（默认）、`flt`、`i32`、`i16`。`normalize`/`n` 归一化系数（默认开），`dry`、`wet`、`mix` 混合干湿信号。响应绘图（`response`、`size`、`rate` 等视频选项）不支持，写了会报错。注意两点上游行为：实系数（自共轭）的零点或极点会带上一个原点配对、各占一节，配对数超过节数的会被丢弃；传输函数格式的声道增益会同时烘焙进系数并在运行时再乘一次。位置参数按 zeros、poles、gains 的顺序填，别名缩写不占位置槽。
### 音量、变速变调、声道转换与重采样

`decode-audio --af` 还支持 `volume`、`asetrate`、`atempo`、`aformat` 和 `aresample`，可与前面的滤镜任意串联。各项按 FFmpeg 的规则选择运算格式：`volume` 默认在单精度浮点域工作，`precision=fixed` 走整数 8 位定点、`precision=double` 走双精度，其余滤镜沿用输入的采样格式，声道转换在整数输出下把混音系数归一到 unity gain。

```sh
moon run --target wasm cmd/decode-audio -- input.wav --af "volume=-6dB,atempo=1.5,aformat=channel_layouts=mono,aresample=22050" --output out.wav
```

- `volume` 接受倍数或带 `dB` 后缀的电平；`precision` 取 `fixed`、`float`（默认）或 `double`（也接受 0/1/2），位置参数依次为 volume、precision。`fixed` 按上游把增益舍入成 `trunc(gain*256+0.5)`（`volume_i=256` 视为 1 倍跳过），在协商出的 u8/s16/s32 输入上用 `(sample*volume_i+128)>>8` 和对应裁剪计算，`volume_i<=0` 时输出静音；`float` 把样本和增益都窄化为单精度再相乘，`double` 直接做双精度乘法。
- `asetrate` 改写采样率，声音随之变快或变慢、音调改变。
- `atempo` 在不变音调的前提下改变速度，范围 0.5 到 100；速度超出 0.5 到 2 时像 FFmpeg 一样串联多个 `atempo`。`asetrate=2 倍采样率,atempo=2` 是升调，`asetrate=一半,atempo=0.5` 是降调。
- `aformat` 支持 `sample_fmts`/`f`、`sample_rates`/`r`、`channel_layouts`/`cl` 三个 `|` 分隔的数组选项，位置参数按此顺序。`sample_fmts` 支持 `u8`、`s16`、`s32`、`flt`、`dbl` 及 `u8p`、`s16p`、`s32p`、`fltp`、`dblp`（`s64`/`s64p` 可解析但转换时报错），由整条链的格式协商选出实际格式，整数细化按移位、浮点转整数按四舍六入五成双并裁剪；`sample_rates` 取离当前采样率最近的一项并重采样；`channel_layouts` 取列表第一项，支持 mono、stereo、quad、5.0、5.1、5.1(back)、6.x、7.1 等常见名称。
- `aresample=N` 之后的滤镜按新的采样率计算。

对拍 FFmpeg 9.0.3：55 条命令行里，整数 PCM 输入的 43 条中有 33 条导出的 s16 逐字节一致，覆盖 `volume`、`asetrate`、`atempo`、`aformat` 及它们的组合链。已知差异有三类。其余整数输入的命令都带重采样：FFmpeg 的整数路径内部按 float32 累加，本实现用双精度，约 0.1% 的样本差 1 到 2 LSB。24 位输入经 `atempo` 后写成 16 位时，FFmpeg 截断而本实现取整，差 1 LSB。AAC、MP3 的浮点解码结果与 FFmpeg 有末位差异，且超过满刻度的样本被裁到 ±1，所以这两类输入经过上述滤镜后偶有 1 LSB 的偏差，`atempo` 的片段对齐点也可能不同。

### DFPWM1a 解码和编码

```sh
moon run --target wasm cmd/decode-audio -- clip.dfpwm --output clip.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format dfpwm --output clip.dfpwm
```

编码会将单声道输入重采样到 48 kHz，尾部用静音补齐到 8 个样本的倍数。

### 裸 G.722、G.726 和 aptX

命令行按文件名识别裸码流。G.722 固定为 16 kHz 单声道。`--g722-bits 6|7|8` 指定字节内有效码位，分别对应 48、56 和 64 kb/s，默认 8 位。G.726 和 G.726LE 固定为 8 kHz 单声道，默认每码字 4 位。用 `--g726-bits N` 可指定 2、3、4 或 5 位码字。

```sh
moon run --target wasm cmd/decode-audio -- call.g722 --output call.wav
moon run --target wasm cmd/decode-audio -- call56.g722 --g722-bits 7 --output call56.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format g722 --output call.g722
moon run --target wasm cmd/decode-audio -- call.g726le --g726-bits 3 --output call.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format g726le --g726-bits 3 --output call.g726le
moon run --target wasm cmd/decode-audio -- stereo.aptxhd --aptx-rate 44100 --output stereo.wav
moon run --target wasm cmd/decode-audio -- stereo.wav --format aptxhd --rate 44100 --output stereo.aptxhd
```

导出 G.722 时会把单声道输入重采样到 16 kHz，以 64 kb/s 编码。样本数为奇数时重复最后一个样本。导出 G.726 时会把单声道输入重采样到 8 kHz。`--format g726` 使用最高位优先，`--format g726le` 使用最低位优先。裸流靠文件名区分位序，解码时需要使用编码时的码宽。

aptX 和 aptX HD 裸流不记录采样率。用 `--aptx-rate` 指定输入采样率，用 `--rate` 指定导出采样率，两者均默认 48 kHz。导出时以静音将最后一码块补齐到每声道 4 个样本。

### RoQ DPCM 音频

```sh
moon run --target wasm cmd/decode-audio -- scene.roq --output scene.wav
moon run --target wasm cmd/decode-audio -- audio.wav --format roq --output audio.roq
```

导出会将单声道或立体声输入重采样到 22.05 kHz，并在编码前把尾部 PCM 用静音补齐到每声道 735 个样本的倍数。

### TTA 无损音频

```sh
moon run --target wasm cmd/decode-audio -- audio.wav --format tta --tta-bits 24 --output audio.tta
moon run --target wasm cmd/decode-audio -- audio.tta --tta-crc --output audio.wav
```

TTA 导出使用输入采样率，也可通过 `--rate` 重采样。位深默认 24 位，可用 `--tta-bits 8|16|24` 指定。读取时加 `--tta-crc` 可在导出前校验全部压缩帧及文件索引。

### TAK 无损音频解码

```sh
moon run --target wasm cmd/decode-audio -- audio.tak --output audio.wav
```

首轮支持 16 位单声道和立体声，覆盖残差熵编码、LPC 积分预测、子帧热启动和全部立体声去相关模式。`av_tak_open(verify_crc=true)` 校验元数据与帧头 CRC，`TakDecoder::decode_frame(verify_crc=true)` 继续校验帧负载 CRC。无 `tBaK` 头的裸 TAK 帧可从首帧 STREAMINFO 恢复参数；采样率、声道和位深需跨帧保持稳定。FATE 的 `luckynight-partial.tak`（44.1 kHz、双声道、38 帧）解码后 S16LE MD5 为 `97223f65c91213694a660d52f87f35aa`，FATE CRC 为 `0x4ec0971f`。8/24 位、多声道和 TAK 编码暂未实现。

### WMA Lossless 解码

```sh
moon run --target wasm cmd/decode-audio -- audio.wma --output audio.wav
moon run --target wasm cmd/decode-audio -- lossless.wav --output audio.wav
```

支持 ASF/WMA 与 WAV 标签 `0x0163` 中的 16/24 位单声道和立体声。4 份 FATE 样本及 24 位 WAV 重封装样本的完整 PCM 与 FFmpeg 9.0.3 逐字节一致。算术残差编码、超过 2 声道和编码器暂未实现。

### G.723.1 解码

```sh
moon run --target wasm cmd/decode-audio -- call.tco --output call.wav
moon run --target wasm cmd/decode-audio -- call.wav --output call.wav
moon run --target wasm cmd/decode-audio -- voice.viv --output voice.wav
```

移植 FFmpeg 9.0.3 `g723_1dec.c` 与共享核心 `g723_1.c` 的全定点解码路径：6.3k / 5.3k
双速率、SID 舒适噪声与丢帧隐藏（erasure/DTX）、LSP 反量化与稳定性校正、自适应与固定
码书激励、基音后置滤波与共振峰后置滤波（`postfilter` 可关）。表由
`scripts/gen_g7231_tables.py` 从 C 初始值批量提取。逐位对拍的关键是
`ff_sqrt` 的表近似（含 `FFDIV` 与一次校正）与所有 `int`/`int16` 的回绕语义。
FATE 的 8 条 `g723_1/*.tco` 流在 `postfilter` 开/关两种口径下的完整 PCM 与
FFmpeg 9.0.3 **逐字节一致**；裸 `.tco`、WAV（fmt 标签 `0x0042` / `0x0111` /
`0xA100`）与 Vivo v1 三个容器同样与 FFmpeg 的 demux+decode 端到端逐位一致。
编码器暂未实现。

### MSN Siren 解码

```sh
moon run --target wasm cmd/decode-audio -- msnsiren.wav --output audio.wav
```

支持 WAV 标签 `0x028E` 的 16 kHz 单声道 MSN Siren。FATE `msnsiren2.wav` 的 65,280 个样本与 FFmpeg 9.0.3 参考 PCM 最大相差 1 LSB；标准 Siren 核心可解码，编码器尚未接入。

### ATRAC1 解码

```sh
moon run --target wasm cmd/decode-audio -- tone.aea --output audio.wav
```

支持原生 `.aea`（MD STUDIO）的 1–8 声道 ATRAC1：每个声道一个 212 字节 sound unit，解码为 512 个样本（32/128/256 点逆 MDCT、32 点重叠窗和 48 抽头 QMF 合成）。FATE `test_tones_small.aea` 与 `chirp_tone_10-16000.aea` 的 s16 输出与 FFmpeg 9.0.3 参考最大相差 1 LSB（分别有 144 / 236544 与 866 / 974848 个样本各差 1）：参考构建的逆 MDCT 走 AVX2 汇编核，舍入顺序与 `restricted/tx_float` 的 float32 实现不同。编码器未实现。

### WMA Voice 解码

```sh
moon run --target wasm cmd/decode-audio -- voice.wma --output audio.wav
moon run --target wasm cmd/decode-audio -- voice.wav --output audio.wav
```

支持 ASF/WMA 与 WAV 标签 `0x000A` 的 8 kHz / 16 kHz 单声道。FATE `streaming_CBR-{7K,11K,19K}` 三份样本分别输出 132,007 / 132,007 / 263,953 个样本，与**默认 ffmpeg（AVX2/FMA SIMD FFT）逐字节一致（diff=0 max=0）**：`libavcodec/wmavoice_tx_simd/` 把上游 `libavutil/x86/tx_float.asm` 的 `fft_sr_float_avx2` FFT-64 按 lane 转写为 MoonBit（含 FMA 融合、split-radix parity map 与 `.64pt_deint` 交错布局），并在 `wasm` / `wasm-gc` 上用 `@simd.f32x4_relaxed_madd` 复现单次舍入。对 `-cpuflags 0` 纯 C 路径则有 87 / 107 / 1797 个样本差异（最大 1 / 1 / 210 LSB）——那是上游两条 codelet 路径的固有差异。`js` 目标没有融合 fma，自动回退到 C codelet。WMAPro-in-WMAVoice 音乐帧和编码器暂不支持。

### Vivo 音频

```sh
moon run --target wasm cmd/decode-audio -- voice.viv --output audio.wav
```

支持 Vivo v2 容器中的单声道 Siren 音轨（8/16 kHz，block_align=40）与 Vivo v1
容器中的单声道 G.723.1 音轨（8 kHz）。手工构造的 `.viv` 样本经 probe、流元数据与
全部 packet 的 `pts`/`pos`/`size`/`duration` 均与 FFmpeg 9.0.3 的
`ffprobe -show_packets` 一致，解码 PCM 与 FFmpeg 端到端逐位一致（v2 Siren 的
PCM 对拍受限于码流来源，只钉住容器层与解码接线）。注意：FFmpeg 没有 Siren
编码器也没有 VIVO 的 FATE 样本。

### ALP IMA ADPCM 音频

```sh
moon run --target wasm cmd/decode-audio -- music.tun --output music.wav
moon run --target wasm cmd/decode-audio -- music.wav --format alp --output music.tun
moon run --target wasm cmd/decode-audio -- effect.wav --format alp --rate 32000 --output effect.pcm
```

TUN 导出重采样到 22.05 kHz。ALP PCM 在头部记录采样率，最高 44.1 kHz。若每声道样本数为奇数，末尾追加一个零差分码，回读时会重复最后一个重建样本。

### WAV ADPCM 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format adpcm_ima_wav --output ima.wav
moon run --target wasm cmd/decode-audio -- input.wav --format adpcm_ms --output ms.wav
moon run --target wasm cmd/decode-audio -- input.wav --format adpcm_yamaha --output yamaha.wav
```

导出支持单声道和立体声，默认沿用输入采样率。可用 `--rate` 重采样。末块以静音补齐，`fact` 记录补齐前每声道的样本数。

### KVAG 和 APM 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format kvag --output voice.vag
moon run --target wasm cmd/decode-audio -- input.wav --format apm --output music.apm
moon run --target wasm cmd/decode-audio -- music.apm --output music.wav
```

两种格式都支持用 `--rate` 调整导出采样率。KVAG 单声道和 APM 的末尾样本若没有配对，会保留在最后一个字节的高半字节，并将低半字节补零。

### Argonaut ASF 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format argo_asf --output track.asf
moon run --target wasm cmd/decode-audio -- track.asf --output track.wav
```

导出沿用输入采样率，也可用 `--rate` 重采样。末尾以静音补齐到每声道 32 个样本。

### Westwood AUD 和 CRYO APC 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format wsaud --output track.aud
moon run --target wasm cmd/decode-audio -- track.apc --output track.wav
```

AUD 导出使用每块最多 1,024 字节的 Westwood IMA，默认沿用输入采样率。可用 `--rate` 重采样到 8–48 kHz。末尾未配对的样本保留在低半字节，高半字节补零。

### Capcom FWSE 和 Apple IMA4 音频

```sh
moon run --target wasm cmd/decode-audio -- track.fwse --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_ima4 --output track.aifc
```

AIFF-C IMA4 导出默认沿用输入采样率，可用 `--rate` 重采样。末尾以静音补齐到每声道 64 个样本。

### Sierra SOL 和 CAF IMA4 音频

```sh
moon run --target wasm cmd/decode-audio -- track.sol --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format caf_ima4 --output track.caf
```

CAF IMA4 支持单声道和立体声，默认沿用输入采样率，也可用 `--rate` 重采样。末块以静音补齐到每声道 64 个样本，CAF 封包表记录填充量，回读时恢复原始长度。

### DERF、WADY 和 CRI ADX 音频

```sh
moon run --target wasm cmd/decode-audio -- track.adp --output track.wav
moon run --target wasm cmd/decode-audio -- track.way --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format adx --output track.adx
```

ADX 导出支持单声道和立体声，默认沿用输入采样率，也可用 `--rate` 重采样。末尾以静音补齐到每声道 32 个样本。

### Gremlin GDV 和 Flash ADPCM 音频

```sh
moon run --target wasm cmd/decode-audio -- track.gdv --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format flv_adpcm --rate 44100 --output track.flv
```

FLV 导出支持 5,512、11,025、22,050 和 44,100 Hz。每个音频标签包含每声道 4,096 个样本，末块以静音补齐。

### FLV AAC-LC 和 Enhanced FLV FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format flv_aac --output track.flv
moon run --target wasm cmd/decode-audio -- input.wav --format flv_flac --flac-bits 32 --output lossless.flv
```

AAC-LC 支持单声道和立体声，序列头记录实际采样率和声道数，回读包含编码延迟与末帧填充。FLAC 支持标准布局的 1–8 声道和 16、24、32 位 PCM，回读保留实际样本数。已有原生 FLAC 可用 `av_flv_mux_flac` 重封装，保留 STREAMINFO 和原始编码帧。

### Pro Pinball 音效库和电话音频 WAV

```sh
moon run --target wasm cmd/decode-audio -- soundbank.22c --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format wav_g722 --output voice.wav
moon run --target wasm cmd/decode-audio -- input.wav --format wav_g726 --g726-bits 3 --output voice.wav
```

Pro Pinball 音效库会公开各条单声道音轨，带音乐标记的等长双轨会组合成立体声。电话音频 WAV 导出支持单声道，G.722 使用 16 kHz，G.726 使用 8 kHz，码宽可选 2、3、4 或 5 位。

### Xan DPCM 和电话音频 Sun AU

```sh
moon run --target wasm cmd/decode-audio -- xan.wav --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format au_g722 --output voice.au
moon run --target wasm cmd/decode-audio -- input.wav --format au_g726le --g726-bits 3 --output voice.au
```

AU 导出支持单声道。G.722 固定为 16 kHz，G.726LE 固定为 8 kHz，可选择 2、3、4 或 5 位码字。

### GameCube RSD 和 QOA 音频

```sh
moon run --target wasm cmd/decode-audio -- track.rsd --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format qoa --output track.qoa
```

QOA 导出默认沿用音轨的采样率和声道数。每帧最多 5,120 个样本，尾帧记录实际样本数。

### RSD VAG 和 DFPWM 容器导出

```sh
moon run --target wasm cmd/decode-audio -- track.rsd --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format wav_dfpwm --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format w64_dfpwm --output track.w64
```

DFPWM WAV 和 Wave64 导出保留输入采样率，也可通过 `--rate` 重采样。WAV 会解码最后一个压缩字节的填充位。Wave64 回读还会解码数据块中的对齐字节。

### RSD Nintendo DSP 和 AIFF-C 电话音频

```sh
moon run --target wasm cmd/decode-audio -- track.rsd --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_g722 --output voice.aifc
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_g726le --output voice.aifc
```

RSD 支持单声道及立体声 WADP 和单声道 GADP。两种 AIFF-C 导出均为单声道，G.722 固定为 16 kHz，G.726LE 固定为 8 kHz、每码字 5 位。

### Funcom ISS 和 AIFF-C ADP4

```sh
moon run --target wasm cmd/decode-audio -- track.iss --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_adp4 --output track.aifc
```

ADP4 导出使用单声道或立体声 Westwood IMA，默认沿用输入采样率。末尾样本未配对时保留该样本，并补齐剩余半字节。

### Loki SMJPEG 和 AIFF-C G.711

```sh
moon run --target wasm cmd/decode-audio -- track.mjpg --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format smjpeg_pcm --output track.mjpg
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_alaw --output track.aifc
moon run --target wasm cmd/decode-audio -- input.wav --format aifc_mulaw --output track.aifc
```

三种导出均支持单声道和立体声，默认沿用输入采样率。

### Sega FILM／CPK 和 SoX 原生音频

```sh
moon run --target wasm cmd/decode-audio -- movie.cpk --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format sox --output track.sox
moon run --target wasm cmd/decode-audio -- input.wav --format sox_be --output track.sox
```

FILM／CPK 播放入口提取音轨。SoX 导出保留输入采样率和声道数，`sox` 写小端，`sox_be` 写大端。

### Yamaha SMAF（MMF）

```sh
moon run --target wasm cmd/decode-audio -- ringtone.mmf --output ringtone.wav
moon run --target wasm cmd/decode-audio -- input.wav --format mmf --output ringtone.mmf
```

MMF 支持 4,000、8,000、11,025、22,050 和 44,100 Hz。导出以静音补齐最后一个 1,024 字节 ADPCM 块，写入单条波形轨，播放时值受两字节 SMAF 字段限制。

### IRCAM（SF）

```sh
moon run --target wasm cmd/decode-audio -- recording.sf --output recording.wav
moon run --target wasm cmd/decode-audio -- input.wav --format ircam --ircam-codec pcm_f64le --output recording.sf
```

`--format ircam` 默认写入 `pcm_s16le`。可用 `--ircam-codec` 选择 `pcm_s8`、`pcm_s16le`、`pcm_s24le`、`pcm_s32le`、`pcm_f32le`、`pcm_f64le`、`pcm_alaw` 或 `pcm_mulaw`。

### Creative VOC

```sh
moon run --target wasm cmd/decode-audio -- input.voc --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format voc --output track.voc
moon run --target wasm cmd/decode-audio -- input.wav --format voc_u8 --output track.voc
```

`voc` 写入 16 位小端 PCM，`voc_u8` 写入 8 位无符号 PCM，`voc_alaw` 和 `voc_mulaw` 写入 G.711。导出保留输入采样率和声道数。

### D-Cinema DAUD

```sh
moon run --target wasm cmd/decode-audio -- soundtrack.302 --output soundtrack.wav
moon run --target wasm cmd/decode-audio -- surround.wav --format daud --output soundtrack.302
```

DAUD 按 `.302` 或 `.daud` 扩展名识别。导出使用 96 kHz 和六声道，声道顺序为前左、前右、中置、低频、侧左、侧右。文件以 24 位字封装 16 位 PCM，导出 WAV 时保留 5.1 侧环绕布局。

### Nintendo AST

```sh
moon run --target wasm cmd/decode-audio -- music.ast --output music.wav
moon run --target wasm cmd/decode-audio -- input.wav --format ast --output music.ast
```

AST 导出使用 16 位大端平面 PCM，沿用输入采样率和声道数，末块保留实际样本数。四声道 AST 转 WAV 时写入 4.0 声道布局。

### LEGO Mindstorms RSO 和 Psion 3 WVE

```sh
moon run --target wasm cmd/decode-audio -- sound.rso --output sound.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format rso --output sound.rso
moon run --target wasm cmd/decode-audio -- sound.wve --output sound.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format wve --output sound.wve
```

RSO 按扩展名识别，导出保留输入采样率。WVE 按文件头识别，命令行导出将单声道输入重采样到 8 kHz。

### NIST SPHERE

```sh
moon run --target wasm cmd/decode-audio -- recording.sph --output recording.wav
moon run --target wasm cmd/decode-audio -- input.wav --format sphere --sphere-codec pcm_s24be --output recording.sph
```

默认写入 16 位小端 PCM。`--sphere-codec` 还接受 `pcm_s8`、`pcm_s16be`、`pcm_s24le`、`pcm_s24be`、`pcm_s32le`、`pcm_s32be`、`pcm_alaw` 和 `pcm_mulaw`。

### AAC-LC ADTS、LOAS 和 MPEG-TS

```sh
moon run --target wasm cmd/decode-audio -- input.loas --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format adts --output track.aac
moon run --target wasm cmd/decode-audio -- input.wav --format loas --output track.loas
moon run --target wasm cmd/decode-audio -- input.wav --format ts_aac --output adts.ts
moon run --target wasm cmd/decode-audio -- input.wav --format ts_latm --output latm.ts
```

四种导出都沿用单声道或立体声输入的 AAC 标准采样率。MPEG-TS 的 `ts_aac` 使用 ADTS，`ts_latm` 使用 LOAS/LATM。两种 LOAS/LATM 输出均每隔 20 帧重复写入配置。回读包含 AAC 编码延迟和末帧填充。已有 AAC-LC ADTS 码流可通过 `av_loas_from_adts` 重封装为 LOAS。

FFmpeg 9.0.3 会将只有两个 AAC 访问单元的 TS LATM 音轨报告为未知编码。MoonBit 可以回读这类音轨，TS ADTS 也已通过单样本互操作验证。

### SMPTE 302M

```sh
moon run --target wasm cmd/decode-audio -- input.ts --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format ts_s302m --s302m-bits 24 --output track.ts
```

导出采样率为 48 kHz，位深可选 16、20 或 24 位，默认 24 位。输入声道顺序应与 SMPTE 302M 的立体声、四方声、后置 5.1 或带立体声下混的后置 5.1 匹配。转 WAV 时保留相应布局。

### Blu-ray LPCM

```sh
moon run --target wasm cmd/decode-audio -- input.m2ts --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format ts_bluray_lpcm --bluray-bits 24 --output track.ts
```

导出为 188 字节包的 HDMV MPEG-TS，支持 48、96 或 192 kHz。`--bluray-bits` 可选 16 或 24，默认 24。输入带扬声器掩码时按 Blu-ray 支持的布局封装，末包保留实际样本数。多声道 LPCM 转 WAV 时保留扬声器布局。

### MPEG-TS Opus

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format ts_opus --output track.ts
```

支持单声道和立体声，自动重采样到 48 kHz。DVB Opus 访问单元记录启动延迟和末包填充，MoonBit 回读按样本裁剪。FFmpeg 9.0.3 回读会保留这些样本。

### Amiga MAUD

```sh
moon run --target wasm cmd/decode-audio -- input.maud --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format maud --output track.maud
```

`maud` 写入 16 位大端 PCM。`maud_u8`、`maud_alaw` 和 `maud_mulaw` 分别写入 8 位无符号 PCM、G.711 A-law 和 μ-law。导出保留单声道或立体声及输入采样率。

### Amiga 8SVX／16SV 和 CSL NSP

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format 8svx --output track.8svx
moon run --target wasm cmd/decode-audio -- input.wav --format 16sv --output track.16sv
moon run --target wasm cmd/decode-audio -- input.nsp --output track.wav
```

8SVX 和 16SV 分别导出有符号 8 位和 16 位大端平面 PCM，保留输入采样率及声道数。NSP 读取 `HEDR` 或 `HDR8` 的采样率，并从 `SD_A`、`SDA_` 或 `SDAB` 提取 PCM。

### Audio Visual Research AVR

```sh
moon run --target wasm cmd/decode-audio -- input.avr --output track.wav
moon run --target wasm cmd/decode-audio -- input.wav --format avr --output track.avr
```

`avr` 写入 16 位有符号大端 PCM。`avr_s8`、`avr_u8` 和 `avr_u16` 分别写入 8 位有符号、8 位无符号和 16 位无符号大端 PCM。导出保留单声道或立体声及输入采样率。

### CAF 浮点 PCM 和 G.711

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_f64be --output track.caf
moon run --target wasm cmd/decode-audio -- input.wav --format caf_alaw --output track.caf
```

浮点导出支持 `caf_f32le`、`caf_f32be`、`caf_f64le` 和 `caf_f64be`。G.711 可选 `caf_alaw` 和 `caf_mulaw`。多声道输入的兼容扬声器掩码可随 CAF 导出和回读保留。

### CAF WAV IMA 和 Microsoft ADPCM

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_ima_wav --output track.caf
moon run --target wasm cmd/decode-audio -- input.wav --format caf_ms --output track.caf
moon run --target wasm cmd/decode-audio -- track.caf --output track.wav
```

两种 ADPCM 导出均支持单声道和立体声，每块 1,024 字节。CAF 的包表记录末块填充量，回读保留编码前的样本数。

### Wave64 浮点 PCM 和 G.711

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format w64_f64 --output track.w64
moon run --target wasm cmd/decode-audio -- input.wav --format w64_alaw --output track.w64
```

`w64_f64` 写入 64 位浮点 PCM，`w64_alaw` 和 `w64_mulaw` 写入 G.711。三种导出均支持单声道或立体声。回读浮点和 G.711 文件时，用 `fact` 样本计数识别末尾的对齐填充。

### Wave64 ADPCM

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format w64_ima_wav --output track.w64
moon run --target wasm cmd/decode-audio -- track.w64 --output track.wav
```

`w64_ima_wav`、`w64_ms` 和 `w64_yamaha` 支持单声道和立体声，每块 1,024 字节。完整解码时按 `fact` 的样本计数去除末块填充。

### 裸 AC-3、CAF 和 MPEG-TS AC-3

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_ac3 --output track.caf
moon run --target wasm cmd/decode-audio -- input.wav --format ac3 --output track.ac3
moon run --target wasm cmd/decode-audio -- input.wav --format ts_ac3 --output track.ts
moon run --target wasm cmd/decode-audio -- track.caf --output track.wav
```

支持 32、44.1 或 48 kHz 和 AC-3 的 1–6 声道布局。CAF 包表记录每包长度、编码延迟和末帧填充，回读保留原始样本数。裸码流和 MPEG-TS 回读包含 256 个编码延迟样本和末帧填充，转 WAV 时保留多声道布局。已有裸 AC-3 可用 `av_caf_mux_ac3` 或 `av_ts_mux_ac3` 重封装。

### CAF FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_flac --caf-flac-bits 32 --output lossless.caf
```

支持 1–8 声道，位深可选 16、24 或 32 位，默认 24 位。用 `av_caf_mux_flac` 可将原生 FLAC 的 STREAMINFO 和编码帧直接封装到 CAF。读取 CAF 时检查帧 CRC，并核对包表中的帧长和样本数。

### Ogg FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format ogg_flac --flac-bits 32 --output lossless.oga
```

支持标准 FLAC 布局的 1–8 声道，位深可选 16、24 或 32 位，默认 24 位。大帧跨页存储，回读按帧起点给出样本时间戳。

### WAV 和 Wave64 FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format wav_flac --flac-bits 32 --output lossless.wav
moon run --target wasm cmd/decode-audio -- input.wav --format w64_flac --flac-bits 32 --output lossless.w64
```

支持 1–8 声道，位深可选 16、24 或 32 位，默认 24 位。已有原生 FLAC 可用 `av_wav_mux_flac` 直接重封装。显式声道布局保存在 WAVEFORMATEXTENSIBLE 中，样本数写入 `fact` 块。

### MP4 FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format mp4_flac --flac-bits 32 --output lossless.mp4
```

支持标准 FLAC 布局的 1–8 声道，位深可选 16、24 或 32 位，默认 24 位。已有原生 FLAC 可用 `av_mp4_mux_flac` 直接重封装，保留 STREAMINFO 和原始编码帧。

### Matroska FLAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format mkv_flac --flac-bits 32 --output lossless.mka
```

支持标准 FLAC 布局的 1–8 声道，位深可选 16、24 或 32 位，默认 24 位。已有原生 FLAC 可用 `av_mkv_mux_flac` 直接重封装。长音轨分为多个 Cluster，容器时长按有效样本数计算。

### MP4、CAF 和 Matroska ALAC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format mp4_alac --alac-bits 32 --output lossless.m4a
moon run --target wasm cmd/decode-audio -- input.wav --format caf_alac --alac-bits 32 --output lossless.caf
moon run --target wasm cmd/decode-audio -- input.wav --format mkv_alac --alac-bits 32 --output lossless.mka
```

支持单声道和立体声，沿用输入采样率。位深可选 16、24 或 32 位，默认 24 位。末帧保留实际样本数，CAF 的标称帧长取自 ALAC cookie。

### CAF Opus

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_opus --output track.caf
```

单声道和立体声输入自动重采样到 48 kHz。CAF 包表记录启动延迟和末包填充，回读时据此裁剪 PCM。已有 Opus 包可以用 `av_caf_mux_opus` 重封装。

### Ogg Opus

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format ogg_opus --output track.opus
```

单声道和立体声输入自动重采样到 48 kHz，原采样率保存在 `OpusHead` 中。末页记录有效结束位置，解码时据此裁掉末包填充。直接写入 Opus 包时，可用 `OggOpusMuxer::finish_trimmed` 指定有效样本数。

### WebM 和 Matroska Opus

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format webm_opus --output track.webm
moon run --target wasm cmd/decode-audio -- input.wav --format mkv_opus --output track.mka
```

支持单声道和立体声，自动重采样到 48 kHz。解码按 `CodecDelay` 和 `DiscardPadding` 裁掉启动延迟和末包填充。长音频会分成多个 Cluster，以保持时间戳连续。已有 Opus 包可通过 `@libavformat.av_webm_mux_opus` 直接写入，`doctype="matroska"` 输出 Matroska，`valid_frames` 指定扣除 `pre_skip` 后每声道的 48 kHz 有效样本数。

### Ogg Vorbis

```sh
moon run --target wasm cmd/decode-audio -- stereo.wav --format ogg_vorbis --output track.ogg
```

支持立体声并保留输入采样率。末页记录有效样本数，回读时裁掉末块填充。解复用按 FFmpeg `vorbis_parser` 从识别头和 Setup 头反推的 mode 块大小计算每个音频包的时长：非 EOS 页按页 granule 回溯每包起始时间戳（零 granule 且时长非零的首页首包记为无时间戳），EOS 页从上一页 granule 顺推并按结束 granule 截断末包时长。命令行和网页演示共用同一个导出实现。

### MP4、CAF 和 Matroska AAC-LC

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format mp4_aac --output track.m4a
moon run --target wasm cmd/decode-audio -- input.wav --format caf_aac --output track.caf
moon run --target wasm cmd/decode-audio -- input.wav --format mkv_aac --output track.mka
```

支持单声道和立体声，沿用 AAC-LC 编码器支持的输入采样率。MP4 使用编辑列表跳过 1,024 个启动样本，末包时长只计有效样本。CAF 将启动样本和末包填充写入包表。Matroska 使用 `CodecDelay` 和 `DiscardPadding`，解码按样本裁掉启动延迟和末帧填充。已有的原始 AAC-LC 访问单元可以连同 AudioSpecificConfig 传给 `av_caf_mux_aac` 重封装。

### CAF MPEG 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format caf_mp2 --output track.caf
moon run --target wasm cmd/decode-audio -- input.wav --format caf_mp3 --output track.caf
```

MP2 和 MP3 导出支持单声道和立体声。MP2 支持 16、22.05、24、32、44.1 和 48 kHz，MP3 还支持 8、11.025 和 12 kHz。包表分别记录 481 和 1,057 个启动样本，以及各自的末包填充。已有 MP1、MP2 或 MP3 帧可用 `av_caf_mux_mpeg_audio` 重封装。MP3 的 Xing/Info 标签含无缝播放信息时，默认沿用其中的裁剪范围。

### MP3 文件和 WMA 文件

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format mp3 --output track.mp3
moon run --target wasm cmd/decode-audio -- input.wav --format mp2 --output track.mp2
moon run --target wasm cmd/decode-audio -- input.wav --format wma --output track.wma
moon run --target wasm cmd/decode-audio -- input.wav --format wma1 --wma-bitrate 64000 --output track.wma
```

MP3 导出沿用 FFmpeg `mp3` 封装器的布局：空的 ID3v2.4 标签、Xing/Info 帧和音频帧。Xing/Info 帧记录帧数、字节数、目录表和 LAME 延迟与填充，回读时裁掉首尾填充。`Mp3Muxer` 还可以写入 ID3v2.3/2.4 文本帧、`TXXX` 帧、封面（`APIC`）和 ID3v1 尾标签；`DecodedAudio::to_mp3` 接受 `tags`、`cover` 和 `write_id3v1`。把同一批 libmp3lame 帧交给 `Mp3Muxer` 和 FFmpeg 9.0.3 的 `-c copy` 重封装，输出逐字节一致。

WMA 导出沿用 FFmpeg `asf` 封装器：头部对象、3200 字节的定长数据包和按帧拆分的负载，默认 128 kbit/s。`wmav1`/`wmav2`、单声道和立体声、22.05–48 kHz 的导出文件与 FFmpeg 9.0.3 命令行编码结果逐字节一致。

### AVI 和 MPEG-PS / DVD VOB 音视频

```sh
moon run --target wasm cmd/decode-audio -- clip.avi --output track.wav
moon run --target wasm cmd/decode-audio -- clip.mpg --output track.wav
moon run --target wasm cmd/decode-audio -- title.vob --output track.wav
```

AVI 读取支持交错与非交错文件、`idx1` 与 OpenDML `indx` 索引及 `LIST INFO` 标签，音频轨通过 `WAVEFORMATEX` 对接 PCM、ADPCM、MP2/MP3、AC-3、DTS 与 WMA 全系解码器；音视频混合文件中自动提取首条音轨；`AviMuxer` 与 `DecodedAudio::to_avi_pcm` 支持写入单/多音轨 AVI（含 `LIST INFO` 与 `idx1`）。MPEG-PS / VOB 读取覆盖 MPEG-1/2 PES、H.264/HEVC 视频轨（无 Program Stream Map 时按裸流探测判定编码；视频 PES 按 pack 边界切分，重组后按访问单元交给解码器）、MPEG-1/2 视频（`libavcodec/mpeg12/` 移植 `mpeg12dec.c`，8 位 4:2:0/4:2:2/4:4:4、帧/场图像、I/P/B；PS 和 TS 播放层均重组裸流后按图片切包；帧 MD5 与 FFmpeg 9.0.3 一致）、`0xC0–0xDF` 常规音轨与 Private Stream 1 子流（AC-3、DTS、MLP/TrueHD 与 16/20/24 位 DVD LPCM `pcm_dvd`），`MpegPsMuxer`（`MpegPsVideoConfig` 写 H.264/HEVC/MPEG-1/2 视频，PTS+DTS）与 `DecodedAudio::to_mpegps_lpcm` 支持写入 MP1/MP2/MP3、AC-3、DTS 及 16/24 位 DVD LPCM。WavPack（`.wv`）提供独立容器探测、多声道拼块解复用、APEv2 标签读写与 `WvMuxer` / `DecodedAudio::to_wv` 封装写入。NUT（`.nut`）支持音视频多流解复用、CRC-32 校验、`INFO` 元数据与 header elision 还原，以及 `NutMuxer`（`NutVideoStreamConfig` 视频流）/ `av_nut_mux_audio` / `DecodedAudio::to_nut_pcm` 音视频封装写入（含 SYNCPOINT 与 INDEX）。MLP/TrueHD（`.mlp`/`.thd`）、Shorten（`.shn`）、Microsoft xWMA（`.xwm`，WMAv2/WMAPro + `dpds`）、Sony OMA（`.oma`/`.aa3`，`ea3` ID3v2 + `EA3` 头，支持读写）、WSD（`.wsd` 1-bit DSD，`av_wsd_open` 对接 `dsd_msbf`）、Nintendo BRSTM/BFSTM/BCSTM（`brstm`/`bfstm`，支持 `adpcm_thp`/`adpcm_thp_le` 与大小端平面 PCM）、FMOD Sample Bank（`.fsb`，FSB3/FSB4 支持 PCM/IMA/PSX/THP）、Sony PlayStation MSF/VAG（`.msf`/`.vag`，支持 PCM/PSX ADPCM/MP3）、DTS-HD（`.dtshd`，解析 `DTSHDHDR`/`AUPR-HDR`/`FILEINFO`/`STRMDATA` 对接 `DcaCoreDecoder`）、Flash SWF（`.swf`，`FWS`/`CWS` zlib 解压与 `av_swf_mux` MP3 写入，支持 `SoundStream` 与 `DefineSound`）、Ensoniq Paris Audio（`.paf`/`.fap`）、Portable Voice Format（`.pvf`）、MIDI Sample Dump Standard（`.sds`，8–28 位 `pcm_u32le`）、SMPTE 360M GXF（多轨 `pcm_s16le`/`pcm_s24le`/`ac3` 与时间码）、Leitch/Harris LXF（v0/v1 多声道 16/24/32 位平面 PCM）、Generic Header GENH（`.genh`，`adpcm_psx`/`adpcm_thp`/`adpcm_ima_wav`/平面 PCM）、CRI AIX（`.aix`，多流 `adpcm_adx`）、PlayStation ADS/VPK/SVAG/XVAG（`adpcm_psx`/`pcm_s16le_planar`/`mp3`）、CRI AAX（`.aax`，`@UTF` 多段无缝 `adpcm_adx`）、Square Enix SCD（`SEDBSSCF` v3 多轨 `pcm_s16be`/`mp3`）、Nintendo THP（v1.1 链式帧头与 `adpcm_thp`）、Capcom MCA（`MADP` v1–v5，`adpcm_thp_le`）、RedSpark（4KB XOR 解密头与 `adpcm_thp`）、Square SVS（`adpcm_psx`）、Black Ops BOA（`adpcm_ms`）、Sample Dump eXchange SDX（8/16/24/32 位无符号小端 PCM）、Audible AA（`.aa`，16 轮 TEA 解密 + 章节表 + MP3/SIPR）、MythTV/NuppelVideo NUV（`.nuv`，`pcm_s16le`/`mp3`）、SGI MV（`.mv` v2/v3，`pcm_s16be`/`pcm_s8`）、Westwood VQA（`SND0`/`SND1`/`SND2`）、Beam SIFF（`SOUN`/`VBV1` `pcm_u8`）、Sega Dreamcast STR（`pcm_s16le_planar`/`adpcm_aica`）、Eurocom MUSX（`adpcm_psx`/`adpcm_ima_dat4`）与 Argonaut CVG（`.cvg` `adpcm_psx`，同时支持 `av_argo_cvg_mux` 封装写入）均已接入统一探测与 `MediaFile::open` 管线；原生 FLAC（`FlacMuxer` / `DecodedAudio::to_flac` / `av_flac_read_pictures`，支持 `PICTURE` 封面、`VORBIS_COMMENT`、`SEEKTABLE`、`PADDING`）、RealMedia（`RmAudioMuxer` / `av_rm_mux_ac3` / `DecodedAudio::to_rm_ac3`，`.RMF`/`PROP`/`CONT`/`MDPR`/`DATA` + `dnet` AC-3）与 AMR（`.amr`/`.awb`）/ 3GP（`.3gp` `samr`/`sawb`）均支持封装写入。MP4/3GP 音视频封装器 `Mp4AvMuxer` 的视频轨可选 H.264、HEVC、AV1、VP9 和 MJPEG（`mp4v` + `esds`），音轨可选 AAC、Opus、AC-3、E-AC-3 和 MP3（`mp4a` + `esds`，16 kHz 及以下用对象类型 `0x69`）；MJPEG 与 MP3 的 sample entry 与 FFmpeg 9.0.3 逐字节一致（MP3 的 `esds` 最大码率除外，FFmpeg 取自编码器内部状态，本仓库写成平均码率），输出经 FFmpeg 回读解码与原文件一致。MP4 的 `mp4_faststart` 把 `moov` 挪到 `ftyp` 之后，其余顶层盒子（`free`、`mdat`、尾部盒子）保持原顺序；FFmpeg 9.0.3 的普通 MP4 经它改写后与 `-movflags +faststart` 的输出逐字节相同。IVF 封装器 `IvfMuxer` 的输出与 FFmpeg 9.0.3 的 AV1、VP9 文件逐字节相同（AV1 包缺时间分隔符时按其 `av1_metadata` 滤镜补上），参考文件经 `MediaFile::open` 播放，逐帧 MD5 与 FFmpeg 一致。GIF 解码器给出 BGRA 画面，`GifEncoder` 从 pal8 帧写出的文件与 FFmpeg 9.0.3 逐字节相同（默认的偏移裁剪与透明差分都移植了）。SRT 与 WebVTT 的解析、生成（`av_srt_parse`、`av_webvtt_write` 等）、Y4M 读写（`av_y4m_open`、`av_y4m_write`）裸视频拆帧（`av_rawvideo_split`、`MediaFile::open_raw_video`）和 BMP 编解码（`av_bmp_decode`、`av_bmp_encode`，`.bmp` 可直接用 `MediaFile::open` 打开）也都与 FFmpeg 对拍过。上述容器均已对标 FFmpeg 9.0.3 验证。 PNM（PGM/PPM/PBM/PAM/PGMYUV）的解码 `av_pnm_decode` 与编码 `av_pnm_encode` 也与 FFmpeg 对拍过，`.pgm/.ppm/.pbm` 可直接用 `MediaFile::open` 打开。 TIFF 的解码 `av_tiff_decode`（条带式，未压缩/PackBits/LZW/Deflate，调色板、灰度、RGB、CMYK、YCbCr）也与 FFmpeg 对拍过，`.tiff/.tif` 可直接用 `MediaFile::open` 打开。 TIFF 的编码 `av_tiff_encode`（未压缩/PackBits/LZW 与 FFmpeg 逐字节一致，Deflate 用自带的 zlib 压缩器 `av_zlib_compress`）也对拍过。 Targa（TGA）的解码 `av_targa_decode` 与编码 `av_targa_encode`、QOI 的 `av_qoi_decode` 与 `av_qoi_encode` 也与 FFmpeg 对拍过，`.qoi` 可直接用 `MediaFile::open` 打开。 Radiance HDR 的解码 `av_hdr_decode` 与编码 `av_hdr_encode` 也与 FFmpeg 对拍过，`.hdr` 可直接用 `MediaFile::open` 打开（帧为 `gbrpf32le`）。 JPEG-LS 的解码并入了 `av_mjpeg_decode`（1 到 16 位灰度与 RGB24），`.jls` 可直接用 `MediaFile::open` 打开。 SGI 的解码 `av_sgi_decode` 与编码 `av_sgi_encode`（灰度、RGB、RGBA，每分量 1 或 2 字节）与 Sun Rasterfile 的解码 `av_sunrast_decode` 与编码 `av_sunrast_encode`（1、4、8、24、32 位，带颜色表）也与 FFmpeg 对拍过，`.sgi`、`.sun` 可直接用 `MediaFile::open` 打开。

### GSM 和 WAV49

```sh
moon run --target wasm cmd/decode-audio -- mono.wav --format caf_gsm --output track.caf
moon run --target wasm cmd/decode-audio -- mono.wav --format caf_gsm_ms --output track-wav49.caf
moon run --target wasm cmd/decode-audio -- mono.wav --format gsm --output track.gsm
moon run --target wasm cmd/decode-audio -- mono.wav --format aifc_gsm --output track.aifc
moon run --target wasm cmd/decode-audio -- mono.wav --format mov_gsm --output track.mov
moon run --target wasm cmd/decode-audio -- mono.wav --format wav_gsm_ms --output track.wav
moon run --target wasm cmd/decode-audio -- mono.wav --format w64_gsm_ms --output track.w64
```

单声道输入自动重采样到 8 kHz。原生 GSM 每包 160 个样本，WAV49 每包 320 个样本。MOV 编辑列表、CAF 包表及 WAV／Wave64 的 `fact` 块记录有效样本数，回读时据此裁剪末包。裸 GSM 和 AIFF-C 解码输出整包样本。已有裸 GSM 可用 `av_mov_mux_gsm` 重封装。

### SBC 和 mSBC 音频

```sh
moon run --target wasm cmd/decode-audio -- input.wav --format sbc --output track.sbc
moon run --target wasm cmd/decode-audio -- voice.wav --format msbc --output voice.msbc
```

`--format sbc` 沿用输入采样率（16、32、44.1 或 48 kHz），支持单声道和立体声。`--format msbc` 把单声道输入重采样到 16 kHz。帧布局和 bitpool 按 FFmpeg 的默认音频码率 128 kb/s 推导，编码结果与 FFmpeg 9.0.3 逐字节一致。只写入完整帧，末尾不足一帧的样本被丢弃，与 FFmpeg 相同。

### Nellymoser 音频

```sh
moon run --target wasm cmd/decode-audio -- voice.wav --format flv_nellymoser --output voice.flv
```

FLV 音轨中的 Nellymoser（SoundFormat 4、5、6）可直接解码播放。`--format flv_nellymoser` 要求单声道输入，采样率为 8、11.025、16、22.05 或 44.1 kHz。编码结果与 FFmpeg 9.0.3 逐字节一致。码流与采样率无关。末尾不足一块的样本补零成块；最后一块的有效样本少于 128 个时（输入恰好是整块时也算），再补一块静音收尾，与 FFmpeg 相同。标签时间戳沿用 FFmpeg 的算法：每块从「起点减 128 样本」处计时，整体平移使首块为 0。

### Ogg Speex 解码

```sh
moon run --target wasm cmd/decode-audio -- input.spx --output decoded.wav
```

支持 8 kHz 窄带、16 kHz 宽带和 32 kHz 超宽带，单声道或强度立体声。读取 Speex 头、Vorbis 评论和多帧音频包，按页 granule 计算时间戳。20 组 Speex 1.2.1 参考样本（CBR、VBR、ABR、不同质量、多帧包、立体声和标签）解码后的完整 f32 输出与 FFmpeg 9.0.3 逐位一致。当前不提供 Speex 编码。

### DDS 纹理解码

`.dds` 可由 `MediaFile::open` 自动识别，也可调用 `av_dds_decode` 读取首个表面的最高分辨率图像。支持 DXT1–DXT5、DX10 头的 BC1–BC5，以及常用的未压缩 RGB 和灰度格式。压缩纹理输出 RGBA，未压缩纹理保留原像素格式。

```sh
moon run --target wasm cmd/extract-frame -- texture.dds --format native --output texture.raw
```

### PCX 图像

`.pcx` 可由 `MediaFile::open` 自动识别。解码支持 RGB24、平面与打包索引以及黑白图。原生 PAL8 输出由紧密排列的索引和尾部 1024 字节的 BGRA 调色板组成，`encode-image` 的 PAL8 输入也使用该布局。

```sh
moon run --target wasm cmd/encode-image -- pcx rgb24 320 240 frame.rgb frame.pcx
moon run --target wasm cmd/extract-frame -- frame.pcx --format native --output decoded.rgb
```

### Windows ICO

`MediaFile::open` 可读取含 PNG 和未压缩 BMP 的 `.ico` 文件，每项图像作为独立视频流暴露。`av_ico_mux` 接收一组已编码的 RGBA8 PNG 或 BMP 图像，生成包含多个尺寸的 ICO。图像最大为 256×256。

```sh
moon run --target wasm cmd/probe -- icon.ico
moon run --target wasm cmd/extract-frame -- icon.ico --format native --output icon.raw
```

### DPX 图像与序列

`.dpx` 可由 `MediaFile::open` 自动识别。支持大小端的单元素、未压缩 8、10、12、16 位灰度和 RGB 系列图像，具体像素格式由位深和描述符决定。10 位和 12 位 RGB 的原生导出按 G、B、R 平面排列，每个样本使用 16 位小端字。内存中的 DPX 序列可由 `MediaFile::open_images` 打开，连续的 DPX 数据也可用 `av_image2_split` 按文件头长度拆分。

```sh
moon run --target wasm cmd/encode-image -- dpx gbrp10be 1920 1080 frame.gbrp10be frame.dpx
moon run --target wasm cmd/extract-frame -- frame.dpx --format native --output frame.gbrp10le
```

### JPEG 2000 图像

`MediaFile::open` 自动识别 `.jp2` 和 `.j2k` 裸码流，`MediaFile::open_images` 可读取内存中的 JPEG 2000 图像序列。Part 1 解码支持无损 5/3 和有损 9/7 小波、五种渐进顺序，以及灰度、RGB、YUV、带 alpha 和调色板的像素格式。原生导出保留像素格式和位深，多字节样本按小端序存储。

```sh
moon run --target wasm cmd/probe -- frame.jp2
moon run --target wasm cmd/extract-frame -- frame.j2k --format native --output frame.raw
```

本次覆盖静态图像解码。HTJ2K（Part 15）和 JPEG 2000 编码未实现。

### 图像编码

```sh
moon run --target wasm cmd/encode-image -- png rgba 320 240 frame.rgba frame.png
moon run --target wasm cmd/encode-image -- apng rgba 320 240 frames.rgba animation.apng 12
moon run --target wasm cmd/encode-image -- mjpeg rgb24 320 240 frames.rgb output.mjpeg 85
```

输入为紧密排列的原始像素。PNG 接收一帧，APNG 和 MJPEG 接收连续帧。APNG 的末尾参数是帧率，MJPEG 的末尾参数是 JPEG 质量（1–100）。PNG/APNG 支持灰度、灰度带 alpha、RGB 和 RGBA，16 位样本使用大端序。MJPEG 接收 `gray`、`rgb24`、`yuvj420p` 或 `yuvj444p`。

### 导出帧滤镜

`extract-frame --vf` 按顺序执行逗号分隔的滤镜，在缩放和像素格式转换前处理原生像素。几何滤镜支持整数裁剪 `crop=宽:高:X:Y`、`hflip`、`vflip`，以及 `transpose=clock`、`cclock`、`clock_flip`、`cclock_flip` 四个转置方向；像素滤镜支持 `negate`、`limiter`、`lumakey` 和 `hue`，可与几何滤镜任意交错（表达式里的逗号写成 `\,`）。

```sh
moon run --target wasm cmd/extract-frame -- input.mp4 --vf "crop=640:480:16:8,hflip,transpose=clock" --output frame.yuv
moon run --target wasm cmd/extract-frame -- input.mp4 --vf "negate=components=r+g,limiter=min=16:max=235:planes=7,hue=h=90:s=0.5" --output filtered.yuv
```

YUV 裁剪按 FFmpeg 的默认规则对齐色度采样网格。转置支持 RGB、灰度和水平与垂直抽样对称的平面 YUV，例如 4:2:0 和 4:4:4。4:2:2 和索引色可裁剪与翻转。

- `negate=components=y+u+v+r+g+b:negate_alpha=0` 逐分量反相（`255-v` 或 `(1<<depth)-1-v`）。`components` 默认 `0x77`（y+u+v+r+g+b，不含 alpha），按 `+`/`-` 组合或写数值；`negate_alpha=1` 只把平面滤镜的平面掩码扩到 alpha，打包 RGB 的 alpha 需在 `components` 里显式写 `a`。支持平面 YUV/YUVA、平面 GBRP/GBRAP、灰度 8–16 位以及 RGB24/BGR24、RGBA/BGRA/ARGB/ABGR、RGB48/BGR48、RGBA64/BGRA64；请求的格式没有该分量时报错。
- `limiter=min=0:max=65535:planes=15` 把 `planes` 位掩码选中的平面像素值裁剪到 `[min, max]`，并按输入位深把上下界钳到 `(1<<depth)-1`（默认上下界钳制后不改变 8 位画面）。支持平面 YUV/YUVA、平面 GBRP/GBRAP 和灰度 8–16 位；位置参数依次为 min、max、planes。
- `lumakey=threshold=0:tolerance=0.01:softness=0` 对平面 YUVA 8–16 位，把 `[threshold-tolerance, threshold+tolerance]` 内的亮度对应 alpha 置 0，`softness` 在两侧按 `max - (luma - black + soft)*max/soft` 与 `(luma - white)*max/soft` 做线性过渡，范围外的 alpha 保持不变。选项均为 0–1 的归一化值，位置参数顺序 threshold、tolerance、softness。
- `hue=h=90:s=1:b=0`（或用 `H=` 写弧度）用表达式设置色相、饱和度和亮度，可用变量 `n`、`pts`、`r`、`t`、`tb`（单帧命令行按全 0 求值），同时给 `h` 和 `H` 报错。只支持平面 YUV/YUVA 8 位和 10 位；色度旋转使用上游 16 位定点系数与 `luma ± brightness` 查表公式，`saturation=0` 把 U/V 收到中点，`brightness` 只改亮度。位置参数顺序 h、s、H、b。
- 像素滤镜通过帧的像素格式名识别位深、字节序、平面/打包和分量顺序（例如 `yuv420p10le`、`rgb24`、`bgra`、`gbrp16be`）；`pal8`、`rgb565le` 等未支持的格式只能在纯几何链中使用。当前只处理单帧，`hue` 的表达式时间变量没有帧时间戳可代入。

## 运行浏览器 Demo

安装 MoonBit 工具链和 Python 3。在仓库根目录用 Bash 运行以下命令（Windows 可用 Git Bash）。

```sh
bash scripts/build_demo.sh --split
python -m http.server 8000 --directory demo
```

用支持 WasmGC 和 JS String Builtins 的浏览器打开 [本地 Demo](http://localhost:8000/)。点击「试用样片」或「选择文件」查看媒体信息，然后按需操作。

### Wasm 分包

省略构建参数时也使用 `--split`。页面打开时不下载 Wasm，选中文件后才加载探测包。每个 Worker 在首次使用功能时加载模块，后续请求复用该 Worker 内的实例。播放和拼接所需的状态分别由视频包和剪辑包维护。

| 产物（`demo/wasm/`） | 加载时机 |
| --- | --- |
| `probe.wasm` | 选择媒体后探测，或者读取字幕、提取内嵌封面 |
| `video.wasm` | Wasm 播放、截图、缩略图和画面故障检测 |
| `audio.wasm` | 音频分析、试听、导出或后期处理。带音轨的视频故障检测也会使用此包 |
| `edit.wasm` | 关键帧裁剪或拼接 |
| `transcode.wasm` | 转码为 H.264、HEVC 或 AV1 |

本地部署时保留 Wasm 文件和生成的 `demo/wasm/layout.json` 的相对路径。想使用单文件版本，运行 `bash scripts/build_demo.sh --single`，清单会切换到 `demo/api.wasm`。两个模式都保留相同的浏览器功能。分包独立链接，共用的底层代码可能出现在多个包里，因此分包的累计下载量可能大于单文件。

构建两种模式后，可用 Node.js 24 运行 `node --test scripts/demo_wasm.test.mjs`，验证 Worker 的按需请求、失败重试和单文件兼容。

### 使用功能

- **播放和截图**　视频可切换「Wasm 播放」后定位并截图，也可用 MoonBit 把首帧导出为 PNG 或 JPEG。音频文件可用「Wasm 播放」解码成 WAV 在页面试听。
- **导入音频**　支持 APE、ASF/WMA（含 WMA Pro）、WAV 里的 WMA Pro（标签 0x0162）、WavPack、Shorten、Musepack SV7/SV8、RealMedia/RealAudio（RA 14.4、RA 28.8、Cook、SIPR 音轨，含带视频轨的 RM/RMVB）、AMR-NB/AMR-WB（`.amr`、`.awb` 与 3GP 的 AMR 音轨）、G.723.1（裸 `.tco`/`.rco`、WAV 标签 0x0042/0x0111/0xA100 与 Vivo v1 音轨）、ADPCM（WAV 里的 MS / IMA / OKI / Yamaha，MOV/MP4 里的 MS / IMA / `ima4`），以及 AIFF/AIFF-C（PCM、Apple IMA4）、裸 `.dts` 核心流和 MLP/TrueHD 裸流。Matroska 文件可读取 DTS 核心、AC-3、E-AC-3 和 MLP/TrueHD 音轨。
- **导出音频**　选择 WAV、FLAC、WavPack、AC-3、S/PDIF（AC-3）或 Ogg/Vorbis，点击「生成音频」。WavPack 导出为 16 位单声道或立体声。AC-3 和 S/PDIF 支持 32、44.1 和 48 kHz 的单声道或立体声，末帧补齐到 1,536 个样本。实验性 Ogg/Vorbis 输出需要立体声。
- **音频后期处理**　展开音频导出下的「音频后期处理」，可加淡入淡出、去除首尾静音、按目标 LUFS 调整音量，或添加第二条音轨混音。响度归一化和混音支持单声道与立体声。
- **分析音轨**　点击「分析音轨」，查看首条音轨的波形、采样峰值和静音区间。单声道和立体声可测整体响度（LUFS）。
- **视频缩略图**　选择最多取 6、12 或 24 帧，下载带时间戳的 PNG 总览，或生成每帧停留 0.5 秒的 APNG 循环动图。
- **字幕**　打开带文本字幕的 MP4（mov_text）或 MKV（UTF-8），在预览区选轨播放，并可导出 SRT 或 WebVTT。
- **视频故障检测**　点击「检测视频」，查看黑场、画面冻结和首条音轨静音，点击结果定位。
- **关键帧裁剪与拼接**　导入 H.264 MP4（可带一条 AAC 音轨），输入裁剪范围，或添加参数一致的后续片段。导出时复制音视频压缩包，裁剪结果显示对齐到 IDR 后的实际区间。
- **转换视频**　选择 MP4（H.264、HEVC 或实验性 AV1），点击「转换视频」。AV1 最多处理 120 帧，等比缩放后居中补边，输出长边最多 512 像素。WebM 选项使用浏览器自带的编码器。

Demo 支持单文件最多 64 MiB，拼接最多 8 段、合计 96 MiB。耗时处理可点击「取消处理」或切换文件，超时也会自动停止。HEVC 采用批量解码，能处理的时长随画面分辨率而缩短。

项目目标与后续计划见[项目申报书](doc/项目申报书.md)。

## 发布形态与专利说明 / Distribution and patent notice

本仓库采用单仓库、两种发布形态，共用这份 README。

**精简版**从 `restricted/` 源码编译为 WebAssembly 后发布到 npm。本包不包含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。对应源代码见本仓库与 npm 版本相同的 git tag。随包附许可证全文。

**完整版**只提供源代码，不提供编译产物。维护者不对外提供或分发完整版的 WASM 编译产物、二进制文件、可执行程序、静态库、动态库、`bin/` 目录中的编译产物、预编译包或其他预构建制品。GitHub Releases 只挂源码包。下文完整构建命令供使用者自行在本地构建。

**The maintainers release the full build as source code only.** They do not publicly provide or distribute WASM build artifacts, binaries, executables, static or shared libraries, compiled artifacts under `bin/`, precompiled packages, or other prebuilt artifacts of the full build. The build commands below are for local builds by users.

### 专利说明

除适用许可证明确授予的权利外，本声明不授予额外专利许可。本说明是事实陈述，不修改许可证，不构成使用条件。

H.264、HEVC、AAC 等编解码标准在一些司法辖区可能受专利池（如 Via LA）约束。是否需要专利许可、向谁取得，取决于你的使用方式和所在地区。

如果你把本项目编译成二进制并分发，专利许可问题由你自行评估。项目作者没有从专利池取得许可，也没有能力把这种许可传递给你。Cisco 对 openh264 的免费专利授权是另外的合同，不随源代码传递。

精简版 WASM 不包含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。完整版仅提供源码。是否编译、是否使用特定编解码器，由你自行评估。

npm 包不承诺重建出逐位相同的二进制；时间戳与编译器版本不同都会导致哈希不同。构建命令见[本地构建](#本地构建)。

**Except for rights expressly granted under the applicable license, this notice grants no additional patent license.** It is a statement of fact, does not amend the license, and is not a condition of use. Whether a patent license is needed, and from whom, depends on how you use the software and where. If you compile and distribute binaries, you evaluate patent licensing yourself. The authors have not obtained a license from any patent pool and cannot pass one to you.

详见 [LICENSE.md](LICENSE.md) 与 [LEGAL.md](LEGAL.md)。本项目采用 **LGPL-2.1-or-later**（OSI 认可的开源许可证），`moon.mod` 中声明的 `license` 字段一致；上游 FFmpeg 代码的版权、许可与无担保声明保留在各源文件中。

### ⚠️ 历史版本提示 / Historical version notice

本仓库早期开发提交未包含专利风险提示。截至本声明更新之日（2026-12-10），所有历史提交快照仅为开发过程中的中间版本，不作为项目正式发行版本。

无论检出任何版本代码，使用者均应自行评估编译、分发及运行相关产物涉及的专利与许可要求，并承担其自身行为依法产生的相应责任。**商用前请自行进行专利与许可证合规评估，并在必要时取得授权。**

历史版本未包含提示，不表示不存在专利风险或已获得相关授权。“非正式发行版本”的描述不否认代码曾被公开或分发，也不撤销既有义务；本声明不免除维护者依法承担的责任，不修改适用开源许可证。

Early development commits in this repository did not include a patent-risk notice. As of this notice's update date (2026-12-10), all historical commit snapshots are intermediate development versions and are not designated as formal project releases.

Regardless of which version is checked out, users should independently assess the patent and licensing requirements associated with compiling, distributing, and running the resulting artifacts, and bear the responsibilities arising under applicable law from their own activities. **Before commercial use, conduct a patent and license compliance assessment and obtain authorization where required.**

The absence of a notice in historical versions does not establish the absence of patent risks or the existence of authorization. Describing a version as an informal development snapshot does not deny that code was made public or distributed, or discharge existing obligations. This notice does not exempt maintainers from their legal responsibilities or amend applicable open-source licenses.
