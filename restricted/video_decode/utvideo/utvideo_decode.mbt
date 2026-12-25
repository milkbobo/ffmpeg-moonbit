/// MoonBit port of the Ut Video decoder from FFmpeg 9.0.3
/// `libavcodec/utvideodec.c`, `libavcodec/utvideodsp.c` and the prediction
/// helpers of `libavcodec/lossless_videodsp.c` (LGPL-2.1-or-later).
/// Copyright (c) 2011 Konstantin Shishkov. This port keeps the same license.
/// Distributed without warranty, including implied merchantability or
/// fitness for a particular purpose. See LICENSE.md.
///
/// Supported subset: all Ut Video flavours handled by FFmpeg's `decode_init`:
/// classic 8-bit (`ULY0/ULH0/ULY2/ULH2/ULY4/ULH4/ULRG/ULRA`), 10-bit Pro
/// (`UQY0/UQY2/UQRG/UQRA`) and packed 8-bit (`UMY2/UMH2/UMY4/UMH4/UMRG/UMRA`).
/// Frame prediction modes none/left/gradient/median, progressive and
/// interlaced reconstruction, single-symbol fills, and RGB plane
/// decorrelation (GBRP/GBRAP and their 10-bit variants) are covered.
/// Decoded frames are packed plane by plane (G, B, R, A for RGB formats;
/// 10-bit samples are 16-bit little endian).

///|
pub struct UtVideoFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  data : Bytes
}

///|
priv struct UtSliceRef {
  start : Int32
  size : Int32
}

///|
/// LSB-first bit reader used by the packed Ut Video flavour.
priv struct UtLeBits {
  data : Bytes
  start_byte : Int32
  mut bit_pos : Int32
  size_bits : Int32
}

///|
fn UtLeBits::new(
  data : Bytes,
  start_byte : Int32,
  size_bytes : Int32,
) -> UtLeBits {
  { data, start_byte, bit_pos: 0, size_bits: size_bytes * 8, }
}

///|
fn UtLeBits::bits_left(self : UtLeBits) -> Int32 {
  self.size_bits - self.bit_pos
}

///|
fn UtLeBits::read(self : UtLeBits, n : Int32) -> Int32 {
  let mut v = 0
  for i in 0..<n {
    let p = self.bit_pos + i
    let idx = self.start_byte + p / 8
    let bit = if p < self.size_bits && idx >= 0 && idx < self.data.length() {
      (self.data[idx].to_int() >> (p % 8)) & 1
    } else {
      0
    }
    v = v | (bit << i)
  }
  self.bit_pos += n
  v
}

///|
/// Little-endian u32 read used by the Ut Video stream headers.
fn ut_le32(data : Bytes, off : Int32) -> Int32 {
  if off < 0 || off + 4 > data.length() {
    return 0
  }
  data[off].to_int() |
  (data[off + 1].to_int() << 8) |
  (data[off + 2].to_int() << 16) |
  (data[off + 3].to_int() << 24)
}

///|
/// Read a big-endian 32-bit original-format marker from extradata.
fn ut_be32(data : Bytes, off : Int32) -> Int32 {
  if off < 0 || off + 4 > data.length() {
    return -1
  }
  (data[off].to_int() << 24) |
  (data[off + 1].to_int() << 16) |
  (data[off + 2].to_int() << 8) |
  data[off + 3].to_int()
}

///|
/// Map an original-format marker to (pix_fmt, planes) for the given mode.
/// `mode`: 0 = classic 8-bit, 1 = Pro 10-bit, 2 = packed 8-bit.
fn ut_fmt_from_original(marker : Int32, mode : Int32) -> (String, Int32)? {
  // UTVIDEO_RGB/RGBA markers are stored big-endian as bytes 00 00 01 18 / 02 18.
  if marker == 0x00000118 {
    return Some((if mode == 1 { "gbrp10le" } else { "gbrp" }, 3))
  }
  if marker == 0x00000218 {
    return Some((if mode == 1 { "gbrap10le" } else { "gbrap" }, 4))
  }
  if marker == 0x59563132 {
    // 'YV12'
    if mode == 1 {
      return Some(("yuv420p10le", 3))
    }
    if mode == 0 {
      return Some(("yuv420p", 3))
    }
    return None
  }
  if marker == 0x59555932 {
    // 'YUY2'
    return Some((if mode == 1 { "yuv422p10le" } else { "yuv422p" }, 3))
  }
  if marker == 0x59563234 {
    // 'YV24'
    if mode == 0 || mode == 2 {
      return Some(("yuv444p", 3))
    }
    return None
  }
  None
}

