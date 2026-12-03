"""Generate and verify FFmpeg 9.0.3 reference vectors for batch-8 audio containers:
CRI AAX (.aax), Square Enix SCD (.scd), Nintendo THP (.thp), Capcom MCA (.mca),
RedSpark (.rsd), Square SVS (.svs), Black Ops Audio (.boa), and Sample Dump eXchange (.sdx).
"""
import hashlib
import math
import os
import struct
import subprocess
import tempfile

OUT_DIR = os.path.join(tempfile.gettempdir(), "batch8_audio_vectors")
os.makedirs(OUT_DIR, exist_ok=True)
MBT_OUT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\containers_batch8_vectors_test.mbt"


def docker_ffmpeg(args):
    env = dict(os.environ)
    env["MSYS_NO_PATHCONV"] = "1"
    cmd = [
        "docker", "run",
        "-v", f"{OUT_DIR}:/work",
        "ffmpeg-903-ref:n9.0.3",
        "-hide_banner", "-loglevel", "error", "-y",
    ] + args
    r = subprocess.run(cmd, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"ffmpeg failed ({args}): {r.stderr}")
    return r


def docker_ffprobe(path_in_work, extra_in=None):
    env = dict(os.environ)
    env["MSYS_NO_PATHCONV"] = "1"
    cmd = [
        "docker", "run",
        "--entrypoint", "ffprobe",
        "-v", f"{OUT_DIR}:/work",
        "ffmpeg-903-ref:n9.0.3",
        "-hide_banner", "-loglevel", "error",
    ] + (extra_in or []) + [
        "-show_entries", "format=format_name:stream=index,codec_type,codec_name,sample_rate,channels",
        "-of", "compact=p=0:nk=1",
        f"/work/{path_in_work}",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"ffprobe failed ({path_in_work}): {r.stderr}")
    return " / ".join(line.strip() for line in r.stdout.splitlines() if line.strip())


def ref_decode_s16le(filename, map_spec="0:a:0", extra_in=None):
    out_raw = f"{filename}.{map_spec.replace(':', '_')}.s16le"
    docker_ffmpeg(
        (extra_in or []) + [
            "-i", f"/work/{filename}",
            "-map", map_spec,
            "-f", "s16le", "-acodec", "pcm_s16le",
            f"/work/{out_raw}",
        ]
    )
    with open(os.path.join(OUT_DIR, out_raw), "rb") as f:
        raw = f.read()
    return raw, hashlib.md5(raw).hexdigest()


def ref_copy_stream_md5(filename, map_spec="0:a:0", extra_in=None):
    out_raw = f"{filename}.{map_spec.replace(':', '_')}.stream"
    docker_ffmpeg(
        (extra_in or []) + [
            "-i", f"/work/{filename}",
            "-map", map_spec,
            "-c:a", "copy", "-f", "data",
            f"/work/{out_raw}",
        ]
    )
    with open(os.path.join(OUT_DIR, out_raw), "rb") as f:
        raw = f.read()
    return raw, hashlib.md5(raw).hexdigest()


def sine_s16(n, ch, rate, freq=440.0):
    out = []
    for i in range(n):
        for c in range(ch):
            v = int(round(18000.0 * math.sin(2.0 * math.pi * (freq + c * 220.0) * i / rate)))
            out.append(max(-32768, min(32767, v)))
    return out


def make_psx_frame(seed, filt=2, shift=4):
    b = bytearray(16)
    b[0] = ((filt & 0x0f) << 4) | (shift & 0x0f)
    b[1] = 0
    x = (seed * 2654435761) & 0xffffffff
    for i in range(2, 16):
        x = (x * 1664525 + 1013904223) & 0xffffffff
        b[i] = (x >> 16) & 0xff
    return bytes(b)


def make_thp_frame(seed):
    b = bytearray(8)
    b[0] = ((seed % 6) << 4) | (3 + (seed % 5))
    x = (seed * 1103515245 + 12345) & 0xffffffff
    for i in range(1, 8):
        x = (x * 1664525 + 1013904223) & 0xffffffff
        b[i] = (x >> 16) & 0xff
    return bytes(b)


COEFFS0 = [0, 0, 2048, 0, 0, 2048, 1024, 1024, 4096, -2048, 3584, -1536, 3072, -1024, 4608, -2560]
COEFFS1 = [0, 0, 1536, 512, 2048, 0, 3072, -1024, 3584, -1536, 4096, -2048, 2560, -512, 1024, 1024]


