# 交接：HuffYUV / FFVH 解码 + AVI/门面接入（2026-12-25）

本轮继续推进常用音视频工具移植，新增 FFmpeg 9.0.3 的 HuffYUV/FFVH 解码器（`libavcodec/huffyuvdec.c`、`libavcodec/huffyuv.c`、`libavcodec/huffyuvdsp.c`、`libavcodec/lossless_videodsp.c`，LGPL-2.1-or-later，Copyright (c) 2002-2014 Michael Niedermayer）到受限源码，并接入 AVI 解码与完整树 `MediaFile::open` 播放。上游为 `D:/project/FFmpeg` n9.0.3；旧版 FFmpeg N-78313（`D:/MediaToolkit/ffmpeg.exe`）用于生成真实/经典样本及 rawvideo 解码 MD5 对拍。**本片改动已提交到 `master`。**

## 已交付

| 包 / 文件 | 方向 | 覆盖 |
| --- | --- | --- |
| `restricted/video_decode/huffyuv/{moon.pkg, huffyuv_huffman.mbt, huffyuv_decode.mbt}` | 仅解码 | `HFYU`（HuffYUV）与 `FFVH`（FFmpeg HuffYUV）解码：版本判定（无 extradata→v0；extradata 且位深非法→v1；`extra[3]==0`→v2；否则 v3）。经典表生成、RLE 读表（拒绝零 repeat/越界）、规范 Huffman 与 VLC 解码树、`hy_read_tables`/`hy_classic_tables`、`hy_fmt_from_extradata_key`；支持经典 12/16/24/32 bpp（输出 `bgr0`/`bgra`）以及 v2/v3 的 8–16 bit 平面格式（`gray`/`gray16le`、`gbrp`/`gbrp{9,10,12,14,16}le`、`gbrap`、`yuv420p`/`yuv422p`/`yuv444p`/`yuv411p`/`yuv440p`/`yuv410p` 及 9/10/12/14/16-bit `*le` 变体、`yuva420p`/`yuva422p`/`yuva444p` 及高位深变体）。实现 LEFT/PLANE/MEDIAN 预测、逐行/隔行恢复、context（`CY`/`CY2`/`CR`/`CBCR`/`CRCB`）动态表、16-bit 样本小端输出。构造器 `HuffyuvDecoder::new(width, height, bits_per_coded_sample?, extradata?)` 不抛异常，初始化失败记 `error_count`；提供 `error_count()/pix_fmt()/bit_depth()/decode(packet)`。不处理 `HYMT`（上游属 `AV_CODEC_ID_HYMT`）；不映射 n9.0.3 已移除的 YA8 v3 情况。 |
| `restricted/video_decode/huffyuv/{huffyuv_samples_wbtest.mbt, huffyuv_wbtest.mbt}` | 测试 | 46 个 fixture MD5 校验（7 个基础真实样本、30+ 个多像素格式/位深/隔行额外真实样本、6 个 Python 经典编码器 `scratch/huffyuv_cmp/classic_enc.py` 生成的 classic v0/v1 样本；期望 MD5 均来自 FFmpeg rawvideo 解码并经 `D:\MediaToolkit\ffmpeg.exe` 验证）与 3 个非法配置/截断/畸形 RLE 校验，共 49 项。 |
| `restricted/media/avi_video.mbt` + `restricted/media/avi_huffyuv_wbtest.mbt` | AVI 解码接入 | `avi_video_codec` 在 `comp == 1 || comp == 2` 前将 `HFYU`/`FFVH` 映射为 `"huffyuv"`；`avi_find_video_track` 白名单加入 `"huffyuv"`；`avi_decode_frames` 新增分支，传入 `track.width`/`track.height`/`bits_per_coded_sample=track.bpp`/`extradata=track.extradata`，校验初始化、逐帧尺寸与 `error_count`，首帧 `pix_fmt` 作为输出 `pixel_format`。CLI `avi-decode-frames` 与 browser `decodeAviFrames` 自动生效，无新增 CLI 命令/JS 方法/Wasm 导出。测试 3 项：真实 `yuv422_left.avi`（HFYU，32x24，`yuv422p`，bpp=16，3 帧，帧长 1536，MD5 `3fd12acf62fe22533425556fc4e3ef60`×3，并覆改坏 FourCC/截断/垃圾输入拒绝）、真实 `ffvh_420_plane.avi`（FFVH，32x24，`yuv420p`，bpp=12，3 帧，帧长 1152，MD5 `71c95d5e65349672e866f74866ae4296`×3）、经典 v0 `classic_plane.avi`（HFYU bpp=19 extra=0）与 v1 `classic_plane_v1.avi`（HFYU bpp=19 extra=4），均 32x24 `yuv422p` 3 帧，MD5 `c2612cceeb8966a42756da07c61fbb1f`/`e910c2cdce3e03b752b24a0c28c45818`/`ed8207d6985d3fc777109ca85b8353a8`。 |
| `libavformat/avi_demux.mbt` + `libavformat/playback.mbt` + `restricted/media/moon.pkg` + `libavformat/moon.pkg` + `libavformat/huffyuv_video_playback_wbtest.mbt` | 完整树播放门面 | 两处 `moon.pkg` 新增 `@huffyuv`；`avi_video_codec_name` 将 `HFYU`/`FFVH` 映射为 `"huffyuv"`；`VideoDec` 新增 `Huffyuv(@huffyuv.HuffyuvDecoder)`；`VideoDecoder::open` 使用 `info.extradata` 与 `info.bits_per_coded_sample` 构造，`error_count()>0` 抛 `DecodeError("huffyuv: invalid extradata or dimensions")`；`decode` 新增 `Huffyuv(dec)` 分支与 `playback_huffyuv_frame` 包装（`RawVideoFrame` 带 width/height/pix_fmt/bit_depth/log2_chroma_w/log2_chroma_h/has_chroma/data）。门面测试 2 项：真实 HFYU `yuv422_left`（断言 `bits_per_coded_sample == 16`）与经典 v1 `classic_plane_v1`（断言 `bits_per_coded_sample == 19`），经 `MediaFile::open` → `VideoDecoder::open` → `decode` 逐帧 MD5 与 FFmpeg rawvideo 一致。 |
| 白名单与 CI | 清单 | `restricted/source-files.txt` 新增 6 个 restricted 文件（HuffYUV 包 5 个 + `restricted/media/avi_huffyuv_wbtest.mbt`；全文与 `git ls-files -- restricted` 排序结果一致，共 762 行）；`restricted/compiled-packages.txt` 与 `restricted/decode-packages.txt` 在 `h263/h263.core` 与 `legacy/legacy.core` 间加入 `restricted/video_decode/huffyuv/huffyuv.core`；`.github/workflows/moonbit.yml` decode extra 列表加入 `restricted/video_decode/huffyuv`；`scripts/check_port_notices.py` 为 `huffyuv_decode.mbt`/`huffyuv_huffman.mbt` 登记 4 个源文件、版权与 `LGPL-2.1-or-later` 声明。 |
| 文档 | — | 根 `README.md`（编解码表新增 HuffYUV/FFVH 行、AVI 视频轨行补充 `HuffYUV（HFYU/FFVH）`）、`restricted/browser/README.md`（AVI video decoding 章节）、`doc/FORMAT_DISTRIBUTION.md`（格式依据行与受限包表行）、`doc/NPM_CLI_GAP_REVIEW.md`（新增段落与 npm 内容行）、`doc/NPM_FEATURE_CHECKLIST.md`（末尾新增本轮条目）。`restricted/browser/JS_API.md` 只索引详情链接、无格式清单，未改。 |

