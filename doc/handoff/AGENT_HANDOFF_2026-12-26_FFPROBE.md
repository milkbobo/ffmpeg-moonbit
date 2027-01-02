# ffprobe：共享输出包 + `cmd/probe` 升级 + 精简版子命令（2026-12-26）

本轮是「移植所有常用的音视频工具」的第一片（FFmpeg 三件套 CLI，先做 ffprobe）。参考实现为 FFmpeg 9.0.3 的 `fftools/ffprobe.c`、`fftools/textformat/`、`libavformat/mov.c` 与 `libavformat/codecstring.c`。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/ffprobe/`（新包） | `sections.mbt`：67 个分节与 `section_info` 表；`model.mbt`：`ProbeNode`/`ProbeValue` 与 C `%f` 同款的 `probe_time`；`select.mbt`：`-show_entries` 选择与裁剪（`match_section`、按类型编号的分节）；`writer*.mbt`：default、ini、flat、compact+csv、json、xml 六个 writer（可选字段 N/A、转义、各 writer 选项）；`options.mbt`：`-of` 解析与 writer 选项（`av_dict_parse_string` 语义：没有 `=` 的对解析失败，布尔按 `set_string_bool`）。 |
| `restricted/ffprobe/ffprobe_test.mbt` | 由 `scratch/ffprobe_ref/gen_test.py` 生成：`demo/sample.mp4` 全量报告与 `-show_entries` 子集在七种格式下与参考逐字节一致（golden），另含 `probe_time`、选择器、选项报错用例。 |
| `libavformat/ffprobe.mbt`、`ffprobe_sources.mbt`、`ffprobe_tables.mbt` | `MediaFile::ffprobe(request~) -> Array[ProbeNode]`：packets（含计数）、streams、chapters、format 四节。MOV/MP4 取自样点表（stts 帧率与帧数、edit list 起始、`btrt`/样点字节码率、`covr` 封面作为 attached-pic 流及其封面包、`skip_samples` side data、`hdlr`/compressor/language/encoder 标签）；H.264/HEVC/AAC/MJPEG 码流参数；`ff_make_codec_str` 的 `mime_codec_string`（VP8/Vorbis/Opus/FLAC/MP2/MP3/AC3/EAC3/MPEG-4/AAC/H.264）；WAV/FLAC/AVI/MPEG-TS/ADTS 的容器字段。`ffprobe_tables.mbt` 由 `scratch/ffprobe_ref/gen_tables.py` 生成（155 个 demuxer、210 个 codec 的 long name）。 |
| `libavformat/mov.mbt`、`playback.mbt`、`mp4_metadata_mux.mbt`、`patented/format_decode/mpegts.mbt` | 为字段对齐补的解复用器事实：`ftyp` minor version、`hdlr` 名称、视频样点描述的 compressorname（`encoder` 标签）、`mdhd` 语言码（`ff_mov_lang_to_iso639` 的 Macintosh 语言表）、封面字节的文件偏移、按媒体时长算的轨码率；`mov_find_next_sample` 的可寻址文件交错顺序（微秒 DTS 比较、1 秒内按文件位置）；PAT 的 `transport_stream_id`。 |
| `cmd/probe/main.mbt`、`moon.pkg` | ffprobe 兼容命令行：`-show_format/-show_streams/-show_chapters/-show_packets/-count_packets/-show_entries/-select_streams/-print_filename/-of`（`-print_format`、`-output_format`）、`-i`、`-v`、`-g726-bits`、`-h`；多输入逐个输出，失败写 stderr 并以非零退出。无 `-show_*` 时不输出（同上游）；`-show_frames`/`-count_frames` 报不支持。 |
| `restricted/cli/ffprobe.mbt`、`cli.mbt`、`moon.pkg`、`restricted/source-files.txt`、`restricted/compiled-packages.txt` | 精简版子命令 `restricted ffprobe INPUT [-of FORMAT] [-show_entries SPEC] [-show_format] [-show_streams]`，复用同一 writer 包；原有 `probe` 的 JSON 信封契约不变。 |

## 验证记录

- 对比工具：`python scratch/ffprobe_ref/cmp.py <file> [ffprobe 选项]`（docker `ffmpeg-903-ref:n9.0.3` 的 `/opt/ff903/bin/ffprobe` 对 `moon run --target wasm cmd/probe`，两边都加 `-print_filename X`，输出 `LINES ours=N reference=M IDENTICAL|DIFFERENT` 与统一 diff，`DIFF_LINES` 控制输出量）。
- `demo/sample.mp4`（H.264 + AAC + MJPEG 封面，edit list 裁掉首尾 AAC）：`-show_format -show_streams -show_chapters`、`-show_packets -select_streams a`、以及四节全开加 `-count_packets`，在 default / compact / csv / flat / ini / json / xml 七种格式下全部 **逐行一致**（全量 2895 行 default）。
- writer 选项报错与上游一致：`-of compact=nokey`（无法解析选项串）、`-of compact=nk=2`（布尔解析失败 + 无法设置）、`-of json=x=1`（无法设置），退出码 1。
- 用参考 ffmpeg 生成的 18 个样本（`-show_format -show_streams -show_chapters`，按行计缺/多）：

| 样本 | 结果 | 主要差异 |
| --- | --- | --- |
| `m4a_aac.m4a`、`demo/sample.mp4` | 全等 | — |
| `wav_pcm.wav`（单/立体声/6 声道）、`wav_adpcm_ms.wav`、`flac.flac` | 各差 1 行 | 缺 `TAG:encoder`（LIST/INFO、Vorbis comment 的 metadata 未进 ffprobe 报告） |
| `ogg_flac.ogg` | 差 7/6 行 | 同上，加 `duration`/`bit_rate` 取整方式 |
| `adts.aac`、`copy.aac` | 差 5/5 行 | `time_base` 已同为 1/28224000；流 `duration_ts`/`duration`/`bit_rate` 缺（需要读完全部帧的 ADTS 时长估计）；format `duration`/`bit_rate` 取整 |
| `mp4_mpeg4_aac.mp4` | 差 6/4 行 | MPEG-4 part 2 的 `profile`/`pix_fmt`/`level`/`chroma_location`/`quarter_sample`/`divx_packed` 需要解析 VOL 头 |
| `mov_mpeg4_pcm.mov` | 差 9/4 行 | 同上，加 `vendor_id`、格式 `encoder` 标签 |
| `avi_mpeg4_pcm.avi` | 差 11/7 行 | MPEG-4 VOL 头；`extradata_size`；视频 `bit_rate`；`DISPOSITION:default` |
| `mkv_mpeg4_aac.mkv`、`copy.mkv`、`copy.flv` | 差 22/13～23/16 行 | MPEG-4 VOL 头；MKV/FLV 的 `sample_aspect_ratio`、`color_range`、`field_order`、`r_frame_rate`/`avg_frame_rate`、`start_time`、流标签（`HANDLER_NAME`/`ENCODER`/`DURATION`）、`initial_padding` |
| `ts_mpeg4_aac.ts`、`copy.ts` | 差 22/21～28/26 行 | TS 的 `width/height`、帧率、`start_pts`/`duration_ts` 需要读包探测；`copy.ts` 的 `extradata_size`（本实现缓存了整个 PES）；MPEG-4 VOL 头 |
| `copy.h264` | 差 8/7 行 | 裸 Annex B：`mime_codec_string`/SAR 需要从码流取 SPS；`r_frame_rate` 16/1 vs 25/1（上游 `ff_rfps_calculate`）；`extradata_size` |

这些差异都来自上游 `avformat_find_stream_info` 的**读包探测**（解码器打开、解析 VOL/SPS、统计帧率）与本端口「只看容器头」的差别，不是输出格式问题。
- `restricted/ffprobe`：`moon test --target wasm` 5/5（wasm-gc 同样通过）。
- 精简版：`moon run --target wasm restricted/cmd/restricted -- ffprobe <file> [-of json|flat|csv] [-show_entries ...]` 在 MKV/WAV/FLAC 样本上跑通；`moon check restricted/cmd/restricted` 对新文件 0 warning。
- 许可声明：`python scripts/check_port_notices.py` 通过（1129 文件）。

## 已知边界与后续

1. **探测类字段**：凡上游靠 `avformat_find_stream_info` 得到的字段（MPEG-4 part 2、TS/MKV/FLV 的尺寸与帧率、裸 H.264 的 SPS 与 `r_frame_rate`、ADTS 时长/码率）本端口报容器已知值或 N/A。补齐需要逐容器移植「首帧/首包解析」，建议按容器分别开片。
2. **metadata**：WAV `LIST/INFO`、FLAC/Ogg Vorbis comment 的 `encoder` 等标签还没有进 ffprobe 报告。
3. **不支持**：`-show_frames`/`-count_frames`、`-show_programs`/`-show_stream_groups`（报告里恒为空）、`-show_data`/`-show_data_hash`、`-of mermaid`等 n9 新 writer 之外的格式按未实现处理。
4. **`mime_codec_string`**：VP9（`vp09.…`）、AV1（`av01.…`）、HEVC（`hvc1.…`）需要配置记录解析器，本端口不输出这三者。
5. **精简版 `ffprobe`**：只输出精简版 `probe_media` 信封里已有的 format/streams 字段；无 `-show_*` 时两节都输出（与上游「不输出」不同，为的是精简版 CLI 好用）；不支持 packets/chapters。
6. **未提交**：本轮改动保留在工作树（`git status` 可见 `cmd/probe`、`libavformat/ffprobe*`、`libavformat/mov.mbt`、`libavformat/playback.mbt`、`restricted/ffprobe/`、`restricted/cli/`、白名单与文档），未 commit、未 tag、未发布 npm。
7. **工具进度**：完整版 `cmd/ffmpeg`、精简版 `restricted ffmpeg`（音频转换与 `-af`、视频 `-c:v copy` 封装与 `-c:v mjpeg` 重编码/`-vf`）与 `restricted ffplay`（无显示模式：打印探测信封并按前缀导出视频帧或音频 WAV）均已落地；后续继续补齐更多视频编解码器与滤镜参数。

## 追加二十七：`restricted ffmpeg` 的时间裁剪、采样率、码率/质量与帧率/帧数选项（2027-01-02）

- **音频选项**（`restricted/media/audio_encoders.mbt`、`restricted/cli/cli.mbt`）：`audio_convert_filtered` 增加 `start`/`duration`/`sample_rate`/`bit_rate`/`quality`，分别映射到 `atrim=start=...:duration=...`、`aformat=sample_rates=...`、MP3/MP2 码率与 MP3 VBR/Vorbis/Speex 质量；CLI 新增 `-ss`、`-t`、`-ar`、`-b:a`/`-b`（支持 k/M 后缀）、`-q:a`/`-q`。
- **视频选项**（`restricted/media/video_containers.mbt`、`restricted/cli/cli.mbt`）：`video_to_mjpeg_stream` 增加 `max_frames`，`video_convert_filtered` 增加 `frame_ms`/`max_frames` 并传给 AVI/MKV/MP4 MJPEG 封装；CLI 新增 `-r FPS`、`-frames:v`/`-vframes`，copy 路径给出明确拒绝提示。
- **验证**：`moon check restricted/media restricted/cli` 0 errors；`moon test restricted/media restricted/cli` **817/817**；手工验证 WAV `-ss 0.5 -t 0.25 -ar 22050 -af volume=0.5` 输出 22050 Hz/0.25 秒；MPEG-4→MJPEG AVI 带 `-vframes 1 -r 10` 经参考 ffprobe 报 `r_frame_rate=10/1`、`nb_frames=1`。

## 追加二十六：`restricted ffmpeg` 的 `-af`/`-vf` 滤镜与 `-c:v mjpeg` 视频重编码（2027-01-02）

- **音频滤镜**（`restricted/media/audio_encoders.mbt`）：拆出 `audio_encode_wav`，新增 `audio_convert_filtered(data, format, codec, filter)`——解码为 PCM WAV 后先经 `filter_wav` 应用 `-af` 滤镜链再编码，`audio_convert` 改为空滤镜包装。
- **视频重编码**（`restricted/media/video_containers.mbt`）：新增 `video_to_mjpeg_stream(data, filter)`，用 `video_decode_frames` 解出帧后按 `filter_video_frame` 应用 `-vf`，把 `yuv420p/yuv422p/yuv444p` 有限范围转全范围 `yuvj*` 后由 `encode_image("jpeg")` 逐帧编码并拼接 MJPEG；新增 `video_convert_filtered(data, format, codec, filter)`，`-c:v mjpeg|jpeg` 支持输出 MJPEG 裸流/AVI/Matroska/MP4，`-c:v copy` 行为保持不变。
- **CLI**（`restricted/cli/cli.mbt`）：`restricted ffmpeg` 新增 `-af`/`-filter:a` 与 `-vf`/`-filter:v`，音频与视频分别走过滤后转换；帮助信息同步。
- **验证**：`moon check restricted/media restricted/cli` 0 errors；`moon test restricted/media restricted/cli` **817/817**（新增音频滤镜与 MJPEG 重编码/转置测试）；手工验证 MPEG-4 `.m4v` 经 `-vcodec mjpeg` 生成 AVI、`-vf "transpose=1"` 生成 AVI（参考 ffprobe 报 `codec_name=mjpeg` 64x64），WAV 经 `-af "volume=0.5"` 输出 RMS 由约 8485 降至 4242。

## 追加二十五：`restricted ffplay` 逐帧/音频导出与 `restricted ffmpeg` 的 `-c:v copy` 视频路径（2027-01-01）

- **视频分发**（`restricted/media/video_containers.mbt`）：新增 `video_container_kind` 按魔数识别 MKV/AVI/Ogg/FLV/IVF/MP4-MOV/ASF/RealMedia/MJPEG/DV/MPEG/MPEG-4；`video_decode_frames` 分发到现有各容器/编码器帧解码器；`video_convert(data, format, codec)` 提供 `-c:v copy` 的常用视频封装路径（MPEG/MPEG-4/MJPEG/DV→Matroska/AVI/LXF、MKV→MJPEG/M4V/PNG/IVF/WebM、IVF↔WebM），非 copy 编码明确拒绝。
- **CLI**（`restricted/cli/cli.mbt`）：`ffmpeg` 新增 `-c:v`/`-codec:v`/`-vcodec copy` 并走视频封装路径（`-c copy` 对视频格式同样生效）；新增 `restricted ffplay INPUT [OUTPUT_PREFIX]`：打印探测信封，提供前缀时自动识别视频/音频并按 `PREFIX.N.raw` 导出解码帧或写出 `PREFIX.wav`，支持 `-autoexit/-nodisp/-an/-sn/-hide_banner/-v` 等无显示参数。
- **验证**：`moon check restricted/media restricted/cli` 0 errors，`moon test restricted/media restricted/cli` **816/816**；手工验证 MPEG-1 `.m1v` 与 MPEG-4 `.m4v` 经 `restricted ffmpeg -vcodec copy` 生成 MKV（参考 ffprobe 报 mpeg4 视频流），`restricted ffplay` 对 FLAC 写出 WAV、对 MPEG-4 导出 2 帧 raw。

## 追加二十四：精简版 `restricted ffmpeg` 音频转换 CLI 与通用音频解码/编码分发（2027-01-01）

- **转换内核**（`restricted/media/audio_encoders.mbt`）：新增 `audio_decode_to_wav(bytes)` 按魔数分发常见音频输入（WAV/FLAC/Ogg Vorbis/Ogg FLAC/Matroska 内 PCM、FLAC、Vorbis、ALAC、MP3、WavPack/MP4/MOV 内 PCM、ALAC、FLAC、MP3、IMA4/裸 MP3、MP2）；新增 `audio_default_codec(format)` 与 `audio_convert(bytes, format, codec)`，将输入解码为 PCM WAV 后按目标格式与编码器写出 FLAC/MP3/MP2/Ogg Vorbis/Ogg FLAC/Ogg Speex/WAV S16/MKV(FLAC/ALAC/Vorbis/PCM/MP3/MP2)/M4A ALAC/MOV/MP4(ALAC/FLAC/PCM)/CAF(ALAC/FLAC/PCM)。
- **CLI**（`restricted/cli/cli.mbt`）：新增 `restricted ffmpeg -i INPUT [-c:a CODEC] [-f FORMAT] [-y] OUTPUT`，支持按输出扩展名或 `-f` 识别格式、`-c:a`/`-c`/`-codec:a` 指定编码器、`-y` 覆盖确认、`-vn`/`-hide_banner` 接受并忽略；帮助信息加入该命令。已知边界：Vorbis/Speex 编码器仍只接受立体声（单声道输入会报明确错误，不做静默上混）。
- **测试与验证**（`restricted/media/probe_frames_wbtest.mbt`）：新增 `restricted ffmpeg audio conversion roundtrips common formats`，覆盖 WAV→FLAC→WAV、WAV→MP3→WAV、WAV→Ogg Vorbis→WAV、WAV→M4A ALAC→WAV、WAV→Matroska FLAC→WAV 与默认编码器查询；`moon check restricted/media restricted/cli` 0 errors，`moon test restricted/media restricted/cli` **815/815**。CLI 手工验证：WAV→FLAC/MP3/M4A/MKA/WAV 输出经参考 ffprobe 确认为对应 codec，FLAC/MP3/Ogg/M4A/MKA→WAV 均可往返解码（单声道 Ogg Vorbis 按已知限制报错）。

## 追加二十三：精简版 `ffprobe` 的 PCM 帧（Matroska / MP4 / MOV）与 Matroska PCM 包时长（2027-01-01）

- **Matroska 包时长**（`restricted/media/probe_mkv.mbt`）：`ProbeMkvTrack` 增加 `channels`/`bits`，解析 Audio 元素 `0x9F`（Channels）与 `0x6264`（BitDepth）；新增 `probe_mkv_pcm_block_align` 识别 `A_PCM/INT/LIT`/`A_PCM/INT/BIG`/`A_PCM/FLOAT/IEEE` 的位宽与声道（缺省位宽 16/32、缺省声道 1）；`probe_mkv_block` 对 PCM 按每个 lace 的样本数 `size / align` 与 timebase 重算包 `duration`（`samples * tb_den / (sample_rate * tb_num)` 向下取整，laced 包按累计时长推进 pts），修复外部 Matroska PCM 包时长原为 N/A 的差异。
- **容器格式探测**（`restricted/media/probe_frames.mbt`）：新增 `probe_pcm_codec_format`、`probe_mov_is_pcm_format`、`probe_mov_pcm_format` 与 `pub fn probe_pcm_container_format(bytes) -> (align, sample_fmt, layout_unknown)`；Matroska 按 `A_PCM` codec id + BitDepth 映射 `u8/s16/s32/flt/dbl` 且声道布局报 unknown，MP4/MOV 按 sample entry（`sowt/twos/raw /in24/in32/fl32/fl64/alaw/ulaw` 与 WAV-tag fallback）给出块对齐与解码器 sample_fmt 名（32 位浮点为 `flt`，64 位为 `dbl`）。
- **CLI**（`restricted/cli/ffprobe.mbt`）：`-show_frames`/`-count_frames` 对 `pcm_*` codec 新增容器 PCM 分支：每包一帧，`nb_samples = packet.size / align`，`duration` 取包时长，MKV 帧 `channel_layout=unknown`、MOV 帧按声道数给出布局；仅当 envelope codec 为 `pcm_*` 时探测容器格式，避免非 PCM 输入多解析。
- **测试与验证**（`restricted/media/probe_frames_wbtest.mbt`）：新增 PCM 容器单测（Matroska/MOV 16-bit `(2,"s16")`、24-bit `(3,"s32")`、32-bit float `(4,"flt")` 与 Matroska 包时长 128；非 PCM 输入 `(0,"",false)`）。`mkv_pcm_s16le/s24le/f32le.mka` 与 `mov_pcm_s16le/s24le/f32le.mov` 六个样本的 `-show_packets -show_frames -count_frames` 在 default/compact/csv/flat/ini/json/xml 七种 writer 下全部逐行一致；`moon test restricted/media restricted/cli` **814/814**，`moon check` 0 errors，`check_port_notices.py` 通过。

## 追加二十二：精简版 `ffprobe` 的 ALAC 帧（Matroska / MP4 / MOV）与零时长输出 N/A（2027-01-01）

- **格式与帧样本数**（`restricted/media/probe_frames.mbt`）：新增 `probe_alac_sample_fmt`（≤16 bit → `s16p`，>16 bit → `s32p`，同 `alac.c` 左对齐 32 位解码）、`probe_is_mkv`、`pub fn probe_alac_format`（Matroska 取 `mkv_alac_parts` + `mkv_alac_cookie`，MP4/MOV 取 `mov_probe_audio_track` 的 cookie，读 cookie[17] 位宽）与 `pub fn probe_alac_frame_samples`（Matroska `mkv_alac_parts` frames、MP4/MOV `mov_audio_track_accept` 的 `samples` 切片，逐包用 `mkv_alac_packet_samples(frame, frame_size)` 取帧元素样本数，无大小位时按 cookie 的 frameLength 回退；失败/越界返回 `None`）。
- **CLI**（`restricted/cli/ffprobe.mbt`）：`-show_frames` 新增 `codec == "alac"` 分支：每包一帧，`nb_samples` 取 `probe_alac_frame_samples`，`duration` 取包 `packet.duration`（MP4/MOV 为 stts 刻度，Matroska 无时长时为 0）；新增 `ffprobe_alac_channel_layout`（1..8 声道映射 mono/stereo/3.0/4.0/5.0/5.1/6.1(back)/7.1(wide)，对应 `ff_alac_ch_layouts`）。同时修正 `ffprobe_packet_node`/`ffprobe_frame_node` 的 duration 输出条件 `>= 0` → `> 0`：与 ffprobe `avtext_print_ts(..., is_duration=1)` 对 0 输出 N/A 一致，Matroska ALAC 包/帧 duration 由 `0` 变为 `N/A`。
- **测试**（`restricted/media/probe_frames_wbtest.mbt`）：新增 ALAC 容器单测（8000Hz 16-bit 单声道 4096 样本：M4A/MOV/MKV 的 `(16,"s16p")` 与 `[4096]`，M4A 首包 duration 4096；44100Hz 24-bit 双声道 3600 交错样本=1800 帧：`(24,"s32p")` 与 `[1800]`；非法输入返回 `(0,"")`/`None`）。`moon test restricted/media restricted/cli` **813/813**，`moon check` 0 errors，`check_port_notices.py` 1162 文件通过。
- **参考对照**：`mp4-alac-16/24/32.m4a` 的 `-show_frames -count_frames` 与 `mkv_alac-16/24/32.mka` 的 `-show_packets -show_frames -count_packets -count_frames` 在 default/compact/csv/flat/ini/json/xml **七种 writer 下逐行一致**（MKV ALAC 的包时长 0 经 N/A 修正后匹配参考）。既有未动：MP4 ALAC 末包 `skip_samples` side data 多出（与 MP4 FLAC 同类既有差异）。

## 追加二十一：精简版 `ffprobe` 容器内 FLAC（Matroska / MP4 / MOV）的帧与包时长（2027-01-01）

- **Matroska**（`restricted/media/probe_mkv.mbt`）：`ProbeMkvTrack` 增加 `codec_id`（读 TrackEntry 0x86，`probe_mkv_text` 改用 `mkv_utf8_to_string_bytes` 解码）；`probe_mkv_laces` 同时返回首载荷偏移（`(sizes, data_start)`）；`probe_mkv_block` 对 `A_FLAC` 逐帧用 `@audio_decode.flac_frame_samples` 取 FLAC 帧头块大小，按 `samples * tb_den / (sample_rate * tb_num)` 向下取整写包 duration（对齐 `libavformat/demux.c` 的解析器 rescale，Matroska 1/1000 时基下 8000Hz/4096 样本=512），laced 包按累计偏移算 pts。
- **帧格式与样本数**（`restricted/media/probe_frames.mbt`）：`probe_flac_streaminfo_bits` 从 34 字节 STREAMINFO 取位宽；`probe_flac_format` 除原生/Ogg 外新增 Matroska（`A_FLAC`，STREAMINFO 来自 CodecPrivate）与 MP4/MOV（`fLaC` 或 fallback `flac`，cookie 取 STREAMINFO，失败回退 `track.bits`）；新增 `pub fn probe_flac_frame_samples(bytes)` 返回各包 `nb_samples` 数组——原生取 `av_flac_open` frames、Ogg 逐帧头、Matroska 用 `mkv_audio_track_and_frames` 逐帧头、MP4/MOV 用 `mov_audio_track_accept` 的 `samples` 切片逐帧头（失败返回 `None`）。
- **CLI**（`restricted/cli/ffprobe.mbt`）：`-show_frames` 为 `codec == "flac"` 单开分支，`nb_samples` 取帧头块大小、`duration` 取包 duration（Matroska 毫秒刻度、MP4 stts 刻度）；通用分支只留 Vorbis/PCM。帧布局仍沿用既有 `ffprobe_channel_layout` 的声道数映射（>2 声道未做 FLAC 默认布局/`WAVEFORMATEXTENSIBLE_CHANNEL_MASK`）。
- **测试**：`restricted/media/probe_frames_wbtest.mbt` 新增容器 FLAC 单测（8000Hz 16-bit 单声道 4096 样本：原生/MKV/MP4 格式与 `nb_samples`，MKV 包 duration 512、MP4 4096；44100Hz 24-bit 1800 样本：`s32` 与 1800；非法输入返回 `None`/`(0,"")`）。全量 `restricted/media`+`restricted/cli` **812/812**，`moon check` 0 errors，`check_port_notices.py` 1162 文件通过。
- **参考对照**：`mkv-flac-16.mka`、`mkv-flac-32.mka`、`flac_only.mka`（1/1000 时基 44100/24bit）的 `-show_packets -show_frames -count_packets -count_frames` 在 default/compact/csv/flat/ini/json/xml **七种 writer 下逐行一致**；`mp4-flac-16.mp4`、`mp4-flac-32.mp4`、`flac_audio.mp4` 的 `-show_frames -count_frames` 七种 writer 逐行一致（`flac_audio.mp4` 末帧 628 样本取自 MP4 样点 FLAC 帧头，不再回退成 1024）。既有差异未动：MP4 末包多出 `skip_samples` side data、`mkv-flac-24`/`mp4-flac-24`/`ogg-flac-24` 的 6 声道布局为 `5.1` vs 参考 `5.1(side)`、`ogg-flac-8ch` 首包 `pos` 既有偏差。

## 追加二十：精简版 `-show_frames` 加 4-bit WAV ADPCM（2027-01-01）

- **信封放行**：`restricted/media/probe_media.mbt` 的 WAV 分支在 `pcm_wav_read` 失败后再试 `probe_adpcm_wav_info`（ms=0x0002、ima_wav=0x0011、yamaha=0x0020、swf=0x5346），以 fact 块（经 `wavdec.c` 的 stereo 校正与 exact-bits 重算：四个里只有 yamaha 是 exact=4，所以无视 fact 按 `data_size*8/(ch*4)` 重算）给的 `sample_count` 出信封。`probe_adpcm_wav_info` 同时照 `riffdec.c ff_get_wav_header`/`compute_bitrate` 解析 fmt（extradata_size = min(size-18, cbSize)；ms/ima_wav 的 expected 码率与头部不等才覆盖，9 个样本均保留 `byte_rate*8`）。
- **包（`restricted/media/probe_packets.mbt probe_packets_wav_adpcm`）**：包大小走 `@format_shared.wav_pcm_default_packet_size`（ms/ima_wav/yamaha 按 4·rate·ch，swf 传 4·rate·ch 兜底）；包时长按 `libavcodec get_audio_frame_duration`（ms 立体声/单声道、ima_wav 按块公式，yamaha `bytes*8/(4*ch)`，swf 返回 0 → pts/dts/duration 全 `PROBE_NOPTS`）；流 `bit_rate = byte_rate*8`、`extradata_size`、时间基 1/rate。
- **帧（`restricted/media/probe_wav_adpcm.mbt probe_adpcm_wav_frame` + `restricted/cli/ffprobe.mbt`）**：ms/ima_wav 每包按 `block_align` 逐块一帧（`get_nb_samples` 公式；包内首帧带包 pts/dts，后续帧 pts/dts=N/A，duration 同为包 duration，pkt_pos/pkt_size 同包）；yamaha/swf 整包一帧（swf pts/duration 全 N/A）。流 `sample_fmt`：ima_wav=`s16p`，其余 `s16`；`bits_per_sample=4`，布局 unknown。
- **codec_tag_string**：改走 `av_fourcc_make_string` 语义（`ffprobe_fourcc_string`：数字/字母与 `. -_`（含空格）打成字符，其余 `[十进制]`；原来的 `[b0][b1][0][0]` 改为逐字节小端）。
- **验证**：`scratch/adpcm_ref` 9 个样本（ms 单/立体声、ima_wav、yamaha、swf、ms 块大小 256/512/1024/2048）`-show_format -show_streams -show_packets -show_frames -count_packets -count_frames` 在 default/compact/csv/flat/ini/json/xml 七种 writer 下全部逐行一致；`restricted/media`+`restricted/cli` 811/811（新增 4 个 ADPCM 单测）；`moon check` 全库通过；`check_port_notices.py` 通过（1162 文件）。
- **教训**：这一版 `moon fmt <多个文件>` 会忽略文件参数直接格式化整个仓库（273 文件重排），且会重排已有文件；只能 `git restore --staged .` + `git checkout -- restricted` 回滚后重做编辑（新文件先拷到 `$env:TEMP` 保住）。以后不要在本仓库对改动跑 `moon fmt`。另：追加十八里“yamaha exact=0、swf 4096”的推断有误，以 `av_get_exact_bits_per_sample(ADPCM_YAMAHA)=4` 和上面的公式为准。

## 追加十九：精简版 `-show_frames` 加 WMA v1/v2（2027-01-01）

- **规则（instrument `wmadec.c` 的 `wma_decode_superframe`，两个样本逐数一致）**：WMA 解码器带 `AV_CODEC_CAP_DELAY`，**延迟 2 个包**——第 k 帧取第 k+2 包的 pts/pos/size，flush（`buf_size==0`）时再出 1 帧，**pts=N/A**、`pkt_pos`/`pkt_size` 取最后一包的；`nb_samples = frame_len = 1 << wma_get_frame_len_bits(rate, version)`；`sample_fmt=fltp`。帧 `duration` = 包的 duration，所以包索引的 WMA 音频流现在给 `duration = frame_len·1000/sample_rate`（`ProbeAsfStream` 加 `sample_rate`/`frame_len`，音频流的 `codec_tag` 改为 WAVE tag）。
- **流号对齐**：信封把 WMV 只报成音频流（流 0），包索引里视频在前（WMA 是流 1）——CLI 按 `codec_name` 找 WMA 流，帧节点取 `[streams[wma_codec]]`。`probe_asf_wma_stream` 最初数 `asf_parse_file` 的 `tracks`，但它只保留认得的流，流号会和包索引错位（样本只是碰巧对上）；修法是把头对象遍历抽成 `probe_asf_header`，包索引和 WMA 流查找共用同一份流列表。
- **哨兵值撞车**：`ffprobe_frame_node` 的 `pts~`/`duration~` 默认值 `PROBE_UNSET` 原来等于 `PROBE_NOPTS`（都是 INT64_MIN），末帧的 N/A 被当成「没给」而落到包的 pts（928）。`PROBE_UNSET` 改为 `-9223372036854775806L`。
- **WMV（含视频流）的 `-show_frames` 报不支持**：本片只做纯 WMA；带视频的 WMV 参考要出视频帧，本构建明确报错而不是给半份结果。
- **顺手修**：单独 `-count_packets`/`-count_frames` 时参考什么都不打印，本端口以前打印全部节（两个开关没进 `show_all` 的排除表）。
- **没做**：WMV 视频包的 `duration`（参考 40，本端口 N/A）。
- **验证**：`wma_only.wma`、`wmav1.wma` 的 `-show_frames`、`-show_frames -show_packets`、`-count_frames`、`-show_packets` 七种 writer 逐行一致；ASF 单测 12/12，全量 812/812；`check_port_notices` 通过；隔离 release 构建通过。
- **本轮事故与恢复（务必读）**：收尾时为了撤回 `moon fmt` 对整个包的重排，用 `git diff --name-only` 生成撤回清单再 `git restore`——**intent-to-add 的新文件也在这个清单里**，于是 6 个新文件被清成 0 字节（git 里没有它们的 blob，`git stash` 也因这些文件失败而没留下 WIP）。恢复靠**重放**：ZCode 把每次工具调用的原文存在 `~/.zcode/cli/db/db.sqlite` 的 `part` 表（`data` JSON 的 `state.input`，另带当时的 `state.output`），按 `time_created` 取出本会话全部 Write/Edit/Bash，在仓库外的临时镜像里原样执行所有写文件的片段（补丁脚本、heredoc、`python -c`、`sed -i`、`cat >>`、`moon fmt`；`&&` 链遵守「前一步失败则后面不跑」；`zcode-trash -r` 用镜像内假回收站代替），逐步对照当时的真实输出。结果 `probe_asf.mbt` 21622 字节，与清空前磁盘大小一字不差。
- **教训**：`git diff --name-only`/`git status` 都会列出 intent-to-add 文件，批量 `git restore` 前必须排除它们；`moon fmt <单个文件>` 实际格式化**整个包**（路径选的是所在包），不要在仓库里随手跑；重放用的 `bash` 必须写绝对路径（按名字启动会先命中系统目录里的 WSL bash）。

## 追加十八：ADPCM WAV 帧——规则已全部核实，未实现（2027-01-01）

这一片**没有写代码**：帧规则用 instrument 拿真值全部核实了，但打通它需要先让 `probe_media` 信封认 ADPCM WAV（见末尾），那是独立的决定。

- **规则（源码 + docker 内 instrument 解码器，五种样本逐数一致）**：
  - 包大小（`ff_pcm_default_packet_size`）：`av_get_bits_per_sample(ADPCM) = 0`，所以码率取 WAV 头里的（ms 44.1k 单声道 `22179`）→ `22179/8/10/1024 = 2` → `1<<log2(2) = 2` 块 → **2048 字节/包**；立体声 `4096`。**本端口包索引用 `bits(4)·rate·ch` 算成 16 块 = 16384，是错的**，ADPCM 要改用头里的码率。
  - `adpcm_decode_frame` 对 ms/ima_wav 每次 `buf_size = min(包剩余, block_align)`，解码层对剩余字节再调 → **一包出 `包/block_align` 帧**（单声道 ms/ima 2 帧，立体声 ms 4 帧）；yamaha 不截块，一包 1 帧。
  - `nb_samples`（`get_nb_samples`）：ms `(buf − 6·ch)·2/ch`（1024,1→2036；1024,2→1012）；ima_wav `(buf − 7·ch)·2/ch`（→2041）；yamaha `buf·2/ch`（→4096）；swf 4096。
  - 帧 `duration` = **包的** duration（4072，`ff_decode_frame_props`），`pkt_pos`/`pkt_size` = 包的；**第 1 帧 pts = 包 pts，其余帧 pts=N/A**（参考 csv：`0, N/A, 4072, N/A, …`）。`sample_fmt=s16`，布局 `unknown`。
  - `adpcm_swf` 所有帧 pts=N/A（未深究）。
- **拦路虎**：信封 `probe_media` 的 WAV 分支只认整数 PCM（`pcm_wav_read` 失败即整体 `Invalid data`），ADPCM WAV 连 `-show_packets` 都出不来。要打通需：(1) 信封 WAV 分支识别 ADPCM tag（ms=2、ima_wav=17、yamaha=32…）并给 `codec_name`——**这是公共入口的行为改动**（之前所有 ADPCM WAV 都报错，改后返回信封），影响 `restricted probe` 与所有依赖方；(2) `ffprobe_audio_codec` 表只列了 `adpcm_ms`；(3) 包索引的 ADPCM 包大小改用头码率；(4) 帧层一包多帧（`ffprobe_frame_node` 加 `pts~` 覆盖）。
- **两个读数错误（已纠正，记下以免重犯）**：csv 的 `duration` 列被当成 `nb_samples`（差一倍绕了很久）——按字段名 `grep nb_samples` 取值；`head -3` 把立体声「4 帧」读成「3 帧」。
- **instrument 方法**（可复用）：把 `/opt/src/libavcodec/adpcm.c` 复制出来，在 `get_nb_samples` 调用后加一行 `av_log(..., AV_LOG_ERROR, "ZZADPCM id=%d buf_size=%d block_align=%d ch=%d nb=%d ...")`，**同一容器调用内** `cp` 进 `/opt/src` 并 `make -j4 ffprobe`，跑 `/opt/src/ffprobe`。坑：`--rm` 容器每次都是干净树，补丁+编译+运行必须在一条 `docker run` 里；C 字符串里的 `
` 用 `chr(92)+'n'` 拼，否则 Python 把它变成真换行导致 `missing terminating "`。补丁文件在 `scratch/adpcm_ins/adpcm.c`。
- **样本**：`scratch/adpcm_ref/{adpcm_ms,adpcm_ima_wav,adpcm_yamaha,adpcm_swf,adpcm_ms_st,ms_b256,ms_b512,ms_b1024,ms_b2048}.wav`。

