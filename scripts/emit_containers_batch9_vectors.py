"""Generate and verify FFmpeg 9.0.3 reference vectors for batch-9 audio containers:
Audible AA (.aa, TEA16 MP3 & SIPR), NuppelVideo/MythTV (.nuv), SGI Movie (.mv v2/v3),
Westwood VQA (.vqa SND0/SND1/SND2), Beam SIFF (.son/.vb SOUN/VBV1),
Sega Dreamcast STR (.str), Eurocom MUSX (.musx), and Argonaut CVG (.cvg demux+mux).
"""
import hashlib
import math
import os
import struct
import subprocess
import tempfile

OUT_DIR = os.path.join(tempfile.gettempdir(), "batch9_audio_vectors")
os.makedirs(OUT_DIR, exist_ok=True)
MBT_OUT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\containers_batch9_vectors_test.mbt"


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
    b = bytearray(16)
    b[0] = ((filt & 0x0f) << 4) | (shift & 0x0f)
    b[1] = 0
    x = (seed * 2654435761) & 0xffffffff
    for i in range(2, 16):
        x = (x * 1664525 + 1013904223) & 0xffffffff
        b[i] = (x >> 16) & 0xff
    return bytes(b)


# ---------------------------------------------------------------------------
# 1. Audible AA (aadec.c) - TEA16 encrypt/decrypt, MP3 (mp332) & SIPR (acelp16)
# ---------------------------------------------------------------------------

AA_FIXED_KEY = bytes.fromhex("77214d4b196a87cd520045fd2a51d673")


def tea16_encrypt_blocks(key, data):
    k0, k1, k2, k3 = struct.unpack(">4I", key)
    delta = 0x9E3779B9
    out = bytearray(data)
    n_blocks = len(out) // 8
    for b in range(n_blocks):
        v0, v1 = struct.unpack_from(">2I", out, b * 8)
        s = 0
        for _ in range(8):
            s = (s + delta) & 0xffffffff
            v0 = (v0 + ((((v1 << 4) + k0) ^ (v1 + s) ^ ((v1 >> 5) + k1)) & 0xffffffff)) & 0xffffffff
            v1 = (v1 + ((((v0 << 4) + k2) ^ (v0 + s) ^ ((v0 >> 5) + k3)) & 0xffffffff)) & 0xffffffff
        struct.pack_into(">2I", out, b * 8, v0, v1)
    return bytes(out)


def build_aa_file(codec_name, chapters_plain, seed=12345, header_key_parts=(0x11223344, 0x55667788, 0x99aabbcc, 0xddeeff00)):
    # Derive file_key matching aadec.c:158-166
    buf = b"".join(struct.pack(">I", (seed + i) & 0xffffffff) for i in range(6))
    enc_buf = tea16_encrypt_blocks(AA_FIXED_KEY, buf)
    hk_bytes = struct.pack(">4I", *header_key_parts)
    file_key = bytes(enc_buf[2 + i] ^ hk_bytes[i] for i in range(16))

    second_size = {"mp332": 3982, "acelp16": 2000, "acelp85": 1045}[codec_name]

    # Encrypt chapters (each chapter has 8B header: size + offset, then encrypted blocks)
    content = bytearray()
    for ch in chapters_plain:
        enc_ch = bytearray()
        pos = 0
        while pos < len(ch):
            blk = ch[pos : pos + second_size]
            enc_ch += tea16_encrypt_blocks(file_key, blk)
            pos += len(blk)
        content += struct.pack(">II", len(enc_ch), 0)
        content += enc_ch

    # Build dictionary
    hk_str = " ".join(str(x) for x in header_key_parts)
    pairs = [
        ("codec", codec_name),
        ("HeaderSeed", str(seed)),
        ("HeaderKey", hk_str),
        ("title", "MoonBit Book"),
        ("author", "FFmpeg 9.0.3"),
    ]
    dict_blob = bytearray()
    dict_blob += struct.pack(">I", len(pairs))
    for k, v in pairs:
        kb = k.encode("ascii")
        vb = v.encode("ascii")
        dict_blob += struct.pack(">BII", 0, len(kb), len(vb)) + kb + vb

    # Header: 16B + 2*12B TOC + 24B term + dict_blob
    toc_size = 2
    audio_offset = 16 + toc_size * 12 + 24 + len(dict_blob)
    total_size = audio_offset + len(content)
    hdr = bytearray()
    hdr += struct.pack(">IIII", total_size, 1469084982, toc_size, 0)
    # TOC entry 0 (metadata placeholder), entry 1 (audio)
    hdr += struct.pack(">III", 0, 16 + toc_size * 12 + 24, len(dict_blob))
    hdr += struct.pack(">III", 1, audio_offset, len(content))
    hdr += b"\x00" * 24
    return bytes(hdr) + bytes(dict_blob) + bytes(content)


