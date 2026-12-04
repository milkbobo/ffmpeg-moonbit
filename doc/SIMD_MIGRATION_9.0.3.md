# FFmpeg 9.0.3 剩余 SIMD 迁移矩阵

对标基线：`D:\project\FFmpeg`（官方 `n9.0.3`）。

范围：只迁移 MoonBit 已有标量实现和调用方的模块；未移植编解码器、滤镜和平台专用指令不做孤立内核。

## 已有 SIMD

- `libavutil`：Adler-32、字符串扫描、Base64、MD5。
- `libavcodec`：AAC encoder、ALAC、AV1 DSP/MC、DCA、float DSP、G.722、H.264 IDCT/pred/qpel/chroma MC/weight/deblock、HEVC ITX/MC/pred/SAO/deblock、Simple-C IDCT、lossless audio/video、ME cmp、MLP、MPEG audio、Opus、PNG、PS、SBC、SBR、TAK、TTA、float TX、Vorbis、VP9 IPRED/ITX/LPF/MC、WMA Voice TX。
- `libavfilter`：volume/peak/mix、EBU R128 stereo block。
- `libswresample`：float→s16 packed、resample dot。
- `libswscale`：hscale、yuv2plane、yuv2rgb。

## 已移植模块的剩余差集

| 库/模块 | 上游 SIMD 入口 | MoonBit 标量入口 | 状态 |
|---|---|---|---|
| AAC PS | `libavcodec/x86/aacpsdsp_init.c` | `aac_ps_dsp.mbt` | 待迁移 |
| AC-3 DSP | `libavcodec/x86/ac3dsp_init.c` | `ac3.mbt`、`ac3_encode_frame*.mbt` | 待迁移 |
| FDCT | `libavcodec/x86/fdctdsp_init.c`、`fdct.c` | `dctref.mbt`、`av1_enc_fdct.mbt`、H.264/HEVC encoder DCT | 待迁移 |
| FLAC decode DSP | `libavcodec/x86/flacdsp_init.c` | `flac_decode.mbt` | 已完成：LPC33、wasted32/wasted33 接入 native/wasm，含标量对拍与独立 C 黄金向量 |
| FLAC encode DSP | `libavcodec/x86/flacencdsp_init.c` | `flac_encode.mbt` | 待迁移 |
| TTA encode DSP | `libavcodec/x86/ttaencdsp_init.c` | `tta_encode.mbt` | 已完成：`tta_filter_process_v128` 覆盖编解码主路径 |
| float DSP | `libavutil/x86/float_dsp_init.c` | `libavcodec/float_dsp_v128` 已覆盖常用向量运算；核对剩余窗口/点积/蝶形 | 部分已有 |
| fixed DSP | `libavutil/x86/fixed_dsp_init.c` | 无独立标量模块 | 不迁移 |
| AES | `libavutil/x86/aes_init.c` | `aes.mbt` | 依赖 AES-NI，MoonBit 无对应指令，保留标量 |
| imgutils/lls | `libavutil/x86/imgutils_init.c`、`lls_init.c` | 无对应标量模块 | 不迁移 |
| swresample rematrix | `libswresample/x86/rematrix_init.c` | 仅 mono→stereo 特例，无通用矩阵 | 暂不迁移 |
| swscale RGB/range | `libswscale/x86/rgb2rgb.c`、`range_convert.asm` | `swscale_scale.mbt`、`swscale_yuv2rgb.mbt` | 待核对 |
| libavfilter 其余滤镜 | `libavfilter/x86/*` | 仅 volume/EBU R128 等已移植 | 不迁移 |

## 验收要求

每个迁移内核必须：

1. 保留标量实现和其他目标回退；
2. 在 `native`/`wasm`（可用时含 `wasm-gc`）接入真实调用方；
3. 增加 SIMD 与标量逐值对拍；
4. 对关键内核增加 FFmpeg C/FATE 独立黄金向量；
5. 运行窄 `moon check` 与 `moon test`，再运行相关库回归。

## FLAC decode DSP 验证记录

- `moon check --target wasm libavcodec/lossless_dsp_v128`：通过。
- `moon check --target wasm libavcodec`：通过，0 errors（61 个既有 warning）。
- `moon test --target wasm libavcodec/lossless_dsp_v128`：12/12 通过。
- Docker/Linux 下 `moon test --target wasm libavcodec/flac_33bps_test.mbt`：1/1 通过。
- Docker/Linux 下 `moon test --target wasm libavcodec/flac_32bit_test.mbt`：1/1 通过。
- `flac_decode_wbtest.mbt` 已尝试 Docker/Linux：wasm debug/release 均触发 V8 `local count too large`；native debug/release 受 4 GB 容器内存限制，链接被终止或超时。该环境阻塞不影响上述已通过的专项回归。
