# 交接：Apple ProRes 标准解码 + MOV 播放门面接入（2026-12-25）

本轮继续推进常用音视频工具移植，新增 FFmpeg 9.0.3 的 Apple ProRes 标准码流解码器（`libavcodec/proresdec.c`、`proresdec.h`、`proresdsp.c`、`proresdsp.h`、`proresdata.c`、`proresdata.h`、`simple_idct_template.c`，LGPL-2.1-or-later，Copyright (c) 2010-2011 Maxim Poliakovski、Elvis Presley、Michael Niedermayer）到 `patented/prores_decode/`，并接入完整树 MOV 播放。上游为 `D:/project/FFmpeg` n9.0.3。Apple 对 ProRes / ProRes RAW 有授权与认证计划并提示未授权实现风险，因此本实现保守放在 `patented/`，**不进入受限源码快照、受限 CLI/JS 白名单或 npm 包**。不包含 ProRes RAW、编码器和 SIMD 优化。

## 已交付

| 包 / 文件 | 方向 | 覆盖 |
| --- | --- | --- |
| `patented/prores_decode/{moon.pkg, prores_decode.mbt, prores_idct.mbt}` | 仅解码 | `ProresDecoder::new(bit_depth~=10)`（`decode` 时拒绝非 10/12 位深），`decode(packet)` 返回 `Array[ProresFrame]`；解析 `icpf` 帧头、宏块头、切片/DHT 表、DC/AC 熵解码、量化、10/12-bit IDCT、4:2:2/4:4:4 色度定位、逐行/隔行（`tff`/`bff` 按行步进 2 裁剪）、alpha 解包（8/16-bit，含模板/直流 alpha），输出 `yuv422p10le`/`yuv444p10le`/`yuva422p10le`/`yuva444p10le` 及 `*p12le`。`copy` 块与跳过块处理、隔行 `avail_y` 裁剪修复、422 宏块步进 8 与 444 步进 16 的修复均在代码中。`ProresFrame` 提供 width/height/pix_fmt/bit_depth/log2_chroma_w(444=0,422=1)/log2_chroma_h(0)/has_chroma/data。 |
| `patented/prores_decode/{prores_samples_wbtest.mbt, prores_wbtest.mbt}` | 测试 | 18 个真实样本 fixture MD5 测试 + 1 个元数据/错误路径测试，共 **19 项**。10-bit：`proxy`/`lt`/`standard`/`hq`（`yuv422p10le`）、`p4444a16`/`p4444a8`/渐变 alpha `alpha16`/`alpha8`（`yuva444p10le`）、隔行 `il_tff`/`il_bff`（`yuv422p10le`）、隔行 4444 渐变 alpha `il4444a16`/`il4444a8`（`yuva444p10le`）；12-bit：`alpha16_12`/`alpha8_12`/`p4444a16_12`/`p4444a8_12` 及隔行 4444 alpha `il4444a16`/`il4444a8`（`yuva444p12le`）。10-bit 期望值来自旧 FFmpeg N-78313 `rawvideo` MD5；12-bit 期望值来自 FFmpeg 9.0.2（`pip` 安装 `imageio-ffmpeg 0.8.2` 自带二进制）按 `yuva444p12le` 解码的 raw MD5。错误路径验证非法 bit_depth、短包头、坏 `icpf` magic、alpha_info 越界拒绝。 |
| `libavformat/playback.mbt` + `restricted/format_shared/codec_tags.mbt` + `libavformat/moon.pkg` + `libavformat/prores_video_playback_wbtest.mbt` | MOV 播放门面（仅完整树） | `mov_codec_name` 与 `playback_mov_video_codec` 将 `apco`/`apcs`/`apcn`/`apch`/`ap4h`/`ap4x` 映射为 `"prores"`，不映射 `aprn`/`apkg`（ProRes RAW）；MOV 视频流按 `raw == "ap4h" \| "ap4x"` 设置 `bits_per_coded_sample=12`，其余 ProRes 为 10，非视频/非 ProRes 保持原逻辑；`VideoDec` 新增 `Prores(@prores.ProresDecoder)`，`VideoDecoder::open` 按 `info.bits_per_coded_sample == 12` 选位深，`decode` 新增分支并包装 `RawVideoFrame`。门面测试 3 项：真实 `proxy.mov` 422 10-bit、`alpha16.mov` 4444 alpha 12-bit、`il_tff.mov` 隔行 422 10-bit，经 `MediaFile::open → VideoDecoder::open → decode` 断言 codec_id/bits/pix_fmt/宽高/位深与逐帧 MD5。 |
| 文档与许可检查 | — | `README.md` 编解码表新增 Apple ProRes 行（标明 `patented/prores_decode`、不进受限快照、无 RAW/编码器）；`doc/FORMAT_DISTRIBUTION.md` 第 3.1 节活跃许可表新增 Apple ProRes 行（附 Apple 授权产品页与 ProRes White Paper 链接），第 5.3 节 `patented/` 映射表新增 `patented/prores_decode/` 行；`scripts/check_port_notices.py` 为 `prores_decode.mbt` 与 `prores_idct.mbt` 登记 FFmpeg 来源、版权与 LGPL-2.1-or-later 声明。 |

