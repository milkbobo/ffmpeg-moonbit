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

### 第十五批：表达式求值、窗函数与 afftfilt（§816，2026-12-15）

| 内容 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| 表达式求值 | `libavutil/eval.c` + `sfc64.h` | `libavutil/eval.mbt` | `av_expr_parse`/`AvExpr::eval`；`st`/`ld`/`random`/`print` 状态，`av_strtod`；204 组参考向量 |
| 窗函数 | `libavfilter/window_func.h` | `libavfilter/window_func.mbt` | 21 种窗与默认重叠，126 组向量逐位一致 |
| `afftfilt` | `af_afftfilt.c` | `libavfilter/audio_afftfilt.mbt` | 单精度 `AvTxFloat` 复数 FFT 的加窗 STFT + 表达式频谱变换 |

命令行解析在 `cmd/decode-audio/audio_afftfilt_options.mbt`；`AFftFilt` 接入 `audio_sample_edits.mbt`，协商登记 `([FltP], None)`；`decode_audio_parse_edits` 新增 `\,` 逗号转义。

**这一批的坑**：

- `window_func.mbt` 初版把 `2*M_PI` 写成了 `4*M_PI`（`turn(k)` 多乘 2），8 个余弦窗全错；修好后 126 组向量全过。
- 参考的 `ff_filter_execute` 默认按声道切片线程；跨声道 `real(x,ch)`/`imag(x,ch)` 会与先声道的逆变换竞争，默认参考两次运行输出不同。对拍加 `-filter_threads 1`，本实现按单线程顺序处理，与该模式逐位一致。
- `afftfilt` 的 `pts` 是帧首的零基样本位置；尾帧 `nb_samples` 更短但窗/缓冲仍按 `hop_size` 前进，只输出前 `nb_samples` 个样本。
- `win_size` 只支持 2 的幂（`AvTxFloat` 的上限）；上游还接受 48/100/1000/1001 等合成长度，这里返回 `Err`，README 已注明。
- `imag` 的默认值是独立的 `"im"`，不是由 `real` 推导；`|` 用 `av_strtok` 语义（连续分隔符合并、空记号跳过、不足声道沿用最后一个）。
- `overlap=1` 取窗口的默认重叠；`hop_size` 是单精度乘积截断（如 blackman 128 → 43）。
- `eval_wbtest.mbt` 的三条错误消息原本漏了 `const_names=["x"]`，修成与上游一致的诊断。

**对拍**：`scratch/vd/cmp_afftfilt.py`（链清单 `scratch/afftfilt_fx/chains.txt`）27 条链的 s16 WAV 与 f64 全部逐位一致；向量由 `scratch/afftfilt_fx/gen_afftfilt_vec.py` 生成。

**结果**：`libavutil` wasm 424 / wasm-gc 414，`libavfilter` wasm 417 / wasm-gc 416，`cmd/decode-audio` 两目标各 169，`libswresample` wasm-gc 25，`libavformat` wasm-gc 1429；`moon check` 两目标 0 错误；`check_port_notices.py` 通过 106 个文件。

**下一片**：剩余 9 个 FFT 滤镜 `adrc`、`apsyclip`、`arnndn`、`aspectralstats`、`firequalizer`、`superequalizer`、`surround`、`dialoguenhance`、`headphone`；合成长度 FFT 仍是共同缺口。

### 第十六批：adrc（§817，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `adrc` | `af_adrc.c` | `libavfilter/audio_adrc.mbt` | 单精度 RDFT 频谱动态范围控制；窗长按采样率 256/512/1024，hop 为窗长/4 |

命令行解析 `cmd/decode-audio/audio_adrc_options.mbt`；`ADrc` 接入 `audio_sample_edits.mbt`，协商 `([FltP], None)`。

**坑**：

- 上游 `drc_channel` 对 EOF 短帧仍拷贝 `overlap` 个样本，越过 `nb_samples` 读堆，尾部 f64 两次运行不同（`fdn_8000.wav` 长度 24800，尾部 32 个采样随机）。本实现尾输入补 0，对齐长度（256 的倍数）输入逐位一致；非对齐输入只比非尾部分。
- `channels=mono` 是 FC（位 `0x4`），不是 FL。
- `ff_exp10f` 的 `M_LOG2_10` 是 double（浮点变量提升后乘，再窄化给 `exp2f`）；`f = n * fx` 是 float 乘法后再转 double；attack/release 系数按 double 计算后窄化给 `expf`。
- `sn` 是帧首零基样本偏移，`t = sn / sr`。

**结果**：`scratch/vd/cmp_adrc.py` 的 20 条对齐链（8000/44100/48000/64000/192000、单/双/5.1、表达式、channels 布局、attack/release 极值）s16 WAV 与 f64 全部逐位一致；`libavfilter` wasm 431 / wasm-gc 430，`cmd/decode-audio` 两目标各 172，`libavutil` 424/414，`libavformat` wasm-gc 1429；署名检查 108 个文件。

**下一片**：其余 8 个 FFT 滤镜 `apsyclip`、`arnndn`、`aspectralstats`、`firequalizer`、`superequalizer`、`surround`、`dialoguenhance`、`headphone`。

### 第十七批：superequalizer（§818，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `superequalizer` | `af_superequalizer.c` | `libavfilter/audio_superequalizer.mbt` | 18 段窗化 sinc FIR，16384 点 RDFT，8191 样本分块重叠相加 |

命令行解析 `cmd/decode-audio/audio_superequalizer_options.mbt`；`SuperEqualizer` 接入 `audio_sample_edits.mbt`，协商 `([FltP], None)`。

**坑**：

