# Agent handoff：WMA Voice 解码迁移（2026-11-29 第二轮）

## 结论

**WMA Voice 解码核心已与 FFmpeg 9.0.2 的 C 代码路径逐位一致。** 三条 FATE 流（7K/11K/19K）
完整解码 132007/132007/263953 个样本，与 `ffmpeg -cpuflags 0`（纯 C 路径，即本轮移植的
av_tx C codelet 选择）的 S16 输出 **diff=0 max=0**。对默认 ffmpeg（AVX2/FMA SIMD FFT）
的差异（87/107/1797 个样本，max 1/1/210）与 C 参考自身两条路径之间的差异特征完全一致，
是上游 SIMD codelet 与 C codelet 的固有差异，不是移植 bug。

对比基线（`.scratch/wmavoice/`）：

- `streaming_CBR-{7K,11K,19K}.ref.s16`：默认 ffmpeg（linuxserver/ffmpeg:9.0.2）输出。
- `streaming_CBR-{7K,11K,19K}.ref_c.s16`：同一镜像加 `-cpuflags 0` 的输出（**验收基准**）。
- 两条 C 参考互差：7K 87 个样本 max 1、11K 107 个 max 1、19K 1797 个 max 210。

验收口径待尧哥拍板（见文末「待尧哥确认」）：要么按 C 路径逐位一致（已完成），要么追平
默认 ffmpeg 的 SIMD 路径（需再移植 `tx_float.asm` 的 `fft_sr` AVX2/FMA codelet，工作量大）。

## 续轮收口（2026-11-29 下午，本文「下一步」A 已全部完成）

1. **清理已做**：删除 `libavcodec/wmavoice_probe/`、playback 的 `wmavoice_tmp_debug`、
   `WmaVoiceDecoder::wmavoice_tmp_state`、全部 trace 设施与临时 `pub` 标记，`gb` 无用字段
   一并删除。`speex_libm.mbt` 已还原到未修改状态。
2. **固化测试已做**：新增 `scripts/gen_wmavoice_fixture.mbtx` 与
   `libavformat/wmavoice_fixture_wbtest.mbt`（三流 WMA + `ref_c` PCM 内嵌），以及
   `libavformat/wmavoice_realdata_wbtest.mbt`（8 项：codec core ×3、统一播放、init 边界、
   截断包/WMAPro 位、跨包 cache、flush）。注意 base64 字面量按 **8,000 字符**分块：
   1,000 字符分块会让 wasm init 函数触发 `local count too large`。
3. **WAV tag 已做**：`libavformat/wav.mbt` 的 `0x000A => "wmavoice"`。
4. **文档已做**：README 表格行 + 「WMA Voice 解码」命令行小节；`doc/PORTING_HISTORY.md`
   新增 §643。
5. **验证**：`moon fmt` → `moon info` → `moon check --target all`（0 错误，
   31 项既有 unused 警告，其中 6 项来自 WMA Voice 的死代码/字段，不影响行为）；
   新回归 wasm 8/8、wasm-gc 8/8。`moon fmt` 会顺带改写的生成文件
   `wasm_probe/main/main.mbt` 已还原（项目惯例：勿手改）。
6. **仍待拍板/未尽**：文末「B. 验收口径」与「C. 已知未尽事项」不变；若要追平默认
   ffmpeg 的 SIMD 路径，仍须移植 `tx_float.asm`。

## 当前仓库状态（未 commit）

已修改：

- `libavformat/asf.mbt`：① format tag `0xA => "wmavoice"`（上一轮已有）；② 新增 Extended
  Stream Properties Object（GUID `40A4D0D2-07E3-D211-97F0-00A0C95EA850`）解析
  `asf_parse_ext_stream_properties`——三份 FATE 样本的 stream properties 藏在扩展流属性
  的嵌套对象里，没有它 `av_asf_open` 直接报 "not an ASF file"。结构：start/end time、
  bitrate、28 字节保留、stream number、language、time-per-frame、names、payload
  extensions、然后可选的嵌套 Stream Properties 对象。
- `libavformat/playback.mbt`：`AudioDecoder` 增加 `WmaVoice` 变体；`MediaFile::audio_decoder`
  的 AsfAudio 分支接 `wmavoice_decoder_new`；`playback_wmavoice_frames`（逐 codec packet
  喂解码器，一个 packet 内可出多个 superframe，错误时丢弃该 packet 余量继续——对应 C 里
  ffmpeg 丢弃出错 packet 的行为）；`playback_wmavoice_flush`（EOF 喂空 packet 直到解码器
  不再产出，对应 C 的 `AV_CODEC_CAP_DELAY` 空 packet 冲刷；最多尝试 8 次防挂）；
  `AudioDecoder::flush` 分发。
