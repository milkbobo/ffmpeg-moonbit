"""Generate FFmpeg 9.0.3 verified BRSTM/BFSTM/BCSTM, FSB3/FSB4, MSF and VAG vectors."""
import hashlib
import os
import struct
import subprocess

REPO = r"D:\project\FFmpeg-n9.0.2\moonbit"
WORK = r"C:\Users\milkb\AppData\Local\Temp\game_audio_vectors"
OUT_MBT = os.path.join(REPO, "libavformat", "game_audio_vectors_test.mbt")


def make_thp_coeffs(le: bool) -> list[bytes]:
    # Two valid Nintendo DSP ADPCM coefficient tables (16 signed int16 each)
    c0 = [
        2048, 0,
        1800, -400,
        1500, -600,
        1024, -256,
        2400, -700,
        1200, -300,
        900, 100,
        512, -128,
    ]
    c1 = [
        1900, -100,
        1600, -500,
        1300, -450,
        1100, -200,
        2200, -650,
        1400, -350,
        800, 150,
        600, -150,
    ]
    fmt = "<16h" if le else ">16h"
    return [struct.pack(fmt, *c0), struct.pack(fmt, *c1)]


def make_thp_block_bytes(ch_seed: int, n_frames: int) -> bytes:
    out = bytearray()
    for f in range(n_frames):
        idx = (f + ch_seed) & 7
        exp = 3 + ((f + ch_seed) & 3)
        out.append((idx << 4) | exp)
        for j in range(7):
            n0 = ((f * 5 + j * 3 + ch_seed * 7) % 15) - 7
            n1 = ((f * 7 + j * 5 + ch_seed * 3 + 2) % 15) - 7
            out.append(((n0 & 0xF) << 4) | (n1 & 0xF))
    return bytes(out)


def make_psx_frames(ch_seed: int, n_frames: int) -> bytes:
    out = bytearray()
    for f in range(n_frames):
        flt = (f + ch_seed) % 5  # valid filter 0..4
        shift = 4 + ((f + ch_seed) & 3)
        out.append((flt << 4) | shift)
        out.append(0)  # flag = 0 (not silent)
        for j in range(14):
            n0 = ((f * 3 + j * 5 + ch_seed * 11) % 15) - 7
            n1 = ((f * 7 + j * 3 + ch_seed * 5 + 1) % 15) - 7
            out.append((n0 & 0xF) | ((n1 & 0xF) << 4))
    return bytes(out)


