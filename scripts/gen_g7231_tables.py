# Generate libavcodec/g7231_tables.mbt: every table the G.723.1 decoder
# (g723_1dec.c) reads, extracted from FFmpeg 9.0.3 `libavcodec/g723_1.c`,
# `g723_1.h` and the decoder-local statics in `g723_1dec.c`. Nothing is
# transcribed by hand; each value is parsed from its C initializer and the
# count is checked against the declared dimensions.
#
# Tables travel as base64 of the C integer types and are decoded once at
# startup, so they do not use init locals in the whitebox wasm. Two
# dimensional tables are flattened in file order, so
# `tbl[index * stride + k]` is the C `tbl[index][k]`.
#
# Usage (from the repo root; FFmpeg sources one directory up):
#   python -I scripts/gen_g7231_tables.py libavcodec [ffmpeg_root]
import base64
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

# (C source file, C name, MoonBit name, kind)
INT16_TABLES = [
    ("libavcodec/g723_1.h", "dc_lsp", "g7231_dc_lsp", "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_cos_tab", "g7231_cos_tab",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_lsp_band0", "g7231_lsp_band0",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_lsp_band1", "g7231_lsp_band1",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_lsp_band2", "g7231_lsp_band2",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_fixed_cb_gain", "g7231_fixed_cb_gain",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_adaptive_cb_gain85",
     "g7231_adaptive_cb_gain85", "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_adaptive_cb_gain170",
     "g7231_adaptive_cb_gain170", "FixedArray[Int32]"),
    # decoder-local statics
    ("libavcodec/g723_1dec.c", "ppf_gain_weight", "g7231_ppf_gain_weight",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "pitch_contrib", "g7231_pitch_contrib",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "postfilter_tbl", "g7231_postfilter_tbl",
     "FixedArray[Int32]"),
    # ff_sqrt helper table (libavcodec/mathops.h)
    ("libavcodec/mathtables.c", "ff_sqrt_tab", "g7231_sqrt_tab",
     "FixedArray[Int32]"),
]
INT32_TABLES = [
    ("libavcodec/mathtables.c", "ff_inverse", "g7231_inverse",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.c", "ff_g723_1_combinatorial_table",
     "g7231_combinatorial_table", "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "max_pos", "g7231_max_pos",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "cng_adaptive_cb_lag", "g7231_cng_acb_lag",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "cng_filt", "g7231_cng_filt",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1dec.c", "cng_bseg", "g7231_cng_bseg",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.h", "frame_size", "g7231_frame_size",
     "FixedArray[Int32]"),
    ("libavcodec/g723_1.h", "pulses", "g7231_pulses", "FixedArray[Int32]"),
]

NUMBER = re.compile(r"-?(?:0[xX][0-9a-fA-F]+|\d+)")

# g723_1.h dimension macros
MACROS = {
    "SUBFRAMES": "4",
    "SUBFRAME_LEN": "60",
    "FRAME_LEN": "(60 << 2)",
    "HALF_FRAME_LEN": "(240 / 2)",
    "LPC_FRAME": "(120 + 60)",
    "LPC_ORDER": "10",
    "LSP_BANDS": "3",
    "LSP_CB_SIZE": "256",
    "PITCH_MIN": "18",
    "PITCH_MAX": "(18 + 127)",
    "PITCH_ORDER": "5",
    "GRID_SIZE": "2",
    "PULSE_MAX": "6",
    "GAIN_LEVELS": "24",
    "COS_TBL_SIZE": "512",
}


def strip_comments(text):
    text = re.sub(r"/\*.*?\*/", " ", text, flags=re.S)
    return re.sub(r"//[^\n]*", " ", text)


def expand_macros(text):
    for key, value in MACROS.items():
        text = re.sub(r"\b" + key + r"\b", value, text)
    return text


