# 搁架与立体声工具：lowshelf、highshelf、stereotools、crossfeed、deesser（2026-12-11）

这一片接在 `channelmap`（`doc/handoff/AGENT_HANDOFF_2026-12-11_CHANNELMAP.md`，§777）之后。记录在 `doc/PORTING_HISTORY.md` §778。**代码、测试和文档都已写好并通过验证，但还没有提交**，工作区里同时有 §777 的未提交改动。

## 这一片做了什么

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `lowshelf`、`highshelf` | `af_biquads.c` | `libavfilter/audio_pass_filter.mbt`（新类型 `LowShelf`、`HighShelf`） | 选项同 `bass`、`treble`，搁架边缘系数不同 |
| `stereotools` | `af_stereotools.c` | `libavfilter/audio_stereo_tools.mbt` | 11 种 `mode`，三种平衡方式，延迟、相位、软削波 |
| `crossfeed` | `af_crossfeed.c` | `libavfilter/audio_stereo_tools.mbt` | 只做默认的 `block_size=0` |
| `deesser` | `af_deesser.c` | `libavfilter/audio_deesser.mbt` | 上游是 MIT 许可 |

命令行解析在 `cmd/decode-audio/audio_stereo_tools_options.mbt` 和 `audio_deesser_options.mbt`，接入点在 `audio_sample_edits.mbt`。

## 别再踩的坑

- **`lowshelf`/`highshelf` 不是 `bass`/`treble` 的别名**。上游 `bass` 写的是 `beta = sqrt((A*A+1) - (A-1)*(A-1))`，展开是 `sqrt(2A)`；`lowshelf` 用默认的 `2*sqrt(A)`。口算成 `sqrt(4A)` 会得出「两者相同」的错误结论。参考二进制实测：`bass` ≈ `sqrt(2A)`，`lowshelf` = `2*sqrt(A)`。
- **`deesser` 的采样历史是每个声道一份**，`s1/s2/s3` 由检测器 A、B 共用，只有 `ratio` 和 `iirSample` 交替。拆成两份历史会让奇数样本完全对不上。
- **`af_deesser.c` 是 MIT 许可**，不是 LGPL。移植文件和选项文件都带原样的 MIT 声明；`scripts/check_port_notices.py` 里它的条目检查的是 MIT 字样。仓库里如果再移植 MIT 上游文件，照这个做法。
- **测试里的取整**：FFmpeg 输出 s16 用 `lrint`，半数取偶。向量的检查函数要照这个规则，不能用四舍五入。
- **生成器重跑会覆盖整个测试文件**。检查体放在 `scratch/stereo_tools_fx/vector_tests.part`，由 `gen_vec.py` 拼到向量后面。
- **本机钩子会把 `def rd(` 当成删除命令**（命中 `rd`）。临时 Python 脚本里别用 `rd` 当函数名。
- **数组字面量跨行要行尾逗号**，闭包里直接写多行 `[...]` 会解析失败。先 `let values = [...]` 再 `values[i]`。
- `moon` 不在 Git Bash 的 PATH 上，要先 `export PATH="$HOME/.moon/bin:$PATH"`。
- 其余沿用上一份接手文档：别跑 `moon fmt`、docker 挂载点是仓库根对应 `/work`、Git Bash 调 docker 要加 `MSYS_NO_PATHCONV=1`。

## 对拍与复现

脚本在 `scratch/stereo_tools_fx/`（不在 git 里）：

| 文件 | 内容 |
| --- | --- |
| `chains.txt` | 55 条命令行，字段用 `#` 分隔：名字、输入、`--af` 写法、FFmpeg `-af` 写法（`>` 要写成 `\>`） |
| `gen.sh` | docker 里跑，输出 `ref_<名字>.wav` |
| `compare.py` | 本机跑 MoonBit CLI，与参考逐字节比较 |
| `gen_vec.py` + `gen_vec.sh` + `vector_tests.part` | 生成 `libavfilter/audio_stereo_tools_vectors_test.mbt` |

```bash
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 /work/scratch/stereo_tools_fx/gen.sh
python scratch/stereo_tools_fx/compare.py            # 55 条命令行
# 向量：先生成输入和脚本，docker 出参考，再转录
python scratch/stereo_tools_fx/gen_vec.py stage
python scratch/stereo_tools_fx/gen_vec.py script
# …docker 跑 /work/scratch/stereo_tools_fx/gen_vec.sh…
python scratch/stereo_tools_fx/gen_vec.py            # 转录
```

**结果**：55 条里 46 条 s16 逐字节一致。`stereotools` 20/20、`crossfeed` 12/12、`deesser` 8/8、`precision=f64` 的搁架 6/6。

**已知差异（9 条，都是 biquad 的精度路径）**：默认 `precision=auto` 的搁架 8 条差 1～3 LSB，`highshelf` 接 `volume` 的链有 359 / 176400 个值差 1 LSB。参考单独的 biquad 滤镜选 s16 整数系数路径，后面接浮点滤镜时选 f32 路径，本实现始终是双精度。`bass` 的默认路径同样如此。要对齐就得移植 `af_biquads.c` 的整数和单精度路径，这一片没做。

## 测试与回归（2026-12-11 实测）

- `libavfilter/audio_stereo_tools_vectors_test.mbt`：9 组 FFmpeg 真实向量，8000 Hz 的 64 个立体声样本。
- `libavfilter/audio_stereo_tools.mbt`、`audio_deesser.mbt`：各带文档示例。
- `cmd/decode-audio/audio_stereo_tools_options_wbtest.mbt`：三个滤镜的选项解析、位置参数顺序、默认值、非法参数。
- `cmd/decode-audio/audio_pass_options_wbtest.mbt`：`lowshelf`/`highshelf` 解析。
- `libavfilter` wasm-gc 140/140、wasm 141/141；`cmd/decode-audio` wasm-gc 48/48、wasm 48/48；`libavformat` wasm-gc 1428/1428。
- `moon check` wasm 与 wasm-gc 都是 0 error，新文件 0 warning；`python scripts/check_port_notices.py` 通过 66 个文件。

## 下一片

还没做的常见音频滤镜：

- **不需要 FFT，可以直接做**：`dynaudnorm`（`af_dynaudnorm.c`，1051 行）、`speechnorm`（605 行）、`anull`、`acopy`、`asetnsamples`。
- **需要实数 FFT**：`surround`（1524 行，STFT 上混）。`libavfilter` 里没有能对齐 `av_tx` 浮点 FFT 的实现，要先解决 FFT。
- **要改命令行设计**：`channelsplit` 是多输出（`decode-audio` 只有一个 `--output`）；`astats`、`volumedetect` 只输出统计信息。
- **可选的后续**：移植 biquad 的 s16/f32 路径，把上面 9 条已知差异对齐。

流程照这一片走：移植 → `scratch/<名字>_fx/` 对拍 → 向量测试 → 选项测试 → README 和 `PORTING_HISTORY.md`。
