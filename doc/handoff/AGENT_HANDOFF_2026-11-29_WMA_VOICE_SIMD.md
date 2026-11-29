# Agent handoff：WMA Voice 按默认 ffmpeg 逐位对齐（2026-11-29）

> 交接对象：下一个接手本仓库的 AI/协作者。**本文是当前唯一权威交接文档**。
> 它是 [AGENT_HANDOFF_2026-11-29_WMA_VOICE.md](AGENT_HANDOFF_2026-11-29_WMA_VOICE.md)
> 的续轮：上一轮已按 **C 路径（`-cpuflags 0`）** 逐位一致收口并提交
> `1fb9b5b`。尧哥已拍板改为 **按默认 ffmpeg（SIMD 路径）逐位对齐**。
> 本轮完成了根因侦察并写出 C 版逐宏模型，但模型尚未与真实 codelet 对齐，
> **尚无交付代码**（工作树仅本文为未跟踪文件）。

## 一、目标与现状

- 目标：三份 FATE CBR 流 `7K`/`11K`/`19K` 的 S16 输出与默认 ffmpeg
  （`linuxserver/ffmpeg:9.0.2`，AVX2/FMA 可用）的 `ref.s16` **diff=0**。
  当前基线（C 路径）对默认 ffmpeg：7K 87 样本 max 1、11K 107 max 1、
  19K 1797 max 210。
- 已提交状态干净：`git log -1` = `1fb9b5b`。全部 WMA Voice 源码、夹具、
  8 项 realdata 回归、`scripts/gen_wmavoice_fixture.mbtx`、README/§643 均在该提交。
- 本轮所有新增文件都在 `.scratch/wmavoice/`，**未提交**。

## 二、已确认的根因（关键结论）

用 Docker 镜像 `ffmpeg-moonbit-ffref:nine-dbg`（含 `/usr/local/lib/libavutil.a`
完整 SIMD codelet）编译探针 `.scratch/wmavoice/tx_simd_probe.c`，
`av_force_cpu_flags(0)` 强制 C、`av_force_cpu_flags(orig)` 恢复 SIMD，对比四个
WMA Voice 实际调用的 av_tx 变换：

| 变换 | C chain | SIMD chain | 差异 |
| --- | --- | --- | --- |
| RDFT 128 fwd | `rdft_r2c_float_c` → `fft_float_c` → `fft64_ns_float_c` | `rdft_r2c_float_c` → **`fft_sr_float_avx2`** | 约 46% 输出 1 ULP |
| RDFT 128 inv | `rdft_c2r_float_c` → `fft_float_c` → `fft64_ns_float_c` | `rdft_c2r_float_c` → **`fft_sr_float_avx2`** | 约 44% 输出 1 ULP |
| DCT-I 64 | `dctI_float_c` → `rdft_r2r_mod2_float_c` → `fft_pfa_float_c` → `fft7_ns_float_c` | 同左 | **0** |
| DST-I 64 | `dstI_float_c` → `rdft_r2i_mod2_float_c` → `fft_pfa_float_c` → `fft_naive_small_float_c` | 同左 | **0** |

**唯一差异源 = RDFT-128 内部的 FFT-64 codelet `fft_sr_float_avx2`。**
DCT-I/DST-I 不需要改。所有差异都是 float 末位（1 ULP），但经解码器的
`expf/powf/log10f` 与量化/相位分离放大后变成 19K 的 210 LSB。

被排除的假设：
- **不是 twiddle 常数差异**：asm 里的 `COS16_1=0.92387950420379638671875f`、
  `COS16_3=0.3826834261417388916015625f` 与 `cos(pi/8)`/`cos(3pi/8)` 转 f32 完全相同。
- **不是纯 permutation**：把 SIMD 的 map 复制给 C codelet，差异反而升到 92%。
- **不是精度更高**：f64 精确 DFT 与 SIMD 差 2371/4096、与 C 差 2475/4096，两边都不等于精确值。
- **不需要 FMA**：实际选中的是 `avx2` 变体（不是 `fma3`），宏里只有 `mulps/addps/subps/addsubps`，
  没有 `vfmadd`；因此 MoonBit 侧只需复刻**运算次序**，不用仿真 FMA。

## 三、需要的移植内容（按 asm 逐行复刻）

源文件：`FFmpeg-n9.0.2/libavutil/x86/tx_float.asm`（本仓 `.scratch/FFmpeg-n9.0.2/` 副本同版）

| 位置 | 内容 |
| --- | --- |
| 72–100 | `d8_mult_odd`、`s16_mult_even/odd1/odd2`、`s16_perm`、`mask_pmpmpmpm`、`mask_mpmppmpm` 等常量 |
| 112–132 | `LOAD64_LUT`：用 parity map 的 int32 索引 gather 4 个 complex 到 YMM |
| 137–164 | `FFT4` |
| 173–207 | `FFT8`（双变换，SSE3 风格） |
| 214–252 | `FFT8_AVX` |
| 253–308 | `FFT16`（`%1/%2` even、`%3/%4` odd、带 `s16_perm` 与掩码） |
| 440–514 | `SPLIT_RADIX_COMBINE`（4 路 even/odd 合并） |
| 519–558 | `SPLIT_RADIX_COMBINE_HALF` |
| 561–607 | `SPLIT_RADIX_COMBINE_LITE` |
| 609–644 | `SPLIT_RADIX_COMBINE_64` |
| 1128–1132 | `fft_sr_float` 入口：`len = ctx->len`、`lut = ctx->map`、`tgt = len` |
| 1136–1189 | `.32pt`：前 32 complex → FFT8 + FFT16 + combine，结果写入临时 out |
| 1193–1254 | `.64pt`：后 32 complex → 两次 FFT16 + `SPLIT_RADIX_COMBINE_64` |
| 1420–1500 | `.64pt_deint`：把两半结果合并为 FFT-64 输出并 deinterleave |

