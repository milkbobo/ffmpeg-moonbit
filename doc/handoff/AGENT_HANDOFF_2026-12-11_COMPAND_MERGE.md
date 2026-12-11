# compand、amerge、join 三个音频滤镜（2026-12-11）

这一片已经收尾并提交到 `master`。代码在 `libavfilter/audio_compand.mbt`、`libavfilter/audio_merge.mbt`，命令行接入在 `cmd/decode-audio/audio_compand_options.mbt` 和 `cmd/decode-audio/audio_merge_options.mbt`。记录在 `doc/PORTING_HISTORY.md` §776。

## 这一片做了什么

- **compand**：从 FFmpeg n9.0.3 的 `af_compand.c` 移植。按双精度处理整段 PCM，支持 `attacks`、`decays`、`points`、`soft-knee`、`gain`、`volume`、`delay`。带 `delay` 时用环形缓冲做前瞻，流结束后用检测器最终达到的音量把残留样本排空，输出长度等于输入。`points` 里接受 `-inf`、`inf` 和 `nan`，也接受空格分隔。
- **amerge**：把多路输入的声道拼成一路多声道，三种 `layout_mode` 都实现。
- **join**：按 `map` 把各路输入的声道送到指定输出声道，没写 `map` 的输出先找同名的未用声道，再找第一个未用声道。声道可以写名字（`FR`）或序号（`1`）；`channel_layout` 接受布局名或 `FL+FR+FC` 这种写法。
- **命令行约定**：主文件是第 1 路输入，每个 `--mix` 文件依次是第 2、3… 路。`amerge`/`join` 必须写在 `--af` 的第一位，`inputs` 的数目要等于主文件加 `--mix` 文件的总数，不能和 `--amix` 同时用。多出来的输入先重采样到主文件的采样率。

## 布局规则（别再改错）

FFmpeg 里布局名 `5.0`、`5.1` 指**后置**环绕（`AV_CH_LAYOUT_5POINT0_BACK` = 0x37、`5POINT1_BACK` = 0x3F），侧环绕要写成 `5.0(side)`、`5.1(side)`（0x607、0x60F）。5、6 声道的默认布局也是后置那两种。来源是 `D:\project\FFmpeg\libavutil\channel_layout.c` 的 `channel_layout_map`，表里同声道数的第一项就是默认值；docker 实测 6 声道无布局输入的推断布局是 5.1。仓库原来映射成侧环绕，这一片在 `libavfilter/audio_remap.mbt` 改正了两处共 6 行。下混矩阵对前置后置一视同仁，所以以前的下混对拍没暴露。

`amerge` 的三种模式：

| `layout_mode` | 输出顺序 | 输出掩码 |
| --- | --- | --- |
| `legacy` | 按声道 id 排序 | id 互不相同时取 id 的并集；重复时取声道数的默认布局（5/6/7/8 → 5.0/5.1/6.1/7.1，超过 8 个用低位掩码） |
| `reset` | 输入顺序 | 无 |
| `normal` | 输入顺序 | 声道 id 递增时取 id 的并集，否则无（FFmpeg 保持自定义布局） |

## 对拍与复现

参考是 docker `ffmpeg-903-ref:n9.0.3`（注意镜像默认 PATH 上另有一个 9.0.2 构建）。脚本都在 `scratch/merge_fx/`。

| 目录 | 内容 |
| --- | --- |
| `scratch/merge_fx/gen.sh` + `compare.py` | 17 条命令行对拍：16 条逐字节一致，1 条有差异（见下） |
| `scratch/merge_fx/gen_vec.py` + `gen_vec.sh` + `compare_vec.py` | 13 组向量：本机生成输入 → docker 出参考 → 转录成 `libavfilter/audio_merge_vectors_test.mbt`；CLI 逐字节对比 13/13 一致 |

`scratch/compand_fx/` 是上一片留下的 15 条 compand 对拍，全部逐字节一致。

