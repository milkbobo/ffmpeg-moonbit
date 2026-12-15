# 时域小滤镜两批：crystalizer 等八件与 atilt/aemphasis/adecorrelate/asupercut 家族（2026-12-12）

这一片接在 `biquad` 的 blocksize 那一片（`doc/PORTING_HISTORY.md` §784，改动随上一轮提交 `ae0d4a5` 入库）之后。记录在 `doc/PORTING_HISTORY.md` §785 和 §786。第一批八件已提交（`6c1890b`），第二批 atilt/aemphasis/adecorrelate/asupercut 家族（§786）验证完成后提交。

## 这一片做了什么

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `crystalizer` | `af_crystalizer.c` | `audio_crystalizer.mbt` | 单/双精度两路，负强度走反向，可选裁剪 |
| `acontrast` | `af_acontrast.c` | `audio_acontrast.mbt` | 无状态 sin 曲线，单/双精度两路 |
| `adenorm` | `af_adenorm.c` | `audio_adenorm.mbt` | dc/ac/square/pulse 四种图案，单/双精度 |
| `aderivative`、`aintegral` | `af_aderivative.c` | `audio_aderivative.mbt` | 差分按协商走 s16/s32/单/双精度；积分单/双精度 |
| `earwax` | `af_earwax.c` | `audio_earwax.mbt` | 仅 s16 双声道 44100 Hz，32 抽头 FIR，单采样延迟 |
| `virtualbass` | `af_virtualbass.c` | `audio_virtualbass.mbt` | 立体声进、2.1 出，双精度 |
| `compensationdelay` | `af_compensationdelay.c` | `audio_compensationdelay.mbt` | 距离+温度换算延迟，双精度 |
| `acrusher` | `af_acrusher.c` | `audio_acrusher.mbt` | lin/log 量化、采样保持、LFO，双精度 |

命令行解析在 `cmd/decode-audio/audio_small_fx_options.mbt`，接入点在 `audio_sample_edits.mbt`（PcmEdit 新变体、`pcm_keeps_sample_format` 扩充、`pcm_small_fx_double` 邻居规则）。

## 别再踩的坑

- **`earwax` 的 FIR 带单采样延迟**。上游的 taps 环形缓冲让当前样本最早出现在**下一个**输出（权重 `filt[31]`），最早的历史样本配 `filt[0]`。零填充必须是完整窗口（32 个），不是 31 个。定位方法是写 `scratch/small_fx/debug_earwax.py` 把上游 C 逐行建模成 Python，与参考 wav 对比。
- **`acrusher` 的 LFO 写的是 `s->samples` 字段**。采样保持的 `target += s->samples` 和 `target + s->samples >= real + 1` 读的是 LFO 摆动后的**当前值**，不是选项常量。写错时输出在 round 首次变化处（本例第 7140 个采样）开始分叉，节奏仍是 11 个采样一停，光看开头发现不了。
- **MoonBit 的 `Float::round` 是半数朝上**（-1.5 → -1），C 的 `roundf` 是半数远离零且先转单精度。acrusher 需要的是后者，手写在 `acrusher_roundf`；`Float::round` 那份实测是 `floor(x+0.5)` 语义，别混用。
- **MoonBit 的 `Float`/`Double` 没有三角和指对方法**，`@math` 包里有 `sin/sinf/cos/tan/atan/exp/ln/pow` 等（`sinf` 是多项式实现，双精度路径用 `@math.sin`），`sqrt` 只在类型上是方法（`x.sqrt()`），`@math.sqrt` 不存在；`exp2` 用 `@math.pow(2.0, x)`。
- **枚举要 `pub(all) enum`** 才能跨包构造，`pub enum` 是只读的，别的包匹配到构造器会报「Cannot create values of the read-only type」。
- **PcmEdit 的命名字段变体在模式里用 `field~` 简写绑定**；`field: name` 会按位置参数解析报错；`..` 之后不产生绑定。同一条 test 里两次 guard 绑定同名会撞名，按默认值/位置参数拆成多个 test 块。
- **`sinf` 与 glibc 有末位 ulp 差**。core 的多项式 `sinf`（与「双精度 sin 再舍入」一致）在个别输入上与 glibc 差 1 ulp，`acontrast` 每条约 0.02% 采样在 s16 取整边界翻 1 LSB。对拍脚本 `compare.py` 里已内置 float32 比较，`gen.sh` 加 `-c:a pcm_f32le` 链可量化。要对齐得复刻 glibc 的 sincosf 多项式。
- **u8 22050 Hz 的重采样本来就差**：裸 `aresample=44100` 对该输入差 maxdiff 3、27% 采样（既有类别）。`earwax` 接 u8 输入的那条已知差异归因于此，与 earwax 无关。
- **给 `chains.txt` 写链时，biquad 显式精度用 `r=s16:f=1000` 这种写法**（`r=` 带值后其他选项照常），md5 比较文件会因 WAV 头不同而误报，务必按 PCM 载荷比较。
- **Git Bash 的 heredoc 会吃内联 Python 的 `\\n`**（这次又踩了一次，gen_vec.py 被写坏过一次，已重写）。改文件的字符串替换用 Python 脚本文件或 Edit 工具。
- `moon check` 之外，跑 `python scripts/check_port_notices.py`（本轮过了 76 个文件）。向量重跑会覆盖整个测试文件，检查体在 `scratch/small_fx/vector_tests.part`，生成后要数一下 `^test` 的数量。
- 其余沿用上一份接手文档：别跑 `moon fmt`、docker 挂载点是仓库根对应 `/work`、`moon` 要先加 PATH、测试取整用 `lrint`、对拍脚本 `ffmpeg` 要 `-nostdin`。