def build_brstm_thp_stereo() -> bytes:
    # Big-endian BRSTM, 2ch, 32000 Hz, loop_flag=1 (loop_start=14), 2 blocks:
    # block 0: 16 bytes/ch (28 samples), last block: 12 bytes/ch used (20 samples),
    # last_block_size = 16 bytes/ch (padded to 16).
    channels = 2
    sample_rate = 32000
    block_count = 2
    block_size = 16
    samples_per_block = 28
    last_used = 12
    last_samples = 20
    last_size = 16
    total_samples = samples_per_block + last_samples  # 48

    coeffs = make_thp_coeffs(le=False)
    # Build HEAD chunk:
    # HEAD (4) + head_size (4)
    # offset +8: unknown (4), h1offset (4) -> relative to HEAD+8
    # offset +16: pad (12), toffset_field (4) -> pos + toffset_field + 16 = toffset_pos
    # Let h1offset = 0x20 (so h1 at HEAD + 0x28)
    # h1 size = 52 bytes (HEAD + 0x28 .. HEAD + 0x5C)
    # Place channel offset list at HEAD + 0x60 (16 bytes for 2ch: [0, off0], [0, off1])
    # Place toffset pointer at HEAD + 0x5C? Wait, follow brstm.c carefully:
    #   pos = offset of "HEAD"
    #   toffset = read32(HEAD+28) + 16
    #   avio_skip to pos + toffset -> read32() -> toffset2 = val + 16
    #   avio_skip to pos + toffset2 - 8*(ch+1) -> read ch entries of (skip4, offset=read32)
    #   for ch: avio_skip to pos + 16 + offsets[ch].offset -> read 32 bytes table
    # So:
    #   HEAD+0..8: "HEAD", head_size
    #   HEAD+8..12: 0
    #   HEAD+12..16: h1offset = 0x20 (h1 starts at HEAD+0x28)
    #   HEAD+16..28: 12 zero bytes
    #   HEAD+28..32: toffset_field = 0x50 (so toffset = 0x60, i.e. HEAD+0x60)
    #   HEAD+0x28..0x5C: h1 (52 bytes)
    #   HEAD+0x60..0x64: val = 0x70 (so toffset2 = 0x80; off_list_pos = HEAD + 0x80 - 24 = HEAD + 0x68)
    #   HEAD+0x68..0x78: 2 entries of (0, offset):
    #     ch0 offset = 0x70 -> pos + 16 + 0x70 = HEAD + 0x80
    #     ch1 offset = 0x90 -> pos + 16 + 0x90 = HEAD + 0xA0
    #   HEAD+0x80..0xA0: ch0 coeffs (32B)
    #   HEAD+0xA0..0xC0: ch1 coeffs (32B)
    #   head_size = 0xC0
    head_size = 0xC0
    file_hdr_size = 0x40
    adpc_size = 8 + block_count * channels * 4  # 8 + 16 = 24
    data_chunk_pos = file_hdr_size + head_size + adpc_size
    data_start = data_chunk_pos + 8  # right after "DATA" + size

    head = bytearray(head_size)
    head[0:4] = b"HEAD"
    struct.pack_into(">I", head, 4, head_size)
    struct.pack_into(">I", head, 12, 0x20)
    struct.pack_into(">I", head, 28, 0x50)

    # h1 at HEAD + 0x28:
    h1 = 0x28
    head[h1 + 0] = 2  # adpcm_thp
    head[h1 + 1] = 1  # loop_flag
    head[h1 + 2] = channels
    head[h1 + 3] = 0
    struct.pack_into(">H", head, h1 + 4, sample_rate)
    struct.pack_into(">H", head, h1 + 6, 0)
    struct.pack_into(">I", head, h1 + 8, 14)  # loop_start = 14 samples
    struct.pack_into(">I", head, h1 + 12, total_samples)
    struct.pack_into(">I", head, h1 + 16, data_start)
    struct.pack_into(">I", head, h1 + 20, block_count)
    struct.pack_into(">I", head, h1 + 24, block_size)
    struct.pack_into(">I", head, h1 + 28, samples_per_block)
    struct.pack_into(">I", head, h1 + 32, last_used)
    struct.pack_into(">I", head, h1 + 36, last_samples)
    struct.pack_into(">I", head, h1 + 40, last_size)

    struct.pack_into(">I", head, 0x60, 0x70)
    struct.pack_into(">II", head, 0x68, 0, 0x70)
    struct.pack_into(">II", head, 0x70, 0, 0x90)
    head[0x80:0xA0] = coeffs[0]
    head[0xA0:0xC0] = coeffs[1]

    # ADPC chunk: 2 blocks * 2 channels * 4 bytes (sample1, sample2)
    adpc = bytearray()
    adpc += b"ADPC"
    adpc += struct.pack(">I", adpc_size)
    adpc += struct.pack(">hhhh", 120, -40, -80, 60)  # block 0 initial history
    adpc += struct.pack(">hhhh", 0, 0, 0, 0)         # block 1 (skipped by decoder)

    # DATA chunk: block 0 (ch0 16B + ch1 16B) + block 1 (ch0 16B + ch1 16B)
    blk0_ch0 = make_thp_block_bytes(1, 2)
    blk0_ch1 = make_thp_block_bytes(2, 2)
    blk1_ch0 = make_thp_block_bytes(3, 2)
    blk1_ch1 = make_thp_block_bytes(4, 2)
    payload = blk0_ch0 + blk0_ch1 + blk1_ch0 + blk1_ch1
    data_chunk = b"DATA" + struct.pack(">I", 8 + len(payload)) + payload

    total_size = file_hdr_size + len(head) + len(adpc) + len(data_chunk)
    fhdr = bytearray(file_hdr_size)
    fhdr[0:4] = b"RSTM"
    struct.pack_into(">H", fhdr, 4, 0xFEFF)
    fhdr[6] = 1
    fhdr[7] = 0
    struct.pack_into(">I", fhdr, 8, total_size)
    struct.pack_into(">H", fhdr, 12, file_hdr_size)

    return bytes(fhdr) + bytes(head) + bytes(adpc) + data_chunk


