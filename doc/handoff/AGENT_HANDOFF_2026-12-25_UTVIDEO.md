# 交接：Ut Video 解码 + AVI/门面接入（2026-12-25）

本轮按 [AGENT_HANDOFF_2026-12-24_FFV1.md](AGENT_HANDOFF_2026-12-24_FFV1.md) 后续任务第 2 项，移植 FFmpeg 9.0.3 的 Ut Video 解码器（`libavcodec/utvideodec.c`、`utvideodsp.c`、`lossless_videodsp.c`，LGPL-2.1-or-later，Copyright (c) 2011 Konstantin Shishkov）到受限源码，并接入 AVI 解码与完整树 `MediaFile::open` 播放。上游仍为 `D:/project/FFmpeg` n9.0.3。**本片改动已提交到 `master`。**

## 已交付

| 包 / 文件 | 方向 | 覆盖 |
| --- | --- | --- |
| `restricted/video_decode/utvideo/{moon.pkg, utvideo_huffman.mbt, utvideo_predict.mbt, utvideo_decode.mbt}` | 仅解码 | 经典 8-bit（`ULY0`/`ULH0`/`ULY2`/`ULH2`/`ULY4`/`ULH4`/`ULRG`/`ULRA`）、Pro 10-bit（`UQY0`/`UQY2`/`UQRG`/`UQRA`）与打包 8-bit（`UMY2`/`UMH2`/`UMY4`/`UMH4`/`UMRG`/`UMRA`）。支持单符号 Huffman 填充（`build_huff`，码长上限 32 位、溢出/非法码长拒绝）、none/left/gradient/median 预测、逐行/隔行恢复（含 8-bit `yuv420p` 的 cmask 处理 `~0`/`~1`/`~3`）、`gbrp`/`gbrap` 及 10-bit `gbrp10le`/`gbrap10le` 的 RGB 平面去相关和梯/中值恢复。输出 `yuv420p`/`yuv422p`/`yuv444p`/`gbrp`/`gbrap` 与 10-bit `yuv420p10le`/`yuv422p10le`/`gbrp10le`/`gbrap10le`；`yuv` 每样本 8-bit 或 16-bit LE。构造器 `UtVideoDecoder::new(width, height, codec_tag?, extradata?)` 不抛异常，初始化失败记 `error_count=1`；未显式传 FourCC 时按 extradata（8 字节→Pro，≥16 且 `extra[8]==2`→打包，≥16 其他→经典）推断；显式未知 tag 报错。 |
| `restricted/video_decode/utvideo/{utvideo_wbtest.mbt, utvideo_fixtures_wbtest.mbt, utvideo_synth_wbtest.mbt}` | 测试 | 7 个基础/错误路径测试（5 份 FFmpeg N-78313 编码真实样本 + 非法构造 + 损坏包 `error_count`）、8 个合成样本（ULY0 gradient 逐行/隔行/3-slice、ULY0 median 隔行、ULRG gradient、UQY0 Pro、UQRG Pro、UMY2 pack）共 15 项。 |
| `restricted/media/avi_video.mbt` + `avi_utvideo_wbtest.mbt` | AVI 解码接入 | 映射 18 个 Ut Video FourCC → `"utvideo"`；`AviStreamInfo`/`AviVideoTrack` 新增 `codec_tag`/`extradata` 并传递 `strf` 压缩字段后的 extradata；`avi_decode_frames` 新增 `"utvideo"` 分支，校验初始化、帧尺寸一致与 `error_count`；输出 `pixel_format` 取自解码器（yuv/gbr 8-bit 及 10-bit）。测试：FFmpeg 编码 32x24 3 帧 `ULY0` left AVI 逐帧 MD5 与 FFmpeg rawvideo 解码一致；合成 ULY0 gradient 与隔行 median AVI 解码一致；改坏 fourcc、改坏 frame_info_size、截断和 junk 输入均走错误路径。 |
| `libavformat/avi_demux.mbt` + `libavformat/playback.mbt` + `utvideo_video_playback_wbtest.mbt` | 完整树播放门面 | `avi_video_codec_name` 将 18 个 Ut Video FourCC 映射为 `"utvideo"`；`VideoDec` 新增 `Utvideo(@utvideo.UtVideoDecoder)`；`VideoDecoder::open` 新增 `"utvideo"`（使用 `info.extradata`，初始化失败抛 `DecodeError`）；`decode` 新增分支和 `playback_utvideo_frame` 包装（`RawVideoFrame` 带 pix_fmt/bit_depth/色度位移/`has_chroma`/data）。门面测试用 FFmpeg 编码的 `ULY0` AVI 经 `MediaFile::open` → `VideoDecoder::open` → `decode` 解码，逐帧 MD5 与 FFmpeg rawvideo 一致。 |
| `restricted/media/moon.pkg`、`libavformat/moon.pkg` | 依赖 | 分别新增 `@utvideo` import。CLI `avi-decode-frames` 与 browser `decodeAviFrames` 通过 `avi_decode_frames` 自动生效，无新增 CLI 命令/JS 方法/Wasm 导出。 |
| 白名单与 CI | 清单 | `restricted/source-files.txt` 新增 8 个文件（7 个包文件 + `restricted/media/avi_utvideo_wbtest.mbt`）；`restricted/compiled-packages.txt` 与 `restricted/decode-packages.txt` 新增 `restricted/video_decode/utvideo/utvideo.core`；`.github/workflows/moonbit.yml` 的 decode extra 列表加入 `restricted/video_decode/utvideo`；`scripts/check_port_notices.py` 为 3 个生产 `.mbt` 文件登记 `utvideodec.c`/`utvideodsp.c`/`lossless_videodsp.c`/Konstantin Shishkov 版权/LGPL-2.1-or-later 声明。 |
| 文档 | — | 根 `README.md`（编解码表新增 Ut Video 行、更新 AVI 视频轨行）、`restricted/browser/README.md`（AVI 解码章节）、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_FEATURE_CHECKLIST.md`、`doc/FORMAT_DISTRIBUTION.md`（格式依据与受限包表）。`restricted/browser/JS_API.md` 只索引详情链接、无格式清单，未改。 |

## 验证记录

- 新包：`moon fmt restricted/video_decode/utvideo` 后 `moon test --target wasm-gc --target-dir _build/utvideo-test restricted/video_decode/utvideo` → 15/15。
- `restricted/media`：`moon test --target wasm-gc --target-dir _build/lead-test restricted/media` → **693/693**（含新增 2 个 AVI Ut Video 测试）。期间发现合成 AVI 构造脚本 `build_avi` 的 RIFF size 少了 4 字节（旧 FFmpeg 宽容、受限 AVI 解析器严格），已在 `scratch/utvideo_cmp/make_synth.py` 修正并修补 8 个合成 AVI 的 RIFF size（仅头部 4 字节，负载未变），同步刷新嵌入媒体测试的 base64。
- 完整树：`moon check --target wasm-gc libavformat` 通过；`moon test --target wasm-gc --target-dir _build/lead-test libavformat -f "*utvideo*"` → 1/1。**未重跑完整 libavformat 套件**（FFV1 交接记录过 6 个存量失败）。
- 受限 CLI：`moon build --target wasm --release --target-dir _build/lead-cli restricted/cmd/restricted` → exit 0（86 warnings，0 errors）；构建产物 `.core` 文件 37 个，与 `restricted/compiled-packages.txt` 逐项一致。
- 解码包集合：按 CI 清单构建 `restricted/image_decode restricted/audio_decode restricted/wav_decode restricted/format_decode` 及全部 `restricted/video_decode/*`（含 `utvideo`）到 `_build/lead-decode` → exit 0（36 warnings，0 errors），`.core` 27 个与 `restricted/decode-packages.txt` 逐项一致。
- 受限 browser Wasm：`moon build --target wasm-gc --release --target-dir _build/lead-browser restricted/browser` → exit 0（96 warnings，0 errors）。
- CLI/JS 端到端（`scratch/utvideo_cmp/e2e/check_utvideo.mjs`，Node **v24.18.0**，`moonrun.exe` + 新构建 `restricted.wasm` / `browser.wasm`，**ALL_OK true**）：
  - `uly0_left.avi`（FFmpeg N-78313 编码，32x24，3 帧）：JS/CLI 每帧 MD5 均等于 FFmpeg rawvideo 解码值（`2ae23f68…`、`6d0f5980…`、`5f86ab6b…`），info 均为 `codec: "utvideo"`, `pixel_format: "yuv420p"`, `frame_count: 3`。
  - `synth_uly0_gradient.avi` / `synth_uly0_median_il.avi`（32x24）：`1232a637…` / `ad16ba55…`。
  - `synth_uqy0_pro.avi`（32x24，Pro 10-bit，`yuv420p10le`）：`a88a4e40…`。
  - `synth_umy2_pack.avi`（64x16，pack，`yuv422p`）：`f2757b03…`。
  - 以上 5 个 AVI 的 CLI 输出帧与 JS 输出帧逐字节（SHA-256）一致，CLI 摘要 JSON 与 JS `info` 一致。
  - 备注：默认 PATH 的 Node v22.23.2 加载 js-string Wasm 会因 `importedStringConstants` import 报错，本次改用 `C:\nvm4w\nodejs\node.exe`（v24.18.0），与仓库浏览器验证环境一致。
- `python scripts/check_port_notices.py` → 178 个文件通过（含 3 个新增 Ut Video 文件）；`scripts/_check_doc_links.py` 对 `scratch/` 内副本链接报错为存量/草稿，不涉及本次改动。
- 未运行项目自身 `moon fmt --check` 全包检查：`restricted/media`、`libavformat` 存量大量未格式化文件会被 formatter 重排，本次仅对新建 `restricted/video_decode/utvideo` 运行 `moon fmt` 并复查通过。

## 已知边界与后续任务

1. **打包（pack）模式未与真实打包样本对拍**：本机旧 FFmpeg N-78313（`D:\MediaToolkit\ffmpeg.exe`）不识别 `UMY2`/`UMRG` 等 pack tag，也未找到 FFmpeg 9.0.3 可运行二进制；pack 路径目前仅由按上游 `utvideodec.c` 独立移植的 Python 参考实现生成的 `synth_umy2_pack.avi`（64x16 yuv422p）验证，且解码按平面宽度线性处理字节流（非 64 对齐宽度 / 对齐 linesize 的真实封装样本需复核）。
2. **gradient / Pro 无真实 FFmpeg 对拍样本**：旧 FFmpeg 不支持 gradient 解码和 `UQY*`/`UQRG` Pro tag（`Not yet implemented` / `could not find codec parameters`）；这两类由独立 Python 参考实现及与旧 FFmpeg 一致的隔行 median 路径交叉验证。
3. **经典 8-bit 真实样本来自 FFmpeg N-78313**：`ULY0` left/median、`ULY2` median、`ULRG` median、`ULRA` none 共 5 份 3 帧 32x24 样本由本机旧 FFmpeg 编码，其 rawvideo 解码 MD5 与新解码器完全一致；FFmpeg 9.0.3 的解码器算法若在 classic 路径有变更，未另做样本对拍（当前按 n9.0.3 源码移植）。
4. **编码器未实现**；Ut Video 仅接入 AVI（完整树 AVI demux/播放；受限 `avi_decode_frames`），未接入 Matroska 等其他容器或独立 `utvideo-decode-frames` 命令。
5. **下一步建议**：按 FFV1 交接后续任务第 1 项继续 **MXF OP1a 受限写入**（DV/MJPEG/MPEG-2 流复制 + PCM）；有条件时用可运行的 FFmpeg 9.0.3 复核 pack / Pro / gradient 样本。

## 相关文件

- 解码包：`restricted/video_decode/utvideo/{moon.pkg, utvideo_huffman.mbt, utvideo_predict.mbt, utvideo_decode.mbt, utvideo_wbtest.mbt, utvideo_fixtures_wbtest.mbt, utvideo_synth_wbtest.mbt}`
- 受限 AVI 接入：`restricted/media/avi_video.mbt`、`restricted/media/avi_utvideo_wbtest.mbt`、`restricted/media/moon.pkg`
- 完整树接入：`libavformat/avi_demux.mbt`、`libavformat/playback.mbt`、`libavformat/utvideo_video_playback_wbtest.mbt`、`libavformat/moon.pkg`
- 清单/脚本：`restricted/source-files.txt`、`restricted/compiled-packages.txt`、`restricted/decode-packages.txt`、`scripts/check_port_notices.py`、`.github/workflows/moonbit.yml`
- 文档：`README.md`、`restricted/browser/README.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_FEATURE_CHECKLIST.md`、`doc/FORMAT_DISTRIBUTION.md`
- 辅助对拍（`scratch/utvideo_cmp/`，不提交）：`make_fixtures.py`、`make_synth.py`、`pyref.py`、`refresh_media_test.py`、`fix_lavf_test.py`、`e2e/check_utvideo.mjs`、`uly0_left.avi` 等夹具