## 对拍与复现

脚本在 `scratch/small_fx/`（不在 git 里），输入文件复用 `scratch/audio_fx/`（本轮新增 4 个：`in_s16_stereo_48k.wav`、`in_s16_stereo_64k.wav`、`in_flt_stereo.wav`、`in_dbl_stereo.wav`，由 `make_inputs.py` 生成）：

```bash
python scratch/small_fx/make_inputs.py
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 /work/scratch/small_fx/gen.sh
python scratch/small_fx/compare.py            # 66 条命令行，60 条一致
python scratch/small_fx/gen_vec.py script
# …docker 跑 /work/scratch/small_fx/gen_vec.sh…
python scratch/small_fx/gen_vec.py            # 转录 20 组向量
```

**结果**：60/66 逐字节一致；6 条已知差异见 §785（acontrast sinf 末位差 5 条、u8 重采样 1 条）。

**格式协商取证**（probe 脚本没留文件，结论如下）：`lowpass,aderivative`、`lowpass,earwax`、`lowpass,acrusher`、`lowpass,aformat=channel_layouts=stereo`、`lowpass,aresample=44100` 参考走 s16；`volume` 在场走 f32；`alimiter,crystalizer` 走双精度。规则已并入 `pcm_keeps_sample_format` 和 `pcm_small_fx_double`。

## 测试与回归（2026-12-12 实测）

- `libavfilter` wasm-gc 174/174；`cmd/decode-audio` wasm-gc 75/75；`moon check` 两个目标 0 error、新文件 0 warning；`python scripts/check_port_notices.py` 通过 76 个文件。
- `libavformat` wasm-gc 未在本片改动，提交前跑一遍确认。

## 下一片

- **不需要 FFT、单输出、不改命令行设计的候选**（按上游行数从小到大）：`acontrast` 已做；下一批可以做 `atilt`（261）、`adecorrelate`（245）、`asubboost`（253）、`apulsator`（260，多声道 LFO 声像）、`aexciter`（279）、`aemphasis`（376，RIAA/CD 预/去加重）、`asupercut`（410）、`afreqshift`（404，97 抽头希尔伯特）、`adynamicsmooth`、`adynamicequalizer`、`adrc`、`adeclick`、`mcompand`（647，双频段 compand）、`anlms`/`arls`/`aap`（自适应降噪）、`amultiply`（双输入相乘，参照 sidechaincompress 的 `--mix` 方式）。
- **要改命令行设计**：`channelsplit`（多输出）、`acrossover`（多输出分频）、`astats`/`volumedetect`/`asdr`/`drmeter`（统计输出）、`replaygain`（读容器标签）。
- **需要实数/复数 FFT**：`surround`、`apsyclip`、`afftdn`、`afftfilt`、`firequalizer`、`anequalizer`、`headphone`、`afir`、`aspectralstats`、`superequalizer`、`dialoguenhance`、`anlmdn`（FFT）、`afwtdn`（小波）。
- **外部依赖**：`ladspa`、`lv2`、`sofalizer`、`rubberband`、`bs2b`（外部库）、`whisper`、`arnndn`（模型文件）。
- 可选的后续：让 `sinf`/`erf`/`exp` 与 glibc 逐位一致，可消掉 `acontrast` 的已知差异和 `dynaudnorm,speechnorm` 的残留；格式协商的完整移植。

流程照这一片走：移植 → `scratch/<名字>_fx/` 对拍 → 向量测试 → 选项测试 → README 和 `PORTING_HISTORY.md`。

## 第二批补充（§786，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `atilt` | `af_atilt.c` | `audio_atilt.mbt` | 一阶级联频谱倾斜，单/双精度 |
| `aemphasis` | `af_aemphasis.c` | `audio_aemphasis.mbt` | 唱片/FM 预去加重曲线，恒双精度 |
| `adecorrelate` | `af_adecorrelate.c` | `audio_adecorrelate.mbt` | 随机延迟全阶级联，恒双精度，`seed=-1` 参考是随机的 |
| `asupercut`/`asubcut`/`asuperpass`/`asuperstop` | `af_asupercut.c` | `audio_asupercut.mbt` | 高阶级联 biquad，单/双精度 |

外加 `libavutil/lfg.mbt`（滞后斐波那契发生器，依赖已有 MD5）；`libavfilter` 对 `libavutil` 的依赖从仅测试改为正式导入（别名 `@libavutil`）。

**第二批的坑**（细节见 §786）：

