#!/bin/sh
# Generate MPEG-1/2 elementary streams with FFmpeg 9.0.3 and their reference
# frame hashes. Run inside the ffmpeg-903-ref image with the work directory
# mounted at /work (see README.md).
set -e
F=/opt/ff903/bin/ffmpeg
P=/opt/ff903/bin/ffprobe
cd /work
mkdir -p out
gen() {
  name=$1
  shift
  echo "== $name"
  $F -hide_banner -loglevel error -y "$@" -f ${FMT:-mpeg2video} out/$name.m2v
  $F -hide_banner -loglevel error -y -i out/$name.m2v -f framemd5 out/$name.framemd5
  $P -v error -select_streams v:0 -show_frames \
    -show_entries frame=pict_type,interlaced_frame,top_field_first,repeat_pict,width,height,pix_fmt \
    -of csv=p=0 out/$name.m2v > out/$name.frames.csv
  $P -v error -select_streams v:0 -show_packets -show_entries packet=pts,dts,duration,size,flags -of csv=p=0 out/$name.m2v > out/$name.packets.csv
  wc -c out/$name.m2v
  wc -l out/$name.framemd5 out/$name.frames.csv
}

# progressive 4:2:0, odd size, B frames
gen m2_420p -f lavfi -i "testsrc2=size=101x73:rate=25" -frames:v 16 \
  -pix_fmt yuv420p -c:v mpeg2video -g 12 -bf 2 -qscale 5
# interlaced frame pictures (field motion, interlaced DCT)
gen m2_420i -f lavfi -i "testsrc2=size=176x144:rate=25" -frames:v 16 \
  -vf "setfield=tff,format=yuv420p" -c:v mpeg2video -g 12 -bf 2 -qscale 5 \
  -flags +ilme+ildct
# bottom field first variant
gen m2_420ib -f lavfi -i "testsrc2=size=160x120:rate=25" -frames:v 12 \
  -vf "setfield=bff,format=yuv420p" -c:v mpeg2video -g 12 -bf 0 -qscale 4 \
  -flags +ilme+ildct
# MPEG-1
FMT=mpeg1video gen m1_420p -f lavfi -i "testsrc2=size=101x73:rate=25" -frames:v 16 \
  -pix_fmt yuv420p -c:v mpeg1video -g 12 -bf 2 -qscale 5
# static picture: skipped macroblocks and long P/B runs
gen m2_static -f lavfi -i "smptebars=size=128x96:rate=25" -frames:v 16 \
  -pix_fmt yuv420p -c:v mpeg2video -g 12 -bf 2 -qscale 4
# non-linear quantiser, alternate scan, intra VLC, 10-bit DC precision
gen m2_opts -f lavfi -i "testsrc2=size=101x73:rate=25" -frames:v 12 \
  -pix_fmt yuv420p -c:v mpeg2video -g 10 -bf 2 -qscale 7 -qmax 28 \
  -intra_vlc 1 -non_linear_quant 1 -intra_dc_precision 2 -alternate_scan 1
# 4:2:2
gen m2_422 -f lavfi -i "testsrc2=size=101x73:rate=25" -frames:v 12 \
  -pix_fmt yuv422p -c:v mpeg2video -g 10 -bf 2 -qscale 5
# large fast motion
gen m2_motion -f lavfi -i "testsrc2=size=208x160:rate=25" -frames:v 16 \
  -pix_fmt yuv420p -c:v mpeg2video -g 16 -bf 2 -qscale 4

# FATE samples, cut to a few pictures (stream copy keeps the pictures intact)
fate() {
  name=$1
  src=$2
  n=$3
  echo "== $name"
  $F -hide_banner -loglevel error -y -i "$src" -map 0:v:0 -frames:v $n -c copy -f mpeg2video out/$name.m2v
  $F -hide_banner -loglevel error -y -i out/$name.m2v -f framemd5 out/$name.framemd5
  $P -v error -select_streams v:0 -show_frames \
    -show_entries frame=pict_type,interlaced_frame,top_field_first,repeat_pict,width,height,pix_fmt \
    -of csv=p=0 out/$name.m2v > out/$name.frames.csv
  wc -c out/$name.m2v
  wc -l out/$name.framemd5 out/$name.frames.csv
}
fate fate_field samples/field/mpeg2_field_encoding.ts 8
fate fate_422 samples/hhi422/hhi_burst_422_short.bits 6
fate fate_matrix samples/matrixbench/matrixbench_mpeg2.lq1.mpg 12
echo DONE