///|
fn ut_tag_info(tag : String) -> (String, Int32)? {
  match tag {
    "ULRG" => Some(("gbrp", 3))
    "ULRA" => Some(("gbrap", 4))
    "ULY0" | "ULH0" => Some(("yuv420p", 3))
    "ULY2" | "ULH2" => Some(("yuv422p", 3))
    "ULY4" | "ULH4" => Some(("yuv444p", 3))
    "UQY0" => Some(("yuv420p10le", 3))
    "UQY2" => Some(("yuv422p10le", 3))
    "UQRG" => Some(("gbrp10le", 3))
    "UQRA" => Some(("gbrap10le", 4))
    "UMY2" | "UMH2" => Some(("yuv422p", 3))
    "UMY4" | "UMH4" => Some(("yuv444p", 3))
    "UMRG" => Some(("gbrp", 3))
    "UMRA" => Some(("gbrap", 4))
    _ => None
  }
}

///|
/// Ut Video decoder. The width, height and codec configuration are fixed at
/// construction; `decode` consumes one AVI video chunk per call.
pub struct UtVideoDecoder {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  planes : Int32
  pro : Bool
  pack : Bool
  mut slices : Int32
  compression : Int32
  interlaced : Bool
  frame_info_size : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  has_chroma : Bool
  mut error_count : Int32
  init_ok : Bool
  row_buf : FixedArray[Int32]
  row_buf16 : FixedArray[Int32]
}

