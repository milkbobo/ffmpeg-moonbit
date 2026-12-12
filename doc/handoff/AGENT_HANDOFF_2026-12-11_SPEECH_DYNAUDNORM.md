# 语音与动态响度归一化、直通滤镜、biquad 精度：speechnorm、dynaudnorm、anull、acopy、asetnsamples（2026-12-11）

这一片接在 `stereotools` 那一片（`doc/handoff/AGENT_HANDOFF_2026-12-11_STEREO_TOOLS.md`，§778）之后。记录在 `doc/PORTING_HISTORY.md` §779 到 §784。**代码、测试和文档都已写好并通过验证，但还没有提交**，工作区里同时有 §777 和 §778 的未提交改动。

## 这一片做了什么

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `speechnorm` | `af_speechnorm.c` | `libavfilter/audio_speechnorm.mbt` | 按同号采样分段，每段一个增益；单精度路径 |
| `dynaudnorm` | `af_dynaudnorm.c` | `libavfilter/audio_dynaudnorm.mbt` | 固定帧长，高斯窗平滑增益；双精度 |

命令行解析在 `cmd/decode-audio/audio_speechnorm_options.mbt` 和 `audio_dynaudnorm_options.mbt`，接入点在 `audio_sample_edits.mbt`。

两个滤镜都处理全部声道，`channels` / `h` 只接受 `all`。`dynaudnorm` 的 `curve` / `v` 表达式没有做，命令行会报错。

## 后来加的直通滤镜（§780）

`anull`、`acopy` 是原样输出。`asetnsamples` 只有 `p=1`（**默认就是 1**）有效果：输入末尾补静音到 `n` 的整数倍。帧边界在本实现里不保留。

- 对拍脚本在 `scratch/passthru_fx/`，9 条命令行全部一致。
- `anull`、`acopy` 写了选项要报错；不带选项的 `asetnsamples` 是合法的，取默认值。

## 后来加的 biquad 精度路径（§781）

`audio_biquad_filter` 有了 `precision`（`s16`、`s32`、`f32`、`f64`），命令行的 `r` 不再只收 `f64`。§778 的 9 条已知差异全部对齐，`scratch/stereo_tools_fx/` 55/55。

- 对拍套件在 `scratch/biquad_fx/`：先 `python make_chains.py`，docker 跑 `gen.sh`，再 `python compare.py`。107 条里 98 条一致，差异见 §781。
- **`auto` 只对简单的链照做**：只有 biquad 和不挑格式的滤镜时按输入位深走 `s16`/`s32`，加 `volume` 走 `f32`，其余 `f64`。别再按「后面有浮点滤镜就走 f32」去推，实测是错的。
- `s32` 路径的输出转 s16 是右移 16 位，不是四舍五入。这个处理只挂在「最后改动采样的编辑是 `s32` biquad」上，扩大范围会让 `flanger_s24` 出新差异。
- `probe.py` 用来测某个邻居滤镜下参考选的精度（先 `script`，docker 跑 `probe.sh`，再 `run`）。要给规则加邻居，先用它取证。
- 用 Python 脚本改生成器时注意缩进：这一片里缩进错位让 9 组向量的测试没生成，而测试总数看起来仍然通过。生成后要数一下 `^test` 的数量。
- 默认频率：`bass`、`lowshelf` 是 100，`treble`、`highshelf` 是 3000。

## 后来加的 speechnorm 双精度路径（§782）

`audio_speechnorm` 有了 `double_precision`。命令行按取证得到的规则选择，`scratch/speechnorm_fx/` 现在 68 条里 62 条一致（6 条是 `link=1` 的老差异）。

- 规则分前后：一组滤镜在 `speechnorm` 之前出现就走双精度，其中只有 biquad、`vibrato`、`deesser`、`flanger`、`compand`、`dynaudnorm` 放在后面也算。列表在 `pcm_speechnorm_double`。
- `probe.py` 是取证工具：先 `script`，docker 跑 `probe.sh`，再用两个固定精度的构建各跑一次 `run <标签>`，对比哪些建命令行只被其中一个构建匹配。**读结果时列号要数对**，这一片里取错列得出过完全相反的结论。
- `dynaudnorm,speechnorm` 还差 54 个值（1 LSB），原因在 `dynaudnorm` 的 `erf`/`exp` 与 glibc 相差约 3 ulp，不在 `speechnorm`。
- 改单精度路径的代码时，任何累加变量都要保持 `Float` 并逐步舍入。