def build_aa_mp3():
    mp3_name = "src_aa.mp3"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=0.12",
        "-ac", "1", "-c:a", "libmp3lame", "-b:a", "32k",
        "-write_xing", "0", "-id3v2_version", "0",
        "-f", "mp3", f"/work/{mp3_name}",
    ])
    with open(os.path.join(OUT_DIR, mp3_name), "rb") as f:
        mp3_raw = f.read()
    # Split into 2 chapters (first chapter unaligned to 8 bytes to test trailing unencrypted bytes!)
    split = (len(mp3_raw) // 2) | 3
    return build_aa_file("mp332", [mp3_raw[:split], mp3_raw[split:]], seed=98765)


def build_aa_sipr():
    # 4 deterministic 20-byte SIPR 16kHz frames (80 bytes total)
    sipr_frames = bytearray()
    x = 0x12345678
    for _ in range(4 * 20):
        x = (x * 1664525 + 1013904223) & 0xffffffff
        sipr_frames.append((x >> 16) & 0xff)
    return build_aa_file("acelp16", [bytes(sipr_frames)], seed=54321)


# ---------------------------------------------------------------------------
# 2. NuppelVideo / MythTV NUV (nuv.c)
# ---------------------------------------------------------------------------

def build_nuv_pcm():
    hdr = bytearray(72)
    hdr[0:12] = b"NuppelVideo\x00"
    hdr[12:17] = b"0.05\x00"
    struct.pack_into("<II", hdr, 20, 16, 16)
    struct.pack_into("<d", hdr, 40, 1.0)
    struct.pack_into("<d", hdr, 48, 25.0)
    struct.pack_into("<ii", hdr, 56, 0, 2)  # v_packs=0, a_packs=2

    pcm1 = sine_s16(32, 2, 44100, 440.0)
    pcm2 = sine_s16(32, 2, 44100, 660.0)
    b1 = struct.pack(f"<{len(pcm1)}h", *pcm1)
    b2 = struct.pack(f"<{len(pcm2)}h", *pcm2)
    pkt1 = struct.pack("<BBBBII", ord("A"), 0, 0, 0, 0, len(b1)) + b1
    pkt2 = struct.pack("<BBBBII", ord("A"), 0, 0, 0, 10, len(b2)) + b2
    return bytes(hdr) + pkt1 + pkt2


def build_nuv_mythtv_mp3():
    mp3_name = "src_nuv.mp3"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=520:sample_rate=44100:duration=0.06",
        "-ac", "2", "-c:a", "libmp3lame", "-b:a", "128k",
        "-write_xing", "0", "-id3v2_version", "0",
        "-f", "mp3", f"/work/{mp3_name}",
    ])
    with open(os.path.join(OUT_DIR, mp3_name), "rb") as f:
        mp3_raw = f.read()

    hdr = bytearray(72)
    hdr[0:12] = b"MythTVVideo\x00"
    hdr[12:17] = b"0.07\x00"
    struct.pack_into("<II", hdr, 20, 16, 16)
    struct.pack_into("<d", hdr, 40, 1.0)
    struct.pack_into("<d", hdr, 48, 25.0)
    struct.pack_into("<ii", hdr, 56, 0, 1)  # audio only + MythTV 'X' extended header

    x_body = bytearray(512)
    struct.pack_into("<I", x_body, 0, 1)         # version
    x_body[4:8] = b"RJPG"                        # vtag
    x_body[8:12] = b"LAME"                       # atag = MP3
    struct.pack_into("<III", x_body, 12, 44100, 16, 2)
    x_pkt = struct.pack("<BBBBII", ord("X"), 0, 0, 0, 0, 512) + bytes(x_body)
    a_pkt = struct.pack("<BBBBII", ord("A"), 0, 0, 0, 0, len(mp3_raw)) + mp3_raw
    return bytes(hdr) + x_pkt + a_pkt


