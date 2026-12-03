"""Generate FFmpeg 9.0.3 verified WSD (.wsd) DSD test vectors."""
import math
import os
import struct
import subprocess

WORK = r"C:\Users\milkb\AppData\Local\Temp\wsd_rm_flac"
OUT_MBT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\wsd_vectors_test.mbt"


def pad_field(text: str, size: int) -> bytes:
    raw = text.encode("ascii")
    if len(raw) > size:
        raw = raw[:size]
    return raw + b" " * (size - len(raw))


def synth_dsd_tone(sample_bytes: int, channels: int, freq: float = 440.0) -> bytes:
    """First-order delta-sigma modulator producing MSB-first 1-bit DSD bytes."""
    dsd_rate = 2822400.0
    out = bytearray()
    err = [0.0] * channels
    bit_idx = 0
    for _ in range(sample_bytes):
        for ch in range(channels):
            byte_val = 0
            for b in range(8):
                t = (bit_idx + b) / dsd_rate
                f = freq if ch == 0 else freq * 1.5
                x = 0.5 * math.sin(2.0 * math.pi * f * t)
                acc = x + err[ch]
                if acc >= 0.0:
                    bit = 1
                    err[ch] = acc - 1.0
                else:
                    bit = 0
                    err[ch] = acc + 1.0
                byte_val = (byte_val << 1) | bit
            out.append(byte_val)
        bit_idx += 8
    return bytes(out)


def build_wsd(
    version: int,
    dsd_rate: int,
    channels: int,
    channel_assign: int,
    playback_bcd: int,
    tags: dict[str, str],
    payload: bytes,
) -> bytes:
    text_offset = 0x80
    data_offset = 0x800
    buf = bytearray(data_offset)
    buf[0:4] = b"1bit"
    buf[8] = version
    if version >= 0x10:
        struct.pack_into(">I", buf, 20, text_offset)
        struct.pack_into(">I", buf, 24, data_offset)
    struct.pack_into(">I", buf, 32, playback_bcd & 0x00FFFFFF)
    struct.pack_into(">I", buf, 36, dsd_rate)
    buf[44] = channels & 0x0F
    struct.pack_into(">I", buf, 48, channel_assign)
    # 10 fixed-width metadata fields starting at text_offset (total 1760 bytes)
    fields = [
        ("title", 128),
        ("composer", 128),
        ("song_writer", 128),
        ("artist", 128),
        ("album", 128),
        ("genre", 32),
        ("date", 32),
        ("location", 32),
        ("comment", 512),
        ("user", 512),
    ]
    pos = text_offset
    for key, width in fields:
        val = tags.get(key, "")
        if val:
            raw = val.encode("ascii")
            # NUL-terminate so C string matches trimmed value without trailing spaces
            chunk = raw + b"\x00" + b" " * (width - len(raw) - 1)
        else:
            chunk = b" " * width
        buf[pos : pos + width] = chunk
        pos += width
    return bytes(buf) + payload


def fmt_bytes_fn(name: str, comment: str, data: bytes) -> str:
    lines = [f"///|\n/// {comment}\nfn {name}() -> Bytes {{"]
    lines.append("  wsd_vec_bcat([")
    for i in range(0, len(data), 20):
        chunk = data[i : i + 20]
        hx = "".join(f"\\x{b:02X}" for b in chunk)
        lines.append(f'    b"{hx}",')
    lines.append("  ])")
    lines.append("}")
    return "\n".join(lines)


def main() -> None:
    os.makedirs(WORK, exist_ok=True)
    # 1. WSD v1.1 stereo DSD64 (2.8224 MHz -> 352800 Hz byte rate), 512 stereo bytes = 1024 payload bytes
    # channel_assign: bit 30 = FL, bit 26 = FR; bit 0 = 0 (valid mask)
    ch_stereo = (1 << 30) | (1 << 26)
    # playback_time BCD: hh=01 (0x01), mm=23 (0x23), ss=45 (0x45) -> tcsmpte = 0x00452301
    pb_bcd = 0x00452301
    payload = synth_dsd_tone(512, 2, 440.0)
    wsd_stereo = build_wsd(
        version=0x11,
        dsd_rate=2822400,
        channels=2,
        channel_assign=ch_stereo,
        playback_bcd=pb_bcd,
        tags={
            "title": "WSD Stereo Ref",
            "artist": "FFmpeg 9.0.3",
            "album": "DSD Suite",
            "genre": "Classical",
            "comment": "1-bit DSD64",
        },
        payload=payload,
    )
    wsd_path = os.path.join(WORK, "ref_stereo.wsd")
    with open(wsd_path, "wb") as f:
        f.write(wsd_stereo)

    verify_sh = os.path.join(WORK, "verify_wsd.sh")
    with open(verify_sh, "w", newline="\n") as f:
        f.write(
            """#!/bin/sh
set -e
cd /work
ffprobe -v error -show_entries format=format_name,bit_rate:format_tags:stream=codec_name,sample_rate,channels,channel_layout -of default=noprint_wrappers=1 ref_stereo.wsd
ffmpeg -v error -i ref_stereo.wsd -f md5 -
ffmpeg -v error -i ref_stereo.wsd -f f32le -acodec pcm_f32le ref_stereo.f32
echo "F32_BYTES=$(wc -c < ref_stereo.f32)"
"""
        )
    env = os.environ.copy()
    env["MSYS_NO_PATHCONV"] = "1"
    res = subprocess.run(
        [
            "docker",
            "run",
            "--entrypoint",
            "sh",
            "-v",
            f"{WORK}:/work",
            "ffmpeg-903-ref:n9.0.3",
            "/work/verify_wsd.sh",
        ],
        capture_output=True,
        text=True,
        env=env,
        check=True,
    )
    print(res.stdout)
    if res.stderr:
        print("STDERR:", res.stderr)

    # Emit compact MoonBit vector module (note: header has runs of spaces/zeros, keep simple)
    parts = [
        """///|
fn wsd_vec_bcat(parts : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for part in parts {
    for b in part {
      buf.push(b)
    }
  }
  Bytes::from_array(buf)
}
""",
        fmt_bytes_fn(
            "wsd_vec_stereo_dsd64",
            "FFmpeg 9.0.3 verified WSD v1.1 stereo DSD64 (2.8224 MHz, 512 stereo frames + tags)",
            wsd_stereo,
        ),
    ]
    with open(OUT_MBT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n\n".join(parts) + "\n")
    print(f"Wrote {OUT_MBT} ({os.path.getsize(OUT_MBT)} bytes)")


if __name__ == "__main__":
    main()
