# MPEG-2 视频 I/P 帧编码器移植交接（2026-12-25）

## 本次落地

- 新增完整树编码包 `patented/mpeg12_encode`，从 FFmpeg 9.0.3 `libavcodec/mpeg12enc.c`、`libavcodec/mpeg12data.c` 与 `libavcodec/mpegvideo_enc.c` 的量化和码流语法移植 MPEG-2 视频编码器，沿用 LGPL-2.1-or-later。
  - 范围：8-bit yuv420p、逐行帧图像、MPEG-2 Main Profile 序列/图像扩展、默认帧内/非帧内量化矩阵、MPEG-1 帧内 AC VLC 表、线性量化器（`q = 2 * quantiser_scale_code`）、MPEG-2 escape（6 位 run + 12 位有符号 level）。
  - I 帧独立可随机访问；P 帧参考上一幅重建帧，使用零运动矢量、跳宏块（middle-of-slice 全零残差）、motion-only 零矢量宏块（首/尾宏块）与基于 SAD 的帧内宏块刷新；编码器用共享 `ff_simple_idct_*_int16_8bit` 与解码一致的 dequant/mismatch 规则维护参考帧。
  - 序列头按宏块数量选择 Main Level 或 High Level；GOP 头 closed_gop=1，时码为零；输出裸 `.m2v` 基本流，可选尾部 `0x000001B7`。
  - 未移植：B 帧、运动估计（非零运动矢量）、隔行编码、4:2:2/4:4:4、自定义量化矩阵、progressive/adaptive 码控。编码采用双精度 8x8 前向 DCT 和标量量化，无码率控制（固定 `quantiser_scale_code`）。
- 新增完整树 CLI `cmd/encode-mpeg2`：
  - `encode-mpeg2 input.yuv --width W --height H --output out.m2v [--q 1..=31] [--fps-code 1..=8] [--aspect 1..=14] [--gop 1..=1024]`。
  - 输入为每帧 `Y(W*H) + U/V(ceil(W/2)*ceil(H/2))` 的 8-bit yuv420p；默认 q=4（25 fps，1:1 像素），`--gop 1` 默认全 I 帧，`--gop N` 每 N 帧插入 I 帧、其间为零运动 P 帧。
  - 支持非 16 倍数的宽高（边缘像素复制填充到宏块边界），输出为纯 MoonBit 编码的 MPEG-2 基本流。
- 测试（`patented/mpeg12_encode/mpeg2_encode_wbtest.mbt`，5/5 wasm 与 wasm-gc）：
  - 48x32 3 帧全 I 帧 q=4：编码流 MD5 与 FFmpeg 9.0.2 解码帧 MD5 均为 golden，本仓库 `Mpeg12Decoder` 解码 3 帧、0 错误，帧 MD5 与 FFmpeg 完全一致，合并原始帧 MD5 一致。
  - 40x24 2 帧全 I 帧 q=6（非 16 倍数边缘）：编码流 MD5、FFmpeg 解码帧 MD5 与仓库解码器逐帧 MD5 一致。
  - 参数范围与头检查：序列头/扩展/GOP 起始码、setter 边界（q=1、aspect=2、fps_code=5）。
  - 48x32 4 帧 q=4（I + 3 P，含跳宏块、零矢量运动宏块、残差与场景切换帧内刷新）：编码流 MD5 `a338e081a2eadc7b5bb78ca2ce82af27`，FFmpeg 9.0.2 与仓库解码器逐帧 MD5 完全一致，`pict_type = [1,2,2,2]`，0 错误。
  - 40x24 3 帧 q=6（I + 2 P，边缘 partial 宏块）：编码流 MD5 `c7c0fa3cd591a5b6cd6157cbdabc62ef`，逐帧 MD5 与 FFmpeg 一致，0 错误。
- 文档与检查：
  - `README.md` 更新 MPEG-1/2 行，注明新增 MPEG-2 8-bit 4:2:0 逐行 I/P 编码与 CLI。
  - `doc/FORMAT_DISTRIBUTION.md` 更新许可表 MPEG-2 行、已知缺口段落、完整树目录表新增 `patented/mpeg12_encode/`、CLI 归类表加入 `encode-mpeg2`。
  - `doc/NPM_CLI_INTEGRATION_AUDIT.md` 工具列表加入 `cmd/encode-mpeg2`。
  - `scripts/check_port_notices.py` 增加 `patented/mpeg12_encode/mpeg2_encode.mbt` 与 `mpeg12_encode_tables.mbt` 的 LGPL 版权检查（185 files 通过）。

## 已知边界

- 仅 I/P 帧，P 帧运动矢量为零（无运动估计）；无 B 帧。码率不可控，固定量化步长。
- 不支持隔行、4:2:2/4:4:4、自定义量化矩阵，未接入统一 `encode-video` 门面（目前通过 `cmd/encode-mpeg2` 与编码包 API 使用）。
- 解码验证使用 FFmpeg 9.0.2：全 I 帧 q=4、48x32 样本 PSNR 平均约 36.7 dB；I/P 流无解码错误或 corrupt 帧警告。