///|
/// Create a decoder. `codec_tag` is the AVI FourCC (e.g. "ULY2"); when it is
/// omitted or empty, the pixel format is inferred from `extradata` the same
/// way `utvideodec.c: decode_init` derives it in the Matroska case. Invalid
/// configuration is not raised; `error_count()` becomes 1 and `decode`
/// returns an empty array.
pub fn UtVideoDecoder::new(
  width : Int32,
  height : Int32,
  codec_tag? : String,
  extradata? : Bytes,
) -> UtVideoDecoder {
  let w = width.to_int()
  let h = height.to_int()
  let tag = match codec_tag {
    Some(t) => t
    None => ""
  }
  let extra : Bytes = match extradata {
    Some(e) => e
    None => Bytes::make(0, b'\x00')
  }
  let mut pix_fmt = ""
  let mut planes = 0
  let mut pro = false
  let mut pack = false
  let mut slices = 1
  let mut compression = 1
  let mut interlaced = false
  let mut frame_info_size = 4
  let mut log2_w = 0
  let mut log2_h = 0
  let mut ok = false
  let mut mode_known = false
  let use_tag = tag != ""
  if use_tag {
    match ut_tag_info(tag) {
      Some((pf, pl)) => {
        pix_fmt = pf
        planes = pl
        mode_known = true
        pro = tag.get_char(1) == Some('Q')
        pack = tag.get_char(1) == Some('M')
      }
      None => ()
    }
  }
  let elen = extra.length()
  if mode_known {
    if pro {
      // Pro only accepts an 8-byte extradata: version + original format.
      if elen == 8 {
        slices = 1
        frame_info_size = 4
        ok = true
      }
    } else if pack {
      if elen >= 16 && extra[8].to_int() == 2 {
        compression = 2
        slices = extra[9].to_int() + 1
        ok = true
      }
    } else if elen >= 16 {
      frame_info_size = ut_le32(extra, 8)
      let flags = ut_le32(extra, 12)
      if frame_info_size == 4 {
        slices = ((flags >> 24) & 0xFF) + 1
        compression = flags & 1
        interlaced = (flags & 0x800) != 0
        ok = true
      }
    }
  } else if !use_tag && elen > 0 {
    // No FourCC: derive everything from extradata/original format,
    // mirroring the probes used for non-AVI containers. An explicitly
    // supplied but unknown FourCC is rejected instead.
    if elen == 8 {
      let marker = ut_be32(extra, 4)
      match ut_fmt_from_original(marker, 1) {
        Some((pf, pl)) => {
          pix_fmt = pf
          planes = pl
          pro = true
          slices = 1
          frame_info_size = 4
          ok = true
        }
        None => ()
      }
    } else if elen >= 16 {
      let marker = ut_be32(extra, 4)
      if extra[8].to_int() == 2 {
        match ut_fmt_from_original(marker, 2) {
          Some((pf, pl)) => {
            pix_fmt = pf
            planes = pl
            pack = true
            compression = 2
            slices = extra[9].to_int() + 1
            ok = true
          }
          None => ()
        }
      } else {
        frame_info_size = ut_le32(extra, 8)
        let flags = ut_le32(extra, 12)
        if frame_info_size == 4 {
          match ut_fmt_from_original(marker, 0) {
            Some((pf, pl)) => {
              pix_fmt = pf
              planes = pl
              slices = ((flags >> 24) & 0xFF) + 1
              compression = flags & 1
              interlaced = (flags & 0x800) != 0
              ok = true
            }
            None => ()
          }
        }
      }
    }
  }
  let mut bit_depth = 8
  let mut has_chroma = false
  if ok {
    if pix_fmt == "yuv420p" || pix_fmt == "yuv420p10le" {
      log2_w = 1
      log2_h = 1
      has_chroma = true
    } else if pix_fmt == "yuv422p" || pix_fmt == "yuv422p10le" {
      log2_w = 1
      log2_h = 0
      has_chroma = true
    } else if pix_fmt == "yuv444p" {
      has_chroma = true
    } else if pix_fmt == "gbrp" || pix_fmt == "gbrap" {
      has_chroma = false
    } else if pix_fmt == "gbrp10le" || pix_fmt == "gbrap10le" {
      has_chroma = false
    } else {
      ok = false
    }
    if pix_fmt.contains("10le") {
      bit_depth = 10
    }
    if w <= 0 || h <= 0 {
      ok = false
    }
    if log2_w > 0 && (w & 1) != 0 {
      ok = false
    }
    if log2_h > 0 && (h & 1) != 0 {
      ok = false
    }
    if slices <= 0 || slices > 256 {
      ok = false
    }
  }
  let row_len = if w > 0 { w } else { 0 }
  {
    width: w,
    height: h,
    pix_fmt,
    bit_depth,
    planes,
    pro,
    pack,
    slices,
    compression,
    interlaced,
    frame_info_size,
    log2_chroma_w: log2_w,
    log2_chroma_h: log2_h,
    has_chroma,
    error_count: if ok {
      0
    } else {
      1
    },
    init_ok: ok,
    row_buf: FixedArray::make(row_len, 0),
    row_buf16: FixedArray::make(row_len, 0),
  }
}

///|
/// Number of decoding errors observed so far (including invalid setup).
pub fn UtVideoDecoder::error_count(self : UtVideoDecoder) -> Int32 {
  self.error_count
}

///|
/// Output pixel format name (same spelling as FFmpeg's AV_PIX_FMT names).
pub fn UtVideoDecoder::pix_fmt(self : UtVideoDecoder) -> String {
  self.pix_fmt
}

///|
fn ut_plane_dims(
  pix_fmt : String,
  plane : Int32,
  width : Int32,
  height : Int32,
) -> (Int32, Int32) {
  if plane == 0 {
    return (width, height)
  }
  if pix_fmt == "yuv420p" || pix_fmt == "yuv420p10le" {
    (width >> 1, height >> 1)
  } else if pix_fmt == "yuv422p" || pix_fmt == "yuv422p10le" {
    (width >> 1, height)
  } else {
    (width, height)
  }
}

