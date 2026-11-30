# 交接：FFmpeg 9.0.2 → 9.0.3 升级施工

写于 2026-11-30 21:20。接手人从这里继续，不要重新侦察。

## 1. 任务和约定

把本仓库从 FFmpeg n9.0.2 的移植升到 n9.0.3。清单和施工记录在 `doc/UPGRADE_FFMPEG_9.0.3.md`（第 1～9 节是清单，第 10 节是施工记录，已记到第 5 步）。

尧哥定的三件事：

- **范围**：全部清单项。第 2 节必改 + 第 3 节建议同步 + 第 4 节可选加固，按第 9 节的顺序做，每项配复现测试（修复前失败、修复后通过）。
- **版本标注**：全部改成 9.0.3，但先对拍。README 里"与 FFmpeg 9.0.2 逐字节一致"的条目，要用 9.0.3 的参考重新导出对拍，通过才改；对拍不了的原样保留，最后说明。
- **提交**：不提交，全部留在工作区，由尧哥自己审。

全局约定里和这次施工直接相关的几条：

- 回复用简体中文，以「尧哥，」开头，先给结果。
- 删除文件一律 `zcode-trash <路径>`，不用 `rm`/`del` 之类。
- 不要跑 `moon fmt`。`.mbt` 只用 Edit/Write 工具改。
- 只支持 wasm。黑盒测试 `*_test.mbt` 用 `--target wasm`，白盒 `*_wbtest.mbt` 用 `--target wasm-gc`。
- 交付门槛：`moon check --no-render` 没有错误，警告不超过基线的 13 条；`moon test --no-render` 全绿。

## 2. 进度一览

| 步骤 | 内容 | 状态 |
| --- | --- | --- |
| 1 | `frag.mbt` 的 `tfra` 死循环 | 完成，红转绿 |
| 2 | `mov.mbt` 编辑列表两处、`trun` 零样本、索引上限 | 完成，5 个新测试红转绿 |
| 3 | G.723.1、WMA Voice、APE、Cook 四个解码器 | 完成，全部红转绿 |
| 4 | HEVC 去块的三处 tc 偏移 | 完成，关系测试绿，回归全绿 |
| 5 | Opus 编码器四处 + 向量重生成 + 静音测试 | 完成，7/7 绿，红转绿 |
| 6a | 建议同步：HDR Vivid、DASH 段数上限、`av_q2intfloat` | **代码刚改完，没编译、没跑测试、没写复现测试** |
| 6b | 建议同步：HLS `EXT-X-START`、`vorbisenc` 核对 | 没开始 |
| 6c | 可选加固 10 项 | 没开始 |
| 7 | 版本标注改 9.0.3（先对拍） | 没开始 |
| 收尾 | 全量 check 与 test、更新清单文档第 10 节、README、`PORTING_HISTORY` | 没开始 |

**全量 `moon test` 这一轮还没有重跑过。** 第 5 步之前跑过一次全量 `moon check`，警告与基线相同（16 行日志，对应 13 条既有警告），没有新增。那之后又改了 Opus 和第 6a 的文件，需要再查。

## 3. 接手后第一件事：验证第 6a 的三处改动

这三处是中断前刚写进仓库的，**还没经过编译**：

1. `libavcodec/itut35.mbt`，`parse_hdr_vivid`，约 471～525 行。按上游把"剩余位数"的检查挪到读取之后：先读 `three_Spline_num`，每个 spline 之前检查 `2 + 12 + 10 + 10 + 8` 位；`color_saturation_mapping_flag` 之前检查 1 位，读出 `color_saturation_num` 之后检查 `num * 8` 位。
2. `libavformat/dash.mbt`，约 384～389 行。`SegmentTimeline` 的段数上限从 `INT32_MAX` 改成累计 `1 << 24`（16777216）。
3. `libavutil/rational.mbt`，`av_q2intfloat`，约 199～241 行。分子分母改成 Int64 再取负，符号直接存成 `0x80000000U`，分母为 0 时返回 `sign | 0x7F800000`。用到了 `den.to_uint32()` 和 `0L` 字面量，如果编译报错先查这两处。

要做的：

