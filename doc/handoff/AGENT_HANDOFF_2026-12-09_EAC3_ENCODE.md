# E-AC-3 编码器迁移（待验收）

## 续办结果（2026-12-10）

以下进展覆盖原交接的卡点与测试快照。代码保留在工作区，等待验收。

- `master`（`0ef105d`）的三个 AC-3 定点向量均复现差异，字节差异数分别为 1712、4032、12。当前版本已对齐全部三个向量。立体声偏差来自定点耦合，5.1 每帧差异来自默认 center/surround mix level 及受其影响的 CRC1。
- 剩余三个 E-AC-3 高码率向量的差异位置与 Docker 的 `-cpuflags none` 一致。单独启用 FMA3 或 AVX2 可复现 Docker 默认输出。MoonBit FFT 按默认 x86 路径复现旋转操作顺序后，11 条矩阵全部逐字节通过。
- 单向量已改为逐字节断言，移除了打印探针。保留 S32P 入口作为浮点管线的适配器。
- CLI 已接入 `--format eac3` 和 `--format ts_eac3`，并增加 44.1 kHz 裸流和 TS 回读测试。移植记录见 §772。
- `ac3_encode` 在 wasm 与 wasm-gc 均 16/16，既有 `ac3_enc_realdata_test.mbt` 为 3/3，`cmd/decode-audio` 为 29/29，`libavformat` wasm-gc 为 1376/1376。全仓 wasm 类型检查通过。
- Docker 可从 CLI 生成的 TS 无损提取原始 E-AC-3 同步帧。以 `-af apad=pad_len=256` 补足相同的尾部后，Docker 生成的整个裸流也逐字节一致。CLI 按既有 AC-3 导出约定保留编码延迟与尾部填充。
- 对标树已恢复到 `76c070aa05`，插桩提交保存在本地分支 `codex/eac3-reference-debug`。临时参考文件和矩阵生成脚本可从 ZCode 回收站 `2026-12-10/100938-985` 恢复。

## 原始交接记录

开工 2026-12-09。目标：FFmpeg 9.0.3 `eac3enc.c`（float `eac3` 编码器）的 MoonBit 移植，与 docker 参考构建（`ffmpeg-903-ref:n9.0.3`）的 `-c:a eac3` 输出逐字节一致。按尧哥 2026-11-28 顺序表，前序各片均已完成，本片是当前顺位。[音频编解码推进顺序](../../README.md)

**一句话现状（2026-12-10）**：语法层与 float 管线全部落地；本轮修掉 5 个 bug 后，E-AC-3 在 5 个配置上与 docker 逐字节一致（含 44.1k、32k、单声道、5.1），**还剩 3 个非 6 块配置在后续帧有少量差异**；另外新加的 3 条 AC-3 定点对拍**与 docker 不一致，且未判定是不是本轮引入的**——这是提交前必须先查清的风险。

## 已完成（全部未提交，等尧哥验收）

| 层 | 内容 | 位置（`pending_review/ac3_encode/`） |
| --- | --- | --- |
| 语法层 | `eac3_frm_expstr`（32×6）+ 查表 LUT、`eac3_get_frame_exp_strategy`、`eac3_set_cpl_states`、`eac3_output_frame_header` | `eac3_encode.mbt`（新） |
| 构造 | `Ac3FixedEncoder` 的 E-AC-3 字段与 float 前端字段；`new(..., eac3~ : Bool = false, dialogue_level~ : Int32 = -31)` 的 init 分支（码率→1/2/3/6 块搜索、`frame_size_min=2*wpf`、19 档最近码率查表、`bitstream_id=16`、`db_per_bit_code=2`）；`count_frame_bits_fixed` E-AC-3 分支 | `ac3_encode.mbt` |
| 帧级接线 | `count_frame_bits` E-AC-3 分支；`compute_exp_strategy` 尾调帧级策略；`apply_channel_coupling` 尾调 `eac3_set_cpl_states` | `ac3_encode_frame.mbt` |
| 写帧 | `output_audio_block` 全部 E-AC-3 分支；帧头分派；`output_frame_end` 的 eac3 分支（无 CRC1，CRC2 覆盖字节 2..frame_size-4）；`encode_frame` 桥接到 float；入口 `ff_eac3_fixed_encode_stream` | `ac3_encode_frame2.mbt` |
| float 前端 | float KBD 窗、SR 表、mdct_exp（已乘 `sqrt(|scale_d|)=0.0625`）、CMUL、`Ac3FftF`（4..128 点）、`Ac3MdctF::run` | `eac3_encode_tx.mbt`（新） |
| float 帧管线 | `ac3_float_to_fixed24`、`apply_mdct_float`、`scale_coefficients_float`、float rematrixing 决策与应用、`apply_channel_coupling_float` + `ac3_calc_cpl_coord_f`、`encode_frame_float`、入口 `ff_eac3_encode_stream`（fltp ±1.0） | `eac3_encode_frame.mbt`（新） |
| 测试 | 冒烟 3 例；单向量对拍 1 例（**已通过，但仍带诊断桩**）；docker 对拍矩阵 11 例（**5 过 6 败**）；KBD 窗位级探针（只打印） | `eac3_encode_wbtest.mbt`、`eac3_ref_wbtest.mbt`、`ac3_docker_matrix_wbtest.mbt`、`kbd_win_probe_wbtest.mbt` |