**已知差异 `amerge_u8`**：22050 Hz 的 8 位单声道输入重采样到 44100 Hz 后再拼接，18033 / 198450 个值不一致，最大差 3。原因不在 `amerge`：把重采样单独拆出来比对，我们的输出与 FFmpeg 的**浮点**重采样路径逐样本完全一致（0 / 66150），差异来自 FFmpeg 默认的 s16 整数重采样路径（系数按 15 位定点量化）。与 `doc/PORTING_HISTORY.md` §769 第 3 节是同一类差异。

## 测试

- `libavfilter/audio_compand_vectors_test.mbt`：compand 的 4 组 FFmpeg 真实向量。
- `libavfilter/audio_merge_vectors_test.mbt`：amerge/join 的 13 组 FFmpeg 真实向量，逐组核对输出声道掩码。
- `libavfilter/audio_merge_test.mbt`：布局模式与错误路径的单元测试。
- `cmd/decode-audio/audio_compand_merge_options_wbtest.mbt`：三个滤镜的选项解析与非法参数测试。

回归：`libavfilter` wasm-gc 125/125、wasm 126/126；`cmd/decode-audio` wasm-gc 42/42、wasm 42/42；`libavformat` wasm-gc 1428/1428；`moon check` 的 wasm 与 wasm-gc 两个目标都是 0 error。

## 踩过的坑

- **`String::split` 的参数是整段子串**，不是字符集。`split(" |")` 只切「空格加竖线」。`af_compand.c` 的 `av_strtok` 按单个字符切并跳过空项，得自己写循环。
- **C 的位运算和比较在 MoonBit 里要加括号**：`(mask >> bit) & 1U == 1U` 会被解析成 `mask >> (bit & (1U == 1U))`，必须写 `((mask >> bit) & 1U) == 1U`。
- **别用 `sed` 改对拍清单**：替换串里带 `&` 和 `|` 时会把整行搅乱，改这类文件用 Write 或先 Read 再 Edit。`scratch/merge_fx/chains.txt` 被改坏过一次。
- **`gen.sh` 里不要往公共目录拷文件**：上一片写 `scratch/delay_fx/gen.sh` 和 `scratch/compand_fx/gen.sh` 时各放了一行 `cp …/chains.txt .`，把 `scratch/audio_fx/chains.txt` 覆盖了，`scratch/` 不在 git 里，无法还原。原清单已按 `compare_out.txt` 重建，但输入文件是按名字和样本数推断的，只能当线索，第四列（输出格式）也丢了。
- **`moon fmt` 会重排近千个无关文件**（§775 已记录）。这一片全程没有跑 `moon fmt`，新文件的排版没有统一过。
- **docker 镜像的入口是 ffmpeg**：跑脚本要 `docker run --rm --entrypoint bash -v "D:/path:/work" ffmpeg-903-ref:n9.0.3 /work/…/script.sh`；挂载点是 `/work` 对应仓库根，脚本里的相对路径要带 `/work/scratch/…`。
- **WAV 两声道不写声道掩码**：FFmpeg 的 wav 封装器对双声道写普通 PCM 头，扩展头的 `dwChannelMask` 只有三声道以上才有。向量脚本里的掩码表因此有一半是手填的，取自 FFmpeg verbose 日志里的 `-> out:` 行。
- 用重放脚本改文件时，脚本要能重复执行，否则像 `Merge(_, _) | Join(_, _, _) => Ok(samples)` 这样的插入会插两遍，编译器报 `unreachable_code`。

## 下一片

缺口清单在记忆 `audio-filters-status.md` 里。常见且没做的还有 `stereotools`、`crossfeed`、`surround`、`channelmap`、`channelsplit`、`astats`、`volumedetect`、`anull`、`acopy`、`asetnsamples`、`dynaudnorm`、`speechnorm`、`deesser`、`mcompand`，以及 biquad 框架的 `highshelf`/`lowshelf`。其中 `channelmap`/`channelsplit` 可以直接复用这一片的声道工具函数。
