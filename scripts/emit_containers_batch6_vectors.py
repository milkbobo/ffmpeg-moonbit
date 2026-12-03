"""Generate and verify FFmpeg 9.0.3 reference vectors for batch-6 audio containers:
DTS-HD (.dtshd), Flash SWF (.swf, FWS & CWS), EPAF (.paf/.fap), PVF (.pvf),
and MIDI Sample Dump Standard (.sds).
"""
import hashlib
import math
import os
import struct
import subprocess
import tempfile
import zlib

OUT_DIR = os.path.join(tempfile.gettempdir(), "batch6_audio_vectors")
os.makedirs(OUT_DIR, exist_ok=True)
MBT_OUT = r"D:\project\FFmpeg-n9.0.2\moonbit\libavformat\containers_batch6_vectors_test.mbt"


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
        "-show_entries", "format=format_name:stream=codec_name,sample_rate,channels",
        "-of", "compact=p=0:nk=1",
        f"/work/{path_in_work}",
    ]
    r = subprocess.run(cmd, capture_output=True, text=True, env=env)
    if r.returncode != 0:
        raise RuntimeError(f"ffprobe failed ({path_in_work}): {r.stderr}")
    return r.stdout.strip()


def ref_decode_s16le(filename, extra_in=None):
    out_raw = filename + ".s16le"
    args = []
    if extra_in:
        args += extra_in
    args += ["-i", f"/work/{filename}", "-f", "s16le", "-acodec", "pcm_s16le", f"/work/{out_raw}"]
    docker_ffmpeg(args)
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


def build_dtshd_stereo():
    # Generate a tiny 48kHz stereo DTS core stream with FFmpeg 9.0.3
    dts_name = "src_core.dts"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=48000:duration=0.04",
        "-ac", "2", "-c:a", "dca", "-strict", "-2", "-b:a", "384k",
        "-f", "dts", f"/work/{dts_name}",
    ])
    with open(os.path.join(OUT_DIR, dts_name), "rb") as f:
        dts_core = f.read()

    # Build standard DTS-HD container: DTSHDHDR + FILEINFO + AUPR_HDR + STRMDATA
    def chunk(tag, payload):
        return tag + struct.pack(">Q", len(payload)) + payload

    # DTSHDHDR: 8-byte header payload
    hdr = chunk(b"DTSHDHDR", b"\x00\x00\x00\x01\x00\x00\x00\x00")
    info = chunk(b"FILEINFO", b"MoonBit DTS-HD test\x00")
    # AUPR_HDR (21 bytes):
    # [0..3] flags/ver, [3..6] 24-bit sr=48000, [6..10] num_frames=4,
    # [10..12] samples_per_frame=512, [12..17] 40-bit orig_nb_samples=2048,
    # [17..19] ch_mask=0x0002 (L/R stereo -> 2 ch), [19..21] initial_padding=0
    sr = 48000
    aupr_payload = bytearray()
    aupr_payload += b"\x00\x00\x00"
    aupr_payload += bytes([(sr >> 16) & 0xff, (sr >> 8) & 0xff, sr & 0xff])
    aupr_payload += struct.pack(">IH", 4, 512)
    orig = 2048
    aupr_payload += struct.pack(">IB", orig >> 8, orig & 0xff)
    aupr_payload += struct.pack(">HH", 0x0002, 0)
    aupr = chunk(b"AUPR-HDR", bytes(aupr_payload))
    strm = chunk(b"STRMDATA", dts_core)
    return hdr + info + aupr + strm


def build_swf_fws_mp3():
    # Use FFmpeg 9.0.3 native swf muxer with MP3 (44100 Hz stereo)
    name = "ref_fws_mp3.swf"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=44100:duration=0.08",
        "-ac", "2", "-c:a", "libmp3lame", "-b:a", "128k",
        "-f", "swf", f"/work/{name}",
    ])
    with open(os.path.join(OUT_DIR, name), "rb") as f:
        return f.read()