**parity map**（`ff_tx_gen_split_radix_parity_revtab`，`tx.c:241`，
`parity_revtab_generator` 在 `tx.c:198`、`split_radix_permutation` 在 `tx.c:125`）：
`b8_i2` init = `DECL_INIT_FN(8, 2)` → `basis=8, dual_stride=2, map_dir=GATHER`。
len=64 fwd 的实测 map（探针打印，可直接作为 MoonBit 常量核对）：

```
0,16,8,56,32,48,40,24,4,20,60,12,36,52,28,44,
2,18,62,14,10,58,6,54,34,50,30,46,42,26,38,22,
1,17,9,57,33,49,41,25,5,21,61,13,37,53,29,45,
63,15,7,55,31,47,39,23,3,19,59,11,35,51,27,43
```

C 的对应 map 为 `0,32,16,48,8,40,...`（位反转式），两者不同，必须按 SIMD map gather。

**FFmpeg 自带 C 等价伪码**：`FFmpeg-n9.0.2/doc/transforms.md` 的
§4-point FFT（47–85）、§8-point AVX FFT（93–193）、§16-point AVX FFT（320–452）、
§AVX split-radix synthesis 的 `recombine`（495–700）。这些是 asm 宏的标量展开，
可作为 MoonBit 实现的直接蓝本（注意其数组布局与 dual_stride 交错，不要按朴素 FFT 改写）。

## 四、探针与工具（复现命令）

`.scratch/FFmpeg-n9.0.2` 是最小配置构建，**没有 SIMD codelet**（探针里 C 与“SIMD”
都解析到 `_c`）；必须用完整镜像的 `/usr/local/lib/libavutil.a`：

```powershell
docker run --rm --entrypoint bash `
  -v "D:\project\FFmpeg-n9.0.2\moonbit\.scratch:/work" `
  ffmpeg-moonbit-ffref:nine-dbg -lc `
  "gcc -O2 -DTX_PRIV -I/usr/local/include -I/work/FFmpeg-n9.0.2 `
   /work/wmavoice/tx_simd_probe.c /usr/local/lib/libavutil.a `
   -lm -lpthread -latomic -o /work/wmavoice/tx_simd_probe_full; `
   /work/wmavoice/tx_simd_probe_full"
```

`.scratch/wmavoice/` 本轮新增：
- `tx_simd_probe.c`：主探针，打印 codelet chain、parity map、C/SIMD 输出差异。
- `fft_exact_probe.c`：证伪 f64 精确 DFT 假设。
- `fft_sr_model.c`：**在途**，intrinsic 版 fft_sr 模型，现已把
  `FFT4/FFT8/FFT8_AVX/FFT16/SPLIT_RADIX_COMBINE(_LITE/_HALF)` 与
  `.32pt/.64pt/.64pt_deint` 全部转写成 `_mm256_*`  intrinsics，可编译运行，
  但输出与真实 codelet **仍不一致**（`perm hits 0/64`，不是单纯输出重排，
  是数值/中间布局仍有错）。需逐宏比对 `doc/transforms.md` 的标量等价代码
  与 asm 注释来定位。
- `fft_sr_model_probe.c`：模型验证器。硬编码 fwd map，4 组随机复数，
  打印输出命中数与前 8 个值。注意 **输入/输出数组必须 `__attribute__((aligned(32)))`
  ，否则 `movaps` 段错误**。当前结果：`perm hits 0/64`、`model vs SIMD 256/256 complex diffs`。
  首值对照（第 0 组）：模型 `0.5818698 -4.179198i`，真实 `-1.413635 -2.135986i`——
  数值与布局都不对，不是简单重排。
- `probe_full.log`、`exact_probe.log`、`model_build.log`：最近一次输出。

模型验证器的编译/运行命令（同镜像）：

```powershell
docker run --rm --entrypoint bash `
  -v "D:\project\FFmpeg-n9.0.2\moonbit\.scratch:/work" `
  ffmpeg-moonbit-ffref:nine-dbg -lc `
  "gcc -O2 -mavx2 -I/usr/local/include -I/work/wmavoice `
   /work/wmavoice/fft_sr_model_probe.c /usr/local/lib/libavutil.a `
   -lm -lpthread -latomic -o /work/wmavoice/fft_sr_model_probe; `
   stdbuf -o0 /work/wmavoice/fft_sr_model_probe"

探针坑：
- `av_tx_init` 时才按 `av_get_cpu_flags()` 选 codelet；调用前后分别 `av_force_cpu_flags(0)` /
  `av_force_cpu_flags(orig)`。
- **RDFT inverse 会覆写输入缓冲**，必须 `memcpy` 两份分别喂 C/SIMD，否则差异虚高。
- 随机数必须限制在 [-1,1]（用 `(r>>8)&0xffff` 映射），否则 f32 溢出让统计失真。
- `mmsize=32`（YMM），`LOAD64_LUT` 每次 gather 4 个 complex；len=64 共 8 次调用。
- `.32pt` 处理前 32 complex，`.64pt` 处理后 32 complex，`.64pt_deint` 再合并成 64 点输出。
  （之前误以为 `.64pt` 单独处理全部，已在代码路径中澄清。）

## 五、下一步（按顺序）

1. **逐宏排错，不要整体猜**：`fft_sr_model.c` 已可编译运行，但输出不对。先把每个宏
   单独喂随机值，与 `doc/transforms.md` 的对应标量 C 函数对比：
   - `FFT4` ↔ 文档 47–85；`FFT8`（SSE3 风格）↔ 文档 201–309 的那版（**不是** 87–194 的 AVX 版）；
   - `FFT8_AVX` ↔ 文档 87–194；`FFT16` ↔ 文档 320–452；
   - `COMB*/COMB_LITE/COMB_HALF` ↔ 文档 495–700 的 `recombine` 与 asm 宏注释。
   **首要嫌疑**：`FFT16` 里 `s16_mult_odd1/odd2` 的 lane 映射——我的转写用
   `SH(o1,2,3,0,1)` + `s16_mult_odd1` 得 `s[8..15]`，但文档 350–368 显示
   `s[0..7]` 用 `z[8..11]` 与 `(1,0,cos16_1,cos16_3)`、`s[8..15]` 用 `z[12..15]`
   与另一组系数，两边对不上，需逐 lane 重推。
   q 码换算：`qXXXX` 的 4 个十进制数是 dest lane 0..3 的 src 选择，
   `_MM_SHUFFLE` 立即数 = `d0 | d1<<2 | d2<<4 | d3<<6`（例：`q2031` = 0x72）。
