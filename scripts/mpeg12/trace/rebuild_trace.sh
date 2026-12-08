#!/bin/sh
# Rebuild the traced FFmpeg 9.0.3 in a fresh container from the patched
# source produced on the host (mpeg12dec.orig.c + ctrace.py) and decode a
# stream with it. The work directory is mounted at /work:
#   docker run --rm --entrypoint sh -v <dir>:/work ffmpeg-903-ref:n9.0.3 \
#     /work/rebuild_trace.sh m2_qmatrix
set -e
cd /opt/src
cp /work/mpeg12dec.patched.c libavcodec/mpeg12dec.c
make -j8 ffmpeg > /work/out/trace_build.log 2>&1
name=${1:-m2_420p}
M12TRACE=1 /opt/src/ffmpeg -hide_banner -loglevel error -threads 1 \
  -i /work/out/$name.m2v -f framemd5 -y /work/out/$name.ctrace.md5 \
  2> /work/out/$name.ctrace.txt
cmp /work/out/$name.ctrace.md5 /work/out/$name.framemd5 && echo "$name: same frames"