- `alpha` 的常量精度：`pow(a-21, 0.4f)` 用 float 版 `0.4` 提升到 double，`.5842f * pow(...)` 是 double 乘积，`.07886f * (a-21)` 是 float 乘积，最后求和窄化为 float。
- `omega = 2*M_PI*f` 赋值给 float；`hn_lpf` 的 `n*omega*t` 全程 float 后传给 `sinf`。
- `win` 的分母先 int 相乘再转 float。
- 18 个增益对应 17 个分频点；最后一段 `upper=fs`，循环停在第一个 `upper >= fs/2` 的段，残差用该段增益。
- 默认全 1 增益是 4095 样本延迟的单位冲激；`dst` 左移时读取 `dst[i+8191]`，不要清掉整块再移。
- 位置参数允许只写前几项（其余默认 1）。

**结果**：`scratch/vd/cmp_supereq.py` 16 条链 s16 WAV 与 f64 全部逐位一致（多采样率、u8/s24/f32/f64、单/双/5.1、增益极值、位置参数、前后接 volume、短输入）；`libavfilter` wasm 436 / wasm-gc 435，`cmd/decode-audio` 两目标各 175，署名检查 110 个文件。

**下一片**：剩余 7 个 FFT 滤镜 `apsyclip`、`arnndn`、`aspectralstats`、`firequalizer`、`surround`、`dialoguenhance`、`headphone`。

### 第十八批：dialoguenhance（§819，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `dialoguenhance` | `af_dialoguenhance.c` + `dialoguenhance_template.c` | `libavfilter/audio_dialoguenhance.mbt` | 立体声→FL/FR/FC，单/双精度 RDFT 两套路径，VAD 与中心增强 |

命令行解析 `cmd/decode-audio/audio_dialoguenhance_options.mbt`；解析时自动在滤镜前插 `Remap(stereo)`，应用后输出掩码 `AV_CH_LAYOUT_3POINT0`。

**坑**：

- `center_prev` / `windowed_prev` 只拷贝 `fft_size` 个 ftype，而谱长度是 `fft_size+2`，Nyquist 那对复数在历史缓冲里恒为 0。
- 尾帧 `left_in/right_in` 左移后只覆盖 `nb_samples`，剩余尾段保留旧样本，不是清零。
- `hypotf` 与 `(float)hypot(double,double)` 逐位一致（2M 随机探针），float 路径用 `av_hypot` 后窄化。
- float 路径的 `original/enhance/voice` 选项先窄化到 float；VAD 平滑 `vad*0.1+0.9*prev` 用 double 算再窄化；EPSILON 分 FLT/DBL。
- `DialogueEnhance` 不能留在只设 `domain=Floating` 的通用匹配分支，否则到不了设置输出布局的分支，WAV `fmt ` 掩码会写成 3 而不是 7。

**结果**：`scratch/vd/cmp_dialogue.py` 15 条链 s16 WAV 与 f64 全部逐位一致（多采样率、双精度、单声道/5.1 自动转立体声、前后接 volume、尾帧）；`libavfilter` wasm 444 / wasm-gc 443，`cmd/decode-audio` 两目标各 178，署名检查 112 个文件。

**下一片**：剩余 6 个 FFT 滤镜 `apsyclip`、`arnndn`、`aspectralstats`、`firequalizer`、`surround`、`headphone`。

### 第十九批：apsyclip（§820，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `apsyclip` | `af_apsyclip.c` | `libavfilter/audio_apsyclip.mbt` | 单精度 FFT 心理声学削波：Hann 窗、掩蔽扩展表、迭代削波/限谱、自适应掩蔽曲线 |

命令行解析在 `cmd/decode-audio/audio_apsyclip_options.mbt`；`ApsyClip` 已接入 `audio_sample_edits.mbt`（枚举、解析分发、应用、`auto_formats`、`float_after`、Floating 域）和 `audio_format_negotiation.mbt`（`([FltP], None)`）。库实现与解析/接线已编译通过：`moon check` wasm/wasm-gc 0 error，新文件 0 warning。`ApsyClipTables` 已去掉不用的 `window`/`inv_window` 字段，只保留实际用于遮罩计算的表。

**当前已完成的对拍**

- 新增 `scratch/apsyclip_fx/gen_inputs.py`，生成对齐长度（长度分别为 hop 的倍数）的 `apsyclip_8000.wav`（2048 帧）、`apsyclip_64000.wav`（2048 帧）、`apsyclip_192000.wav`（4096 帧）、`apsyclip_mono.wav`（1024 帧）、`apsyclip_51.wav`（1024 帧）。
- 新增 `scratch/vd/cmp_apsyclip.py`（与 adrc/superequalizer 同一套 Docker 对拍方式，比较 16-bit WAV 与 raw f64）及 `scratch/apsyclip_fx/chains.txt`。
- `chains.txt` 的 18 条链已全部 **s16 SAME + f64 SAME**：默认、`level_in=4/8`、`clip=0.25/0.1`、`level_out=0.5`、`diff=1`、`adaptive=0/1`、`iterations=1/10/20`、`level=1`、位置参数、64000/192000 采样率、单声道/5.1、前后接 `volume`。

**关键实现细节与坑**

- 上游选项名是 `level_in`、`level_out`、`clip`、`diff`、`adaptive`、`iterations`、`level`（后两个结构字段叫 `diff_only`/`auto_level`，CLI 键名不是它们）。范围：前两个 0.015625–64（默认 1），`clip` 0.015625–1（默认 1），`adaptive` 0–1（默认 0.5），`iterations` 1–20（默认 10），`diff`/`level` 布尔默认 0；位置参数按此顺序填。
- 窗长按采样率取 `>100000 → 1024`、`>50000 → 512`、否则 256，hop = 窗长/4；`num_psy_bins` 三个分支分别取 `fft/2`、`fft/4`、`fft/8`，在当前三档窗长下都恰好是 128。
- 掩蔽曲线固定点 `(0,14),(125,14),(250,16),(500,18),(1000,20),(2000,20),(4000,20),(8000,17),(16000,14),(20000,-10)`；整数插值后 `powf(10.f, db/20.f)`。扩展表行数 `av_log2(num_psy_bins)*2`，按 octave 复用行并归一化。
- `generate_hann_window`：`0.5f * (1.f - cosf(2.f * M_PI * i / size))`；`inv_window[i] = value > 0.1f ? 1.f/value : 0.f`。
- 前向/逆向都按 `scale=1.f` 建 FFT，逆向后再显式除 `fft_size`；`r2c`/`c2r` 的奇偶搬运顺序不要改。`clip_to_window` 的 `limit` 是 `double clip_level * float window` 收窄到 float；`clip_level_inv = 1.f / double clip` 收窄到 float；`mask_curve_shift = 1.f + (shift-1.f) * double adaptive` 按 double 算后收窄；最终输出顺序是 `/1.5f` →（非 `diff`）加干声 →（`level`）乘 `clip_level_inv` → 乘 `level_out`（float 收窄）。
- 尾帧风险与 adrc 同类：上游 `psy_channel` 对 EOF 短帧仍从输入帧拷贝 `overlap` 个 float（即使 `in->nb_samples < overlap`），会越过逻辑样本读堆；本实现把缺失尾样本按 0 补齐、只输出实际 `nb_samples`。对齐输入已逐位一致，非对齐输入的参考尾部行为尚未完成对拍。

