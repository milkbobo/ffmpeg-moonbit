# 交接：受限构建扩展（无专利格式物理搬迁）

日期：2026-12-08。状态：**批次 1（图像全家）+ 音频批次 2 全部完成
（FLAC/PCM/MP1/2/3/Opus/Vorbis），双端构建绿、全模块 `moon check`
0 errors、libavformat 1386/1386 与受限包测试全绿。下一步从「下一步」
第 5 步（音频批次 3）开始。**
本文件是唯一交接入口，配合 [doc/FORMAT_DISTRIBUTION.md](doc/FORMAT_DISTRIBUTION.md) 阅读。

## 0. 当前状态（接手第一件事）

无遗留未验证命令。接手后直接按「下一步」推进；每完成一个批次照旧跑双端
验证（第 6 节两条命令）+ `moon test --target wasm-gc --no-render -p
milkbobo/ffmpeg-moonbit/libavformat`。

## 1. 任务背景

尧哥的目标：把「无专利问题」格式的实现从主树**物理搬进** `restricted/` 目录树，
使受限构建覆盖全部可全球分发的格式；按分类×方向组织为三层
（`shared` = 公共件/结构体、`image_decode`/后续 `audio_decode` = 解码、
`image_encode` = 编码）。分类依据与专利结论全部在
[doc/FORMAT_DISTRIBUTION.md](doc/FORMAT_DISTRIBUTION.md)（本轮已重写并三轮查证落定，
全文 7 章：无专利/不对称/有专利/待核/目录映射/受限范围/流程）。

工作模式（已验证高效，务必沿用）：
1. `cp` 原文件到受限三层（结构体和双向公共件进 `shared`，纯解码进
   `image_decode`，纯编码进 `image_encode`；文件头加一行
   `// Moved to the restricted ... package on 2026-12-08.`）。
2. 跨包引用改限定名：`@shared.X`（shared 里的符号）、类型如
   `@shared.JpegHuffman`。**限定 sed 之后必须跟一步
   `s/@shared\.@shared\./@shared./g` 去重**（重复限定是最常见翻车点）。
3. 原 `moon.pkg` 补 import、白名单 `restricted/source-files.txt` 登记、
   两级桥加符号（见第 3 节）、`zcode-trash` 原件。
4. 双端验证：`moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted`
   + `moon check --target wasm`。**两个都 0 errors 才算批次完成。**
5. 跨包构造的结构体改 `pub(all)`（BmpImage/PcmWave 先例）；
   跨包调用的方法放开 `pub`。

## 2. 已完成明细

### 分类与查证（文档，已完成）
- FORMAT_DISTRIBUTION.md 重写完毕：全球市场四档分类、E-AC-3/AAC-LC/AMR
  分家、aptX HD 拆向、MPEG-2 马来西亚例外（TS 专利到 2035-09-08）等
  全部落定且带来源。**这部分不需要再动，除非新增格式。**

### 批次 1a：七格式（双端绿，已验证）
BMP、PCX、DPX、TGA、SunRaster、SGI、Radiance HDR，各三层。
### 批次 1b：TIFF（cp+sed 法）+ GIF（libavformat 侧首桥）
- GIF：`libavformat/moon.pkg` 直连 restricted 两包 + 新文件
  `libavformat/gif_exports.mbt` 统一 `using` 绑定（**绑定是包级顶层，
  一个文件声明即可，多文件声明会撞名 [4051]**）。
### 批次 1c：JPEG 2000 + DDS（轻）+ MJPEG/JPEG-LS + idct 公共件（重）
- idct 全家（`idct.mbt`/`idct_v128.mbt`/`dctref.mbt`）进 shared；
  根包 `idct.mbt` 缩编为 `clip_uint8`/`clip_uintp2`（AAC/AC-3/Cook/
  G.723.1/HEVC 还在根包用）。
- 根包 `moon.pkg` 已导入 `restricted/shared`；mpeg12 子包和
  `wasm_probe/main/main.mbt`（全量 API 表面冒烟清单）咬走的 20 个 IDCT
  符号已全部过两级桥。

### 音频批次 2（已完成，双端绿）
- FLAC：`flac_decode.mbt`/`flac_frame_extent.mbt` → image_decode；
  `flac_encode.mbt` → image_encode。CRC/MD5 改用 `@shared.av_crc*`/
  `@shared.av_md5_sum`。