## 追加十七：精简版 `-show_frames` 加 Vorbis（2027-01-01）

- **规则**（从参考 16 个样本归纳并逐帧验证）：Vorbis **第 0 包**（三合一的头包）不出帧；其余**一包一帧**，`nb_samples = 包的 duration`（包索引已算好，含 EOS 页粒位置的末包裁剪）；`duration ≤ 0` 的末包（裁剪超过块长）不出帧。`sample_fmt=fltp` 固定，布局按声道数默认（`probe_vorbis_format` 取 `OggVorbisDemux.channels`）。
- **CLI**：分派加 `vorbis` 分支；帧数组改为 `(节点, 来源包序号)` 的元组，合并节 `packets_and_frames` 按来源包序号配对（之前按索引 `frames[i]` 对齐，Vorbis 跳首包后越界 panic）。
- **顺手修掉的两处包索引既有偏差**（`restricted/media/probe_packets.mbt` 的 Ogg Vorbis，之前「七种 writer 一致」是在 `.scratch/vorbis/*.ogg` 上验的，对其他样本不成立）：(1) 首包的 `Strings Metadata` side data **无条件**挂（上游 `ff_vorbis_update_metadata` 对空字典也挂），CLI 对空字典不输出空 `<tags>` 节；(2) 末包裁剪超过块长时 `duration` 报 `N/A`（`PROBE_NOPTS`），不再按无符号 32 位输出（上游 `pduration` 可为 0/负，ffprobe 报 N/A）。
- **验证**：`.scratch/local-scratch/agent-ogg/samples/*.ogg`（15 个）+ `.scratch/ima-game/ogg-vorbis-export.ogg` 的 `-show_frames`：**15/16 七种 writer 逐帧一致**；`-show_frames -show_packets` 合并节全字段 default 逐行一致；PCM WAV / FLAC / Ogg FLAC 回归一致。`cli_wav_to_ogg_vorbis.ogg`、`diag_leftonly440.ogg` 的 `-show_packets` 修正后七种 writer 一致。
- **已知差异（未修，在 demuxer 层）**：`out_v22050_real.ogg` 末包 pts 本端口 21026、参考 21504（`-show_packets` 同样差，是 `restricted/format_decode/ogg_vorbis.mbt` 的既有问题，影响该样本最后一帧）；`ogg-vorbis-export.ogg` 首包 pts 本端口 −1、参考 −1024（帧跳过首包，不受影响）。`-show_entries packet=pts` 子选择时参考仍输出 side data、本端口不输出，与既有的 `-show_entries` 空节差异同类，未动。
- **测试**：`restricted/media` 806/806，`restricted/ffprobe` 5/5；`check_port_notices.py` 通过；无新文件。未提交。