**已完成收尾**

- 参考向量：`scratch/apsyclip_fx/gen_apsyclip_vec.py` 生成 `libavfilter/audio_apsyclip_vectors_test.mbt`（12 个测试：11 组参考向量 + 拒绝用例；1024 采样立体声对齐输入，每 5 个取 1 按位比较，覆盖默认、`level_in`、`clip`、`diff`、`adaptive`、`iterations`、`level`、64000/192000）。
- 选项测试：`cmd/decode-audio/audio_apsyclip_options_wbtest.mbt` 3 个通过。
- 文档：`README.md` 音频滤镜条目、`doc/PORTING_HISTORY.md` §820、`scripts/check_port_notices.py` 两条均已补；新建两个源文件的版权/LGPL 头按条目核对通过。
- 回归（2026-12-15 实测）：`moon check` wasm 0 error / 389 warnings、wasm-gc 0 error / 425 warnings；`libavutil` wasm 424 / wasm-gc 414，`libavfilter` wasm 456 / wasm-gc 455，`cmd/decode-audio` 两目标各 181，`libswresample` wasm-gc 25，`libavformat` wasm-gc 1429，全部通过。

**遗留/注意**

- `scratch/apsyclip_fx/chains_extra.txt` 的非对齐/多格式 Docker 对拍未完成：本次后续 Docker/Python 调用被拒绝，只保留了脚本和输入生成器；参考尾帧越界读行为尚未实测。已完成的 18 条对齐链与 12 组向量全部逐位一致；实现按 adrc 同样策略把缺失尾样本补 0、只输出实际 `nb_samples`。
- 不要碰无关的 `doc/npm-lite.md`，不要 `moon fmt`；本轮改动仍未提交。

**下一片**：剩余 5 个 FFT 音频滤镜 `arnndn`（模型数据与许可核对）、`aspectralstats`、`firequalizer`、`surround`、`headphone`。

### 第二十批：aspectralstats（§821，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `aspectralstats` | `af_aspectralstats.c` + `window_func.h` | `libavfilter/audio_aspectralstats.mbt` | 单精度 FFT 逐帧计算 13 项频谱统计；CLI 只保留音频输出并按 FltP 窄化 |

命令行解析 `cmd/decode-audio/audio_aspectralstats_options.mbt`（`win_size`、`win_func`、`overlap`、`measure`，位置参数同序）；`AspectralStats` 已接入 `audio_sample_edits.mbt`（枚举、解析分发、应用、`auto_formats`、`float_after`、Floating 域）和 `audio_format_negotiation.mbt`（`([FltP], None)`）。

**要点与坑**

- 窗函数复用 `generate_window_func`；`overlap == 1` 改取窗默认重叠；`hop_size = int(win_size * (1.f - overlap))`。前向 FFT `scale=1`，频谱前 `win_size/2` 个复数乘 `1/win_size`，幅度 `hypotf` 用 `av_hypot` 后窄化。
- 13 项统计 `mean/variance/centroid/spread/skewness/kurtosis/entropy/flatness/crest/flux/slope/decrease/rolloff` 按上游公式与依赖关系逐环计算；`max_freq = sample_rate / 2`，`scale = max_freq / (win_size/2)`。
- **MoonBit 坑**：`SpectralStats` 是引用语义，结果帧入数组时必须 `aspectralstats_snapshot` 拷贝，否则所有帧都会显示最后一帧的统计（首版两帧测试因此失败）。
- 库返回帧→声道的统计数组，不返回 PCM；上游把统计写进帧 metadata，CLI 没有 metadata 通道，所以 `--af aspectralstats` 输出音频不变（但按 FltP 把样本窄化到 float），`measure` 只影响库内计算。`win_size` 非 2 的幂会被拒绝（`AvTxFloat` 缺口）。
- 解析 `measure` 的 flags 支持 `all`/`none`/名字与 `+`/`-`，默认全选。

**测试与回归**

- `libavfilter/audio_aspectralstats_test.mbt` 5 个：拒绝；矩形窗单位冲激的解析期望（mean=1/win_size、centroid=7.5、spread=sqrt(21.25)、entropy=0.625、flux=0.125、rolloff=13 等）；两帧 flux 与 40 样本尾帧；measure 位与 `overlap=1`；双声道独立。
- `cmd/decode-audio/audio_aspectralstats_options_wbtest.mbt` 3 个；`scripts/check_port_notices.py` 两条已加，两个新文件版权/LGPL 头核对通过。
- 回归：`moon check` wasm / wasm-gc 0 error（warning 389 / 425）；`libavutil` wasm 424 / wasm-gc 414，`libavfilter` wasm 461 / wasm-gc 460，`cmd/decode-audio` 两目标各 184，`libswresample` wasm-gc 25，`libavformat` wasm-gc 1429，全部通过。

**遗留/注意**

