# channelmap 与合并类滤镜复核（2026-12-11）

这一片接在 `compand`/`amerge`/`join`（`doc/handoff/AGENT_HANDOFF_2026-12-11_COMPAND_MERGE.md`，§776）之后。记录在 `doc/PORTING_HISTORY.md` §777。**代码、测试和文档都已写好并通过验证，但还没有提交**；接手后先看 `git status`，确认后再决定是否提交。

## 这一片做了什么

- **channelmap**：从 FFmpeg n9.0.3 的 `af_channelmap.c` 移植，代码在 `libavfilter/audio_channelmap.mbt`。`map` 用 `|` 分隔，每一项是输入声道（按输出顺序）或 `输入-输出`。声道可写序号（从 0 开始）或名字（`FL`）。简写末尾多一个 `|` 也接受。只给 `channel_layout` 时取前几个声道。
- **顺手修正了 §776 的四处**：
  - `join` 的自动映射：先为所有输出保留同名输入，再用剩余声道填空（对照 `af_join.c`）。
  - `join` 的 `map` 里序号过大时不再回绕，原来会变成一个合法的下标。
  - `join` 的位置参数顺序改为 `inputs`、`channel_layout`、`map`，与 FFmpeg 一致。
  - `amerge` 超过 32 个声道时输出掩码用 0 表示无可用掩码。
- **compand**：按 `af_compand.c` 先裁去超过输入声道数的 attack、decay 值，再比较两组有效值的数量。以前是直接报错。
- **滤镜链**：需要推断布局时，以当前 PCM 的声道数为准，不再用原始文件的声道数。
- `scripts/check_port_notices.py` 补了 `audio_channelmap.mbt`、`audio_compand.mbt`、`audio_merge.mbt` 三条的署名检查。

## 对拍与复现

参考是 docker `ffmpeg-903-ref:n9.0.3`，用镜像里的 `/opt/ff903/bin/ffmpeg`（默认 PATH 上另有一个构建）。

脚本在 `scratch/channelmap_fx/`（不在 git 里）：

| 文件 | 内容 |
| --- | --- |
| `chains.txt` | 10 条命令行，字段用 `#` 分隔：名字、输入、`--af` 写法、FFmpeg `-af` 写法 |
| `gen.sh` | docker 里跑，输出 `ref_<名字>.wav` |
| `compare.py` | 本机跑 MoonBit CLI，与参考逐字节比较 |

复现命令（Git Bash 下要加 `MSYS_NO_PATHCONV=1`，否则 `/work/...` 会被改写成 `D:/Program Files/Git/work/...`）：

```bash
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 /work/scratch/channelmap_fx/gen.sh
python scratch/channelmap_fx/compare.py
```

结果：10 / 10 s16 逐字节一致。三声道输出的掩码 0x7、5.1 的 0x3F 与参考相同。单声道和双声道的参考 WAV 不写掩码（FFmpeg 的 wav 封装器只给三声道以上写扩展头），这是封装器的行为，不是差异。

## 测试与回归（2026-12-11 实测）

- `libavfilter/audio_channelmap_test.mbt`：3 组单元测试（名字或序号映射、复制时输出平面独立、非法路由）。
- `cmd/decode-audio/audio_compand_merge_options_wbtest.mbt`：`channelmap` 解析与选项互斥。
- `libavfilter` wasm-gc 133/133、wasm 134/134；`cmd/decode-audio` 两个目标各 44/44。
- `moon check` wasm 与 wasm-gc 都是 0 error；`python scripts/check_port_notices.py` 通过 63 个文件。

`moon` 不在 Git Bash 的 PATH 上，要先 `export PATH="$HOME/.moon/bin:$PATH"`。

## 踩过的坑

- 沿用上一份接手文档里的全部条目，尤其是：**别跑 `moon fmt`**（会重排近千个无关文件）、`String::split` 的参数是整段子串、位运算要加括号。
- docker 挂载点是仓库根对应 `/work`，脚本里的路径要写 `/work/scratch/...`。

## 下一片

缺口清单见上一份接手文档的「下一片」一节。还没做的常见滤镜：`stereotools`、`crossfeed`、`surround`、`channelsplit`、`astats`、`volumedetect`、`anull`、`acopy`、`asetnsamples`、`dynaudnorm`、`speechnorm`、`deesser`、`mcompand`，以及 biquad 框架的 `highshelf`/`lowshelf`。

动手前要知道的两点：

- **`channelsplit` 是多输出滤镜**，而 `decode-audio` 现在只有一个 `--output`。做它之前要先定多输出的命令行约定。
- **`astats`、`volumedetect` 只打印统计信息**，不改 PCM。要定输出写到哪里（日志、stderr、JSON）。

其余的都是单输入单输出，可以直接照 `channelmap` 这一片的流程做：移植 → `scratch/<名字>_fx/` 对拍 → 向量测试 → 选项解析测试 → README 和 `PORTING_HISTORY.md`。