## 追加十六：精简版 `-show_frames` 加 FLAC / Ogg FLAC（2027-01-01）

- **FLAC 一包一帧，样本数包索引早就读好了**：`probe_packets_flac`/`probe_packets_ogg_flac` 已把帧头块大小记在 `ProbePacket.duration`，帧节直接用它；`sample_fmt` 由 STREAMINFO 位宽决定（`probe_flac_sample_fmt`：≤16 → `s16`，更宽 → `s32`），位宽取 demuxer 已解析的 `FlacDemux.bits` / `OggFlacDemux.bits`（`probe_flac_format`，按 `fLaC`/`OggS` 头分派），**不做位运算**；布局走声道数默认（`ffprobe_channel_layout(-1, "", channels)`），与流节一致。
- **CLI**：帧分派改为按 `codec_name`（`flac`）与 `format_name`（`wav`）；`ffprobe_frame_node` 的样本数改由调用方传（PCM 仍是 `size/align`）。不支持的输入报错文案不变。
- **验证**（`scratch/lists/rcmp.py`，七种 writer）：`flac.flac`、`ogg_flac.ogg`（既有样本，16 位单声道）、参考生成的 `scratch/flac_ref/{flac24,flac_st,flac_st.ogg}`（24 位、立体声原生、立体声 Ogg）的 `-show_frames` 全部逐行一致；`-show_frames -show_packets -count_*` 合并节在 default/compact/csv/flat 一致（ini/json/xml 差异仍是既有的 `-show_entries` 空节行为）；PCM WAV 回归一致。5 个样本、每样本一帧一行不差。
- **坑**：Ogg 的 `packet.pos` 是**页**起点（两包同为 160），不能用它切包字节——好在块大小已在 `duration` 里，不需要切；原生 FLAC 的 `RawAudioFrame` 没有 `data` 字段。手算 STREAMINFO 位偏移连错两次（1760/1/1），教训同前：**能用 demuxer 已解析的字段就不要自己解位**。合成最小合法 FLAC 过不了 `av_flac_open` 的校验（要求 `max_blocksize >= 16` 且有帧），单测只测纯函数部分（位宽映射、非 FLAC 输入），真实路径靠参考样本验证。
- **测试**：`probe_frames_wbtest.mbt` 加 1 个用例；`restricted/media` 806/806，`restricted/ffprobe` 5/5；`check_port_notices.py` 通过；无新文件，`source-files.txt` 不变。未提交。