- `libavcodec/wmavoice.mbt`、`wmavoice_dsp.mbt`、`wmavoice_frame.mbt`、`wmavoice_lsp.mbt`、
  `wmavoice_postfilter.mbt`、`wmavoice_superframe.mbt`：**全部用原生 `Float`（f32）重写**，
  覆盖上一轮的 Double+`wmavoice_f32` 模拟版本。
- 新增 `libavcodec/wmavoice_libm.mbt`：glibc 2.43 的 `sinf/log10f/expf/powf` 移植（见下）。
- 新增 `libavcodec/wmavoice_tx.mbt`、`wmavoice_tx_rdft.mbt`：C 版 av_tx 移植（见下）。
- `libavcodec/speex_libm.mbt`：`speex_cosf` 临时改 `pub`（探针用，交付前还原为 `fn`）。
- `scripts/gen_wmavoice_tables.mbtx` + `libavcodec/wmavoice_tables.mbt`：float 表直接生成
  `Float` 字面量（不再包 `wmavoice_f32`），uint8 表仍为 `Int32`。生成器输出
  `let chunk : Array[T] = [...]` 分块避免 wasm init local overflow。

**临时物（已全部清理，见「续轮收口」）：**

- `libavcodec/wmavoice_probe/`：探针包（moon.pkg + e2e_test.mbt + trace_test.mbt，
  内嵌三份流和参考 PCM 的 base64）。用 `moon test libavcodec/wmavoice_probe --target wasm`。
- `libavcodec/wmavoice_superframe.mbt` 头部的 trace 设施（`wmavoice_dumping`/
  `wmavoice_dump_left`/`wmavoice_trace_setup`/`wmavoice_hex`/`wmavoice_tf`/`wmavoice_ti`）
  及散布在 wmavoice/postfilter 文件里的全部 `wmavoice_tf/ti` 调用。
- `libavformat/playback.mbt` 末尾的 `MediaFile::wmavoice_tmp_debug`（引用了
  `WmaVoiceDecoder::wmavoice_tmp_state`，一并删）。
- 上述 pub 临时标记：`wmavoice_sinf/expf/powf/log10f`、`speex_cosf`、
  `wmavoice_tx_fft5/7/9/13/fft64`、`wmavoice_tx_rdft_fwd/inv/dct_i/dst_i`——探针删除后把
  `pub fn` 还原为 `fn`（`wmavoice_tx_rdft_fwd/inv/dct_i/dst_i` 被 postfilter 同包使用，
  保持私有即可）。
- `.scratch/wmavoice/`：夹具、参考 PCM、C 侧插桩脚本（`instrument_c*.py`、`tx_vec.c`、
  `tx_tables.c`、`libm_vec.c`、向量文件）、探针生成器（`e2e.py`+`e2e_tail.mbt`、
  `mkvec.py`）、`fix*.py` 补丁脚本。`.scratch/FFmpeg-n9.0.2` 已重配为最小
  wmavoice 解码构建（含插桩 `libavcodec/wmavoice.c`，原版备份在
  `.scratch_wmavoice_ref.c`——注意这个备份文件本身在 scratch 树根，不要提交）。

## 本轮完成的五层对拍（全部通过）

1. **glibc float libm**（`wmavoice_libm.mbt`）：`sinf`（ARM optimized-routines，含
   reduce_fast 路径）、`log10f`（CORE-MATH bc385c2）、`expf`/`exp2_inline`、`powf`
   （log2_inline + exp2_inline，TOINT_INTRINSICS=0 路径）。在 glibc 2.43 容器生成
   24858 个随机向量（`libm_vec.c` → `libm_vectors.txt`），**全部逐位一致**（剩 26 个
   `|x|≥120` 的 cosf 越界用例 wmavoice 不可达；cosf 复用 Speex 移植）。
   常数坑：exp2 表索引掩码是 31 不是 63；sinf 的余弦多项式表项 1 是 `-cos`（常数项
   -1.0 要单独乘回）；powf 的多项式用未缩放的 `__exp2f_data.poly` 而非 `poly_scaled`。
2. **C 版 av_tx**（`wmavoice_tx*.mbt`）：`ff_tx_fft64_ns` split-radix（fft4/8/16/32/64 +
   sr_combine）、`fft7/fft9/fft5`（含 5 的 m1/m2/m3 变体经 PFA 复用 plain 版）、
   `fft_naive_small(13)`、`ff_tx_gen_ptwo_revtab`/`ff_tx_gen_compound_mapping`、
   `rdft_r2c/c2r`(128)、`rdft_r2r_mod2`(126)、`rdft_r2i_mod2`(130)、`dctI`(64)、
   `dstI`(64)。从 minimal libavutil 生成 1000 组随机向量（`tx_vec.c`，输入在调用前
   memcpy 快照——av_tx 会改写输入缓冲！），**逐位一致**。
