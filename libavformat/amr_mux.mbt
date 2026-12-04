///|
/// MoonBit port of the FFmpeg 9.0.3 RFC 3267 AMR / AMR-WB muxer
/// (`libavformat/amr.c`) and 3GPP `.3gp` AMR container muxer
/// (`libavformat/movenc.c`: `samr`/`sawb` + `damr`).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
fn amr_mux_nb_frame_size(mode : Int32) -> Int32 {
  match mode {
    0 => 13
    1 => 14
    2 => 16
    3 => 18
    4 => 20
    5 => 21
    6 => 27
    7 => 32
    8 => 6
    9 | 10 | 11 | 12 | 13 | 14 | 15 => 1
    _ => -1
  }
}

///|
fn amr_mux_wb_frame_size(mode : Int32) -> Int32 {
  match mode {
    0 => 18
    1 => 24
    2 => 33
    3 => 37
    4 => 41
    5 => 47
    6 => 51
    7 => 59
    8 => 61
    9 => 6
    10 | 11 | 12 | 13 | 14 | 15 => 1
    _ => -1
  }
}

///|
fn amr_mux_validate_frame(
  frame : Bytes,
  wideband : Bool,
) -> Result[Unit, String] {
  if frame.is_empty() {
    return Err("amr mux: empty frame")
  }
  let mode = (frame[0].to_int() >> 3) & 0x0F
  let expected = if wideband {
    amr_mux_wb_frame_size(mode)
  } else {
    amr_mux_nb_frame_size(mode)
  }
  if expected < 0 || frame.length() != expected {
    return Err("amr mux: frame size does not match AMR header mode")
  }
  Ok(())
}

///|
/// Streaming RFC 3267 raw `.amr` / `.awb` container muxer (`amr.c`).
pub struct AmrMuxer {
  priv wideband : Bool
  priv buf : Array[Byte]
}

///|
/// Create a new `.amr` (AMR-NB, `wideband=false`) or `.awb` (AMR-WB,
/// `wideband=true`) muxer and write its RFC 3267 magic header.
pub fn AmrMuxer::new(wideband~ : Bool = false) -> AmrMuxer {
  let magic = if wideband { b"#!AMR-WB\n" } else { b"#!AMR\n" }
  let buf : Array[Byte] = []
  for b in magic {
    buf.push(b)
  }
  { wideband, buf, }
}

///|
/// Append one RFC 3267 speech/SID/NO_DATA frame after checking its header size.
pub fn AmrMuxer::write_packet(
  self : AmrMuxer,
  frame : Bytes,
) -> Result[Unit, String] {
  match amr_mux_validate_frame(frame, self.wideband) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  for b in frame {
    self.buf.push(b)
  }
  Ok(())
}

///|
/// Finalize and return the raw `.amr` / `.awb` file bytes.
pub fn AmrMuxer::finish(self : AmrMuxer) -> Bytes {
  Bytes::from_array(self.buf)
}

