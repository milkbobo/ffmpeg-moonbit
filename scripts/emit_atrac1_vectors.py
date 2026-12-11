#!/usr/bin/env python
# Generate the ATRAC1 real-data tests: the decoder behind the AEA reader
# (restricted/format_decode/atrac1_realdata_test.mbt) and the playback
# facade (libavformat/atrac1_realdata_test.mbt), against the FFmpeg 9.0.3
# reference build (docker `ffmpeg-903-ref:n9.0.3`, x86-64).
#
# Samples (fate-suite.ffmpeg.org, downloaded when missing):
#   atrac1/test_tones_small.aea        44.1 kHz stereo, 231 sound units
#   atrac1/chirp_tone_10-16000.aea     44.1 kHz stereo, 952 sound units
# The reference is the build's `ffmpeg -i sample.aea -f s16le` output. The
# decoder cannot be compared by MD5: the C runs the inverse MDCT and the QMF
# in float32 and its AVX2 tx kernels round in another order than this port,
# so up to 1 LSB of every s16 value is noise (144 of 236544 values on the
# whole test tones sample and 866 of 974848 on the whole chirp, each by
# exactly 1). The tests check every `stride`-th interleaved value within
# 1 LSB and the per frame sum of |x| within 512 * channels (1 LSB per
# value of a frame).
#
# The decoder test takes the whole test tones sample and 200 sound units at
# the top of the chirp (units 706..905); the facade test takes the onset of
# the test tones (units 58..97) and 40 units near the chirp's band edge
# (860..899). The sweep's last 46 units lie above the high band's 11 kHz
# edge and decode to silence, so they are left out. A cut always starts
# from a fresh decoder, and its reference is decoded from the same cut.
#
# Usage (from the repo root; needs docker):
#   python -I scripts/emit_atrac1_vectors.py
import base64
import os
import struct
import subprocess

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
DL = os.path.join(ROOT, ".scratch", "atrac_dl")
BASE = "https://fate-suite.ffmpeg.org/atrac1"
IMAGE = "ffmpeg-903-ref:n9.0.3"
FRAME = 512      # samples per channel in a sound unit
SU = 212         # bytes per channel in a sound unit
HEADER = 2048

# (sample, MoonBit name, first unit, unit count, value stride)
DECODER_SAMPLES = [
    ("test_tones_small", "test_tones", 0, None, 13),
    ("chirp_tone_10-16000", "chirp", 706, 200, 17),
]
FACADE_SAMPLES = [
    ("test_tones_small", "test_tones", 58, 40, 7),
    ("chirp_tone_10-16000", "chirp", 860, 40, 11),
]


def ensure(name):
    path = os.path.join(DL, name + ".aea")
    if not os.path.exists(path):
        import urllib.request

        os.makedirs(DL, exist_ok=True)
        urllib.request.urlretrieve("%s/%s.aea" % (BASE, name), path)
    return path


def ref_s16le(aea):
    """The reference build's s16le decode; the file goes in as base64 on
    stdin (bind-mounted files have a stale sync cache here)."""
    env = dict(os.environ)
    env["MSYS_NO_PATHCONV"] = "1"
    env["MSYS2_ARG_CONV_EXCL"] = "*"
    r = subprocess.run(
        [
            "docker", "run", "--rm", "-i", "--entrypoint", "bash", IMAGE, "-c",
            "base64 -d > /tmp/in.aea && ffmpeg -hide_banner -loglevel error -y"
            " -i /tmp/in.aea -f s16le -acodec pcm_s16le pipe:1",
        ],
        input=base64.b64encode(aea),
        capture_output=True,
        env=env,
    )
    if r.returncode != 0:
        raise SystemExit(
            "reference ffmpeg failed on %d bytes: %s"
            % (len(aea), r.stderr.decode("utf-8", "replace"))
        )
    return r.stdout


def cut(aea, first, count):
    """The AEA header followed by `count` sound units from unit `first`."""
    block = SU * aea[264]
    body = aea[HEADER + first * block:]
    if count is not None:
        body = body[:count * block]
    return aea[:HEADER] + body


