///|
/// Multi-page TIFF decoding: decode every page along the IFD chain and
/// report each page's dimensions and pixel format.

///|
/// Decode every page of a multi-page TIFF. Returns `info` with `format`,
/// `page_count` and a `pages` array of `{ width, height, pixel_format }`
/// records, plus one raw pixel buffer per page using the same layout as the
/// single-image `decode` (indexed formats append their palette).
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn tiff_decode_pages(data : Bytes) -> (Json, Array[Bytes]) raise {
  let images = require(@image.av_tiff_decode_pages(data))
  guard !images.is_empty() else {
    fail("restricted: TIFF has no pages")
  }
  let frames : Array[Bytes] = []
  let pages : Array[Json] = []
  for image in images {
    frames.push(with_palette(image.data, image.palette, image.pix_fmt))
    let entry : Json = {
      "width": image.width,
      "height": image.height,
      "pixel_format": image.pix_fmt,
    }
    pages.push(entry)
  }
  let info : Json = {
    "format": "tiff",
    "page_count": frames.length(),
    "pages": Json::array(pages),
  }
  (info, frames)
}