# ---------------------------------------------------------------------------
# 3. Silicon Graphics Movie MV (mvdec.c) - v2 & v3
# ---------------------------------------------------------------------------

def build_mv_v2():
    # 2 frames of 16x16 rawvideo + 32 stereo pcm_s16be samples per frame
    pcm_all = sine_s16(64, 2, 22050, 440.0)
    a0 = struct.pack(">64h", *pcm_all[:64])
    a1 = struct.pack(">64h", *pcm_all[64:])
    v0 = b"\x00" * 16
    v1 = b"\x11" * 16

    hdr = bytearray(0x250)
    hdr[0:4] = b"MOVI"
    struct.pack_into(">H", hdr, 4, 2)            # version 2
    struct.pack_into(">d", hdr, 16, 15.0)        # fps
    struct.pack_into(">H", hdr, 24, 1)           # MOVIE_SOUND
    struct.pack_into(">IIII", hdr, 28, 2, 2, 16, 16)  # nb_frames=2, comp=2(rawvideo), 16x16
    # audio metadata at offset 56
    struct.pack_into(">IIII", hdr, 56, 22050, 2, 401, 2)  # sr=22050, bps=2, SIGNED(401), ch=2
    title = b"SGI Demo"
    comment = b"FFmpeg 9.0.3 MV2"
    hdr[80 : 80 + len(title)] = title
    hdr[0x80 + 80 : 0x80 + 80 + len(comment)] = comment

    data_off = 0x250 + 2 * 20
    pos0 = data_off
    pos1 = pos0 + len(a0) + len(v0)
    idx = struct.pack(">IIIII", pos0, len(a0), len(v0), 0, 0)
    idx += struct.pack(">IIIII", pos1, len(a1), len(v1), 0, 0)
    return bytes(hdr) + idx + a0 + v0 + a1 + v1


def mv3_var_table(pairs):
    out = bytearray()
    out += struct.pack(">III", 0, len(pairs), 0)
    for k, v in pairs:
        kb = k.encode("ascii").ljust(16, b"\x00")[:16]
        vb = v.encode("ascii") + b"\x00"
        out += kb + struct.pack(">I", len(vb)) + vb
    return bytes(out)


def build_mv_v3():
    pcm = sine_s16(48, 1, 16000, 500.0)
    a0 = struct.pack(">24h", *pcm[:24])
    a1 = struct.pack(">24h", *pcm[24:])
    gt = mv3_var_table([("__NUM_I_TRACKS", "0"), ("__NUM_A_TRACKS", "1"), ("TITLE", "MV3 Tone")])
    at = mv3_var_table([
        ("__DIR_COUNT", "2"),
        ("AUDIO_FORMAT", "401"),
        ("COMPRESSION", "100"),
        ("NUM_CHANNELS", "1"),
        ("SAMPLE_RATE", "16000"),
        ("SAMPLE_WIDTH", "2"),
    ])
    prefix = b"MOVI" + struct.pack(">HHI", 0, 3, 0) + gt + at
    data_off = len(prefix) + 2 * 16
    idx = struct.pack(">IIII", data_off, len(a0), 0, 0)
    idx += struct.pack(">IIII", data_off + len(a0), len(a1), 0, 0)
    return prefix + idx + a0 + a1


# ---------------------------------------------------------------------------
# 4. Westwood Studios VQA (westwood_vqa.c) - SND0 (pcm_s16le), SND1 (ws_snd1), SND2 (adpcm_ima_ws)
# ---------------------------------------------------------------------------

