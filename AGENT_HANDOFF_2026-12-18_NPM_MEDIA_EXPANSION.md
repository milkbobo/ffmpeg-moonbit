# 交接：受限 npm 媒体工具扩展（NPM_FEATURE_CHECKLIST 推进中）

日期：2026-12-18。状态：**目标未完成，工作区干净，已提交并推送**。

---

## 0. 接手第一件事

```
cd D:\project\moonbit
set PATH=C:\Users\milkb\.moon\bin;%PATH%
moon test --target wasm-gc --target-dir _build/lead-test restricted/browser restricted/media
```

基线应为 `Total tests: 73, passed: 73, failed: 0`（browser 9 + media 64）。

Git 状态：

```
## master...origin/master
aebc4012 Repair tools row in npm checklist table
86bd4596 Expand restricted media tools with decoders, encoders, probes and muxers
```

无未提交改动。`86bd4596` 是主体（40 文件，+9153 行），`aebc4012` 修复了清单表格第 17 行被误替换成 43k 字符的损坏。

---

## 1. 目标（来自 goal-f80bd6ba）

> 按 `doc/NPM_FEATURE_CHECKLIST.md` 继续补全待补功能：把已审查的受限实现接入 MoonBit media、Wasm 导出、JavaScript API 和 CLI，为每项写详细用法并逐项用真实样本验证，更新清单与发布文档。

**判定：未完成。** 已接入项做到“本地已接入 + FFmpeg 对照 + 文档”，但清单第 7–17 行仍有约 40+ 个“待补”项，且发布级验证（独立快照、tarball 干净安装、浏览器实测、npm registry 复验）完全未做。所有新项只能标注“本地已接入”，**不能标“已发布 9.0.7”**。

目标当前为 `active` / `disarmed`（会话恢复后解除武装）；用户说“继续”时需 `update_goal(action=resume)` 重新激活。

---

## 2. 立项背景与约束

- 受限树 `restricted/` 保持 media → Wasm → JS/CLI 完整链路；新实现只写入受限目录树。
- 每项必须真实验证（优先 FFmpeg N-78313：`D:\MediaToolkit\ffmpeg.exe`；`D:\project\FFmpeg-n9.0.2\ffmpeg.exe` 缺 DLL 不可用）。
- 文档 / 清单如实记录限制与剩余项；未发布的新功能一律标“本地已接入”。
- Node v24；MoonBit 在 `C:\Users\milkb\.moon\bin`，未加入 PATH。
- `scratch/` 与 `.scratch/` 已 gitignore，所有验证脚本与样本留在那里，不提交。

---

## 3. 接线模式（新增功能必须照做）

1. media 层：`restricted/media/<topic>.mbt` 写 `pub fn ... -> ... raise`，视图/字符串用 `Json` 时不能构造 `Json::Null`/`Json::String`（只读类型），用 `Json::null()`/`Json::string()`/`Json::object(map)`/`Json::number()`。
2. 包清单：`restricted/media/moon.pkg` 加 import（跨包结构体要 `pub(all)`，如 `JpegImage`/`ApngFrame`）。
3. Wasm 导出：`restricted/browser/api.mbt` 加 `#export_name("ff_xxx")` + `pub fn`，错误统一 `media_error("<CODE>", ...)`。
4. JS：`restricted/browser/index.mjs` 加方法，`bytes(input)` 编码、`decodeMediaBytes()` 解码；返回 JSON 时 `media.call(...).<field>` 取字段（注意 `call()` 会剥掉 `ok` 层）。
5. CLI：`restricted/cli/cli.mbt` 加 `--help` 行 + `[_, "verb", ...]` 分支。
6. 白名单：`restricted/source-files.txt` 登记新 `.mbt`（`compiled-packages.txt` 无新包无需改）。
7. 测试：`restricted/media/<topic>_wbtest.mbt` 写白盒测试；`scratch/lead-verify/*.mjs` 写真实样本验证与 CLI↔JS 逐字节比较。
8. 文档：README 章节 + CLI 示例 + Release coverage；清单对应行与验证记录表。

