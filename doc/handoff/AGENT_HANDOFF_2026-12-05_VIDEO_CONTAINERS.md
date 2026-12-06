# 交接：视频容器迁移（ASF/WMV、MXF、MP4）

写于 2026-12-05。接手人从这里继续，不要重新侦察。

## 1. 这一轮做了什么

用户的要求是「继续迁移常用功能」，一片一片做。本轮完成四片，施工记录在 `doc/PORTING_HISTORY.md` 的 §696～§699，全部已提交并推送到 `origin/master`。

| 片 | 内容 | 记录 | 主要文件 |
| --- | --- | --- | --- |
| ASF/WMV 视频轨 | 带视频的 ASF 经统一 `MediaFile::open` 播放；H.264、MJPEG 可解码，其余标签只解复用 | §696 | `asf.mbt`、`asf_av_wbtest.mbt`、`asf_av_realdata_wbtest.mbt`、`playback.mbt` |
| MXF 补全 | OP1a 封装器 `MxfMuxer` 与索引表解析（可寻址） | §697 | `mxf_demux.mbt`、`mxf_mux.mbt`、`mxf_mux_tags.mbt` 及测试 |
| MP4 A/V 封装器补强 | `Mp4AvMuxer` 增加 MJPEG 视频轨（`mp4v`+`esds`）与 MP3 音轨（`mp4a`+`esds`） | §698 | `mp4_av_mux.mbt`、`mp4_av_mjpeg_mp3_realdata_wbtest.mbt` |
| MP4 faststart 补强 | `mp4_faststart` 改成通用顶层布局，与 FFmpeg 的结果逐字节相同 | §699 | `mp4_faststart.mbt`、`mp4_faststart_realdata_wbtest.mbt` |
| IVF 封装与播放 | `IvfMuxer`、`av_ivf_open` 与 `MediaFile::open` 接入 AV1、VP9；封装输出与 FFmpeg 逐字节相同 | §714 | `ivf_mux.mbt`、`ivf_demux.mbt`、`ivf_realdata_wbtest.mbt`、`playback.mbt`、`playback_dump.mbt`、`probe.mbt` |
| image2 图片序列 | 文件名模式、image2pipe 拆帧、`MediaFile::open_images` | §715 | `image2.mbt`、`image2_realdata_wbtest.mbt` |
| SRT / WebVTT 字幕 | 解析与生成，接入 `MediaFile::open` | §716 | `subtitle_text.mbt`、`subtitle_text_realdata_wbtest.mbt` |
| rawvideo / Y4M | 像素格式与帧大小、Y4M 读写、`MediaFile::open_raw_video` | §717 | `rawvideo.mbt`、`rawvideo_realdata_wbtest.mbt` |
| GIF | LZW、解复用、解码（BGRA 画面）、编码器 | §718 | `gif_lzw.mbt`、`gif_dec.mbt`、`gif_enc.mbt`、`gif_realdata_wbtest.mbt` |
| BMP 编解码 | 解码（RGB、位域、调色板、RLE）、编码、`.bmp` 接入 `MediaFile::open` | §719 | `libavcodec/bmp.mbt`、`libavformat/bmp_realdata_wbtest.mbt`、`bmp_playback_wbtest.mbt` |

§700～§713 由另一个会话在同一仓库并行完成（提交 `2847b24`），见 `AGENT_HANDOFF_2026-12-05_CONCAT_REMUX_SEEK.md`。§714～§718 的五片叠在它之上（已提交 `babf582`）；§719 的 BMP 叠在其上，回归 `libavformat` **1269/1269**。十片均已提交。

## 2. 验证状态

本轮（§710–§713）完成 MKV/TS 音频 seek、ASF 元数据保留与通用 remux CLI：