- 本轮后续 Docker/Python 调用未获批准，所以 aspectralstats 没有 Docker 参考对拍/参考向量，测试用解析公式验证；metadata 的 `%g` 文本未输出。
- 不要碰无关的 `doc/npm-lite.md`，不要 `moon fmt`；本轮改动仍未提交。

**下一片**：剩余 4 个 FFT 音频滤镜 `arnndn`（模型数据与许可核对）、`firequalizer`（可复用 `AvExpr`）、`surround`、`headphone`（需要多个 HRIR 输入，CLI 接口要先定）。

### 第二十一批：firequalizer（§822，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `firequalizer` | `af_firequalizer.c` | `libavfilter/audio_firequalizer.mbt` | 表达式增益曲线、`entry`/线性/三次插值、10 种窗、线性/最小相位 FIR、RDFT/FFT 重叠相加 |

命令行解析 `cmd/decode-audio/audio_firequalizer_options.mbt`；`Firequalizer` 已接入 `audio_sample_edits.mbt` 和 `audio_format_negotiation.mbt`（`([FltP], None)`）。

**要点与坑**

- `delay` → `fir_len=max(2*int(delay*sr)+1,3)`；`rdft_len` 从 2^4 找第一个 `2*(rdft_len-fir_len+1)>=fir_len`；`analysis_rdft_len` 从 `rdft_bits` 找 `sr <= accuracy*len`。输出比输入多 `fir_len-1` 个样本（EOF 零帧 flush，空输入不 flush）。
- `gain` 用已有 `AvExpr`（变量 `f,sr,ch,chid,chs,chlayout`；func1 `gain_interpolate`/`cubic_interpolate`）；`gain_entry` 用 func2 `entry(freq,gain)` 回调登记，最多 4096、排序/NaN 检查。
- 窗函数是 `af_firequalizer.c` 自己的 10 项枚举（`rectangular…tukey`），不要错用 `window_func.mbt` 的 21 项。
- 平增益（无 `gain_entry` 时 `gain_interpolate` 返回 0，默认 `linlog` 即 0 dB → 线性 1）解析结果是延迟 `delay_samples` 的拷贝，尾部 `fir_len-1` 个零；`delay=0` 时 `fir_len=3`、中心延迟 1。最小相位路径同一输入不延迟（卷积把输入放在 `buf[0]`，线性相位放在 `buf[center]`）。
- `scale=linlin/linlog/loglin/loglog` 影响 `xlog`（`log2(0.05*f)`）与 `ylog`（`pow(10,0.05*gain)`）；`multi=1` 逐声道生成 kernel（`ch`/`chid` 不同）；`fft2=1` 仅在非 multi 且多声道时使用，交换实虚部后两次前向 FFT 并乘 0.5。
- `fixed`/`zero_phase` 只影响帧边界/pts，`dumpfile`/`dumpscale` 只调试转储，CLI 解析接受并忽略。
- 测试用解析期望验证延迟/尾长/缩放（矩形窗/所有窗在 u=0 都为 1），`audio_firequalizer_test.mbt` 6 个，选项测试 3 个。

**回归**：`moon check` 两目标 0 error；`libavfilter` wasm 467 / wasm-gc 466，`cmd/decode-audio` 两目标各 187，其他库沿用上一轮结果。**未做**：Docker 参考对拍与向量（本轮后续外部调用未获批准），以及逐帧边界/浮点末位与参考的差异未实测。

**下一片**：剩余 3 个 FFT 音频滤镜 `surround`、`headphone`（需多个 HRIR 输入，先定 CLI 接口）、`arnndn`（模型数据与许可核对）。

### 第二十二批：surround（§823，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `surround` | `af_surround.c` | `libavfilter/audio_surround.mbt` | 单精度 RDFT STFT 上混：stereo/2.1/3.0/5.x→多声道，angle/focus、spread、LFE、重叠相加 |

命令行解析 `cmd/decode-audio/audio_surround_options.mbt`；`Surround` 已接入 `audio_sample_edits.mbt` 和 `audio_format_negotiation.mbt`（`([FltP], None)`），应用后 `mask=chl_out`。

**要点与坑**

- 输出布局白名单与上游 init 的 19 个 native 布局逐项一致；输入仅 stereo/2.1/3.0/5.0 side/5.1 side/5.1 back，后三者必须输出 7.1(0x63F)。
- 窗、hop、`win_gain` 完全按上游 `generate_window_func` + `sqrt(raw/win_size)` + `max_overlap_sum*sqrt(win_size)`；正逆 RDFT 都 `scale=1`，Hann 50% 重叠稳态重建约 0.7071（不是 1，别自行归一化）。
- 5.0 输入中心直接写入 `output[2]`，5.1 输入 LFE 直接写入 `output[3]`（不走 get_lfe/factor），适合解析测试；`lfe` 选项只影响 stereo/3.0 的 `get_lfe` 和 create_lfe 判断，5.1 直通 LFE 不受 `lfe=0` 影响。
- `level_in`/`level_out` 会先铺满所有声道，随后被默认 1 的 `*_in`/`*_out` 覆盖（上游 `set_input_levels`/`set_output_levels` 行为）。
- `smooth=1` 因 `sfactor = factor` 与不平滑等价；`allx`/`ally>=0` 在 init 时覆盖 9 个声道的 `f_x`/`f_y`。
- 命令行整段 PCM 约定：输出长度与输入相同，末尾不足 hop 补零；上游 `activate` 只消费整 hop 会丢弃余数。首个 hop 为延迟零样本。
- 非 2 的幂 `win_size` 被拒绝（`AvTxFloat` 只有幂长）；`atan2f`/`hypotf` 目前用双精度 `av_atan2`/`av_hypot` 窄化，可能与 glibc 单精度末位差 1 ulp。
- 选项解析 50 项顺序与上游一致，`chl_in`/`chl_out` 支持布局名、`FL+FR`、掩码、`Nc`。

**测试与回归**