- 新增 `restricted/shared/md5.mbt`（libavutil md5 副本，FLAC STREAMINFO 用；
  根包 libavutil 原件保留）。
- 新增 `restricted/shared/bit_reader.mbt`（根包 bitstream.mbt 的 BitReader
  副本；根包原件留给 H.264/HEVC/AAC 头解析）。
- 新增 `restricted/shared/bluray_lpcm.mbt`（声道表/mask/order/slot，
  解码编码双向用）。
- PCM 家族：`pcm_dvd`/`bluray_lpcm`/`s302m` → image_decode；
  `s302m_encode`/`bluray_lpcm_encode` → image_encode；`pcm_daud` 拆两半
  （decode/encode 各一份，内嵌 `reverse_byte_bits` 表副本——该表住在
  dsd.mbt，是待核格式不能带）。
- **子包搬迁首例**：`libavcodec/lossless_dsp_v128/` 整体迁入
  `restricted/lossless_dsp_v128/`（FLAC 用；根包 moon.pkg 改指向
  restricted 路径，根包其他用户（ALAC/TAK/APE/WavPack）**零改动**——
  默认别名同名）。`restricted/compiled-packages.txt` 已加
  `restricted/lossless_dsp_v128/lossless_dsp_v128.core`。
- ALAC 借用 flac 帮手：四个帮手已放开 pub + 过桥（`S302mEncoder` 同批
  补过桥），全模块 check 复核 0 errors。

### 音频批次 2 收尾：MP1/MP2/MP3（已完成，双端绿）
- 解码：`mp3_decode`/`mpa_layer12`（+4 个 wbtest/realdata 文件）→
  image_decode。编码：`mp3_encode`+`mp3_enc_*` 5 文件、`mpa_encode` →
  image_encode。**双向件**：`mp3_dsp`（合成滤波/MDCT/定点帮手）、
  `mp3_tables`（Layer III 码表）、`mpa_layer12_tables`（Layer I/II 码表 +
  `mpa_l2_select_table`）→ shared（被解码/编码两侧引用）。
- **子包搬迁第二例**：`libavcodec/mpegaudiodsp_v128/` 整体迁入
  `restricted/mpegaudiodsp_v128/`；根包用户已全部迁走，根包 moon.pkg
  直接删除该 import。`restricted/shared/moon.pkg` 与 image_encode 补
  import。
- **MPA 帧头拆进 shared**（交接预告的场景成真）：audio_headers.mbt 的
  MPEG audio 段（`MpaDecodeHeader`/`MpaStreamInfo`/`ff_mpa_check_header`/
  `avpriv_mpegaudio_decode_header`/`ff_mpa_decode_header`/两张表）迁入
  `restricted/shared/mpa_headers.mbt`；根包 audio_headers.mbt 只留 AAC
  ADTS 段，libavformat/wasm_probe 经两级桥 `@shared` 块转发，**引用处
  零改动**。`audio_headers_wbtest.mbt` 引用改 `@shared.`。
- **根包定点帮手缩编**（照 idct 先例）：根包 mp3_dsp.mbt 重写为小帮手
  副本（`mul64`/`mulh`/`mull`/`clip_int16`），供留根包的 ADX/GSM/
  Opus-Silk/QOA/SBC 使用；musepack7 的 `dct32`/`apply_window`/
  `synth_window` 三处引用改 `@shared.`（都在 shared mp3_dsp 已 pub）。
- 桥新增：`type Mp3Decoder`/`Mp3Pcm`/`Mp3EncodeConfig`/`Mp3Encoder`/
  `MpaEncodeConfig`/`MpaEncoder`/`MpaDecodeHeader`/`MpaStreamInfo` +
  `new_mp3_decoder`/`decode_mp3_stream`/`mp3_encoder_new`/`mp3_encode_*`
  ×5/`mpa_encoder_new`/`mpa_encode_config`/`avpriv_mpegaudio_decode_header`/
  `ff_mpa_check_header`/`ff_mpa_decode_header`/`ff_mpa_freq_tab`/
  `ff_mpa_bitrate_tab`/`apply_window`/`dct32`/`exp_table`/`expval_table`/
  `l3_unscale`/`table_4_3_exp`/`table_4_3_value`（wasm_probe 全量表面咬
  出来的）。
- 白名单：source-files.txt 增 24 条（含 mpegaudiodsp_v128 四件）、
  compiled-packages.txt 增 `restricted/mpegaudiodsp_v128/mpegaudiodsp_v128.core`。
