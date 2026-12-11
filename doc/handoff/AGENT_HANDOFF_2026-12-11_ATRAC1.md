# 交接文档：ATRAC1 解码 + AEA 读取（2026-12-11）

任务来源：尧哥「继续迁移没有专利的音频和其他功能过来」。本片交付 ATRAC1 无专利解码链
（解码器 + AEA 容器 + 门面接线 + 真实向量对拍），**全部完成并回归通过，未提交**。
下一片是 ATRAC3（盘点已开始，见文末）。

## 1. 交付内容（全部未提交，工作区状态见 `git status`）

### 新文件
| 文件 | 内容 |
| --- | --- |
| `restricted/audio_decode/atrac1.mbt` | ATRAC1 解码器（atrac1.c + atrac1data.h）。`Atrac1Decoder::new(channels)`（1–8）+ `decode_frame(buf) -> Result[Array[Array[Double]], String]`（±1 刻度平面行，512 样本/声道，包 = 212×channels 字节）。`pub const AT1_SU_SAMPLES = 512`。 |
| `restricted/audio_decode/atrac_common.mbt` | `atrac.c` 公共件：`atrac_sf_table`（64 项）、48 抽头 QMF 窗、`atrac_iqmf`（签名 `(inlo, lo_off, inhi, hi_off, n_in, out, out_off, delay, delay_off, temp)`，Float 数组）。ATRAC3/3+ 复用。 |
| `restricted/format_decode/aea.mbt` | AEA 容器（aeadec.c）：`av_aea_probe(buf) -> Int32`、`av_aea_open(data) -> Result[AeaTrack, String]`（2048 字节头、Latin-1 title/artist、channels/frames）、`AeaTrack::packet_data(data, i)`。 |
| `restricted/tx_float/`（moon.pkg + tx_float.mbt + tx_float_wbtest.mbt） | split-radix FFT float32 移植（tx_template.c）。公开 `TxMdctInv::new(len, scale)` + `run(dst, dst_off, src, src_off)`。**仅供解码方向**。 |
| `libavformat/atrac1_realdata_test.mbt` | 门面真实向量测试（`decode_audio_file` → `samples()` + `to_wav_s16()` 双路径）。 |
| `restricted/format_decode/atrac1_realdata_test.mbt` | 解码器真实向量测试（AEA 读 → `Atrac1Decoder`）。 |
| `scripts/emit_atrac1_vectors.py` | 向量生成器（docker `ffmpeg-903-ref:n9.0.3`，stdin base64 喂入，零转录）。 |
| `doc/handoff/AGENT_HANDOFF_2026-12-11_ATRAC1.md` | 本文档。 |

### 修改文件
- `restricted/audio_decode/moon.pkg`：+`restricted/tx_float`。
- `restricted/float_dsp_v128/float_dsp_v128.mbt` + `_wbtest.mbt`：**修移植错位**——`vector_fmul_window_v128` 的 `wj` 应为 `win[w_off + len + jc]`（原 `win[jc]`）、hi 输出应写 `dst[dst_off + len + jc]`（原 `dst[jc]`）。该内核此前无真实调用方，ATRAC1 是第一个消费者；包测试 10/10（wasm）复跑通过。
- 门面接线：`libavformat/probe.mbt`（`Format::Aea` + probe 表）、`probe_container.mbt`、`playback.mbt`（`Aea` 解包分支 + `AudioDec::Atrac1`）、`playback_dump.mbt`、`restricted_format_exports.mbt`；`libavcodec/still_image/exports.mbt` + `libavcodec/still_image_exports.mbt` 导出 `Atrac1Decoder`。
- 白名单：`restricted/source-files.txt` +7（共 391 项，CRLF）、`restricted/decode-packages.txt` +1（`restricted/tx_float/tx_float.core`）、`restricted/compiled-packages.txt` 不变。
- `scripts/check_port_notices.py`：+4 条 CHECKS（atrac1/atrac_common/aea/tx_float），56 文件通过。
- 文档：`restricted/README.md`（audio_decode 加 ATRAC1、format_decode 加 AEA、新 tx_float 行）、`doc/FORMAT_DISTRIBUTION.md`（首行登记、§1.2 ATRAC 行拆 ATRAC1/3/3plus + Wattenberg 到期表、§5.1 三行、§5.5 批次 7、§6 ATRAC1 行）、`README.md`（支持表 ATRAC1 行、容器清单 MD STUDIO AEA、「### ATRAC1 解码」用法小节）、`doc/PORTING_HISTORY.md` **§773**。

