#!/bin/sh
# Transport Stream samples with MPEG-1/2 video and reference frame hashes.
# Run inside the ffmpeg-903-ref image with this directory at /work.
set -e
F=/opt/ff903/bin/ffmpeg
cd /work
mkdir -p out
SINE="-f lavfi -i sine=frequency=440:sample_rate=48000:duration=3"
B="-map 0:v:0 -map 1:a:0 -c:a mp2 -b:a 128k -pix_fmt yuv420p -shortest -t 1.4 -f mpegts"
$F -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=160x120:rate=25 $SINE -c:v mpeg2video -g 12 -bf 2 $B out/ts_m2.ts
$F -hide_banner -loglevel error -y -f lavfi -i testsrc=size=160x120:rate=25 $SINE -c:v mpeg1video -g 12 $B out/ts_m1.ts
$F -hide_banner -loglevel error -y -f lavfi -i testsrc2=size=160x120:rate=25 $SINE -c:v mpeg2video -g 12 -bf 1 -flags +ilme+ildct $B out/ts_field.ts
for n in ts_m2 ts_m1 ts_field; do
  $F -hide_banner -loglevel error -y -i out/$n.ts -map 0:v:0 -f framemd5 out/$n.framemd5
  /opt/ff903/bin/ffprobe -v error -select_streams v:0 -show_frames \
    -show_entries frame=pict_type,interlaced_frame,top_field_first,repeat_pict,width,height,pix_fmt \
    -of csv=p=0 out/$n.ts > out/$n.frames.csv
  wc -c out/$n.ts
  wc -l out/$n.framemd5
done
echo DONE
