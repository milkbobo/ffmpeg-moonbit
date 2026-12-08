"""Emit the MPEG-1/2 real-stream vectors.

Reads the elementary streams and the FFmpeg 9.0.3 reference files that
scripts/mpeg12/gen_es.sh, patch_es.py and gen_es2.sh produce (see
scripts/mpeg12/README.md), and writes one MoonBit source file per stream
into libavcodec/mpeg12_vectors/.

    python -I scripts/emit_mpeg12_vectors.py
"""
import base64

ROOT = 'D:/project/FFmpeg-n9.0.2/moonbit/'
OUT = ROOT + 'scratch/mpeg12/out/'
DST = ROOT + 'libavcodec/mpeg12_vectors/'

STREAMS = [
    ('m2_420p', 'MPEG-2 4:2:0 progressive, B pictures, 100x72 (lavfi testsrc2, mpeg2video -bf 2 -qscale 5)'),
    ('m2_420i', 'MPEG-2 4:2:0 interlaced frame pictures, top field first (mpeg2video -flags +ilme+ildct, setfield=tff)'),
    ('m2_420ib', 'MPEG-2 4:2:0 interlaced frame pictures, bottom field first, P only (setfield=bff, -bf 0)'),
    ('m1_420p', 'MPEG-1 4:2:0, B pictures (mpeg1video -bf 2 -qscale 5)'),
    ('m2_static', 'MPEG-2 4:2:0 static picture: skipped macroblocks (lavfi smptebars)'),
    ('m2_opts', 'MPEG-2 non-linear quantiser, alternate scan, intra VLC, 10-bit DC precision'),
    ('m2_422', 'MPEG-2 4:2:2 progressive, B pictures (lavfi testsrc2, -pix_fmt yuv422p)'),
    ('m2_motion', 'MPEG-2 4:2:0 progressive, 208x160, B pictures (lavfi testsrc2)'),
    ('m2_lowdelay', 'm2_static with the sequence low_delay flag set by a bitstream patch'),
    ('m2_repeat', 'm2_static with repeat_first_field set in every picture by a bitstream patch'),
    ('m2_qmatrix', 'm2_420p with a quant matrix extension (custom intra and non-intra matrices, intra DC forced to 8) inserted by a bitstream patch'),
    ('fate_field', 'FFmpeg FATE mpeg2/mpeg2_field_encoding.ts, first 8 frames: 4:2:0 field pictures (top and bottom), non-linear quantiser, intra VLC, alternate scan'),
    ('fate_matrix', 'FFmpeg FATE mpeg2/matrixbench_mpeg2.lq1.mpg, first 12 frames: 4:2:0 progressive 716x236, B pictures'),
    ('fate_422_short', 'FFmpeg FATE mpeg2/hhi_burst_422_short.bits, first 2 frames: 4:2:2 interlaced frame pictures 720x608, alternate scan, 10-bit DC precision'),
]


def b64_lines(data):
    s = base64.b64encode(data).decode()
    lines = [s[i:i + 76] for i in range(0, len(s), 76)]
    return (' +\n  ').join('b"%s"' % line for line in lines)


def reference(name):
    ptype = {'I': 1, 'P': 2, 'B': 3}
    md5, pt, il, tf, rp = [], [], [], [], []
    for line in open(OUT + name + '.framemd5'):
        if line.strip() and not line.startswith('#'):
            md5.append(line.strip().rstrip(',').split(',')[-1].strip())
    for line in open(OUT + name + '.frames.csv'):
        f = line.strip().split(',')
        pt.append(ptype[f[3]])
        il.append(int(f[4]))
        tf.append(int(f[5]))
        rp.append(int(f[6]))
    assert len(md5) == len(pt), name
    return md5, pt, il, tf, rp


def ints(vals):
    return ', '.join(str(v) for v in vals)


for name, desc in STREAMS:
    es = open(OUT + name + '.m2v', 'rb').read()
    md5, pt, il, tf, rp = reference(name)
    src = f'''///|
/// {desc}.
///
/// Reference: FFmpeg 9.0.3 decoding the stream as raw MPEG video: frame
/// MD5 and per-frame flags. Regenerate with scripts/emit_mpeg12_vectors.py.
let {name}_es : Bytes =
  {b64_lines(es)}

///|
let {name}_md5 : Array[String] = [
  {', '.join('"%s"' % m for m in md5)},
]

///|
let {name}_ptype : Array[Int] = [{ints(pt)}]

///|
let {name}_ilace : Array[Int] = [{ints(il)}]

///|
let {name}_tff : Array[Int] = [{ints(tf)}]

///|
let {name}_rep : Array[Int] = [{ints(rp)}]

///|
test "{name}: frames and flags match FFmpeg 9.0.3" {{
  m12v_check({{
    name: "{name}",
    es: m12v_b64({name}_es),
    md5: {name}_md5,
    ptype: {name}_ptype,
    ilace: {name}_ilace,
    tff: {name}_tff,
    rep: {name}_rep,
  }})
}}
'''
    open(DST + name + '_test.mbt', 'w', encoding='utf-8', newline='\n').write(src)
    print(name, len(es), len(md5))