- `moon test libavformat --target wasm-gc --no-render`：**1236/1236**。
- `moon check --target wasm-gc --no-render`：**0 error**，只有既有 warning。
- MKV `decode-audio --seek 1.0` 从 96,256 样本降到 49,152；TS 音频 seek 正确定位相对时间。
- 带 title/artist/comment/genre 的 WMV 经重封装后标签与源完全一致。
- `cmd/remux` 重写真实 H.264+AAC MKV/TS，FFmpeg 9.0.3 逐帧哈希序列与源一致。
- 全仓 `moon test --target wasm-gc --no-render` 再次尝试，仍在测试命令生成阶段报 `CreateProcessW: 文件名或扩展名太长`，未进入执行。
- 工作树未提交；没有执行 commit/push。

每片的对拍结论见 `doc/PORTING_HISTORY.md` §710–§713。

## 3. 已知差异（没做，不是漏）

- **MP3 音轨**：`esds` 的最大码率写成平均码率，缓冲区大小写 0（FFmpeg 取自编码器内部状态，样本里没有）；不写 `btrt`；不做编码器延迟修剪（FFmpeg 用 `elst` 跳过 1105 个采样）。
- **MJPEG 视频轨**：条目里不写 `pasp`。
- **faststart**：只支持整文件在内存里改写，不做 FFmpeg 的流式搬移；分片 MP4 不支持。
- **MXF**：只支持 OP1a，一条 H.264 视频加可选的 48 kHz 16/24 位 PCM。
- **ASF**：已支持 H.264/MJPEG 视频-only 与视频+WMA 音频；整文件字节布局不与 FFmpeg 逐字节相同，但解码帧与 seek 结果一致。其他视频编码（如 WMV2）仍只解复用。

## 4. 下一片的候选

第一轮候选（均已由两个会话完成）：

1. **fMP4 / HLS 分片补强**：已完成（§702）。
2. **concat 解复用器**：已完成 API 与 CLI 本地资源读取（§700、§704）。
3. **MKV / MPEG-TS 视频播放核查**：已完成（§701）。
4. **ASF 视频写入器**：已完成 H.264/MJPEG 视频-only 与 A/V 封装（§705）。
5. **ASF 重封装 CLI**：已完成（§707）。
6. **MPEG-TS/MKV seek CLI**：已完成（§708）。
7. **MKV/TS 音频 seek**：已完成（§710）。
8. **ASF 元数据保留**：已完成（§711）。
9. **通用 remux CLI**：已完成 ASF/TS/MKV 支持矩阵（§712）。

2026-12-05 晚补做并已提交：IVF（§714）、image2 序列（§715）、SRT / WebVTT（§716）、rawvideo / Y4M（§717）、GIF（§718）。

还能做的：仓库里仍然没有的常见项有 GIF 的调色板生成（现在只收 pal8 帧）、SRT 与 WebVTT 互转、H.261 / H.263、TIFF / BMP / WebP 等图片编解码器；也可以扩展 remux 的编码/容器矩阵（MP4、HEVC、多音轨）。写入器现状：MP4、MKV、FLV、AVI、MPEG-PS、NUT、MXF、ASF（音视频）、TS、WebM、OGG、RM 都已有。

## 5. 怎么做下一片

1. 只读侦察，最多一轮（不超过 3 次读文件），摸清现状。
2. 范围有不止一种解释时，用 AskUserQuestion 给 2～4 个选项，推荐项标 `(Recommended)` 置顶。
3. 用 docker 镜像 `ffmpeg-903-ref:n9.0.3` 生成参考数据，期望值由脚本提取，不手抄。
4. 新增测试，跑回归，更新 README 和 `PORTING_HISTORY.md` 的下一节（§700 起）。
5. 用户明确要求后才提交。

## 6. 参考环境与脚本

- 对标源码：`D:\project\FFmpeg`（n9.0.3）。`FFmpeg-n9.0.2` 只是仓库落脚目录，里面的 `libavformat` 是 C 源码，**不要往里写文件**。
- 镜像：`ffmpeg-903-ref:n9.0.3`，用法如下（需要 `--entrypoint sh` 和 `MSYS_NO_PATHCONV=1`）：

  ```
  MSYS_NO_PATHCONV=1 docker run --rm --entrypoint sh \
    -v "D:\project\FFmpeg-n9.0.2\moonbit\scratch\<目录>:/work" \
    ffmpeg-903-ref:n9.0.3 /work/<脚本>.sh
  ```