- `av_lfg_init` 的填充循环步长是 4，写成逐个遍历越界崩溃。
- asupercut 家族的系数数组按固定 10 项分配（带通/带阻的奇数节对设计会写越界一项，上游靠固定数组冗余吃掉）；实测 `asuperstop=order=6` 崩过。
- aemphasis 的 FM-KF Q 常量：50kf→4750、75kf→3269，抄反整条差 maxdiff 400+。
- MoonBit 记录推断按字段集全局消歧：新 struct 的字段集与既有 struct（如 SoftClipLowpass）完全相同会让别处的 record 字面量报「Mutiple possible record types」，字段名要错开。
- 枚举模式匹配里 `field: name` 不是合法语法，用 `field~` 简写；同名二次绑定会撞名，拆 test 块。
- `UInt` 的 `-`/`&` 组合有 ambiguous_precedence 警告要加括号；`FixedArray` 下标要 Int，`UInt` 用 `reinterpret_as_int`。

**第二批结果**：`scratch/small_fx/` 91 条命令行 85 条一致，新增 25 条全部逐字节一致；向量 29 组全过；`libavfilter` wasm-gc 175/175、`cmd/decode-audio` wasm-gc 85/85；署名检查 81 个文件。


## 第三批补充（§787，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `apulsator` | `af_apulsator.c` | `audio_apulsator.mbt` | 双 LFO 声像，恒双精度，只收立体声（自动重排） |
| `asubboost` | `af_asubboost.c` | `audio_asubboost.mbt` | 反馈梳状低频提升，恒双精度，`channels=` 只收布局名 |
| `aexciter` | `af_aexciter.c` | `audio_aexciter.mbt` | 非对称软削波加谐波，恒双精度 |
| `afreqshift`/`aphaseshift` | `af_afreqshift.c` | `audio_afreqshift.mbt` | 希尔伯特全通链对，单/双精度 |

命令行解析在新文件 `cmd/decode-audio/audio_modulator_fx_options.mbt`。

**第三批的坑**（细节见 §787）：

- asubboost 循环里的 `a1`、`a2` 是取负后的，漏负号会自激。
- afreqshift 的 `k` 先平方再算 `kksqrt`；每个全通链 `2·order` 节；`afreqshift` 是时变角，`aphaseshift` 是固定角。
- float 路径的三角函数用「double 算再转 float」比 `@math.sinf`/`cosf` 更贴近参考。
- MoonBit：结构体字面量在语句开头要写成 `let x : T = {…}`，字段间要逗号；`a..<b * 2` 要加括号；`x % 1.0` 可当 `fmod`；没有 `1e-15` 这种字面量；实参里写 `name~` 是简写标签，要引用同名变量得写 `name=name`。
- rm-guard 钩子会拦下含 `rd(` 的整条命令（连 heredoc 一起），Python 辅助函数别叫 `rd`。
- 一条 Bash 命令太长会被截断，长脚本用 Write 工具落盘再执行。

**第三批结果**：`scratch/small_fx/` 148 条命令行 136 条一致（12 条已知差异：§785 的 6 条 + afreqshift 系 6 条 1 LSB）；向量 38 组全过；`libavfilter` wasm-gc 182/182、wasm 183/183，`cmd/decode-audio` 两目标各 92/92，`libavformat` wasm-gc 1386/1386；署名检查 85 个文件。

**第四批候选**（不需要 FFT、单输出、不改命令行设计）：`adrc`、`adeclick`、`adynamicequalizer`、`adynamicsmooth`、`mcompand`（647，双频段 compand）、`anlms`/`arls`/`aap`（自适应降噪）、`aiir`、`amultiply`（双输入相乘，参照 `--mix` 方式）、`axcorrelate`。

## 第四批补充（§788，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `adynamicsmooth` | `af_adynamicsmooth.c` | `audio_adynamicsmooth.mbt` | 双低通自适应平滑，恒双精度 |
| `adynamicequalizer` | `af_adynamicequalizer.c` + 模板 | `audio_adynamicequalizer.mbt` | 状态变量动态均衡，单/双精度 |

命令行解析在新文件 `cmd/decode-audio/audio_dynamics_fx_options.mbt`。

**第四批的坑**（细节见 §788）：

- `auto=adaptive` 必须按 4096 个采样一帧算阈值，整段一次算会全错。
- 单精度模板用「双精度算、每步舍入到 float」一份代码模拟，不必写两份。
- `adynamicequalizer` 的精度协商与 `afreqshift` 同规则：不算「保持格式」邻居，biquad 判定里与 `volume` 同类，`pcm_small_fx_double` 传 `biquads=false`。
- MoonBit：`not(...)`、`var` 是废弃写法（会报 deprecated 警告），用 `!` 和 `let mut`；`@math` 没有 `min`/`max`，自己写；结构体字面量放在具名构造函数里返回，避开语句开头的花括号；未使用的 `mut` 字段会报 unused_mut。
- 测试里的 `guard ... is Variant(a~, b~, ...)` 只绑定要断言的字段，多绑一个就多一条警告。
- 对比浮点输入链时先确认输入文件相同：`in_flt_stereo.wav` 只有 6 万采样，内容与 `in_s16_stereo.wav`（88200）不同。

**第四批结果**：`scratch/small_fx/` 189 条命令行 164 条一致（25 条已知差异：前三批 12 条 + 本批 13 条 1 LSB）；向量 45 组全过；`libavfilter` wasm-gc 185/185、wasm 186/186，`cmd/decode-audio` 两目标各 96/96，`libavformat` wasm-gc 1386/1386；署名检查 87 个文件。

**第五批候选**（不需要 FFT、单输入）：`anlms`（284）、`aap`（332）、`mcompand`（647）、`aiir`（1575）。`adeclick`、`adrc`、`axcorrelate` 要 FFT；`amultiply`、`axcorrelate` 是双输入。