2. 宏逐个对齐后，再校验 `.32pt/.64pt/.64pt_deint` 的 store/load 布局
   （`tmp` 数组的 8-float 块交错），让 `fft_sr_model_probe.c` 命中 64/64。
   用 `av_tx_init(AV_TX_FLOAT_FFT, len=64)` 取真实 SIMD 输出作金标（先 fwd 再 inv）；
   **不要**跳过这一步直接写 MoonBit。
3. 模型通过后，把它翻译成 MoonBit 标量实现（可用 f32 数组模拟 YMM 的 8 float lane；
   shuffle 用显式索引）。新增 `libavcodec/wmavoice_tx_simd.mbt`，与现有
   `wmavoice_tx.mbt` 的 C codelet 并存，用开关切换。
4. 接进 `wmavoice_tx_rdft.mbt` 的 `rdft_r2c/c2r(128)`：仅在走 SIMD 口径时调用新 FFT。
   DCT-I/DST-I 不动。
5. 验证：`tx_vec.c` 风格随机向量对拍 → 三流端到端对 `ref.s16` diff=0 →
   `moon check --target all` → wasm/wasm-gc realdata 测试。
6. 收口：更新 `libavformat/wmavoice_realdata_wbtest.mbt` 的断言目标由 `ref_c` 改为
   `ref.s16`，README/§643 改写验收口径，新交接文档，提交。
7. 若模型始终无法逐位一致：回到 `doc/transforms.md` 的 `recombine` 数组布局
   （dual_stride=2 的交错方式），逐 lane 比对模型中间值与 asm 宏注释，不要改算法为朴素 FFT。

## 六、注意事项

- 项目 `preferred_target = wasm`，SIMD 不能直接嵌入 x86 asm；照
  `doc/agent.md` §8 用 `@v128` 或显式标量 lane 实现，x86 专有指令不进 wasm。
- 本轮未改动任何已提交源码；工作树干净。旧 8 项回归仍以 C 路径 `ref_c` 为基准，
  在切到 SIMD 口径前不要动它们。
- 三流参考文件：`.scratch/wmavoice/streaming_CBR-*.ref.s16`（默认 ffmpeg）与
  `*.ref_c.s16`（`-cpuflags 0`，当前测试基准）。两者都在 scratch，未提交。

## 七、续轮侦察与逐宏排错进展（2026-11-29 傍晚，仍未交付代码）

### 7.1 环境（已验证可用）

- `moon` 在 `C:\Users\milkb\.moon\bin\moon.exe`（**不在 PATH**，版本
  moon 0.1.20261126 / moonc v1.0.0-rc1+3c0520448，符合 README §11）。
- Docker 守护进程本轮可用（若再遇 `permission denied`，是沙箱限制，需在允许
  danger-full-access 的环境运行）。镜像 `ffmpeg-moonbit-ffref:nine-dbg` 内含 gcc、
  nasm、`/usr/local/lib/libavutil.a`（**带完整 AVX2/FMA SIMD codelet**）。
  编译命令范本（把 `.scratch` 挂到 `/work`）：
  `docker run --rm --entrypoint bash -v "D:\project\FFmpeg-n9.0.2\moonbit\.scratch:/work" ffmpeg-moonbit-ffref:nine-dbg -lc "gcc -O2 -mavx2 -I/usr/local/include -I/work/FFmpeg-n9.0.2 <probe.c> /usr/local/lib/libavutil.a -lm -lpthread -latomic -o <bin>"`。

### 7.2 一个会误导人的探针陷阱（必记）

用 `av_force_cpu_flags(0)` 强制 C 路径后，**绝不能再写
`av_force_cpu_flags(av_get_cpu_flags())` 去“恢复”** —— 此时 `av_get_cpu_flags()`
返回的已是 0，于是 C/SIMD 两个 context 实际都在 C 模式下执行，得到
`0 diffs` 的假象。必须先把原始 flags 存进 `int orig = av_get_cpu_flags();`，
之后用 `av_force_cpu_flags(orig)` 恢复。本轮曾据此短暂误判 handoff 根因错误，
后用 `fft64_many_compare.c`（1000 组随机向量）确认 **FFT-64 C vs SIMD 确有
52899/128000 float 差异**，handoff 的 §二根因成立。

### 7.3 新增 scratch 工具（全部未提交）

- `.scratch/wmavoice/fft64_scalar_model.c`：从 asm 逐 lane 转写的**独立标量模型**
  （`float[8]` 模拟 YMM；每步 SIMD op = 8 个同序标量 float op）。约 660 行，
  不依赖 libavutil，只传入 tab32/tab64。接口
  `fft64_scalar(Cplx out[64], const Cplx in[64], const int map[64],
                const float tab32[36], const float tab64[72], int inv)`；
  **目前 inv=1 直接回退 fwd**，fwd 也尚未逐位一致（见 7.4）。
- `.scratch/wmavoice/fft64_scalar_probe.c`：模型 vs 真实 `av_tx` FFT64 金标的
  对拍器；最近结果：`[inv=0] model vs SIMD: 512/512 complex diffs`。