- `libavfilter/audio_surround_test.mbt` 10 个；`cmd/decode-audio/audio_surround_options_wbtest.mbt` 3 个；`scripts/check_port_notices.py` 新增两条（共 116 个文件）。
- 回归：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 477 / wasm-gc 476，`cmd/decode-audio` 两目标各 190，其他库沿用上一轮结果（`libavutil` 424/414、`libswresample` 25、`libavformat` 1429）。

**未做**：Docker 参考对拍与参考向量（本轮后续外部调用未获批准）；帧边界/pts 未建模。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。

**下一片**：剩余 2 个 FFT 音频滤镜：`headphone`（需多个 HRIR 输入，先定 CLI 接口）、`arnndn`（模型数据与许可核对）。

### 第二十三批：headphone（§824，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `headphone` | `af_headphone.c` | `libavfilter/audio_headphone.mbt` | HRIR 双耳空间化，时域 FMA3 点积或频域单精度 FFT 卷积，输出 stereo |

命令行解析 `cmd/decode-audio/audio_headphone_options.mbt`；`Headphone` 已接入 `audio_sample_edits.mbt` 和 `audio_format_negotiation.mbt`（`([Flt], None)`），应用后 `mask=stereo`。`--sidechain FILE` 现在可重复，headphone 占用全部 `--sidechain` 作为 HRIR 流（`decode_audio_apply_edits` 新增 `sidechains~`，单 `sidechain~` 保持兼容）。

**要点与坑**

- `map` 必填；`stereo` 模式按 `map` 有效唯一项数量要求同样多的 2 声道 HRIR 流，`multich` 模式要求单个至少 `2*输入声道` 的流；非法/重复 map 名跳过（上游 parse_map 行为）。
- 默认增益含 `-3*nb_input_channels` dB：单声道 `gain_lin=10^(-3/20)`，立体声 `10^(-6/20)`；LFE 声道不走 HRIR，直接加 `src * expf((gain-3*nb_in+lfe_gain)/20*ln10)`。
- `air_len`、`buffer_length`、`n_fft` 都是严格大于参数的 2 的幂（`1 << (32 - clz(x))` 语义），例如 `ir_len=1024` 得 `air_len=2048`、`buffer_length=4096`；默认 `size=1024`、`ir_len=1024` 得 `n_fft=4096`。
- 时域 `scalarproduct_float` 在参考 x86-64 上走 FMA3：直接复用 `anlms_product_float`，长度必须 `FFALIGN(ir_len,32)`；HRIR 在时域反序存放，频域保持原序。
- 频域环形缓冲每帧先取 `min(ir_len, nb_samples)` 个旧尾并清零，帧尾 `ir_len-1` 个样本按 `wr` 写回；`wr` 每帧只按读取数量前进（不是简单按 `size`），否则跨帧卷积会错位。
- CLI 集成：HRIR 流经 `track.resample_to(rate)` 转到主输入当前采样率；`Headphone` 在 domain/mask 分支同时设 `Floating` 与 `mask=0x3`。
- 命令行整段 PCM 约定：输出长度与输入相同，末尾不足 `size` 的帧按实际长度处理；上游 `activate` 只消费整 `size` 帧会丢弃余数。
- FFT 长度受 `AvTxFloat` 限制 ≤131072；`hrir=stereo` 的 HRIR 文件不是 2 声道时报错（未自动重混）；帧边界/pts 未建模。

**测试与回归**

- `libavfilter/audio_headphone_test.mbt` 8 个；`cmd/decode-audio/audio_headphone_options_wbtest.mbt` 4 个；`scripts/check_port_notices.py` 新增两条（共 118 个文件）。
- 回归：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 485 / wasm-gc 484，`cmd/decode-audio` 两目标各 194，其他库沿用上一轮结果。

**未做**：Docker 参考对拍与参考向量（本轮外部调用未获批准）；帧边界/pts 未建模。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。

**下一片**：剩余 1 个 FFT 音频滤镜：`arnndn`（RNN 模型数据与许可核对）。

### 第二十四批：arnndn（§825，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `arnndn` | `af_arnndn.c` | `libavfilter/audio_arnndn.mbt` | RNNoise 语音降噪：模型文件解析、Dense/GRU 推理、960 点 FFT 谱处理与重叠相加 |

命令行解析 `cmd/decode-audio/audio_arnndn_options.mbt`；`ARnndn` 已接入 `audio_sample_edits.mbt` 和 `audio_format_negotiation.mbt`（`([FltP], None)`），解析时自动在滤镜前插入 `Resample(48000)`。

**要点与坑**

- 模型文本格式 `rnnoise-nu model file version 1`，层顺序 input_dense → vad_gru → noise_gru → denoise_gru → denoise_output → vad_output；GRU 文件顺序是 k(input)、gate、j(neuron)，存储按 `j*3*FFALIGN(nb_inputs,4) + gate*FFALIGN(nb_inputs,4) + k`（循环权重同理用 FFALIGN(nb_neurons,4)）；别按自然矩阵顺序读。
- `vad_output.nb_neurons` 必须为 1；激活 1=sigmoid、2=relu、其他=tanh；tansig 表必须 201 项（本轮测试发现少 1 项导致索引越界，已补齐；前 189 项与上游逐个一致，之后是 11 个 1.0）。
- `tansig_approx` 的 `!(x<8)`/`!(x>-8)` 守卫在 NaN 时返回 1/-1（上游原样行为），不要“修正”为 isnan→0。
- FRAME_SIZE=480；960 点 FFT 未归一化、逆变换显式除 960；`fft960` 按 N=15×64 分解，样本索引 n=n1+15*n2、输出 k=k2+64*k1，先乘 twiddle `-2π*n1*k2/960` 再 15 点 DFT。`forward_transform` 只输出 0..480 频点，逆变换镜像 481..959（`960-i` 共轭）。
- `scalarproduct_float` 复刻 x86-64 FMA3 汇编（8 通道累加+尾部 16/8/4 处理）；GRU 的 `input_weights` 用 `FFALIGN(nb_inputs,4)` 长度，recurrent 用 `FFALIGN(nb_neurons,4)`，state 需零填充到至少该长度。
- 特征：`Ly=log10f(0.01+Ex)` 后按 `FFMAX(logMax-7, FFMAX(follow-1.5, Ly))` 做 double/float 混合语义（C 中 `1.5`、`7`、`0.001`、`1e-8` 字面量提升规则要保留）；`pitch_filter` 的 `r`、归一化除法的 double 提升按 C 源码保留。能量 E<0.04 时清 42 维特征并跳过 RNN，但 pitch/last_period 状态已更新。
- `mix` 的 `imix=1-max(mix,0)`，`mix=0` 时输出严格等于延迟 480 样本的输入（测试以此验证截断/历史更新）；`history` 每帧从原始输入更新，不是处理后的输出。
- CLI 只接受 48000 Hz（上游 query_formats 仅 FLTP/48000），解析时在 `ARnndn` 前插 `Resample(48000)`；应用分支在 `@fs.read_file_to_string` 失败时报错；domain 设 Floating、协商 `([FltP], None)`、不改声道掩码。

