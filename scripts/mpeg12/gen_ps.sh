#!/bin/sh
# Program Stream samples with MPEG-1/2 video and reference frame hashes.
# Run inside the ffmpeg-903-ref image with this directory at /work.
set -e
F=/opt/ff903/bin/ffmpeg
cd /work
mkdir -p out
$F -hide_banner -loglevel error -y -f lavfi -i sine=frequency=440:sample_rate=48000:duration=3 -c:a mp2 -b:a 128k -f mp2 out/tone.mp2
ps() {
  name=$1
  src=$2
  echo "== $name"
  $F -hide_banner -loglevel error -y -i out/$src.m2v -i out/tone.mp2 -map 0:v:0 -c:v copy -map 1:a:0 -c:a copy -f mpeg out/$name.mpg
  $F -hide_banner -loglevel error -y -i out/$name.mpg -map 0:v:0 -f framemd5 out/$name.framemd5
  wc -c out/$name.mpg
  wc -l out/$name.framemd5
}
ps ps_field m2_420ib
ps ps_m1 m1_420p
ps ps_repeat m2_repeat
echo DONE