def build_brstm_pcm16be_stereo() -> bytes:
    # Big-endian BRSTM, 2ch, 24000 Hz, pcm_s16be_planar, 2 blocks of 16 samples/ch (32 bytes/ch)
    channels = 2
    sample_rate = 24000
    block_count = 2
    block_size = 32
    samples_per_block = 16
    last_used = 32
    last_samples = 16
    last_size = 32
    total_samples = 32

    file_hdr_size = 0x40
    head_size = 0x60
    data_start = file_hdr_size + head_size + 8

    head = bytearray(head_size)
    head[0:4] = b"HEAD"
    struct.pack_into(">I", head, 4, head_size)
    struct.pack_into(">I", head, 12, 0x20)
    struct.pack_into(">I", head, 28, 0x40)

    h1 = 0x28
    head[h1 + 0] = 1  # pcm_s16be_planar
    head[h1 + 1] = 0
    head[h1 + 2] = channels
    struct.pack_into(">H", head, h1 + 4, sample_rate)
    struct.pack_into(">I", head, h1 + 12, total_samples)
    struct.pack_into(">I", head, h1 + 16, data_start)
    struct.pack_into(">I", head, h1 + 20, block_count)
    struct.pack_into(">I", head, h1 + 24, block_size)
    struct.pack_into(">I", head, h1 + 28, samples_per_block)
    struct.pack_into(">I", head, h1 + 32, last_used)
    struct.pack_into(">I", head, h1 + 36, last_samples)
    struct.pack_into(">I", head, h1 + 40, last_size)

    payload = bytearray()
    for blk in range(block_count):
        for ch in range(channels):
            for s in range(samples_per_block):
                val = ((blk * 16 + s) * 700 * (1 if ch == 0 else -1)) % 20000
                payload += struct.pack(">h", val)
    data_chunk = b"DATA" + struct.pack(">I", 8 + len(payload)) + bytes(payload)

    total_size = file_hdr_size + len(head) + len(data_chunk)
    fhdr = bytearray(file_hdr_size)
    fhdr[0:4] = b"RSTM"
    struct.pack_into(">H", fhdr, 4, 0xFEFF)
    fhdr[6] = 1
    fhdr[7] = 0
    struct.pack_into(">I", fhdr, 8, total_size)
    struct.pack_into(">H", fhdr, 12, file_hdr_size)
    return bytes(fhdr) + bytes(head) + data_chunk


