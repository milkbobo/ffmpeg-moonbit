///|
/// Preserve the libavcodec API for callers of the standalone image package.
pub using @still_image {
  type ApngEncodeFrame,
  type ApngFrame,
  type ApngImage,
  type PngImage,
  type PnmImage,
  type QoiImage,
  av_apng_decode,
  av_apng_encode,
  av_png_decode,
  av_png_decode_ex,
  av_png_encode,
  av_pnm_decode,
  av_pnm_encode,
  av_qoi_decode,
  av_qoi_encode,
  av_zlib_compress,
  inflate_adler32,
  inflate_zlib,
}