///|
fn UtVideoDecoder::compute_cmask(
  self : UtVideoDecoder,
  plane_no : Int32,
) -> Int32 {
  // Only the 8-bit yuv420p luma plane forces aligned slice rows, matching
  // `compute_cmask` in utvideodec.c (10-bit slices do not use a mask).
  let is_luma = self.pix_fmt == "yuv420p" && plane_no == 0
  if self.interlaced {
    if is_luma {
      -4
    } else {
      -2
    }
  } else if is_luma {
    -2
  } else {
    -1
  }
}

///|
/// Decode one 8-bit plane (`utvideodec.c: decode_plane`).
fn UtVideoDecoder::decode_plane(
  self : UtVideoDecoder,
  plane_no : Int32,
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  data : Bytes,
  plane_off : Int32,
  use_pred : Bool,
  packed : Array[UtSliceRef]?,
  control : Array[UtSliceRef]?,
) -> Bool {
  let slices = self.slices
  let cmask = self.compute_cmask(plane_no)
  if self.pack {
    let packed_refs = match packed {
      Some(v) => v
      None => return false
    }
    let control_refs = match control {
      Some(v) => v
      None => return false
    }
    if packed_refs.length() < slices || control_refs.length() < slices {
      return false
    }
    let mut send = 0
    for slice in 0..<slices {
      let sstart = send
      send = (height * (slice + 1) / slices) & cmask
      let cref = control_refs[slice]
      let pref = packed_refs[slice]
      let cbits = UtLeBits::new(data, cref.start, cref.size)
      let pbits = UtLeBits::new(data, pref.start, pref.size)
      let byte_start = sstart * width
      let byte_end = send * width
      if byte_end > dst.length() {
        return false
      }
      // if (3 * ((dst + send * stride - dest + 7)/8) > get_bits_left(&cbit))
      if 3 * ((byte_end - byte_start + 7) / 8) > cbits.bits_left() {
        return false
      }
      let mut pos = byte_start
      while pos < byte_end {
        let bits = cbits.read(3)
        if bits == 0 {
          for k in 0..<8 {
            if pos + k < dst.length() {
              dst[pos + k] = 0
            }
          }
        } else {
          if (bits + 1) * 8 > pbits.bits_left() {
            return false
          }
          let sub = 0x80 >> (8 - (bits + 1))
          for k in 0..<8 {
            let raw = pbits.read(bits + 1) & 0xFF
            let add = ((raw ^ 0xFF) & sub) << (8 - bits)
            let out = (raw - sub + add) & 0xFF
            if pos + k < dst.length() {
              dst[pos + k] = out
            }
          }
        }
        pos += 8
      }
    }
    return true
  }
  if plane_off < 0 || plane_off + 256 > data.length() {
    return false
  }
  let huff = match ut_build_huff(data[plane_off:plane_off + 256], 256) {
    Some(h) => h
    None => return false
  }
  if huff.fsym >= 0 {
    let fsym = huff.fsym
    let mut send = 0
    for slice in 0..<slices {
      let sstart = send
      send = (height * (slice + 1) / slices) & cmask
      let mut prev = 0x80
      for j = sstart; j < send; j = j + 1 {
        let base = j * width
        for i in 0..<width {
          let mut pix = fsym
          if use_pred {
            prev = (prev + pix) & 0xFF
            pix = prev
          }
          dst[base + i] = pix
        }
      }
    }
    return true
  }
  let table_off = plane_off + 256
  let mut send = 0
  for slice in 0..<slices {
    let sstart = send
    send = (height * (slice + 1) / slices) & cmask
    let ds = if slice > 0 {
      ut_le32(data, table_off + slice * 4 - 4)
    } else {
      0
    }
    let de = ut_le32(data, table_off + slice * 4)
    let ssize = de - ds
    if ds < 0 || ssize <= 0 {
      return false
    }
    let abs_off = table_off + slices * 4 + ds
    if abs_off < 0 || abs_off + ssize > data.length() {
      return false
    }
    let words = (ssize + 3) / 4
    let swapped : Array[Byte] = Array::make(words * 4, b'\x00')
    for k in 0..<words {
      for j in 0..<4 {
        let idx = abs_off + k * 4 + (3 - j)
        let v = if idx < abs_off + ssize && idx < data.length() {
          data[idx].to_int()
        } else {
          0
        }
        swapped[k * 4 + j] = v.to_byte()
      }
    }
    let reader = @shared.BitReader::with_size(
      Bytes::from_array(swapped),
      ssize * 8,
    )
    let mut prev = 0x80
    for j = sstart; j < send; j = j + 1 {
      let base = j * width
      if use_pred {
        let mut i = 0
        while i < width && reader.bits_left() > 0 {
          let sym = huff.decode(reader)
          if sym < 0 {
            return false
          }
          self.row_buf[i] = sym
          i += 1
        }
        let mut acc = prev
        for x in 0..<width {
          acc = (acc + self.row_buf[x]) & 0xFF
          dst[base + x] = acc
        }
        prev = dst[base + width - 1]
      } else {
        let mut i = 0
        while i < width && reader.bits_left() > 0 {
          let sym = huff.decode(reader)
          if sym < 0 {
            return false
          }
          dst[base + i] = sym
          i += 1
        }
        prev = dst[base + width - 1]
      }
    }
  }
  true
}

