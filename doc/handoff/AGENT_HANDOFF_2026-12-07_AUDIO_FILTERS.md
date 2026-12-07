# 交接：常用音频滤镜与重采样

写于 2026-12-07。接手人从这里继续，不要重新侦察。施工记录在 `doc/PORTING_HISTORY.md` §769；

> 2026-12-07 续：§6 第一项「`aresample` 的 float32 累加路径」已完成，见 §770 与下文 §3 的更新。

## 1. 这一轮做了什么

尧哥从四个候选里选了「常用音频滤镜与重采样」。`decode-audio --af` 新增五个滤镜，可与原有的 `atrim`、`adelay`、`apad` 串联：

| 滤镜 | 内容 | 主要文件 |
| --- | --- | --- |
| `volume` | 倍数或 `dB`，float32 域一次乘法 | `libavfilter/audio_filters.mbt` 的 `audio_volume` |
| `aformat=channel_layouts=` | swresample 重混音，整数与浮点两套 | `libavfilter/audio_remap.mbt` |
| `atempo` | WSOLA 变速不变调，0.5 到 100 | `libavfilter/audio_tempo.mbt` |
| `asetrate` | 改写采样率（变调） | `cmd/decode-audio/audio_sample_edits.mbt` |
| `aresample` | 链内重采样，复用既有的 `resample_to` | 同上，`libavformat/playback_resample.mbt` 新增 `with_pcm_layout`、`channel_mask` |

链路在 `decode_audio_apply_edits` 里跟踪采样格式域、采样率和声道掩码。格式域由 `codec_id` 推断（`pcm_source_domain`），这是近似：没有记录解码器真实的采样格式。

## 2. 验证状态

- `moon check --target wasm` 与 `--target wasm-gc`：0 error。
- `moon test -p …/libavfilter`：wasm 32/32，wasm-gc 31/31。
- `moon test -p …/libavformat --target wasm-gc`：1376/1376。`--target wasm` 的白盒包报 `local count too large`，暂存改动后基线同样如此，是既有问题。
- `moon test -p …/cmd/decode-audio --target wasm-gc`：8/8。
- 对拍 FFmpeg 9.0.3（docker `ffmpeg-903-ref:n9.0.3`）：55 条命令行，整数 PCM 输入 43 条里 33 条 s16 逐字节一致。

## 3. 已知差异（都没解决）

1. ~~**重采样差 1 到 2 LSB**~~ **已解决（§770）**：根因是 FFmpeg x86-64 走 `resample.asm` 的 FMA3 路径，`fmaddps` 单次舍入。`SwrResampler` 的点积现在用 Double 模拟单次舍入 FMA，按 asm 的 8 路累加器与归约顺序计算。整数 PCM 输入的 7 条 `aresample` 链全部逐字节一致。AAC/MP3 输入经 `aresample` 仍差 1 LSB，属于第 3 条的解码差异。
2. **24 位输入经 `atempo` 写 16 位差 1 LSB**：FFmpeg 的 s32 到 s16 是截断，本实现的 `to_wav_s16` 取整。
3. **AAC、MP3 输入**：浮点解码与 FFmpeg 有 1e-12 量级的差异，超满刻度的样本被裁到 ±1（`DecodedAudio` 的定义域），所以下混能差到 6000 多，`atempo` 的对齐点会不同，输出长度可差上百样本。MP3 的基线 `mp3_noop` 本身就差 1 LSB。

## 4. 踩过的坑

- `Array::make(2, Array::make(..))` 在 wasm-gc 下两个元素是同一个数组，wasm 后端却各自独立。二维数组一律 `Array::makei`。这个坑让 CLI（wasm）和测试（wasm-gc）结果对不上，查了很久。
- `atempo` 的相关函数是 `prev × conj(frag)` 的逆变换。`conj(prev) × frag` 再把下标反过来，结果一样，但别两处各改一半。
- 测试输入忘记乘 32767，生成了近静音的 WAV，对拍「全部一致」是假的。先打印输入的最大幅度。
- `libavformat` 的新向量测试要放黑盒 `*_test.mbt`，`libavfilter` 在 `moon.pkg` 里用 `for "test"` 导入即可。
- bash heredoc 会吃反斜杠和引号，改文件一律 Write 工具写脚本再执行。

## 5. 怎么重跑

```
export PATH="$HOME/.moon/bin:$PATH"
cd scratch/audio_fx
python mk.py                                   # 输入
MSYS_NO_PATHCONV=1 docker run --rm --memory 700m --entrypoint sh -v "D:\project\FFmpeg-n9.0.2\moonbit\scratch\audio_fx:/work" ffmpeg-903-ref:n9.0.3 /work/gen.sh
cd ../.. && python scratch/audio_fx/compare.py # 每条约 2 秒，共 55 条
```

重新取向量测试：`gen_vec.py stage`、docker 跑 `gen_vec.sh`、`gen_vec.py`。`sim2.py` 是 af_atempo.c 的 numpy 模型，用来区分「并列峰」和「移植错误」。 `probe_fma.py` 是 resample.asm FMA3 路径的 numpy 模型（`design`/`resample`/`dot_fma3_f32_pair`），`dump_lcg.py` 用它生成 `resample_fma_model_wbtest.mbt` 的参考向量；`probe_overread.py` 验证 `phase_count`=1 的降采样。

## 6. 下一片候选

- ~~`aresample` 的 float32 累加路径~~（已完成，§770）。`SwrResampler` 的输入输出仍是 `Array[Array[Double]]`，收成 Float 是独立的清理项，未做。
- `pan` 滤镜（自定义混音系数），`audio_remap` 已有矩阵与混音，只差选项解析。
- 视频滤镜：叠加、亮度对比度、锐化、去隔行。
- MPEG-1/2 视频解码，工作量最大。

## 7. 未提交

§769 已提交为 `eedd6e9`。§770 的改动（`libswresample/resample_v128.mbt`、`swresample_resample.mbt`、三个测试文件、`cmd/decode-audio/audio_sample_edits.mbt`、`libavformat/playback_resample_test.mbt`、`doc/PORTING_HISTORY.md`、本文）在等待提交。
