# MPEG-1/2 向量的生成与对拍脚本

这些脚本产生 `libavcodec/mpeg12_vectors/` 和
`libavformat/mpeg12_playback_vectors_wbtest.mbt` 所用的测试流，以及 FFmpeg
9.0.3 的参考帧哈希。参考解码器在 docker 镜像 `ffmpeg-903-ref:n9.0.3` 里
（入口是 ffmpeg，要加 `--entrypoint sh`）。

## 目录约定

脚本都在一个"工作目录"里运行，容器把它挂载为 `/work`，产物写进
`out/`。本机的惯例是把这个目录的脚本拷到 `scratch/mpeg12/`：

```
cp scripts/mpeg12/*.sh scripts/mpeg12/patch_es.py scratch/mpeg12/
cp scripts/mpeg12/trace/* scratch/mpeg12/
```

运行方式（Git Bash 下要 `MSYS_NO_PATHCONV=1`，容器内路径用 `/work/...`）：

```
MSYS_NO_PATHCONV=1 docker run --rm --memory 1500m --entrypoint sh \
  -v "D:/project/FFmpeg-n9.0.2/moonbit/scratch/mpeg12:/work" \
  ffmpeg-903-ref:n9.0.3 /work/<脚本名>
```

## 再生成步骤

1. `gen_es.sh`：lavfi 编码的 8 条裸流 + 3 条 FATE 样本的截取，每条带
   `framemd5` 和 `frames.csv`（`pict_type` / `interlaced_frame` /
   `top_field_first` / `repeat_pict`）。FATE 样本放在 `samples/` 下：
   `field/mpeg2_field_encoding.ts`、`hhi422/hhi_burst_422_short.bits`、
   `matrixbench/matrixbench_mpeg2.lq1.mpg`，来自
   `https://fate-suite.ffmpeg.org/mpeg2/`。
2. `patch_es.py`：编码器产生不了的码流标志，用位级补丁加上。
   ```
   python -I patch_es.py out/m2_static.m2v lowdelay out/m2_lowdelay.m2v
   python -I patch_es.py out/m2_static.m2v repeat   out/m2_repeat.m2v
   python -I patch_es.py out/m2_420p.m2v  qmatrix  out/m2_qmatrix.m2v
   ```
   然后在容器里跑 `gen_es2.sh` 给补丁流和更短的 `fate_422_short` 出参考哈希。
3. `gen_ps.sh`、`gen_ts.sh`：带 MP2 音频的 Program Stream / Transport Stream
   样本（`.mpg` / `.ts`）和它们的 `framemd5`。
4. 生成 MoonBit 测试：
   ```
   python -I scripts/emit_mpeg12_vectors.py             # libavcodec/mpeg12_vectors/
   python -I scripts/emit_mpeg12_playback_vectors.py    # libavformat 的容器向量
   ```
   两个脚本读取 `scratch/mpeg12/out/`，路径常量在文件头，换机器时改那里。
5. 跑测试：
   ```
   moon test libavcodec/mpeg12_vectors
   moon test libavformat/mpeg12_playback_vectors_wbtest.mbt --target wasm-gc --no-render
   ```

## 参考解码器的两条注意

- x86 的 SIMD 路径和纯 C 路径只在系数越界时不同。`-cpuflags 0` 让参考解码
  器走纯 C；对 14 条裸流两者结果一致，所以向量不区分。
- `ffmpeg-903-ref:n9.0.3` 容器里没有 python3，补丁要在主机上打。

## 对拍用的宏块轨迹（`trace/`）

解码器与 C 结果不一致、帧哈希又看不出原因时，用带轨迹的参考解码器定位
到具体宏块。`ctrace.py` 给 `libavcodec/mpeg12dec.c` 加一段只在环境变量
`M12TRACE` 置位时打印的 stderr 宏块级轨迹（宏块头的各字段和解出的系数，
位置是当前 slice 缓冲区内的比特计数）。
`ctrace.py` 会原地改写传入的文件，所以先在主机上对 `mpeg12dec.c` 的一份拷贝
打补丁，命名 `mpeg12dec.patched.c` 放进工作目录，再用 `rebuild_trace.sh`
在容器里替换源码并 `make`。解码时加 `-threads 1`，输出文件要 `-y`，否则
ffmpeg 询问是否覆盖，轨迹会是空的。

```sh
# 容器内，工作目录挂载为 /work
sh rebuild_trace.sh m2_qmatrix      # 重建并解码，输出 out/<name>.ctrace.txt
sh trace_one.sh m2_qmatrix          # 已重建过的容器里直接解码
```