## 验证记录

- `moon test patented/prores_decode --target wasm` → **19/19 通过**（删除临时 debug 测试后实测）。
- `moon check libavformat --target wasm` → 0 errors（既有 warnings 保留）。
- `moon test libavformat --target wasm -f "*prores video*"` → **3/3 通过**。
- `python scripts/check_port_notices.py` → **Port notice check passed (182 files)**。
- 12-bit 对拍：`scratch/prores_cmp/` 的 4444 样本用旧 FFmpeg 编码为 `ap4h`，FFmpeg 9.0.2 将 `ap4h` 按 12-bit 精度解码；我们的 `ProresDecoder(bit_depth=12)` 逐帧 raw MD5 与其一致。隔行 4444 样本由 FFmpeg 9.0.2 从 `yuva444p10le` 裸帧加 `setfield=tff` + `-flags +ildct+ilme` 编码，10-bit 期望取自旧 FFmpeg，12-bit 期望取自 FFmpeg 9.0.2。
- 声明：本轮未跑完整 `libavformat` 测试套件（该套件在 HuffYUV 交接记录中已有 6 个存量失败）；只跑新增过滤测试与相关包测试。

## 已知边界与后续任务

1. **12-bit 源样本局限**：FFmpeg 的 `prores_ks` 编码器无法生成真正 12-bit 编码的 ProRes 码流；当前 12-bit 测试是用 FFmpeg 9 将 `ap4h` 样本按 `yuva444p12le` 解码得到的 12-bit 参考值来对拍。若后续拿到 Apple 12-bit 编码器生成的真实样本，应加入 fixture。
2. **不包含 ProRes RAW**：仅支持标准 ProRes；`aprn`/`apkg` 未映射。
3. **无编码器、无 SIMD**：只移植解码路径；`copy` 块与逐块处理以正确性优先，性能仍有优化空间。
4. **仅接入完整树 MOV 播放**：未接入受限 `restricted/media`（会破坏受限快照隔离）、MXF、Matroska 等其他容器；其他容器即使识别 ProRes 也默认按 10-bit 构造解码器。
5. **受限快照未改**：未修改 `restricted/source-files.txt`、`compiled-packages.txt`、`decode-packages.txt` 或受限 CI 白名单，符合 `patented/` 不进入受限版的现有策略。
6. **下一步建议**：继续按常用工具清单补齐其他标准音视频编解码器，并保持真实样本、raw MD5 对拍和许可声明同步更新。

## 相关文件

- 解码包（`patented/`，仅完整树）：`patented/prores_decode/{moon.pkg, prores_decode.mbt, prores_idct.mbt, prores_samples_wbtest.mbt, prores_wbtest.mbt}`
- 完整树接入：`libavformat/playback.mbt`、`libavformat/moon.pkg`、`libavformat/prores_video_playback_wbtest.mbt`、`restricted/format_shared/codec_tags.mbt`
- 文档/脚本：`README.md`、`doc/FORMAT_DISTRIBUTION.md`、`scripts/check_port_notices.py`
- 辅助对拍（`scratch/prores_cmp/`、`scratch/pydeps/`，不提交）：样本 `.mov`/`.dat`/`.raw` 与 FFmpeg 9.0.2 二进制