def reference(aea):
    raw = ref_s16le(aea)
    vals = list(struct.unpack("<%dh" % (len(raw) // 2), raw))
    channels = aea[264]
    per_frame = FRAME * channels
    assert len(vals) % per_frame == 0, "reference is not whole frames"
    frames = len(vals) // per_frame
    sums = [sum(abs(v) for v in vals[f * per_frame:(f + 1) * per_frame])
            for f in range(frames)]
    return channels, frames, vals, sums


def b64_lines(data, indent="  "):
    text = base64.b64encode(data).decode("ascii")
    return [indent + 'b"' + text[i:i + 120] + '"' for i in range(0, len(text), 120)]


def emit_bytes(out, name, data, comment, cat):
    out.append("///|")
    for line in comment:
        out.append("/// " + line if line else "///")
    out.append("let %s : Bytes = %s([" % (name, cat))
    lines = b64_lines(data)
    for i, line in enumerate(lines):
        out.append(line + (" +" if i < len(lines) - 1 else ""))
    out.append("])")
    out.append("")


HEAD = [
    "///|",
    "/// {title}",
    "/// (docker `ffmpeg-903-ref:n9.0.3`, x86-64).",
    "///",
    "/// The reference is the build's `ffmpeg -i sample.aea -f s16le` output.",
    "/// The decoder cannot be compared by MD5: the C runs the inverse MDCT",
    "/// and the QMF in float32 and its AVX2 tx kernels round in another order",
    "/// than this port, so up to 1 LSB of every s16 value is noise (144 of",
    "/// 236544 values on the whole test tones sample and 866 of 974848 on",
    "/// the whole chirp, each by exactly 1).",
    "/// Every check therefore takes every `stride`-th interleaved value",
    "/// within 1 LSB and the per frame sum of |x| within 512 * channels (1",
    "/// LSB per value of a frame). A cut sample starts from a fresh decoder",
    "/// and its reference is decoded from the same cut.",
    "/// Generated by `scripts/emit_atrac1_vectors.py`; nothing is",
    "/// hand-transcribed.",
]

HELPERS = [
    "///|",
    "fn atrac1_cat(parts : Array[Bytes]) -> Bytes {",
    "  let out : Array[Byte] = []",
    "  for part in parts {",
    "    for b in part {",
    "      out.push(b)",
    "    }",
    "  }",
    "  Bytes::from_array(out)",
    "}",
    "",
    "///|",
    "let atrac1_frame : Int32 = 512",
    "",
    "///|",
    "/// Little-endian int16 values of a base64 blob.",
    "fn atrac1_s16_values(b64 : Bytes) -> FixedArray[Int32] {",
    "  let raw = atrac1_load(b64)",
    "  FixedArray::makei(raw.length() / 2, i => {",
    "    let v = raw[i * 2].to_int() | (raw[i * 2 + 1].to_int() << 8)",
    "    if v >= 32768 {",
    "      v - 65536",
    "    } else {",
    "      v",
    "    }",
    "  })",
    "}",
    "",
    "///|",
    "/// Little-endian int64 values of a base64 blob.",
    "fn atrac1_i64_values(b64 : Bytes) -> FixedArray[Int64] {",
    "  let raw = atrac1_load(b64)",
    "  FixedArray::makei(raw.length() / 8, i => {",
    "    let mut v = 0L",
    "    for k in 0..<8 {",
    "      v = v |",
    "        (raw[i * 8 + k].to_int().reinterpret_as_uint().to_int64() << (k * 8))",
    "    }",
    "    v",
    "  })",
    "}",
    "",
    "///|",
    "/// Compare interleaved s16 frames with the reference: every `stride`-th",
    "/// value within 1 LSB and the per frame sum of |x| within",
    "/// 512 * channels.",
    "fn atrac1_compare(",
    "  pcm : Array[Int32],",
    "  channels : Int32,",
    "  ref_frames : Int32,",
    "  stride : Int32,",
    "  samples : FixedArray[Int32],",
    "  sums : FixedArray[Int64],",
    "  label : String,",
    ") -> Unit raise {",
    "  let total = ref_frames * atrac1_frame * channels",
    "  assert_eq(pcm.length(), total, msg=\"\\{label}: decoded length\")",
    "  let mut k = 0",
    "  let mut idx = 0",
    "  while idx < total {",
    "    let d = pcm[idx] - samples[k]",
    "    assert_true(d <= 1 && d >= -1, msg=\"\\{label}: s16 value \\{idx}\")",
    "    k += 1",
    "    idx += stride",
    "  }",
    "  assert_eq(k, samples.length(), msg=\"\\{label}: sample count\")",
    "  assert_eq(sums.length(), ref_frames, msg=\"\\{label}: sum count\")",
    "  let limit = (atrac1_frame * channels).to_int64()",
    "  for f in 0..<ref_frames {",
    "    let mut sum = 0L",
    "    for i in (f * atrac1_frame * channels)..<((f + 1) * atrac1_frame * channels) {",
    "      sum += pcm[i].to_int64().abs()",
    "    }",
    "    let d = sum - sums[f]",
    "    assert_true(d <= limit && d >= -limit, msg=\"\\{label}: frame \\{f} sum\")",
    "  }",
    "}",
]

CHECK_DECODER = [
    "///|",
    "/// Decode `data` through the AEA reader and the decoder and compare",
    "/// its interleaved s16 output with the reference.",
    "fn atrac1_check(",
    "  data : Bytes,",
    "  channels : Int32,",
    "  ref_frames : Int32,",
    "  stride : Int32,",
    "  samples : FixedArray[Int32],",
    "  sums : FixedArray[Int64],",
    "  label : String,",
    ") -> Unit raise {",
    "  let track = @format_decode.av_aea_open(data).unwrap()",
    "  assert_eq(track.channels, channels, msg=\"\\{label}: channels\")",
    "  assert_eq(track.frames.length(), ref_frames, msg=\"\\{label}: frame count\")",
    "  let dec = @audio_decode.Atrac1Decoder::new(channels).unwrap()",
    "  let zero : Int32 = 0",
    "  let pcm = Array::make(ref_frames * atrac1_frame * channels, zero)",
    "  let mut off = 0",
    "  for i in 0..<ref_frames {",
    "    let rows = match dec.decode_frame(track.packet_data(data, i)) {",
    "      Ok(r) => r",
    "      Err(e) => abort(\"\\{label}: sound unit \\{i}: \\{e}\")",
    "    }",
    "    for k in 0..<atrac1_frame {",
    "      for ch in 0..<channels {",
    "        pcm[off] = atrac1_to_s16(rows[ch][k])",
    "        off += 1",
    "      }",
    "    }",
    "  }",
    "  atrac1_compare(pcm, channels, ref_frames, stride, samples, sums, label)",
    "}",
]

TO_S16 = [
    "///|",
    "/// `av_clip_int16(lrintf(x * 32768))`: the reference's float to s16",
    "/// conversion (round half to even).",
    "fn atrac1_to_s16(x : Double) -> Int32 {",
    "  let scaled = x * 32768.0",
    "  let f = scaled.floor()",
    "  let frac = scaled - f",
    "  let rounded = if frac > 0.5 {",
    "    (f + 1.0).to_int()",
    "  } else if frac < 0.5 {",
    "    f.to_int()",
    "  } else if f.to_int() % 2 == 0 {",
    "    f.to_int()",
    "  } else {",
    "    (f + 1.0).to_int()",
    "  }",
    "  if rounded < -32768 {",
    "    -32768",
    "  } else if rounded > 32767 {",
    "    32767",
    "  } else {",
    "    rounded",
    "  }",
    "}",
]

CHECK_FACADE = [
    "///|",
    "/// Decode `data` through the playback facade and compare its",
    "/// interleaved s16 output with the reference.",
    "fn atrac1_check(",
    "  data : Bytes,",
    "  ref_frames : Int32,",
    "  stride : Int32,",
    "  samples : FixedArray[Int32],",
    "  sums : FixedArray[Int64],",
    "  label : String,",
    ") -> Unit raise {",
    "  let audio = @libavformat.decode_audio_file(data)",
    "  assert_eq(audio.format_name(), \"aea\", msg=\"\\{label}: format\")",
    "  assert_eq(audio.codec_id(), \"atrac1\", msg=\"\\{label}: codec\")",
    "  assert_eq(audio.sample_rate(), 44100, msg=\"\\{label}: rate\")",
    "  assert_eq(audio.channels(), 2, msg=\"\\{label}: channels\")",
    "  assert_eq(audio.read_error(), \"\", msg=\"\\{label}: read error\")",
    "  let rows = audio.samples()",
    "  let n = rows[0].length()",
    "  assert_eq(n, ref_frames * atrac1_frame, msg=\"\\{label}: decoded length\")",
    "  let zero : Int32 = 0",
    "  let pcm = Array::make(n * rows.length(), zero)",
    "  for i = 0; i < n; i = i + 1 {",
    "    for ch, row in rows {",
    "      let q = (row[i] * 32768.0).round().to_int()",
    "      pcm[i * rows.length() + ch] = if q > 32767 {",
    "        32767",
    "      } else if q < -32768 {",
    "        -32768",
    "      } else {",
    "        q",
    "      }",
    "    }",
    "  }",
    "  atrac1_compare(pcm, 2, ref_frames, stride, samples, sums, label)",
    "  // the WAV writer's samples, behind its 44-byte header, against the",
    "  // reference as well",
    "  let wav = audio.to_wav_s16()",
    "  assert_eq(wav.length(), 44 + pcm.length() * 2, msg=\"\\{label}: wav size\")",
    "  let wav_pcm = Array::make(pcm.length(), zero)",
    "  for i in 0..<pcm.length() {",
    "    let u = wav[44 + i * 2].to_int() | (wav[45 + i * 2].to_int() << 8)",
    "    wav_pcm[i] = if u >= 32768 { u - 65536 } else { u }",
    "  }",
    "  atrac1_compare(wav_pcm, 2, ref_frames, stride, samples, sums, label + \" wav\")",
    "}",
]


def emit_case(out, sample, prefix, aea, channels, frames, vals, sums, stride, what, check):
    emit_bytes(out, prefix + "_aea", aea, [
        "FATE `atrac1/%s.aea`, %s." % (sample, what),
    ], "atrac1_cat")
    picked = vals[0:len(vals):stride]
    emit_bytes(out, prefix + "_samples", struct.pack("<%dh" % len(picked), *picked), [
        "Every %dth interleaved s16 value of the reference decode (%d of %d)."
        % (stride, len(picked), len(vals)),
    ], "atrac1_cat")
    emit_bytes(out, prefix + "_sums", b"".join(struct.pack("<q", v) for v in sums), [
        "Per frame sum of |x| over the reference decode (%d frames)." % frames,
    ], "atrac1_cat")
    out.append("///|")
    out.append("test \"atrac1: FATE %s, 44.1 kHz stereo (%s)\" {" % (sample, what))
    out.append("  atrac1_check(")
    out.append("    atrac1_load(%s_aea)," % prefix)
    if check == "decoder":
        out.append("    %d," % channels)
    out.append("    %d," % frames)
    out.append("    %d," % stride)
    out.append("    atrac1_s16_values(%s_samples)," % prefix)
    out.append("    atrac1_i64_values(%s_sums)," % prefix)
    out.append("    \"%s\"," % prefix)
    out.append("  )")
    out.append("}")
    out.append("")


def main():
    whole = {name: open(ensure(name), "rb").read() for name in
             ("test_tones_small", "chirp_tone_10-16000")}
    assert whole["test_tones_small"][264] == 2 and whole["chirp_tone_10-16000"][264] == 2

    def emit(path, title, loader, kind, check, cases):
        out = list(HEAD)
        out[1] = "/// " + title
        out.append("")
        out.append("///|")
        out.append("fn atrac1_load(b64 : Bytes) -> Bytes {")
        out.append("  " + loader)
        out.append("}")
        out.append("")
        out += HELPERS + [""] + check
        for name, prefix, first, count, stride in cases:
            aea = cut(whole[name], first, count)
            channels, frames, vals, sums = reference(aea)
            if first == 0:
                what = "the whole sample, %d sound units" % frames
            else:
                what = "sound units %d..%d" % (first, first + frames - 1)
            emit_case(out, name, prefix, aea, channels, frames, vals, sums,
                      stride, what, kind)
        open(os.path.join(ROOT, *path), "w", encoding="utf-8", newline="\n").write(
            "\n".join(out).rstrip("\n") + "\n")

    emit(("restricted", "format_decode", "atrac1_realdata_test.mbt"),
         "ATRAC1 behind the AEA reader, against the FFmpeg 9.0.3 reference build",
         "@shared.av_base64_decode(b64, 1 << 22).unwrap()",
         "decoder", CHECK_DECODER + [""] + TO_S16, DECODER_SAMPLES)
    emit(("libavformat", "atrac1_realdata_test.mbt"),
         "ATRAC1 through the unified playback API, against the FFmpeg 9.0.3 reference build",
         "@libavutil.av_base64_decode(b64, 16 << 20).unwrap()",
         "facade", CHECK_FACADE, FACADE_SAMPLES)


if __name__ == "__main__":
    main()