- `.scratch/wmavoice/tx_float_dbg.asm` + `tx_float_dbg_wrap.asm` +
  `make_tx_float_dbg.py`：由 nasm 生成的**插桩版 asm**，只给
  `fft_sr_float_avx2` 加非破坏性 `vmovaps [ff_tx_dbg_slots+slot*32], ymm`
  转储；已验证可汇编、可链接运行。槽位映射见 `make_tx_float_dbg.py` 头部：
  0–3 gather、4–7 FFT8、8–11 FFT16 前、12–15 FFT16 后、16–23 combine 后、
  24–31 两次 FFT16、32–39 deint combine、40–51 末态。
  `asm_dbg_driver.c`/`dump_all_slots.c` 是读取槽位的 C 驱动。
- `.scratch/wmavoice/raw_realctx_verify.c`：用**真 AVTXContext**（不能手写假结构，
  字段偏移错会让 codelet 读到错误 len/map）直接调
  `ff_tx_fft_sr_float_avx2`；已证明 `raw(real map) vs wrapper: 0/12800`，
  即手写 context + 真 map 是干净的金标，绕开 `av_force_cpu_flags` 的坑。
- 其它：`fft64_many_compare.c`（C/SIMD 差异统计）、`fft64_dump.c`（脉冲响应）、
  `dump_twiddles.c`（**必须先 av_tx_init 再读表，否则全 0**）、
  `fft16_ref.c`/`fft8avx_ref.c`/`stage_test.c`（宏级对拍）、`vops_test.c`。

### 7.4 标量模型已定位/修复的 bug 与仍存疑点

已修复（都在 `fft64_scalar_model.c`，scratch）：
1. `FFT4` 漏掉 asm 162 行 `shufps %2,%2,%3,q2332`（b1423）这一步，直接做了 q1320；
2. `FFT8`(SSE) 的输出寄存器写反（asm 202/203/205/206：h→%2、w→%1、o→%3、u→%4）；
3. **`V_SH` 语义错误（最关键的坑）**：x86 `shufps dst,src1,src2,imm` 的每 128-bit
   lane 是 `dst[0]=a[d0], dst[1]=a[d1], dst[2]=b[d2], dst[3]=b[d3]`，
   **高 lane 取 a[4+d0..]、b[4+d2..]**；原模型写成 `r[4+i]=b[s[i]]`（少了 +4 且
   a/b 取位不对）。用 `shufps_test.asm` 实测 imm=0x1B 得到 `[3,2,11,10,7,6,15,14]`
   确认语义，已改正为
   `r[0]=a[s0];r[1]=a[s1];r[2]=b[s2];r[3]=b[s3]; r[4]=a[4+s0];r[5]=a[4+s1];r[6]=b[4+s2];r[7]=b[4+s3];`。

仍存疑点：修正后模型仍 512/512 不符。用**插桩 asm** 对 impulse(物理 index 0)
取到权威中间值：preFFT16 `m0=[1,0,0,0,0,0,0,0]`、postFFT16
`m0=[1,0,1,0,1,0,1,0]`（全 1，正确 16 点 DFT）；而模型 postFFT16
`m0=[0,2,1,1,0,0,-1,1]`。故 **FFT8_AVX 或 FFT16 的 twiddle 重组仍有错**。
插桩版想直接在 FFT16 宏内 dump FFT8_AVX 输出，但 `%assign` 计数槽位在实现中
没能产生非零槽（槽 100+ 全 0，疑似 NASM 宏参数 `%1` 与 `%assign` 展开时序问题）；
下一步应改用**独立写一个只含 FFT8_AVX + FFT16 的迷你 asm 函数**，或用 gdb 断点，
先拿到 FFT8_AVX 在这组输入下的真实 8-float 输出，再逐 lane 对模型。

### 7.5 给下一轮的最短路径

1. 先复核 7.4 已修的三处是否真的写进 `fft64_scalar_model.c`（我本轮末尾撤销了
   临时 `#ifdef` 调试钩子，但保留了这三处修复）。
2. 解决 FFT8_AVX：用 `doc/transforms.md` 87–194 的标量公式**按 lane 重推**（注意
   asm 是双变换打包，低 4 float 与高 4 float 各属一个变换），或用 7.3 的插桩 asm
   拿到 FFT8_AVX 真值。先让模型在 impulse 下 postFFT16 得到全 1。
3. 再依次校验 COMB（`.32pt` 后）、`.64pt_deint` 的 interleave/store；金标用
   `fft64_scalar_probe.c`（wrapper）或 `raw_realctx_verify.c`（raw codelet）。
4. 模型命中后再动 MoonBit。交付前务必按 7.2 陷阱核验所有 C/SIMD 对拍探针。
5. 本轮**没有改动任何已跟踪文件**，也没有 commit；`doc/handoff/...SIMD.md`
   本身仍是未跟踪文件（按项目惯例交接文档不提交，除非用户要求）。

## 八、第二轮（goal round 1）逐宏定位结论

### 8.1 `qXXXX` 立即数语义（已彻底查清，之前 7.4 的说法要修正）

x86inc 源 `x86inc.asm:1855-1866`：`qXXXX` 的 4 个十进制数字是 **左起 = d3,d2,d1,d0**，
`imm = d3<<6 | d2<<4 | d1<<2 | d0`。`shufps dst,src1,src2,imm` 语义为
`dst[0]=src1[d0], dst[1]=src1[d1], dst[2]=src2[d2], dst[3]=src2[d3]`，且**高
128-bit lane 用各自 +4 下标**。模型 `V_SH(r,a,b,X,Y,Z,W)` 已按 qXYZW 原样传参
（X=d3,Y=d2,Z=d1,W=d0）实现，并用 `objdump` 真 codelet 的立即数
（q1010=0x44、q2332=0xBE、q1320=0x78、q2301=0xB1、q1100=0x50、q3322=0xFA）
交叉核对过。另注意 x86inc `AVX_INSTR shufps, sse, 1, 1, 0`（`x86inc.asm:1797`）
的 commute 标志会把 `shufps %dst,%src1,%src2,imm` 降成
`vmovaps %dst,%src1; vshufps %dst,%dst,%src2,imm`；**但 `dst==src1` 时无差异**，
FFT4/FFT8/FFT16 里的 shufps 大多属于这种情形。