可选的后续：移植 glibc 的 `log10f`、`log2f`、`exp2f`、`sinf`，可消掉 `adynamicequalizer`、`afreqshift`、`acontrast` 的 1 LSB 差异。

## 第五批补充（§789，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `mcompand` | `af_mcompand.c` | `audio_mcompand.mbt` | 四阶分频 + 每频带 compand，恒双精度 |

命令行解析在新文件 `cmd/decode-audio/audio_mcompand_options.mbt`。

**命令行语法（本项目定的，未经确认）**：参数串里的逗号写成英文分号，因为滤镜链用逗号分隔滤镜。例如 `mcompand=0.005;0.1 6 -47/-40;-34/-34;-17/-33 1000|0;0.025 6 -38/-31;-28/-28;-0/-25 0`。`gain`（第七项）上游不生效，这里接受并丢弃。

**第五批的坑**（细节见 §789）：

- 初始检测电平默认是线性 0，不是 0 dB；最低电平取 `segments[1]`。
- 分频器的九个系数都除以 `a0` 再平方，反馈首项是 1。
- 延迟缓冲的读写位置是频带级、所有声道共用；主循环必须是「帧（4096）→ 声道 → 频带」。
- MoonBit 的 `is` 对数组按内容比较，判断同一个缓冲要用 `physical_equal`。
- 改脚本的 `assert s.count(a) == n` 失败时整份脚本都不写入。上一批有一处就是这样静默丢失的；**改完要回读文件确认落地**。
- `String::replace(old=~,new=~)` 只替换第一处；要全换用 `split` 加 `join`。
- 测试里几个向量共用的辅助函数要逐项核对参数，别复制邻组的。

**更正第四批**：`adynamicequalizer` 的精度规则（移出 `pcm_keeps_sample_format`、biquad 判定里按 `volume`、`biquads=false`）到本批才全部落地；`lowpass,adynamicequalizer` 现在逐字节一致，已知差异是 11 条 1 LSB，不是 §788 写的 13 条。

**第五批结果**：`scratch/small_fx/` 212 条命令行 188 条一致（24 条已知 1 LSB 差异）；向量 47 组全过；`cmd/decode-audio` wasm-gc 99/99。

**剩余候选**：`anlms`、`anlmf`、`aap` 是双输入（主信号 + 期望信号），交接清单原先记成单输入是错的；`aiir`（1575 行，单输入）。`adeclick`、`adrc`、`axcorrelate` 要 FFT；`amultiply`、`axcorrelate` 是双输入。双输入可以沿用 `--sidechain` 文件机制接入（提问未获答复，同样未经确认）。
回归：`libavfilter` wasm-gc 186/186、wasm 187/187，`cmd/decode-audio` 两目标各 99/99，`libavformat` wasm-gc 1386/1386；署名检查 88 个文件。

### 第六批：anlms/anlmf（§790）

- 新增 `libavfilter/audio_anlms.mbt`、`libavfilter/audio_anlms_vectors_test.mbt`、`cmd/decode-audio/audio_anlms_options.mbt`。`anlms`/`anlmf` 的期望信号走 `--sidechain 文件`（未经确认）。
- 双输入对拍用 `scratch/small_fx/chains2.txt`、`gen2.sh`（docker）、`compare2.py`，16 条全部逐字节一致。期望信号由 `scratch/small_fx/make_desired.py` 生成。
- 排查时踩的坑，改这个滤镜前先看：参考二进制的游标顺序与磁盘模板不同（以二进制为准）；x86 走 FMA 汇编，软件 fma 在本文件里；`out_mode=e` 返回估计值；参考的 `precision=double` 实际是单精度。细节见 `doc/PORTING_HISTORY.md` §790。
- 下一批候选：`aap`（双输入，同样走 `--sidechain`）、`aiir`。


### 第七批：aiir（§792，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `aiir` | `af_aiir.c` | `audio_aiir.mbt` | 用户系数 IIR：全部系数格式 × 处理方式 × 精度；响应绘图是视频，CLI 拒绝 |

命令行解析在新文件 `cmd/decode-audio/audio_aiir_options.mbt`；`libavfilter` 对 `moonbitlang/core/string` 的导入是这一批加的（系数串在库里按声道数解析，不能用 PcmEdit 预解析）。

**这一批的坑**（细节见 §792）：

- 实系数零极点在配对搜索里先和自己配上（0 == -0），每节带一个原点配对，多出的极点/零点静默丢弃——参考 verbose 日志证实是上游行为，别当 bug 修。
- 传输函数格式的增益双重应用（烘焙 + 运行时），串行/并行每节运行时都乘 `og*g`。
- 并行最后的 FIR/干混循环无削波：int32 越界走 `cvttsd2si` 的 indefinite（INT32_MIN），int16 经 64 位寄存器截低 16 位（回绕）。取证方法：溢出系数链 `z=1+0i 0.5+0i:p=0.3+0i 0.2+0i:r=p:e=i16/i32`。
- 串行是原地帧语义：每段读上一段的量化输出，量化输入是级联起点。
- solve 的矩阵「延迟列偏移一位」（memcpy 块内偏移是 length 不是 n），照抄别「修正」。
- FFmpeg 位置参数按不同 offset 的选项填，别名不占槽；具名参数后拒绝位置参数。
- `serial2parallel` 的 FIR 值是每声道的 `y[0]`，别做成每节。
- MoonBit：`0..<n - 1` 这类范围要括号（这批踩了两次）；同一文件追加测试块后 Edit 工具会因文件状态过期拒绝，重读再改。