## 追加十五：精简版 `ffprobe` 的 `-show_frames`（PCM WAV，2027-01-01）

- **范围（有意收窄）**：只做 **PCM in RIFF WAVE**，因为它的解码器「一包一帧、样本数 = 包字节 / 块对齐」是容器和解码器都确定的事实。其余音频 codec 的帧边界各不相同，必须逐解码器移植，不能从包索引推：
  - ADPCM WAV：22 包 → 44 帧，一包两帧，第二帧 `pts=N/A`；
  - WMA v1/v2：22 包 → 21 帧（解码器延迟），首帧 pts 从 preroll 后起，`duration` 按 2048 样本块而非包长；
  - FLAC/Ogg FLAC：一包一帧，`nb_samples` 来自帧头（`@audio_decode.flac_frame_samples` 已有），是下一片最容易加的；
  - Vorbis：一包一帧，但块长取决于包所选模式，要查 setup header；
  - 所有视频：需要解码或逐帧头解析 `width/height/pix_fmt/pict_type/crop_*`。
- **实现**：`restricted/media/probe_frames.mbt` 的 `probe_pcm_format(bytes) -> (block align, sample fmt)`（`fmt ` 块的 tag 1/3，WAVE_FORMAT_EXTENSIBLE 0xFFFE 看子格式 GUID 前 4 字节；格式名 `u8/s16/s32/f32/f64`）。CLI `restricted/cli/ffprobe.mbt`：`-show_frames`、`-count_frames`（`-show_entries frame=...` 同触发）；帧节点 `ffprobe_frame_node` 按参考字段顺序（`media_type, stream_index, key_frame=1, pts, pkt_dts, best_effort_timestamp, duration=nb_samples, pkt_pos, pkt_size, sample_fmt, nb_samples, channels, channel_layout`），三组时间戳都取包的 pts/dts（`compute_pkt_fields`：无解析器的解码器按解码时间呈现）；`-count_frames` 不带 `-show_frames` 时只填流节 `nb_read_frames`（新 `ffprobe_read_frames`），不输出帧节（同参考）。`-show_frames` 与 `-show_packets` **同给**时用一个 `packets_and_frames` 节，每包后紧跟它的帧（上游 `SECTION_ID_PACKETS_AND_FRAMES`，七种 writer 都支持混合数组）。布局推导抽成 `ffprobe_channel_layout`（流节与帧节共用；非 extensible 的 WAV 报 `unknown`，extensible 掩码 `0x1`+6 声道报 `5.1`，与流节一致）。其他输入报 `-show_frames and -count_frames are not supported for this input by this build`。
- **验证**：`wav_pcm.wav`（单声道）、`wav_pcm_stereo.wav`、`wav_pcm_6.wav`（extensible 5.1）：`-show_frames` 七种 writer 逐行一致（default 418 行）；`-show_packets -count_packets` 回归一致；`-show_frames -show_packets -count_packets -count_frames -show_entries stream=nb_read_frames,nb_read_packets:frame=pts:packet=pts` 的合并节在 default/compact/csv/flat 一致，ini/json/xml 的差异是**既有**的 `-show_entries` 子选择行为（参考多输出空的 `programs`/`stream_groups` 节，`-show_packets` 单独给时同样如此，本片未动）。`flac.flac` 与 FlashSV FLV 正确报不支持。
- **坑**：`show_all` 判定要把 `show_frames` 算进去，否则只给 `-show_frames` 时会多输出流/格式节；MoonBit 里 `&&` 后不能直接跟 `match` 表达式，`Json` 不能用 `Some(String("x"))` 构造比较（只读类型），要 `match` 后得 `Bool`；`for a, b in x : y` 不是合法语法，按索引取；`Bytes` 不可变，测试里改字节要改 `Array[Byte]` 副本再 `Bytes::from_array`；WAV 包索引的 `codec_types` 是 `[""]`（单流信封不标类型），判断「是音频流」要看信封的 `codec_type`。
- **测试**：`restricted/media/probe_frames_wbtest.mbt` 3 个用例（PCM 各位宽/float/不认识的 tag、extensible 子格式、非 WAV 输入）；`restricted/media` 805/805，`restricted/ffprobe` 5/5；`check_port_notices.py` 通过；`source-files.txt` 已加两个新文件，`compiled-packages.txt` 不变。未提交。

