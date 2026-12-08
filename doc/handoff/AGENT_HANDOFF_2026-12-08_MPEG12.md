# 交接：MPEG-1/2 视频解码器（2026-12-08）

## 本轮交付（未提交）

- `libavcodec/mpeg12/`（`mpeg12_dec.mbt`、`mpeg12_dec_head.mbt`、
  `mpeg12_dec_mb.mbt`、`mpeg12_dec_mc.mbt`、`mpeg12_dec_tables.mbt`）：移植
  `D:\project\FFmpeg`（n9.0.3）的 `mpeg12dec.c`、`mpeg12.c` 和
  `mpegvideo_motion.c` / `mpegvideo_dec.c` 的 MPEG-1/2 路径。公开接口是
  `@mpeg12.Mpeg12Decoder`（`new` / `decode` / `flush` / `reset` /
  `error_count`）和 `Mpeg12Frame`。做成子包是因为 `libavcodec` 根包的测试
  命令已经顶到 Windows 命令行长度上限，不能再往根包加文件。
- `libavformat/playback.mbt`：`VideoDec::Mpeg12`，`mpeg1video` / `mpeg2video`
  经 `VideoDecoder::open` 打开；`finish_video` 负责 flush 出最后一帧。
- `libavformat/mpegps_demux.mbt`：PS 里的 MPEG-1/2 视频轨重组裸流后按图片
  切包（`mpegps_m12_units`），沿用 H.264/HEVC 的打时间戳逻辑。TS 不用改，
  PES 本来就按图片分包。
- 测试：`libavcodec/mpeg12_vectors/`（14 条裸流）和
  `libavformat/mpeg12_playback_vectors_wbtest.mbt`（5 条 PS/TS 容器向量）。
- 生成脚本与说明：`scripts/mpeg12/README.md`，
  `scripts/emit_mpeg12_vectors.py`、`scripts/emit_mpeg12_playback_vectors.py`。

## 覆盖范围

- 8 位 4:2:0 / 4:2:2 / 4:4:4；帧图像和场图像；I/P/B；frame / field / 16x8 /
  dual-prime 运动方式；`repeat_first_field`、`low_delay`、非线性量化、
  alternate scan、intra VLC、10 位 DC 精度、量化矩阵扩展。
- 帧数据和 `pict_type` / `interlaced_frame` / `top_field_first` / `repeat_pict`
  与 FFmpeg 9.0.3 逐帧一致。

## 没做的

- 错误隐藏（`error_resilience.c`）：坏 slice 被丢弃，画面保留出错前已解出的
  部分。`error_count()` 报告丢弃的 slice 数。
- A.53 / SCTE-20 / DVD 字幕、AFD、立体 3D side data。
- slice 线程、硬件加速、`lowres`、`VCR2` / `BW10` / `SLIF` 标签。
- 4:4:4 没有样本（编码器只出到 4:2:2），只有表级验证。
- 容器入口只接了 MPEG-PS/VOB 和 MPEG-TS。裸 `.m2v` / `.m1v` 没有解封装器，
  AVI / MXF / LXF / GXF 里的 MPEG 视频轨没有接到解码器（这些容器的包不是
  按图片切的，需要走解析器）。
- `Mpeg12Decoder::reset` 已实现但播放链路没有调用点（调用方 seek 时是重新
  打开 `MediaFile` 和解码器）。

## 复现与验证

```
moon test libavcodec/mpeg12_vectors
moon test libavformat/mpeg12_playback_vectors_wbtest.mbt --target wasm-gc --no-render
moon test libavformat --target wasm-gc --no-render
```

`libavformat` 和 `libavcodec` 的测试在默认 `wasm` 后端下编译不过
（`local count too large`，既有问题），要用 `wasm-gc`；`libavcodec` 根包
自身的测试在本机启动不了（命令行超出 Windows 长度上限，
`scripts/_run_libavcodec_tests.sh` 分批也无效，因为每个批次都要列出整包的
文件），子包用 `scripts/_run_pkg_tests.sh <包清单> <日志>` 逐个跑。所以新
代码尽量放子包，不要再往 `libavcodec` 根包加文件。

对拍时踩过的坑（都已修）：

- 帧间块第一个比特是 0 时 C 不消耗它，交流 VLC 从这一位开始读。
- EOB 是紧跟着的两位 `10`，不是单独的码字。
- MPEG-1 帧内块没有失配控制；MPEG-1 转义系数先取绝对值再量化。
- 场图像的行距要用场行距（帧行距 × 2），`bottom_field` / `field_select` 的
  单行偏移用帧行距。
- 第二场也要占位参考帧：缺前向给灰 128，缺后向给 0，数组要新分配。
- B 图像只有后向预测时，运动补偿不能走"前后平均"的写法。
- PS 切包：第一个单元从序列头/GOP 头开始，不能漏掉开头的序列头。

## 下一步建议

1. 裸 `.m2v` 探测 + 解封装（`mpegvideo` raw demuxer），接到 `MediaFile::open`。
2. 需要的话给 AVI / MXF 的 MPEG 视频轨接解析器。
3. 错误隐藏（比较大，按需）。
