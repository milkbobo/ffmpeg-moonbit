"""Generate and verify FFmpeg 9.0.3 reference vectors for batch-7 audio containers:
GXF (.gxf), LXF (.lxf), GENH (.genh), CRI AIX (.aix),
and PlayStation ADS/SS2 (.ads), VPK (.vpk), SVAG (.svag), XVAG (.xvag).
"""
import hashlib
import math
import os
import struct
import subprocess
import tempfile

OUT_DIR = os.path.join(tempfile.gettempdir(), "batch7_audio_vectors")
os.makedirs(OUT_DIR, exist_ok=True)
MBT_OUT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\containers_batch7_vectors_test.mbt"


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


def docker_ffprobe(path_in_work):
    env = dict(os.environ)
    env["MSYS_NO_PATHCONV"] = "1"
    cmd = [
        "docker", "run",
        "--entrypoint", "ffprobe",
        "-v", f"{OUT_DIR}:/work",
        "ffmpeg-903-ref:n9.0.3",
        "-hide_banner", "-loglevel", "error",
        "-show_entries", "format=format_name:stream=index,codec_type,codec_name,sample_rate,channels",
        "-of", "compact=p=0:nk=1",
        f"/work/{path_in_work}",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"ffprobe failed ({path_in_work}): {r.stderr}")
    return " / ".join(line.strip() for line in r.stdout.splitlines() if line.strip())


def ref_decode_s16le(filename, map_spec="0:a:0"):
    out_raw = f"{filename}.{map_spec.replace(':', '_')}.s16le"
    docker_ffmpeg([
        "-i", f"/work/{filename}",
        "-map", map_spec,
        "-f", "s16le", "-acodec", "pcm_s16le",
        f"/work/{out_raw}",
    ])
    with open(os.path.join(OUT_DIR, out_raw), "rb") as f:
        raw = f.read()
    return raw, hashlib.md5(raw).hexdigest()


def ref_copy_stream_md5(filename, map_spec="0:a:0"):
    out_raw = f"{filename}.{map_spec.replace(':', '_')}.stream"
    docker_ffmpeg([
        "-i", f"/work/{filename}",
        "-map", map_spec,
        "-c:a", "copy", "-f", "data",
        f"/work/{out_raw}",
    ])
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
    # 16-byte PSX ADPCM frame: byte 0 = (filt<<4)|shift, byte 1 = flags(0), bytes 2..15 = nibbles
    b = bytearray(16)
    b[0] = ((filt & 0x0f) << 4) | (shift & 0x0f)
    b[1] = 0
    x = seed & 0xffffffff
    for i in range(2, 16):
        x = (x * 1664525 + 1013904223) & 0xffffffff
        b[i] = (x >> 16) & 0xff
    return bytes(b)


def make_thp_frame(seed):
    # 8-byte Nintendo THP/DSP ADPCM frame: header = (coef_idx<<4)|scale, 7 bytes = 14 nibbles
    b = bytearray(8)
    coef_idx = seed % 8
    scale = 2 + (seed % 5)
    b[0] = (coef_idx << 4) | scale
    x = (seed * 7919 + 13) & 0xffffffff
    for i in range(1, 8):
        x = (x * 1103515245 + 12345) & 0xffffffff
        b[i] = (x >> 16) & 0xff
    return bytes(b)


# ---------------------------------------------------------------------------
# 1. GXF (gxf.c)
# ---------------------------------------------------------------------------

def gxf_packet(pkt_type, payload):
    total_len = 16 + len(payload)
    hdr = struct.pack(">IBBI", 0, 1, pkt_type, total_len) + b"\x00\x00\x00\x00\xe1\xe2"
    return hdr + payload