**第七批结果**：`scratch/aiir_fx/` 42 条链 41 条逐字节一致；已知差异 1 条（`aiir,aresample=22050`，44×1 LSB，恒等 aiir 复现——重采样类，同 §791）。向量 16 组全过；`libavfilter` wasm-gc 199/199、wasm 200/200，`cmd/decode-audio` 两目标各 108/108，`libavformat` wasm-gc 1386/1386；署名检查 89 个文件。

**第八批候选**：`amultiply`、`axcorrelate`（双输入，`--sidechain` 方式，见 chains2.txt 套件）；多输出 `channelsplit`、`acrossover` 与统计类 `astats`、`volumedetect`、`asdr`、`drmeter` 需先定命令行设计；FFT 家族（surround、afftdn、afir 等）需先确认仓库有无可对齐 `av_tx` 的浮点 FFT。`aap` 在工作区有上一会话留下的半成品（`libavfilter/audio_aap.mbt`，核心函数已修好四处缺陷：delay 双写、perm/rows 每采样重置、mu/delta/tol 无条件 float 收窄），尚无对拍/接线/测试，接手时从对拍开始。

### 第八批：amultiply、axcorrelate（§793，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `amultiply` | `af_amultiply.c` | `audio_multiply.mbt` | 双输入逐采样相乘，float 路径乘积收窄 |
| `axcorrelate` | `af_axcorrelate.c` | `audio_axcorrelate.mbt` | 滑窗皮尔逊相关三算法，**不需要 FFT**（清单记错了） |

命令行解析在新文件 `cmd/decode-audio/audio_sidechain_fx_options.mbt`；两者的第二个输入走 `--sidechain`，精度由协商结果决定（协商触发条件与登记表已加这两项）。

**这一批的坑**：

