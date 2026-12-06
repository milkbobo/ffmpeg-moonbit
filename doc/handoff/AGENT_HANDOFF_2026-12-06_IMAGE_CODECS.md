# 交接：图像编解码器（Targa、QOI、Radiance HDR、JPEG-LS、SGI、Sun Rasterfile）

写于 2026-12-06，中午随 SGI 与 Sun Rasterfile 那一片更新。接手人从这里继续，不要重新侦察。

## 1. 这一轮做了什么

用户的要求是「继续迁移常用功能，你帮我选」，一片一片做。本轮完成四片，施工记录在 `doc/PORTING_HISTORY.md` 的 §752 到 §755。

| 片 | 内容 | 记录 | 主要文件 | 提交 |
| --- | --- | --- | --- | --- |
| Targa（TGA）与 QOI | 解码 `av_targa_decode`、`av_qoi_decode`，编码 `av_targa_encode`、`av_qoi_encode`；`.qoi` 接入 `MediaFile::open` | §752 | `libavcodec/targa.mbt`、`qoi.mbt`；`libavformat/targa_realdata_wbtest.mbt`、`targa_playback_wbtest.mbt` | `54de7d5`，已推送 |
| Radiance HDR | 编解码器 `av_hdr_decode`、`av_hdr_encode`（帧为 `gbrpf32le`）；`.hdr` 接入 `MediaFile::open` | §753 | `libavcodec/hdr.mbt`；`libavformat/hdr_realdata_wbtest.mbt`、`hdr_playback_wbtest.mbt` | `54de7d5`，已推送 |
| JPEG-LS | 解码器，并入 `av_mjpeg_decode` 的 SOF55 分支；`.jls` 接入 | §754 | `libavcodec/jpegls.mbt`、`jpegls_scan.mbt`、`mjpeg.mbt`；`libavformat/jpegls_realdata_wbtest.mbt`、`jpegls_playback_wbtest.mbt` | `54de7d5`，已推送 |
| SGI 与 Sun Rasterfile | 解码 `av_sgi_decode`、`av_sunrast_decode`，编码 `av_sgi_encode`、`av_sunrast_encode`；`.sgi`、`.sun` 接入 | §755 | `libavcodec/sgi.mbt`、`sunrast.mbt`；`libavformat/sgi_sunrast_realdata_wbtest.mbt`、`sgi_sunrast_playback_wbtest.mbt` | 已随 2026-12-06 中午的提交推送 |

播放管线的接入点每一片都一样：`libavformat/probe.mbt`（`FormatId`、`name()`、`extensions()`、`mime`、探测表）、`libavformat/playback.mbt`（`MediaFile::open` 的格式分支、`VideoDecoder::open` 的 `codec_id` 分支、`decode` 的分支）、`libavformat/image2.mbt`（探测函数）。

## 2. 验证状态

- `moon test -p milkbobo/ffmpeg-moonbit/libavformat --target wasm-gc --no-render`：**1347/1347**。
- `moon check --no-render`：**0 error**，只有既有 warning。
- 对拍 FFmpeg 9.0.3（docker `ffmpeg-903-ref:n9.0.3`）：
  - Targa：解码 54 个、编码 30 个文件一致；QOI 10 个文件一致。
  - HDR：解码 22 个文件 MD5 一致，编码 11 个文件逐字节一致。
  - JPEG-LS：解码 97 个文件 MD5 一致，12 个坏文件两边都拒绝。
  - SGI 与 Sun Rasterfile：解码 108 个文件 MD5 一致（FFmpeg 编码器写的 78 个，手写的 30 个），编码 78 个文件逐字节一致，27 个坏文件两边都拒绝。
- 参考数据与生成脚本：`scratch/targa_ref/`、`scratch/hdr_ref/`、`scratch/jls_ref/`、`scratch/sgi_ref/`。每个目录里有 `gen.sh`（docker 里跑）、`mk.py`（本机手写文件）、`gen_test.py`（生成 `*_wbtest.mbt`，把文件 base64 内嵌）、`docs.py`（写文档）；`sgi_ref` 里还有 `mk_gen.py`（写 `gen.sh`）和 `wire.py`（接入播放门面）。