### 8.2 已用“真 codelet 中间值”逐宏对拍（金标 = 插桩 asm 槽位）

金标做法：`make_tx_float_dbg.py` 生成的 `tx_float_dbg.asm` 在 `fft_sr_float_avx2`
内插入 `vmovaps [ff_tx_dbg_slots+slot*32], ymm`；`asm_dbg_random.c` 用**真
AVTXContext**（不能手写假结构）直接调 codelet 再 dump 槽位。同一份随机输入喂
给模型对应宏，逐 lane 比。

- **FFT8（SSE 版，tx_float.asm 173-207）**：模型 pre/post 与真槽位 0-7
  **逐位一致** ✓（`model_fft8_check.c`）。
- **FFT8_AVX（214-244）**：模型与独立 asm 宏（`fft8avx_standalone.asm`，用
  `objdump` 验证过的立即数）**0/16 diffs** ✓。之前 16/16 的根因是 `V_SH`
  把 qXXXX 当 LSB-first，已修正。
- **FFT16（253-308）偶数输出 m0/m1**：模型与真槽位 12/13 **逐位一致** ✓。
  修正点：asm 274 `shufps %5,%5,%3,q2301` 用的是 **o0**（%3），而 273
  `shufps %6,%4,%4,q2301` 用 **o1**（%4）；模型原先两个都用了 o1，已改成
  `z6=SH(o1,o1,q2301)`、`z5=SH(zz,o0,q2301)` 两条独立路径。
- **FFT16 奇数输出 m2/m3**：仍不符 ✗。真槽位 14/15 vs 模型，只有每 128-bit
  lane 的低两 float（索引 0,1,4,5）一致，高两（2,3,6,7）不同。追到
  `y = V_PERM(y56, s16_perm)`：以最后一个 FFT16（tx2）为例，真 y（槽 220）
  = `[-1.524039,-1.584510,-1.550670,2.539883,-0.222434,-2.516628,-0.677884,-1.361957]`，
  模型 = `[-1.524039,-1.584510,-0.716111,1.494745,-0.222434,-2.516628,-0.332198,1.161231]`。
  由 `y56[i]=s8[i]+s8sign[swap]` 反推：`s8[0]+s8[4]` 与 `s8[1]-s8[5]` 一致，
  **`s8[2]+s8[6]` 与 `s8[3]-s8[7]` 不符**。而 `s8 = o1*s16_mult_odd1 +
  z6*s16_mult_odd2`，`z6=SH(o1,o1,q2301)` → `z6[2]=o1[3], z6[6]=o1[7]`。
  故**首要嫌疑 = FFT4 输出的 o1 在 lane 3/7 不对**（独立 FFT4 对拍确实见到
  odd 的 lane 3/7 各 1 个 diff）。
- FFT4 的 x86inc  lowering 细节（objdump 0x14d8a）已记录在
  `full_disasm.txt`；注意独立 NASM 迷你函数若用 `vshufps` 3 操作数形式，
  必须与 x86inc 的 commute 重写完全一致才有意义 —— 本轮两次手写迷你 FFT4
  都因没对齐这点得到误导性结果，**下一轮不要信独立 FFT4 迷你 asm 的结论，
  直接以真 codelet 槽位为准**。

### 8.3 当前 blocker 与下一步

- 模型 fwd 仍 `512/512 complex diffs`（`fft64_scalar_probe.c`），inv=1 尚未实现。
- 下一步：只修 FFT4 的 odd lane 3/7。最稳办法是给插桩 asm 再加一个槽位，
  在**真 FFT16 的 `FFT4 %3,%4,%5` 之后** dump `%4`（o1），拿到 8 个真值，
  与模型 `FFT4(o0,o1)` 后的 o1 逐 lane 比；据此确定是 q1010/q2332 哪一个
  src 次序或 mask 写错。**不要整体猜、不要改算法为朴素 FFT。**
- 修完 FFT4 后重跑 8.2 各项对拍，再依次校验
  `SPLIT_RADIX_COMBINE`（槽 16-23）、`.64pt_deint`（槽 32-51）。
- 全程未动任何已跟踪源码、未 commit；唯一未跟踪文件仍为本交接文档。

## 九、第二轮续（同 round 1，重大进展）

### 9.1 已彻底修复：所有标量 helper 的 **别名（aliasing）bug**

这是本轮最关键的发现。C 的 `V r, const V a, const V b` 参数传的是**数组指针**，
`V_SH(b,b,r,1,3,2,0)` 这类 dest==src 的调用在逐元素写 `r[i]` 时会污染后续要读的
`b[j]`（寄存器/asm 无此问题）。已给所有**交叉下标**的 helper 加临时数组：
`V_SH`、`V_P2`、`V_PERM`、`V_LP`、`V_HP`、`V_MD`、`V_MH`（`V_ADD/V_SUB/V_MUL/
V_XOR/V_ADDSUB` 是同下标逐元素，安全）。

修复后，用真 codelet 插桩槽位逐宏对拍（同一随机输入）：
- **FFT4** 与真 codelet 完全一致（槽 230/231：模型/真值逐位相同）✓
- **FFT8（SSE）** 与真槽位 0-7 一致 ✓
- **FFT8_AVX** 与独立 asm 宏 0/16 diffs ✓
- **FFT16** m0/m1/m2/m3 与真槽位 12-15 **全部逐位一致** ✓
  （含 8.2 提到的 o0/o1 分流修正）

### 9.2 剩余唯一断点：`SPLIT_RADIX_COMBINE`