## 后来加的 biquad transform（§783）

`audio_biquad_filter` 有了 `transform`，命令行的 `a` 接受七种形式。`scratch/biquad_fx/` 现在 374 条里 363 条一致。

- 六种形式一次就对上了，靠的是照上游的宏逐字写乘加的顺序和结合方式，不改写成「等价」的形式。
- `scratch/biquad_fx/compare.py` 每条命令行启动一次 CLI，374 条要跑十几分钟，放在后台跑。
- 没做 `blocksize` 时写的是这一条，后来在 §784 做了，见下一节。

## 后来加的 biquad blocksize（§784）

`audio_biquad_filter` 有了 `block_size`，命令行的 `b` 接受 0 到 32768。`scratch/biquad_fx/` 现在 427 条里 416 条一致（11 条是 §783 的已知差异）。

- 实现在 `biquad_blocks_float`/`biquad_blocks_double`，照 `filter_channel` 的 `block_samples` 分支写。只有一块时输出它的后半段，别写成「两块以上才输出」。
- **批量生成的参考文件可能坏**。`gen.sh` 一轮 427 条里出现过 3 条参考与实现对不上：单独重跑 ffmpeg 后其中 2 条每次都与实现一致；`b=7` 那条 ffmpeg 自己三次跑出三个不同文件（它的 f64 输出与实现完全一致）。对不上时先单独重跑参考，再查实现。
- `b=7` 这条的参考不稳定，重跑整套 `gen.sh` 后可能再出现 1 条「不一致」，属于参考一侧。
- ffmpeg 报 `Numerical result out of range` 是因为 `b` 超过 32768，不是别的问题。
- 对拍脚本的参数别用 `grep` 的结果直接拼：`chains.txt` 是 CRLF，名字带 `\r` 时 `compare.py` 一条都不比，却报 `failed: 0 of 0`。

## 后来加的格式协商（§791）

biquad 的 `auto` 精度改由 `cmd/decode-audio/audio_format_negotiation.mbt` 决定，照 `avfiltergraph.c` 移植。`scratch/biquad_fx/` 现在 427 条里 421 条一致（已知差异见 §791）。

- **给格式表加滤镜时别手抄**。这一片里手抄的表错了 6 行，全是靠测试和对拍才查出来的。做法：让 ffmpeg 打印（`-v debug`，每个滤镜一段 `Filter 'Parsed_x' formats:`），用 `dbg2.sh` 收集、`fmt_table.py` 列表。
- **邻居放在前面还是后面，结果不对称**（`alimiter` 后置选 `s16`，前置选 `f64`），靠读源码推不出来，是用 `negotiate2.py` 复刻后对出来的。改协商逻辑前先改 `negotiate2.py`，用 `verify_negotiation.py` 对一遍。
- **对拍要用冻结构建**：先 `moon build`，把 `_build/wasm/debug/build/cmd/decode-audio/decode-audio.wasm` 拷到 `scratch/biquad_fx/`，再 `FROZEN_WASM=scratch/biquad_fx/decode-audio.wasm python scratch/biquad_fx/compare.py`。直接 `moon run` 每条都重新构建，仓库里同时有别的改动在构建时会成片报 `FAIL run`。
- **批量生成的参考会坏**：`bq_t_mix`、`bq_b_latt_bandpass_f32` 都遇到过。对不上先用 `one.py "<链>"` 单独生成一份再比。
- `forced.py` 测某条链里 biquad 被参考选了哪档精度；`auto_check.py` 用 `auto` 跑全部取证链。

## 别再踩的坑

- **`speechnorm` 的参考实现默认走单精度**。分析（峰值、平方和）和输出乘法要用 `Float`，否则对不上。`dynaudnorm` 相反，只有双精度。
- **`raise` 在 MoonBit 里是关键字**。库函数的参数叫 `raise_amount`，命令行仍是 `raise` / `r`。写 Python 脚本全局替换 `raise` 时会把 `-> PcmEdit raise` 也改坏。
- **`dynaudnorm` 有四处要和上游逐字对照**，每一处都只差几个字，但结果差很多：
  - 高斯窗的 `sigma` 用 `filter_size / 2.0`，不是整数除法。
  - 联动压缩的标准差和阈值平滑在声道循环**之前**算一次。
  - `setup_compress_thresh` 的 `llrint(x * 2^63)` 到 2^63 − 512 起溢出成负数，循环就停了。不能拿双精度乘积直接比大小。
  - 分析窗口长度是 `frame_len × 2`，后半段恒为 0。只在「`overlap` + `targetrms`」时看得出来。