构建命令：

```
moon build --target wasm --release --target-dir _build/lead-cli restricted/cmd/restricted
moon build --target wasm-gc --release --target-dir _build/lead-browser restricted/browser
```

产物复制到 `scratch/lead-verify/` 后跑 `.mjs` 验证；`node.mjs` 是 WasmGC `WebAssembly.compile` 加载器（含 `builtins:["js-string"]`）。

---

## 4. 已接入功能（按类别）

### 4.1 静态图像与动画
- JPEG/MJPEG 单图、JPEG-LS 2–16 位（44 个手写夹具）、显式 TGA；`decode`/`decodeImageAs`。
- APNG/GIF 多帧读写：`decodeAnimation`、`encodeApng`、`encodeGif`；APNG 无损往返、GIF 确定性 3-3-2 量化（最大误差 64）与透明索引处理。
- `animation_concat.mbt` 提供 `encode_apng_concat`/`encode_gif_concat`（长度字节拼接 + CSV 延迟），供 JS/CLI 复用。

### 4.2 音频解码与容器
- 原生 FLAC、MP1/MP2/MP3 裸流、Ogg Vorbis/FLAC/Speex；Vorbis 按最终 granule 裁剪（修复了首块长度误减）。
- 无损/归档：WavPack、TTA、Shorten、QOA、APE、Musepack SV7/SV8、MLP/TrueHD、DSD DSF/DFF→float32、G.723.1。
  - JS：`wavpackToWav`、`ttaToWav`、`shortenToWav`、`qoaToWav`、`apeToWav`、`mpc7ToWav`、`mpc8ToWav`、`mlpToWav`、`truehdToWav`、`g7231ToWav`、`dsfToWav`、`dffToWav`；CLI 对应连字符命令。
- 电话/分块：G.711 A/μ、G.722、G.726（2–5 位）、GSM 06.10（原生 + WAV49）、DFPWM、SBC/mSBC、aptX classic、SMPTE 302M、Blu-ray LPCM、D-Cinema DAUD、planar s16le/s16be。
- 容器：Wave64、AIFF/AIFF-C、AU、VOC、PVF、EPAF、8SVX/16SV、WSD、SDS、SIFF（纯音频 + VBV1 音轨）、LXF 音轨、VQA 音轨（SND0/1/2）、SWF 音轨（MP3 逐帧 + skip_samples 裁剪）。
  - 注意：8SVX FFmpeg 按无符号 u8 读，本包按 IFF 规范有符号解码（已记录差异）；VQA SND2 与 FFmpeg 样本数一致但值有差异；SDS/WSD 无 FFmpeg 对照（仅内部一致性）。

### 4.3 音频编码
TTA、WavPack、QOA、RoQ DPCM、ADPCM WAV（IMA/MS/Yamaha）、MP2、MP3、Ogg FLAC/Vorbis（仅立体声质量 8），以及全部电话/分块编码。TTA/WavPack 输出 FFmpeg 解码逐字节一致；ADPCM MS/Yamaha 逐字节，IMA 有细微解码差异。

### 4.4 视频
- H.263/H.261 逐帧：JS `decodeH263Frame`/`decodeH261Frame`，CLI `h263-decode`/`h261-decode`。按 FFmpeg 解析器起始码切图（H.263 `00 00 80`；H.261 `00 01 0X`），逐图喂入有状态解码器，与 FFmpeg 解码帧逐字节相同。
- **DV 与 MPEG-4 Part 2 刻意不暴露**：DV 封装写 B-play 交错布局需解封装重排；FFmpeg 编码器恒输出含 quarter-pel/GMC 的 ASP 流，受限移植拒绝。
- 容器：Y4M/IVF 读写；MP4/MKV 静帧轨（`imagesToMp4`/`imagesToMkv`，PNG/MJPEG，长度前缀帧包 `packFrames`/CLI 直接读打包文件）；字幕封装（`subtitlesToMp4`→tx3g、`subtitlesToMkv`→Matroska 文本轨，SRT/VTT 输入，FFmpeg 回提取一致）。