`.32pt` postCOMB 模型 vs 真槽位 16-23：每个 128-bit lane 的**前两个 float 一致**，
后面不一致。例：m0 模型 `[2.833099,-4.086182,-6.637046,-0.171998,...]`，真
`[2.833099,-4.086182,-6.367400,-0.051639,...]`。说明 COMB 的前半（twiddle 装载、
P2、第一组 mul）基本对，但 `mulps/addsubps` 之后的某处 lane 次序/掩码不对。

**下一步（明确）**：给 `make_tx_float_dbg.py` 在 `SPLIT_RADIX_COMBINE` 内部分阶段
（尤其 asm 448-493 的 `shufps %12/%13`、`movshdup %10`、`addsubps`、`xorps
%15,[mask_pmpmpmpm]` 之后）插槽，dump 真 `%10..%17`；与模型 `q10/q11/s12..s17`
逐 lane 比。重点怀疑 `q2200/q1133/q0022` 的 q 码与 `wim` 表布局
（`tab32+4` 的 vperm2f128 0x23：低=tab[8..11]、高=tab[4..7]）。

修好 COMB 后再查 `.64pt_deint`（槽 32-51）。模型 fwd 仍 512/512 diffs，
全部来自 COMB 及之后；inv=1 未实现。全程未动已跟踪源码、未 commit。

## 十、【里程碑】FFT-64 标量模型已与真 codelet 逐位一致（fwd + inv）

**结论：`.scratch/wmavoice/fft64_scalar_model.c` 现在与默认 ffmpeg 的
`fft_sr_float_avx2` len=64 输出逐位相同（forward 与 inverse 都是）。
随机 300 组、每组 64 complex，fwd `0/19200`、inv `0/19200` diffs。**

复现命令：

```powershell
docker run --rm --entrypoint bash `
  -v "D:\project\FFmpeg-n9.0.2\moonbit\.scratch:/work" `
  ffmpeg-moonbit-ffref:nine-dbg -lc `
  "cd /work/wmavoice && gcc -O2 -mavx2 -I/usr/local/include -I/work/wmavoice \
   model_validate.c /usr/local/lib/libavutil.a -lm -lpthread -latomic \
   -o model_validate && ./model_validate"
```

### 10.1 达成这一步所需的全部修正（按发现顺序）

1. **`qXXXX` 立即数是 MSB-first**：`V_SH(r,a,b,d3,d2,d1,d0)`，
   `dst[0]=src1[d0]`… `dst[4+i]` 用各 lane 的 `+4` 下标。
2. **所有交叉下标 helper 的别名 bug**：`V_SH/V_P2/V_PERM/V_LP/V_HP/
   V_MD/V_MH` 全部改用临时数组。
3. **FFT4 的 x86inc lowering**：`vshufps` 的 src1/src2 与 NASM 源行顺序相反，
   以 `objdump` 的 0x14d8a 处为准重写。
4. **FFT16 的 o0/o1 分流**：asm 273 用 `%4`(o1)、274 用 `%3`(o0)，是两条
   不同路径（`z6`/`z5`），不能合并成一个 `z8`。
5. **`.32pt` COMB 的 m9 布局**（关键！）：真值是
   `[tab32[5],6,7,8, tab32[1],2,3,4]`，**不是** `vperm2f128 0x23` 推出来的
   `[tab32[8..11],tab32[4..7]]`。同理 `.64pt` 两组 twiddle：
   - 第一组 `tw_o = [tab64[13],14,15,16, tab64[9],10,11,12]`
   - 第二组 `tw_o = [tab64[5],6,7,8, tab64[1],2,3,4]`
   **教训：twiddle 布局一律以插桩 asm 的实际 dump 为准，不要按 q 码/imm 推理。**
6. **`.64pt_deint` 的 store 偏移**：`out + k*mmsize` 中 `mmsize=32 字节=8 floats`，
   所以 `out+k*mmsize` = 浮点下标 `8k`。且 1459-1460 的 `movaps` 是写回
   **输出缓冲**（float 8..15 / 40..47），覆盖第一段的 extract。
7. **deint 第二段寄存器映射**：`SPLIT_RADIX_COMBINE 0, m0,m2,m1,m3` 之后，
   asm 里的 `m0/m1/m2/m3` 分别是宏的 `%2/%3/%4/%5` = `m0s/m2s/m1s/m3s`。
   因此 `LP(m0s,m2s)`、`LP(m1s,m3s)`，store 里 `out+6*mmsize+16` 用 `m1s`。
8. **FMA 分支（最后 15 个 float 的差异来源）**：真 `fft_sr_float_avx2`
   **确实走 FMA 分支**（`objdump` 可见 `vfmaddsub213ps`/`vfmsubadd213ps`/
   `vfmadd132ps`），尽管 codelet 名是 avx2。需要改的三处：
   - `SPLIT_RADIX_COMBINE`：`V_FMADDSUB/V_FMSUBADD`（并去掉 `xorps %15/%17`）
   - `FFT16` 的 `fmaddps %6,%6,[s16_mult_odd2],%4` → `fmaf32`
   - `SPLIT_RADIX_COMBINE_LITE` / `_HALF`：`V_FMADDSUB/V_FMSUBADD`，
     `_HALF` 里 `movaps %10,[mask]` 在 FMA 分支紧跟两个 FMA 之后。
   模型里 `V_FMADDSUB(a,b,c)` = 偶数道 `a*b-c`、奇数道 `a*b+c`（单次舍入）。

### 10.2 下一步（进入 MoonBit 落地）

1. 新增 `libavcodec/wmavoice_tx_simd.mbt`：把 `fft64_scalar_model.c` 翻成
   MoonBit（`Float` 数组模拟 8 float lane；shuffle 用显式下标）。
   **必须先确认 MoonBit 有无 fma**；若无，需自己实现单次舍入的 fma —— 这是
   bit-exact 的前提，不能退化成 `a*b+c` 两次舍入。
2. MoonBit 侧同样要避开第 9.1 条的**别名**问题（写临时数组）。
3. 接进 `wmavoice_tx_rdft.mbt` 的 `rdft_r2c/c2r(128)`；DCT-I/DST-I 不动。
4. 验证：三流端到端对 `ref.s16` diff=0 → `moon check --target all` →
   wasm/wasm-gc realdata 回归。
5. 收口：`wmavoice_realdata_wbtest.mbt` 断言目标由 `ref_c` 改 `ref.s16`，
   README/§643 改写验收口径，提交。

**当前仓库状态：仍未改动任何已跟踪文件、未 commit；唯一未跟踪文件为本交接文档。**
新增 scratch：`model_validate.c`（批量逐位校验）、`ulp_quant.c`（差异统计）、
`ops_test.asm/.c`、`p2_test.asm/.c`（SIMD op 语义验证）、
`stage_bitexact.c`（按阶段逐位对拍）。

## 十一、【关键前提已验证】MoonBit 侧能拿到真正的单次舍入 fma

这是 MoonBit 落地的**可行性闸门**，已实测通过，不必再怀疑：

- MoonBit **没有** `Float::fma` 之类的标量 fma（core 里搜不到）。
- 但 `@simd.f32x4_relaxed_madd(a, b, c)`（`moonbitlang/core/simd`，
  `#doc(hidden)` + experimental，需在 `moon.pkg` 里
  `options("allow-experimental-packages": ["moonbitlang/core/simd"])`）
  **在 wasm 与 wasm-gc 两个交付目标上都做单次舍入融合**。