## 验证现状（2026-12-10 实测）

- `moon test pending_review/ac3_encode`：wasm 与 wasm-gc 都是 **17 个测试 11 过 6 败**，6 个失败全部在矩阵对拍里；包目前是红的。
- 全仓 `moon check`、`libavformat` 1375：**本轮改动后未重跑**（上一次绿是在修窗方向之前）。

矩阵对拍 `ac3_docker_matrix_wbtest.mbt`（输入由整数生成器在测试内重建并校验，参考输出是 docker 的 base64）：

| 配置 | 结果 |
| --- | --- |
| E-AC-3 48k 立体声 192k，6 段复合信号（白噪声/相关/反相关/谐振器/静音），18 帧 | ✅ 13824 字节全同 |
| E-AC-3 44.1k 立体声 192k，白噪声，10 帧 | ✅ |
| E-AC-3 32k 立体声 128k，谐振器，8 帧 | ✅ |
| E-AC-3 48k 单声道 192k，8 帧 | ✅ |
| E-AC-3 48k 5.1 640k，6 帧 | ✅ |
| E-AC-3 48k 立体声 1500k（3 块/帧），6 帧 | ❌ 25 字节不同，首个在 7417（帧 2 内偏移 1417） |
| E-AC-3 48k 立体声 3000k（2 块/帧），4 帧 | ❌ 22 字节不同，首个在 4400（帧 1 内偏移 400） |
| E-AC-3 48k 立体声 4000k（1 块/帧），6 帧 | ❌ 11 字节不同，首个在 3033（帧 1 内偏移 367） |
| AC-3 定点 48k 立体声 192k，4 段复合，8 帧 | ❌ 6144 字节里 1542 个不同，从 byte 2 起 |
| AC-3 定点 44.1k 立体声 224k，白噪声，6 帧 | ❌ 5852 字节里 4032 个不同 |
| AC-3 定点 48k 5.1 640k，4 帧 | ❌ 10240 字节里 12 个不同（每帧 3 字节，从 CRC1 起） |

三个非 6 块配置的总长度和帧 0 都已一致，帧长交替也对（4000k 是 2666/2668 交替）。

## 本轮修掉的 bug

| # | 位置 | 问题 |
| --- | --- | --- |
| 1 | `ac3_encode.mbt` 构造函数的频带划分循环 | C 用指针把 12 加到**当前**耦合频带，转写成了永远加给 0 号频带：start_band=8 时频带大小成了 `[60,12,12]`，应为 `[12,36,36]`。这是单向量 byte 15 分叉的根因。**AC-3 定点编码器共用这段代码** |
| 2 | `eac3_encode_frame.mbt` `compute_rematrixing_strategy_float` | 四个能量和写错，应为 `Σl²`、`Σr²`、`Σ(l+r)²`、`Σ(l-r)²` |
| 3 | `eac3_encode_frame.mbt` `encode_frame_float` | 漏调 `apply_rematrixing()`（C 的 `ff_ac3_encode_frame` 在模板 `encode_frame` 之后调 `ac3_apply_rematrixing`） |
| 4 | `ac3_encode_frame2.mbt` `encode_frame` / `eac3_encode_frame.mbt` `encode_frame_float` | `ff_eac3_encode_stream` 直接调 `encode_frame_float`，绕过了 `adjust_frame_size`，44.1k 与非整字节帧长算错。现在帧长调整放在 `encode_frame_float` 开头，`encode_frame` 的 E-AC-3 分支不再先调 |
| 5 | `eac3_encode.mbt` 帧头、`ac3_encode.mbt` 的 `frame_num` | converter sync 标志极性写反（C 是 `!(frame_num % 6)`），且 `frame_num` 从不递增 |

