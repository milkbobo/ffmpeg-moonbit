///|
/// IEC 61937 wrapping adapted from FFmpeg `libavformat/spdifenc.c`
/// (LGPL-2.1-or-later, copyright Bartlomiej Wolowiec, Anssi Hannula,
/// and Carl Eugen Hoyos).
fn spdif_write_burst(
  out : Array[Byte],
  payload : BytesView,
  kind : Int32,
  big_endian~ : Bool,
  payload_little_endian~ : Bool = false,
) -> Result[Unit, String] {
  let data_type = kind & 0xff
  let period = if data_type == 0x16 {
    spdif_mat_burst_size
  } else {
    guard spdif_burst_period(kind) is Some(period) else {
      return Err("spdif: unsupported burst type")
    }
    period
  }
  let size = payload.length()
  let aligned_size = (size + 1) & -2
  guard aligned_size <= period - 8 else {
    return Err("spdif: payload exceeds burst capacity")
  }
  let length_code = match data_type {
    0x11 => @patented_format_encode.spdif_dtshd_length_code(size)
    0x15 | 0x16 => size
    _ => aligned_size * 8
  }
  guard length_code <= 0xffff else {
    return Err("spdif: payload exceeds length field")
  }
  guard out.length() <= 0x7fffffff - period else {
    return Err("spdif: output too large")
  }
  wav_mux_w16(out, 0xf872, big_endian)
  wav_mux_w16(out, 0x4e1f, big_endian)
  wav_mux_w16(out, kind, big_endian)
  wav_mux_w16(out, length_code, big_endian)
  let swap = if big_endian == payload_little_endian { 1 } else { 0 }
  for i in 0..<(size & -2) {
    out.push(payload[i ^ swap])
  }
  if size % 2 != 0 {
    wav_mux_w16(out, payload[size - 1].to_int() << 8, big_endian)
  }
  for _ in 0..<(period - 8 - aligned_size) {
    out.push(0)
  }
  Ok(())
}

///|
/// Wrap contiguous AC-3, independent E-AC-3, DTS core, MPEG audio, or ADTS AAC
/// as IEC 61937. The default carrier is little-endian. E-AC-3 frames must fill
/// bursts of 1536 samples.
/// A positive `dtshd_rate` up to 768000 Hz writes DTS type IV.
/// It accepts 16-bit BE DTS cores with optional EXSS and uses the core alone
/// for packets whose extensions exceed the selected burst capacity.
/// `codec="truehd"` emits complete Dolby MAT bursts and omits any partial tail.
pub fn av_spdif_mux(
  data : Bytes,
  codec~ : String,
  big_endian~ : Bool = false,
  dtshd_rate~ : Int32 = 0,
) -> Result[Bytes, String] {
  if dtshd_rate != 0 {
    guard codec == "dts" && dtshd_rate > 0 && dtshd_rate <= 768000 else {
      return Err(
        "spdif: DTS type IV requires DTS and a carrier rate of 1 to 768000 Hz",
      )
    }
    let out : Array[Byte] = []
    return @patented_format_encode.spdif_mux_dtshd(
      data[:],
      dtshd_rate,
      spdif_dts_core,
      (payload, kind) => spdif_write_burst(out, payload, kind, big_endian~),
    ).map(_ => Bytes::from_array(out))
  }
  if codec == "truehd" {
    return spdif_mux_truehd(data, big_endian)
  }
  if codec == "aac" {
    let track = match adts_open(data, for_playback=false) {
      Ok(track) => track
      Err(error) => return Err(error)
    }
    let out : Array[Byte] = []
    return @patented_format_encode.spdif_mux_aac_frames(data, track.frames, (
      payload,
      kind,
    ) => spdif_write_burst(out, payload, kind, big_endian~)).map(_ => {
      Bytes::from_array(out)
    })
  }
  // AC-3/E-AC-3/DTS-core stream handling lives in
  // `pending_review/format_encode`; the facade keeps the MPEG path and the
  // shared burst writer.
  if codec == "dts" {
    let out : Array[Byte] = []
    return spdif_mux_dts_core_stream(
      data,
      write_burst=(payload, kind, payload_little_endian) =>
        spdif_write_burst(
          out,
          payload,
          kind,
          big_endian~,
          payload_little_endian~,
        ),
    ).map(_ => Bytes::from_array(out))
  }
  if codec == "ac3" || codec == "eac3" {
    let out : Array[Byte] = []
    return spdif_mux_ac3_stream(
      data,
      codec~,
      write_burst=(payload, kind, _) =>
        spdif_write_burst(out, payload, kind, big_endian~),
    ).map(_ => Bytes::from_array(out))
  }
  let indexed = match codec {
    "mp1" | "mp2" | "mp3" =>
      match mpa_open(data, for_transport=true) {
        Ok(track) if track.codec == codec => Ok(track.frames)
        Ok(_) => Err("spdif: stream does not match requested codec")
        Err(e) => Err(e)
      }
    _ => return Err("spdif: unsupported codec")
  }
  let frames = match indexed {
    Ok(frames) => frames
    Err(e) => return Err(e)
  }
  let out : Array[Byte] = []
  let mut end = 0
  for frame in frames {
    let start = end
    guard frame.pos == start.to_int64() else {
      return Err("spdif: expected contiguous frames")
    }
    end += frame.size
    let payload = data[start:end]
    if spdif_write_burst(out, payload, spdif_mpeg_kind(payload), big_endian~)
      is Err(e) {
      return Err(e)
    }
  }
  guard end == data.length() else { return Err("spdif: trailing coded data") }
  Ok(Bytes::from_array(out))
}

///|
/// Wrap AC-3 or E-AC-3 frames using a caller-supplied burst writer.
pub fn spdif_mux_ac3_stream(
  data : Bytes,
  codec~ : String,
  write_burst~ : (BytesView, Int32, Bool) -> Result[Unit, String],
) -> Result[Unit, String] {
  let track = match av_ac3_open_fixed(data) {
    Ok(track) => track
    Err(e) => return Err(e)
  }
  guard track.codec == codec else {
    return Err("spdif: stream does not match requested codec")
  }
  @pending_format_encode.spdif_mux_ac3_frames(
    data,
    track.frames[:],
    codec~,
    write_burst~,
  )
}

///|
/// Wrap DTS core frames using a caller-supplied burst writer.
pub fn spdif_mux_dts_core_stream(
  data : Bytes,
  write_burst~ : (BytesView, Int32, Bool) -> Result[Unit, String],
) -> Result[Unit, String] {
  let track = match dts_open(data[:], max_tail_padding=0) {
    Ok(track) => track
    Err(e) => return Err(e)
  }
  @pending_format_encode.spdif_mux_dts_core_frames(
    data,
    track.frames[:],
    write_burst~,
  )
}