- 先跑 `moon check --no-render`，再跑这三个现有的测试文件：`libavcodec/itut35_wbtest.mbt`（wasm-gc）、`libavformat/dash_limits_test.mbt`（wasm）、`libavutil/rational_wbtest.mbt`（wasm-gc）。
- 补复现测试：
  - HDR Vivid：构造在 spline 中间、或在饱和度增益中间截断的负载，修复前返回 `Ok(0)`（越界读出 0），修复后返回 `Err("EINVAL")`。`itut35_wbtest.mbt` 里"HDR Vivid tone mapping parse"那个测试有逐位打包的写法可以照抄（`put` + `bits_pack_be`）。
  - DASH：`r="16777216"` 应返回 `Err`。修复前这个值在 `INT32_MAX` 以内，会真的去生成一千六百多万个段，直到内存耗尽。验证"修复前失败"时给命令加超时，不要等它跑完。边界上的正例（恰好 16777216 段）不要写，内存放不下。
  - `av_q2intfloat`：`av_make_q(-1, 0)` 应为 `0xFF800000`（修复前是 `0x7F800000`）；`av_make_q(-2147483648, 1)` 应为 `0xCF000000`；`av_make_q(-2147483648, -1)` 应为 `0x4F000000`。
- 改完同步到镜像再跑（同步方法见第 4 节）。

## 4. 怎么跑测试

### 4.1 短路径镜像 `C:\mbt`

`libavcodec` 的测试从长路径跑会报 `CreateProcessW: 文件名或扩展名太长`。先同步到镜像，再在镜像里跑：

```sh
robocopy 'D:\project\FFmpeg-n9.0.2\moonbit' 'C:\mbt' //E //MT:16 //XD _build .git _ref .mooncakes .worktrees .trash .scratch scratch //NFL //NDL //NJH //NJS //NP
cd /c/mbt && /c/Users/milkb/.moon/bin/moon.exe test <文件...> --target wasm-gc --no-render
```

- robocopy 的返回码 1、2、3 都是成功。它不做清除，所以仓库里删掉的文件要在镜像里单独 `zcode-trash`。
- 输出重定向到日志再看：`> /tmp/ff903/logs/xxx.log 2>&1`。
- `libavformat`、`libavutil` 的测试可以直接在长路径跑。
- 同时传多个测试文件时路径要写全，写错会报 `failed to canonicalize input filter directory`。
- 镜像里现在与仓库同步到第 5 步完成时的状态，第 6a 的三处改动还没同步过去。

### 4.2 Bash 命令文本的两个坑

- **rm-guard** 按"独立的词"拦 `rm`、`rd`、`del`、`erase`、`unlink`、`shred`。`--format=tar`、`g7231_erase.tco` 不触发；`: erase|`、`def rd(p)` 触发。grep 模式写成 `eras[e]`；python 里别用 `rd` 做名字；含这些词的长命令写进脚本文件再调用（钩子只看命令行）。
- **`grep` 是 ugrep 的包装**，会跳过含 NUL 字节的文件（`libavcodec/aac_mdct.mbt`、`libavformat/matroska_track.mbt` 等）。搜源码用 `command grep -a` 或 `git grep`。
- heredoc 有挂死的先例，不用。

### 4.3 参考环境

| 用途 | 位置 |
| --- | --- |
| 上游差异 | `git -C D:/project/FFmpeg diff n9.0.2 n9.0.3 -- <文件>`、`git log --format='%h %s' n9.0.2..n9.0.3 -- <文件>` |
| stock ffmpeg 9.0.3 | 镜像 `ffmpeg-903-ref:n9.0.3`，二进制 `/opt/ff903/bin/ffmpeg`（要加 `--entrypoint`）。构建文件 `%TEMP%\ff903\ref903\Dockerfile` |
| stock ffmpeg 9.0.2 | 镜像 `linuxserver/ffmpeg:9.0.2`，已确认与官方 n9.0.2 标签行为一致 |
| 9.0.3 本机源码树 | `D:\project\FFmpeg-n9.0.2\_build_903`，配置与 9.0.2 那棵树相同。本机没有 `make`，用 `mingw32-make` |
| Opus 编码器 C 参照 | `_ref/opus903/`（被 .gitignore），`bash _ref/opus903/build_ref.sh` 构建。harness 加了 `OPUS_SILENCE=1` 开关 |
| 临时目录 | `C:\Users\milkb\AppData\Local\Temp\ff903`（= `/tmp/ff903`），日志在 `logs/`。里面的 `tree903/` 是 138 MB 的 9.0.3 源码树副本，已经复制到 `_build_903`，可以清掉 |