## 追加十四：精简版 `ffprobe` 的 ASF 包（2027-01-01）

- **ASF**（`restricted/media/probe_asf.mbt`，`probe_packets` 对 ASF Header Object GUID 分派）：按 `asfdec_f.c` 三层走——`asf_get_packet`（固定大小的 ASF 数据包：可选 ECC 字段 `0x82 00 00`、flags/property、`DO_2BITS` 选长的 packet length / sequence / padding、时间戳、段数与段长类型）、`asf_read_frame_header`（流号+关键帧位、sequence/frag_offset/replic_size、复制度数据 ≥8 时的对象大小+时间戳+负载扩展、=1 时的多负载起始时间与 delta）、`asf_parse_packet`（分片重组媒体对象，对象在**最后一帧到达时**输出）。流来自 Stream Properties（音频/视频/JFIF/命令/嵌入流 GUID；未知类型不成流），Extended Stream Properties 给每流的负载扩展表。时间基 1/1000，`dts = frag_timestamp − preroll`；负载扩展 `0x2A` 给出 PTS（100 ns → ms）后 `ts_is_pts=1`。包时长 N/A。
- **两处参考行为要照做**：(1) `pos` 是**对象起始所在**的 ASF 包起点（`asf_st->packet_pos`），不是完成时的包；初值是首个数据包位置（不是 0）。(2) H.264 流（BMP tag `H264`/`avc1`/`AVC1`）走 `AVSTREAM_PARSE_FULL_ONCE`：解析器在**下一帧到达时**才吐上一帧，所以参考输出里该流的包比解复用顺序晚一拍；本端口把这类流的包压到同流下一包到达时再放出（`held`），`pts` 保持 N/A（解析器不填），`dts` 照常。非 parser 流 `pts = dts`（`compute_pkt_fields`）。
- **验证**（白盒导出 `probe_packets`，与 `ffprobe -show_packets -of csv=p=0` 逐包比流号/pts/dts/size/pos/flags，忽略时长列）：`.scratch/local-scratch/asf_ref/{h264_wma,h264b_wma,wmv2_wma,mjpg_wma,h264_solo}.wmv` 与参考生成的 `scratch/asf_ref/{wma_only,wmav1,pcm}.wma`、`{small(-packet_size 1200),m4v}.wmv` 共 10/10 一致。精简版 CLI 的包节与之逐行一致（差异仅 `duration` 行，参考由解析器/帧大小算出，本端口 N/A）。
- **有意不做**：参考的 WMA/PCM/WMV 包 `duration`（解析器给）；scrambling（`ds_span > 1`）、DVR-MS、ASF 加密；`h264_solo.wmv` 这类纯视频 WMA 文件精简版 CLI 信封打不开（`probe_media` 的 ASF 分支只认 WMA 音频流），包索引本身能读。
- **坑**：测试辅助函数写合成 ASF 时，每个负载的数据必须紧跟**自己的**帧头（不是所有帧头后接所有数据），Stream Properties 的流号后有 4 字节保留（`avio_rl32`）才到 WAVE/BMP 头；ASF 包 ECC 长度 nibble（`c & 0xF`）要整个推进（含读后回退的 2 字节）。`moon test -f` 用 `*名字*` 通配更稳。本地 `_build/restricted` 会混入其他构建的 `.core`，比对 `compiled-packages.txt` 只看 `restricted/*` 集合。
- **测试**：`restricted/media/probe_asf_wbtest.mbt` 3 个用例（合成 ASF：多负载包+H.264 延迟输出、跨包分片、非 ASF 头）；`restricted/media` 802/802，`restricted/ffprobe` 5/5；`check_port_notices.py` 通过；`source-files.txt` 已加两个新文件，`compiled-packages.txt` 不变。未提交。

## 追加十三：精简版 `ffprobe` 的 FLV 包（2027-01-01）

- **FLV**（`restricted/media/probe_flv.mbt`，`probe_packets` 对 `FLV` 头分派）：按 `flv_read_packet` 走每个 tag。音频/视频 tag 各去掉 1 字节 flags；AAC 再去 1 字节包类型；H.264/MPEG-4 再去包类型与 24 位有符号合成时间偏移（`pts = dts + cts`）；VP6/VP6A 多读 1 字节偏移。跳过：AAC/AVC 序列头（包类型 0，即 extradata）、视频 info/command 帧（帧类型 5，不建流）、`onMetaData`、size 0 与其他类型 tag。时间基 1/1000，扩展时间戳按无符号 32 位；包时长不设（N/A，与解复用器一致）。`pos` 是 tag 头的位置。
- **流的创建与匹配**（照 `create_stream`/`flv_same_*_codec`）：流在「该 kind+codec 的第一个 tag」出现时创建，序列头也算，所以 `h264.flv` 是视频 0、音频 1；音频 Nellymoser 三种码率（4/5/6）共用一条流；视频 "real" H.263（8）与 MPEG-4（9）设 codec_id 不设 tag，后续 tag 永远匹配不上，于是每个 tag 新建一条流（参考对 MPEG-4 in FLV 确实如此，stream 0..N）。info 帧不建流。
- **不支持即返回 `None`**：增强 RTMP（音频 flags 高 4 位 = 9、视频 flags 最高位 = 1，ExHeader/四字符 codec id/多轨）、非开头 `onMetaData` 的脚本 tag（会成为 data/subtitle 包）、残缺的末尾 tag（上游会发出截短的包，本端口整文件不索引）。
- **验证**：参考生成 `scratch/flv_ref/{aac_only,alaw,h264,m4_bf,m4a_aac2}.flv`，用临时白盒导出 `probe_packets` 的包列表，与 `ffprobe -show_packets -of csv=p=0` 逐包比对流号/pts/dts/size/pos/flags（忽略时长列）：5/5 一致（脚本 `scratch/lists/flvcmp.py`，白盒导出文件已删，需重建）；`.scratch/local-scratch/flashsv_cmp/{multi_flashsv,multi_flashsv2,big_flashsv2}.flv` 走精简版 CLI `-show_packets -count_packets`，default/compact/csv/flat/ini/json/xml 七种 writer 逐行一致（脚本 `scratch/lists/rcmp.py`，旧脚本在 `.scratch/local-scratch/lists/` 下仍可用但只比一种 writer）。`flac.flv`（增强 FLV）本端口返回 `None`，参考能读 13 包。
- **已知差异（有意）**：参考的 AAC/MP3/PCM/G.711/H.264 包带有解析器算出的 `duration`（如 AAC 1024 样本→23 ms、PCM 1024 字节→128 ms），FLV 解复用器本身不给；本端口报 N/A。精简版 CLI 的流/格式节对 FLV 仍只有信封字段，且信封只认 FLV1/FlashSV，H.264/AAC 的 FLV 在 CLI 层会被拒（`Invalid data`），包索引本身已能读。MPEG-4 in FLV 参考会报 `header damaged` 并逐包建流，属参考自身行为。
- **坑**：旧 `scratch/` 已被挪到 `.scratch/local-scratch/`（`scratch/` 现为空、git 忽略），`rcmp.py` 按相对路径算仓库根，在新位置直接可用；Python 子进程在 Windows 上用父进程的 PATH 找 `moon`，跑对比脚本前要 `export PATH="$HOME/.moon/bin:$PATH"`；`core` 没有 `fs`，读文件用 `moonbitlang/x/fs`（`@fs.read_file_to_bytes`/`write_string_to_file`）；`moon test <pkg> -f "名字"` 匹配测试名；FLV 的 DataOffset 是大端 4 字节 00 00 00 09，PreviousTagSize 是 4 字节；`Bytes::from_array` 的字面量元素是 `Int`。
- **测试**：`restricted/media/probe_flv_wbtest.mbt` 3 个用例（合成 FLV：tag 顺序/流号/cts/跳过、流匹配规则、不支持的输入）；`restricted/media` 799/799，`restricted/ffprobe` 5/5；`check_port_notices.py` 通过（1162 文件）；`source-files.txt` 已加入两个新文件，`compiled-packages.txt` 不变。未提交。

## 追加十二：精简版 `ffprobe` 的 Matroska 与 MP4/MOV 包和章节（2026-12-28）