///|
/// Decode one 10-bit Pro plane (`utvideodec.c: decode_plane10`). The Huffman
/// table for the plane is the 1024 bytes ending at `huff_off + 1024`.
fn UtVideoDecoder::decode_plane10(
  self : UtVideoDecoder,
  plane_no : Int32,
  dst : FixedArray[Int32],
  width : Int32,
  height : Int32,
  data : Bytes,
  plane_off : Int32,
  huff_off : Int32,
  use_pred : Bool,
) -> Bool {
  let slices = self.slices
  if huff_off < 0 || huff_off + 1024 > data.length() {
    return false
  }
  let huff = match ut_build_huff(data[huff_off:huff_off + 1024], 1024) {
    Some(h) => h
    None => return false
  }
  if huff.fsym >= 0 {
    let fsym = huff.fsym
    let mut send = 0
    for slice in 0..<slices {
      let sstart = send
      send = height * (slice + 1) / slices
      let mut prev = 0x200
      for j = sstart; j < send; j = j + 1 {
        let base = j * width
        for i in 0..<width {
          let mut pix = fsym
          if use_pred {
            prev = (prev + pix) & 0x3FF
            pix = prev
          }
          dst[base + i] = pix
        }
      }
    }
    return true
  }
  let _ = plane_no
  let mut send = 0
  for slice in 0..<slices {
    let sstart = send
    send = height * (slice + 1) / slices
    let ds = if slice > 0 {
      ut_le32(data, plane_off + slice * 4 - 4)
    } else {
      0
    }
    let de = ut_le32(data, plane_off + slice * 4)
    let ssize = de - ds
    if ds < 0 || ssize <= 0 {
      return false
    }
    let abs_off = plane_off + slices * 4 + ds
    if abs_off < 0 || abs_off + ssize > data.length() {
      return false
    }
    let words = (ssize + 3) / 4
    let swapped : Array[Byte] = Array::make(words * 4, b'\x00')
    for k in 0..<words {
      for j in 0..<4 {
        let idx = abs_off + k * 4 + (3 - j)
        let v = if idx < abs_off + ssize && idx < data.length() {
          data[idx].to_int()
        } else {
          0
        }
        swapped[k * 4 + j] = v.to_byte()
      }
    }
    let reader = @shared.BitReader::with_size(
      Bytes::from_array(swapped),
      ssize * 8,
    )
    let mut prev = 0x200
    for j = sstart; j < send; j = j + 1 {
      let base = j * width
      if use_pred {
        let mut i = 0
        while i < width && reader.bits_left() > 0 {
          let sym = huff.decode(reader)
          if sym < 0 {
            return false
          }
          self.row_buf16[i] = sym
          i += 1
        }
        let mut acc = prev
        for x in 0..<width {
          acc = (acc + self.row_buf16[x]) & 0x3FF
          dst[base + x] = acc
        }
        prev = dst[base + width - 1]
      } else {
        let mut i = 0
        while i < width && reader.bits_left() > 0 {
          let sym = huff.decode(reader)
          if sym < 0 {
            return false
          }
          dst[base + i] = sym
          i += 1
        }
        prev = dst[base + width - 1]
      }
    }
  }
  true
}