## 2. 关键事实（下游必须知道）

- **保真度线**：参考逆 MDCT 走 AVX2 汇编核（`mdct_inv_float_avx2` + FMA3），舍入顺序与
  float32 标量移植不同 → 按 s16 ≤ 1 LSB 验收（仓库先例：WMA Pro/Vorbis/Cook）：
  - FATE `test_tones_small.aea` 全样本（231 单元）：144/236544 个值恰差 1；
  - FATE `chirp_tone_10-16000.aea` 全样本（952 单元）：866/974848 个值恰差 1；
  - wasm 与 wasm-gc 结果一致。**不要追求浮点逐位一致**。
- **两个已修的结构 bug**（复盘见 §773）：① `at1_imdct_block` 的谱读取位置 `pos` 在 C 里
  定义在频带循环外跨三带累加（低 0→128、中 128→256、高 256→512），写进循环内会让中/高
  带从谱头重读（症状：端到端偏差 49102）；② 门面曾对 ±1 刻度行多除一次 32768。
- **chirp 样本坑**：末尾 46 个 sound unit（906..951）扫频已过 11 kHz 高带边缘，解出全零；
  首个有声单元是 43。测试截段用 706..905（解码器）与 860..899（门面）。
- **C 语义坑**（atrac1.mbt 内已有注释）：`unpack_dequant` 里两个 `get_bits` 在同一表达式，
  GCC 按实参从右到左求值（先读 3 位 tab3 索引再读 2 位 tab2）；`max_quant` 是 double 除法
  后舍入到 float32；长块尾部 240 样本拷贝会越界写低/中带数组 16 个 float（死数据，移植时
  裁剪掉）；逆 MDCT 的 band 反转条件是 `band_num != 0`（C 把 band_num 当 rev_spec 传）。
- **`TxFft::run` 不是自然序进/自然序出**：输入要按逆 revtab 散写
  （`map[-p & (len-1)] = i`，`fft.re[map[i]] = x[i]`，p = `txf_split_radix_permutation(i, len, false)`），
  输出自然序、正向 DFT。wbtest 里有逐位模型。
- **门面约定**：解码器 `decode_frame` 返回 ±1 刻度浮点行（WMA Pro 同款），门面不再除 32768。
- **AEA 截段法**：`cut(aea, first, count)` = 2048 字节头 + 从单元 first 起的 count 个块
  （块 = 212×channels）；截段参考必须从同一截段重新解出（`emit_atrac1_vectors.py` 已封装）。

## 3. 已完成的回归（全部通过）

- `python scripts/check_port_notices.py`：56 文件通过。
- `moon check --target wasm` / `wasm-gc`：0 error；新文件 0 warning（既有 warning 只剩
  `libavcodec/tx_float_v128/moon.pkg` 与 `restricted/float_dsp_v128/moon.pkg` 的 unused_package）。
- 隔离快照回放（CI 步骤本地复刻，脚本 `.scratch/at1snap.sh`）：source-files.txt 与
  git 交付清单逐项一致；compiled/decode/encode 三清单与实际 `.core` 吻合（12/17/11）；
  `restricted/browser` wasm-gc 构建 + 3/3 测试。
- CI 式包测试（`scripts/_run_pkg_tests.sh`，日志 /tmp/at1-pkg-tests.log）：**ok=7 bad=0**
  ——`tx_float` 2、`float_dsp_v128` 10、`format_decode` 10、`audio_decode` 42、
  `libavcodec/still_image` 0、`cmd/decode-audio` 29、`libavformat` wasm-gc **1423/1423**
  （wasm 因 `local count too large` 回退 wasm-gc，与 CI 相同）。