# ---------------------------------------------------------------------------
# 1. CRI AAX (aaxdec.c) - 2-segment seamless ADX inside @UTF table
# ---------------------------------------------------------------------------

def build_aax_dual_seg():
    adx_a = "src_aax_a.adx"
    adx_b = "src_aax_b.adx"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=0.02",
        "-ac", "2", "-c:a", "adpcm_adx", "-f", "adx", f"/work/{adx_a}",
    ])
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=22050:duration=0.02",
        "-ac", "2", "-c:a", "adpcm_adx", "-f", "adx", f"/work/{adx_b}",
    ])
    with open(os.path.join(OUT_DIR, adx_a), "rb") as f:
        blob_a = f.read()
    with open(os.path.join(OUT_DIR, adx_b), "rb") as f:
        blob_b = f.read()

    def trim_adx(blob, n_frames):
        hdr_len = struct.unpack_from(">H", blob, 2)[0] + 4
        # Pad header up to multiple of 36 if needed? Standard FFmpeg ADX header is 36B (= 1 * 36)
        pkt_sz = 36
        assert hdr_len % pkt_sz == 0, f"unexpected adx hdr_len {hdr_len}"
        body = blob[hdr_len : hdr_len + n_frames * pkt_sz]
        return blob[:hdr_len] + body

    seg0 = trim_adx(blob_a, 3)  # 36 + 108 = 144 bytes (3 frames = 96 samples)
    seg1 = trim_adx(blob_b, 3)  # 36 + 108 = 144 bytes (3 frames = 96 samples)

    # Build @UTF table:
    # Header: 32 bytes (0x00..0x20)
    # Schema (2 columns):
    #   col 0: flag=0x3 (NAME|DEFAULT), type=0x00 (UINT8), name="loop", default=1 -> 1+4+1 = 6 bytes
    #   col 1: flag=0x5 (NAME|ROW),     type=0x0b (VLDATA), name="data"          -> 1+4   = 5 bytes
    # Rows (2 rows, row_width = 8 bytes):
    #   row 0: (start=0, size=len(seg0))
    #   row 1: (start=len(seg0), size=len(seg1))
    # String table: b"<NULL>\x00AAX\x00loop\x00data\x00"
    strings = b"<NULL>\x00AAX\x00loop\x00data\x00"
    off_aax = strings.index(b"AAX\x00")
    off_loop = strings.index(b"loop\x00")
    off_data = strings.index(b"data\x00")

    schema = bytearray()
    schema += struct.pack(">BIB", (0x3 << 4) | 0x00, off_loop, 1)
    schema += struct.pack(">BI", (0x5 << 4) | 0x0b, off_data)

    rows_abs = 0x20 + len(schema)
    rows = struct.pack(">II", 0, len(seg0)) + struct.pack(">II", len(seg0), len(seg1))
    strings_abs = rows_abs + len(rows)
    data_abs = strings_abs + len(strings)
    data_blob = seg0 + seg1
    table_size = (data_abs + len(data_blob)) - 8

    hdr = bytearray(32)
    hdr[0:4] = b"@UTF"
    struct.pack_into(
        ">IHHIIIHHI",
        hdr,
        4,
        table_size,
        0,                  # version
        rows_abs - 8,       # rows_offset
        strings_abs - 8,    # strings_offset
        data_abs - 8,       # data_offset
        off_aax,            # name_offset
        2,                  # columns
        8,                  # row_width
        2,                  # nb_segments
    )
    return bytes(hdr) + bytes(schema) + rows + strings + data_blob


# ---------------------------------------------------------------------------
# 2. Square Enix SCD (scd.c) - v3 dual-track (PCM_S16BE + MP3)
# ---------------------------------------------------------------------------

def build_scd_pcm_single():
    # Single-track PCM_S16BE 44100Hz stereo 64 samples (256B) for full PCM MD5 verification
    pcm_vals = sine_s16(64, 2, 44100, 440.0)
    pcm_raw = struct.pack(f">{len(pcm_vals)}h", *pcm_vals)
    t0_off = 0x30
    t1_off = 0x34
    t2_off = 0x38
    trk0_off = 0x40
    total_size = trk0_off + 32 + len(pcm_raw)
    out = bytearray(total_size)
    out[0:8] = b"SEDBSSCF"
    struct.pack_into(">IHHI", out, 8, 3, 1024, 20, total_size)
    struct.pack_into(">HHHHIIIII", out, 20, 0, 1, 0, 0, t0_off, t1_off, t2_off, 0, 0)
    struct.pack_into(">I", out, t1_off, trk0_off)
    struct.pack_into(">IIIIIIII", out, trk0_off, len(pcm_raw), 2, 44100, 0, 10, 50, 0, 0)
    out[trk0_off + 32 : trk0_off + 32 + len(pcm_raw)] = pcm_raw
    return bytes(out)