def build_bfstm_thp_le_stereo() -> bytes:
    # Little-endian FSTM (0xFFFE), 2ch, 44100 Hz, adpcm_thp_le, 2 blocks
    channels = 2
    sample_rate = 44100
    block_count = 2
    block_size = 16
    samples_per_block = 28
    last_used = 16
    last_samples = 28
    last_size = 16
    total_samples = 56

    coeffs = make_thp_coeffs(le=True)
    file_hdr_size = 0x40
    info_offset = file_hdr_size
    info_size = 0xE0
    seek_offset = info_offset + info_size
    seek_size = 8 + block_count * channels * 4  # 24
    data_offset = seek_offset + seek_size

    # INFO chunk:
    #   INFO+0..8: "INFO", info_size
    #   INFO+12..16: h1offset = 0x20 -> h1 at INFO+0x28
    #   INFO+28..32: toffset_field = 0x50 -> toffset = 0x60
    #   INFO+0x60..0x64: val = 0x08 -> toffset2 = 0x60 + 0x08 + 2*8 - 8 = 0x70
    #   INFO+0x70..: ch0 32B coeffs + 14B pad (46B) + ch1 32B coeffs + 14B pad (46B) = 92B (0x70..0xCC)
    info = bytearray(info_size)
    info[0:4] = b"INFO"
    struct.pack_into("<I", info, 4, info_size)
    struct.pack_into("<I", info, 12, 0x20)
    struct.pack_into("<I", info, 28, 0x50)

    h1 = 0x28
    info[h1 + 0] = 2  # adpcm_thp_le
    info[h1 + 1] = 0
    info[h1 + 2] = channels
    struct.pack_into("<I", info, h1 + 4, sample_rate)
    struct.pack_into("<I", info, h1 + 8, 0)  # loop_start
    struct.pack_into("<I", info, h1 + 12, total_samples)
    # Note: bfstm does NOT have start field before block_count!
    struct.pack_into("<I", info, h1 + 16, block_count)
    struct.pack_into("<I", info, h1 + 20, block_size)
    struct.pack_into("<I", info, h1 + 24, samples_per_block)
    struct.pack_into("<I", info, h1 + 28, last_used)
    struct.pack_into("<I", info, h1 + 32, last_samples)
    struct.pack_into("<I", info, h1 + 36, last_size)

    struct.pack_into("<I", info, 0x60, 0x08)
    info[0x70:0x90] = coeffs[0]
    info[0x70 + 46:0x70 + 46 + 32] = coeffs[1]

    seek = bytearray()
    seek += b"SEEK"
    seek += struct.pack("<I", seek_size)
    seek += struct.pack("<hhhh", 200, -100, -150, 90)
    seek += struct.pack("<hhhh", 0, 0, 0, 0)

    # BFSTM DATA chunk: "DATA" + size + 24 bytes header before THP audio data
    payload = (
        bytes(24)
        + make_thp_block_bytes(5, 2)
        + make_thp_block_bytes(6, 2)
        + make_thp_block_bytes(7, 2)
        + make_thp_block_bytes(8, 2)
    )
    data_chunk = b"DATA" + struct.pack("<I", 8 + len(payload)) + payload

    total_size = file_hdr_size + len(info) + len(seek) + len(data_chunk)
    fhdr = bytearray(file_hdr_size)
    fhdr[0:4] = b"FSTM"
    struct.pack_into(">H", fhdr, 4, 0xFFFE)  # BOM read as BE -> 0xFFFE means LE
    struct.pack_into("<H", fhdr, 6, file_hdr_size)
    struct.pack_into("<I", fhdr, 8, 0x00030000)
    struct.pack_into("<I", fhdr, 12, total_size)
    struct.pack_into("<H", fhdr, 16, 3)  # section_count = 3
    # section 0: INFO (0x4000)
    struct.pack_into("<HHII", fhdr, 20, 0x4000, 0, info_offset, info_size)
    # section 1: SEEK (0x4001)
    struct.pack_into("<HHII", fhdr, 32, 0x4001, 0, seek_offset, seek_size)
    # section 2: DATA (0x4002)
    struct.pack_into("<HHII", fhdr, 44, 0x4002, 0, data_offset, len(data_chunk))

    return bytes(fhdr) + bytes(info) + bytes(seek) + data_chunk


def build_bcstm_pcm16le_stereo() -> bytes:
    # Little-endian CSTM (0xFFFE), 2ch, 22050 Hz, pcm_s16le_planar, 2 blocks
    channels = 2
    sample_rate = 22050
    block_count = 2
    block_size = 32
    samples_per_block = 16
    last_used = 32
    last_samples = 16
    last_size = 32
    total_samples = 32

    file_hdr_size = 0x40
    info_offset = file_hdr_size
    info_size = 0x60
    data_offset = info_offset + info_size

    info = bytearray(info_size)
    info[0:4] = b"INFO"
    struct.pack_into("<I", info, 4, info_size)
    struct.pack_into("<I", info, 12, 0x20)
    struct.pack_into("<I", info, 28, 0x40)

    h1 = 0x28
    info[h1 + 0] = 1  # pcm_s16le_planar
    info[h1 + 1] = 0
    info[h1 + 2] = channels
    struct.pack_into("<I", info, h1 + 4, sample_rate)
    struct.pack_into("<I", info, h1 + 12, total_samples)
    struct.pack_into("<I", info, h1 + 16, block_count)
    struct.pack_into("<I", info, h1 + 20, block_size)
    struct.pack_into("<I", info, h1 + 24, samples_per_block)
    struct.pack_into("<I", info, h1 + 28, last_used)
    struct.pack_into("<I", info, h1 + 32, last_samples)
    struct.pack_into("<I", info, h1 + 36, last_size)

    payload = bytearray()
    for blk in range(block_count):
        for ch in range(channels):
            for s in range(samples_per_block):
                val = ((blk * 16 + s) * 900 * (1 if ch == 0 else -1)) % 18000
                payload += struct.pack("<h", val)
    data_chunk = b"DATA" + struct.pack("<I", 8 + len(payload)) + bytes(payload)

    total_size = file_hdr_size + len(info) + len(data_chunk)
    fhdr = bytearray(file_hdr_size)
    fhdr[0:4] = b"CSTM"
    struct.pack_into(">H", fhdr, 4, 0xFFFE)
    struct.pack_into("<H", fhdr, 6, file_hdr_size)
    struct.pack_into("<I", fhdr, 8, 0x00030000)
    struct.pack_into("<I", fhdr, 12, total_size)
    struct.pack_into("<H", fhdr, 16, 2)
    struct.pack_into("<HHII", fhdr, 20, 0x4000, 0, info_offset, info_size)
    struct.pack_into("<HHII", fhdr, 32, 0x4002, 0, data_offset, len(data_chunk))

    return bytes(fhdr) + bytes(info) + data_chunk