**测试与回归**

- `libavfilter/audio_arnndn_test.mbt` 3 个 + `audio_arnndn_wbtest.mbt` 5 个；`cmd/decode-audio/audio_arnndn_options_wbtest.mbt` 3 个；`scripts/check_port_notices.py` 新增两条（共 120 个文件）。
- 回归：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 493 / wasm-gc 492，`cmd/decode-audio` 两目标各 197，其他库沿用上一轮结果（`libavutil` 424/414、`libswresample` 25、`libavformat` 1429）。

**未做**：Docker 参考对拍与参考向量（本轮外部调用未获批准）；模型文件不随仓库分发，测试只用测试内合成模型；自写 FFT 与 av_tx 未逐位对拍；帧边界/pts、disabled/时间线未建模。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。

**结项**：范围内全部音频滤镜（含最后一个 `arnndn`）已迁移完成；剩下 7 个外部库滤镜 `asr`、`bs2b`、`sofalizer`、`ladspa`、`lv2`、`rubberband`、`whisper` 明确不做。

### 第二十五批补漏：tiltshelf、通用 biquad、aeval（§826，2026-12-15）

| 滤镜 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `tiltshelf` | `af_biquads.c` | `libavfilter/audio_pass_filter.mbt` | 低/高对称倾斜搁架，复用 low-shelf 边缘并除以 `A` |
| `biquad` | `af_biquads.c` | `libavfilter/audio_pass_filter.mbt` | 直接给定 `a0..b2` 的通用二阶 IIR，支持全部 transform |
| `aeval` | `aeval.c` | `libavfilter/audio_aeval.mbt` | 用 `av_expr` 按表达式逐样本/逐输出声道改写音频，支持 `val(ch)` |

§825 的清单是按 99 个 `af_*.c` 文件清的，漏了 `af_biquads.c` 里的 `tiltshelf` 和通用 `biquad`，以及不在 `af_*.c` 里的 `aeval.c`；本批对照 `allfilters.c` 的 141 个 `ff_af_*` 注册项补齐。

**要点与坑**

- `tiltshelf` 的 `gain` 在 `config_filter` 里先翻倍得到外层 `A=10^(g/20)`（一阶分支内层又是 `A^2`），归一化之后再单独把 `b0..b2` 除以 `A`。顺序不能反：先除再 `normalize` 会把归一化因子也带进 `A`。
- `tiltshelf` 走 `zdf` 时用的是 `convert_dir2zdf` 的公式：`A=10^(g/20)`、`m` 带 `/A`，但 `quality` 的 `A` 取自原始 `s->gain/40`（`convert_width2qfactor`），和直接形式里用外层 `A` 算 slope 宽度不同。
- 通用 `biquad` 的 `zdf` 也特殊：上游 `config_filter` 先把系数按 `a0` 归一化，但 `convert_dir2zdf` 的 `case biquad` 又从原始 `oa/ob` 覆盖回去，所以 `zdf` 直接用原始 `a0..b2`，既不受 `a0` 归一化也不受 `normalize` 影响；其余 transform 用归一化后的系数。
- `aeval` 的 `val(ch)` 是 `FFMIN((unsigned)(int)ch, nb_in_channels-1)`：先向零截断再转无符号；`-0.5` 截成 0（返回声道 0），`-1.5` 截成负再转无符号变成巨大值（落到最后一个输入声道）；NaN/±inf 同样落到最后一个声道。
- `aeval` 的表达式少于目标声道数时重复最后一个表达式（每个重复项是独立的 `AvExpr`，各自保留 `st`/`ld`/`random` 状态）；多于目标声道数时报错。`same` 的目标声道数是输入声道数，省略布局时是表达式数量并取默认布局。
- CLI 的 `Aeval` 分支直接更新外层 `mask`（输出布局可变），domain 设 Floating；`pcm_edit_formats` 登记 `([DblP], None)` 否则 `biquad` 自动精度协商遇到 `aeval` 会选错格式。
- 非 `af_*.c` 剩余类已分类：`acrossfade`→`--crossfade`、`silencedetect`→`--silencedetect`、`ebur128`→`--loudness`；`asplit`/`ainterleave` 多输入输出，`f_*.c`/`setpts`/`settb`/`split` 等是框架/时间/元数据类；外部库 7 个不做。

**测试与回归**

- `libavfilter/audio_aeval_test.mbt` 3 个；`audio_pass_filter_test.mbt` 追加 2 个；`cmd/decode-audio/audio_aeval_options_wbtest.mbt` 3 个；`audio_pass_options_wbtest.mbt` 追加 3 个；`scripts/check_port_notices.py` 新增两条（共 122 个文件）。
- 回归：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 498 / wasm-gc 497，`cmd/decode-audio` 两目标各 203；其他库沿用上一轮结果。

**未做**：Docker 参考对拍与参考向量（本轮外部调用未获批准）；`aeval` 帧 pts 边界与重复声道自定义布局未建模；raw biquad 非有限系数本实现返回错误而非产出 NaN。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。