def swf_rect_bytes(xmax, ymax):
    # xmin=0, ymin=0
    nbits = max(xmax.bit_length(), ymax.bit_length()) + 1
    bits = []
    for val, width in [(nbits, 5), (0, nbits), (xmax, nbits), (0, nbits), (ymax, nbits)]:
        for i in range(width - 1, -1, -1):
            bits.append((val >> i) & 1)
    while len(bits) % 8 != 0:
        bits.append(0)
    out = bytearray()
    for i in range(0, len(bits), 8):
        b = 0
        for j in range(8):
            b = (b << 1) | bits[i + j]
        out.append(b)
    return bytes(out)


def swf_tag(tag_id, payload, force_long=False):
    if force_long or len(payload) >= 0x3f:
        return struct.pack("<HI", (tag_id << 6) | 0x3f, len(payload)) + payload
    return struct.pack("<H", (tag_id << 6) | len(payload)) + payload


def build_swf_cws_pcm16():
    # Compressed SWF (CWS) with SoundStreamHead2 + 2 SoundStreamBlock of PCM_S16LE 22050Hz mono
    samples = sine_s16(128, 1, 22050, 520.0)
    pcm = struct.pack("<" + "h" * len(samples), *samples)
    body = bytearray()
    body += swf_rect_bytes(320 * 20, 200 * 20)
    body += struct.pack("<HH", 10 * 256, 2)  # 10 fps, 2 frames
    # SoundStreamHead2 (45): playback_flags, stream_flags, avg_samples_per_frame
    # codec=3 (PCM LE), sr_code=2 (22050), 16-bit=1, mono=0 => (3<<4)|(2<<2)|(1<<1)|0 = 0x3a
    flags = (3 << 4) | (2 << 2) | (1 << 1) | 0
    body += swf_tag(45, struct.pack("<BBH", flags, flags, 64))
    body += swf_tag(19, pcm[:128], force_long=True)
    body += swf_tag(1, b"")
    body += swf_tag(19, pcm[128:], force_long=True)
    body += swf_tag(1, b"")
    # Pad body past FFmpeg swfdec's 4096-byte ZBUF_SIZE so its first inflate()
    # call returns Z_OK rather than hitting Z_STREAM_END on the first refill.
    body += swf_tag(77, b"\x00" * 4200, force_long=True)
    body += swf_tag(0, b"")
    uncomp_len = 8 + len(body)
    comp = zlib.compress(bytes(body))
    return b"CWS\x06" + struct.pack("<I", uncomp_len) + comp


def build_swf_definesound_pcm8():
    # Uncompressed SWF with DefineSound PCM_U8 11025Hz stereo
    samples = [((s + 32768) >> 8) for s in sine_s16(64, 2, 11025, 330.0)]
    payload = bytes(samples)
    body = bytearray()
    body += swf_rect_bytes(160 * 20, 120 * 20)
    body += struct.pack("<HH", 10 * 256, 1)
    # DefineSound (14): ch_id(u16)=1, info(u8): codec=3, sr_code=1 (11025), 8-bit=0, stereo=1
    # => (3<<4)|(1<<2)|(0<<1)|1 = 0x35, sample_count=64
    info = (3 << 4) | (1 << 2) | 0 | 1
    body += swf_tag(14, struct.pack("<HBI", 1, info, 64) + payload, force_long=True)
    body += swf_tag(1, b"")
    body += swf_tag(0, b"")
    return b"FWS\x04" + struct.pack("<I", 8 + len(body)) + bytes(body)