def find_array(text, name):
    """Initializer values of one array, up to the brace that closes it."""
    text = expand_macros(strip_comments(text))
    m = re.search(
        r"(?:static\s+)?const\s+(?:int8_t|int16_t|int32_t|uint8_t|uint32_t|int)\s+"
        + re.escape(name) + r"\s*((?:\[[^\]]*\]\s*)+)=\s*\{", text)
    if not m:
        raise SystemExit("array not found: " + name)
    i, depth = m.end(), 1
    while depth > 0:
        c = text[i]
        if c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1
    sizes = [int(eval(s)) if s.strip() else 0
             for s in re.findall(r"\[([^\]]*)\]", m.group(1))]
    values = [int(v, 0) for v in NUMBER.findall(text[m.end():i - 1])]
    if 0 in sizes:
        known = 1
        for s in sizes:
            if s:
                known *= s
        sizes = [len(values) // known if s == 0 else s for s in sizes]
    n = 1
    for s in sizes:
        n *= s
    if len(values) != n:
        raise SystemExit(f"{name}: {len(values)} values for {sizes}")
    return values


def b64(raw):
    return base64.b64encode(raw).decode("ascii")


def int_blob(values, code):
    return b64(b"".join(struct.pack("<" + code, int(v)) for v in values))


def int_blob_u32(values):
    """uint32 table packed little-endian; the MoonBit i32 decode reads the
    same bytes (two's complement)."""
    return b64(b"".join(struct.pack("<I", int(v) & 0xFFFFFFFF) for v in values))


def wrap_b64(text, width=120):
    rows = [text[i:i + width] for i in range(0, len(text), width)]
    return " +\n".join(f'  b"{row}"' for row in rows)


def emit(name, kind, init):
    return f"///|\nlet {name} : {kind} = {init}\n\n"


PROLOGUE = r'''///|
/// Tables of the G.723.1 decoder (`libavcodec/g723_1.c`, `g723_1.h` and the
/// decoder-local statics of `g723_1dec.c`), extracted from FFmpeg 9.0.3 by
/// `scripts/gen_g7231_tables.py`, which parses the C initializers and checks
/// every count against the declared dimensions. Original FFmpeg code is
/// LGPL-2.1-or-later; this transcription keeps the same license.
///
/// Integer tables travel as base64 of the little-endian C integer type and
/// are decoded once at startup. Two-dimensional tables are flattened in file
/// order, so `tbl[index * stride + k]` is the C `tbl[index][k]`.

///|
/// Decode one base64'd little-endian int16 blob into sign-extended values.
fn g7231_unpack_i16(b64 : Bytes) -> FixedArray[Int32] {
  let raw = match @libavutil.av_base64_decode(b64, 1 << 22) {
    Ok(v) => v
    Err(_) => abort("g7231 i16 table: invalid base64")
  }
  let n = raw.length() / 2
  let out = FixedArray::make(n, 0)
  for i in 0..<n {
    let v = raw[i * 2].to_int() | (raw[i * 2 + 1].to_int() << 8)
    out[i] = if v >= 32768 { v - 65536 } else { v }
  }
  out
}

///|
/// Decode one base64'd little-endian int32 blob.
fn g7231_unpack_i32(b64 : Bytes) -> FixedArray[Int32] {
  let raw = match @libavutil.av_base64_decode(b64, 1 << 22) {
    Ok(v) => v
    Err(_) => abort("g7231 i32 table: invalid base64")
  }
  let n = raw.length() / 4
  let out = FixedArray::make(n, 0)
  for i in 0..<n {
    out[i] = raw[i * 4].to_int() |
      (raw[i * 4 + 1].to_int() << 8) |
      (raw[i * 4 + 2].to_int() << 16) |
      (raw[i * 4 + 3].to_int() << 24)
  }
  out
}

'''


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else "libavcodec"
    ffroot = sys.argv[2] if len(sys.argv) > 2 else os.path.dirname(ROOT)
    sources = {}
    blocks = [PROLOGUE]
    for src, cname, mname, _kind in INT16_TABLES:
        if src not in sources:
            sources[src] = open(os.path.join(ffroot, src), encoding="utf-8",
                                errors="replace").read()
        values = find_array(sources[src], cname)
        blocks.append(emit(mname, "FixedArray[Int32]",
                           f'g7231_unpack_i16(\n{wrap_b64(int_blob(values, "h"))},\n)'))
        print(f"{mname:32s} i16  {len(values)}")
    for src, cname, mname, _kind in INT32_TABLES:
        if src not in sources:
            sources[src] = open(os.path.join(ffroot, src), encoding="utf-8",
                                errors="replace").read()
        values = find_array(sources[src], cname)
        blocks.append(emit(mname, "FixedArray[Int32]",
                           f'g7231_unpack_i32(\n{wrap_b64(int_blob_u32(values))},\n)'))
        print(f"{mname:32s} i32  {len(values)}")
    with open(os.path.join(out_dir, "g7231_tables.mbt"), "w",
              encoding="utf-8", newline="\n") as f:
        f.write("".join(blocks))
    print(f"wrote {os.path.join(out_dir, 'g7231_tables.mbt')}")


if __name__ == "__main__":
    main()
