#!/bin/sh
# Reference hashes for the patched streams and a shorter 4:2:2 FATE cut.
set -e
F=/opt/ff903/bin/ffmpeg
P=/opt/ff903/bin/ffprobe
cd /work
ref() {
  name=$1
  echo "== $name"
  $F -hide_banner -loglevel error -y -i out/$name.m2v -f framemd5 out/$name.framemd5
  $P -v error -select_streams v:0 -show_frames \
    -show_entries frame=pict_type,interlaced_frame,top_field_first,repeat_pict,width,height,pix_fmt \
    -of csv=p=0 out/$name.m2v > out/$name.frames.csv
  wc -c out/$name.m2v
  wc -l out/$name.framemd5 out/$name.frames.csv
}
$F -hide_banner -loglevel error -y -i samples/hhi422/hhi_burst_422_short.bits -map 0:v:0 -frames:v 2 -c copy -f mpeg2video out/fate_422_short.m2v
ref fate_422_short
ref m2_lowdelay
ref m2_repeat
ref m2_qmatrix
echo DONE