- CLI 实测：`cmd/decode-audio` 输出 WAV 与参考 144 个抽检值各差 1。

## 4. 环境与工具坑（本轮再次确认）

- docker：`export MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL="*"`；挂载文件有同步缓存问题，
  输入走 `base64 -d > /tmp/...` + stdin；`--rm` 只能写在脚本文件里（rm-guard 按词拦
  `rm/rd/del/erase`，**heredoc 里含这些词的中文叙述也会误伤**——长内容一律 Write 成
  `.scratch/` 下脚本再 `python -I` 执行）。
- 本机无 C 编译器，`--target native` 不可用；CI 只用 wasm / wasm-gc。
- grep 是 ugrep 包装：搜源码用 `command grep -a` 或 `git grep`（会静默跳过含 NUL 文件）。
- MoonBit 新坑（详单见记忆 `moonbit-toolchain-pitfalls`）：Float 位模式→Float 要重组
  指数（+896）尾数（<<29）；`Array::make(n, 0)` 推断成 Int 要先 `let zero : Int32 = 0`；
  单行 lambda 后接 `)` 解析失败；黑盒测试调本包函数要 `@包名.xxx`。

## 5. 下一片：ATRAC3 解码（已完成的盘点）

- 上游：`D:\project\FFmpeg\libavcodec\atrac3.c`（1045 行，36KB）+ `atrac3data.h`（107 行）。
  两个解码器注册：`atrac3`（extradata 14 字节 WAV / 12 或 10 字节 RM，RM 流要 descramble）
  与 `atrac3al`（无损壳，共用解码核，OMA `ATRAC3AL`）。
- **容器接线现状**（仓库已有）：OMA 探测/解包在 `libavformat/oma.mbt` + `probe.mbt`
  （`Format::Oma`，扩展 `oma,omg,aa3`）；RealMedia 在 `libavformat/realmedia*.mbt`
  （`A_REAL/ATRC` → atrac3）；WAV 走 riff `0x0270`。**解码器缺位**，接线只需在
  `playback.mbt` 补 `AudioDec` 分支。
- 解码核复用 `atrac_common.mbt` 的 `atrac_iqmf`/`atrac_sf_table`；需新增：增益补偿
  （`ff_atrac_gain_compensation`，建议并入 atrac_common）、7 张 VLC 表（`ff_vlc_init_from_lengths`
  风格，仓库有 VlcBook 可参照）、512 点逆 MDCT（`TxMdctInv::new(512, ±1/32768)`，注意
  `AV_TX_FULL_IMDCT` 语义与 imlt 的 `odd_band` 谱反转）、RM descramble（`decode_bytes`，
  0x537F6103 异或，off≠0 时 C 只是报 sample 未实现）、联合立体声（字节反序 + sync 0xF8
  跳过 + reverse_matrixing + channel_weighting）。
- 对拍样本：FATE `atrac1/` 之外在 `rmcure/at3. rm`…——**实际用**
  `fate-suite/at3/mc_sich_at3_066/105/132_small.wav`（单声道三种码率；联合立体声可在
  fate-suite 里找 `atrc` 样本或用 RM）。生成器可仿 `emit_atrac1_vectors.py`。
- 验收线不变：s16 ≤ 1 LSB（该解码器同样走 AVX2 逆 MDCT）。
- 之后：ATRAC3+（`atrac3plus.c` 68KB + `atrac3plus_data.h` 96KB，OMA；FATE
  `at3p_sample1.oma`、`sonateno14op27-2-cut.aa3`）→ ATRAC9（拟 `pending_review/`，
  FATE 无样本）。

## 6. 尚未做 / 提醒

- **本轮全部改动未提交**（尧哥未要求提交；本仓库 trunk-based，提交需尧哥发话）。
- `.scratch/` 下的脚本（at1snap.sh、append_773.py、atrac_dl/ 样本、atrac1_ref/、
  txharness/）都在提交范围外，可随时清理（走 `zcode-trash`）。
- 记忆 `audio-codec-status.md` 尚未更新到本片（§773 已落在 PORTING_HISTORY，交接完
  可顺手把记忆表推进到「§773 ATRAC1 完成」）。
