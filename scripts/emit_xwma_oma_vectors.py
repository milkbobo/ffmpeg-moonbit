"""Generate FFmpeg 9.0.3 reference xWMA (.xwm) and Sony OMA (.oma) test vectors."""
import json
import os
import re
import struct
import subprocess

WORK = r"C:\Users\milkb\AppData\Local\Temp\xwmaoma"
OUT_MBT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\xwma_oma_vectors_test.mbt"


def parse_ffprobe_hex(data_str: str) -> bytes:
    out = bytearray()
    for line in data_str.splitlines():
        m = re.match(r"^[0-9a-fA-F]+:\s+([0-9a-fA-F ]+?)\s{2,}", line)
        if m:
            hex_part = m.group(1).replace(" ", "")
            out.extend(bytes.fromhex(hex_part))
    return bytes(out)


def build_xwma(
    packets: list[bytes],
    sample_rate: int,
    channels: int,
    bit_rate: int,
    extradata: bytes = b"",
    bits_per_sample: int = 16,
    samples_per_pkt: int = 2048,
) -> bytes:
    block_align = len(packets[0])
    avg_bps = bit_rate // 8
    fmt = (
        struct.pack(
            "<HHIIHHH",
            0x0161,  # WAVE_FORMAT_WMAUDIO2
            channels,
            sample_rate,
            avg_bps,
            block_align,
            bits_per_sample,
            len(extradata),
        )
        + extradata
    )
    bps = (channels * bits_per_sample) // 8
    dpds = b"".join(
        struct.pack("<I", (i + 1) * samples_per_pkt * bps)
        for i in range(len(packets))
    )
    payload = b"".join(packets)
    body = (
        b"XWMA"
        + b"fmt "
        + struct.pack("<I", len(fmt))
        + fmt
        + b"dpds"
        + struct.pack("<I", len(dpds))
        + dpds
        + b"data"
        + struct.pack("<I", len(payload))
        + payload
    )
    return b"RIFF" + struct.pack("<I", len(body)) + body


def syncsafe32(v: int) -> bytes:
    return bytes(
        [(v >> 21) & 0x7F, (v >> 14) & 0x7F, (v >> 7) & 0x7F, v & 0x7F]
    )


def build_ea3_id3v23(tags: list[tuple[str, str]]) -> bytes:
    frames = bytearray()
    for fid, text in tags:
        body = b"\x00" + text.encode("latin-1")
        frames.extend(fid.encode("ascii"))
        frames.extend(struct.pack(">I", len(body)))
        frames.extend(b"\x00\x00")
        frames.extend(body)
    return b"ea3\x03\x00\x00" + syncsafe32(len(frames)) + bytes(frames)


def build_oma(codec_id: int, payload: bytes, tags: list[tuple[str, str]]) -> bytes:
    ea3_tag = build_ea3_id3v23(tags)
    hdr = bytearray(96)
    hdr[0:4] = b"EA3\x00"
    hdr[4] = 0
    hdr[5] = 96
    hdr[6:8] = b"\xFF\xFF"  # unencrypted
    hdr[32] = codec_id
    return ea3_tag + bytes(hdr) + payload


def fmt_bytes_fn(name: str, comment: str, data: bytes) -> str:
    lines = [f"///|\n/// {comment}\nfn {name}() -> Bytes {{"]
    lines.append("  xwma_oma_bcat([")
    for i in range(0, len(data), 20):
        chunk = data[i : i + 20]
        hx = "".join(f"\\x{b:02X}" for b in chunk)
        lines.append(f'    b"{hx}",')
    lines.append("  ])")
    lines.append("}")
    return "\n".join(lines)


def main() -> None:
    pkts_json = json.load(open(os.path.join(WORK, "wmav2_pkts.json")))
    wma_pkts = [parse_ffprobe_hex(p["data"]) for p in pkts_json["packets"]]
    assert len(wma_pkts) == 5 and all(len(p) == 371 for p in wma_pkts)

    # FFmpeg wmav2 encoder emits 10-byte WAVEFORMATEX extradata: flags2 = 0x0001
    # (use_exp_vlc, no bit reservoir / variable block len).
    wma_extradata = struct.pack("<IHHH", 0, 0x0001, 0, 0)
    xwm_bytes = build_xwma(wma_pkts, 44100, 2, 64000, wma_extradata, 16, 2048)
    with open(os.path.join(WORK, "ref_wmav2.xwm"), "wb") as f:
        f.write(xwm_bytes)

    mp3_raw = open(os.path.join(WORK, "tmp_mp3.mp3"), "rb").read()
    aac_raw = open(os.path.join(WORK, "tmp_aac.aac"), "rb").read()
    lpcm_raw = open(os.path.join(WORK, "tmp_lpcm.raw"), "rb").read()

    oma_mp3 = build_oma(3, mp3_raw, [("TIT2", "OMA MP3 Ref"), ("TPE1", "FFmpeg")])
    oma_aac = build_oma(2, aac_raw, [("TIT2", "OMA AAC Ref")])
    oma_lpcm = build_oma(4, lpcm_raw[:2048], [("TIT2", "OMA LPCM Ref")])

    for fn, blob in [
        ("ref_mp3.oma", oma_mp3),
        ("ref_aac.oma", oma_aac),
        ("ref_lpcm.oma", oma_lpcm),
    ]:
        with open(os.path.join(WORK, fn), "wb") as f:
            f.write(blob)

    # Verify all 4 files with FFmpeg 9.0.3 inside docker
    verify_sh = os.path.join(WORK, "verify.sh")
    with open(verify_sh, "w", newline="\n") as f:
        f.write(
            """#!/bin/sh
set -e
cd /work
for f in ref_wmav2.xwm ref_mp3.oma ref_aac.oma ref_lpcm.oma; do
  echo "=== $f ==="
  ffprobe -v error -show_entries format=format_name,duration:format_tags:stream=codec_name,sample_rate,channels -of default=noprint_wrappers=1 "$f"
  ffmpeg -v error -i "$f" -f md5 -
  ffmpeg -v error -i "$f" -f s16le -acodec pcm_s16le "$f.pcm"
  echo "PCM_BYTES=$(wc -c < "$f.pcm")"
done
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
            "/work/verify.sh",
        ],
        capture_output=True,
        text=True,
        env=env,
        check=True,
    )
    print(res.stdout)
    if res.stderr:
        print("STDERR:", res.stderr)

    # Emit MoonBit black-box vector module
    parts = [
        """///|
fn xwma_oma_bcat(parts : Array[Bytes]) -> Bytes {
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
            "xwma_vec_wmav2_stereo",
            "FFmpeg 9.0.3 WMAv2 44.1 kHz stereo 64 kbps in RIFF XWMA (5 packets + dpds)",
            xwm_bytes,
        ),
        fmt_bytes_fn(
            "oma_vec_mp3_stereo",
            "FFmpeg 9.0.3 MP3 44.1 kHz stereo in Sony OMA (ea3 ID3v2.3 + EA3)",
            oma_mp3,
        ),
        fmt_bytes_fn(
            "oma_vec_aac_mono",
            "FFmpeg 9.0.3 AAC ADTS 44.1 kHz mono in Sony OMA",
            oma_aac,
        ),
        fmt_bytes_fn(
            "oma_vec_lpcm_stereo",
            "FFmpeg 9.0.3 LPCM 44.1 kHz stereo s16be in Sony OMA",
            oma_lpcm,
        ),
    ]
    with open(OUT_MBT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n\n".join(parts) + "\n")
    print(f"Wrote {OUT_MBT} ({os.path.getsize(OUT_MBT)} bytes)")


if __name__ == "__main__":
    main()