def build_swf_definesound_adpcm():
    # Encode ADPCM_SWF via FFmpeg into FLV and extract raw ADPCM_SWF packet
    flv_name = "src_adpcm_swf.flv"
    docker_ffmpeg([
        "-f", "lavfi", "-i", "sine=frequency=440:sample_rate=22050:duration=0.03",
        "-ac", "1", "-c:a", "adpcm_swf", "-f", "flv", f"/work/{flv_name}",
    ])
    with open(os.path.join(OUT_DIR, flv_name), "rb") as f:
        flv = f.read()
    # Parse FLV tags to extract first audio tag payload (skip 1B FLV audio header)
    pos = 9 + 4  # FLV header + PrevTagSize0
    adpcm_pkt = b""
    while pos + 11 <= len(flv):
        tag_type = flv[pos]
        data_size = (flv[pos + 1] << 16) | (flv[pos + 2] << 8) | flv[pos + 3]
        tag_data = flv[pos + 11 : pos + 11 + data_size]
        if tag_type == 8 and len(tag_data) > 1:
            adpcm_pkt = tag_data[1:]
            break
        pos += 11 + data_size + 4
    if not adpcm_pkt:
        raise RuntimeError("failed to extract adpcm_swf packet from flv")
    body = bytearray()
    body += swf_rect_bytes(160 * 20, 120 * 20)
    body += struct.pack("<HH", 10 * 256, 1)
    # DefineSound (14): codec=1 (ADPCM_SWF), sr_code=2 (22050), 16-bit=1, mono=0 => 0x1a
    info = (1 << 4) | (2 << 2) | (1 << 1) | 0
    body += swf_tag(14, struct.pack("<HBI", 2, info, 661) + adpcm_pkt, force_long=True)
    body += swf_tag(1, b"")
    body += swf_tag(0, b"")
    return b"FWS\x04" + struct.pack("<I", 8 + len(body)) + bytes(body)


def build_epaf(le, codec_code, rate, ch, n_frames):
    hdr = bytearray(2048)
    if le:
        hdr[0:4] = b"fap "
        struct.pack_into("<IIIII", hdr, 4, 0, 1, rate, codec_code, ch)
    else:
        hdr[0:4] = b" paf"
        struct.pack_into("<II", hdr, 4, 0, 0)
        struct.pack_into(">III", hdr, 12, rate, codec_code, ch)
    samples = sine_s16(n_frames, ch, rate, 440.0)
    if codec_code == 0:
        fmt = ("<" if le else ">") + "h" * len(samples)
        pcm = struct.pack(fmt, *samples)
    else:
        pcm = struct.pack("b" * len(samples), *[max(-128, min(127, s >> 8)) for s in samples])
    return bytes(hdr) + pcm


def build_pvf(ch, rate, bps, n_frames):
    hdr = f"PVF1\n{ch} {rate} {bps}\n".encode("ascii")
    samples = sine_s16(n_frames, ch, rate, 500.0)
    if bps == 16:
        pcm = struct.pack(">" + "h" * len(samples), *samples)
    elif bps == 32:
        pcm = struct.pack(">" + "i" * len(samples), *[s << 16 for s in samples])
    else:
        pcm = struct.pack("b" * len(samples), *[max(-128, min(127, s >> 8)) for s in samples])
    return hdr + pcm


def build_sds(bit_depth, rate, n_pkts):
    # MIDI Sample Dump Standard header (21 bytes) + n_pkts * 127 bytes
    period_ns = 1000000000 // rate
    p0 = period_ns & 0x7f
    p1 = (period_ns >> 7) & 0x7f
    p2 = (period_ns >> 14) & 0x7f
    hdr = bytearray(21)
    hdr[0:4] = b"\xF0\x7E\x00\x01"
    hdr[4:6] = b"\x00\x00"  # sample number
    hdr[6] = bit_depth
    hdr[7] = p0
    hdr[8] = p1
    hdr[9] = p2
    hdr[20] = 0xF7

    out = bytearray(hdr)
    bytes_per_sample = 2 if bit_depth < 14 else (3 if bit_depth < 21 else 4)
    samples_per_pkt = 120 // bytes_per_sample
    total_samples = samples_per_pkt * n_pkts
    s16s = sine_s16(total_samples, 1, rate, 440.0)
    idx = 0
    for pkt_no in range(n_pkts):
        pkt = bytearray(127)
        pkt[0:5] = bytes([0xF0, 0x7E, 0x00, 0x02, pkt_no & 0x7f])
        off = 5
        for _ in range(samples_per_pkt):
            u = (s16s[idx] + 32768) << 16  # 32-bit unsigned
            idx += 1
            if bytes_per_sample == 2:
                pkt[off] = (u >> 25) & 0x7f
                pkt[off + 1] = (u >> 18) & 0x7f
                off += 2
            elif bytes_per_sample == 3:
                pkt[off] = (u >> 25) & 0x7f
                pkt[off + 1] = (u >> 18) & 0x7f
                pkt[off + 2] = (u >> 11) & 0x7f
                off += 3
            else:
                pkt[off] = (u >> 25) & 0x7f
                pkt[off + 1] = (u >> 18) & 0x7f
                pkt[off + 2] = (u >> 11) & 0x7f
                pkt[off + 3] = (u >> 4) & 0x7f
                off += 4
        chk = 0
        for b in pkt[1:125]:
            chk ^= b
        pkt[125] = chk & 0x7f
        pkt[126] = 0xF7
        out += pkt
    return bytes(out)