1–3 修完后单向量 1536 字节全同；4–5 修完后 44.1k 通过。

## 当前卡点

**A. 非 6 块配置的后续帧少量差异（未定位）**。嫌疑在 `num_blocks != 6` 才走的分支：块级指数策略语法（`use_frame_exp_strategy=0`）、跨块的耦合坐标复用（`new_cpl_coords`）、`new_cpl_leak`。

**B. AC-3 定点与 docker `-c:a ac3_fixed` 不一致（未定位，优先级更高）**。
- 5.1 只差每帧 3 字节，说明测试的输入尺度（s16 左移 16 位，与 `libavcodec/ac3_enc_realdata_test.mbt` 一致）是对的。
- **没有和修复前的代码比过**，所以分不清是本来就有差异，还是 bug 1 的修复带来的。
- 已有的 CI 用例（`libavcodec/ac3_enc_realdata_test.mbt`，立体声正弦 30 帧 md5）对频带划分不敏感（正弦的高频能量为 0，坐标与频带大小无关），而 libavcodec 根包测试在 Windows 上跑不了。**AC-3 定点是否回归，目前没有本地证据。**

## 下一步

1. **先查 AC-3 定点是否回归**：用 master 版代码跑同一批输入（如 `git worktree add` 一个临时目录，把 `ac3_docker_matrix_wbtest.mbt` 拷过去只跑 3 个 AC-3 用例），和现在的结果比。本来就有差异 → 已交付的 AC-3 立体声耦合路径有 bug，要修；修复引入 → 回看 bug 1 的改法。
2. **定位卡点 A**：把 `mx_check` 扩展成列出差异偏移并转储 MoonBit 输出，用 python 按帧解析对字段（帧头 108 位 + 块语法，耦合是 3 个频带）。
3. **清理**（见下节清单）。
4. **重跑回归**：全仓 `moon check --target wasm`、`ac3_encode` 全部测试、`libavformat` 1375（`--target wasm-gc`）。
5. **接线**：E-AC-3 编码入口接到 `cmd`（现有 AC-3 出口的接法在 `ac3_pcm_packets.mbt`）与封装；README 表格行 + PORTING_HISTORY 新 §；更新项目记忆。
6. 保持未提交，等尧哥验收。

## 收尾清理清单

- `eac3_ref_wbtest.mbt`：恢复成纯断言，删掉诊断桩（`MBCF`/`MBEN`/`MBNC`/`MBCO`/`MB0`/`MBGE`/`MBHEX`/`MBEXP`）和诊断用的 `enc.encode_frame_float` 调用。
- `kbd_win_probe_wbtest.mbt`：只打印、无断言，删除或改成对 C `DBG win` 的逐位断言。
- `eac3_encode_frame.mbt` 文件头注释（第 9–14 行）仍写着「AVX2 舍入顺序不同，之后做 AVX2-ordering pass」，已被证伪，要改。
- `ff_eac3_fixed_encode_stream` 的文档注释过时（写着「fixed-coefficient variant… not yet FFmpeg's float bitstream」，现在它桥接到 float 路径）；这个入口是否保留需要定。
- `moon.pkg` 的 unused package 警告（`lossless_dsp_v128`、`ac3_decode @audio_decode`）：是否本轮引入未核实。
- 对标树 `D:\project\FFmpeg`：HEAD 是临时提交 `ddc269f7dd tmp: debug prints…`，父提交 `76c070aa05` 是上游提交；另有 3 个未跟踪的零散文件 `cfg.sh`、`conf.log`、`wtest`。收敛后把 HEAD 重置回 `76c070aa05`，零散文件用 `zcode-trash` 移走。
- `.scratch/eac3_ref/` 约 900MB（10 个约 100MB 的 tar 快照），收尾时用 `zcode-trash` 清。
- 生成矩阵的两个脚本在 `.scratch`（gitignore 内）。测试文件本身自包含，但想重新生成向量需要它们；要不要入库由尧哥定。

## 可复用的环境与资产

`.scratch/eac3_ref/`（在 .gitignore 内）：