def build_fsb3(fmt_flag: int, sample_rate: int, channels: int, duration: int, payload: bytes, coeffs: list[bytes] | None = None) -> bytes:
    # FSB3 header layout from fsb.c:
    #   0..4: "FSB3", 4..8: 1 (num_samples), 8..12: shdr_size (data_offset = shdr_size + 0x18)
    #   0x38 (56): duration LE32
    #   0x48 (72): format LE32
    #   0x4C (76): sample_rate LE32
    #   0x56 (86): channels LE16
    #   0x68 (104): THP coeff tables (per ch: 32B coeffs + 14B pad)
    data_offset = 0x100 if coeffs else 0x80
    shdr_size = data_offset - 0x18
    hdr = bytearray(data_offset)
    hdr[0:4] = b"FSB3"
    struct.pack_into("<II", hdr, 4, 1, shdr_size)
    struct.pack_into("<I", hdr, 0x38, duration)
    struct.pack_into("<I", hdr, 0x48, fmt_flag)
    struct.pack_into("<I", hdr, 0x4C, sample_rate)
    struct.pack_into("<H", hdr, 0x56, channels)
    if coeffs:
        pos = 0x68
        for c in coeffs:
            hdr[pos:pos + 32] = c
            pos += 46
    return bytes(hdr) + payload


def build_fsb4_thp_stereo() -> bytes:
    # FSB4 header layout from fsb.c:
    #   0..4: "FSB4", 4..8: 1, 8..12: shdr_size (data_offset = shdr_size + 0x30)
    #   0x5C (92): duration LE32
    #   0x60 (96): format BE32 (0x40000802 -> adpcm_thp)
    #   0x64 (100): sample_rate LE32
    #   0x6E (110): channels LE16
    #   0x80 (128): THP coeff tables (per ch: 32B coeffs + 14B pad)
    channels = 2
    sample_rate = 32000
    n_blocks = 4
    duration = n_blocks * 14
    coeffs = make_thp_coeffs(le=False)
    # FSB stereo THP stores 2-byte interleaved pairs across channels:
    # for each 8B block: for i in 0..4: for ch in 0..ch: 2 bytes
    ch0 = make_thp_block_bytes(2, n_blocks)
    ch1 = make_thp_block_bytes(5, n_blocks)
    payload = bytearray()
    for blk in range(n_blocks):
        for i in range(4):
            payload += ch0[blk * 8 + i * 2: blk * 8 + i * 2 + 2]
            payload += ch1[blk * 8 + i * 2: blk * 8 + i * 2 + 2]
    data_offset = 0x100
    shdr_size = data_offset - 0x30
    hdr = bytearray(data_offset)
    hdr[0:4] = b"FSB4"
    struct.pack_into("<II", hdr, 4, 1, shdr_size)
    struct.pack_into("<I", hdr, 0x5C, duration)
    struct.pack_into(">I", hdr, 0x60, 0x40000802)
    struct.pack_into("<I", hdr, 0x64, sample_rate)
    struct.pack_into("<H", hdr, 0x6E, channels)
    pos = 0x80
    for c in coeffs:
        hdr[pos:pos + 32] = c
        pos += 46
    return bytes(hdr) + bytes(payload)


def build_msf(codec_id: int, channels: int, sample_rate: int, payload: bytes) -> bytes:
    hdr = bytearray(0x40)
    hdr[0:4] = b"MSF\x33"
    struct.pack_into(">IIII", hdr, 4, codec_id, channels, len(payload), sample_rate)
    return bytes(hdr) + payload


