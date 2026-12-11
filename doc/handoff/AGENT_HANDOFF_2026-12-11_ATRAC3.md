# ATRAC3 解码交接（2026-12-11）

ATRAC3 已接入完整门面的 WAV/AT3、未加密 OMA 和 RealMedia 路径。解码器位于 `restricted/audio_decode`，复用既有的 `tx_float`、VLC 和 ATRAC 公共代码。ATRAC3AL 实现 FFmpeg 的基础层路径，使用合成双声道单元验证帧内同步。工作区改动尚未提交。

## 对拍与复现

用 Docker `ffmpeg-903-ref:n9.0.3` 中的 `/opt/ff903/bin/ffmpeg` 生成交错 s16。镜像默认 PATH 上另有一个 9.0.2 构建。三个 FATE WAV 文件的头保留了裁剪前的长度，`scripts/emit_atrac3_vectors.mbtx` 的 `prepare` 会校正 RIFF 长度并裁去不完整数据块，`emit` 从短片段生成回归向量。

| 输入 | 对拍 s16 值 | 相差 1 LSB |
| --- | ---: | ---: |
| FATE WAV 66 / 105 / 132 kb/s | 1,134,592 | 340 |
| RealMedia `DearJohn.rm` | 16,465,920 | 16,106 |
| OMA `01-Untitled(1).oma` | 23,302,144 | 12,399 |

所有对拍值的差均在 1 LSB 内。真实样本来自 [FATE ATRAC3](https://fate-suite.ffmpeg.org/atrac3/)、[RealMedia ATRAC3](https://samples.ffmpeg.org/real/AC-atrc/) 和 [OMA 样本目录](https://samples.ffmpeg.org/oma/)。

`DearJohn.rm` 的若干独立声道在最后一个频谱码读取时需要越过逻辑终点。参考读取器允许有界前读，移植版为独立声道保留 8 位，并在物理缓冲区外读零。解码器先验证本包所有声道，再更新增益、矩阵和 QMF 历史。

全仓 wasm 和 wasm-gc 类型检查均无错误。wasm 上受限音频解码、容器解码、浮点变换与 CLI 共通过 86 项，wasm-gc 上 `libavformat` 通过 1,386 项。隔离构建的三份包清单分别匹配 12、17、11 个编译产物，受限浏览器包通过 3 项测试。移植署名检查通过 60 个文件。

## 后续

下一片是 ATRAC3+。上游入口为 `libavcodec/atrac3plusdec.c`，频谱重建与变换分别在 `atrac3plus.c` 和 `atrac3plusdsp.c`，码表在 `atrac3plus_data.h`。完整门面已有 OMA 的 `atrac3p` 解包，真实向量用 FATE 的 `at3p_sample1.oma` 与 `sonateno14op27-2-cut.aa3`。此轮对拍覆盖 ATRAC3，ATRAC3AL 基础层使用合成包验证。
