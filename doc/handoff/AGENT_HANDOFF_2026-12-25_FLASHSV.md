# Flash Screen Video v1/v2 解码移植交接（2026-12-25）

## 本次落地

- 新增受限视频解码器 `restricted/video_decode/flashsv`，从 FFmpeg 9.0.3 `libavcodec/flashsv.c` 移植 Flash Screen Video（FLV legacy codec id 3）与 Flash Screen Video v2（codec id 6）解码，输出 `bgr24`，沿用 LGPL-2.1-or-later。
  - v1：4 字节帧头、逐块独立 zlib 块流、支持小于声明块尺寸的边缘 partial 块与 `size=0` 跳过块。
  - v2：帧头附加字节（拒绝 `iframe` 与自定义调色板标志）、块级 `color_depth`（0 或 2）、`has_diff` 整块从上一 keyframe 复制后覆盖 `diff_start..diff_start+diff_height`、默认 128 色调色板与 15-bit hybrid 像素解码、`zlibprime_prev`（以 keyframe 块解码后的原始字节作为 32 KiB 历史窗口进行 raw DEFLATE 续流解码）；`zlibprime_curr` 按 FFmpeg 行为拒绝。
  - 跨帧保持上一帧像素缓冲、keyframe 全帧缓存和每个 keyframe 块原始负载，用于后续 inter 帧差分与 priming。
- 在 `restricted/image_decode/inflate.mbt` 增加 `inflate_deflate_raw_history(data, max_output, history)`，复用现有 inflate 内核，支持带预设历史窗口的 raw DEFLATE（供 `zlibprime_prev` 使用，现有 `inflate_zlib` 行为不变）。
- FLV 接入：
  - `patented/format_decode/flv_video.mbt` 的 `flv_video_head` 识别 legacy id `3` → `flashsv`、`6` → `flashsv2`，直接返回 `pkt_type=1, pos=body+1, keyframe=(flags&0x70)==0x10, has_cts=false`。
  - `libavformat/flv_av.mbt` 对自包含视频编码（FLV1 / FlashSV）在没有序列头时由首个编码包创建视频轨；保持原有 H.264/HEVC/AV1/VP9 路径不变。
  - `libavformat/playback.mbt` 新增 `VideoDec::Flashsv`、`VideoDecoder::open` 分支、`decode` 分支和 `playback_flashsv_frame`（`bgr24`, 8-bit）。
  - `libavformat/moon.pkg` 导入 `restricted/video_decode/flashsv`。
- 测试：
  - `restricted/video_decode/flashsv/flashsv_fixtures_wbtest.mbt`：2 个真实 FFmpeg 9.0.2 样本合计 8 帧（48x32 v1/v2 单块各 4 帧）+ 2 个 100x70 多块 partial 边缘样本合计 12 帧（v1/v2 各 6 帧），逐帧 raw `bgr24` MD5 与 FFmpeg 一致；覆盖 v2 hybrid、diff、`zlibprime_prev` 与多块边界。
  - `restricted/video_decode/flashsv/flashsv_wbtest.mbt`：4 项非法版本/短包/标志/差分无关键帧/尺寸变化错误路径。
  - `libavformat/flashsv_video_playback_wbtest.mbt`：2 项完整 `MediaFile::open` FLV 播放测试（v1/v2 各 4 帧 MD5）。
- 白名单与文档：
  - `restricted/source-files.txt` 新增 4 个 flashsv 文件；`restricted/decode-packages.txt` 新增 `restricted/video_decode/flashsv/flashsv.core`；`.github/workflows/moonbit.yml` decode extra 列表加入 `restricted/video_decode/flashsv`。`restricted/compiled-packages.txt` 不加入（受限 CLI 未导入该包，已用 `restricted/cmd/restricted` 构建核对）。
  - `scripts/check_port_notices.py` 增加 `flashsv_decode.mbt` 的 `libavcodec/flashsv.c` 版权与 `LGPL-2.1-or-later` 检查。
  - `README.md` 编解码表新增 FlashSV 行，FLV 视频轨说明更新；`doc/FORMAT_DISTRIBUTION.md` 新增许可/分发与受限目录条目。

## 验证记录

- `moon test restricted/video_decode/flashsv --target wasm` → **8/8**。
- `moon test libavformat --target wasm -f "*flashsv*"` → **2/2**。
- `moon test libavformat --target wasm -f "*flv*"` → **12/12**（回归既有 FLV 测试）。
- `moon check libavformat restricted/video_decode/flashsv restricted/image_decode --target wasm` → 0 errors。
- `python scripts/check_port_notices.py` → **Port notice check passed (183 files)**。
- `moon build --target wasm --release --target-dir _build/lead-flashsv restricted/cmd/restricted` → 成功，生成 core 与 `restricted/compiled-packages.txt` 一致（flashsv.core 不在其中）。
- 受限 decode 包集合构建（含 `restricted/video_decode/flashsv`）→ 成功，生成 core 与 `restricted/decode-packages.txt` 一致。
- `moon test restricted/image_decode --target wasm` → 0 tests（该包无测试），check 通过。

## 已知边界

- 只有解码，无 FlashSV 编码器；仅 FLV 视频轨接入完整树 `MediaFile::open`，未加入受限 CLI `decodeAviFrames`（AVI 不使用 FlashSV）。
- 拒绝 FFmpeg 同样不支持的 v2 `iframe`、自定义调色板与 `zlibprime_curr`。
- 帧尺寸在解码器生命周期内必须保持一致；单帧块解码错误时本实现返回错误，而 FFmpeg 部分错误仅记录日志后继续输出帧。
- 样本位于 `scratch/flashsv_cmp/`，未提交。