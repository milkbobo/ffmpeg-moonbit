// AAC audio-tag framing moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/flvenc.c. LGPL-2.1-or-later.
// Copyright (c) 2003 The FFmpeg Project.
// Distributed WITHOUT ANY WARRANTY.

///|
pub struct FlvAacWriter {
  priv rate : Int64
  priv mut samples : Int64
  priv data : Array[Byte]
}

///|
pub fn FlvAacWriter::new(
  sample_rate : Int32,
  channels : Int32,
) -> Result[FlvAacWriter, String] {
  guard sample_rate > 0 && (channels == 1 || channels == 2) else {
    return Err("flv: invalid AAC stream parameters")
  }
  let data = flv_audio_header.to_array()
  let config = Bytes::from_array(mp4_av_asc(sample_rate, channels))
  // AAC has a fixed SoundFormat/Rate/Size/Type byte in the FLV header.
  if flv_write_audio_tag(data, 0L, b"\xaf\x00", config[:]) is Err(error) {
    return Err(error)
  }
  Ok({ rate: sample_rate.to_int64(), samples: 0L, data, })
}

///|
pub fn FlvAacWriter::write_packet(
  self : FlvAacWriter,
  payload : BytesView,
) -> Result[Unit, String] {
  let pts = @libavutil.av_rescale(self.samples, 1000L, self.rate)
  if flv_write_audio_tag(self.data, pts, b"\xaf\x01", payload) is Err(error) {
    return Err(error)
  }
  self.samples += 1024L
  Ok(())
}

///|
pub fn FlvAacWriter::finish(self : FlvAacWriter) -> Bytes {
  Bytes::from_array(self.data)
}