### 第二十六批：acrossfade、silencedetect 滤镜（§827，2026-12-15）

| 滤镜名 | 上游 | 代码 | 要点 |
| --- | --- | --- | --- |
| `acrossfade` | `af_afade.c` | `libavfilter/audio_fades.mbt` 的 `audio_acrossfade` | 多输入整段 PCM 交叉淡化，复用 fade 曲线与两输入 `audio_crossfade` |
| `silencedetect` | `af_silencedetect.c` | `cmd/decode-audio/silence_detect.mbt` 的滤镜接线 | 复用 `audio_detect_silence`，只打 `silence_start`/`silence_end` 日志，音频不变 |

§826 之后只剩框架/时间/元数据类、`ebur128`/`--loudness` 与外部库；本批把这两个已有核心算法的滤镜名也接入 `decode-audio --af`。

**要点与坑**

- `audio_acrossfade` 不是简单循环调用两输入 `audio_crossfade`：上游对中段输入短于 `2*nb_samples` 时会等 EOF 后把 `queued_samples1 /= 2`，只用一半头部淡入、余下留给下一次淡出；`overlap=0` 时没有额外 `pass_samples`，中段尾部整个淡出、头部整个淡入。按 §827 的整段队列模拟实现，两输入与 `audio_crossfade` 完全一致。
- `acrossfade` 的 `nb_samples` 默认 44100 样本（不是 1 秒），`duration`（微秒，最大 60s，非 0）才按 `av_rescale(duration, rate, 1e6)` 覆盖；`inputs` 的额外输入从 `--sidechain FILE` 取，一次 `--af` 最多一个 acrossfade，且不能和 headphone/其他 sidechain 滤镜共用。
- `silencedetect` 的过滤器日志时间按 `pcm_ts_time`（`av_ts2timestr` 的 `%.*f` 规则）；开始事件在 `start + max(duration_samples,1) - 1` 帧发生，结束事件在结束帧发生，事件按 `(帧, 声道)` 排序输出；duration=0 与上游 filter 的特殊起点有差异。
- 上游 `acrossfade` 的 `overlap=0`/短输入会发 WARNING，这里未输出；`--af silencedetect` 与命令行 `--silencedetect`（JSON `silence_intervals`）互相独立。

**测试与回归**

- `libavfilter/audio_fades_test.mbt` 追加 2 个，`cmd/decode-audio/audio_acrossfade_options_wbtest.mbt` 3 个，`audio_silencedetect_options_wbtest.mbt` 3 个。
- 回归：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 500 / wasm-gc 499，`cmd/decode-audio` 两目标各 209；其他库沿用上一轮结果；`scripts/check_port_notices.py` 条目数保持 122。

**未做**：Docker 参考对拍与参考向量；`acrossfade` 多输入帧调度/WARNING 日志、`silencedetect` duration=0 与极端并发事件的日志顺序未逐项验证。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。

### 清点收尾：音频滤镜覆盖（§828，2026-12-15）