def build_gxf_pcm16_ac3():
    # Generate a tiny AC-3 frame (48kHz stereo) using FFmpeg
    ac3_name = "src_gxf.ac3"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=0.064",
        "-ac", "2", "-c:a", "ac3", "-b:a", "192k", "-f", "ac3",
        f"/work/{ac3_name}",
    ])
    with open(os.path.join(OUT_DIR, ac3_name), "rb") as f:
        ac3_raw = f.read()

    # Build a 3-track GXF:
    # - Track 0 (id=1, type=10): PCM_S16LE mono 48kHz (with first/last sample window)
    # - Track 1 (id=2, type=9):  PCM_S24LE mono 48kHz (with first/last sample window)
    # - Track 2 (id=3, type=17): AC-3 stereo 48kHz
    # - Timecode track (id=4, type=7): timecode 01:02:03:04
    mat_tags = (
        struct.pack(">BBI", 0x41, 4, 0)    # MAT_FIRST_FIELD = 0
        + struct.pack(">BBI", 0x42, 4, 4)  # MAT_LAST_FIELD = 4
    )

    def track_desc(track_type, track_id, tags):
        return struct.pack(">BBH", 0x80 | track_type, 0xc0 | track_id, len(tags)) + tags

    fps_tag = struct.pack(">BBI", 0x50, 4, 6) + struct.pack(">BBI", 0x52, 4, 2)  # 25 fps, 2 fpf
    # Timecode: hour=1, min=2, sec=3, field=8 (frame=4 with fpf=2)
    tc_val = (1 << 24) | (2 << 16) | (3 << 8) | 8
    tc_tags = fps_tag + struct.pack(">BB", 0x4d, 8) + struct.pack("<Q", tc_val)

    tracks = (
        track_desc(10, 1, fps_tag)
        + track_desc(9, 2, fps_tag)
        + track_desc(17, 3, fps_tag)
        + track_desc(7, 4, tc_tags)
    )
    map_payload = b"\xe0\xff" + struct.pack(">H", len(mat_tags)) + mat_tags + struct.pack(">H", len(tracks)) + tracks

    # UMF packet with mark_in=00:00:01:00 and mark_out=00:00:05:00
    umf = bytearray(0x39 + 0x18)
    struct.pack_into("<I", umf, 5 + 0x30, 1 << 9)  # 25 fps
    struct.pack_into("<I", umf, 0x39 + 0x10, (1 << 8))
    struct.pack_into("<I", umf, 0x39 + 0x14, (5 << 8))

    out = bytearray()
    out += gxf_packet(0xbc, map_payload)
    out += gxf_packet(0xfd, bytes(umf))

    # Media packet for PCM_S16LE (track 1): 80 samples total, window [8, 72) => 64 samples
    s16_full = sine_s16(80, 1, 48000, 440.0)
    pcm16 = struct.pack("<" + "h" * 80, *s16_full)
    mhdr1 = struct.pack(">BBIIIBB", 10, 1, 0, (8 << 16) | 72, 0, 0, 0)
    out += gxf_packet(0xbf, mhdr1 + pcm16)

    # Media packet for PCM_S24LE (track 2): 64 samples total, window [4, 52) => 48 samples
    s24_vals = [s << 8 for s in sine_s16(64, 1, 48000, 660.0)]
    pcm24 = bytearray()
    for v in s24_vals:
        u = v & 0xffffff
        pcm24 += bytes([u & 0xff, (u >> 8) & 0xff, (u >> 16) & 0xff])
    mhdr2 = struct.pack(">BBIIIBB", 9, 2, 0, (4 << 16) | 52, 0, 0, 0)
    out += gxf_packet(0xbf, mhdr2 + bytes(pcm24))

    # Media packet for AC-3 (track 3)
    mhdr3 = struct.pack(">BBIIIBB", 17, 3, 0, 0, 0, 0, 0)
    out += gxf_packet(0xbf, mhdr3 + ac3_raw)

    out += gxf_packet(0xfb, b"")
    return bytes(out)


# ---------------------------------------------------------------------------
# 2. LXF (lxfdec.c)
# ---------------------------------------------------------------------------

def lxf_finalize_header(hdr):
    # Checksum is at offset 20 (version 0) or 20 (either way sum of all LE32 words == 0)
    # In LXF header, offset 20..24 is checksum field.
    struct.pack_into("<I", hdr, 20, 0)
    s = 0
    for i in range(0, len(hdr), 4):
        s = (s + struct.unpack_from("<I", hdr, i)[0]) & 0xffffffff
    struct.pack_into("<I", hdr, 20, (-s) & 0xffffffff)
    return bytes(hdr)