- **Matroska**（`restricted/media/probe_mkv.mbt`）：EBML 解析（vint 的标记位长度、全 1 值 = 未声明长度，段就是这种）、Tracks（TrackNumber/Type/DefaultDuration/CodecDelay/采样率/CodecPrivate 大小）、Cluster（SimpleBlock 与 BlockGroup：轨道号 vint、16 位有符号块时间、标志、EBML/Xiph/固定三种 lacing、`BlockDuration`（轨内刻度）、`DiscardPadding`（纳秒→样本））。每轨时间基 = `scale` 纳秒的约分；CodecDelay 挪动该轨时间戳并在首包记 `skip_samples`（首包才有，`mov_get_skip_samples` 的 Matroska 对应物）；`DiscardPadding>0` 记末包 `discard_padding`。章节：ChapterAtom 平铺（嵌套 atom 一并读，EditionEntry 只是壳），只报 start 递增的，标题走 UTF-8。
- **MP4/MOV**（`restricted/media/probe_mov.mbt`）：复用 `mov_video_samples`/`mov_parse_stsz/stsc/stco`；每轨按 stts 逐样本 dts、ctts 的 pts 偏移、stss 关键帧、elst 编辑列表（媒体时间挪原点，音频的起始修剪→首包 `skip_samples`、结尾修剪→末包时长缩短与 `discard_padding`）。未压缩音频（stsz 定长）按块成包、每包 ≤1024 帧（`mov_build_index`）；压缩音频的末帧短于解码块长时，块长−末帧时长的差记为末包 `discard_padding`（`mov_finalize_packet`+`demux.c`），但只当 mdhd 时长盖到该块为止。封面（udta/meta/ilst/covr）作为无时间戳的附图包（K__，NOPTS）。包序按上游 `mov_find_next_sample`：1 秒窗口内文件位置小者先、窗外解码时间小者先。
- **CLI**：`-show_chapters`（`-show_entries chapter=...` 同），节顺序同上游：包 → 流 → 章节 → 格式；无章节时 default/compact/csv/flat 不输出章节节（json/xml/ini 输出空节，与上游一致）；空报告整段不打印。
- **验证（参考 ffprobe，`python scratch/lists/rcmp.py`）**：`mkv_mpeg4_aac.mkv`、`copy.mkv`、参考生成的带章节 `ch_mkv.mkv` 的包与章节，`mp4_mpeg4_aac.mp4`、`ch_mp4.mp4`、`mov_mpeg4_pcm.mov`（PCM in MOV 的按块成包）、`demo/sample.mp4`（封面、AAC 裁剪、 KD_ 丢弃标志）、`esds_12345.mp4`、`mdhd_131072.mp4`（有编辑列表但不裁剪的反例）、`scratch/tc/r/in24.mp4`、`scratch/tc/r_out24n.mp4`（本移植转码输出）的包：compact/csv/flat/ini/json/xml 全部逐行一致。既有容器（WAV/FLAC/Ogg/Vorbis/AVI）回归全部保持一致。测试 796/796；快照构建通过；`source-files.txt` 已加入两个新文件。
- **坑**：EBML 的 vint 长度码是"前导 0 的个数"，8 字节 vint 是合法的段长度（不是占位值）；`find` 掉进数据里会撞上假匹配；闭包捕获的是变量副本，跨闭包累加会丢——改返回列表再用普通循环。MoonBit 的 `for _ in 0..<n` 之外还有 `0..<n` 里不能再写 `-`，要加括号。

## 追加十一：精简版 `ffprobe` 的包（`-show_packets`/`-count_packets`，2026-12-27）

- **包索引** `restricted/media/probe_packets.mbt`：`pub fn probe_packets(bytes) -> ProbePackets?`，`ProbePacket{stream_index, pts, dts, duration, size, pos, keyframe, discard_padding, strings_metadata}`，`ProbePackets{time_bases, packets, bit_rates, extradata_sizes, codec_types}`。按容器实现：原生 FLAC（`@format_decode.av_flac_open` 的帧表）、PCM WAV（自己的 RIFF 走查；每包字节 = 每秒位数/8/10/块对齐，向下取 2 的幂个块，`ff_pcm_default_packet_size`；`fmt ` 的 block_align 在 +20、位数在 +22）、Ogg FLAC（`av_ogg_flac_open`）、Ogg Vorbis（`av_ogg_vorbis_open`；末包裁剪量 = pts + 块大小 − 页粒位置，可为负时长，按 32 位无符号输出；extradata = `fixup_vorbis_headers`，注释头裁到 `16 + 厂商长度`，3 + 30 + 注释 + 设置；bit_rate = 标识头的名义码率）、AVI（自己的 `idx1`/`movi` 走查；流号是块 id 的第二个 ASCII 数字，`dc`=0x6364、`wb`=0x6277；位置 = movi 四字符码 + 偏移 + 8；PCM 时长 = 字节/块对齐，视频 1）。
- **CLI** `restricted/cli/ffprobe.mbt`：`-show_packets`、`-count_packets`（`-show_entries packet=...` 也触发）；节的顺序同上游：包 → 流 → 格式；`nb_read_packets` 按流计数；包标签与 side data（Strings Metadata、Skip Samples）照参考；不支持的容器报 `-show_packets and -count_packets are not supported for this input by this build`。顺手对齐了精简版原有的差异：只给 `-show_packets` 时不再多输出流/格式；JSON/XML 下 `sample_rate`、`bits_per_raw_sample`、`bit_rate` 是字符串、`profile` 行不输出、未知的 `channel_layout` 不输出；Ogg 的 Vorbis 评论挂在流上（disposition 之后）；24/32 位 PCM 的 `bits_per_raw_sample`。
- **验证（参考 ffprobe，`python scratch/lists/rcmp.py <文件> "<选项>"`）**：`flac.flac`、`wav_pcm{,_stereo,_6}.wav`、`ogg_flac.ogg`、`.scratch/vorbis/*.ogg`（5 个）、参考生成的 20 个不同采样率/声道/位宽的 WAV，以及 `avi_mpeg4_pcm.avi` 的包：`-show_packets -count_packets -show_streams -show_format` 在 default/compact/csv/flat/ini/json/xml 下全部逐行一致（AVI 只比包节，它的流/格式节仍受信封限制）。`restricted/media + restricted/cli + restricted/ffprobe` 796/796（新增 `probe_packets_wbtest.mbt`）；隔离快照构建通过，`compiled-packages.txt` 不变，`source-files.txt` 已加入两个新文件。
- **未做**：Matroska、MP4/MOV、FLV、ASF 等容器的包（精简版没有逐包读取层，要按容器写索引；这些容器的流/格式节也还只有信封字段）；`-show_chapters`、`-show_frames`；`-show_data`/`-show_data_hash`/`-read_intervals`；ADPCM WAV（信封打不开）；浮点 WAV（信封打不开）。上游在探测阶段读走的包会先于流节打印（`find_stream_info` 的探测包），本移植按节整块输出，上面的样本里顺序恰好一致，其他文件可能有别。

## 追加十：输出跟随源帧率 + MJPEG 视频（2026-12-27）

- `cmd/ffmpeg/transcode.mbt`：`TranscodeState` 记录每个访问单元对应源画面的时间戳（`stamps`，解码器压后吐出的画面记 -1）；`transcode_durations(stamps, ticks)` 把相邻已知时间戳的间隔按源刻度换算成输出 90 kHz 时钟上的每帧时长（已知时间戳的画面保持上一个时长，未知时间戳的平分剩余时间；完全没有时间戳时按 30 帧/秒）。刻度来自新加的 `MediaFile::stream_tick_rate(index)`（`libavformat/playback_rate.mbt`，包装私有 `stream_timebase`）。H.264 路径（含 `mp4_av_muxer_new` 与 `mp4_video_document` 两条）和 MJPEG 路径都走它。
- `-c:v mjpeg`：`transcode_mjpeg`（每画面一张基线 JPEG：Y `(y-16)*255/219`、色度 `(c-128)*255/224+128` 扩到全范围后调 `@codec.av_mjpeg_encode(..., format="yuvj420p")`），`transcode_mjpeg_file`（`mp4_mjpeg_muxer_new`，尺寸由 `transcode_jpeg_size` 解 JPEG 的 SOF 得到）。源有音频而没给 `-an` 时报 `MJPEG output is video-only; add -an to drop the audio`。`main.mbt` 的 `encode_video` 布尔改成 `video_codec`（"h264"/"mjpeg"），帮助文字同步。
- 验证（参考 ffprobe/ffmpeg）：24 fps 与 25 fps 的源（参考 ffmpeg 生成）两种编码的输出都是 24/1、25/1，帧数 96/100，解码无错；`demo/sample.mp4` 的输出为 8/1、32 帧——参考也把该源判为 8 fps（time_base 1/16384，包间隔 2048），MJPEG 输出 yuvj420p，对源 PSNR(Y) 28.7 dB。`cmd/ffmpeg` 10/10，合计 1616/1616。
- 注意：`scratch/tc/sample.mp4.mp4` 等不带 `r_`/`m_` 前缀的是旧的固定 30 fps 输出，核对时要重新生成。
- 未做：`-r`/`-s`/`-vf`、B 帧、像素格式转换、FFV1 视频接入、视频输出里的音频重编码、MP4 之外的视频容器。

## 追加九：`cmd/ffmpeg` 音频重编码（无专利编码器，2026-12-27）

- `cmd/ffmpeg/audio.mbt`（新）：`ffmpeg_audio_formats`（容器 → 默认编码器：flac/caf→flac，ogg/oga→vorbis，mp3，mp2，wav→pcm_s16le，matroska→alac）、`ffmpeg_audio_encoder`、`ffmpeg_audio_transcode`（`decode_audio_file` 后调 `DecodedAudio::to_flac/to_ogg_vorbis/to_mp3/to_mp2/to_mkv_alac/to_wav_s16`，每个编码器写自己的容器）。这些编码器都在 `restricted/`，属于尧哥要求先做的“无专利问题”功能；AAC 重编码仍未做。
- `main.mbt`：`-c:a <编码器>`（`-codec:a` 同；`-c X` 对全部流，此时必须 `-vn` 或源无视频）、`-vn`、`-an`（只在 `-c:v h264` 路径里丢音频）；`ffmpeg_output_format` 认识 flac/mp3/mp2/wav/mka/caf；输出是纯音频容器而没有 `-c:a` 时走音频路径并取容器默认编码器；源有视频而没给 `-vn` 时报 `The output is an audio file; add -vn to drop the video`；`-c:a` 指定的编码器不能写进该容器时报 `<codec> audio cannot be written into <format>`。
- **MoonBit 教训**：`a is b`（右边是变量）是永远成立的变量模式，不是比较；比较字符串要用 `==`。这个错误曾让所有输出都变成 FLAC。
- 验证（参考 ffmpeg）：mp3/wav/mka(alac)/mp2/caf(flac)/6 声道 wav 全部解码无错误，采样率和声道数与源一致；无损输出解码后的 MD5 与源逐位相同（FLAC、CAF-FLAC、WAV、Matroska-ALAC、6 声道 WAV/FLAC）。ADPCM_MS 源解出的样本数与参考相同（89840），输出 WAV 头按样本数写时长所以比源头的 2.000 秒多 0.03 秒。Vorbis 编码器只接受立体声（单声道源报错）。`cmd/ffmpeg` 9/9，合计 1615/1615。

## 追加八：`-show_log`/`-hwaccels` 与精简版 `ffprobe`（2026-12-27）