3. **ASF 解复用**：Extended Stream Properties 嵌套对象（见上）；三流 packet 拼接与
   ffmpeg 一致。
4. **解码器逐级插桩对拍**：C 侧用 `.scratch/FFmpeg-n9.0.2` 的插桩 `wmavoice.c`
   （`WVTRACE=n` 环境变量，dump 前 n 个 superframe 的 sf/bd/cpv/exc/lpc/syn/zex/ksm/
   rsy/log/mxmn/mnmn/lga/eng/dct/dst/phs/irdc/rem/cir/tlt/ird/den/out/agc/sam，浮点按
   位模式 hex），MoonBit 侧 `wmavoice_trace_setup(n)` + 同名 dump（`trace_test.mbt`）。
   8 个 superframe 共 1114 行 trace，前 782 行逐位一致，第一个分歧精确定位（见下）。
5. **端到端**：三流 S16 输出与 `-cpuflags 0` 参考 diff=0。

## 本轮修复的 bug（按发现顺序，均为实码 bug）

1. **帧类型 VLC 只生成了短码**：旧代码 `for length in 1..<7` 按 `lengths[symbol]==length`
   过滤，8/10/12/14 位码全部缺失 → 大量 "invalid frame type VLC"。重写为
   `ff_vlc_init_from_lengths` 的规范码生成（按符号序，长度增长时 `(code+1)<<(len-prev)`），
   匹配循环改为 `1..<=14`。
2. **packet header 在续包上被误解析**：C 只在 `size % block_align == 0`（新 codec
   packet）时解析头；中间版本在每次调用都解析 → 位漂移。
3. **superframe cache 写入偏移**：末包缓存路径先 `sframe_cache_size = remaining` 再拷贝，
   导致写到错误偏移（cache 内容全零）。C 的 PutBitContext 写位置与 size 计数是分离的：
   先在当前 cache_size 偏移写入，再 `size += nbits`。
4. **copy_bits 的 gb 推进语义**：C 的 `copy_bits` 只通过 gb 读 sub-byte 余数
   （`rmn_bits = min(get_bits_left & 7, nbits)`），整字节部分直接从 `data[size-rmn_bytes..]`
   拷贝，gb 只前进 rmn_bits——失败 resync `skip(spill - cnt + get_bits_count())` 依赖这一
   语义（最终位置 = cnt + spill + 2·rmn）。`wmavoice_copy_bits` 已按此精确复刻。
5. **postfilter 历史拷贝目标**：`memcpy(&synth_pf[-lsps], &synth_pf[size-lsps], ...)` 的
   目标是 `synth_filter_out_buf[16-lsps..]`，不是 `[0..lsps)`。
6. **lspd2lpc 的 lpc2 索引**：`lpc2[-h]` 是 `lpc[2*half-1-h]`，误写成 `half-1-h` 导致
   LPC 后半系数全错（表现：每流第 5~10 个样本即发散）。
7. **相位索引语义**：C `255 + av_clip(lpcs[64], -255, 255)` 是先把 float **截断成 int**
   再 clip（`av_clip` 的 int 版）；误写成先 float clip 再截断时，
   `255.0f + (-0.041f)` 截断成 254 ≠ 255。`wmavoice_phase_index` 改为 to_int 后 clamp，
   三个调用点都要 `255 +`。
8. **`last_coeff` 的 idx 漏加 `255 +`**（`wmavoice_postfilter.mbt` 的
   `lpcs[64] - 2*lpcs[63]` 行）。
9. **相位分离循环缺尾递减（最后一个实码 bug）**：C 的
   `for (n = 63;; n--) { A组; if (!--n) break; B组; }` 中 A 组只跑奇数 n、B 组只跑偶数 n；
   MoonBit 的 `while true` 缺循环尾 `n--`，导致 A 组在全部 n 上执行并覆盖 B 组刚写的槽位。
   由于 `lpcs[64]` 很小，±lpcs[64] 的截断大多相同，只在跨整数边界的 k 处不同——表现为
   sf#6 的 phs[45]/[46] 两 token 分歧。补上尾递减后三流全部 diff=0。

## 下一步（按顺序）

### A. 清理与固化（已完成，见「续轮收口」；下列为原始清单）

1. 删 `libavcodec/wmavoice_probe/`、playback 的 tmp_debug、superframe/postfilter/frame
   里的全部 trace 设施（`wmavoice_tf/ti` 调用与 `wmavoice_superframe.mbt` 头部设施），
   pub 还原（清单见上）。