def build_vag(channels: int, sample_rate: int, payload: bytes) -> bytes:
    hdr_len = 0x80 if channels > 1 else 0x30
    hdr = bytearray(hdr_len)
    hdr[0:4] = b"VAGp"
    version = 4 if channels > 1 else 3
    struct.pack_into(">I", hdr, 4, version)
    # duration field: for mono bytes count (divided by 16*28), for stereo raw duration
    dur_field = (len(payload) // (16 * channels) * 28) if channels > 1 else len(payload)
    struct.pack_into(">I", hdr, 12, dur_field)
    struct.pack_into(">I", hdr, 16, sample_rate)
    return bytes(hdr) + payload


def main() -> None:
    os.makedirs(WORK, exist_ok=True)
    # Generate a tiny real MP3 stream inside Docker FFmpeg 9.0.3 for MSF-MP3
    env = os.environ.copy()
    env["MSYS_NO_PATHCONV"] = "1"
    gen_mp3_sh = os.path.join(WORK, "gen_mp3.sh")
    with open(gen_mp3_sh, "w", newline="\n") as f:
        f.write(
            """#!/bin/sh
set -e
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=0.08" -ac 1 -c:a libmp3lame -b:a 64k -write_xing 0 -id3v2_version 0 /work/tiny.mp3 2>/dev/null || \
ffmpeg -v error -y -f lavfi -i "sine=frequency=440:sample_rate=44100:duration=0.08" -ac 1 -c:a mp2 -b:a 64k -f mp2 /work/tiny.mp3
"""
        )
    subprocess.run(
        [
            "docker", "run", "--entrypoint", "sh",
            "-v", f"{WORK}:/work",
            "ffmpeg-903-ref:n9.0.3", "/work/gen_mp3.sh",
        ],
        env=env,
        check=True,
    )
    with open(os.path.join(WORK, "tiny.mp3"), "rb") as f:
        tiny_mp3 = f.read()

    # FSB3 stereo THP (2-byte interleaved)
    fsb3_thp_ch0 = make_thp_block_bytes(1, 3)
    fsb3_thp_ch1 = make_thp_block_bytes(4, 3)
    fsb3_thp_payload = bytearray()
    for blk in range(3):
        for i in range(4):
            fsb3_thp_payload += fsb3_thp_ch0[blk * 8 + i * 2: blk * 8 + i * 2 + 2]
            fsb3_thp_payload += fsb3_thp_ch1[blk * 8 + i * 2: blk * 8 + i * 2 + 2]

    # FSB3 stereo PSX ADPCM (16B/ch alternating per block)
    psx_ch0 = make_psx_frames(1, 3)
    psx_ch1 = make_psx_frames(2, 3)
    psx_stereo_payload = bytearray()
    for blk in range(3):
        psx_stereo_payload += psx_ch0[blk * 16: blk * 16 + 16]
        psx_stereo_payload += psx_ch1[blk * 16: blk * 16 + 16]

    # FSB3 mono PCM s16le
    pcm_mono_payload = b"".join(struct.pack("<h", ((i * 1100) % 24000) - 12000) for i in range(64))
    # MSF stereo PCM s16be
    pcm_be_stereo = b"".join(
        struct.pack(">hh", ((i * 900) % 20000) - 10000, -(((i * 700) % 16000) - 8000))
        for i in range(48)
    )

    vectors = {
        "brstm_thp_stereo": ("brstm_thp.brstm", build_brstm_thp_stereo()),
        "brstm_pcm16be_stereo": ("brstm_pcm.brstm", build_brstm_pcm16be_stereo()),
        "bfstm_thp_le_stereo": ("bfstm_thp.bfstm", build_bfstm_thp_le_stereo()),
        "bcstm_pcm16le_stereo": ("bcstm_pcm.bcstm", build_bcstm_pcm16le_stereo()),
        "fsb3_thp_stereo": ("fsb3_thp.fsb", build_fsb3(0x02000000, 32000, 2, 42, bytes(fsb3_thp_payload), make_thp_coeffs(le=False))),
        "fsb3_psx_stereo": ("fsb3_psx.fsb", build_fsb3(0x00800000, 44100, 2, 84, bytes(psx_stereo_payload))),
        "fsb3_pcm_mono": ("fsb3_pcm.fsb", build_fsb3(0x00000100, 22050, 1, 64, pcm_mono_payload)),
        "fsb4_thp_stereo": ("fsb4_thp.fsb", build_fsb4_thp_stereo()),
        "msf_psx_stereo": ("msf_psx.msf", build_msf(3, 2, 44100, bytes(psx_stereo_payload))),
        "msf_pcm16be_stereo": ("msf_pcm.msf", build_msf(0, 2, 48000, pcm_be_stereo)),
        "msf_mp3_mono": ("msf_mp3.msf", build_msf(7, 1, 44100, tiny_mp3)),
        "vag_mono": ("vag_mono.vag", build_vag(1, 22050, make_psx_frames(3, 4))),
        "vag_stereo": ("vag_stereo.vag", build_vag(2, 44100, bytes(psx_stereo_payload))),
    }

    for _, (fname, blob) in vectors.items():
        with open(os.path.join(WORK, fname), "wb") as f:
            f.write(blob)

    verify_sh = os.path.join(WORK, "verify_all.sh")
    lines = ["#!/bin/sh", "set -e", "cd /work"]
    for key, (fname, _) in vectors.items():
        lines.append(f'echo "=== {key} ==="')
        lines.append(
            f'ffprobe -v error -show_entries format=format_name:format_tags:stream=codec_name,sample_rate,channels -of default=noprint_wrappers=1 "{fname}"'
        )
        lines.append(f'ffmpeg -v error -i "{fname}" -f s16le -acodec pcm_s16le - | md5sum')
        lines.append(f'ffmpeg -v error -y -i "{fname}" -f s16le -acodec pcm_s16le /work/{key}.pcm')
        lines.append(f'echo "PCM_BYTES=$(wc -c < /work/{key}.pcm)"')
    with open(verify_sh, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")

    res = subprocess.run(
        [
            "docker", "run", "--entrypoint", "sh",
            "-v", f"{WORK}:/work",
            "ffmpeg-903-ref:n9.0.3", "/work/verify_all.sh",
        ],
        env=env,
        capture_output=True,
        text=True,
        check=True,
    )
    print(res.stdout)
    if res.stderr:
        print("STDERR:", res.stderr)

    # Emit MoonBit test vector file (functions returning Bytes, zero top-level let)
    # Note: for fsb3_thp/fsb4_thp, FFmpeg fsb.c reads one extra EOF zero block;
    # for brstm/bcstm PCM, FFmpeg brstm.c applies the THP last-block truncation
    # formula to PCM. We compare exact prefix bytes where FFmpeg differs at EOF.
    prefix_cuts = {
        "fsb3_thp_stereo": 168,
        "fsb4_thp_stereo": 224,
        "brstm_pcm16be_stereo": 64,
        "bcstm_pcm16le_stereo": 64,
    }
    md5s = {}
    for key in vectors:
        with open(os.path.join(WORK, f"{key}.pcm"), "rb") as f:
            pcm = f.read()
        cut = prefix_cuts.get(key)
        target = pcm[:cut] if cut is not None else pcm
        md5s[key] = (hashlib.md5(target).hexdigest(), len(target), len(pcm))

    mbt = [
        "///|",
        "/// FFmpeg 9.0.3 verified vectors for BRSTM/BFSTM/BCSTM, FSB3/FSB4, MSF and VAG.",
        "/// Generated by `scripts/emit_game_audio_vectors.py`.",
        "",
    ]
    for key, (_, blob) in vectors.items():
        md5_hex, cmp_len, total_len = md5s[key]
        mbt.append("///|")
        mbt.append(
            f"/// FFmpeg 9.0.3 s16le PCM: compared={cmp_len}B (ffmpeg_total={total_len}B), md5={md5_hex}"
        )
        mbt.append(f"fn vec_{key}() -> Bytes {{")
        mbt.append("  Bytes::from_array([")
        for i in range(0, len(blob), 16):
            chunk = ", ".join(f"(0x{b:02X} : Byte)" for b in blob[i:i + 16])
            mbt.append(f"    {chunk},")
        mbt.append("  ])")
        mbt.append("}")
        mbt.append("")
        if key != "msf_mp3_mono":
            mbt.append("///|")
            mbt.append(f"fn ref_md5_{key}() -> String {{")
            mbt.append(f'  "{md5_hex}"')
            mbt.append("}")
            mbt.append("")
    with open(OUT_MBT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(mbt))
    print(f"Wrote {OUT_MBT} ({len(vectors)} vectors)")


if __name__ == "__main__":
    main()