def build_scd_multi():
    mp3_name = "src_scd.mp3"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=520:sample_rate=44100:duration=0.06",
        "-ac", "2", "-c:a", "libmp3lame", "-b:a", "128k",
        "-write_xing", "0", "-id3v2_version", "0",
        "-f", "mp3", f"/work/{mp3_name}",
    ])
    with open(os.path.join(OUT_DIR, mp3_name), "rb") as f:
        mp3_raw = f.read()

    # Track 0: PCM_S16BE 44100Hz stereo 64 samples
    pcm_vals = sine_s16(64, 2, 44100, 440.0)
    pcm_raw = struct.pack(f">{len(pcm_vals)}h", *pcm_vals)

    # Layout:
    # 0x00..0x14 (20B): SCDHeader
    # 0x14..0x30 (28B): SCDOffsetHeader
    # 0x30..0x34 (4B):  table0 (0 entries)
    # 0x34..0x3c (8B):  table1 (2 entries: track0_off, track1_off)
    # 0x3c..0x40 (4B):  table2 (0 entries)
    # 0x40..0x60 (32B): track 0 header, followed immediately by pcm_raw
    # track1_off:       track 1 header (32B), followed immediately by mp3_raw
    t0_off = 0x30
    t1_off = 0x34
    t2_off = 0x3c
    trk0_off = 0x40
    trk1_off = trk0_off + 32 + len(pcm_raw)
    total_size = trk1_off + 32 + len(mp3_raw)

    out = bytearray(total_size)
    out[0:8] = b"SEDBSSCF"
    struct.pack_into(">IHHI", out, 8, 3, 1024, 20, total_size)
    # Offset header at 0x14
    struct.pack_into(">HHHHIIIII", out, 20, 0, 2, 0, 0, t0_off, t1_off, t2_off, 0, 0)
    # table1 entries at 0x34
    struct.pack_into(">II", out, t1_off, trk0_off, trk1_off)
    # Track 0 header (PCM_S16BE, 2ch, 44100Hz, data_type=0, loop 10..50)
    struct.pack_into(">IIIIIIII", out, trk0_off, len(pcm_raw), 2, 44100, 0, 10, 50, 0, 0)
    out[trk0_off + 32 : trk0_off + 32 + len(pcm_raw)] = pcm_raw
    # Track 1 header (MP3, 2ch, raw sr=44099 -> +1 = 44100Hz, data_type=7, loop 0..100)
    struct.pack_into(">IIIIIIII", out, trk1_off, len(mp3_raw), 2, 44099, 7, 0, 100, 0, 0)
    out[trk1_off + 32 : trk1_off + 32 + len(mp3_raw)] = mp3_raw
    return bytes(out)


# ---------------------------------------------------------------------------
# 3. Nintendo THP (thp.c) - v1.1 video + stereo ADPCM_THP audio
# ---------------------------------------------------------------------------

def make_thp_audio_frame(seed_base):
    # Native THP audio packet: 8B (channel_size, nb_samples) + 32*2B coeffs + 4*2B history + 2*16B payload
    ch_size = 16  # 2 ADPCM frames = 28 samples per channel
    nb_samples = 28
    pkt = bytearray()
    pkt += struct.pack(">II", ch_size, nb_samples)
    pkt += struct.pack(">16h", *COEFFS0)
    pkt += struct.pack(">16h", *COEFFS1)
    # Initial history (sample1, sample2) for ch0, ch1
    pkt += struct.pack(">hhhh", 120, -80, -150, 90)
    pkt += make_thp_frame(seed_base + 1) + make_thp_frame(seed_base + 2)
    pkt += make_thp_frame(seed_base + 3) + make_thp_frame(seed_base + 4)
    return bytes(pkt)