### 4.5 工具
- `probe`（JS）与 CLI `probe`：ffprobe 风格，覆盖 24 类容器（VOC/PVF/EPAF/SVX/QOA/WavPack/APE/Shorten/TTA/FLAC/Ogg FLAC/Vorbis/Speex/MLP/TrueHD/DSF/DFF/WSD/SDS/AEA/xWMA/SIFF/LXF/SWF/VQA/Y4M/IVF）。WavPack/Ogg 附带 `format.tags`；无魔数裸流（GSM/SBC/G.723.1）有意不探测以防误判。
- `md5`/`crc32`（JS + CLI）：纯 MoonBit，RFC 1321 七向量全对，CRC-32 校验值 0xCBF43926 与 Node `zlib.crc32` 一致。
- 沿用基线：`convertSubtitles`（SRT↔VTT）、`compressZlib`/`decompressZlib`、`faststart`。

完整 JS 方法约 96 个（见 `restricted/browser/index.mjs`），CLI 动词约 80 个（见 `restricted/cli/cli.mbt --help`）。

---

## 5. 验证基础设施

- 白盒测试：`restricted/media/*_wbtest.mbt`、`restricted/browser/api_wbtest.mbt`，共 73 项。
- 真实样本脚本：`scratch/lead-verify/` 下 `test_*.mjs`、`cmp_*.mjs`、`an_*.mjs`、`gen_*.mjs`。
- 关键验证脚本：
  - `cmp_cli_js*.mjs` / `cmp_*_cli_js.mjs`：CLI 与 JS 输出逐字节比较。
  - `test_encoders.mjs`/`cmp_encoders.mjs`：编码往返 + FFmpeg 解码对照。
  - `cmp_arch2.mjs`、`cmp_pcm_containers.mjs`、`cmp_siffvb.mjs`、`cmp_lxf.mjs`、`cmp_vqa.mjs`：容器解码对照。
  - `cmp_video_cli_js.mjs`：H.263/H.261 帧对照。
- 所有新 CLI 命令输出与 JS API 逐字节一致；已接入项均写有 README 用法与清单验证记录。

---

## 6. 已知坑（调试中踩过，避免重犯）

1. **Json 构造**：`Json::Null`/`Json::String(...)` 是只读类型，不能构造；用 `Json::null()`/`Json::string()`/`Json::object(Map)`。重建 envelope 时必须保留 `{ok, probe:{format, streams}}` 外层结构，否则 JS `.probe` 取不到。
2. **probe 顺序**：不要把无魔数裸流（GSM/SBC/G.723.1）放进 probe 链，否则会误吞 QOI/WAV 输入（曾导致两个回归测试失败）。
3. **MD5 轮函数**：`~x` 掩码要写 `0xffffffffU - x`；轮内必须加 `m[g]`；`UInt32` 字段要 `mut` 才能累加；`+` 在 UInt 上已足够（溢出如何处理需注意）。
4. **Vorbis granule**：`decode_stream_impl` 的 `target` 应为 `total_samples`，不要再减首块长度。
5. **跨包结构体**：media 访问其他包的结构体字段时必须 `pub(all)`（`JpegImage`/`ApngFrame` 已改）。
6. **WAV 读取**：`telem_wav_samples` 已支持 WAVE_FORMAT_EXTENSIBLE（PCM 子格式）；旧版不支持导致多声道/24 位 FFmpeg WAV 读不了。
7. **CLI 参数解析**：`@string.parse_int(x)` 已返回 `Int`，不要再 `.to_int()`；曾误写导致编译报错。
8. **PowerShell 脚本中文**：`write`/`edit` 工具写 UTF-8 最稳；pwsh 内联 here-string 含中文易被系统编码破坏（曾导致清单表格 43k 字符损坏）。修文档用 Node `readFile/writeFile('utf8')` 更可靠。
9. **SND1 夹具**：`decode_ws_snd1` 需要 payload 前的 code size 与 decoded size 两字节（demuxer 只给 body），合成夹具要按 `size LE16 + decoded LE16 + data` 构造，否则报 `invalid packet sizes`。
10. **LXF 校验和**：包头最后 4 字节是所有前导 u32 之和的负值；音频字段在 ver=0 时位于偏移 40（不是 32），VBHD size 是大端 32。