2. 新增正式 realdata 测试（参照 `siren_realdata_wbtest.mbt` / `gen_siren_fixture.mbtx`）：
   - 三流 base64 内嵌（wma + `-cpuflags 0` 参考 PCM，断言 diff=0）；
   - codec core 直测（`wmavoice_decoder_new` + `decode_packet` 循环）；
   - 统一播放（`decode_audio_file`）；
   - 边界：坏 extradata 长度、坏 denoise strength、坏 VBM tree、截断 packet、
     WMAPro-in-WMAVoice 位、跨包 cache（7K 流天然覆盖）；
   - 注意 wasm 命令行长度，按文件跑（`moon test <file> --target wasm`）。
3. `scripts/gen_wmavoice_fixture.mbtx` 从 `.scratch/wmavoice` 重新生成夹具。
4. WAV tag `0x000A => "wmavoice"`（`libavformat/wav.mbt`，可确认的 WAV 包装才接）。
5. README 表格行 + 命令行小节 + PORTING_HISTORY 新 §（两条要点建议：相位循环尾递减
   与 av_clip 的先截断后 clip；Extended Stream Properties 嵌套解析）。
6. `moon fmt` → `moon info`（审阅 .mbti，不提交 pkg.generated.mbti——按项目惯例）→
   `moon check --target all`。不要跑完整 `moon test`（Windows 命令行长度限制）。

### B. 验收口径（需尧哥拍板）

- C 路径逐位一致已达成。若要求对默认 ffmpeg 也逐位一致，需移植
  `libavutil/x86/tx_float.asm` 的 `fft_sr_float`（AVX2/FMA）+ `ff_tx_gen_split_radix_
  parity_revtab` 的 scatter/gather 映射——参照 VP9/AV1 片对 SIMD 的处理惯例
  （sipr/opus 等解码片历来按 C 路径验收，s16 容差按格式另定）。
- 若接受 C 路径口径：19K 对默认 ffmpeg max 210 LSB 建议在 README/测试里如实记录。

### C. 已知未尽事项

- `WmaVoiceDecoder::flush` 现在是 `wmavoice_reset`（对应 C `wmavoice_flush`，seek 用）；
  EOF 冲刷走 playback 层的空 packet 路径，与 C 的 ffmpeg 交互一致。
- `decode_packet` 的 `self.gb` 字段已无实际作用（每次调用新建 BitReader），清理时可删。
- wasm-gc 未单独验证；固化测试后按项目惯例跑 `--target wasm-gc` 专项。
- `libavcodec/wmavoice_tables.mbt` 的 `denoise_power_table` 是 12×64=768 项
  `Array[Float]`，索引 `strength*64+idx` ✓ 已验证。
- C 侧插桩树（`.scratch/FFmpeg-n9.0.2`）的 configure 已是 minimal wmavoice 构建；
  若要重跑 trace：`WVTRACE=n ./ffmpeg -v quiet -y -cpuflags 0 -i <wma> -f crc out.crc`，
  stderr 即 trace。**`-v quiet` 必须加**，否则 av_log 会插进 trace 行。

## MoonBit 语法/工程注意（本轮新增坑）

- `String[i].to_string()` 是把 UTF-16 码元转成十进制字符串，不是字符——取字符用
  `s.get_char(i)`（返回 `Char?`，需 unwrap）或 `c.to_char().to_string()`。
- `UInt32 >> UInt` 才合法；`Float.to_int()` 截断向零（与 C 的 float→int 转换一致）。
- `Ref[T]` 全局可变状态需显式类型标注 `Ref::new(false)` 会推断失败，写
  `let x : Ref[Bool] = Ref::new(false)`。
- `moon.pkg` 的 import 列表项必须逗号分隔（尾项也要）；探针包引用 libavformat 时会
  拉起整个播放栈，wasm 下没问题。
- `assert_eq` 在 wasm 测试驱动里对超长字符串会崩（`Map::at` unreachable），超长失败
  信息用 `fail(msg)`。
- `.mbtx` 脚本的 import 必须在文件头 frontmatter（`---\nimport {...}\n---`）。
- 插桩 C 参考时 stderr 会与 av_log 交错破坏 trace 行——ffmpeg 加 `-v quiet`。

## 验证基线（当前全绿）

```bash
export PATH="/c/Users/milkb/.moon/bin:$PATH"
moon run scripts/gen_wmavoice_tables.mbtx   # 重新生成 Float 表
moon check --target wasm                    # 0 错误（wasm-gc/native 未跑）
moon test libavcodec/wmavoice_probe --target wasm          # e2e + trace（临时）
moon test libavformat/wmalossless_realdata_wbtest.mbt --target wasm   # 3/3
moon test libavformat/siren_realdata_wbtest.mbt --target wasm         # 4/4
```

端到端数字（MoonBit vs `-cpuflags 0` 参考）：7K diff=0、11K diff=0、19K diff=0。