def build_wsvqa(snd_tag, payload_chunks, channels=1, bps=16, sr=22050, version=2):
    vqa_hdr = bytearray(0x2a)
    struct.pack_into("<HHHHH", vqa_hdr, 0, version, 0, 1, 16, 16)
    vqa_hdr[10] = 4   # block_w
    vqa_hdr[11] = 2   # block_h
    vqa_hdr[12] = 15  # fps
    vqa_hdr[13] = 8   # groupsize
    struct.pack_into("<HBB", vqa_hdr, 24, sr, channels, bps)

    body = bytearray()
    body += b"VQHD" + struct.pack(">I", len(vqa_hdr)) + bytes(vqa_hdr)
    body += b"FINF" + struct.pack(">I", 4) + b"\x00\x00\x00\x00"
    for p in payload_chunks:
        body += snd_tag + struct.pack(">I", len(p)) + p
        if len(p) & 1:
            body.append(0)
    # Minimal dummy VQFR chunk
    body += b"VQFR" + struct.pack(">I", 4) + b"\x00\x00\x00\x00"
    return b"FORM" + struct.pack(">I", 4 + len(body)) + b"WVQA" + bytes(body)


def build_wsvqa_snd0():
    pcm = sine_s16(64, 1, 22050, 440.0)
    raw = struct.pack(f"<{len(pcm)}h", *pcm)
    return build_wsvqa(b"SND0", [raw[:64], raw[64:]], channels=1, bps=16, sr=22050, version=2)


def build_wsvqa_snd1():
    # SND1 packet: LE16(out_size) + LE16(in_size) + raw/compressed ws_snd1 data.
    # When out_size == in_size, ws_snd1 copies raw unsigned 8-bit PCM verbatim; also test RLE/ADPCM packet:
    # Mode 2 (code=2, count=5 -> raw 6 bytes) + Mode 3 (code=3, count=10 -> repeat 11 times)
    # Simpler: build 2 chunks: 1 verbatim (out==in) + 1 real compressed mode-1/mode-2 stream
    raw_u8 = bytes(max(0, min(255, int(round(128 + 80 * math.sin(2 * math.pi * 440 * i / 22050))))) for i in range(32))
    pkt0 = struct.pack("<HH", len(raw_u8), len(raw_u8)) + raw_u8
    # Compressed ws_snd1: header byte (code=2 << 6 | 5) = 0x85 -> 6 literal bytes,
    # then (code=3 << 6 | 9) = 0xc9 -> repeat last sample 10 times => 16 output samples from 8 input bytes
    comp = bytes([0x85, 100, 120, 150, 180, 160, 140, 0xc9])
    pkt1 = struct.pack("<HH", 16, len(comp)) + comp
    return build_wsvqa(b"SND1", [pkt0, pkt1], channels=1, bps=8, sr=22050, version=1)


def build_wsvqa_snd2():
    # SND2: stereo ADPCM_IMA_WS (v2), 2 chunks of 32 bytes (= 32 samples/ch each)
    c0 = bytes(((i * 37 + 13) & 0xff) for i in range(32))
    c1 = bytes(((i * 53 + 29) & 0xff) for i in range(32))
    return build_wsvqa(b"SND2", [c0, c1], channels=2, bps=16, sr=22050, version=2)


# ---------------------------------------------------------------------------
# 5. Beam Software SIFF (siff.c) - SOUN & VBV1
# ---------------------------------------------------------------------------

def build_siff_soun():
    pcm = bytes(max(0, min(255, int(round(128 + 90 * math.sin(2 * math.pi * 440 * i / 11025))))) for i in range(64))
    body = b"SHDR" + struct.pack(">I", 8) + struct.pack("<IHH", 0, 11025, 8)
    body += b"BODY" + struct.pack(">I", len(pcm)) + pcm
    return b"SIFF" + struct.pack(">I", 4 + len(body)) + b"SOUN" + body