- 141 个 `ff_af_*` 中，信号处理音频滤镜已全部接入 `decode-audio --af`；剩余 24 个：7 个外部依赖/模型（`asr`、`bs2b`、`ladspa`、`lv2`、`rubberband`、`sofalizer`、`whisper`）、`azmq`（外部服务）、`ebur128`（`--loudness` 已覆盖）、15 个框架/多输入输出/时间元数据类（`abench`、`acue`、`ainterleave`、`alatency`、`ametadata`、`aperms`、`arealtime`、`asegment`、`aselect`、`asendcmd`、`asetpts`、`asettb`、`asidedata`、`asplit`、`astreamselect`）。
- 回归基线：`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 500 / wasm-gc 499；`cmd/decode-audio` 两目标各 209；改动均在工作树中未提交。

### 第二十七批：`volume` precision 与 `aformat` 数组选项（§829，2026-12-15）

补上 §809 记录的两个命令行缺口（不涉及新的 `.mbt` 文件，沿用既有 `audio_filters.mbt` / `audio_sample_edits.mbt` / `audio_format_negotiation.mbt`）：

- `volume` 新增 `precision=fixed|float|double`（也接受 0/1/2），位置参数 volume、precision；`PcmEdit::Volume` 改为 `Volume(gain, precision)`。默认 float 保持原 `audio_volume`；double 调用 `audio_volume_double`；fixed 用 `audio_volume_fixed(samples, gain, @avfilter.AudioVolumeFormat)`，按上游 `volume_i=(int)(gain*256+0.5)`（向零截断）、`volume_i==256` 跳过、`volume_i<=0` 输出静音（上游不缩放新缓冲，本实现建模为 0），u8/s16/s32 公式与裁剪逐条对应。
- fixed 的格式列表是上游的 `[u8,u8p,s16,s16p,s32,s32p]`，必须把 `Volume(_, precision is VolumeFixed)` 加进 `auto_formats` 触发条件，否则拿不到协商结果；应用前若当前 domain 不是协商出的整数格式，先经 `pcm_convert_samples_format` 转换（浮点 lrint 半数成双并裁剪、整数移位）。
- `aformat` 支持 `sample_fmts`/`f`、`sample_rates`/`r`、`channel_layouts`/`cl` 三项 `|` 数组，位置顺序同此；layout-only 仍返回 `Remap`。其余生成 `AFormat(formats~, rates~, layout~)`，`pcm_edit_formats` 返回 `formats`（缺省 all）并触发协商；应用按协商结果（无结果按 `pcm_format_score` 从当前域选最近）转换格式，再按 |差| 最小选采样率（平手靠前，对应 `swap_samplerates_on_filter`）走 `resample_to`，最后按需 `pcm_remap_layout`。`s64`/`s64p` 可解析但转换报错。
- **坑**：`apply_edits` 原地修改传入 `DecodedAudio` 的样本数组；CLI 测试对同一段音频跑两条不同链时要重新 `decode_audio_file`，否则看到上一条链的结果。`pcm_edit_keeps_float` 提取了原 `Remap` 那段长条件列表供 `Remap`/`AFormat` 复用，记得保留 `Biquad(_)`。
- **未做**：Docker 参考对拍/向量未跑（外部调用未获批准）；`aformat` 采样率未建模邻居约束，多项组合顺序为 重采样→格式转换→声道重映射；`volume` 的表达式函数/`eval`/`replaygain*` 仍未接入。
- **测试与回归**：`libavfilter/audio_fx_test.mbt` +1，`cmd/decode-audio/audio_sample_edits_wbtest.mbt` +4，`audio_format_negotiation_wbtest.mbt` 增 3 条用例；`moon check` 两目标 0 error（warning 389 / 425）；`libavfilter` wasm 501 / wasm-gc 500，`cmd/decode-audio` 两目标各 213；未新增文件，`scripts/check_port_notices.py` 保持 122 条。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。下一片候选：视频滤镜（目前只有 `libavfilter/video_geometry.mbt` 的 crop/hflip/vflip/transpose）。

### 第二十八批：视频像素滤镜 negate/limiter/lumakey/hue（§830，2026-12-15）

开始补 `extract-frame --vf` 的像素级滤镜，新增 [libavfilter/video_pixel.mbt]（`vf_negate.c`、`vf_limiter.c`、`vf_lumakey.c`、`vf_hue.c`，LGPL）。`VideoTransform` 增加 `Negate`/`Limiter`/`LumaKey`/`Hue` 四个变体，选项结构 `VideoNegateOptions`/`VideoLimiterOptions`/`VideoLumaKeyOptions`/`VideoHueOptions` 都是 `pub(all) struct`（跨包构造）；新公共入口 `video_filter(data,width,height,layout,pixel_format,transforms)` 混排几何与像素滤镜，旧 `video_transform` 只接受几何操作。

**要点与坑**
- `video_filter` 需要 FFmpeg 像素格式名来识别位深/字节序/打包或平面/分量顺序；CLI 对 image 帧直接用 `image_pixel_format()`，对压缩解码帧用 `extract_video_pixel_format` 从 `chroma_shifts` 和 `bit_depth` 拼 `yuv420p`/`yuv420p10le` 等。`extract_video_layout` 的 alpha 判定要从只认 `yuva444p` 改成所有 `yuva*` 前缀，否则 `yuva420p/422p` 的布局少 alpha 平面。
- 像素操作按 `video_planes(layout)` 的分区偏移/尺寸/步长遍历；任何布局都是紧密排列，所以平面内线性索引 `offset + i*step` 有效。`Packed(step)` + `RgbModel` 才是多分量打包像素，`Packed(1/2)` 的 `GrayModel` 是每像素一个 1/2 字节样本。
- `negate` 的 `components` 默认 `0x77`，只有 `requested != 0x77` 时才检查 `comp_avail`；平面 RGB（GBRP）的 plane 位是 G=1,B=2,R=4,A=8，打包 RGB 用 `1 << rgba_map[comp]`；打包格式的 `negate_alpha` 上游只改 `s->planes` 后又清成 1，实际不改变 alpha，alpha 要在 `components` 里显式写 `a`。`components` 字符串解析支持 `+`/`-` 名字组合（起始带符号时从默认 0x77 叠加/清除），注意与 filter 的 `name=options` 解析分开：选项段没有 `=` 时要返回 `("", value)` 走位置参数，不能复用 filter 名的 split（第一版就踩了这个坑，导致 `limiter=40:200:3` 把 "40" 当选项名）。
- `hue` 的两个边角：`h = trunc(float(deg)*pi/180)` 和 `H` 互斥；`saturation`/`brightness` 超界时按 `av_clip`/`av_clipf` 处理（float 参与），`sin/cos` 用 `@libavutil.av_sin/av_cos` + `astats_llrint(...*65536*sat)`；10 位色度先 `av_clip_uintp2(raw,10)` 再减 512，8 位减 128。表达式变量 `n,pts,r,t,tb` 单帧都传 0（`r` 未按上游无帧率时置 NaN）。
- `lumakey` 的 soft 分支在 `soft==0` 时不可达；16 位下 `(v-black+soft)*max` 可能超过 int32，本实现用 Int64 计算。`limiter` 的 `min/max` 先校验 `min<=max`（init 阶段）再在配置时各自 `min(...,(1<<depth)-1)`，所以 `min=300` 在 8 位下会钳成 255。`negate`/`limiter` 测试里的帧字节数要按 `ceil(w/2)*ceil(h/2)` 算色度平面（2x2 yuv420 只有 4+1+1=6 字节），别按 8 写。
- 新文件版权头已加 `scripts/check_port_notices.py` 条目（上游四个 `.c` 路径、Michael Niedermayer/Jeremy Tran/Paul B Mahol 版权、LGPL-2.1-or-later、免责声明；共 123 个文件）。不能用 Python 实际跑检查脚本，只人工核对字符串。
- 测试基线：`libavfilter/video_pixel_test.mbt` 6 个、`cmd/extract-frame/video_filters_wbtest.mbt` 2 个；`libavfilter` wasm 507 / wasm-gc 506，`cmd/extract-frame` 两目标各 2。曾在 `demo/sample.mp4` 上跑通 `limiter=min=32:max=200:planes=7,negate,hflip` 与 `hue=h=90:s=0:b=0`（输出写到 session scratch 才没被 mbtx 沙箱拦）。改动未提交，别碰 `doc/npm-lite.md`，别跑 `moon fmt`。
- **未做**：Docker 参考对拍/向量未跑；`hue` 变量/帧时间戳未建模；`pal8`/`rgb565`/`ya8` 等像素格式不支持新滤镜（纯几何链仍可）；没有自动像素格式转换（滤镜不支持格式时直接报错）。下一片可继续按此框架加 `colorchannelmixer`/`colortemperature`/`gblur`/`unsharp`/`edgedetect`（`eq` 是 GPL，先核对许可）或几何 `pad`/`rotate`。