- 验证方法（务必照做，别只信文档那行 “fusion is implementation-defined”）：
  `.scratch/fmaprobe/` 是独立 min-module 探针，把 C `fmaf` 的 200 组随机
  `(a,b,c) -> result` 位模式（`.scratch/wmavoice/fma_vectors.txt`，
  由 `gen_fma_vectors.c` 生成）喂给 MoonBit 的 madd 比对：
  - `moon run --target wasm .` → `madd vs C fmaf: 0 / 200 mismatches`
  - `moon run --target wasm-gc .` → `0 / 200`
  - 判别 fusion 的最小例子：`a=b=1+2^-12, c=-(1+2^-11)`，
    fused 得 `5.9604645e-8`，unfused 得 `0`；实测 madd 给前者。
- **陷阱**：`@simd.f32x4_relaxed_nmadd` 在本引擎**不融合**（实测
  `nmadd(fa,fa,fc) = -2.0009765625`，明显是两次舍入）。所以 `a*b±c` 一律
  写成 `f32x4_relaxed_madd(a, b, ±c)` —— 即模型里的 `V_FMADDSUB`/`V_FMSUBADD`
  必须分别翻成 `madd(a,b,-c)` / `madd(a,b,c)`（按 lane 的奇偶选符号），
  **不能**用 nmadd。
- 用 `Float::reinterpret_from_int(0x...)` / `.reinterpret_as_uint()` 做位级比对。
- 注意 `f32x4_splat`/`extract_lane` 每 lane 一次调用开销不小；落地时应在
  `wmavoice_tx_simd.mbt` 内部用 `Bytes`/`FixedArray[Float]` 做 8-lane 容器，
  只在真正需要融合的那几个乘加点调用 `relaxed_madd`（本模型只有
  `SPLIT_RADIX_COMBINE`、`_LITE`、`_HALF`、`FFT16` 四处共 9 个乘加点）。

## 十二、【已完成】SIMD 逐位对齐交付（本轮收口）

**目标达成：页面要求的"WMA Voice 对默认 ffmpeg SIMD 路径逐位对齐"已完成。**
三份 FATE CBR 流对默认 ffmpeg 参考 `ref.s16`：

| 流 | 解码样本 | vs 默认 ffmpeg | vs `-cpuflags 0` |
| --- | --- | --- | --- |
| `streaming_CBR-7K`  | 132,007 | **diff=0 max=0** | diff=87 max=1 |
| `streaming_CBR-11K` | 132,007 | **diff=0 max=0** | diff=107 max=1 |
| `streaming_CBR-19K` | 263,953 | **diff=0 max=0** | diff=1797 max=210 |

（"vs C 路径"那列现在是预期的固有差异，方向反过来印证了对齐对象已切换到
默认 ffmpeg。）

### 12.1 交付物（新增/修改）

新增（均为独立子包 `libavcodec/wmavoice_tx_simd/`，见下方 12.5）：
- `wmavoice_tx_simd.mbt`（约 1,415 行）——`fft_sr_float_avx2`
  FFT-64 的逐 lane MoonBit 转写，`pub fn wmavoice_tx_fft64_gather_simd`
  与既有 `wmavoice_tx_fft64_gather` 同签名，可直接互换。
- `wmavoice_tx_simd_wbtest.mbt`（约 496 行）——由**真实 AVX2 codelet**
  采出的 8 组金标向量（4 fwd + 4 inv，raw f32 位模式）+ 两个 parity map，
  以及按位回放这些向量的 2 个 test。

修改：
- `libavcodec/wmavoice_tx_rdft.mbt`：新增
  `wmavoice_tx_parity_revtab_64_fwd/_inv`（split-radix parity map，
  **与 `ptwo_revtab` 不同**）、`wmavoice_tx_fft64_map` 选择器、
  `wmavoice_tx_use_simd_fft` 开关、`wmavoice_tx_fft64_try_simd` 分发钩子
  （按 target 用 `#cfg` 二选一，`js` 上没有融合因此回退 C codelet）。
- `libavformat/wmavoice_fixture_wbtest.mbt`：新增 `*_ref_simd`（默认
  ffmpeg 的 S16 PCM）三份夹具。
- `libavformat/wmavoice_realdata_wbtest.mbt`：8 项回归的断言目标由
  `ref_c` 改为 `ref_simd`。
- `scripts/gen_wmavoice_fixture.mbtx`：同时产出两种参考。