## 验证记录

- 新包：`moon fmt restricted/video_decode/huffyuv` 后 `moon test --target wasm-gc --target-dir _build/huffyuv-test restricted/video_decode/huffyuv` → **49/49**。
- `restricted/media` 新增测试：`moon test --target wasm-gc --target-dir _build/huffyuv-media-test restricted/media -f "*HFYU*"` → **2/2**；同命令 `-f "*FFVH*"` → **1/1**。未重跑完整 `restricted/media` 套件。
- `libavformat` 新增测试：`moon test --target wasm-gc --target-dir _build/huffyuv-lead-test libavformat -f "*huffyuv video*"` → **2/2**。未重跑完整 `libavformat` 套件（FFV1 交接记录过 6 个存量失败）。
- 受限 CLI：`moon build --target wasm --release --target-dir _build/lead-cli restricted/cmd/restricted` → exit 0；产物 `.core` 38 个，与 `restricted/compiled-packages.txt` 逐项一致。
- 解码包集合：`moon build --target wasm --release --target-dir _build/lead-decode restricted/image_decode restricted/audio_decode restricted/wav_decode restricted/format_decode restricted/video_decode/{dv,ffv1,h261,h263,legacy,mpeg4,theora,utvideo,huffyuv,wmv,realvideo}` → exit 0；产物 `.core` 28 个，与 `restricted/decode-packages.txt` 逐项一致。
- 受限 browser Wasm：`moon build --target wasm-gc --release --target-dir _build/lead-browser restricted/browser` → exit 0。
- CLI/JS 端到端（`scratch/huffyuv_cmp/e2e/check_huffyuv.mjs`，Node **v24.18.0**，`moonrun.exe` + 新构建 `restricted.wasm` / `browser.wasm`，**ALL_OK true**）：
  - `yuv422_left.avi`（HFYU，32x24，`yuv422p`，3 帧）：JS/CLI 的 `info` 均为 `format: "avi"`, `codec: "huffyuv"`, `pixel_format: "yuv422p"`, `frame_count: 3`；每帧 MD5 均等于 FFmpeg rawvideo 解码值 `3fd12acf62fe22533425556fc4e3ef60`。
  - `ffvh_420_plane.avi`（FFVH，32x24，`yuv420p`，3 帧）：每帧 MD5 `71c95d5e65349672e866f74866ae4296`×3。
  - `more/classic_plane.avi` / `more/classic_plane_v1.avi`（HFYU 经典 v0/v1，32x24，`yuv422p`，3 帧）：每帧 MD5 `c2612cceeb8966a42756da07c61fbb1f`、`e910c2cdce3e03b752b24a0c28c45818`、`ed8207d6985d3fc777109ca85b8353a8`。
  - 4 个 AVI 的 CLI 输出帧与 JS 输出帧逐字节（SHA-256）一致，CLI 摘要 JSON 与 JS `info` 一致。
  - 备注：默认 PATH 的 Node v22 加载 js-string Wasm 会因 `importedStringConstants` import 报错，需使用 `C:\nvm4w\nodejs\node.exe`（v24.18.0）。
