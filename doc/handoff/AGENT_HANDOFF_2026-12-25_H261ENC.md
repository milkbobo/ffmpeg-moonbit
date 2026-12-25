# H.261 帧内编码器交接（2026-12-25）

本轮在 `restricted/video_encode/h261/` 新增 H.261 QCIF/CIF 8-bit 4:2:0 帧内 I 编码器，并接入受限媒体门面与 CLI。

## 实现范围

- `H261Encoder::new(width, height)` 仅接受 QCIF 176x144 与 CIF 352x288。
- `H261Encoder::set_quantiser_scale(qscale)` 接受 1..=31，默认 4。
- `H261Encoder::encode_frame(y, u, v)` 校验 yuv420p 平面尺寸，输出一帧完整 H.261 码流；`temporal_reference` 每帧自增并按 32 取模。
- 码流写出 picture header（PSC、TR、PTYPE、PEI=0）、3 个（QCIF）或 12 个（CIF）GOB 头（GBSC、GN、GQUANT、GEI=0），每个 GOB 固定 33 个 intra 宏块。
- 宏块使用 MBA=1、MTYPE=intra no-quant（`0001`），随后按 Y00/Y01/Y10/Y11/Cb/Cr 顺序写 6 个块：8-bit intra DC、run-level AC VLC、EOB（`10`）。
- AC 量化后若 `run > 26`、`|level| > 15` 或查不到表项，走 escape：`000001` + 6-bit run + 8-bit signed level；DC 0/128 的特殊编码按解码器规则处理（0 钳到 1，128 写 `0xFF`）。
- 仅实现 I 帧；不含 P/B 帧、运动估计/补偿、环路滤波控制、非 4:2:0 采样、CIF 以外分辨率与自定义量化矩阵。

## 门面与 CLI

- `restricted/media` 新增 `h261_encode_frames(width, height, qscale, data) -> (Json, Bytes) raise`，输入为连续的 8-bit yuv420p 帧，输出拼接的裸 H.261 码流及摘要 JSON。
- 受限 CLI 新增：

```sh
moon run restricted/cmd/restricted --target wasm -- \
  h261-encode INPUT.yuv WIDTH HEIGHT OUTPUT.h261 [QSCALE]
```

默认 `QSCALE=4`；成功时打印类似：

```json
{"format":"h261","width":176,"height":144,"pixel_format":"yuv420p","picture_type":"I","frame_count":2,"qscale":4}
```

## 交叉验证（FFmpeg 9.0.2）

FFmpeg 解码命令：`ffmpeg -f h261 -i out.h261 -pix_fmt yuv420p -f rawvideo out.yuv`，均为 exit 0、无警告，且 FFmpeg 解码像素与本仓库 `H261Decoder` 输出逐字节一致。

- QCIF 176x144，q=4，2 帧（测试生成器 f=0,1）：
  - 码流 MD5：`c5ea8fc5d939aa0106c892792d9d89f1`
  - 帧 MD5：`522cda28503b26e2852c6559d78d8ea0`、`6ea5452851be31d8a536f92dbf3d1b5b`
  - 全平面 MSE 8.027，PSNR 约 39.09 dB。
- CIF 352x288，q=6，1 帧（f=2）：
  - 码流 MD5：`d51afd0d397bed4362a7ee0b1856d5e3`
  - 帧 MD5：`f62ae55b4a29ceda639255b4e6d0cb88`
  - 全平面 MSE 19.667，PSNR 约 35.19 dB。
- 高对比噪声 QCIF，q=1，1 帧（覆盖 escape 路径）：
  - 码流 MD5：`63af7a152fc36e154fd2d675b23aa1e8`
  - 帧 MD5：`040165a103b879cf89814b184164d258`
  - 全平面 MSE 53.917，PSNR 约 30.81 dB。

## 测试与检查

- `moon test restricted/video_encode/h261 --target wasm`：6/6 通过。
- `moon test restricted/video_encode/h261 --target wasm-gc`：6/6 通过。
- `moon check restricted/media restricted/cli --target wasm`：0 错误（存量警告不属本轮）。
- `moon test restricted/media --target wasm -F "*H.261*"`：1/1 通过。
- `python scripts/check_port_notices.py`：新增 `h261_encode.mbt` 与 `h261_encode_tables.mbt` 的 LGPL/版权检查项。

## 改动文件

- `restricted/video_encode/h261/moon.pkg`
- `restricted/video_encode/h261/h261_encode.mbt`
- `restricted/video_encode/h261/h261_encode_tables.mbt`
- `restricted/video_encode/h261/h261_encode_wbtest.mbt`
- `restricted/media/moon.pkg`、`restricted/media/video_codecs.mbt`、`restricted/media/video_codecs_wbtest.mbt`
- `restricted/cli/cli.mbt`、`restricted/cli/moon.pkg`
- `restricted/README.md`、`restricted/source-files.txt`、`restricted/compiled-packages.txt`、`restricted/encode-packages.txt`
- `README.md`、`doc/FORMAT_DISTRIBUTION.md`、`scripts/check_port_notices.py`