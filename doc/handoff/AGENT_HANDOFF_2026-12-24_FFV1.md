# 交接：FFV1 无损视频解码 + 编码（2026-12-24）

本轮接着无专利视频解码迁移（2026-12-16 片），移植 FFV1（RFC 9043）解码器与编码器到 `restricted/`，并接入门面与 Matroska/Y4M 路由。上游仍为 `D:/project/FFmpeg` n9.0.3。**本片全部改动未提交。**

## npm 与 CLI 接线续作

- 编码入口为 CLI `ffv1-y4m-to-mkv INPUT.y4m OUTPUT.mkv [VERSION CODER GOP_SIZE]` 和 JavaScript `ffv1Y4mToMkv(input, options)`。默认使用 v3、coder 0、GOP 12。输出的 Matroska 轨道带有由 Y4M 帧率计算的 DefaultDuration。
- 解码入口为 CLI `ffv1-decode-frames INPUT.mkv OUTPUT_PREFIX` 和 JavaScript `decodeFfv1Frames(input)`。读取首个 `V_FFV1` 轨道，按原生像素格式输出帧及摘要。现有通用 Matroska 解码接口继续使用原有轨道选择规则。
- 修正 10–16 位 Y4M 色度和 alpha 平面的偏移单位。测试现在实际解码生成的 MKV，并与原始像素逐帧对照。
- 受限 CLI 和浏览器 Wasm 从白名单快照构建成功，CLI 的 36 个 `.core` 文件与编译清单一致。媒体、浏览器、FFV1 编码包共 699 项测试全部通过。CLI 与 Node.js 的 8 位、10 位输出逐字节一致，Chromium 通过 8 位三帧往返，FFmpeg 9.0.3 双向读写对拍通过 10 位三帧样本。
- 当前可从源码构建，尚未发布新 npm 版本。用法见 [npm README](../../restricted/browser/README.md#ffv1-lossless-video)。

## 已交付

| 包 | 方向 | 覆盖 | 测试 |
| --- | --- | --- | --- |
| `restricted/video_decode/ffv1` | 解码 | FFV1 版本 0/1/2/3/4：YUV（8–16-bit 4:4:4/4:4:0/4:2:2/4:2:0/4:1:1/4:1:0，含 alpha、gray、ya）与 RGB（0rgb32/bgra/gbrp9–16le/gbrap10–16le，16-bit 走 32-bit 行缓冲）；golomb/rice 与 range（默认表 + 自定义 ver2 状态表）；run-mode、中值预测、3/5 输入量化上下文、最多 1024 切片、`ff_slice_coord` 新旧坐标、逐切片 CRC（crcref 0x7a8c4079）、上一帧损伤区域复制。拒绝 bayer、float、32-bit、v4 remap | 白盒测试在编码包内（见下）；插桩参考解码器 3599 符号逐一相同 |
| `restricted/video_encode/ffv1` | 编码 | 版本 1/3（micro 4）：golomb/rice（默认）与默认表 range；bits>8 自动强制 range_custom（ver2_state 表）；`determine_slices` 自动切片（1–1024，可显式指定 h/v）、逐切片大小前缀 + IEEE CRC（`^crcref ? 0x8CD88196 : 0`）、GOP 关键帧、SAR 参数；2-pass、`sort_stt`/`find_best_state` 迁移优化、float/bayer/remap 未做 | `ffv1_roundtrip_wbtest.mbt` 11/11 |
| `restricted/media/ffv1_video.mbt` | 路由 | `ffv1_y4m_to_mkv(y4m, options)`：Y4M→FFV1→Matroska `V_FFV1`（v3 全局头进 CodecPrivate，v1 无 CodecPrivate） | `ffv1_video_wbtest.mbt` 2/2 |

## 与 FFmpeg 9.0.3 的一致性验证

编码器**逐字节**一致（`mine==ref`，输入由参考 rawvideo 解码像素回喂）：

| 用例 | 配置 | 结果 |
| --- | --- | --- |
| v1rice422 | `-level 1 -coder 0 -pix_fmt yuv422p` | 58/58 字节一致 |
| v1range422 | `-level 1 -coder range_def` | 51/51 一致 |
| v3bgra | `-level 3 -pix_fmt bgra`（纯色） | 128/128 一致 |
| v3_422p10 | `-level 3 -pix_fmt yuv422p10le` | 92/92 一致 |
| v3_gbrp16 | `-level 3 -pix_fmt gbrp16le` | 84/84 一致 |
| gray8 | `-level 1 -coder 0 -pix_fmt gray` | 39/39 一致 |
| 渐变 bgra | 40x30 渐变 + SAR 0/1 | 782/782 一致 |

解码器：插桩参考（改 `ffv1dec.c` 的 `get_vlc_symbol`/行首打印）对 FFmpeg 生成码包的 3599 个 vlc 符号（v/k/ret/位位置）与移植解码器**逐一相同**；参考解码器解我方 bgra 渐变包像素一致；FFmpeg/ffprobe 解我方 AVI 与 MKV 封装（AVI 头由 `scratch/ffv1_cmp/mkavi.py` 构造）流识别 ffv1、像素逐字节一致；Y4M→`ffv1_y4m_to_mkv`→FFmpeg 5 帧 yuv420p 逐像素一致。

## 接线

- `libavformat/playback.mbt`：`VideoDec::Ffv1(@ffv1.Ffv1Decoder)`；`VideoDecoder::open` 识别 `ffv1`（extradata 可选，v0/v1 无全局头）；输出 `Raw` 帧（pix_fmt/bit_depth/色度位移随帧携带）；AVI/MOV fourcc `FFV1`/`ffv1`→`ffv1`（Matroska `V_FFV1` 映射已在 `codec_tags`）。门面测试 `libavformat/ffv1_video_playback_wbtest.mbt`：`mkv_video_document` 造 V_FFV1 → `MediaFile::open` → 解码像素比对 ✓。
- `restricted/media/ffv1_video.mbt`：`ffv1_y4m_to_mkv`（options：version/ac/gop_size）。
- 白名单与 CI：`decode-packages.txt` +`video_decode/ffv1/ffv1.core`；`encode-packages.txt` +`video_encode/ffv1/ffv1.core`（编码方向首个视频包）；`source-files.txt` +11 个新文件（总数 721）；`.github/workflows/moonbit.yml` decode extra 加 `video_decode/ffv1`、encode 方向新增 `extra="restricted/video_encode/ffv1"`。`compiled-packages.txt` 不变（CLI/browser 未挂视频 API）。

## 验证汇总

- `moon test restricted/video_encode/ffv1 --target wasm-gc`：11/11。
- `moon test restricted/media --target wasm-gc`：680/680（含新增 2 个 ffv1 y4m→mkv 用例）。
- `moon test libavformat --target wasm-gc`：1593/1593 中的 1587，6 个失败为**存量**（vorbis_realdata ×3、ogg_tags、w64_samples、bluray_lpcm——已用 `git stash` 验证与本片改动无关）。
- `scripts/check_port_notices.py` 通过（175 文件）。
- `moon check` 两个新包 0 错误 0 新告警（各 8 warnings 均为存量共享包噪音）。

## 续作后的支持范围

- v4 支持整数、CRC 模式 2、RGGB Bayer、半精度灰度/灰度带 alpha 及 16/32 位平面 RGB 浮点。编码采用稀疏直方图，解码兼容 FFmpeg 的乘数分段重映射。
- 两遍范围编码根据首遍统计训练初始化概率。coder 2 同时优化状态转移表。CLI 提供 `--two-pass`，JavaScript 提供 `twoPass`，MoonBit 帧 API 提供 `pass1`、`pass_stats()` 和 `stats_in`。
- FFmpeg 9.0.3 双向像素对拍通过 grayf16le、yaf16le、gbrpf16le、gbrpf32le 和 Bayer RGGB。FFmpeg 也通过了 v4 两遍编码的 10 位 YUV 对拍。
- CLI 与 JavaScript 通过 Y4M 输入编码整数平面视频。原始 Bayer 和浮点画面通过 MoonBit 帧 API 编码。

## 后续任务

1. **MXF OP1a 受限写入**（DV/MJPEG/MPEG-2 流复制 + PCM）。
2. **Ut Video 解码**。

## 相关文件

- 解码：`restricted/video_decode/ffv1/{moon.pkg, ffv1_rac.mbt, ffv1_core.mbt, ffv1_decode.mbt, ffv1_frame.mbt}`
- 编码：`restricted/video_encode/ffv1/{moon.pkg, ffv1_encode.mbt, ffv1_slice.mbt, ffv1_quant_tables.mbt, ffv1_ver2_state.mbt, ffv1_roundtrip_wbtest.mbt}`
- 路由：`restricted/media/ffv1_video.mbt` + `ffv1_video_wbtest.mbt`
- 门面：`libavformat/playback.mbt`（`VideoDec::Ffv1`、open/decode 分支、fourcc）、`libavformat/ffv1_video_playback_wbtest.mbt`
- 对拍脚本：`scratch/ffv1_cmp/`（mkavi.py、pydec.py、inst3_run.sh、gen*.sh；插桩补丁 `ffv1dec_patched.c`/`ffv1enc_patched.c`）