///|
/// Mux pre-encoded AMR-NB or AMR-WB frames into a raw RFC 3267 `.amr`/`.awb`
/// file.
pub fn av_amr_mux(
  frames : Array[Bytes],
  wideband~ : Bool = false,
) -> Result[Bytes, String] {
  let mux = AmrMuxer::new(wideband~)
  for f in frames {
    match mux.write_packet(f) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(mux.finish())
}

///|
fn tgp_u16be(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push((v & 0xFFU).to_byte())
}

///|
fn tgp_u32be(out : Array[Byte], v : UInt32) -> Unit {
  out.push(((v >> 24) & 0xFFU).to_byte())
  out.push(((v >> 16) & 0xFFU).to_byte())
  out.push(((v >> 8) & 0xFFU).to_byte())
  out.push((v & 0xFFU).to_byte())
}

///|
fn tgp_fourcc(out : Array[Byte], tag : String) -> Unit {
  for i in 0..<4 {
    out.push((tag[i].to_int() & 0xFF).to_byte())
  }
}

///|
fn tgp_box(tag : String, body : Array[Byte]) -> Array[Byte] {
  let out : Array[Byte] = []
  tgp_u32be(out, (8 + body.length()).reinterpret_as_uint())
  tgp_fourcc(out, tag)
  for b in body {
    out.push(b)
  }
  out
}

///|
fn tgp_full_box(
  tag : String,
  version : Int32,
  flags : UInt32,
  body : Array[Byte],
) -> Array[Byte] {
  let inner : Array[Byte] = []
  inner.push((version & 0xFF).to_byte())
  inner.push(((flags >> 16) & 0xFFU).to_byte())
  inner.push(((flags >> 8) & 0xFFU).to_byte())
  inner.push((flags & 0xFFU).to_byte())
  for b in body {
    inner.push(b)
  }
  tgp_box(tag, inner)
}

///|
fn tgp_append(dst : Array[Byte], src : Array[Byte]) -> Unit {
  for b in src {
    dst.push(b)
  }
}

///|
/// Build a 3GPP `.3gp` container holding one mono AMR-NB (`samr`, 8 kHz,
/// 160 samples/frame) or AMR-WB (`sawb`, 16 kHz, 320 samples/frame) audio
/// track (`movenc.c`: `ftyp` `3gp4` + `moov` with `damr` + `mdat`).
pub fn av_3gp_mux_amr(
  frames : Array[Bytes],
  wideband~ : Bool = false,
) -> Result[Bytes, String] {
  if frames.is_empty() {
    return Err("3gp mux: expected at least one AMR frame")
  }
  for f in frames {
    match amr_mux_validate_frame(f, wideband) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  let sample_rate = if wideband { 16000 } else { 8000 }
  let frame_samples = if wideband { 320 } else { 160 }
  let total_samples = frames.length().to_int64() * frame_samples.to_int64()
  let duration_ms = total_samples * 1000L / sample_rate.to_int64()

  // 1. ftyp (`3gp4`, compatible with `isom`, `iso2`, `3gp4`)
  let ftyp_body : Array[Byte] = []
  tgp_fourcc(ftyp_body, "3gp4")
  tgp_u32be(ftyp_body, 0x00000200U)
  tgp_fourcc(ftyp_body, "isom")
  tgp_fourcc(ftyp_body, "iso2")
  tgp_fourcc(ftyp_body, "3gp4")
  let ftyp = tgp_box("ftyp", ftyp_body)

  // 2. mdat
  let mdat_body : Array[Byte] = []
  for f in frames {
    for b in f {
      mdat_body.push(b)
    }
  }
  let mdat = tgp_box("mdat", mdat_body)
  let mdat_data_offset = (ftyp.length() + 8).reinterpret_as_uint()

  // 3. damr box (`mov_write_amr_tag` in movenc.c, 17 bytes)
  let damr_body : Array[Byte] = []
  tgp_fourcc(damr_body, "FFMP")
  damr_body.push(b'\x00') // decoder version
  tgp_u16be(damr_body, 0x81FFU) // mode_set (all modes)
  damr_body.push(b'\x00') // mode_change_period
  damr_body.push(b'\x01') // frames_per_sample
  let damr = tgp_box("damr", damr_body)

  // AudioSampleEntry (`samr` or `sawb`)
  let entry_body : Array[Byte] = []
  for _ in 0..<6 {
    entry_body.push(b'\x00')
  }
  tgp_u16be(entry_body, 1U) // data_reference_index
  tgp_u32be(entry_body, 0U) // reserved[0]
  tgp_u32be(entry_body, 0U) // reserved[1]
  tgp_u16be(entry_body, 1U) // channelcount = 1 (mono)
  tgp_u16be(entry_body, 16U) // samplesize = 16
  tgp_u16be(entry_body, 0U) // pre_defined
  tgp_u16be(entry_body, 0U) // reserved
  tgp_u32be(entry_body, sample_rate.reinterpret_as_uint() << 16) // samplerate 16.16
  tgp_append(entry_body, damr)
  let sample_entry = tgp_box(if wideband { "sawb" } else { "samr" }, entry_body)

  // stsd
  let stsd_body : Array[Byte] = []
  tgp_u32be(stsd_body, 1U)
  tgp_append(stsd_body, sample_entry)
  let stsd = tgp_full_box("stsd", 0, 0U, stsd_body)

  // stts
  let stts_body : Array[Byte] = []
  tgp_u32be(stts_body, 1U)
  tgp_u32be(stts_body, frames.length().reinterpret_as_uint())
  tgp_u32be(stts_body, frame_samples.reinterpret_as_uint())
  let stts = tgp_full_box("stts", 0, 0U, stts_body)

  // stsc (1 chunk holding all samples)
  let stsc_body : Array[Byte] = []
  tgp_u32be(stsc_body, 1U)
  tgp_u32be(stsc_body, 1U)
  tgp_u32be(stsc_body, frames.length().reinterpret_as_uint())
  tgp_u32be(stsc_body, 1U)
  let stsc = tgp_full_box("stsc", 0, 0U, stsc_body)

  // stsz
  let stsz_body : Array[Byte] = []
  tgp_u32be(stsz_body, 0U) // variable per-sample sizes
  tgp_u32be(stsz_body, frames.length().reinterpret_as_uint())
  for f in frames {
    tgp_u32be(stsz_body, f.length().reinterpret_as_uint())
  }
  let stsz = tgp_full_box("stsz", 0, 0U, stsz_body)

  // stco (single chunk at mdat payload start)
  let stco_body : Array[Byte] = []
  tgp_u32be(stco_body, 1U)
  tgp_u32be(stco_body, mdat_data_offset)
  let stco = tgp_full_box("stco", 0, 0U, stco_body)

  // stbl
  let stbl_body : Array[Byte] = []
  tgp_append(stbl_body, stsd)
  tgp_append(stbl_body, stts)
  tgp_append(stbl_body, stsc)
  tgp_append(stbl_body, stsz)
  tgp_append(stbl_body, stco)
  let stbl = tgp_box("stbl", stbl_body)

  // dinf / dref / url
  let url = tgp_full_box("url ", 0, 1U, [])
  let dref_body : Array[Byte] = []
  tgp_u32be(dref_body, 1U)
  tgp_append(dref_body, url)
  let dref = tgp_full_box("dref", 0, 0U, dref_body)
  let dinf = tgp_box("dinf", dref)

  // smhd
  let smhd = tgp_full_box("smhd", 0, 0U, [b'\x00', b'\x00', b'\x00', b'\x00'])

  // minf
  let minf_body : Array[Byte] = []
  tgp_append(minf_body, smhd)
  tgp_append(minf_body, dinf)
  tgp_append(minf_body, stbl)
  let minf = tgp_box("minf", minf_body)

  // hdlr
  let hdlr_body : Array[Byte] = []
  tgp_u32be(hdlr_body, 0U)
  tgp_fourcc(hdlr_body, "soun")
  tgp_u32be(hdlr_body, 0U)
  tgp_u32be(hdlr_body, 0U)
  tgp_u32be(hdlr_body, 0U)
  let hdlr_name = "SoundHandler"
  for i in 0..<hdlr_name.length() {
    hdlr_body.push((hdlr_name[i].to_int() & 0xFF).to_byte())
  }
  hdlr_body.push(b'\x00')
  let hdlr = tgp_full_box("hdlr", 0, 0U, hdlr_body)

  // mdhd
  let mdhd_body : Array[Byte] = []
  tgp_u32be(mdhd_body, 0U) // creation_time
  tgp_u32be(mdhd_body, 0U) // modification_time
  tgp_u32be(mdhd_body, sample_rate.reinterpret_as_uint())
  tgp_u32be(mdhd_body, total_samples.to_int().reinterpret_as_uint())
  tgp_u16be(mdhd_body, 0x55C4U) // language = "und"
  tgp_u16be(mdhd_body, 0U)
  let mdhd = tgp_full_box("mdhd", 0, 0U, mdhd_body)

  // mdia
  let mdia_body : Array[Byte] = []
  tgp_append(mdia_body, mdhd)
  tgp_append(mdia_body, hdlr)
  tgp_append(mdia_body, minf)
  let mdia = tgp_box("mdia", mdia_body)

  // tkhd
  let tkhd_body : Array[Byte] = []
  tgp_u32be(tkhd_body, 0U) // creation_time
  tgp_u32be(tkhd_body, 0U) // modification_time
  tgp_u32be(tkhd_body, 1U) // track_id = 1
  tgp_u32be(tkhd_body, 0U) // reserved
  tgp_u32be(tkhd_body, duration_ms.to_int().reinterpret_as_uint())
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u16be(tkhd_body, 0U) // layer
  tgp_u16be(tkhd_body, 1U) // alternate_group
  tgp_u16be(tkhd_body, 0x0100U) // volume = 1.0
  tgp_u16be(tkhd_body, 0U) // reserved
  // Identity matrix (9 x uint32)
  tgp_u32be(tkhd_body, 0x00010000U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0x00010000U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0U)
  tgp_u32be(tkhd_body, 0x40000000U)
  tgp_u32be(tkhd_body, 0U) // width
  tgp_u32be(tkhd_body, 0U) // height
  let tkhd = tgp_full_box("tkhd", 0, 3U, tkhd_body)

  // trak
  let trak_body : Array[Byte] = []
  tgp_append(trak_body, tkhd)
  tgp_append(trak_body, mdia)
  let trak = tgp_box("trak", trak_body)

  // mvhd
  let mvhd_body : Array[Byte] = []
  tgp_u32be(mvhd_body, 0U) // creation_time
  tgp_u32be(mvhd_body, 0U) // modification_time
  tgp_u32be(mvhd_body, 1000U) // movie timescale = 1000
  tgp_u32be(mvhd_body, duration_ms.to_int().reinterpret_as_uint())
  tgp_u32be(mvhd_body, 0x00010000U) // rate = 1.0
  tgp_u16be(mvhd_body, 0x0100U) // volume = 1.0
  for _ in 0..<10 {
    mvhd_body.push(b'\x00')
  }
  tgp_u32be(mvhd_body, 0x00010000U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0x00010000U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0U)
  tgp_u32be(mvhd_body, 0x40000000U)
  for _ in 0..<24 {
    mvhd_body.push(b'\x00')
  }
  tgp_u32be(mvhd_body, 2U) // next_track_id
  let mvhd = tgp_full_box("mvhd", 0, 0U, mvhd_body)

  // moov
  let moov_body : Array[Byte] = []
  tgp_append(moov_body, mvhd)
  tgp_append(moov_body, trak)
  let moov = tgp_box("moov", moov_body)

  let out : Array[Byte] = []
  tgp_append(out, ftyp)
  tgp_append(out, mdat)
  tgp_append(out, moov)
  Ok(Bytes::from_array(out))
}

///|
/// Re-mux a raw `.amr` or `.awb` file into a 3GPP `.3gp` container.
pub fn av_3gp_mux_amr_file(amr_data : Bytes) -> Result[Bytes, String] {
  let track = match av_amr_open(amr_data) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let wideband = track.codec == "amrwb" || track.codec == "amr_wb"
  let frames : Array[Bytes] = []
  for f in track.frames {
    let s = f.pos.to_int()
    frames.push(amr_data[s:s + f.size].to_owned())
  }
  av_3gp_mux_amr(frames, wideband~)
}
