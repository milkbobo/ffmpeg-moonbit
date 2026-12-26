///|
/// QOI (Quite OK Image format) decoder and encoder: `qoidec.c` and `qoienc.c`
/// of libavcodec. RGB and RGBA pictures.
/// Upstream libavcodec/qoidec.c, libavcodec/qoienc.c carry no copyright line (LGPL-2.1-or-later only).
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
pub const QOI_OP_DIFF : Int32 = 0x40

///|
pub const QOI_OP_LUMA : Int32 = 0x80

///|
pub const QOI_OP_RUN : Int32 = 0xC0

///|
pub const QOI_OP_RGB : Int32 = 0xFE

///|
pub const QOI_OP_RGBA : Int32 = 0xFF

///|
pub fn qoi_color_hash(px : Array[Byte]) -> Int32 {
  (
    px[0].to_int() * 3 +
    px[1].to_int() * 5 +
    px[2].to_int() * 7 +
    px[3].to_int() * 11
  ) &
  0x3F
}

///|
/// A QOI picture: `width` x `height` pixels, packed `rgb24` or `rgba`, its
/// rows from top to bottom.
pub(all) struct QoiImage {
  width : Int32
  height : Int32
  pix_fmt : String
  data : Bytes
}

///|
pub fn QoiImage::width(self : QoiImage) -> Int32 {
  self.width
}

///|
pub fn QoiImage::height(self : QoiImage) -> Int32 {
  self.height
}

///|
pub fn QoiImage::pix_fmt(self : QoiImage) -> String {
  self.pix_fmt
}

///|
/// The rows one after the other.
pub fn QoiImage::data(self : QoiImage) -> Bytes {
  self.data
}
