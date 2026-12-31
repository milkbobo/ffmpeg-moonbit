// ISO/IEC 11172-2 (MPEG-1 Video) encoder on top of the shared I/P/B picture
// coding of `Mpeg2Encoder`. Derived from FFmpeg libavcodec/mpeg12enc.c:
// Copyright (c) 2000,2001 Fabrice Bellard
// Copyright (c) 2002-2004 Michael Niedermayer <michaelni@gmx.at>
//
// This file is part of FFmpeg.
//
// FFmpeg is free software; you can redistribute it and/or
// modify it under the terms of the GNU Lesser General Public
// License as published by the Free Software Foundation; either
// version 2.1 of the License, or (at your option) any later version.
//
// This file is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the GNU
// Lesser General Public License for more details.
//
// LGPL-2.1-or-later. See LICENSE.md.

///|
/// MPEG-1 Video encoder with I, P and B pictures.
///
/// Scope: 8-bit planar YUV 4:2:0 progressive frame pictures, matching the
/// MPEG-1 Video syntax (no sequence/picture coding extensions, the f_code in
/// the picture header, MPEG-1 block escapes with 8/16-bit levels and oddified
/// reconstruction without mismatch control). Quantiser matrices and the
/// linear `quantiser_scale_code` (1..=31, step `2 * code`) follow MPEG-1.
/// Optional integer and half-pixel motion search as in `Mpeg2Encoder`.
/// The sequence header carries no MPEG-2 extension; FFmpeg's `mpeg1video`
/// decoder and this repository's `Mpeg12Decoder` decode the stream.
pub struct Mpeg1Encoder {
  inner : Mpeg2Encoder
}

///|
pub fn Mpeg1Encoder::new(width : Int, height : Int) -> Mpeg1Encoder raise {
  if width <= 0 || height <= 0 || width > 4095 || height > 2800 {
    fail("Mpeg1Encoder: width must be in 1..=4095 and height in 1..=2800")
  }
  let mb_width = (width + 15) / 16
  let mb_height = (height + 15) / 16
  if mb_width * mb_height > 8192 {
    fail("Mpeg1Encoder: picture has too many macroblocks")
  }
  let inner = Mpeg2Encoder::new(width, height)
  inner.mpeg1 = true
  { inner, }
}

///|
/// `sequence_header` followed by a closed GOP header. Emit once before the
/// pictures of an elementary stream.
pub fn Mpeg1Encoder::sequence_header(self : Mpeg1Encoder) -> Bytes {
  self.inner.sequence_header()
}

///|
/// Encode one 8-bit planar 4:2:0 frame as an MPEG-1 I picture.
pub fn Mpeg1Encoder::encode_frame(
  self : Mpeg1Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  self.inner.encode_frame(y, u, v)
}

///|
/// Encode one 8-bit planar 4:2:0 frame as an MPEG-1 P picture referring to
/// the previously encoded I or P picture.
pub fn Mpeg1Encoder::encode_p_frame(
  self : Mpeg1Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
) -> Bytes raise {
  self.inner.encode_p_frame(y, u, v)
}

///|
/// Encode one 8-bit planar 4:2:0 frame as an MPEG-1 B picture between the two
/// reference pictures. `temporal_reference` is the display-order index
/// (0..=1023) of this picture in its GOP.
pub fn Mpeg1Encoder::encode_b_frame(
  self : Mpeg1Encoder,
  y : Bytes,
  u : Bytes,
  v : Bytes,
  temporal_reference~ : Int,
) -> Bytes raise {
  self.inner.encode_b_frame(y, u, v, temporal_reference~)
}

///|
/// Set the display-order temporal reference for the next I or P picture.
pub fn Mpeg1Encoder::set_temporal_reference(
  self : Mpeg1Encoder,
  temporal_reference : Int,
) -> Unit raise {
  if temporal_reference < 0 || temporal_reference > 1023 {
    fail("Mpeg1Encoder: temporal reference must be in 0..=1023")
  }
  self.inner.set_temporal_reference(temporal_reference)
}

///|
/// `code` is the 5-bit `quantiser_scale_code` (1..=31). MPEG-1 always uses
/// linear quantisation: the effective step is `2 * code`.
pub fn Mpeg1Encoder::set_quantiser_scale_code(
  self : Mpeg1Encoder,
  code : Int,
) -> Unit raise {
  if code < 1 || code > 31 {
    fail("Mpeg1Encoder: quantiser_scale_code must be 1..=31")
  }
  self.inner.set_quantiser_scale_code(code)
}

///|
pub fn Mpeg1Encoder::set_frame_rate_code(self : Mpeg1Encoder, code : Int) -> Unit raise {
  if code < 1 || code > 8 {
    fail("Mpeg1Encoder: frame_rate_code must be 1..=8")
  }
  self.inner.set_frame_rate_code(code)
}

///|
pub fn Mpeg1Encoder::set_aspect_ratio(self : Mpeg1Encoder, aspect : Int) -> Unit raise {
  if aspect < 1 || aspect > 14 {
    fail("Mpeg1Encoder: aspect_ratio_information must be 1..=14")
  }
  self.inner.set_aspect_ratio(aspect)
}

///|
/// Set a row-major 8x8 intra quantizer matrix before encoding.
pub fn Mpeg1Encoder::set_intra_matrix(
  self : Mpeg1Encoder,
  matrix : Array[Int],
) -> Unit raise {
  if self.inner.has_ref {
    fail("Mpeg1Encoder: quantizer matrices cannot change after encoding begins")
  }
  if matrix.length() != 64 ||
    matrix[0] != 8 ||
    !matrix.all(value => value >= 1 && value <= 255) {
    fail(
      "Mpeg1Encoder: intra matrix must contain 64 values in 1..=255 and start with 8",
    )
  }
  self.inner.set_intra_matrix(matrix)
}

///|
/// Set a row-major 8x8 non-intra quantizer matrix before encoding.
pub fn Mpeg1Encoder::set_inter_matrix(
  self : Mpeg1Encoder,
  matrix : Array[Int],
) -> Unit raise {
  if self.inner.has_ref {
    fail("Mpeg1Encoder: quantizer matrices cannot change after encoding begins")
  }
  if matrix.length() != 64 || !matrix.all(value => value >= 1 && value <= 255) {
    fail("Mpeg1Encoder: inter matrix must contain 64 values in 1..=255")
  }
  self.inner.set_inter_matrix(matrix)
}

///|
/// Enable motion search for P and B pictures.
pub fn Mpeg1Encoder::set_motion_search(self : Mpeg1Encoder, enabled : Bool) -> Unit {
  self.inner.set_motion_search(enabled)
}

///|
/// Refine the integer motion search to half-pixel precision (MPEG-1 half-pel
/// coordinates: `full_pel_forward_vector` and `full_pel_backward_vector` are 0).
pub fn Mpeg1Encoder::set_half_pel(self : Mpeg1Encoder, enabled : Bool) -> Unit {
  self.inner.set_half_pel(enabled)
}

///|
/// Enable motion search with the given pixel range (1..=15). Ranges of 8 or
/// more set `f_code` to 2; smaller ranges keep `f_code` 1.
pub fn Mpeg1Encoder::set_motion_range(self : Mpeg1Encoder, range : Int) -> Unit raise {
  if range < 1 || range > 15 {
    fail("Mpeg1Encoder: motion range must be in 1..=15")
  }
  self.inner.set_motion_range(range)
}

///|
/// End-of-sequence start code, shared with MPEG-2 elementary streams.
pub fn mpeg1_sequence_end() -> Bytes {
  b"\x00\x00\x01\xB7"
}