def build_lxf(version, bps, channels, n_samples):
    hdr_size = 72 if version else 60
    # Header packet (packet_type = 2, payload = 120 bytes)
    hh = bytearray(hdr_size)
    hh[0:8] = b"LEITCH\x00\x00"
    struct.pack_into("<III", hh, 8, version, hdr_size, 2)
    p_off = 20 + (20 if version else 12)
    struct.pack_into("<III", hh, p_off, 0, 120, 0)
    hh_bytes = lxf_finalize_header(hh)

    hdata = bytearray(120)
    struct.pack_into("<I", hdata, 32, 2)  # duration = 2 video frames
    struct.pack_into("<I", hdata, 40, 0)  # video_params: MJPEG (tag 0)
    # channels = 1 << (((disk_params >> 4) & 3) + 1): 2->0, 4->1, 8->2, 16->3
    ch_code = {2: 0, 4: 1, 8: 2, 16: 3}[channels]
    struct.pack_into("<I", hdata, 116, ch_code << 4)

    # Audio packet (packet_type = 1)
    ah = bytearray(hdr_size)
    ah[0:8] = b"LEITCH\x00\x00"
    struct.pack_into("<III", ah, 8, version, hdr_size, 1)
    ap_off = 20 + (20 if version else 12) + (0 if version else 8)
    audio_format = (bps << 6) | bps
    ch_mask = (1 << channels) - 1
    track_size = n_samples * (bps // 8)
    struct.pack_into("<III", ah, ap_off, audio_format, ch_mask, track_size)
    ah_bytes = lxf_finalize_header(ah)

    # Planar little-endian PCM payload
    interleaved = sine_s16(n_samples, channels, 48000, 380.0)
    payload = bytearray()
    for ch in range(channels):
        for i in range(n_samples):
            s = interleaved[i * channels + ch]
            if bps == 16:
                payload += struct.pack("<h", s)
            elif bps == 24:
                v = (s << 8) & 0xffffff
                payload += bytes([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff])
            elif bps == 32:
                payload += struct.pack("<i", s << 16)

    return hh_bytes + bytes(hdata) + ah_bytes + bytes(payload)


# ---------------------------------------------------------------------------
# 3. GENH (genh.c)
# ---------------------------------------------------------------------------

def build_genh_psx_stereo():
    hdr = bytearray(0x80)
    hdr[0:4] = b"GENH"
    channels = 2
    interleave = 32  # 2 PSX frames per channel per block -> block_align=64
    rate = 44100
    n_blocks = 3
    duration = n_blocks * 2 * 28
    struct.pack_into("<IIIIIIII", hdr, 4, channels, interleave, rate, 0, duration, 0, 0x80, 0x80)
    body = bytearray()
    for blk in range(n_blocks):
        for ch in range(channels):
            body += make_psx_frame(blk * 10 + ch * 2 + 1, filt=2, shift=4)
            body += make_psx_frame(blk * 10 + ch * 2 + 2, filt=3, shift=5)
    return bytes(hdr) + bytes(body)


def build_genh_thp_type1():
    # Stereo THP ADPCM with coef[0] at 0x60, coef[1] at 0x80, dsp_int_type=1, interleave=2
    hdr = bytearray(0xa0)
    hdr[0:4] = b"GENH"
    channels = 2
    interleave = 2
    rate = 32000
    n_packets = 4  # each packet = 14 samples/ch = 16 bytes
    duration = n_packets * 14
    struct.pack_into("<IIIIIIII", hdr, 4, channels, interleave, rate, 0, duration, 12, 0xa0, 0xa0)
    # coef0=0x60, coef1=0x80, dsp_int_type=1, coef_type=0
    struct.pack_into("<IIII", hdr, 36, 0x60, 0x80, 1, 0)
    # Standard DSP/THP big-endian s16 coefficient pairs (16 entries per channel)
    coeffs0 = [0, 0, 2048, 0, 0, 2048, 1024, 1024, 4096, -2048, 3584, -1536, 3072, -1024, 4608, -2560]
    coeffs1 = [0, 0, 1536, 512, 2048, 0, 3072, -1024, 3584, -1536, 4096, -2048, 2560, -512, 1024, 1024]
    struct.pack_into(">16h", hdr, 0x60, *coeffs0)
    struct.pack_into(">16h", hdr, 0x80, *coeffs1)

    body = bytearray()
    for p in range(n_packets):
        f0 = make_thp_frame(p * 2 + 1)
        f1 = make_thp_frame(p * 2 + 2)
        # Type-1 interleave=2: alternate 2 bytes from ch0 and 2 bytes from ch1
        for i in range(4):
            body += f0[i * 2 : i * 2 + 2]
            body += f1[i * 2 : i * 2 + 2]
    return bytes(hdr) + bytes(body)


def build_genh_pcm16be_planar():
    hdr = bytearray(0x80)
    hdr[0:4] = b"GENH"
    channels = 2
    interleave = 64  # 32 samples per channel per block
    rate = 22050
    n_blocks = 2
    n_samples = n_blocks * 32
    struct.pack_into("<IIIIIIII", hdr, 4, channels, interleave, rate, 0, n_samples, 3, 0x80, 0x80)
    inter = sine_s16(n_samples, channels, rate, 500.0)
    body = bytearray()
    for blk in range(n_blocks):
        base = blk * 32
        for ch in range(channels):
            for i in range(32):
                body += struct.pack(">h", inter[(base + i) * channels + ch])
    return bytes(hdr) + bytes(body)


def build_genh_ima_wav():
    # Standard 36-byte mono ADPCM_IMA_WAV blocks: 2B predictor (s16le) + 1B step_index + 1B 0 + 32B nibbles
    n_blocks = 3
    raw_blocks = bytearray()
    for blk in range(n_blocks):
        pred = int(round(8000.0 * math.sin(blk * 1.1)))
        step_idx = 20 + blk * 7
        raw_blocks += struct.pack("<hBB", pred, step_idx, 0)
        x = (blk * 31337 + 17) & 0xffffffff
        for _ in range(32):
            x = (x * 1664525 + 1013904223) & 0xffffffff
            raw_blocks.append((x >> 16) & 0xff)

    hdr = bytearray(0x80)
    hdr[0:4] = b"GENH"
    struct.pack_into("<IIIIIIII", hdr, 4, 1, 36, 16000, 0, n_blocks * 65, 1, 0x80, 0x80)
    return bytes(hdr) + bytes(raw_blocks)


# ---------------------------------------------------------------------------
# 4. CRI AIX (aixdec.c)
# ---------------------------------------------------------------------------

def build_aix_dual_adx():
    adx0_name = "src_aix0.adx"
    adx1_name = "src_aix1.adx"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=0.04",
        "-ac", "1", "-c:a", "adpcm_adx", "-f", "adx", f"/work/{adx0_name}",
    ])
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=660:sample_rate=22050:duration=0.04",
        "-ac", "2", "-c:a", "adpcm_adx", "-f", "adx", f"/work/{adx1_name}",
    ])
    with open(os.path.join(OUT_DIR, adx0_name), "rb") as f:
        adx0 = f.read()
    with open(os.path.join(OUT_DIR, adx1_name), "rb") as f:
        adx1 = f.read()

    # Split each ADX into header (extradata: up to copyright_offset + 4) and raw frames
    def split_adx(blob):
        off = struct.unpack_from(">H", blob, 2)[0] + 4
        return blob[:off], blob[off:]

    ed0, body0 = split_adx(adx0)
    ed1, body1 = split_adx(adx1)
    # Trim bodies to clean multiples of frame size (18B/ch -> 18B mono, 36B stereo)
    f0 = (len(body0) // 18) * 18
    f1 = (len(body1) // 36) * 36
    # Use 6 frames each (split across 2 packets + AIXE segment marker)
    b0_a, b0_b = body0[: 3 * 18], body0[3 * 18 : 6 * 18]
    b1_a, b1_b = body1[: 3 * 36], body1[3 * 36 : 6 * 36]

    # Build AIXF header (size 0x80, first_offset = 0x80)
    # segment_list_offset = 0x20, nb_segments = 1, stream_list_offset = 0x20 + 0x10 + 0x10 = 0x40
    hdr = bytearray(0x80)
    hdr[0:4] = b"AIXF"
    struct.pack_into(">I", hdr, 4, 0x80 - 8)
    struct.pack_into(">II", hdr, 8, 0x01000014, 0x00000800)
    struct.pack_into(">H", hdr, 24, 1)  # nb_segments = 1
    # stream list at 0x40
    hdr[0x40] = 2  # nb_streams = 2
    # stream 0 at 0x48: rate=22050, ch=1
    struct.pack_into(">IB", hdr, 0x48, 22050, 1)
    # stream 1 at 0x50: rate=22050, ch=2
    struct.pack_into(">IB", hdr, 0x50, 22050, 2)

    def aixp_chunk(stream_idx, nb_streams, duration, seq, payload):
        sub = struct.pack(">BBHi", stream_idx, nb_streams, duration, seq) + payload
        return b"AIXP" + struct.pack(">I", len(sub)) + sub

    out = bytearray(hdr)
    # Initial extradata AIXP chunks (one per stream)
    out += aixp_chunk(0, 2, 0, 0, ed0)
    out += aixp_chunk(1, 2, 0, 0, ed1)
    # First batch of audio packets
    out += aixp_chunk(0, 2, 3 * 32, 0, b0_a)
    out += aixp_chunk(1, 2, 3 * 32, 0, b1_a)
    # AIXE segment separator followed by nb_streams dummy header chunks (as aixdec.c skips them)
    out += b"AIXE" + struct.pack(">I", 4) + b"\x00\x00\x00\x00"
    out += aixp_chunk(0, 2, 0, 0, ed0)
    out += aixp_chunk(1, 2, 0, 0, ed1)
    # Second batch of audio packets (plus one seq=-1 padding packet skipped by demuxer)
    out += aixp_chunk(0, 2, 0, -1, b"\x00" * 18)
    out += aixp_chunk(0, 2, 3 * 32, 1, b0_b)
    out += aixp_chunk(1, 2, 3 * 32, 1, b1_b)
    return bytes(out)


# ---------------------------------------------------------------------------
# 5. PlayStation containers: ADS, VPK, SVAG, XVAG
# ---------------------------------------------------------------------------

def build_ads_psx_stereo():
    # SShd (32 bytes) + SSbd (8 bytes) + payload
    align = 32  # 2 PSX frames/ch -> block_align=64
    n_blocks = 3
    body = bytearray()
    for blk in range(n_blocks):
        for ch in range(2):
            body += make_psx_frame(100 + blk * 4 + ch * 2, filt=1, shift=3)
            body += make_psx_frame(101 + blk * 4 + ch * 2, filt=2, shift=4)
    hdr = bytearray(40)
    hdr[0:4] = b"SShd"
    struct.pack_into("<IIIII", hdr, 4, 24, 0x10, 44100, 2, align)
    hdr[32:36] = b"SSbd"
    struct.pack_into("<I", hdr, 36, len(body))
    return bytes(hdr) + bytes(body)


def build_ads_pcm16_planar():
    align = 64  # 32 samples per channel per block
    n_blocks = 2
    n_samples = n_blocks * 32
    inter = sine_s16(n_samples, 2, 22050, 440.0)
    body = bytearray()
    for blk in range(n_blocks):
        base = blk * 32
        for ch in range(2):
            for i in range(32):
                body += struct.pack("<h", inter[(base + i) * 2 + ch])
    hdr = bytearray(40)
    hdr[0:4] = b"SShd"
    struct.pack_into("<IIIII", hdr, 4, 24, 1, 22050, 2, align)
    hdr[32:36] = b"SSbd"
    struct.pack_into("<I", hdr, 36, len(body))
    return bytes(hdr) + bytes(body)


def build_vpk_psx_stereo():
    # VPK magic: AV_RL32 == MKBETAG('V','P','K',' ') => bytes b" KPV"
    # block_align=64 (2 frames/ch = 56 samples/block), 3 full blocks -> duration_raw = 3 * 32 = 96
    offset = 0x40
    block_align = 64
    channels = 2
    n_blocks = 3
    hdr = bytearray(offset)
    hdr[0:4] = b" KPV"
    # duration in header is in bytes/channel => vpk.c: st->duration = rl32 * 28 / 16
    struct.pack_into("<IIIII", hdr, 4, n_blocks * 32, offset, block_align, 44100, channels)
    body = bytearray()
    for blk in range(n_blocks):
        for ch in range(channels):
            body += make_psx_frame(200 + blk * 4 + ch * 2, filt=3, shift=4)
            body += make_psx_frame(201 + blk * 4 + ch * 2, filt=4, shift=5)
    return bytes(hdr) + bytes(body)


def build_vpk_psx_partial():
    # VPK with 2 full blocks (64B each) + 1 partial last block (16B/ch + 16B/ch padding -> 32B extracted)
    offset = 0x40
    block_align = 64
    channels = 2
    hdr = bytearray(offset)
    hdr[0:4] = b" KPV"
    struct.pack_into("<IIIII", hdr, 4, 80, offset, block_align, 44100, channels)
    body = bytearray()
    for blk in range(2):
        for ch in range(channels):
            body += make_psx_frame(210 + blk * 4 + ch * 2, filt=1, shift=4)
            body += make_psx_frame(211 + blk * 4 + ch * 2, filt=2, shift=5)
    # 3rd block: 16B data + 16B padding per channel
    body += make_psx_frame(250, filt=3, shift=4) + (b"\x00" * 16)
    body += make_psx_frame(251, filt=4, shift=5) + (b"\x00" * 16)
    return bytes(hdr) + bytes(body)


def build_svag_psx_stereo():
    # Konami PS2 SVAG: 0x800 header + stereo PSX ADPCM blocks
    align = 32  # block_align = 64
    n_blocks = 3
    body = bytearray()
    for blk in range(n_blocks):
        for ch in range(2):
            body += make_psx_frame(300 + blk * 4 + ch * 2, filt=1, shift=4)
            body += make_psx_frame(301 + blk * 4 + ch * 2, filt=2, shift=5)
    hdr = bytearray(0x800)
    hdr[0:4] = b"Svag"
    struct.pack_into("<IIII", hdr, 4, len(body), 48000, 2, align)
    return bytes(hdr) + bytes(body)


def build_xvag_be_psx():
    # Sony PS3 XVAG big-endian header + stereo PSX ADPCM
    offset = 0x80
    n_blocks = 4
    body = bytearray()
    for blk in range(n_blocks):
        for ch in range(2):
            body += make_psx_frame(400 + blk * 2 + ch, filt=2, shift=4)
    hdr = bytearray(offset)
    hdr[0:4] = b"XVAG"
    struct.pack_into(">I", hdr, 4, offset)  # big-endian offset (0x00000080 -> RL32=0x80000000 > RB32=0x80)
    hdr[32:36] = b"fmat"
    struct.pack_into(">I", hdr, 36, 0x1c)  # codec = ADPCM_PSX
    struct.pack_into(">I", hdr, 40, 2)     # channels
    struct.pack_into(">I", hdr, 48, n_blocks * 28)  # duration
    struct.pack_into(">I", hdr, 60, 48000) # sample_rate
    return bytes(hdr) + bytes(body)


def build_xvag_le_mp3():
    # Sony PS3 XVAG little-endian header + real MP3 stream (starting with 0xFFFB)
    mp3_name = "src_xvag.mp3"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.06",
        "-ac", "2", "-c:a", "libmp3lame", "-b:a", "128k",
        "-write_xing", "0", "-id3v2_version", "0",
        "-f", "mp3", f"/work/{mp3_name}",
    ])
    with open(os.path.join(OUT_DIR, mp3_name), "rb") as f:
        mp3_raw = f.read()
    assert mp3_raw[:2] == b"\xff\xfb", f"unexpected mp3 header: {mp3_raw[:4].hex()}"
    offset = 0x80
    hdr = bytearray(offset)
    hdr[0:4] = b"XVAG"
    struct.pack_into("<I", hdr, 4, offset)  # little-endian offset (RL32=0x80 < RB32=0x80000000)
    hdr[32:36] = b"fmat"
    struct.pack_into("<I", hdr, 36, 0x1c)
    struct.pack_into("<I", hdr, 40, 2)
    struct.pack_into("<I", hdr, 48, 2304)
    struct.pack_into("<I", hdr, 60, 44100)
    return bytes(hdr) + mp3_raw