- `cmd/probe`：`-show_log <数字>`（照参考校验参数，非数字报 `Expected number for show_log but found: X`；本移植的解码器不记日志，输出不变）、`-hwaccels`（参考构建只打印横幅，这里不输出并退出 0）。
- `restricted/cli/ffprobe.mbt`：精简版 `ffprobe` 原来只输出信封里的 17 行，且输入文件必须紧跟在 `ffprobe` 后面（选项在前会崩溃）。现在选项可在输入前后任意位置；流字段照 ffprobe 的完整顺序输出，音频流按 codec 名、采样率、声道数和容器推导：`codec_long_name`/`sample_fmt`/`mime_codec_string`/每采样位数（`ffprobe_audio_codec` 表）、WAV 的 `codec_tag`（读 `fmt ` 块，WAVE_FORMAT_EXTENSIBLE 取 PCM tag 1 并按 `dwChannelMask` 给声道布局）、其余容器的默认声道布局、`1/采样率` 的时间基、起始时间（WAV 为 N/A）、`duration_ts`/`duration`、PCM 的码率、FLAC 的 34 字节 STREAMINFO；19 个 disposition 标志全 0。格式节补 `nb_programs`/`nb_stream_groups`/`format_long_name`/`probe_score`（WAV 99，其余 100），WAV 的 `start_time` 为 N/A；信封把 Ogg 写成 `oggflac`，改回 `ogg`。视频流只补固定的颜色/字段默认值，没有样本核对。
- 验证：`flac.flac`、`wav_pcm.wav`、`wav_pcm_stereo.wav`、`wav_pcm_6.wav` 的 `-show_format -show_streams` 与完整版 `cmd/probe` 逐行一致；`ogg_flac.ogg` 只差厂商标签的位置（信封放在格式层，完整版在流上）。`restricted/cli` + `restricted/ffprobe` 5/5。
- **未做**：精简版的包/帧/章节（`probe_media` 信封没有包，需要在 `restricted/format_decode` 上另建读包层）；精简版 `probe` 打不开 ADPCM WAV（`restricted/media/media.mbt` 只认 PCM tag 1，原有问题，未动）。

## 追加七：列表选项与 base64 转储（2026-12-27）

- 尧哥定方向：先做没有专利问题的功能（按仓库 `restricted/` 的分类）。ffprobe 的列表选项属于这一类。
- `libavformat/ffprobe_lists.mbt`（生成，`scratch/lists/gen.py`）：`ffprobe_format_list`，照 `print_format_list` 输出 `-formats/-demuxers/-muxers`。解复用器取自 `probe_registry`（139 个，含别名行如 `mov,mp4,m4a,3gp,3g2,mj2`），复用器取自 `av_remux_to` 的输出格式加 libavformat 里其他有封装入口的格式（adts/aiff/amr/au/caf/flac/ivf/vob/mp3/mxf/nut/wav，共 20 个）。行、标志和三份长名字（三张表各不相同）取自参考 ffprobe 的列表，只保留本移植实现的名字。参考构建没有的 `dash`、`pnm_pipe` 两个解复用器只标 D，长名字按上游源码。
- `libavformat/ffprobe_lists2.mbt`（生成，`scratch/lists/gen2.py`）：`ffprobe_table_list`，`-pix_fmts`（仓库源码里出现过的像素格式名，114 个）、`-sample_fmts`（12 个）、`-layouts`。行取自参考的静态表；像素格式的 I/O 转换标志对列出的每个非硬件格式都置位，这是假设，不是核实过的 swscale 能力。
- `-data_dump_format base64`：`FfprobeRequest.data_dump_format`，`ffprobe_data_dump`（Base64 每行 80 字符，首尾换行，照 `ff_data_to_base64`）；未知格式报 `Unknown data dump format with name '...'`。
- 验证（`scratch/lists/cmp.py`）：三个格式列表与参考的同名行逐行一致；`-data_dump_format base64 -show_packets -show_streams -show_data -of flat` 在 `mp4_mpeg4_aac.mp4` 上逐行一致，`sample.mp4` 只剩已知的空 `extradata` 行差异；`libavformat` + `restricted/ffprobe` + `cmd/probe` + `cmd/ffmpeg` 1613/1613。
- `libavformat/ffprobe_codecs.mbt`（生成，`scratch/lists/gen3.py`，`cmp3.py` 核对）：`ffprobe_codec_list`，`-codecs/-decoders/-encoders`。解码器 = `VideoDecoder::open` / `AudioDecoder::open` 接受的 codec 名（视频 32、音频 81，图像解码器按上游算视频）；编码器 = `ENCODERS` 名单（h264/hevc/av1、h261/ffv1、`restricted/image_encode` 的 17 个、flac/mp3/mp2/vorbis/alac），每项在脚本里断言实现文件存在。`-decoders/-encoders` 只标媒体类型（上游不标方向，末位是直接渲染能力位，本移植不跟踪）；`-codecs` 保留上游的 I/L/S 三个格式固有属性。与参考同名行逐行一致（codecs 112、decoders 110 中可比的 100、encoders 26 中可比的 20）；`amrnb/amrwb/ws_snd1` 参考构建没有，未列。
- `libavformat/ffprobe_filters.mbt`（生成，`gen4.py`）：`-filters`，按 `restricted/media` 里的 `audio_<名>`/`video_<名>` 文件或 `af_/vf_/awf_parse_<名>` 函数识别，170 个；时间线/切片线程两个标志本移植不跟踪，留空。与参考同名行逐行一致。
- `libavformat/ffprobe_lists3.mbt`：`-protocols`（只有 file）、`-devices`（空）、`-bsfs`（空），照实反映本移植。
- `mime_codec_string`（照 `D:/project/FFmpeg/libavformat/codecstring.c`、`vpcc.c`、`av1.c`）：VP9 `vp09.PP.LL.BB`——profile/位深/色度来自首个关键帧的帧头（`ffprobe_vp9_header`，`ffprobe_params_vp9`；为此 `ffprobe_read` 对无 extradata 的 VP9 也保留首个包），level 照 `get_vp9_level` 按图像大小和帧率估算；`.scratch/av1/vp9resize.ivf` 上与参考一致（`vp09.00.10.08`），`vp90-2-05-resize.ivf` 的宽高仍是容器头的 320x240（参考取首帧的 352x288），所以 level 也不同。HEVC 照 `codecstring.c`，需要 `hvc1` tag 和 Annex B 私有数据里的 SPS，没有样本核对。AV1 照 `av1.c`（`av1C` 四字节摘要 + 序列头 OBU 解析），**未核对**：参考构建的 AV1 解码是硬件专用的，而本仓库 `cmd/encode-av1` 的输出按上游逐位解析需要 71 位、载荷只有 64 位，对不上——可能是编码器写的序列头有问题，待查。
- **未做**：`-show_log`、`-hwaccels`、精简版同步。

## 追加六：`cmd/ffmpeg` 转码第一步（2026-12-27）

- `cmd/ffmpeg/transcode.mbt`（新）：`transcode_to_mp4`，照 `demux_packet` / `encode_frame` 的顺序「取包 → 解码 → 编码 → 封装」。视频走 `MediaFile::next_packet` + `VideoDecoder::decode/finish_video`，`yuv_bytes` 取 8 位 4:2:0 平面喂 `@codec.VideoEncoder`（H.264，`b_slices=false`，所以解码序即显示序、cts=0；`keyint=250`；QP 26 是编码器默认值）；编码器输出 Annex B，`transcode_nals` 拆 NAL，`transcode_avcc` 照 `ff_isom_write_avcc` 写 `avcC`，`transcode_avcc_sample` 把起始码换成 4 字节长度（MP4 样本必须是长度前缀；`mp4_video_document` 自己会转，所以纯视频路径不转）。音频只做复制，且只接受 AAC（ADTS 头去掉）。有音频用 `mp4_av_muxer_new`，纯视频用 `mp4_video_document`。
- 尺寸取自第一帧解码结果（MPEG-TS 里的 MPEG-4 容器不给宽高）。
- `cmd/ffmpeg/main.mbt`：`-c:v`/`-c` 为 `h264` 或 `libx264` 时置 `encode_video`，非 MP4 输出报错；`moon.pkg` 加 `libavcodec`。
- **验证**：7 个样本（sample.mp4、mp4/mkv/ts/flv 的 mpeg4+aac、copy.mkv、copy.h264）的输出用参考 ffmpeg `-f null` 全解码无错误，ffprobe 报 h264 yuv420p、帧数与源相同（32/50）。`sample.mp4` 逐帧与源比 PSNR：亮度 I 帧 45.7 dB、帧对齐正确；色度 PSNR 低（U 17 / V 14），但把参考解出的原始帧直接喂 `cmd/encode-h264` 得到完全相同的数字，所以这是现有编码器的色度质量，不是转码链路的问题。`cmd/ffmpeg` 7/7，`libavformat` 1601/1601，stream copy 回归通过。
- **未做**：帧率固定 30（`MediaPacket.pts` 的时基没查，暂未从源取）、编码参数（`-crf/-b:v/-r/-s/-vf`）、B 帧（需要编码器给出每帧 pts/dts）、非 4:2:0 或高位深源的转换、音频重编码（`-c:a aac`）、MP4 以外的输出、`-ss/-t/-map/-an/-vn`、精简版 `restricted ffmpeg`。
- **注意**：非 release 的 wasm 构建编码极慢（320×240 每帧约 6 秒），跑转码要加 `--release`。`fail()` 在 wasm 上表现为 `RuntimeError: unreachable`，报错信息在它前一行。

## 追加：`cmd/ffmpeg` 第一步（流复制）

- `cmd/ffmpeg/main.mbt`、`moon.pkg`（新）：ffmpeg 命令行骨架。已实现 `-i`、`-c[:SPEC] copy`（`-codec:` 同）、`-f FORMAT`、`-y`、`-v/-loglevel`、`-hide_banner`、`-stats/-nostats`、`-h`；输出格式默认按扩展名推断（mp4/m4v/m4a/mov/3gp、mkv/mka、webm、flv、ts/m2ts、avi、wmv/wma/asf、ogg/oga、opus）。流复制走 `@avf.av_remux_to`，能力范围与 `cmd/remux` 完全相同。输出已存在且没有 `-y` 时按上游措辞拒绝并退出 1。
- 明确拒绝并退出 1 的选项：`-ss`、`-t`、`-to`、`-map`、`-an/-vn/-sn/-dn`、`-vf`、`-af`、`-b:v`、`-b:a`、`-r`、`-s`，以及任何非 `copy` 的 codec（提示 `use -c copy`）。
- 验证：`demo/sample.mp4` → mkv / ts / flv 三种输出均成功，参考 ffprobe 读出的 `codec_name,codec_type` 与本端口 `cmd/probe` 一致（ts 的差异是上面记录的 TS 探测缺口，流本身正确）；无 `-y` 覆盖、重编码、`-ss`、未知扩展名、无输出五种错误路径的退出码均为 1（无输出时打印用法、退出 0，同上游只给 `-i` 的行为）。新文件 0 warning；`check_port_notices.py` 通过。
- **未做 / 待定**：转码。仓库里没有「编码后的包 → 容器」的通用打包层（只有 `demo/api/transcode.mbt` 里私有的 MP4 专用管线和大量两两配对的 `av_X_to_Y` 流复制函数），音频编码器也没有统一入口。转码需要先设计这一层，范围待定后再做：一种做法是第一版只支持输出 MP4/MKV（视频 H.264/HEVC/AV1，音频 AAC/FLAC/PCM），把 demo 的管线提炼进 `libavformat`；另一种是先补 `-ss/-t/-map` 的流复制再谈转码。精简版的 `restricted ffmpeg` 子命令同样没有通用调度，暂未加。

## 追加二：ffprobe 功能补全（2026-12-26）