def build_siff_vbv1():
    a0 = bytes(max(0, min(255, int(round(128 + 80 * math.sin(2 * math.pi * 440 * i / 11025))))) for i in range(32))
    a1 = bytes(max(0, min(255, int(round(128 + 80 * math.sin(2 * math.pi * 660 * i / 11025))))) for i in range(32))
    v0 = b"\x01\x02\x03\x04"
    v1 = b"\x05\x06\x07\x08"

    def vb_frame(audio, video):
        # flags = VB_HAS_AUDIO(0x04) | VB_HAS_VIDEO(0x08)
        sndsize = len(audio) + 4
        inner = struct.pack("<H", 0x000c) + struct.pack("<I", sndsize) + audio + video
        return struct.pack("<I", len(inner) + 4) + inner

    vbhd = struct.pack("<HHH I HHH", 1, 16, 16, 0, 2, 8, 11025) + b"\x00" * 16
    frames_blob = vb_frame(a0, v0) + vb_frame(a1, v1)
    body = b"VBHD" + struct.pack(">I", 32) + vbhd + b"BODY" + struct.pack(">I", len(frames_blob)) + frames_blob
    return b"SIFF" + struct.pack(">I", 4 + len(body)) + b"VBV1" + body


# ---------------------------------------------------------------------------
# 6. Sega Dreamcast STR (dcstr.c) - 4ch (2 x 2) pcm_s16le_planar
# ---------------------------------------------------------------------------

def build_dcstr_pcm():
    hdr = bytearray(0x800)
    # base_ch=2, sr=22050, codec=16(pcm_s16le_planar), align=32 (16 samples/ch/block), unk=0, dur=32, mult=2 => 4ch
    struct.pack_into("<IIIIIII", hdr, 0, 2, 22050, 16, 32, 0, 32, 2)
    hdr[213 : 213 + 11] = b"Sega Stream"
    inter = sine_s16(32, 4, 22050, 440.0)
    body = bytearray()
    for blk in range(2):
        base = blk * 16
        for ch in range(4):
            for i in range(16):
                body += struct.pack("<h", inter[(base + i) * 4 + ch])
    return bytes(hdr) + bytes(body)


# ---------------------------------------------------------------------------
# 7. Eurocom MUSX (musx.c) - v10 PS2_ stereo adpcm_psx
# ---------------------------------------------------------------------------

def build_musx_ps2():
    hdr = bytearray(0x800)
    hdr[0:4] = b"MUSX"
    struct.pack_into("<I", hdr, 8, 10)  # version 10
    hdr[16:20] = b"PS2_"                # stereo adpcm_psx, 32000Hz, block_align = 0x80*2 = 256
    body = bytearray()
    # 1 full block: 8 PSX frames for ch0 (128B) + 8 PSX frames for ch1 (128B)
    for ch in range(2):
        for f in range(8):
            body += make_psx_frame(500 + ch * 10 + f, filt=2, shift=4)
    return bytes(hdr) + bytes(body)


# ---------------------------------------------------------------------------
# 8. Argonaut Games CVG (argo_cvg.c) - demux + mux round-trip vs FFmpeg
# ---------------------------------------------------------------------------

def build_argo_cvg():
    raw_psx = b"".join(make_psx_frame(600 + i, filt=1 + (i % 3), shift=4) for i in range(6))
    # Build via exact argo_cvg.c muxer rules (loop=1, reverb=1)
    size = len(raw_psx) + 8
    csum = (1 + 1 + sum(raw_psx) + (size & 0xff) + ((size >> 8) & 0xff) + ((size >> 16) & 0xff) + ((size >> 24) & 0xff)) & 0xffffffff
    cvg_blob = struct.pack("<III", size, 1, 1) + raw_psx + struct.pack("<I", csum)
    # Cross-check by remuxing through FFmpeg 9.0.3 `-f argo_cvg -loop 1 -reverb 1`
    in_path = os.path.join(OUT_DIR, "check_in.cvg")
    with open(in_path, "wb") as f:
        f.write(cvg_blob)
    docker_ffmpeg([
        "-i", "/work/check_in.cvg",
        "-c:a", "copy", "-loop", "1", "-reverb", "1",
        "-f", "argo_cvg", "/work/check_mux.cvg",
    ])
    with open(os.path.join(OUT_DIR, "check_mux.cvg"), "rb") as f:
        ff_muxed = f.read()
    assert ff_muxed == cvg_blob, f"argo_cvg mux mismatch: {len(ff_muxed)} vs {len(cvg_blob)}"
    return cvg_blob, raw_psx


