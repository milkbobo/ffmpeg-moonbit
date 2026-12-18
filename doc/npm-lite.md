# npm 页面描述与发布清单（精简版）

本文是发 npm 用的文案和清单。措辞只做事实陈述，不做卖点，不提「完整版」三个字。
对应备忘录 § 08，与 README 的发布政策一致。

## 1. 包名

**不要用** `ffmpeg-moonbit-restricted`。FFmpeg 是 Fabrice Bellard 的商标，
包名别叫 ffmpeg。

推荐二选一：

| 包名 | 说明 |
| --- | --- |
| `moonffmpeg-lite` | 项目名 + lite，不带 ffmpeg 前缀 |
| `@milkbobo/moonffmpeg-lite` | 作用域包，更不容易撞名 |

下文以 `moonffmpeg-lite` 为例。定了名字就不要再换。

## 2. 版本与 tag

- `version`: `9.0.3`（对标 FFmpeg n9.0.3，与旧草稿一致）
- tag: `lite-9.0.3`，打在当前 master（含专利源码的完整仓库）上
- 不删 `patented/`、`pending_review/`，那些代码留在仓库里
- npm 包里**不放**专利编解码的源码和 WASM

README 里「与包版本相同的 git tag」这句，发布时如果 tag 不叫 `9.0.3`，
把 README 那句改成 `lite-9.0.3`。

## 3. package.json

```json
{
  "name": "moonffmpeg-lite",
  "version": "9.0.3",
  "description": "FFmpeg subset ported to MoonBit, compiled to WebAssembly. Does not include H.264, HEVC, AV1, VP9, AAC, Opus, or AC-3 codecs.",
  "license": "LGPL-2.1-or-later",
  "repository": {
    "type": "git",
    "url": "git+https://github.com/milkbobo/ffmpeg-moonbit.git"
  },
  "homepage": "https://github.com/milkbobo/ffmpeg-moonbit#readme",
  "bugs": "https://github.com/milkbobo/ffmpeg-moonbit/issues",
  "keywords": [
    "moonbit",
    "wasm",
    "media",
    "audio",
    "image",
    "flac",
    "png",
    "wav"
  ],
  "files": [
    "restricted.wasm",
    "LICENSE.md",
    "LEGAL.md",
    "COPYING.LGPLv2.1",
    "COPYING.LGPLv3",
    "NOTICE",
    "README.md"
  ],
  "main": "./restricted.wasm"
}
```

`files` 白名单就是上面这几个，**不要**写 `"**"`。写了 `**` 会把
`patented/`、`pending_review/` 一起打进包里。

## 4. npm 页面 README

npm 货架上的正文用下面这份。**不要**把 GitHub 的完整 README 贴上去——
那里面有 H.264 转码 Demo 和编解码大表，用户会以为拿到了全功能。

---

# MoonFFmpeg Lite

FFmpeg 子集的 MoonBit 移植，预编译为 WebAssembly。

本包不包含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。

## 包含什么

从 `restricted/` 源码编译的 WASM，只挂免版税或专利已到期的格式：

**图像**  
PNG/APNG、QOI、PNM、BMP、PCX、DPX、TGA、Sun Raster、SGI、Radiance HDR、
TIFF、GIF、JPEG/MJPEG、JPEG-LS、JPEG 2000 Part 1、DDS，以及 zlib。

**音频解码**  
FLAC、PCM 家族、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726/G.723.1、
GSM 06.10、Speex、MACE、通用 ADPCM/DPCM、ALAC、WavPack、TTA、Shorten、
Musepack SV7/SV8、QOA、APE、MLP/TrueHD、DSD/DST、DFPWM、
WMA v1/v2/Pro/Lossless/Voice、MSN Siren、SBC/mSBC、经典 aptX、
RealAudio 14.4/28.8。

**音频编码**  
FLAC、PCM 家族、MP1/MP2/MP3、Vorbis、G.711/G.722/G.726、GSM 06.10、
通用 ADPCM、ALAC、WavPack、TTA、QOA、DFPWM、WMA v1/v2、SBC/mSBC、经典 aptX。

**容器**  
WAV/Wave64 读写、AIFF/AIFF-C、Ogg（Vorbis/Speex/FLAC）、
Matroska/WebM 基础封装、IVF、Y4M、SRT/WebVTT 等。
不含 HLS、DASH、MPEG-TS、MPEG-PS。

## 不包含什么

H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。
也没有视频编解码器。

## 怎么用