| 路径 | 说明 |
| --- | --- |
| `pcm_s16.raw`、`eac3_ref.eac3` | 单向量：输入 PCM 与 docker 参考（1536 字节，2 帧） |
| `eac3_ref_noasm.eac3`、`eac3_noasm.eac3` | `-cpuflags none` 输出、`--disable-asm` 插桩构建输出；与参考逐字节相同 |
| `src_v8.tar`、`run.err` | 插桩源码快照与其 C 真值输出（窗、mdctf/fixedf、指数策略） |
| `mx/` | 矩阵：11 个 `.raw` 输入、docker 参考输出（`.eac3`/`.ac3`）、`matrix.json`、`run.sh` |
| `tools/gen_matrix.py` | 生成矩阵 PCM、`run.sh`、`matrix.json` |
| `tools/embed_matrix.py` | 读 `mx/` 生成 `ac3_docker_matrix_wbtest.mbt`（含整数生成器的 MoonBit 转写与 PCM 校验和） |
| `tools/parse_cpl.py` | 帧头/耦合坐标位级解析。**按 7 个频带解析，是错的**（应为 3 个），结论不可信 |
| `tools/model_cpl.py` | python float64 能量模型。按 12 个 bin 一组算，频带划分与编码器不同，只能看单组 |
| `probe_strategy.py` | 早期 python 全链模型，**已过时**（`channel_pipeline` 里窗方向是错的） |

常用命令（长输出先落文件再 `command grep -a` 过滤，base64 行极长）：

```
export PATH="$HOME/.moon/bin:$PATH" && cd /d/project/FFmpeg-n9.0.2/moonbit
moon test pending_review/ac3_encode --target wasm            # 整包
moon test pending_review/ac3_encode/eac3_ref_wbtest.mbt --target wasm   # 单向量
```

重新生成矩阵向量：

```
cd /d/project/FFmpeg-n9.0.2/moonbit/.scratch/eac3_ref
python -I tools/gen_matrix.py mx
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint sh -v "D:/project/FFmpeg-n9.0.2/moonbit/.scratch/eac3_ref/mx:/w" ffmpeg-903-ref:n9.0.3 -c "cd /w && sh run.sh"
python -I tools/embed_matrix.py mx <moonbit>/pending_review/ac3_encode/ac3_docker_matrix_wbtest.mbt
```

插桩构建 C（已验证可用；换新桩要重打 tar，见坑 3）：

```
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint sh -v "D:/project/FFmpeg-n9.0.2/moonbit/.scratch/eac3_ref:/w" ffmpeg-903-ref:n9.0.3 -c "mkdir -p /build && tar -xf /w/src_v8.tar -C /build && cd /build && ./configure --disable-everything --enable-encoder=eac3,ac3 --enable-decoder=eac3,ac3,pcm_s16le --enable-demuxer=pcm_s16le --enable-muxer=eac3 --enable-protocol=file --enable-filter=aresample,anull,format --disable-asm --disable-doc --disable-programs --enable-ffmpeg --disable-xlib --disable-zlib --disable-bzlib --disable-lzma --disable-sdl2 --disable-iconv --disable-libxcb --disable-vulkan --disable-network >conf.log 2>&1 && make -j8 ffmpeg >make.log 2>&1 && ./ffmpeg -y -f s16le -ar 48000 -ac 2 -i /w/pcm_s16.raw -c:a eac3 -b:a 192k /w/eac3_noasm.eac3 >/w/run.out 2>/w/run.err; echo done >/w/exit.txt"
```

## 关键认知（侦察结论，别重读 C）

1. **`fixed_coef` 中间层**：位分配/量化全域 int32 与 AC-3 共用；float 域差异只有三处——MDCT 前端、`scale_coefficients`（`lrintf(x*2^24)`）、耦合坐标与能量（float）。
2. **帧大小**：E-AC-3 的 `frame_size` 单位是字节，frmsiz 写 `frame_size/2-1`；码率 ≤1024000（48 kHz）选 6 块，更高依次减到 3/2/1 块。每帧都调 `adjust_frame_size`，非整字节帧长靠 `frame_size_min + 2*bump` 交替（4000k@48k 单块是 2666/2668 交替）。
3. **count/write 对应关系**：count 里的 `1+1` 是 mixing/info 两个标志位；耦合通道的 exp strategy 在动态段计位（帧级 5 位 / 块级 2*cpl_in_use）。
4. **asm 不是分歧源**：`-cpuflags none`、`--disable-asm` 插桩构建、docker 默认构建三者输出逐字节相同（`cmp` 确认）。不需要转写 x86 asm，插桩 C 的 DBG 打印可直接当参考真值。
5. docker 镜像打印 version 9.0.2 但 tag 为 n9.0.3（见 [[docker-ffmpeg-ref-pitfalls]]）；eac3enc 在 9.0.2→9.0.3 无改动。
6. **`ff_vector_fmul_reverse_c` 的语义**：`dst[i] = src0[i] * src1[len-1-i]`——src0 正序、只有窗逆序。
7. exp 表的 scale 折叠在 `ff_tx_mdct_gen_exp`（tx_template.c:2107）：float 的 `scale_d=-2/512`，表要乘 `sqrt(|scale_d|)`。
8. **块级语法位序**（立体声、6 块、帧级指数策略）：帧头共 108 位；块内依次是 dynr 1、spx 1，`new_cpl_strategy` 时 enhanced coupling 1、phase flags 1（仅立体声）、start_sub 4、end_sub-3 4、频带结构 1，然后每个耦合通道 master exp 2 位 + 每频带 8 位（exp 4 + mant 4），再是 rematrixing 标志。耦合频带由 `ff_eac3_default_cpl_band_struct` 决定：start_band=8、end_band=15 时是 3 个频带 `[12, 36, 36]`。
9. **`ac3_apply_rematrixing` 的位置**：在 `ff_ac3_encode_frame` 里、模板 `encode_frame` 之后，作用在定点系数上。float 路径不走共享的那段，必须自己调。
10. **两个入口的输入尺度不同**：AC-3 定点入口 `ff_ac3_fixed_encode_stream` 收 s16 左移 16 位（S32P）；E-AC-3 的 `ff_eac3_encode_stream` 收 ±1.0 的 float。
11. 块级写帧与计位的 E-AC-3 分支在 `ac3enc.c`（`output_audio_block`、`count_frame_bits`），不在 `ac3enc_template.c`；模板只有 MDCT、耦合、rematrixing 决策、`encode_frame`。