def build_thp_av():
    # Build 2 frames
    v0 = b"\xff\xd8\xff\xe0\x00\x02\xff\xd9"
    v1 = b"\xff\xd8\xff\xe0\x00\x03\xff\xd9"
    a0 = make_thp_audio_frame(10)
    a1 = make_thp_audio_frame(20)
    f0_total = 16 + len(v0) + len(a0)
    f1_total = 16 + len(v1) + len(a1)

    comp_off = 0x30
    # Component block: 4B count + 16B types + 12B video (v1.1) + 12B audio = 44B
    comp_block = bytearray()
    comp_block += struct.pack(">I", 2)
    types = bytearray(16)
    types[0] = 0  # video
    types[1] = 1  # audio
    comp_block += types
    comp_block += struct.pack(">III", 16, 16, 0)         # video w, h, unknown(v1.1)
    comp_block += struct.pack(">III", 2, 32000, 56)      # audio ch, sr, duration

    first_frame_off = comp_off + len(comp_block)
    last_frame_off = first_frame_off + f0_total
    total_size = last_frame_off + f1_total

    hdr = bytearray(0x30)
    hdr[0:4] = b"THP\x00"
    struct.pack_into(
        ">IIIfIIIIIII",
        hdr,
        4,
        0x11000,          # version 1.1
        f0_total,         # max buf size
        28,               # max samples
        30.0,             # fps
        2,                # framecnt
        f0_total,         # first_framesz
        total_size,       # maxsize
        comp_off,         # compoff
        0,                # offsetDataOffset
        first_frame_off,  # first_frame
        last_frame_off,   # last_frame
    )

    frame0 = struct.pack(">IIII", f1_total, 0, len(v0), len(a0)) + v0 + a0
    frame1 = struct.pack(">IIII", 0, f0_total, len(v1), len(a1)) + v1 + a1
    return bytes(hdr) + bytes(comp_block) + frame0 + frame1


# ---------------------------------------------------------------------------
# 4. Capcom MCA (mca.c) - v4 stereo & v5 mono (adpcm_thp_le)
# ---------------------------------------------------------------------------

def build_mca_v4():
    channels = 2
    block_size = 16  # 28 samples per block
    n_blocks = 2
    nb_samples = n_blocks * 28
    sr = 32000
    loop_start = 14
    loop_end = 42
    # Header: 0x30 fixed + 2 * 0x30 coef blocks = 0x90
    header_size = 0x90
    body = bytearray()
    for b in range(n_blocks):
        body += make_thp_frame(30 + b * 4 + 0) + make_thp_frame(30 + b * 4 + 1)
        body += make_thp_frame(30 + b * 4 + 2) + make_thp_frame(30 + b * 4 + 3)

    hdr = bytearray(header_size)
    hdr[0:4] = b"MADP"
    struct.pack_into(
        "<HHBBHIIIIII",
        hdr,
        4,
        4,              # version 4
        0,              # pad
        channels,       # ch
        0,              # pad
        block_size,     # block_size
        nb_samples,     # nb_samples
        sr,             # sample_rate
        loop_start,     # loop_start
        loop_end,       # loop_end
        header_size,    # header_size
        len(body),      # data_size
    )
    # Fix offset 36..44 explicitly to match mca.c
    struct.pack_into("<IHH", hdr, 36, 0, 0, 0)
    # Coefficients at header_size - 0x30*2 = 0x30
    struct.pack_into("<16h", hdr, 0x30, *COEFFS0)
    struct.pack_into("<16h", hdr, 0x60, *COEFFS1)
    return bytes(hdr) + bytes(body)


def build_mca_v5():
    channels = 1
    block_size = 16
    n_blocks = 3
    nb_samples = n_blocks * 28
    sr = 24000
    # v5: data_offset = header_size - 0x30*1 - 4. Pick header_size = 0x64 -> data_offset = 0x30
    header_size = 0x64
    data_start = 0x80  # non-adjacent data start to test v5 pointer!
    body = bytearray()
    for b in range(n_blocks):
        body += make_thp_frame(50 + b * 2) + make_thp_frame(51 + b * 2)

    out = bytearray(data_start)
    out[0:4] = b"MADP"
    struct.pack_into("<HHBBHIIIIII", out, 4, 5, 0, channels, 0, block_size, nb_samples, sr, 0, nb_samples, header_size, len(body))
    struct.pack_into("<IHH", out, 36, 0, 0, 0)
    # v5 data_start pointer at header_size - 0x30 - 4 = 0x30
    struct.pack_into("<I", out, 0x30, data_start)
    # coef at header_size - 0x30 = 0x34
    struct.pack_into("<16h", out, 0x34, *COEFFS0)
    return bytes(out) + bytes(body)


