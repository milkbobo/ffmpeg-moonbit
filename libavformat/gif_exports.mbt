///|
/// The GIF demuxer, decoder and encoder live in the restricted packages
/// (`restricted/image_decode`, `restricted/image_encode` and
/// `restricted/shared`); their symbols are bound here once for the whole
/// demuxer layer.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
using @image_decode {
  av_gif_probe,
  av_gif_open,
  gif_decoder_new,
  type GifDecoder,
  type GifDemux,
}

///|
using @image_encode {
  gif_encoder_new,
  gif_trailer,
  type GifEncoder,
}