- 本轮的脚本都在被 git 忽略的 `scratch/` 下：`scratch/mp4_more_ref/`（MP4 MJPEG/MP3）、`scratch/mp4_fs_ref/`（faststart）、`scratch/ivf_ref/`、`scratch/img2_ref/`、`scratch/sub_ref/`、`scratch/raw_ref/`、`scratch/gif_ref/`。里面的 `gen_test.py` 生成对应的 `*_realdata_wbtest.mbt`，`docs.py` 写 README 与施工记录。

## 7. 踩过的坑

**docker**

- 容器脚本开头必须 `cd /work`，否则输出写进容器根目录，随容器消失。
- 容器内新建的子目录宿主机看不到，直接写挂载根。
- 镜像里没有 `python3`。
- 镜像里 lavfi 默认输出 4:4:4，x264 baseline 拒绝，测试源要写 `format=yuv420p`。
- `-c:a`、`-b:a` 这类输出选项要放在输出文件之前的输入之后，不能和 `-i` 拼在同一个变量里。

**MoonBit**

- `b"..."` 是 `Bytes`，`av_base64_decode` 的入参也是 `Bytes`，数据表用 `b"..."`。
- 用到 `fail`、`unwrap`、`assert_eq` 的辅助函数要标 `raise`；不标时报错落在调用处的类型不匹配上，不容易看出根因。
- `Int64` 没有 `reinterpret_as_uint`，先钳到 `Int` 范围再转。
- `moon test <文件>` 一次只能带一个文件路径，多个 `-f` 也不行。
- 不要对整个模块跑 `moon fmt`，会重排全仓库大量无关文件。

**生成器**

- 用 Python 写生成器时，输出路径要按脚本所在目录算对层级。本轮有一次少算一级，把测试文件写进了 `FFmpeg-n9.0.2/libavformat`，已用 `zcode-trash` 移走。
- heredoc 里给 Python 传含 `\n` 转义的替换串不可靠，改用 Write/Edit 工具改脚本。

**其他**

- 删除文件一律 `zcode-trash <路径>`。rm-guard 钩子按词拦截 `rm`、`rd`、`del`、`erase`，命令里出现这些词（哪怕只是文件名的一部分）也会被拦。
- `grep` 是 ugrep 的包装，搜源码用 `command grep -a`。

## 8. 工作区

这一轮的九片全部提交后工作区应当干净，只剩被忽略的 `scratch/`。如果接手时看到未提交的改动，先查 `git status` 和 `git log` 确认来源，不要直接提交。

2026-12-05 晚：工作区里的未提交改动是 §714 的 IVF 这一片（用户没有要求提交）。候选清单补三项：image2 图片序列读写、SRT / WebVTT 字幕、rawvideo / Y4M 裸视频，仓库里都没有。

2026-12-05 晚补记（§714～§718）：

- 都从 `MediaFile::open` 走得通：`.ivf`、`.y4m`、`.gif`、`.srt`、`.vtt`；另外有 `MediaFile::open_images`（image2pipe）和 `MediaFile::open_raw_video`（裸视频）。
- 播放管线新增了 `VideoFrame::data` 的 `Raw` 变体（裸视频、GIF 画面），裸视频流的像素格式名放在 `extradata` 里。
- MoonBit 坑：方法里改自身字段要在结构体字段上写 `mut`；`loop`、`ref` 是保留字；`Int` 没有 `to_int32`，用 `st_to_i32(x.to_int64())`；`Bytes` 不可按下标赋值，先攒 `Array[Byte]`；解元组不能直接赋值给 `mut` 变量；`String::to_bytes` 已弃用，用 `utf8_from_string`。
- 用命令行改文件时，heredoc 和 `python -c` 里的反斜杠会被吃掉：含转义的改动写成脚本文件再运行。

2026-12-05 夜补记（§719 BMP）：接手人先看这几条。

