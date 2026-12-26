///|
/// Full-build compatibility dispatch for aptX (patent-free Classic aptX in
/// `restricted/` vs aptX HD in `pending_review/`).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub struct AptxDecoder {
  hd : Bool
  priv classic : AptxClassicDecoder
  priv hd_dec : @pending_audio_decode.AptxHdDecoder
}

///|
pub fn AptxDecoder::new(hd~ : Bool = false) -> AptxDecoder {
  {
    hd,
    classic: AptxClassicDecoder::new(),
    hd_dec: @pending_audio_decode.AptxHdDecoder::new(),
  }
}

///|
pub fn AptxDecoder::decode_packet(
  self : AptxDecoder,
  data : BytesView,
) -> Result[AptxAudio, String] {
  if self.hd {
    self.hd_dec.decode_packet(data)
  } else {
    self.classic.decode_packet(data)
  }
}

///|
pub fn ff_aptx_decode(
  data : Bytes,
  hd~ : Bool = false,
) -> Result[AptxAudio, String] {
  if hd {
    @pending_audio_decode.ff_aptx_hd_decode(data)
  } else {
    ff_aptx_classic_decode(data)
  }
}

///|
pub fn encode_aptx(
  left : ArrayView[Int32],
  right : ArrayView[Int32],
  hd~ : Bool = false,
) -> Result[Bytes, String] {
  if hd {
    @pending_audio_encode.encode_aptx_hd(left, right)
  } else {
    encode_aptx_classic(left, right)
  }
}