# ---------------------------------------------------------------------------
# 5. RedSpark (redspark.c) - 4KB encrypted header + stereo adpcm_thp
# ---------------------------------------------------------------------------

def rol32(v, bits):
    return ((v << bits) | (v >> (32 - bits))) & 0xffffffff


def build_redspark_thp():
    plain = bytearray(4096)
    plain[0:8] = b"RedSpark"
    sr = 32000
    n_frames = 4  # 4 * 14 = 56 samples
    channels = 2
    loop_flag = 1
    struct.pack_into(">II", plain, 0x3c, sr, n_frames)
    plain[0x4e] = channels
    plain[0x4f] = loop_flag
    coef_off = 0x54 + channels * 8 + (16 if loop_flag else 0)
    struct.pack_into(">16h", plain, coef_off, *COEFFS0)
    struct.pack_into(">16h", plain, coef_off + 46, *COEFFS1)

    # Encrypt 4096B header with non-zero key0
    key0 = 0x13579BDF
    enc = bytearray(4096)
    d0 = struct.unpack_from(">I", plain, 0)[0] ^ key0
    struct.pack_into(">I", enc, 0, d0)
    key = rol32(key0, 11)
    for i in range(4, 4096, 4):
        key = (key + rol32(key, 3)) & 0xffffffff
        w = struct.unpack_from(">I", plain, i)[0] ^ key
        struct.pack_into(">I", enc, i, w)

    body = bytearray()
    for p in range(n_frames):
        body += make_thp_frame(70 + p * 2)
        body += make_thp_frame(71 + p * 2)
    return bytes(enc) + bytes(body)


# ---------------------------------------------------------------------------
# 6. Square Enix SVS (svs.c) - stereo adpcm_psx with pitch->rate rescale
# ---------------------------------------------------------------------------

def build_svs_psx():
    hdr = bytearray(32)
    hdr[0:4] = b"SVS\x00"
    pitch = 3763  # av_rescale_rnd(3763, 48000, 4096, AV_ROUND_INF) = 44098
    struct.pack_into("<I", hdr, 16, pitch)
    body = bytearray()
    for blk in range(4):
        body += make_psx_frame(300 + blk * 2, filt=2, shift=4)
        body += make_psx_frame(301 + blk * 2, filt=3, shift=5)
    return bytes(hdr) + bytes(body)


# ---------------------------------------------------------------------------
# 7. Black Ops Audio (boadec.c) - 2096B header + stereo adpcm_ms
# ---------------------------------------------------------------------------

def build_boa_ms():
    wav_name = "src_boa.wav"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=0.04",
        "-ac", "2", "-c:a", "adpcm_ms", "-block_size", "128",
        f"/work/{wav_name}",
    ])
    with open(os.path.join(OUT_DIR, wav_name), "rb") as f:
        wav = f.read()
    # Parse fmt & data chunks from wav
    pos = 12
    block_align = 0
    adpcm_data = b""
    while pos + 8 <= len(wav):
        tag = wav[pos : pos + 4]
        sz = struct.unpack_from("<I", wav, pos + 4)[0]
        if tag == b"fmt ":
            block_align = struct.unpack_from("<H", wav, pos + 20)[0]
        elif tag == b"data":
            adpcm_data = wav[pos + 8 : pos + 8 + sz]
        pos += 8 + sz + (sz & 1)
    assert block_align > 0 and block_align % 2 == 0, f"unexpected block_align={block_align}"
    per_ch_align = block_align // 2
    payload = adpcm_data[: block_align * 3]

    hdr = bytearray(2096)
    struct.pack_into("<I", hdr, 0, 1)            # version = 1
    struct.pack_into("<I", hdr, 8, 22050)        # sample_rate
    struct.pack_into("<I", hdr, 12, 2)           # channels
    struct.pack_into("<I", hdr, 16, 2096)        # data_offset
    struct.pack_into("<I", hdr, 21, per_ch_align)
    struct.pack_into("<H", hdr, 25, 2096)
    struct.pack_into("<I", hdr, 48, per_ch_align * 2)
    return bytes(hdr) + payload


# ---------------------------------------------------------------------------
# 8. Sample Dump eXchange (sdxdec.c) - 8/16/24/32-bit unsigned LE PCM
# ---------------------------------------------------------------------------