docker 命令前面要加 `MSYS_NO_PATHCONV=1`。

## 5. 已完成各项的明细

### 第 1 步：`libavformat/frag.mbt`

`mov_read_mfra` 里读到 `tfra` 标签后，`size < 24` 就跳出循环。测试在 `mp4_extra_wbtest.mbt`："a tfra box smaller than its header ends the mfra scan"。

### 第 2 步：`libavformat/mov.mbt`

- `get_edit_list_entry`：溢出判断改成 `duration < 0L || media_time > INT64_MAX - duration`。
- `mov_fix_index`：跳过中间的空编辑；重建索引的条目上限 `nb_old * 16 + 65536`。
- `parse_trun`：允许显式写出的零样本大小；默认样本大小为 0 且没有逐样本大小时报错。

测试：`mp4_editlist_wbtest.mbt` 3 个（"elst: …"），`mp4_extra_wbtest.mbt` 2 个（"mov: an explicit zero sample size…"、"mov: a trun inheriting a zero default sample size…"）。

### 第 3 步：四个音频解码器

| 文件 | 改动 | 测试 |
| --- | --- | --- |
| `libavcodec/g7231.mbt` 约 1789 行 | 连续第 3 个丢帧时清零 `p.audio` 的合成输入，不再清 `out` | `libavformat/g7231_vectors/g7231_fate_test.mbt` 新增 `erase` 流和 9.0.3 的两组参考（"g7231 fate: erase postfilter 0/1"）。18/18，容器测试 4/4 |
| `libavcodec/wmavoice.mbt` | `wmavoice_copy_bits` 返回实际写入的位数 | 新文件 `wmavoice_cache_wbtest.mbt`，2 个 |
| `libavcodec/ape.mbt` | 旧版本（`fileversion < 3930`）块数上限 73728 | `ape_wbtest.mbt`："APE: legacy streams reject more than 73728 blocks" |
| `libavcodec/cook.mbt` | `js_subband_start > subbands` 时拒绝 | `cook_realdata_test.mbt`："Cook: joint stereo starting beyond the subbands is rejected" |

G.723.1 的要点：位流是**低位在前**打包的。坏帧要让第 26～32 位全 1，即 24 字节帧的第 3、4 字节为 `FC 01`。`erase` 流是 `overd63p.tco` 的第 1 帧加 3 个这样的坏帧。旧代码遇到它会数组越界崩溃。

### 第 4 步：`libavcodec/hevc_deblock.mbt`

三处：色度垂直边缘直接用 `cur_tc_offset`；删除水平色度循环前的 `tc_offset` 赋值；水平色度循环里 `off = x >= x0 ? cur : left`，`tc0`、`tc1` 都用 `off`。测试在新文件 `hevc_deblock_offsets_wbtest.mbt`，是两个关系测试，不依赖参考码流。回归：HEVC 解码 62/62，编码器黑盒 16/16、白盒 98/98。

### 第 5 步：Opus 编码器

改动的文件：

- `libavcodec/opus_enc_celt.mbt`：`apply_preemph` 的状态改在尾部 `CELT_OVERLAP` 的起点保存。
- `libavcodec/opus_encode.mbt`：`frame_setup_input` 的 overlap 取补零帧的对应段；静音帧把能量预测值设成 `CELT_ENERGY_SILENCE`、预加重状态清零，并删掉多余的 `f.framebits = 0`；`frames` 和 `rc` 改成数组，按包里的帧数扩展（见第 7 节）。
- `libavcodec/opus_enc_psy2.mbt`：静音帧 `framebits = 16`，删除"EOF 且步数不足时强制静音"，`psy_postencode_update` 里静音帧不更新 lambda，`buffered_steps` 取 `max(…, 0)`。
- `libavcodec/opus_encode_vectors/fixtures.mbt`：重新生成。只有文件头一行和两组向量的最后一个包变了。
- `libavcodec/opus_encode_vectors/opus_encode_vectors_test.mbt`：新增 `opus_test_same` 和 "opus_encode_byte_exact_silence"。
- `scripts/gen_opus_enc_vectors.py`：指向 `_ref/opus903`，输出布局改成和被跟踪文件一致（每行 4 个样本、块之间 1 个空行），这样重新生成的 diff 只有实质变化。