def fmt_mbt_bytes(data, indent="  "):
    parts = []
    for i in range(0, len(data), 16):
        chunk = data[i : i + 16]
        hex_str = "".join(f"\\x{b:02x}" for b in chunk)
        parts.append(f'{indent}b"{hex_str}"')
    return " +\n".join(parts)


def main():
    cvg_blob, cvg_raw_psx = build_argo_cvg()
    vectors = [
        ("aa_mp3", "aa_mp3.aa", build_aa_mp3(), [
            ("mp3", "0:a:0", True),
        ]),
        ("aa_sipr", "aa_sipr.aa", build_aa_sipr(), [
            ("sipr", "0:a:0", True),
        ]),
        ("nuv_pcm", "nuv_pcm.nuv", build_nuv_pcm(), [
            ("pcm", "0:a:0", False),
        ]),
        ("nuv_mp3", "nuv_mp3.nuv", build_nuv_mythtv_mp3(), [
            ("mp3", "0:a:0", True),
        ]),
        ("mv_v2", "mv_v2.mv", build_mv_v2(), [
            ("pcm", "0:a:0", False),
        ]),
        ("mv_v3", "mv_v3.mv", build_mv_v3(), [
            ("pcm", "0:a:0", False),
        ]),
        ("wsvqa_snd0", "wsvqa_snd0.vqa", build_wsvqa_snd0(), [
            ("pcm", "0:a:0", False),
        ]),
        ("wsvqa_snd1", "wsvqa_snd1.vqa", build_wsvqa_snd1(), [
            ("pcm", "0:a:0", False),
        ]),
        ("wsvqa_snd2", "wsvqa_snd2.vqa", build_wsvqa_snd2(), [
            ("pcm", "0:a:0", False),
        ]),
        ("siff_soun", "siff_soun.son", build_siff_soun(), [
            ("pcm", "0:a:0", False),
        ]),
        ("siff_vbv1", "siff_vbv1.vb", build_siff_vbv1(), [
            ("pcm", "0:a:0", False),
        ]),
        ("dcstr_pcm", "dcstr_pcm.str", build_dcstr_pcm(), [
            ("pcm", "0:a:0", False),
        ]),
        ("musx_ps2", "musx_ps2.musx", build_musx_ps2(), [
            ("pcm", "0:a:0", False),
        ]),
        ("argo_cvg", "argo_cvg.cvg", cvg_blob, [
            ("pcm", "0:a:0", False),
        ]),
    ]

    lines = [
        "///|",
        "/// Auto-generated FFmpeg 9.0.3 reference vectors for batch-9 audio containers:",
        "/// Audible AA, NuppelVideo/MythTV NUV, SGI MV, Westwood VQA, Beam SIFF,",
        "/// Sega Dreamcast STR, Eurocom MUSX, and Argonaut CVG (demux + mux).",
        "",
        "///|",
        "fn vec_argo_cvg_raw_psx() -> Bytes {",
        fmt_mbt_bytes(cvg_raw_psx),
        "}",
        "",
    ]

    for key, fname, blob, checks in vectors:
        fpath = os.path.join(OUT_DIR, fname)
        with open(fpath, "wb") as f:
            f.write(blob)
        probe_info = docker_ffprobe(fname)
        print(f"[OK] {fname} ({len(blob)}B): {probe_info}")
        lines.append("///|")
        lines.append(f"fn vec_{key}() -> Bytes {{")
        lines.append(fmt_mbt_bytes(blob))
        lines.append("}")
        lines.append("")
        for suffix, map_spec, is_copy in checks:
            if is_copy:
                raw, md5 = ref_copy_stream_md5(fname, map_spec)
                fn_name = f"ref_stream_md5_{key}_{suffix}"
            else:
                raw, md5 = ref_decode_s16le(fname, map_spec)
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
