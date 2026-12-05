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

2026-12-05 候选均已完成：

1. **fMP4 / HLS 分片补强**：已完成（§702）。
2. **concat 解复用器**：已完成 API 与 CLI 本地资源读取（§700、§704）。
3. **MKV / MPEG-TS 视频播放核查**：已完成（§701）。
4. **ASF 视频写入器**：已完成 H.264/MJPEG 视频-only 与 A/V 封装（§705）。
5. **ASF 重封装 CLI**：已完成（§707）。
6. **MPEG-TS/MKV seek CLI**：已完成（§708）。
7. **MKV/TS 音频 seek**：已完成（§710）。
8. **ASF 元数据保留**：已完成（§711）。
9. **通用 remux CLI**：已完成 ASF/TS/MKV 支持矩阵（§712）。

下一轮可继续扩展 remux 的编码/容器矩阵（如 MP4、HEVC、多音轨），或补 HLS/DASH 写入 CLI。写入器现状：MP4、MKV、FLV、AVI、MPEG-PS、NUT、MXF、ASF（音视频）、TS、WebM、OGG、RM 都已有。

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

- 本轮的脚本都在被 git 忽略的 `scratch/` 下：`scratch/mp4_more_ref/`（MP4 MJPEG/MP3）、`scratch/mp4_fs_ref/`（faststart）。里面的 `gen_test.py` 生成对应的 `*_realdata_wbtest.mbt`，`docs.py` 写 README 与施工记录。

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

四片全部提交后工作区应当干净，只剩被忽略的 `scratch/`。如果接手时看到未提交的改动，先查 `git status` 和 `git log` 确认来源，不要直接提交。