- **提交状态**：§714～§718 在 `babf582`，§719 在其后的一个提交；截至写这份记录都**没有推送**到 origin。
- **测试位置**：BMP 的测试放在 `libavformat` 下（`bmp_realdata_wbtest.mbt`、`bmp_playback_wbtest.mbt`），实现放在 `libavcodec/bmp.mbt`。原因是 `libavcodec` 的测试文件太多，单独跑任意一个 `*_wbtest.mbt` 都会在生成命令时报 `CreateProcessW: 文件名或扩展名太长`（已有的 `png_wbtest.mbt` 也一样）。这是仓库原有问题，没有修。以后给 `libavcodec` 加测试要先解决它，或者同样放到 `libavformat` 里用 `@libavcodec.xxx` 调。
- **还能做的常见项**（仓库里都没有）：TIFF、WebP、JPEG-2000、PGM/PPM 这些图片编解码器；GIF 的调色板生成；SRT 与 WebVTT 互转；H.261 / H.263。
- **参考数据**：`scratch/bmp_ref/gen.sh`（需要同时挂载 `scratch/gif_ref` 到 `/in`，pal8 的图从那里的 PNG 转来）；`gen_test.py` 生成测试文件，生成后要把 `av_bmp_decode` / `av_bmp_encode` 改成 `@libavcodec.` 前缀。
- **这一片的坑**：本仓库的 `Int` 是 32 位，读 32 位小端值要按 `Int64`；FFmpeg 的 pal8 调色板透明度固定 255；Python 模板含字节转义要用原样字符串。

2026-12-05 夜补记（§749 PNM）：尧哥睡前让代理自选一片，选了 PNM（PGM/PPM/PBM/PAM/PGMYUV）编解码器。实现在 `libavcodec/pnm.mbt`，测试 `libavformat/pnm_realdata_wbtest.mbt`、`pnm_playback_wbtest.mbt`，参考数据 `scratch/pnm_ref/`（`gen.sh` + `gen_test.py`，`wire.py` 是接入脚本）。**已随 `78bb017` 提交推送**，回归 `libavformat` 1306/1306。接手人先看 `PORTING_HISTORY.md` §749。没做的：PFM/PHM 浮点格式；PAM 不能从 `MediaFile::open` 打开（FFmpeg 的探测同样不认）。

2026-12-06 凌晨补记（§750 TIFF）：尧哥睡前再次让代理自选一片，选了 TIFF 解码器。实现在 `libavcodec/tiff.mbt`、`tiff_strip.mbt`、`tiff_frame.mbt`，测试 `libavformat/tiff_realdata_wbtest.mbt`、`tiff_playback_wbtest.mbt`，参考数据 `scratch/tiff_ref/`（`gen.sh` 在 docker 里跑，`mk.py` 在本机生成手写文件，`gen_test.py` 生成测试，`wire.py` 是接入脚本）。对拍 155 个文件与 FFmpeg 9.0.3 一致。**已随 `78bb017` 提交推送**，回归 `libavformat` 1313/1313。接手人先看 `PORTING_HISTORY.md` §750。没做的：瓦片、传真、LZMA、内嵌 JPEG、Bayer、浮点、DNG。下一片候选：WebP 解码、JPEG 2000、TIFF 编码器。

2026-12-06 凌晨再补（§751 TIFF 编码器）：尧哥睡前第三次让代理自选一片，选了 TIFF 编码器加一个 zlib 压缩器。实现在 `libavcodec/tiff_enc.mbt`、`tiff_enc_lzw.mbt`、`deflate.mbt`，测试 `libavformat/tiff_encode_wbtest.mbt`，参考数据 `scratch/tiff_ref/enc2/`（`gen_enc.sh`、`gen_test_enc.py`）。153 个文件与 FFmpeg 9.0.3 逐字节一致。**已随 `78bb017` 提交推送**，回归 `libavformat` 1319/1319。接手人先看 `PORTING_HISTORY.md` §751。至此 PNM（§749）、TIFF 解码（§750）、TIFF 编码（§751）三片都已提交。下一片候选：WebP 解码、JPEG 2000、PNG 编码器。