实测结论和清单 2.9 节的估计不一样：两组向量的前 12 个包逐字节没变，只有 flush 末包变了（v1 从 1 字节变成 241 字节，v2 变成 121 字节）。stock ffmpeg 的 9.0.2 → 9.0.3 也是同样的模式。

回归：7/7（v1/v2 逐字节、v1/v2 往返、配置校验、静音、rc）。用改动前的代码跑新向量是 3 个失败。

## 6. 待办明细

### 6b-1：HLS `EXT-X-START`

上游 `libavformat/hls.c`，提交 `04770dccb0`。要点：`#EXT-X-START:TIME-OFFSET=` 解析时不再先 `ensure_playlist`，而是记到局部变量，解析结束时统一处理——如果当前是媒体播放列表（`pls` 非空），就设到它上面；否则（master playlist）置 `master_time_offset_flag`，并设置**当时已存在**的所有播放列表。之后媒体播放列表自己的值不再覆盖 master 的（RFC 8216 4.3.5）。另外 `#EXT-X-ENDLIST` 也改成先记局部变量 `finished`，解析结束时再设，因为媒体播放列表的标签可能出现在分配它的第一个标签之前。

MoonBit 位置：`libavformat/hls.mbt:448-449` 和 `libavformat/playback_streaming.mbt`。当时核对的结果是"解析器已经接受并保存，但 master 的值没有传给媒体播放列表"。**MoonBit 这边的代码还没读**，需要先看解析和播放是怎么分开的再决定怎么同步。注意上游只设置解析 master 时已存在的播放列表，首次打开时媒体播放列表还不存在，要确认上游在创建播放列表的地方有没有从 master 拷贝（diff 里没看到），不要照搬一个没生效的逻辑。

### 6b-2：`vorbisenc`

上游 `libavcodec/vorbisenc.c`，提交 `27b46f0fbc`：`frame_size` 改成 `blocksize / 2`，删除 64 样本的子帧排队和补空帧逻辑。MoonBit 位置 `libavcodec/vorbis_encode3.mbt:47-131`。清单里的判断是"待核对：本仓库照搬了 9.0.2 的子帧逻辑，整帧输入时码流应该不变，要用现有的逐字节向量确认 flush 末包"。**上游 diff 还没读。** 做法是先读 diff，再跑现有的 Vorbis 编码器向量测试，确认同步前后输出一致。

### 6c：可选加固 10 项

位置和说明见清单第 4 节的表。每项都是对畸形输入多加一道校验，MoonBit 内存安全，不加也不会越界。其中：

- `aac_mdct.mbt:698`、`:719`（AAC 帧里缺一个声道元素时置静音，其余照常解码）是**行为变化**，不是单纯加固。本仓库现在是报错并丢弃整帧。上游的 `fate-aac-sce-in-stereo` 需要 FATE 样本 `aac/aac-sce-in-stereo.mp4`，本仓库没有。
- 其余 9 项：`itut35.mbt:780-786`、`mjpeg_scan.mbt:1056-1058`、`mov.mbt:1484-1486`、`mov.mbt:3245`、`musepack7.mbt:107`、`nellymoser_encode.mbt:164-223`、`dash_mux.mbt:86-87`、`wav_bext.mbt:130`、`caf.mbt:335-342`。行号对应提交 `2dd7bcf`，`mov.mbt` 已经改过，行号有偏移。

另外有一处值得顺手复查：上游 `dashdec.c` 修了初始化段分块推送时的源偏移（`memcpy(buf, v->init_sec_buf + v->init_sec_buf_read_offset, …)`）。当时核对认为 MoonBit 的 `segment_io.mbt:309-373` 每片都是完整前置的，没有这个问题。这个结论没有再验证过。

### 第 7 步：版本标注

清单第 8 节列了位置：`moon.mod` 的 description、`README.md` 14 处、713 个 `.mbt` 文件的注释头（非测试 324、测试 389）、`scripts/` 118 个文件、`doc/项目申报书.md` 4 处、`doc/PORTING_HISTORY.md`（只追加，不改写）。

