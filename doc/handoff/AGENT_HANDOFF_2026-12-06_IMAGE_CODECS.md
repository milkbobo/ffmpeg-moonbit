# 交接：图像编解码器（Targa、QOI、Radiance HDR、JPEG-LS）

写于 2026-12-06。接手人从这里继续，不要重新侦察。

## 1. 这一轮做了什么

用户的要求是「继续迁移常用功能，你帮我选」，一片一片做。本轮完成三片，施工记录在 `doc/PORTING_HISTORY.md` 的 §752 到 §754，随本文档同一次提交推送到 `origin/master`。

| 片 | 内容 | 记录 | 主要文件 |
| --- | --- | --- | --- |
| Targa（TGA）与 QOI | 两个编解码器：解码 `av_targa_decode`、`av_qoi_decode`，编码 `av_targa_encode`、`av_qoi_encode`；`.qoi` 接入 `MediaFile::open` | §752 | `libavcodec/targa.mbt`、`qoi.mbt`；`libavformat/targa_realdata_wbtest.mbt`、`targa_playback_wbtest.mbt` |
| Radiance HDR | 编解码器 `av_hdr_decode`、`av_hdr_encode`（帧为 `gbrpf32le`）；`.hdr` 接入 `MediaFile::open`（`hdr_pipe`） | §753 | `libavcodec/hdr.mbt`；`libavformat/hdr_realdata_wbtest.mbt`、`hdr_playback_wbtest.mbt` |
| JPEG-LS | 解码器，并入 `av_mjpeg_decode` 的 SOF55 分支；`.jls` 接入 `MediaFile::open`（`jpegls_pipe`） | §754 | `libavcodec/jpegls.mbt`、`jpegls_scan.mbt`、`mjpeg.mbt`；`libavformat/jpegls_realdata_wbtest.mbt`、`jpegls_playback_wbtest.mbt` |

播放管线的接入点三片都一样：`libavformat/probe.mbt`（`FormatId`、`name()`、`extensions()`、`mime`、探测表）、`libavformat/playback.mbt`（`MediaFile::open` 的格式分支、`VideoDecoder::open` 的 `codec_id` 分支、`decode` 的分支）、`libavformat/image2.mbt`（探测函数）。

## 2. 验证状态

- `moon test -p milkbobo/ffmpeg-moonbit/libavformat --target wasm-gc --no-render`：**1336/1336**。
- `moon check --no-render`：**0 error**，只有既有 warning。
- 对拍 FFmpeg 9.0.3（docker `ffmpeg-903-ref:n9.0.3`）：
  - Targa：解码 54 个、编码 30 个文件一致；QOI 10 个文件一致。
  - HDR：解码 22 个文件 MD5 一致，编码 11 个文件逐字节一致。
  - JPEG-LS：解码 97 个文件 MD5 一致（FFmpeg 编码器写的 23 个，手写的 74 个），12 个坏文件两边都拒绝。
- 参考数据与生成脚本：`scratch/targa_ref/`、`scratch/hdr_ref/`、`scratch/jls_ref/`。每个目录里有 `gen.sh`（docker 里跑）、`mk.py`（本机手写文件）、`gen_test.py`（生成 `*_wbtest.mbt`，把文件 base64 内嵌）、`docs.py`（写文档）。

## 3. 怎么重跑

```
export PATH="$HOME/.moon/bin:$PATH"
moon test libavformat/jpegls_realdata_wbtest.mbt --target wasm-gc --no-render
```

重新取参考：

```
python scratch/jls_ref/mk.py scratch/jls_ref/hand
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint sh -v "D:\project\FFmpeg-n9.0.2\moonbit\scratch\jls_ref:/work" ffmpeg-903-ref:n9.0.3 -c "sh /work/gen.sh > /work/out.txt 2>&1"
python scratch/jls_ref/gen_test.py
```

Targa 与 HDR 同理，把目录名换掉。

## 4. 已知差异与没做的

- **Targa 没有魔数**，不能从 `MediaFile::open` 打开，只能直接调 `av_targa_decode`。FFmpeg 同样。
- **JPEG-LS 扫描中途出错**：FFmpeg 只记日志并输出解了一半的帧，本实现返回错误（与现有 MJPEG 移植的做法相同）。FFmpeg 要加 `-err_detect explode` 才拒绝坏文件。
- **JPEG-LS 没做**：调色板（LSE 的 2、3 号）、样本交错（ILV=2）、超大图，都返回 PATCHWELCOME。
- **JPEG-LS 的 `mrfx` 色彩变换**只在手写文件上验证过（FFmpeg 自己的编码器不写这个段）。
- **16 位灰度用 ILV=1** 的文件两边都拒绝，FFmpeg 那条按字节访问的怪路径没有移植。
- **JPEG-LS 没写编码器**。

## 5. 踩过的坑（省得再踩）

详细的在 `PORTING_HISTORY.md` 各节的「踩坑」里，最容易再踩的几条：

- 对拍的检查函数不要遇到第一只失败文件就停，要数失败个数、最后断言为 0，否则后面的文件根本没被检查（JPEG-LS 的四个真 bug 因此被掩盖了很久）。
- `testsrc2` 把奇数尺寸取整，奇数帧用 `nullsrc` 加 `geq`；`geq` 里取余写 `mod(a,b)`，`%` 会被 lavfi 拒绝。
- 含转义的源码改动一律用编辑工具或脚本文件，命令行会少吃一层反斜杠。
- 删除文件用 `zcode-trash`，不要写 `rm`（会被钩子拦截）。
- 接入脚本重复跑会重复登记（`FormatId` 构造重名），重跑前先看文件里有没有。

## 6. 下一片候选

按常用程度：JPEG 2000 解码、DDS、DPX、OpenEXR、SGI、Sun Rasterfile、PCX。都在 docker 参考环境里有 FFmpeg 的原生解码器，可以对标。WebP 不能选：FFmpeg 9.0.3 只剩 libwebp 封装。

## 7. 相关文档

- `doc/PORTING_HISTORY.md` §752、§753、§754
- `doc/handoff/AGENT_HANDOFF_2026-12-05_VIDEO_CONTAINERS.md`（上一份，末尾有这三片的补记）