2026-12-06 凌晨三补（§752 Targa 与 QOI）：尧哥睡前第四次让代理自选一片，选了 Targa（TGA）编解码器和 QOI 编解码器。实现在 `libavcodec/targa.mbt`、`qoi.mbt`，测试 `libavformat/targa_realdata_wbtest.mbt`、`targa_playback_wbtest.mbt`，参考数据 `scratch/targa_ref/`（`gen.sh`、`mk.py`、`gen_test.py`，`wire.py` 是接入脚本）。Targa 解码 54 个、编码 30 个文件，QOI 10 个文件与 FFmpeg 9.0.3 一致。**已随 2026-12-06 的提交推送**，回归 `libavformat` 1326/1326。接手人先看 `PORTING_HISTORY.md` §752。Targa 没有魔数，不能从 `MediaFile::open` 打开（FFmpeg 同样）。下一片候选：WebP 解码、JPEG 2000、JPEG-LS、Radiance HDR。
2026-12-06 凌晨四补（§753 Radiance HDR）：尧哥睡前第五次让代理自选一片，选了 Radiance HDR（`.hdr`）编解码器。实现在 `libavcodec/hdr.mbt`（`av_hdr_decode`、`av_hdr_encode`，帧是 `gbrpf32le`），测试 `libavformat/hdr_realdata_wbtest.mbt`、`hdr_playback_wbtest.mbt`，参考数据 `scratch/hdr_ref/`（`gen.sh`、`mk.py`、`gen_test.py`，`wire.py` 是接入脚本）。FFmpeg 编码器写的 11 个文件解码 MD5 一致、编码逐字节一致，11 个手写文件（旧式游程、`#?RGBE` 魔数、8 种分辨率写法、多行文件头、行头后接旧式编码、窄图）解码 MD5 一致，4 个坏文件两边都拒绝。**已随 2026-12-06 的提交推送**（连同 §752 的 Targa 与 QOI），回归 `libavformat` 1331/1331。接手人先看 `PORTING_HISTORY.md` §753。下一片候选：WebP 解码、JPEG 2000、JPEG-LS。
2026-12-06 上午五补（§754 JPEG-LS 解码器）：尧哥睡前第六次让代理自选一片，选了 JPEG-LS 解码器（FFmpeg 9.0.3 已没有原生 WebP 解码器，只剩 libwebp 封装，没法对标）。实现在 `libavcodec/jpegls.mbt`、`jpegls_scan.mbt`，接在 `mjpeg.mbt` 的 SOF55 分支；`jpegls_pipe` 接入 `probe.mbt`/`playback.mbt`/`image2.mbt`；测试 `libavformat/jpegls_realdata_wbtest.mbt`、`jpegls_playback_wbtest.mbt`，参考数据 `scratch/jls_ref/`（`gen.sh`、`mk.py`（带一个小的 JPEG-LS 编码器）、`gen_test.py`，`wire.py`、`wire2.py` 是接入脚本）。FFmpeg 编码器写的 23 个文件和手写的 74 个文件解码 MD5 一致，12 个坏文件两边都拒绝。**已随 2026-12-06 的提交推送**（连同 §752 的 Targa 与 QOI、§753 的 HDR）；交接见 `AGENT_HANDOFF_2026-12-06_IMAGE_CODECS.md`，回归 `libavformat` 1336/1336。接手人先看 `PORTING_HISTORY.md` §754。下一片候选：JPEG 2000 解码、DDS、DPX、OpenEXR、SGI、Sun Rasterfile、PCX。
2026-12-06 中午六补（§755 SGI 与 Sun Rasterfile 编解码器）：尧哥睡前第七次让代理自选一片，选了 SGI 与 Sun Rasterfile（解码、编码都有，参考数据 `scratch/sgi_ref/`）。
对拍：解码 108 个文件 MD5 一致，编码 78 个文件逐字节一致，27 个坏文件两边都拒绝；回归 `libavformat` 1347/1347。
**§755 已随 2026-12-06 中午的提交推送**。新的交接文件是 `AGENT_HANDOFF_2026-12-06_IMAGE_CODECS.md`，docker 内存的坑记在那里。