## 3. 怎么重跑

```
export PATH="$HOME/.moon/bin:$PATH"
moon test libavformat/sgi_sunrast_realdata_wbtest.mbt --target wasm-gc --no-render
```

重新取参考（以 SGI 与 Sun Rasterfile 为例，其余目录同理）：

```
python scratch/sgi_ref/mk_gen.py
python scratch/sgi_ref/mk.py
MSYS_NO_PATHCONV=1 docker run --rm --memory 700m --entrypoint sh -v "D:\project\FFmpeg-n9.0.2\moonbit\scratch\sgi_ref:/work" ffmpeg-903-ref:n9.0.3 -c "sh /work/gen.sh > /work/out.txt 2>&1"
python scratch/sgi_ref/gen_test.py
```

## 4. 已知差异与没做的

- **Targa 没有魔数**，不能从 `MediaFile::open` 打开，只能直接调 `av_targa_decode`。FFmpeg 同样。
- **JPEG-LS 扫描中途出错**：FFmpeg 只记日志并输出解了一半的帧，本实现返回错误。FFmpeg 要加 `-err_detect explode` 才拒绝。
- **JPEG-LS 没做**：调色板（LSE 的 2、3 号）、样本交错（ILV=2）、超大图，返回 PATCHWELCOME；没有编码器；16 位灰度用 ILV=1 的文件两边都拒绝。
- **像素格式名跟着 FFmpeg 9.0.3**：黑白位图叫 `monow`（不是 `monowhite`），带填充的 32 位叫 `0rgb`、`0bgr`。
- **`pal8` 帧经播放门面时不带调色板**（与 Targa 的 `pal8` 做法相同），只有 `av_sunrast_decode` 的返回值里有调色板。
- **没有逐字节比过的一处**：Sun Rasterfile 编码器的测试用 FFmpeg 文件里的颜色表当输入，调色板是怎么来的没有比。

## 5. 踩过的坑（省得再踩）

详细的在 `PORTING_HISTORY.md` 各节的「踩坑」里，最容易再踩的几条：

- **docker 虚拟机只有 4GB 内存、没有交换区**。`palettegen` 用默认统计模式配 `-frames:v 1` 的 lavfi 输入会把内存吃光：先是容器里的进程 `Killed`，然后引擎接口一直返回 500，要重启 Docker Desktop（结束 `Docker Desktop.exe` 再启动，尧哥的 postgres、redis 容器会自己起来）。写法是 `palettegen=stats_mode=single`，并且给容器加 `--memory 700m`。
- **文件名里不能有冒号**：`crop=7:5` 的尺寸拼进文件名会在 Windows 的挂载目录上出问题，脚本里换成 `7x5`。
- 对拍的检查函数不要遇到第一只失败文件就停，要数失败个数、最后断言为 0。
- `testsrc2` 把奇数尺寸取整，奇数帧用大一号的尺寸再 `crop`；`geq` 里取余写 `mod(a,b)`。
- 含反斜杠的源码改动一律用编辑工具或脚本文件，命令行的 heredoc 会少吃一层反斜杠。
- 删除文件用 `zcode-trash`，不要写 `rm`（会被钩子拦截）。
- 接入脚本重复跑会重复登记，重跑前先看文件里有没有。
- MoonBit：分支里的 `let x = ...` 是新变量，不是给外层变量赋值。

## 6. 下一片候选

按常用程度：JPEG 2000 解码、DDS、DPX、OpenEXR、PCX。都在 docker 参考环境里有 FFmpeg 的原生解码器，可以对标。WebP 不能选：FFmpeg 9.0.3 只剩 libwebp 封装。

## 7. 相关文档

- `doc/PORTING_HISTORY.md` §752 到 §755
- `doc/handoff/AGENT_HANDOFF_2026-12-05_VIDEO_CONTAINERS.md`（上一份，末尾有前几片的补记）