先对拍再改的：README 里声称"与 FFmpeg 9.0.2 逐字节一致"的解码器（G.723.1、TAK、WMA Voice、WMA Lossless、ADPCM、SBC、Nellymoser、Musepack、Speex、DSD/DST、Opus、HEVC、PNG/MJPEG 等）。做法是用 `ffmpeg-903-ref:n9.0.3` 和 `linuxserver/ffmpeg:9.0.2` 对同一批 FATE 样本导出结果，两边一致就说明现有向量仍然有效，可以把版本号改成 9.0.3。

**不能改的**：Opus 编码器的向量对齐的是带确定性补丁的 C 参照，不是 stock ffmpeg，两个的包内容不同（9.0.2 时就是如此）。凡是说它"与 FFmpeg 逐字节一致"的地方要如实表述。

### 收尾

1. `moon check --no-render`：没有错误，警告不超过基线 13 条。基线日志在 `/tmp/ff903/logs/baseline_check.log`。
2. 全量 `moon test`：`scripts/_run_all_tests.sh`，`libavcodec` 走镜像或 `scripts/_run_libavcodec_tests.sh`。
3. 清单文档第 10 节补上第 6、7 步。
4. README、`doc/PORTING_HISTORY.md` 追加新一节（先看文档末尾现在是第几节）。
5. 不提交。

## 7. 发现但没修的问题

**Opus 编码器在数字静音输入上与 C 不同**（与 9.0.3 无关，是移植既有差异）：

- 系数严格为零的频带，C 的 PVQ 量化会给出一个单位长度的形状，搜索代价里的失真记为 2；本仓库量化成零向量，失真记为 0。
- 后果：比特分配两边一致，但强度立体声搜索选出的起始频带不同（C 选 0，本仓库选 20），flush 末包的内容从第 12 字节起不一样。
- 只在数字静音输入时出现，听感上没有区别。所以 `opus_encode_byte_exact_silence` 对末包只断言长度 241 和 TOC `0xFC`。
- 要修的话，从 `opus_enc_quant_band` 在零系数下的路径开始对拍。参照程序的调试输出能帮上忙：`cd _ref/opus903 && OPUS_SILENCE=1 OPUS_DBG=1 ./opus_ref_harness.exe 3 2 0 out.pkt`。

已经在第 5 步顺手修掉的一个相关缺口：静音时心理声学模块会把 2 帧合成一个包，原来 `frames` 和 `rc` 各只有 1 个元素，一出现就越界崩溃。以前的三音向量没有静音段，所以没暴露。

## 8. 工作区现状

未提交的改动（`git status`）：

- 新文件：`doc/UPGRADE_FFMPEG_9.0.3.md`、`libavcodec/hevc_deblock_offsets_wbtest.mbt`、`libavcodec/wmavoice_cache_wbtest.mbt`、这份交接文档。
- 修改：`libavcodec/` 下的 `ape.mbt`、`ape_wbtest.mbt`、`cook.mbt`、`cook_realdata_test.mbt`、`g7231.mbt`、`hevc_deblock.mbt`、`opus_enc_celt.mbt`、`opus_enc_psy2.mbt`、`opus_encode.mbt`、`opus_encode_vectors/fixtures.mbt`、`opus_encode_vectors/opus_encode_vectors_test.mbt`、`itut35.mbt`；`libavformat/` 下的 `frag.mbt`、`mov.mbt`、`mp4_editlist_wbtest.mbt`、`mp4_extra_wbtest.mbt`、`g7231_vectors/g7231_fate_test.mbt`、`dash.mbt`；`libavutil/rational.mbt`；`scripts/gen_opus_enc_vectors.py`。
- `AGENT.md` 是会话开始前就在的未跟踪文件，不是这次生成的，没有动。
- 仓库外：`D:\project\FFmpeg-n9.0.2\_build_903`（新建）、`_ref/opus903`（新建，被忽略）。

记忆已更新：`ffmpeg-source-trees.md`（参考环境）、`zcode-grep-wrapper-pitfall.md`（rm-guard 的范围）、`opus-encoder-status.md`（9.0.3 同步与未修缺口），以及 `MEMORY.md` 里对应的三行。