- **帧小节**（`libavformat/ffprobe_frames.mbt`，新）：`-show_frames` / `-count_frames`。`MediaFile::ffprobe_read` 把文件读一遍，同时产出 packets 与 frames：视频帧（`key_frame`、`pts`、`pkt_dts`、`best_effort_timestamp`、`duration`、`pkt_pos`、`pkt_size`、宽高、`pix_fmt`、SAR、`pict_type`、`interlaced_frame`、`top_field_first`、`lossless`、`repeat_pict`、色彩描述、`alpha_mode`）与音频帧（`sample_fmt`、`nb_samples`、`channels`、`channel_layout`）。`pict_type` 与 IDR/IRAP 由 H.264/HEVC 片段头的 Exp-Golomb 码解出，用户数据未注册 SEI 作为帧 side data。读帧后 streams 多出 `coded_width`/`coded_height`（宏块对齐尺寸）、`refs`、`field_order`。packets 与 frames 同开时是一个 `packets_and_frames` 数组，包后紧跟它解出的帧；edit list 丢弃的首个 AAC 包不出帧。`-count_frames` 只解码计数、不列帧，此时 `nb_read_packets` 为 N/A。
- **节目表**：`-show_programs`（`MediaFile::ffprobe_programs`），MPEG-TS 的每个节目带 `program_id`/`program_num`/`nb_streams`/`pmt_pid`/`pcr_pid` 与 `service_name`/`service_provider` 标签，内含完整的 stream 小节；format 的 `nb_programs` 随之为 1。无节目的文件输出空的 `programs` 节。
- **探测**（`libavformat/ffprobe_probe.mbt`，新）：任何报告都先读一遍包。`ffprobe_extract_extradata` 为没有 `avcC`/`hvcC` 的 H.264/HEVC 流（MPEG-TS、裸 Annex B）从前 64 个包里取 SPS/PPS（HEVC 连 VPS）组成 Annex B extradata，于是 `profile`/`level`/`pix_fmt`/`width`/`height`/`mime_codec_string`/`extradata_size` 都有了；`ffprobe_apply_probe` 按 `ff_rfps_calculate` 的思路补 `r_frame_rate`（时间基除以包间隔的最大公约数）与 `avg_frame_rate`（帧数除以跨度秒数），按 `update_stream_timings` 补起始时间（MPEG-TS、Matroska 视频、MPEG-PS、ASF、Ogg），MPEG-TS 的流时长与 format 的 `start_time`/`duration`，MPEG-TS/ADTS 音频的 `bit_rate`。
- **顺带修正**：视频流没有 SAR 时按 `av_guess_sample_aspect_ratio` 显示 1:1；MOV 轨码率按媒体时长算（`Mp4Track::stream_bit_rate`，`bit_rate` 仍是 `esds` 的值，供原有测试与打包器使用）；MPEG-TS 的语言标签只在有描述符时输出；writer 选项串里没有 `=` 的对按上游报解析失败。
- **验证**：`demo/sample.mp4` 的全量报告（format、streams、chapters、packets、frames、两种计数、programs）在 default / compact / csv / flat / ini / json / xml 七种格式下**逐行一致**（default 7309 行）。19 个样本的 format+streams 对比：MP4/M4A 五个全等；MPEG-TS 的 `copy.ts` 差 6/6 行，裸 H.264 差 3/3 行；WAV 各差 1 行（`encoder` 标签）。`libavformat` 1601/1601，`restricted/ffprobe` wasm 与 wasm-gc 各 5/5，`check_port_notices.py` 通过。
- **仍未实现**：
  3. MPEG-TS/ADTS 音频的流 `duration_ts`/`bit_rate` 与裸 H.264 的 `r_frame_rate=16/1`：上游 `estimate_timings_from_pts` 只再读 64 KiB 的包就停，流时长取决于 `avformat_find_stream_info` 消耗到的位置；本实现读完整个文件，数值是全文件时长（例如 `copy.ts` 音频 363624 对上游 336457），不复刻。
  4. 精简版 `ffprobe` 仍只有 format/streams 两节（包/帧/章节需要精简侧的读包层，见追加八）。AV1 的 `mime_codec_string` 未与参考核对（见追加七）。
  5. 列表选项全部已做（见追加七）；只有 `-hwaccels` 没做（参考构建里该选项需要参数，本移植没有硬件加速）。

### 追加三：MPEG-4 part 2 视频头（2026-12-27）

- `restricted/video_decode/mpeg4`：`scan` 处理 VOS 起始码（0xB0，`mpeg4_decode_profile_level`：4 位 profile + 4 位 level，0/8 记作 level 0）和用户数据（0xB2，`DivX…Build…p`/`DivX…b…p` → `divx_packed`），VOL 的宽高比码按 `ff_h263_pixel_aspect` 存成 SAR。新增 `Mpeg4VolInfo` 与 `Mpeg4Decoder::vol_info()`（profile、level、宽高、宏块数、progressive、quarter_sample、divx_packed、SAR）。
- `ffprobe_extract_mpeg4`（`ffprobe_probe.mbt`）照搬 `extract_extradata_mpeg4`：包里第一个 GOP/VOP 起始码之前的内容作为 extradata，于是 TS/AVI 等没有私有数据的流也有 `extradata_size` 和头信息。
- `ffprobe_params_mpeg4`：`profile`（`ff_mpeg4_video_profiles`）、`level`、`pix_fmt=yuv420p`、`chroma_location=left`、宽高（coded 为宏块对齐）、SAR；流小节末尾按 `print_private_data` 打印解码器私有选项 `quarter_sample`/`divx_packed`（`FfprobeParams.private_options`）。
- 对比：`mp4_mpeg4_aac.mp4` 全等；`avi_mpeg4_pcm.avi` 2/1、`ts_mpeg4_aac.ts` 6/6、`mov_mpeg4_pcm.mov` 4/1（只剩标签、码率与 TS 时长）。`restricted/video_decode/mpeg4` + `libavformat` 1613/1613。

### 追加四：容器 metadata 与 Matroska（2026-12-27）

- **文件标签**（`MediaFile::ffprobe_format_tags`）：WAV `LIST/INFO`（`wav_read_tags`）、FLAC Vorbis comment（`flac_read_tags`）、AVI `INFO`（`AviDemux.tags`；`ISFT` 的键按上游 `avi_metadata_key` 改为 `software`，`avi_mux_test` 的期望随之更正）、Matroska 文件级 `Tags`（`MatroskaHeader.metadata`）、FLV `onMetaData`（`FlvFile.metadata`）。MOV 的 `udta` 直接放的 QuickTime 字符串标签（`©too`：2 字节长度 + 2 字节语言码 + Macintosh 字符串，`mov_read_udta_string`）现在能读出来。
- **流标签**：MOV 非 ISO 文件的 `vendor_id`（sample entry 的 vendor fourcc，`Mp4Track.vendor`）；Ogg FLAC/Vorbis/Opus 的 Vorbis comment 作为流 metadata；Matroska 的轨道名（`HANDLER_NAME`）和 `Targets` 指向该轨道的标签（`ENCODER`、`DURATION`）。后者由 `mkv_collect_tags` 一并收集到 `MatroskaHeader.track_tags`（TrackUID、键、值），字符串在首个 0 字节处截断。
- **Matroska**：`FlagDefault` → `DISPOSITION:default`；`CodecDelay` → `initial_padding`（`mkv_audio_padding_samples`），带延时的音频流 `start_pts` 为 0；`FlagInterlaced` 2（progressive）→ `field_order=progressive`；`Colour` 的 `Range`（0x55B9）1 → `tv`、2 → `pc`。`Colour` 元素整体作为 Bin 读入，由 `matroska_colour_range` 从字节里取值：用嵌套表声明它会被现有的 EBML 遍历器拒绝（EINVAL）。
- **时序/码率**：MOV 走旧式 uncompressed chunk 索引的 PCM 轨按 采样率 × 每样本位数 × 声道数 报 `bit_rate`；AVI 的 `avi_load_index`（索引项字节总和除以首末时间戳跨度，四舍五入，`avi_rate_from_index`）；Ogg FLAC 的 `duration_ts`/`bits_per_raw_sample` 来自 STREAMINFO；FLV 的 `videodatarate`/`audiodatarate` × 1024 为 `bit_rate`（`FlvFile.audio_bit_rate`），首个 tag 的时间为流起始时间（FLV 加入 `ffprobe_timed_container`）。
- **对比**：21 个样本中 15 个逐行一致（`sample.mp4`、esds/mdhd、mp4/m4a、mov、avi、mkv、ogg、flac、四个 wav）。剩余：ADTS ×2 各 5/5（`duration_ts`/`bit_rate`）、`copy.ts` 与 `ts_mpeg4_aac.ts` 各 6/6（音频时长）、`copy.h264` 3/3（`r_frame_rate`）、`copy.mkv` 2/2。`libavformat` + `restricted/ffprobe` + `restricted/video_decode/mpeg4` 1618/1618，`sample.mp4` 七种格式全量报告仍逐行一致，`check_port_notices.py` 通过，`cmd/ffmpeg` 与精简版 CLI 构建无错。

### 追加五：命令行选项（2026-12-27）

- `cmd/probe` 新增 `-o <file>`（先打开输出文件，失败报 `Failed to open output '<file>' with error: ...` 并退出 1；文件按 UTF-8 写入，`probe_utf8`，因为 wasm 上 `String::to_bytes` 是 UTF-16）、`-sections`（`probe_sections_list`，与参考逐行一致）、`-show_versions`（`ffprobe_versions`：`program_version` 与 `library_versions`，内容按本移植如实写：`compiler_ident=MoonBit`，库版本号是 FFmpeg n9.0.3 的）、`-show_error`（`ffprobe_error`，文件不存在 `code=-2`，打不开 `code=-1094995529`，输出后仍以失败退出）、`-show_data`（包的 `data` 与流的 `extradata` 十六进制转储，`probe_data_dump` 照 `print_data_xxd`，值以换行开头）、`-show_data_hash <算法>`（包的 `data_hash`，`ffprobe_data_hash`：CRC32、MD5、SHA160、SHA224、SHA256；未知算法报 `Unknown hash algorithm`）、`-read_intervals START%END,...`（`probe_parse_intervals` 把 `+` 偏移和 `+#N` 解析成绝对微秒，`ffprobe_interval_step` 在读包时丢弃区间外的包；不做 seek，区间前的包直接跳过）。
- 验证：`-sections` 逐行一致；`-show_packets -show_data -read_intervals 0%+#3 -of flat` 在 `mp4_mpeg4_aac.mp4` 上逐行一致；CRC32/MD5 哈希值与参考相同；`-show_error` 的 `[ERROR]` 节一致；区间错误信息与上游一致。
- **MPEG-TS 的包**：`TsPacket.stream_id`（PES 头的 stream id，`MPEGTS Stream ID` side data 的 `id`），`playback_ts_next` 把最后交出的 PES 下标记在 `cursor[3]`，`ffprobe_packet` 据此填 `pos`（PES 首个 TS 包的偏移；一个 PES 切出的后续音频帧为 N/A）和 `duration`（音频按每帧样本数：AAC 1024、MPEG 音频 1152、AC-3 1536；视频取到同流下一个有时间戳的包的间隔，最后一个包沿用前一个的间隔）。`copy.ts -show_packets` 在七种格式下都逐行一致（default 3502 行）。
- **未做**：`-show_log`、`-data_dump_format base64`、列表类选项、VP9/AV1/HEVC 的 `mime_codec_string`；精简版 `ffprobe`（npm）仍只报告 format/streams，因为报告构建器在 `libavformat`（约 105 KB，依赖 `MediaFile` 和全部解复用器），而精简包不含 `libavformat`。