### 12.2 关键实现要点（踩过的坑，务必保留）

1. **parity map 与 ptwo_revtab 是两张不同的表**。RDFT-128 的 fwd/inv 必须
   在选 SIMD codelet 时用 parity map，否则包络正确但频谱被置换 —— 这个
   错误最初表现为整条流几乎全错（diff≈125796），不是 ULP 级。
2. **`inv` 不需要建模**：codelet 只读 `ctx->len`(偏移0) 和 `ctx->map`
   (偏移8)，从不读 `ctx->inv`；fwd/inv 是同一函数体配不同 map。已用
   `objdump` 确认（`check_inv_codelet.c`）。
3. **FMA 是必须的**：真 `fft_sr_float_avx2` 走 FMA 分支（`vfmaddsub213ps`
   /`vfmsubadd213ps`/`vfmadd132ps`），共 4 处需要融合：
   `SPLIT_RADIX_COMBINE`、`_LITE`、`_HALF`、`FFT16` 的
   `fmaddps %6,%6,[s16_mult_odd2],%4`。不融合时模型有 15～44 个 float
   差 1 ULP（`ulp_quant.c` 可量化）。
4. **MoonBit 的融合 fma**：`@simd.f32x4_relaxed_madd` 在 **wasm 与
   wasm-gc** 上真融合（与 C `fmaf` 200/200 位一致），在 **js 上不融合**；
   `relaxed_nmadd` **不融合**，所以 `a*b±c` 一律写成 `madd(a,b,±c)`。
   因此 `#cfg` 的可用集合是 `native`/`wasm`/`wasm-gc`（含 wasm-gc，这一
   点与 `idct_v128.mbt` 等旧文件的 `native|wasm` 不同 —— 本文件验证过
   wasm-gc 可用，且本项目 realdata 回归跑在 wasm-gc 上）。
5. **twiddle 表布局不要按立即数推理**：`.32pt` 的 m9 =
   `[tab32[5..8], tab32[1..4]]`；`.64pt` 两组 `tw_o` 分别是
   `[tab64[13..16], tab64[9..12]]` 和 `[tab64[5..8], tab64[1..4]]`。
   全部以插桩 asm 的实际 dump 为准。
6. **`.64pt_deint` 的 store 偏移**：`out + k*mmsize` 中 mmsize=32 字节
   = 8 floats，所以是浮点下标 `8k`；且 `movaps [out+1*mmsize], tmp1` 等
   两处是写回输出缓冲、覆盖前一段的 extract。
7. **别名**：所有交叉下标的 SIMD helper 必须用临时数组，否则
   dest==src 时逐元素写会污染后续读。

### 12.3 验证证据（全部实跑）

- 模型 vs 真 codelet：`.scratch/wmavoice/model_validate.c`，
  300 组随机向量 → fwd `0/19200`、inv `0/19200`。
- MoonBit 移植 vs 真 codelet：`moon test -p milkbobo/ffmpeg-moonbit/libavcodec/wmavoice_tx_simd`
  在 wasm 与 wasm-gc 上均 **2/2 通过**（逐位回放 8 组金标向量，共 1024 个
  f32 字，0 差异）。更早的 `.scratch/simdcheck/`（
  `python .scratch/wmavoice/build_simdcheck.py` 生成）给出同样的
  `trial replay: 0 / 1024 f32 words differ`，可作为交叉印证。
- 端到端：三流 `diff=0 max=0`（见上表），wasm 与 wasm-gc 均如此。
- `moon check --target all`：0 错误。
- `moon test -p milkbobo/ffmpeg-moonbit/libavformat`：wasm 1087/1087、
  wasm-gc 1087/1087，含重定目标后的 8 项 WMA Voice 回归。
- **已知限制**：`libavcodec` 整包 `moon test` 在 Windows 上仍触发命令行
  32K 上限（既有问题，见 `doc/agent.md`），但本削片的回归已拆到独立子包，
  可常规执行，不再依赖 scratch 探针。

### 12.4 仍未做

- 编码器路径、WMAPro-in-WMAVoice 音乐帧（与本次对齐目标无关）。

### 12.5 子包拆分（把 12.3 的回归从 scratch 提升为常规测试）

`libavcodec` 已有 234 个 `*_wbtest.mbt`，在 Windows 上令 `moon test` 的
命令行超过 32K；把新的金标 wbtest 放进主包会导致它根本无法执行。故按
`av1_mc_core` / `aac_mdct_tx` 的既有模式拆出独立包：

```
libavcodec/wmavoice_tx_simd/
  moon.pkg                  # math + simd；warnings=-alert_experimental
  wmavoice_tx_simd.mbt      # 实现 + 自带 tab32/tab64
  wmavoice_tx_simd_wbtest.mbt  # 金标向量 + 2 个 test
```

要点：
- `libavcodec/moon.pkg` 以 `@wmavoice_tx_simd` 别名 import 该子包；
  `wmavoice_tx_rdft.mbt` 的调用写作
  `@wmavoice_tx_simd.wmavoice_tx_fft64_gather_simd(...)`。
- 子包**不能** import `libavcodec` 取 `wmavoice_tx_tab_32/64`（循环依赖），
  因而自带同构表：用与主包 `wmavoice_tx_pow2_tab` 完全相同的表达式
  （`Float::from_double(@math.cos(i.to_double() * freq))`）构造，逐位一致。
  端到端三流 `diff=0` 也反向印证了这一点。
- 金标向量并入 wbtest 文件而非单列 fixture：同包内不能用 `@包名.` 前缀，
  而把 fixture 留成独立文件又会在非 test 构建触发 `unused_value` 警告。
- 原先 subagent 为消警告而 `pub` 掉的 `mask_mmppmmmm` 已删除：它属于
  upstream 的 inverse 模板，本实现只走 forward body + 不同 parity map，
  没有代码路径会用到（见 12.2 第 2 点）。