///|
/// Pack the reconstructed planes into a `UtVideoFrame`.
fn UtVideoDecoder::pack_output(
  self : UtVideoDecoder,
  planes_data : Array[FixedArray[Int32]],
  width : Int32,
  height : Int32,
) -> UtVideoFrame {
  let mut total = 0
  for i in 0..<self.planes {
    let (pw, ph) = ut_plane_dims(self.pix_fmt, i, width, height)
    total += pw * ph
  }
  let out : Array[Byte] = if self.bit_depth == 10 {
    Array::make(total * 2, b'\x00')
  } else {
    Array::make(total, b'\x00')
  }
  let mut p = 0
  for i in 0..<self.planes {
    let (pw, ph) = ut_plane_dims(self.pix_fmt, i, width, height)
    let src = planes_data[i]
    let count = pw * ph
    if self.bit_depth == 10 {
      for k in 0..<count {
        let v = src[k] & 0xFFFF
        out[p] = (v & 0xFF).to_byte()
        out[p + 1] = ((v >> 8) & 0xFF).to_byte()
        p += 2
      }
    } else {
      for k in 0..<count {
        out[p] = (src[k] & 0xFF).to_byte()
        p += 1
      }
    }
  }
  {
    width,
    height,
    pix_fmt: self.pix_fmt,
    bit_depth: self.bit_depth,
    log2_chroma_w: self.log2_chroma_w,
    log2_chroma_h: self.log2_chroma_h,
    has_chroma: self.has_chroma,
    data: Bytes::from_array(out),
  }
}