- **数组下标越界不报错**，`Array` 越界读取返回 0。`speechnorm` 的最小值历史预填恰好依赖这一点，和上游读到的 0 一致。
- **测试文件里调用本包的函数要写 `@libavfilter.` 前缀**；私有函数在别的测试文件里看不到，要调私有函数就把测试写进源文件本身（临时加，验证后恢复）。
- **循环的范围要加括号**：`for i in n..<(n + size)`，写成 `n..<n + size` 解析失败。
- **顶层 `let` 的名字要小写**。
- **对拍脚本的 `ffmpeg` 要加 `-nostdin`**。它会读走循环的标准输入，把 `chains.txt` 的下一行吃掉一部分，表现为某一条命令行突然「找不到输入文件」。
- **用 Python 脚本改文件时，匹配的锚点要足够长**。这一片里 `dynaudnorm_correct_dc` 和 `dynaudnorm_compress` 的开头几行相同，锚点太短会改错函数。改之前先备份，改完检查。
- 其余沿用上一份接手文档：别跑 `moon fmt`、docker 挂载点是仓库根对应 `/work`、`moon` 要先加 PATH、测试取整用 `lrint`。

## 对拍与复现

脚本在 `scratch/speechnorm_fx/` 和 `scratch/dynaudnorm_fx/`（不在 git 里），每个目录都有 `chains.txt`、`gen.sh`、`compare.py`：

```bash
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 /work/scratch/speechnorm_fx/gen.sh
python scratch/speechnorm_fx/compare.py            # 25 条命令行
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 /work/scratch/dynaudnorm_fx/gen.sh
python scratch/dynaudnorm_fx/compare.py            # 43 条命令行
# 向量
python scratch/normalizers_fx/gen_vec.py script
# …docker 跑 /work/scratch/normalizers_fx/gen_vec.sh…
python scratch/normalizers_fx/gen_vec.py           # 转录 13 组向量
```

`gen_vec.py` 不带 `stage` 参数：`script` 会同时写输入文件和脚本。

**结果**：`speechnorm` 25 条里 19 条 s16 逐字节一致；`dynaudnorm` 43 条里 42 条一致。

**已知差异**：

- `speechnorm=link=1`（6 条）：联动模式在每段内对增益做线性渐变，分段点就是参考实现的帧边界。同一个输入用 `asetnsamples` 换 10 种帧长会得到 10 种不同输出，默认帧长查不到。我们按整段处理，少量采样差最多 72 LSB。非联动模式不受影响。
- `dynaudnorm,speechnorm`（1 条）：177 / 176400 个值差 1 LSB。参考在这个链里给 `speechnorm` 选了双精度路径，我们的输出与强制单精度的参考 MD5 相同。要对齐就得给 `speechnorm` 加双精度路径。

## 测试与回归（2026-12-11 实测）

- `libavfilter/audio_normalizers_vectors_test.mbt`：13 组 FFmpeg 真实向量，8000 Hz 的 64 个立体声样本。检查体在 `scratch/normalizers_fx/vector_tests.part`。
- `cmd/decode-audio/audio_normalizers_options_wbtest.mbt`：两个滤镜的选项解析、位置参数顺序、默认值、非法参数。
- `libavfilter` wasm-gc 143/143、wasm 144/144；`cmd/decode-audio` 两个目标各 51/51；`libavformat` wasm-gc 1428/1428。
- `moon check` wasm 与 wasm-gc 都是 0 error，新文件 0 warning；`python scripts/check_port_notices.py` 通过 68 个文件。

## 下一片

- **需要实数 FFT**：`surround`。`libavfilter` 里没有能对齐 `av_tx` 浮点 FFT 的实现。
- **要改命令行设计**：`channelsplit` 是多输出；`astats`、`volumedetect` 只输出统计信息。
- **可选的后续**：让 `erf`/`exp` 与 glibc 逐位一致，对齐 `dynaudnorm,speechnorm`；移植格式协商（`avfiltergraph.c`），让 biquad 的 `auto` 在所有链上都对。

流程照这一片走：移植 → `scratch/<名字>_fx/` 对拍 → 向量测试 → 选项测试 → README 和 `PORTING_HISTORY.md`。