- `python scripts/check_port_notices.py` → **Port notice check passed (180 files)**（上一轮 178，新增 2 个生产 `.mbt` 条目）。
- 格式化注意：**仅对新建 `restricted/video_decode/huffyuv` 运行 `moon fmt`**；不要对 `restricted/media`、`libavformat` 或单文件路径运行 `moon fmt`（本轮曾误触发全仓 formatter 重排，已用 `git checkout -- .` 恢复并重打 5 个核心文件改动，验证全部重跑通过）。

## 已知边界与后续任务

1. **`HYMT` 不支持**：HuffYUV MT 解码在上游属 `AV_CODEC_ID_HYMT`（另有实现文件），本轮只移植 `HFYU`/`FFVH`，AVI 白名单与门面也未接入 `HYMT`。
2. **不再映射 n9.0.3 已移除的 YA8 v3 情况**：旧 2016 FFmpeg N-78313 生成的 `ffvh_ya8_left.avi` 不纳入支持，也未成为 fixture。
3. **无 HuffYUV 编码器**：本轮只迁入解码路径；fixture 中 classic v0/v1 由 `scratch/huffyuv_cmp/classic_enc.py` 生成，其余真实样本由旧 FFmpeg N-78313 编码。
4. **仅接入 AVI**：覆盖受限 `avi_decode_frames`（CLI `avi-decode-frames` / browser `decodeAviFrames`）与完整树 `libavformat` AVI 播放；未接入 Matroska 等其他容器或独立 `huffyuv-decode-frames` 命令。
5. **未重跑完整测试套件**：`restricted/media` 与 `libavformat` 完整套件未跑（后者有既有 6 个存量失败）；本轮新增项、构建、白名单核对与 Node 端到端均已通过。
6. **既有遗留**：MXF OP1a MJPEG 继续搁置（缺规范依据/样本）；npm 正式版 `9.0.8` 尚未发布（源码已有后续改动）；`scripts/_check_doc_links.py` 因 `scratch/` 旧副本报错为存量问题。
7. **下一步建议**：继续按“常用音视频工具”盘点补齐下一解码器/格式（优先有真实 FFmpeg 样本可对拍的项），并同步白名单、许可声明、测试和文档。

## 相关文件

- 解码包：`restricted/video_decode/huffyuv/{moon.pkg, huffyuv_huffman.mbt, huffyuv_decode.mbt, huffyuv_samples_wbtest.mbt, huffyuv_wbtest.mbt}`
- 受限 AVI 接入：`restricted/media/avi_video.mbt`、`restricted/media/avi_huffyuv_wbtest.mbt`、`restricted/media/moon.pkg`
- 完整树接入：`libavformat/avi_demux.mbt`、`libavformat/playback.mbt`、`libavformat/huffyuv_video_playback_wbtest.mbt`、`libavformat/moon.pkg`
- 清单/脚本：`restricted/source-files.txt`、`restricted/compiled-packages.txt`、`restricted/decode-packages.txt`、`scripts/check_port_notices.py`、`.github/workflows/moonbit.yml`
- 文档：`README.md`、`restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_FEATURE_CHECKLIST.md`
- 辅助对拍（`scratch/huffyuv_cmp/`，不提交）：`make_fixtures.py`、`classic_enc.py`、`inspect.py`、`yuv422_left.avi`、`ffvh_420_plane.avi`、`more/classic_plane.avi`、`more/classic_plane_v1.avi`、`more/ref/`、`ref/`、`e2e/check_huffyuv.mjs`