///|
fn UtVideoDecoder::decode_one(
  self : UtVideoDecoder,
  data : Bytes,
) -> UtVideoFrame? {
  let n = data.length()
  let planes = self.planes
  let plane_start = FixedArray::make(planes + 1, 0)
  let packed_refs : Array[Array[UtSliceRef]] = []
  let control_refs : Array[Array[UtSliceRef]] = []
  let mut frame_info = 0
  let mut slices = self.slices
  if self.pack {
    if n < 8 || data[0].to_int() != 1 {
      return None
    }
    let offset = ut_le32(data, 4)
    if offset < 0 || offset + 8 >= n {
      return None
    }
    let tail = 8 + offset
    let nb_cbs = ut_le32(data, tail)
    if nb_cbs < 0 || nb_cbs > offset {
      return None
    }
    let packed_start = 8
    let control_start = 8 + offset - nb_cbs
    let mut left = control_start - packed_start
    if left < 0 {
      return None
    }
    let mut poff = packed_start
    let mut p = tail + 4
    for _i in 0..<planes {
      let row : Array[UtSliceRef] = []
      for _j in 0..<slices {
        if p + 4 > n {
          return None
        }
        let sz = ut_le32(data, p)
        p += 4
        if sz < 0 || sz > left {
          return None
        }
        left -= sz
        row.push({ start: poff, size: sz, })
        poff += sz
      }
      packed_refs.push(row)
    }
    let mut cleft = n - control_start
    if cleft < 0 {
      return None
    }
    let mut coff = control_start
    for _i in 0..<planes {
      let row : Array[UtSliceRef] = []
      for _j in 0..<slices {
        if p + 4 > n {
          return None
        }
        let sz = ut_le32(data, p)
        p += 4
        if sz < 0 || sz > cleft {
          return None
        }
        cleft -= sz
        row.push({ start: coff, size: sz, })
        coff += sz
      }
      control_refs.push(row)
    }
    // frame_info = (PRED_GRADIENT << 8) for packed frames.
    frame_info = 2 << 8
  } else if self.pro {
    if n < self.frame_info_size {
      return None
    }
    let mut pos = 0
    frame_info = ut_le32(data, pos)
    pos += 4
    slices = ((frame_info >> 16) & 0xFF) + 1
    self.slices = slices
    for i in 0..<planes {
      plane_start[i] = pos
      if n - pos < 1024 + 4 * slices {
        return None
      }
      let mut slice_start = 0
      let mut slice_end = 0
      for j in 0..<slices {
        slice_end = ut_le32(data, pos + j * 4)
        if slice_end < slice_start || n - (pos + (j + 1) * 4) < slice_end + 1024 {
          return None
        }
        slice_start = slice_end
      }
      let plane_size = slice_end
      pos += slices * 4 + plane_size + 1024
      if pos > n {
        return None
      }
    }
    plane_start[planes] = pos
  } else {
    let mut pos = 0
    for i in 0..<planes {
      plane_start[i] = pos
      if n - pos < 256 + 4 * slices {
        return None
      }
      pos += 256
      let mut slice_start = 0
      let mut slice_end = 0
      for j in 0..<slices {
        slice_end = ut_le32(data, pos + j * 4)
        if slice_end < slice_start || n - (pos + (j + 1) * 4) < slice_end {
          return None
        }
        slice_start = slice_end
      }
      let plane_size = slice_end
      pos += slices * 4 + plane_size
      if pos > n {
        return None
      }
    }
    plane_start[planes] = pos
    if n - pos < self.frame_info_size {
      return None
    }
    frame_info = ut_le32(data, pos)
  }
  let frame_pred = (frame_info >> 8) & 3
  let use_pred = frame_pred == 1
  // Build zeroed output planes.
  let planes_data : Array[FixedArray[Int32]] = []
  for i in 0..<planes {
    let (pw, ph) = ut_plane_dims(self.pix_fmt, i, self.width, self.height)
    planes_data.push(FixedArray::make(pw * ph, 0))
  }
  let is_rgb = self.pix_fmt == "gbrp" ||
    self.pix_fmt == "gbrap" ||
    self.pix_fmt == "gbrp10le" ||
    self.pix_fmt == "gbrap10le"
  if self.bit_depth == 10 {
    for i in 0..<planes {
      let (pw, ph) = ut_plane_dims(self.pix_fmt, i, self.width, self.height)
      let huff_off = plane_start[i + 1] - 1024
      if !self.decode_plane10(
          i,
          planes_data[i],
          pw,
          ph,
          data,
          plane_start[i],
          huff_off,
          use_pred,
        ) {
        return None
      }
    }
    if is_rgb {
      ut_restore_rgb_planes10(planes_data, self.width * self.height)
    }
  } else {
    for i in 0..<planes {
      let (pw, ph) = ut_plane_dims(self.pix_fmt, i, self.width, self.height)
      let p_arr = packed_refs.get(i)
      let c_arr = control_refs.get(i)
      if !self.decode_plane(
          i,
          planes_data[i],
          pw,
          ph,
          data,
          plane_start[i],
          use_pred,
          p_arr,
          c_arr,
        ) {
        return None
      }
      let rmode = if self.pix_fmt == "yuv420p" && i != 0 { 1 } else { 0 }
      if frame_pred == 3 {
        if self.interlaced {
          ut_restore_median_il(planes_data[i], pw, ph, slices, rmode)
        } else {
          ut_restore_median(planes_data[i], pw, ph, slices, rmode)
        }
      } else if frame_pred == 2 {
        if self.interlaced {
          ut_restore_gradient_il(planes_data[i], pw, ph, slices, rmode)
        } else {
          ut_restore_gradient(planes_data[i], pw, ph, slices, rmode)
        }
      }
    }
    if is_rgb {
      ut_restore_rgb_planes(planes_data, self.width * self.height)
    }
  }
  Some(self.pack_output(planes_data, self.width, self.height))
}

///|
/// Decode one Ut Video packet (one AVI chunk payload). Returns the decoded
/// frame on success, or an empty array and increments `error_count` when the
/// packet is malformed or the decoder was initialized with invalid setup.
pub fn UtVideoDecoder::decode(
  self : UtVideoDecoder,
  data : Bytes,
) -> Array[UtVideoFrame] {
  if !self.init_ok {
    return []
  }
  match self.decode_one(data) {
    Some(frame) => [frame]
    None => {
      self.error_count += 1
      []
    }
  }
}