def build_sdx(depth, sr=16000, n_samples=48):
    hdr = bytearray()
    hdr += b"SDX:Sample Dump\r\n\x1a"
    name = b"tone"
    hdr += bytes([1, len(name)]) + name
    hdr += b"\x00\x00\x00\x00"  # 4 bytes skipped
    hdr += bytes([depth])
    hdr += struct.pack("<I", sr)
    hdr += b"\x00" * 16         # 16 bytes skipped

    body = bytearray()
    for i in range(n_samples):
        s = math.sin(2.0 * math.pi * 440.0 * i / sr)
        if depth == 8:
            v = max(0, min(255, int(round((s * 0.7 + 1.0) * 128.0))))
            body.append(v)
        elif depth == 16:
            v = max(0, min(65535, int(round((s * 0.7 + 1.0) * 32768.0))))
            body += struct.pack("<H", v)
        elif depth == 24:
            v = max(0, min(0xffffff, int(round((s * 0.7 + 1.0) * 8388608.0))))
            body += bytes([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff])
        elif depth == 32:
            v = max(0, min(0xffffffff, int(round((s * 0.7 + 1.0) * 2147483648.0))))
            body += struct.pack("<I", v)
    return bytes(hdr) + bytes(body)


def fmt_mbt_bytes(data, indent="  "):
    parts = []
    for i in range(0, len(data), 16):
        chunk = data[i : i + 16]
        hex_str = "".join(f"\\x{b:02x}" for b in chunk)
        parts.append(f'{indent}b"{hex_str}"')
    return " +\n".join(parts)


def main():
    vectors = [
        # (key, filename, blob, extra_in, checks: (suffix, map_spec, is_stream_copy))
        ("aax_dual", "aax_dual.aax", build_aax_dual_seg(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("scd_pcm", "scd_pcm.scd", build_scd_pcm_single(), ["-strict", "experimental"], [
            ("pcm", "0:a:0", False),
        ]),
        ("scd_multi", "scd_multi.scd", build_scd_multi(), ["-strict", "experimental"], [
            ("pcm", "0:a:0", False),
            ("mp3", "0:a:1", True),
        ]),
        ("thp_av", "thp_av.thp", build_thp_av(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("mca_v4", "mca_v4.mca", build_mca_v4(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("mca_v5", "mca_v5.mca", build_mca_v5(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("redspark_thp", "redspark_thp.rsd", build_redspark_thp(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("svs_psx", "svs_psx.svs", build_svs_psx(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("boa_ms", "boa_ms.boa", build_boa_ms(), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("sdx_u8", "sdx_u8.sdx", build_sdx(8), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("sdx_u16", "sdx_u16.sdx", build_sdx(16), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("sdx_u24", "sdx_u24.sdx", build_sdx(24), None, [
            ("pcm", "0:a:0", False),
        ]),
        ("sdx_u32", "sdx_u32.sdx", build_sdx(32), None, [
            ("pcm", "0:a:0", False),
        ]),
    ]

    lines = [
        "///|",
        "/// Auto-generated FFmpeg 9.0.3 reference vectors for batch-8 audio containers:",
        "/// CRI AAX, Square Enix SCD, Nintendo THP, Capcom MCA, RedSpark,",
        "/// Square SVS, Black Ops Audio (BOA), and Sample Dump eXchange (SDX).",
        "",
    ]

    for key, fname, blob, extra_in, checks in vectors:
        fpath = os.path.join(OUT_DIR, fname)
        with open(fpath, "wb") as f:
            f.write(blob)
        probe_info = docker_ffprobe(fname, extra_in=extra_in)
        print(f"[OK] {fname} ({len(blob)}B): {probe_info}")
        lines.append("///|")
        lines.append(f"fn vec_{key}() -> Bytes {{")
        lines.append(fmt_mbt_bytes(blob))
        lines.append("}")
        lines.append("")
        for suffix, map_spec, is_copy in checks:
            if is_copy:
                raw, md5 = ref_copy_stream_md5(fname, map_spec, extra_in=extra_in)
                fn_name = f"ref_stream_md5_{key}_{suffix}"
            else:
                raw, md5 = ref_decode_s16le(fname, map_spec, extra_in=extra_in)
                fn_name = f"ref_md5_{key}_{suffix}"
            print(f"     -> {fn_name}: {md5} ({len(raw)} bytes)")
            lines.append("///|")
            lines.append(f'fn {fn_name}() -> String {{ "{md5}" }}')
            lines.append("")

    with open(MBT_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print(f"Wrote {MBT_OUT}")


if __name__ == "__main__":
    main()
