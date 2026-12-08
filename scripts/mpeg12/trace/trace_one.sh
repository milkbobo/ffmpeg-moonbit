#!/bin/sh
# Decode one stream with the traced FFmpeg 9.0.3 (image ffmpeg-903-ref:m12trace,
# built by rebuild_trace.sh) and keep the macroblock trace.
# Run with the work directory mounted at /work:  sh trace_one.sh m2_420p
F=/opt/ff903/bin/ffmpeg
name=${1:-m2_420p}
M12TRACE=1 /opt/src/ffmpeg -hide_banner -loglevel error -threads 1 \
  -i /work/out/$name.m2v -f framemd5 -y /work/out/$name.ctrace.md5 \
  2> /work/out/$name.ctrace.txt
cmp /work/out/$name.ctrace.md5 /work/out/$name.framemd5 && echo "$name: same frames"