- 文档：restricted/README.md 与 FORMAT_DISTRIBUTION 第 5.1/6 章已补
  MP1/2/3 行。

### 音频批次 2 收尾：Opus（已完成，双端绿）
- 解码（image_decode）：`opus_decode`/`opus_resample`/`opus_silk`/
  `opus_silk_tables`/`opus_rc`/`opus_pvq`/`opus_celt_{decode,alloc,bands,
  energy,spectrum,coefficients,synthesis,windows}` + 全部 wbtest/test。
- 编码（image_encode）：`opus_encode`/`opus_enc_{alloc,bands,celt,math,
  psy,psy2,rc,tables}`。
- shared（双向）：`opus_head`/`opus_packet`（mux/demux 双向）、
  `opus_celt_math`（含 CeltVector/`opus_celt_result`/CeltSpectrumError，
  priv→pub 放开）、`opus_celt_tables`（含 alpha/beta 粗能量表）、
  `opus_pvq_tables`（PVQ 缓存 + `opus_pvq_get`/`opus_pvq_lookup`，自
  opus_pvq.mbt 拆出——pvq 主体带 OpusRangeDecoder 方法必须留在
  image_decode）、`opus_head_test`/`opus_packet_test`。
- 子包第三例：`libavcodec/opusdsp_v128/` → `restricted/opusdsp_v128/`；
  根包 moon.pkg 删 import，image_decode/image_encode 各加。
- 根包残留依赖：ra144.mbt 用 `opus_rc_isqrt` → 根包 mp3_dsp.mbt 缩编
  文件补副本；musepack/ADX 等已在本批前处理。
- wbtest 替换：`@libavutil.av_md5_alloc/init/update/final/sum`、
  `av_base64_decode` → `@shared`；`av_bessel_i0`（opus_resample 用）→
  新增 `restricted/shared/bessel.mbt` 副本。
- 黑盒测试（*_test.mbt）原走 `@libavcodec.` 公共 API，迁入后改本包
  未限定名；源文件的 ```mbt check``` 文档块含 `@libavcodec` 的按坑 6
  降级为 ```text```（9 个文件 10 处）。
- 桥新增：`type OpusDecoder`/`OpusHead`/`OpusEncodeConfig`/`OpusEncoder`/
  `OpusRangeEncoder` + `opus_rc_init`/`opus_pvq_size`/`opus_pvq_unrank`/
  `opus_parse_head`/`opus_parse_packet`/`opus_parse_packet_with`/
  `opus_enc_atan2f/cosf/expf/log2f/rintf/sinf/tables_probe`/
  `opus_encoder_new`/`opus_encode_config`（wasm_probe + fixture 包咬出）。
- fixture 包 `libavcodec/opus_encode_vectors`、`opus_hybrid_pcm_vectors`
  **原地保留**（自包含：数据无 import、测试走桥），作为受限桥的黑盒
  回归（7/7 + 1/1 绿）。
- 白名单：source-files.txt 增 41+8 条、compiled-packages.txt 增
  opusdsp_v128.core。
- 验证：全模块 check 0 errors；image_decode 37/37、shared 5/5、
  opusdsp 2/2、opus_encode_vectors 7/7、hybrid 1/1、libavformat 1386/1386。

### 音频批次 2 收尾：Vorbis（已完成，双端绿）——**批次 2 全部收官**
- 解码（image_decode）：`vorbis.mbt`/`vorbis_tables.mbt`/
  `vorbis_interop_wbtest.mbt`（interop 真数据回归走
  `@shared.av_base64_decode`）。
- 编码（image_encode）：`vorbis_encode{,2,3}.mbt`/`vorbis_enc_tables.mbt`/
  `vorbis_encode_wbtest.mbt`。
- **子包第四/五例**：`vorbisdsp_v128/` → restricted/vorbisdsp_v128（仅
  vorbis 用）；`float_dsp_v128/` → restricted/float_dsp_v128（wma/speex/
  siren/ra288/nellymoser/cook 等根包待核用户**经根包 moon.pkg 重指向、
  零改动**——lossless_dsp 先例）。
- **受限包间引用首例**：image_encode（moon.pkg）import image_decode——
  vorbis 编码链复用解码侧的 `VorbisFloor1Entry`/`vorbis_len2vlc`/
  `vorbis_ready_floor1_list`/`vorbis_floor1_render`/`vorbis_nth_root`
  与 `vorbis_vwin`/`vorbis_floor1_inverse_db_table`（已放开 pub）；
  `vorbis_encode_wbtest` 用 `@image_decode.vorbis_decoder_new` 做回环。