需要 [MoonBit](https://www.moonbitlang.com/) 工具链（`moonrun`）。

```sh
moonrun node_modules/moonffmpeg-lite/restricted.wasm --help
```

构建命令与源码见仓库。

## 对应源代码

本包对应源代码见 repository 字段指向的仓库与 git tag `lite-9.0.3`。

从该 tag 的 `restricted/` 目录用下面命令重建本包 WASM：

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
```

npm 包不承诺重建出逐位相同的二进制。

## 许可证

LGPL-2.1-or-later。许可证全文随包附上：
[LGPL 2.1](https://www.gnu.org/licenses/old-licenses/lgpl-2.1.en.html)，
[LGPL 3](https://www.gnu.org/licenses/lgpl-3.0.en.html)。

FFmpeg 是 Fabrice Bellard 的商标。本项目是独立移植，不代表 FFmpeg 官方。

## 专利说明

本包不包含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。

除适用许可证明确授予的权利外，本声明不授予额外专利许可。
本说明是事实陈述，不修改许可证，不构成使用条件。

是否需要专利许可、向谁取得，取决于你的使用方式和所在地区。
如果你把本项目编译成二进制并分发，专利许可问题由你自行评估。
项目作者没有从专利池取得许可，也没有能力把这种许可传递给你。
Cisco 对 openh264 的免费专利授权是另外的合同，不随源代码传递。

是否编译、是否使用特定编解码器，由你自行评估。

---

## 5. NOTICE 文件

仓库根放一份 `NOTICE`，随包带上：

```
本作品是 FFmpeg n9.0.3 的 MoonBit 移植衍生作品。
原始著作权归 FFmpeg 开发者。
本项目按 LGPL-2.1-or-later 发布，不变更许可证文本。
修改基线与日期见 git log 与各文件头部声明。
```

英文对照可加在同一文件里。备忘录要求 NOTICE 不变更许可证文本。

## 6. 禁写清单

npm 描述、README、package.json 里不要出现下面这些：

| 不要写 | 原因 |
| --- | --- |
| 想要 H.264 / 完整版？去 GitHub 自己编 | TQ Delta 型诱导 |
| 不用买 Via LA 授权，自己编就行 | 同上 |
| 本软件不含任何专利 | 假陈述 |
| 随便商用没问题 | 假陈述 |
| 编译即视为放弃专利诉讼 | 进一步限制 |
| 使用前必须取得专利许可，否则不得编译 | 进一步限制 |
| 本包是阉割版，完整版啥都能转 | 诱导 + 内部黑话 |
| 问题编解码器 | 内部黑话 |
| 不授予任何专利许可 | 和 LGPL 3 / GPL 3 冲突 |
| 重建出相同二进制 / 哈希一致 | 假陈述 |
| Want H.264? Compile the full version yourself | 英文诱导 |

可以写的中性句：

- 本包不包含 H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。
- 对应源代码见仓库与 tag `lite-9.0.3`。
- 采用 LGPL-2.1-or-later，随包附许可证全文。
- 本项目不授予额外专利许可（许可证已授予的权利不受影响）。
- 是否编译、是否使用特定编解码器，由你自行评估。

## 7. 打包步骤

1. 编 WASM：
   `moon build --target wasm --release --target-dir _build/npm-lite restricted/cmd/restricted`
2. 拷贝产物：
   `_build/npm-lite/wasm/release/build/restricted/cmd/restricted/restricted.wasm` → 包根 `restricted.wasm`
3. 拷贝 `LICENSE.md`、`LEGAL.md`、`COPYING.LGPLv2.1`、`COPYING.LGPLv3`、`NOTICE`、本 README
4. `npm pack --dry-run` 核对清单：**不能出现** `patented/`、`pending_review/`、
   `libavcodec/`、`h264`、`aac`、`opus`、`ac3` 文件
5. 打 tag：`git tag lite-9.0.3 master && git push origin lite-9.0.3`
6. `npm publish` 待账号凭证与明确指令

## 8. 对应源码的两种做法

**做法 A（本文件的默认）**　tarball 只放 WASM + 许可证 + NOTICE，
对应源码指向仓库 tag `lite-9.0.3`。tag 在完整仓库上，含专利源码也没关系——
重建精简版只用 `restricted/`。

**做法 B（更保守）**　把 `restricted/source-files.txt` 列的文件也打进 tarball。
GPLv2 § 3(a) 原地满足，不依赖 tag 存活。做 B 时 `files` 加上源码目录，
仍然不放 `patented/`。

两种做法都不需要删仓库里的专利代码。

## 9. GitHub README 与 npm 的分工

| 位置 | 放什么 |
| --- | --- |
| GitHub README | 两种发布形态表、完整功能表、专利说明、构建命令 |
| npm 页面 | 本文第 4 节这份，只讲精简包有什么、没什么、源码在哪 |
| package.json description | 第 3 节那句英文 |

npm 货架上**不出现**「完整版」三个字，也不出现 H.264 转码 Demo。