## 踩过的坑（别再踩）

1. **单个配置对拍不够**：单向量通过后，矩阵又暴露了 bug 4、5。以后一片至少覆盖采样率 × 块数 × 声道数。
2. **位流解析的字段数错了会得出看似合理的假结论**：本轮按 7 个频带解出「通道 2 坐标几乎为 0」，实际是 3 个频带。解析器的字段数要从编码器的表推出来，并先用两边都一致的已知字段（如 start_sub）校验。
3. python 模型误导过两次：窗必须用 `av_bessel_i0` 的 minimax 有理近似（不是 `np.i0`）；MDCT-IV N=512 的分母是 π/1024。手工位排解析帧头也不可靠。
4. **插桩编译**：`D:/project/FFmpeg` 的 git blob 是 CRLF，`git archive` 导出仍带 CR——用宿主 python 重写 tar（文本去 CR，二进制保留）；configure 用 bash 跑；demuxer 名是 `pcm_s16le`；滤镜要 `aresample,anull,format`；桩字符串里不能有转义换行，收尾用 `fputc(10, stderr)`，浮点用 `%.9g`；编译和运行放同一条命令，输出写到挂载的 `/w`。
5. docker 卷挂载要 `MSYS_NO_PATHCONV=1`；输出用 `.eac3`/`.ac3` 扩展名（`-f raw`/`-f data` 会失败）。
6. 命令里带反引号会被 bash 执行（污染文档），内联 python 用 `python -I` 加引号 heredoc，并保持短小。
7. MoonBit 语法坑：`FixedArray::make(1, 0.0)` 会推断成 Double（写 `let x : FixedArray[Float]`）；不支持先声明后赋值；`mut` 变量未用会报错；表达式后不能加 `: Type`；C 风格 `for` 的循环变量不能用 `_`（用 `for _ in 0..<n`）；`(0..4).map` 不是合法表达式（用 `Array::makei`）；`assert_eq` 只能用在带 `raise` 的函数里；`av_base64_decode` 收 `Bytes` 且要 `@shared.` 前缀；`Float::to_uint` 已弃用（用 `reinterpret_as_uint`）。

## 相关文件

- MoonBit：`pending_review/ac3_encode/{ac3_encode.mbt, ac3_encode_frame.mbt, ac3_encode_frame2.mbt, ac3_encode_tx.mbt, eac3_encode.mbt, eac3_encode_frame.mbt, eac3_encode_wbtest.mbt, eac3_ref_wbtest.mbt, ac3_docker_matrix_wbtest.mbt, kbd_win_probe_wbtest.mbt}`
- C 参考：`D:/project/FFmpeg/libavcodec/{eac3enc.c, eac3enc.h, ac3tab.c, ac3enc.c, ac3enc.h, ac3enc_float.c, ac3enc_template.c, ac3dsp.c}`、`libavutil/{tx.c, tx_template.c}`
- AC-3 定点的既有 docker 用例：`libavcodec/ac3_enc_realdata_test.mbt`
- 位级建模先例：`libswresample/resample_fma_model_wbtest.mbt`（§770）、`libavcodec/speex_libm.mbt`（libm 对齐）