- 参考的 activate 帧消费循环带 `!s->eof`：输入 0 EOF 后输入 1 队列里的帧**永远不消费**，axcorrelate 输出比输入短，差值随帧交错时序变（-2184、-6280…）；EOF「静音」帧是未初始化内存，最后 size 个窗口读堆上旧字节。这两个都是参考的框架缺陷，对拍差异全部落在这里（窗外逐字节一致），不要试图照抄。
- MoonBit 裸数组字面量里 `i => arr[i]` 会把元素类型反推错一层；向量文件用扁平数组（small_fx 形状）绕开。单测里的嵌套字面量加 `Array[Array[Double]]` 注解。
- heredoc 里 `\` 被吃导致 Python 替换静默失败——这批又踩了两次，改文件一律 Edit 工具或先跑 `assert ... == 1`。
- 向量生成器 axcorrelate 只保留前 N−size 个样本（参考尾窗读垃圾）；mul/xcor 的裸调用在参考里协商出 fltp，库调用要 `single_precision=true`。
- axcorrelate 的 float 路径相关值是 1±1ulp，单测别断言精确 1.0；assert_eq 的 diff 输出 `-x +y` 的减号不是负数。

**第八批结果**：`scratch/multiply_fx/` 15 条链 10 条逐字节一致，5 条为参考缺陷类（窗口外一致）；向量 5 组全过；`libavfilter` wasm-gc 205/205、wasm 206/206，`cmd/decode-audio` 两目标各 110/110。

**第九批候选**：多输出 `channelsplit`、`acrossover` 与统计类 `astats`、`volumedetect`、`asdr`、`drmeter` 要先定命令行设计；FFT 家族先确认仓库有无可对齐 `av_tx` 的浮点实现。`aap` 半成品仍在工作区（见第七批末尾）。

### 第九批：aap（§794，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `aap` | `af_aap.c` + `aap_template.c` | `audio_aap.mbt` | 仿射投影自适应滤波，双输入 `--sidechain`，precision auto/float/double 按协商分派 |

**本批最重要的坑——上游的隐藏持久状态**：`lup_decompose` 每采样重置置换数组 `P`，但 `FFSWAP(ftype*, MA[i], MA[imax])` 交换的是通道级持久的行指针数组 `tmpmp`，**从不恢复**。首个主元交换之后所有后续采样的消元都沿用交换过的行序。移植时把行序也当每采样重置就会从第一个交换点起分歧（默认链第 151 采样）。修复：`rows` 提升为通道级状态，初始化一次 identity，之后跨采样保持。

**取证方法论（可复用）**：镜像里有 gcc/make/nasm 和 `/tmp/ffmpeg-9.0.3.tar.gz`——`--disable-everything` 加最小 demuxer/muxer/filter 集合几分钟就能重建一个与参考二进制逐位一致的 ffmpeg（先验证再插桩）。给 `aap_template.c` 加逐采样 fprintf 落盘内部状态，与 numpy 模型逐字段对比，一次定位。注意：tarball 无顶层目录，要解压进独立目录；并发容器别共享同一份日志文件；OOM 用 `-j4` 避免。

**其他**：模板探针必须完整复刻算法（漏掉 LU 消元制造过「n=2 就分歧」的假象）；CAF 块头 12 字节步进、data 载荷前有 4 字节编辑计数；`aap=8:2:0.5` 位置参数与具名形式逐字节相同。

**第九批结果**：`scratch/aap_fx/` 13 条链全部逐字节一致（含此前分歧的 projection≥2 与 double 路径）；f32 原始输出 88200 采样 0 差异；向量 6 组全过；`libavfilter` 210/210、`cmd/decode-audio` 112/112。

**下一批候选**：多输出 `channelsplit`、`acrossover` 与统计类 `astats`、`volumedetect`、`asdr`、`drmeter` 要先定命令行设计；FFT 家族先确认仓库有无可对齐 `av_tx` 的浮点实现。

### FFT 家族调研结论（2026-12-12，aap 批内完成）

**调度事实**：docker 宿主 CPU 有 avx2+fma（无 avx512f），n9.0.3 的 `av_tx` 浮点 FFT 派发 **AVX2 汇编**路径（`libavutil/x86/tx_float.asm`：fft2/4/8/16/32 codelet、split-radix `fft_sr_avx2`、`fft15` PFA、`mdct_inv`，约 1900 行 x86asm，YMM 16 寄存器 + FMA + 栈临时）。`-cpuflags 0` 可以强制走通用 C 路径，实测 afftdn 两种模式输出不同（byte 103 起）。

**涉及的滤镜**（约 10 个）：afftdn、afir、surround、afftfilt、firequalizer、anequalizer、superequalizer、aspectralstats、dialoguenhance、headphone 全部经 `av_tx`（float FFT/RDFT）；afwtdn 是小波（无 FFT）。共享同一套 av_tx，仿刻一次全家受益。atempo 虽也用 av_tx，但其 FFT 结果只进峰值 argmax（整数决策），本实现用普通 radix-2 double 已通过，不受影响。

**三条路线**：
1. **AVX2 全仿刻**（唯一保住「与默认参考逐字节一致」基线的路线）：把 tx_float.asm 的 YMM 车道运算用 anlms_fma_float 同款软件 FMA 复刻，按变换尺寸对拍验证。工作量约 2～4 个会话，风险在车道置换细节；验证工具建议 afftfilt/firequalizer（输出直接暴露 FFT/IFFT 结果）。
2. **通用 C 路径仿刻**：对拍套件统一给参考加 `-cpuflags 0`，仿刻 tx.c 的顺序 float 算术（成本约 1 个会话）。代价：与默认构建的真实输出有可见级差异，是一个新的、明示的差异类。
3. **不做/近似移植**：按其他批次的「已知差异类」记录。

倾向路线 1（保基线），先 fft_sr_avx2 + codelet，再逐滤镜。**尚未决定，留待下一批选型**。

### 第十批：arls（§795，2026-12-12）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `arls` | `af_arls.c` + `arls_template.c` | `audio_arls.mbt` | 递归最小二乘，双输入 `--sidechain`，逆协方差 RLS 递推，precision 同 aap |

**本批要点**：上游 FIR 游标从 `kernel_size-1` 起步但回绕阈值是 `order-1`，order<kernel_size 时首采样 memcpy 从系数缓冲区前方（零页）读入——负索引按 0 复刻。协方差按 kernel_size² 分配、只用 order²。对拍 13/13 一次全绿（aap 批的行指针纪律直接受益）。gen2.sh 被容器超时打断会留残缺参考 wav（长度为奇数，numpy reshape 报错）——先重生成再查移植。

**第十批结果**：`scratch/arls_fx/` 13 条链全部逐字节一致；向量 6 组全过；`libavfilter` wasm 214/214、wasm-gc 213/213，`cmd/decode-audio` 两目标各 114/114；警告 260 不变。

**下一批候选**：多输出 `channelsplit`/`acrossover`（CLI 后缀展开设计已按推荐记录，未获用户确认）与统计类 `astats`/`volumedetect`/`asdr`/`drmeter`/`silencedetect`/`ashowinfo`（照抄上游 stderr 格式，同样未确认）；FFT 家族选型（调研结论见上）；杂项 `hdcd`、`replaygain`。

### 第十一批：hdcd（§796，2026-12-12）

- `hdcd` 移植完成并提交：`libavfilter/audio_hdcd.mbt`、`audio_hdcd_tables.mbt`、`cmd/decode-audio/audio_hdcd_options.mbt`，协商收 s16/s32、出 s32。对拍 14 条链全部一致，向量 5 组，解析测试 4 个；回归 libavfilter wasm 217 / wasm-gc 216，decode-audio 118，警告 260。
- 复现：`python -I scratch/hdcd_fx/gen_input.py` 合成输入，`MSYS_NO_PATHCONV=1 docker run --rm --entrypoint bash -v "D:/project/moonbit:/work" ffmpeg-903-ref:n9.0.3 -c "$(cat scratch/hdcd_fx/gen.sh)"` 生成参考，`python -I scratch/hdcd_fx/compare.py` 对拍。`model.py` 是检测器的纯 Python 模型，`sched.py` 打印字边界日程，移植类比特流滤波器时先用它定位分歧。
- 下一步不变：多输出 channelsplit/acrossover、统计类、FFT 家族、replaygain，前三种的命令行设计仍等尧哥确认（见「下一片」与 FFT 调研小节）。

### 第十二批：统计类起步，volumedetect（§797，2026-12-12）

- 设计（未获确认，按推荐执行并已落地）：统计行按上游格式写 stderr，前缀 `[Parsed_<名字>]`；攒行的入口是 `cmd/decode-audio/pcm_stat.mbt` 的 `pcm_stat_log`。`cmd/decode-audio/pcm_fixed.mbt` 是 C 的 `%.*f`。
- §798（2026-12-13）：`asdr`/`asisdr`/`apsnr` 完成并提交，`pcm_general`（C 的 `%g`）在 `pcm_fixed.mbt`；对拍用 `python scratch/vd/cmp_sdr.py 文件 副文件 度量 …`。§799（2026-12-13）：`drmeter` 完成并提交，对拍用 `python scratch/vd/cmp_dr.py 文件 length …`。参考二进制的构建树在镜像内的 `/opt/src`，要插桩就在那里改源码后 `make -j8 ffmpeg`（详见 §799）。§800（2026-12-13）：`astats` 完成并提交，对拍用 `python scratch/vd/cmp_astats.py 文件 链 …`。它依赖输入格式，所以进了格式协商；顺带修了 `pcm_fixed` 的三个范围 bug（详见 §800），以后用 `%f` 打大数不会再卡死。`metadata=1`、`reset≠0` 报错。§801（2026-12-13）：`ashowinfo` 完成并提交，对拍用 `python scratch/vd/cmp_asi.py 文件 链 …`。分帧规则（只做 PCM 源，WAV `采样率/10` 取 2 的幂、CAF 4096 字节）是没有得到确认的设计决定，压缩源和其它容器报错；CAF 那条只有一个文件的观测支持（详见 §801）。§802（2026-12-13）：`replaygain` 完成并提交，对拍用 `python scratch/vd/cmp_rg.py 文件 链 …`。统计类到此做完。不依赖 FFT、多输出、外部库的音频滤镜已全部做完（`amix` 早已移植，走 `--mix` 加 `--amix`；mp3 输入与参考的差异来自项目定点 MP3 解码器，是既有设计）；§803（2026-12-13）：修了共用取整函数对负数舍错的老 bug（`biquad_lrint` 等，魔数改成 2^52 + 2^51），§797 留下的 `volume=0.001,volumedetect` 差异随之消失；以后写「加魔数」取整用 6755399441055744.0。§804（2026-12-13）：`channelsplit` 完成并提交，对拍用 `python scratch/vd/cmp_cs.py 文件 链 …`。它是多输出，必须放在链最后并带 `--output`，每路写一个文件、文件名加声道名；这个命令行设计仍是未经确认的推荐方案。留了 4 条已知差异（f64 源、u8 混音、自定义顺序布局的混音、`volumedetect` 不量化样本），根因都没追到底，详见 §804。§805（2026-12-13）：`acrossover` 完成并提交，对拍用 `python scratch/vd/cmp_xo.py 文件 链 …`；多输出必须放链尾、带 `--output`、文件名加序号的设计仍是未经确认的推荐方案。做这片时发现两个对拍脚本都有「这边零输出时参考必然失败」的漏洞，已修并更正了 §804 的记录（channelsplit 实际是 49 组里 9 组差异，新查出 5 组）。新查出的根因级问题：MoonBit 的 `@math.cos` 不是正确舍入的，双精度系数会差最后一位（详见 §805）。§806（2026-12-13）：`sin`、`cos`、`exp` 按 glibc 2.43 移植成和参考逐位相同（`libavutil/glibc_math.mbt`，接口 `av_sin`、`av_cos`、`av_exp`，各包已接入），§805 说的 `@math.cos` 问题解决了。§807（2026-12-13）：`pow`、`log`、`log10`、`tan`、`atan2`、`hypot` 也移植成和参考逐位相同（接口 `av_pow`、`av_log`、`av_log10`、`av_tan`、`av_atan2`、`av_hypot`，`libavfilter` 和 `cmd/decode-audio` 已接入）。§808（2026-12-13）：`atan`、`log2`、`cbrt`、`asin`、`acos`、`sinh`、`tanh` 也移植成逐位相同（接口 `av_atan`、`av_log2_double`、`av_cbrt`、`av_asin`、`av_acos`、`av_sinh`、`av_tanh`、`av_expm1`），`libavfilter` 的 28 处调用已接入，音频滤镜用到的双精度数学函数现在全部和参考逐位相同。对拍时顺带看到三处和数学函数无关的旧差异：§809（2026-12-14）修了前两处——`afade` 现在按采样格式计算（s16/s32 向零截断、float 舍入），WAV 写入器的扩展头规则照上游 `ff_put_wav_header` 重写（单/立体声写普通头，采样率大于 48000 或整数宽于 16 位写扩展头，无布局的流补默认布局）；`asoftclip` 及 `small_fx` 里那 24 条 1 LSB 旧差异已在 §810（2026-12-14）全部清零：移植了 12 个单精度函数（`av_sinf`/`av_cosf`/`av_tanf`/`av_atanf`/`av_tanhf`/`av_expf`/`av_exp2f`/`av_logf`/`av_log2f`/`av_log10f`/`av_powf`/`av_erff`，`libavutil/glibc_math_f32.mbt`），接入 `acontrast`、`afreqshift`、`adynamicequalizer`（含 `ADynEq` 协商修复与 `ff_exp10f` 收窄）和 `asoftclip` 单精度路径；`small_fx` 现 211/212 逐字节一致（仅剩 `ew_u8` 重采样既有差异），`cmp_fx3` 24/24、`asoftclip` 全 9 曲线 15/15 均逐字节一致（详见 §810）。新记一条已知差异：分频点不小于奈奎斯特频率时高阶 `acrossover` 与参考不同。§811（2026-12-14）：不依赖 FFT 的小波降噪 `afwtdn` 完成并提交（`libavfilter/audio_afwtdn.mbt`、`audio_afwtdn_tables.mbt`、`cmd/decode-audio/audio_afwtdn_options.mbt`，7 种小波、profile/adaptive、精确重叠相加与尾帧冲洗，docker 对拍 32/32 逐字节一致，向量 6 组、选项测试 3 个）。不依赖 FFT 与外部库的单/双输入音频滤镜已全部收齐。FFT 家族的设计仍等确认。盘点清单见 §802。§812（2026-12-14）：`anlmdn`、`anequalizer` 与 glibc `exp2`。§813（2026-12-14）：双精度 FFT/RDFT（`libavutil/tx_double.mbt`）和 `adeclick`/`adeclip` 完成但**未提交**，对拍 37 条链三项全一致，细节见 §813。下一片：其余 11 个 FFT 滤镜，先做能直接用 `AvTxDouble` 的 `afftdn`、`afir`，再用 `afftfilt` 验证 `tx_float.mbt`；对拍脚本 `scratch/vd/cmp_declick.py`（需 `cwd` 为工作树、相对路径调 wasm）。

### 第十三批：FFT 家族起步，afftdn（§814，2026-12-14）

- `afftdn` 移植完成：`libavfilter/audio_afftdn.mbt`、`audio_afftdn_vectors_test.mbt`、`cmd/decode-audio/audio_afftdn_options.mbt`（含 `pcm_filter_float`）、`audio_afftdn_options_wbtest.mbt`；协商登记 `([FltP, DblP], None)`，按协商结果选单双精度。**未提交**，提交前 `git status` 看一眼还有没有别的会话留下的改动。
- 对拍：`python scratch/vd/cmp_afftdn.py <输入 wav> <链> …`（输入在 `scratch/audio_fx/fdn_*.wav`，`scratch/afftdn_fx/gen.py` 生成；f64 副本用 docker 里的 ffmpeg 转）。64 条链里 63 条音频一致，剩下 1 条是「afftdn 后接 biquad」的旧差异（见下）；日志只差前缀写法（和别的滤镜一样）。链清单在 `scratch/afftdn_fx/chains.txt`。单精度路径按 f32 位比对可以用 `scratch/afftdn_fx/cmp32.py`。
- 这次踩的坑：单精度输出模式 `o`/`n` 要收窄到 float；float 选项的范围检查在收窄之前；`--format caf_f64le` 只是输出格式，不改变滤镜跑的精度（f64 输入才走双精度）；docker 没开时先启动 Docker Desktop；对拍脚本要先删旧输出文件。
- 下一片：`afir`（双精度用 `AvTxDouble`），再用 `afftfilt` 验证 `tx_float` 的复数 FFT；其余 FFT 滤镜的清单见 `doc/PORTING_HISTORY.md` §814。待查的旧差异：`afftdn`/`anlmdn` 后面接 biquad 会和参考差零星 1 LSB（推测是参考按 `sample_advance` 长的帧交给 biquad，命令行整段处理），详见 §814。

### 第十四批：分区卷积 afir（§815，2026-12-15）

- `afir` 移植完成：`libavfilter/audio_afir.mbt`、`audio_afir_vectors_test.mbt`、`libavutil/tx_scale_wbtest.mbt`、`cmd/decode-audio/audio_afir_options.mbt`、`audio_afir_options_wbtest.mbt`；协商登记 `([FltP, DblP], None)`；`audio_remap.mbt` 新增 `RematrixDomain::Double`。**未提交**（和第十三批的 afftdn 一起在工作树里），提交前 `git status` 看一眼还有没有别的会话留下的改动。
- 对拍：`python scratch/vd/cmp_afir.py <主输入 wav> <脉冲响应 wav> <链> …` 三项一组（参考用 `filter_complex`，命令行用 `--sidechain`），输入在 `scratch/audio_fx/af_*.wav`（`scratch/afir_fx/gen.py` 生成）。约 60 条链全部逐位一致；唯一已知差异是「f64 脉冲响应 + 采样率不同 + 单精度」，根因是 `resample_to` 没有双精度路径，详见 §815。
- 这次踩的坑：`av_log2` 和第一段分区数上限各写错一次，现象都是「只有多段分区时差 float 末位」，用只有前 64 抽头非零的脉冲响应隔离出来的；单声道脉冲响应上混后如果还要重采样，顺序是先混后重采样；`moon fmt` 会动整个模块，处理办法见 §815。
- 下一片：`afftfilt`（验证 `tx_float` 的复数 FFT），其余 FFT 滤镜清单见 §815。待查的旧差异不变：`afftdn`/`anlmdn` 后接 biquad 差零星 1 LSB（§814）。