---

## 7. 剩余待办（按清单原样）

- 静态图像：TIFF 多页、MJPEG 流逐帧、DDS/JPEG2000 像素布局核对；JPEG 质量参数。
- 动画：APNG 非零偏移/blend/dispose 复杂样本；GIF 透明与 disposal 全组合。
- 基础音频：MP3 Xing/Info 延迟与填充元数据；Ogg Speex 编码；Vorbis 多声道。
- 电话/分块：MACE、MSN Siren、DVD LPCM；SBC/Blu-ray/DAUD/MP3 高级参数。
- 无损解码：**ALAC**（需容器 magic cookie，受限树无 CAF/MP4/MKV 解封装入口）、DST 压缩帧、**WMA v1/v2/Pro/Lossless/Voice**（需 ASF 解封装）、RealAudio、ATRAC。
- 音频编码：ALAC、WMA v1/v2、MP3 ID3/Xing 封装与 VBR。
- 视频解码：MPEG-4 Part 2（需 simple-profile 源或补特性）、DV（需 B-play 重排）、VP3、MSMPEG4、WMV7/8、RV10/20/30/40、legacy 编解码器；FLV/AVI 容器轨道取包。
- 容器：Ogg Theora 写入、Matroska/WebM 通用封装、SWF 封装写入、LXF、image2、MXF 标签；xWMA/AEA 音频入口。
- 工具：容器到容器重封装、取帧批处理、MXF/RIFF 标签写入、滤镜盘点。
- **发布级验证（全部未做）**：独立受限源码快照、tarball 干净安装、浏览器真实文件运行、npm registry 完整性复验。

---

## 8. 发布级验证步骤（目标收尾必做）

1. 用 `restricted/source-files.txt` 与 `compiled-packages.txt` 生成独立受限快照，确认只含白名单文件。
2. 在独立目录构建 CLI 与 WasmGC（上面的两条 build 命令，target-dir 指向新目录），确认 0 errors。
3. 打 tarball，在干净目录安装，按清单逐项跑 Node.js、浏览器与 CLI 验证（复用 `scratch/lead-verify/*.mjs`，但样本要随包或用公开可复现夹具）。
4. 从 npm registry 安装确切版本，复验完整性与导出。
5. 只有已接线、已文档化且通过安装包验证的行才标“已发布”；在此之前 README/清单保持“本地已接入”措辞。

---

## 9. 文件索引

- `doc/NPM_FEATURE_CHECKLIST.md` —— 权威状态与逐项验证记录（主表第 5–17 行，记录从第 21 行起）。
- `doc/npm-lite.md` —— npm 发布规划（包名 `moonffmpeg-lite`、版本、package.json `files` 白名单）。
- `restricted/browser/README.md` —— 每个功能组的用法、参数、限制、示例与 Release coverage。
- `restricted/media/*.mbt` —— 21 个新模块（13 个实现 + 8 个 `_wbtest`），全部在 `source-files.txt` 白名单。
- `restricted/browser/api.mbt`（96 个导出）、`index.mjs`（JS 方法）、`restricted/cli/cli.mbt`（80 个动词）。
- `scratch/lead-verify/` —— 所有验证脚本、样本与输出（gitignore，不提交）。

交接完毕。接手后按第 0 节跑基线，再按第 7 节从优先级最高的剩余项继续。