def fmt_mbt_bytes(data, indent="  "):
    parts = []
    for i in range(0, len(data), 16):
        chunk = data[i : i + 16]
        hex_str = "".join(f"\\x{b:02x}" for b in chunk)
        parts.append(f'{indent}b"{hex_str}"')
    return " +\n".join(parts)


def ref_copy_stream_md5(filename):
    out_raw = filename + ".stream"
    docker_ffmpeg([
        "-i", f"/work/{filename}",
        "-map", "0:a", "-c:a", "copy", "-f", "data",
        f"/work/{out_raw}",
    ])
    with open(os.path.join(OUT_DIR, out_raw), "rb") as f:
        raw = f.read()
    return raw, hashlib.md5(raw).hexdigest()


def main():
    vectors = [
        ("dtshd_stereo", "dtshd_stereo.dtshd", build_dtshd_stereo(), None, True),
        ("swf_fws_mp3", "swf_fws_mp3.swf", build_swf_fws_mp3(), None, True),
        ("swf_cws_pcm16", "swf_cws_pcm16.swf", build_swf_cws_pcm16(), None, False),
        ("swf_definesound_pcm8", "swf_definesound_pcm8.swf", build_swf_definesound_pcm8(), None, False),
        ("swf_definesound_adpcm", "swf_definesound_adpcm.swf", build_swf_definesound_adpcm(), None, False),
        ("epaf_le_s16", "epaf_le_s16.fap", build_epaf(True, 0, 44100, 2, 48), None, False),
        ("epaf_be_s16", "epaf_be_s16.paf", build_epaf(False, 0, 22050, 1, 64), None, False),
        ("epaf_s8", "epaf_s8.fap", build_epaf(True, 2, 16000, 1, 64), None, False),
        ("pvf_s16be", "pvf_s16be.pvf", build_pvf(2, 24000, 16, 48), None, False),
        ("pvf_s32be", "pvf_s32be.pvf", build_pvf(1, 48000, 32, 48), None, False),
        ("sds_12bit", "sds_12bit.sds", build_sds(12, 22050, 2), None, False),
        ("sds_16bit", "sds_16bit.sds", build_sds(16, 44100, 2), None, False),
        ("sds_24bit", "sds_24bit.sds", build_sds(24, 48000, 2), None, False),
    ]

    lines = [
        "///|",
        "/// Auto-generated by scripts/emit_containers_batch6_vectors.py",
        "/// Reference PCM / stream-copy MD5s produced by Docker ffmpeg-903-ref:n9.0.3.",
        "",
    ]

    for key, fname, blob, extra, stream_copy in vectors:
        full_path = os.path.join(OUT_DIR, fname)
        with open(full_path, "wb") as f:
            f.write(blob)
        probe_out = docker_ffprobe(fname)
        lines.append("///|")
        lines.append(f"fn vec_{key}() -> Bytes {{")
        lines.append(fmt_mbt_bytes(blob))
        lines.append("}")
        lines.append("")
        if stream_copy:
            sraw, smd5 = ref_copy_stream_md5(fname)
            print(f"{key:24s} len={len(blob):6d} stream_bytes={len(sraw):6d} stream_md5={smd5} probe={probe_out}")
            lines.append("///|")
            lines.append(f'fn ref_stream_md5_{key}() -> String {{ "{smd5}" }}')
            lines.append("")
        else:
            raw, md5 = ref_decode_s16le(fname, extra)
            print(f"{key:24s} len={len(blob):6d} pcm_bytes={len(raw):6d} md5={md5} probe={probe_out}")
            lines.append("///|")
            lines.append(f'fn ref_md5_{key}() -> String {{ "{md5}" }}')
            lines.append("")

    with open(MBT_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))
    print(f"Wrote {MBT_OUT}")


if __name__ == "__main__":
    main()