def fmt_mbt_bytes(data, indent="  "):
    parts = []
    for i in range(0, len(data), 16):
        chunk = data[i : i + 16]
        hex_str = "".join(f"\\x{b:02x}" for b in chunk)
        parts.append(f'{indent}b"{hex_str}"')
    return " +\n".join(parts)


def main():
    vectors = [
        # (key, filename, blob, checks: list of (suffix, map_spec, is_stream_copy))
        ("gxf_multi", "gxf_multi.gxf", build_gxf_pcm16_ac3(), [
            ("pcm16", "0:a:0", False, None),
            ("pcm24", "0:a:1", False, None),
            ("ac3",   "0:a:2", True, None),
        ]),
        ("lxf_s16", "lxf_s16.lxf", build_lxf(1, 16, 4, 64), [("pcm", "0:a:0", False, None)]),
        ("lxf_s24", "lxf_s24.lxf", build_lxf(0, 24, 2, 48), [("pcm", "0:a:0", False, None)]),
        ("lxf_s32", "lxf_s32.lxf", build_lxf(1, 32, 2, 48), [("pcm", "0:a:0", False, None)]),
        ("genh_psx", "genh_psx.genh", build_genh_psx_stereo(), [("pcm", "0:a:0", False, None)]),
        ("genh_thp", "genh_thp.genh", build_genh_thp_type1(), [("pcm", "0:a:0", False, 224)]),
        ("genh_pcm16be", "genh_pcm16be.genh", build_genh_pcm16be_planar(), [("pcm", "0:a:0", False, None)]),
        ("genh_imawav", "genh_imawav.genh", build_genh_ima_wav(), [("pcm", "0:a:0", False, None)]),
        ("aix_dual", "aix_dual.aix", build_aix_dual_adx(), [
            ("st0", "0:a:0", False, None),
            ("st1", "0:a:1", False, None),
        ]),
        ("ads_psx", "ads_psx.ads", build_ads_psx_stereo(), [("pcm", "0:a:0", False, None)]),
        ("ads_pcm16", "ads_pcm16.ads", build_ads_pcm16_planar(), [("pcm", "0:a:0", False, None)]),
        ("vpk_psx", "vpk_psx.vpk", build_vpk_psx_stereo(), [("pcm", "0:a:0", False, None)]),
        ("vpk_partial", "vpk_partial.vpk", build_vpk_psx_partial(), [("stream", "0:a:0", True, None)]),
        ("svag_psx", "svag_psx.svag", build_svag_psx_stereo(), [("pcm", "0:a:0", False, None)]),
        ("xvag_be_psx", "xvag_be_psx.xvag", build_xvag_be_psx(), [("pcm", "0:a:0", False, None)]),
        ("xvag_le_mp3", "xvag_le_mp3.xvag", build_xvag_le_mp3(), [("stream", "0:a:0", True, None)]),
    ]

    lines = [
        "///|",
        "/// Auto-generated by scripts/emit_containers_batch7_vectors.py",
        "/// Reference PCM / stream-copy MD5s produced by Docker ffmpeg-903-ref:n9.0.3.",
        "",
    ]

    for key, fname, blob, checks in vectors:
        full_path = os.path.join(OUT_DIR, fname)
        with open(full_path, "wb") as f:
            f.write(blob)
        probe_out = docker_ffprobe(fname)
        lines.append("///|")
        lines.append(f"fn vec_{key}() -> Bytes {{")
        lines.append(fmt_mbt_bytes(blob))
        lines.append("}")
        lines.append("")
        for suf, map_spec, is_copy, trim_bytes in checks:
            if is_copy:
                raw, md5 = ref_copy_stream_md5(fname, map_spec)
                if trim_bytes is not None:
                    raw = raw[:trim_bytes]
                    md5 = hashlib.md5(raw).hexdigest()
                print(f"{key:16s} [{suf:6s}] len={len(blob):5d} stream_bytes={len(raw):5d} stream_md5={md5} probe={probe_out}")
                lines.append("///|")
                lines.append(f'fn ref_stream_md5_{key}_{suf}() -> String {{ "{md5}" }}')
                lines.append("")
            else:
                raw, md5 = ref_decode_s16le(fname, map_spec)
                if trim_bytes is not None:
                    raw = raw[:trim_bytes]
                    md5 = hashlib.md5(raw).hexdigest()
                print(f"{key:16s} [{suf:6s}] len={len(blob):5d} pcm_bytes={len(raw):5d} md5={md5} probe={probe_out}")
                lines.append("///|")
                lines.append(f'fn ref_md5_{key}_{suf}() -> String {{ "{md5}" }}')
                lines.append("")

    with open(MBT_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print(f"Wrote {MBT_OUT}")


if __name__ == "__main__":
    main()