- 根包新副本：`libavcodec/vorbis_bitwriter.mbt`（VorbisBitWriter，TTA
  encode 在用）；`restricted/shared/mdct_naive.mbt`（`ff_tx_mdct_naive_fwd`
  副本，vorbis_encode3 用——根包 wma_encode.mbt 原件保留，批次 5 WMA
  迁移时并入）。
- 桥新增：`type VorbisDecoder` + `vorbis_decoder_new`（image_decode 块）；
  `vorbis_encoder_new`/`vorbis_e2e_tone`/`vorbis_e2e_split_extradata`
  （image_encode 块）。
- 白名单：+8 vorbis 文件 + 8 子包文件 + mdct_naive；compiled-packages
  + float_dsp_v128.core/vorbisdsp_v128.core。
- 验证：全模块 check 0 errors；image_decode 38/38、image_encode 6/6、
  float_dsp 10/10、vorbisdsp 1/1、libavformat 1386/1386。

## 3. 机制备忘

- **两级桥**：`libavcodec/still_image/exports.mbt`（子包，`pub using
  @image_decode/@image_encode/@shared {...}`）→ `libavcodec/still_image_exports.mbt`
  （根包，`pub using @still_image {...}`）。外部包（libavformat、mpeg12、
  wasm_probe、cmd/*）全部走 `@libavcodec.X` 限定路径，桥上补符号即零改动。
  类型别名必须写 `type X`；**方法不随 `pub using` 走，跨包方法要在定义处放开 pub**。
- **wasm_probe/main/main.mbt 是全量 API 表面清单**：每搬一个符号都要检查
  它是否被这文件引用（`moon check` 的 `Value X not found in package
  \`libavcodec\`` 就是它报的），报了就过桥。
- **白名单**：`restricted/source-files.txt`（快照清单，按路径排序）+
  `restricted/compiled-packages.txt`（编译产物清单，仅新包才加）。
  子包 wbtest 随包走（idct_v128_wbtest 留根包的教训：它依赖根包测试生态）。
- **audio_headers.mbt 留根包**：AAC/MPA 混合件，AAC 还在根包。
- **zcode-trash 还原语法**：`zcode-trash -r 2026-12-08/NNNNNN-NNN`（要带日期目录）。
- 本次会话已 trashed 的原件全部可还原（编号在各自批次记录里，
  或 `zcode-trash -l` 查）；git 层面这些文件显示为 D，提交时即为移动。

## 4. MoonBit 坑清单（本会话实战踩过）

1. `using` 绑定是**包级顶层**，同包多文件声明同名 → [4051] 撞名。
2. `const` 必须**大写**（[3002]），`let` 才能小写。
3. 跨包构造需要 `pub(all) struct`；`pub struct` 字段私有（跨包只读 OK，
   构造不行）。
4. 方法不随 `pub using` 走：跨包调用方法要在定义包放开 `pub fn`。
5. 类型过桥必须 `type X` 前缀（[4187]），值符号直接写名。
6. 受限包**禁止 import libavcodec/libavutil**（源码边界）；文档里的
   ```mbt check``` 块若引用 `@libavcodec` 会被 check 拦——改 ```text``` 围栏。
7. **CRLF 文件上 GNU sed 的 s// 经常静默不命中**（本会话实测）；
   靠 sed 改 moon.pkg 一类小文件不可靠，用 Edit 工具。批量限定名替换用
   PowerShell `[regex]::new()` + `[IO.File]::ReadAllText/WriteAllText`
   （UTF8 no BOM），替换前打计数、替换后抽查；**PS5 不支持 `[regex]"x" + y`
   拼接，必须 `[regex]::new()`**。
8. core 包（math/simd）按需加进受限包的 moon.pkg；
   shared 已有 math+simd。
9. `moon check` 会查 ```mbt check``` 文档块；`moon build` 不查——
   **受限 build 绿 ≠ check 绿**，两道都要过。
10. 多个 `Error [4021] Value X not found` 聚合排查法：
    `moon check 2>&1 | grep -a -B1 -A5 "Error: \[" | grep "mbt:\|╰───" | sort | uniq -c`。
11. **zcode-trash 在这台机器的 PS 里直接 `&` 调 bash 包装脚本静默无效**
    （exit 0 但文件不动）。必须 `node "$env:USERPROFILE\.zcode\cli\bin\zcode-trash.mjs" <路径>`，
    相对/绝对路径都可以；每次 trash 后 `Test-Path` 复核。
12. **这台机器跑不了 libavcodec 根包整包测试**（命令行超长，见
    doc/handoff/AGENT_HANDOFF_2026-12-08_MPEG12.md「环境注意」，既有问题）；
    `moon test --target wasm` 默认后端下 libavformat 会报
    `local count too large`——**用 `--target wasm-gc --no-render`**。
13. 根包多个编解码器共用 mp3_dsp 里的定点小帮手（clip_int16 等）——
    搬走实现时根包要留缩编副本（照 idct 先例），否则 av1/h264/gsm 等
    大片 unbound。
14. moon.pkg 的 `targets` 门控（如 wbtest 只许 native+wasm）会让该文件
    在 `--target wasm-gc` 下静默不参与——数测试个数对不上先查门控。
15. `priv struct`/`priv fn`/`priv suberror` 迁入 shared 后必须放开 pub
    （[4015] has no method / [4021] unbound 的隐蔽来源——def 扫描的正则
    `^(pub )?(fn|struct)` 会漏掉 `pub(all) struct`/`priv`）。
16. `pub suberror` 跨包**只能 match 不能构造**——raise 侧改走定义包的
    构造帮助函数（见 shared/opus_celt_math.mbt 的
    `opus_celt_spectrum_error`）。
17. 根包迁移文件的 ```mbt check``` 文档块若引用 `@libavcodec`，check 报
    [4037]；降级为 ```text``` 围栏时注意真实格式是 `/// ```mbt check`
    （带后缀），正则要 `\b` 收尾。

## 5. 下一步（按序）

1. ~~第 0 条复核~~（已完成）。
2. ~~文档补账~~（FLAC/PCM/MP1/2/3/Opus 均已写入 README 与第 6 章）。
3. ~~音频批次 2 余下：MP1/2/3~~（已完成，见第 2 节）。
4. ~~音频批次 2 余下：Opus~~（已完成，见第 2 节）。
5. ~~音频批次 2 余下：Vorbis~~（已完成，见第 2 节）。**批次 2 全部收官。**
6. **音频批次 3（下一个）**：`g711`/`g722*`/`g726*`/`gsm*`/`g7231*`/`speex_*`/`mace*`/
   通用 ADPCM（`adpcm.mbt` 等，**不含** `adpcm_psx/thp/afc` 与 `adx*`/`rsd_dsp`）。
   注意：gsm/g7231/speex 等还在根包用 `clip_int16`（根包缩编副本已备好，
   迁走后根包副本可再瘦身）。
7. 批次 4：`alac*`/`wavpack*`/`tta*`/`shorten`/`musepack*`/`qoa*`/`ape`/
   `mlp_decode`/`dsd`/`dst`——**注意 alac 依赖 flac 编码帮手（已过桥），
   alacdsp_v128 子包随批迁**；musepack 迁走后根包 `@shared.` 三处引用随包走。
8. 批次 5：`wma*`/`wmapro*`/`wmavoice*`/`wmalossless*`/`siren*`/
   `wmavoice_tx_simd/`/`ac3*`（AC-3+E-AC-3）/`sbc*`/`aptx*`（经典）/
   `ra144`/`ra288`/`realaudio_tables`/ASF 与 RealMedia 容器文件
   （`asf*.mbt`/`oma.mbt` 留待核不含；RealMedia 的 `rm*` 文件按第 1 章
   容器结论可入）。
9. 全部完成后：白名单终核（source-files 逐项存在性 + compiled-packages
   逐项比对）、双端终验、**经尧哥确认后提交推送**（trunk-based，直接 master）。

## 6. 验证基线

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
moon check --target wasm
moon test --target wasm-gc --no-render -p milkbobo/ffmpeg-moonbit/libavformat
```
最后一个已知绿的组合（Vorbis 批次后，批次 2 收官）：受限构建 0 errors、
全模块 `moon check` 0 errors、libavformat 1386/1386、受限包与 fixture
测试全绿（image_decode 38/38、image_encode 6/6、shared 5/5、mpegaudiodsp
2/2、opusdsp 2/2、float_dsp 10/10、vorbisdsp 1/1、lossless_dsp 12/12、
opus_encode_vectors 7/7、hybrid 1/1）。libavcodec
根包整包测试在本机跑不了（既有限制，
见第 4 节坑 12）。
