// Additional pixel-domain video filters ported from FFmpeg 9.0.3:
// libavfilter/vf_shufflepixels.c, libavfilter/vf_floodfill.c and
// libavfilter/vf_deblock.c.
//
// Copyright (c) 2026 the ffmpeg/moonbit contributors
// Licensed under LGPL-2.1-or-later. See LICENSE.md.
//
// Copyright (c) 2020 Paul B Mahol
// Copyright (c) 2017 Paul B Mahol
// Copyright (c) 2018 Paul B Mahol
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same
// license. Distributed WITHOUT ANY WARRANTY, including the implied
// warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// `shufflepixels` options: shuffle direction/mode, block size and seed.
pub(all) struct VideoShufflePixelsOptions {
  direction : Int32
  mode : Int32
  block_w : Int32
  block_h : Int32
  seed : Int64
}

///|
/// `floodfill` options: seed position, source and destination plane values.
pub(all) struct VideoFloodfillOptions {
  x : Int32
  y : Int32
  s0 : Int32
  s1 : Int32
  s2 : Int32
  s3 : Int32
  d0 : Int32
  d1 : Int32
  d2 : Int32
  d3 : Int32
}

///|
/// `deblock` options: filter type, block size, detection thresholds and planes.
pub(all) struct VideoDeblockOptions {
  filter : Int32
  block : Int32
  alpha : Double
  beta : Double
  gamma : Double
  delta : Double
  planes : Int32
}

///|
fn video_extra17_gray_or_444_compatible(
  layout : VideoLayout,
  info : VideoPixelInfo,
) -> Bool {
  if info.is_float || info.big_endian {
    return false
  }
  match layout {
    Packed(_) =>
      info.model is GrayModel &&
      !info.alpha &&
      (info.depth == 8 ||
      info.depth == 9 ||
      info.depth == 10 ||
      info.depth == 14 ||
      info.depth == 16)
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      info.model is YuvModel &&
      sample_bytes == info.component_bytes &&
      alpha == info.alpha &&
      !info.full_range &&
      video_extra8_sampling(chroma_w_shift, chroma_h_shift) == 444 &&
      ((info.alpha &&
        (info.depth == 8 ||
        info.depth == 9 ||
        info.depth == 10 ||
        info.depth == 16)) ||
      (!info.alpha &&
        (info.depth == 8 ||
        info.depth == 9 ||
        info.depth == 10 ||
        info.depth == 12 ||
        info.depth == 14 ||
        info.depth == 16)))
    PlanarRgb(..) => video_extra11_format_compatible(layout, info, false)
    _ => false
  }
}

///|
fn video_extra17_min_i(a : Int32, b : Int32) -> Int32 {
  if a < b {
    a
  } else {
    b
  }
}

///|
fn video_extra17_pixel_read(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  x : Int32,
  y : Int32,
  bytes : Int32,
) -> Int32 {
  video_pixel_read(
    data,
    span.offset + (y * span.width + x) * span.step,
    bytes,
    false,
  )
}

///|
fn video_extra17_pixel_write(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  x : Int32,
  y : Int32,
  bytes : Int32,
  value : Int32,
) -> Unit {
  video_pixel_write(
    data,
    span.offset + (y * span.width + x) * span.step,
    bytes,
    false,
    value,
  )
}

///|
fn video_extra17_build_shuffle_map(
  width : Int32,
  height : Int32,
  options : VideoShufflePixelsOptions,
) -> FixedArray[Int32] {
  let block_w = options.block_w
  let block_h = options.block_h
  let map_size = width * height + block_w + block_h
  let map = FixedArray::make(map_size, 0)
  let seed64 = if options.seed < 0L { 123457L } else { options.seed }
  let seed_u : UInt32 = (seed64 & 0xFFFFFFFFL).to_int().reinterpret_as_uint()
  let lfg = av_lfg_new()
  av_lfg_init(lfg, seed_u)
  let inverse = options.direction != 0
  if options.mode == 0 {
    let nb_blocks = (width + block_w - 1) / block_w
    if nb_blocks <= 0 {
      return map
    }
    let used = FixedArray::make(nb_blocks, (0 : Byte))
    let mut x = 0
    while x < width {
      let rand = (av_lfg_get(lfg) % nb_blocks.reinterpret_as_uint()).reinterpret_as_int()
      if used[rand] == 0 {
        if inverse {
          let w = video_extra17_min_i(block_w, width - x)
          map[rand * block_w] = x
          for i in 1..<w {
            map[rand * block_w + i] = map[rand * block_w] + i
          }
          x += w
        } else {
          let w = video_extra17_min_i(block_w, width - rand * block_w)
          map[x] = rand * block_w
          for i in 1..<w {
            map[x + i] = map[x] + i
          }
          x += w
        }
        used[rand] = 1
      }
    }
  } else if options.mode == 1 {
    let nb_blocks = (height + block_h - 1) / block_h
    if nb_blocks <= 0 {
      return map
    }
    let used = FixedArray::make(nb_blocks, (0 : Byte))
    let mut y = 0
    while y < height {
      let rand = (av_lfg_get(lfg) % nb_blocks.reinterpret_as_uint()).reinterpret_as_int()
      if used[rand] == 0 {
        if inverse {
          let h = video_extra17_min_i(block_h, height - y)
          map[rand * block_h] = y
          for i in 1..<h {
            map[rand * block_h + i] = map[rand * block_h] + i
          }
          y += h
        } else {
          let h = video_extra17_min_i(block_h, height - rand * block_h)
          map[y] = rand * block_h
          for i in 1..<h {
            map[y + i] = map[y] + i
          }
          y += h
        }
        used[rand] = 1
      }
    }
  } else {
    let nb_w = width / block_w
    let nb_h = height / block_h
    let nb_blocks = nb_w * nb_h
    if nb_blocks <= 0 {
      return map
    }
    let used = FixedArray::make(nb_blocks, (0 : Byte))
    let mut i = 0
    while i < nb_blocks {
      let rand = (av_lfg_get(lfg) % nb_blocks.reinterpret_as_uint()).reinterpret_as_int()
      if used[rand] == 0 {
        let yin = i / nb_w
        let xin = i % nb_w
        let in_idx = yin * block_h * width + xin * block_w
        let yout = rand / nb_w
        let xout = rand % nb_w
        let out_idx = yout * block_h * width + xout * block_w
        if inverse {
          map[out_idx] = in_idx
        } else {
          map[in_idx] = out_idx
        }
        used[rand] = 1
        let base_idx = if inverse { out_idx } else { in_idx }
        for y in 0..<block_h {
          for x in 0..<block_w {
            map[base_idx + y * width + x] = map[base_idx] + x + y * width
          }
        }
        i += 1
      }
    }
  }
  map
}

///|
fn video_pixel_shufflepixels(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoShufflePixelsOptions,
  state : VideoFrameFilterState,
  index : Int32,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra17_gray_or_444_compatible(layout, info) {
    raise VideoGeometryError(
      "shufflepixels does not support this pixel format",
    )
  }
  let width = frame.width
  let height = frame.height
  let map_size = width * height + options.block_w + options.block_h
  let map = match state.shuffle_maps[index] {
    Some(value) =>
      if value.length() == map_size {
        value
      } else {
        let built = video_extra17_build_shuffle_map(width, height, options)
        state.shuffle_maps[index] = Some(built)
        built
      }
    None => {
      let built = video_extra17_build_shuffle_map(width, height, options)
      state.shuffle_maps[index] = Some(built)
      built
    }
  }
  let src = video_pixel_copy(frame)
  let out = FixedArray::make(frame.data.length(), (0 : Byte))
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  for p in 0..<spans.length() {
    let span = spans[p]
    let w = span.width
    let h = span.height
    if options.mode == 0 {
      for y in 0..<h {
        for x in 0..<w {
          let sx = map[x]
          let value = video_extra17_pixel_read(src, span, sx, y, bytes)
          video_extra17_pixel_write(out, span, x, y, bytes, value)
        }
      }
    } else if options.mode == 1 {
      for y in 0..<h {
        let sy = map[y]
        for x in 0..<w {
          let value = video_extra17_pixel_read(src, span, x, sy, bytes)
          video_extra17_pixel_write(out, span, x, y, bytes, value)
        }
      }
    } else {
      for y in 0..<h {
        for x in 0..<w {
          let mapped = map[y * w + x]
          let sy = mapped / w
          let sx = mapped % w
          let value = video_extra17_pixel_read(src, span, sx, sy, bytes)
          video_extra17_pixel_write(out, span, x, y, bytes, value)
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra17_flood_is_same(
  data : FixedArray[Byte],
  spans : Array[VideoPlaneSpan],
  bytes : Int32,
  x : Int32,
  y : Int32,
  source : FixedArray[Int32],
) -> Bool {
  for p in 0..<spans.length() {
    let value = video_extra17_pixel_read(data, spans[p], x, y, bytes)
    if value != source[p] {
      return false
    }
  }
  true
}

///|
fn video_pixel_floodfill(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoFloodfillOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra17_gray_or_444_compatible(layout, info) {
    raise VideoGeometryError(
      "floodfill does not support this pixel format",
    )
  }
  if frame.width > 65536 || frame.height > 65536 {
    raise VideoGeometryError("floodfill: frame dimensions exceed 65535")
  }
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let source = FixedArray::from_array([
    options.s0,
    options.s1,
    options.s2,
    options.s3,
  ])
  let dest = FixedArray::from_array([
    options.d0,
    options.d1,
    options.d2,
    options.d3,
  ])
  let width = frame.width
  let height = frame.height
  let seed_x = options.x
  let seed_y = options.y
  if seed_x >= 0 && seed_x < width && seed_y >= 0 && seed_y < height {
    for p in 0..<spans.length() {
      if source[p] < 0 {
        source[p] = video_extra17_pixel_read(
          out,
          spans[p],
          seed_x,
          seed_y,
          bytes,
        )
      }
    }
    let mut same_as_dest = true
    for p in 0..<spans.length() {
      if source[p] != dest[p] {
        same_as_dest = false
        break
      }
    }
    if !same_as_dest &&
      video_extra17_flood_is_same(
        out,
        spans,
        bytes,
        seed_x,
        seed_y,
        source,
      ) {
      let stack : Array[(Int32, Int32)] = [(seed_x, seed_y)]
      while stack.length() > 0 {
        let (x, y) = stack.pop().unwrap()
        if video_extra17_flood_is_same(out, spans, bytes, x, y, source) {
          for p in 0..<spans.length() {
            video_extra17_pixel_write(
              out,
              spans[p],
              x,
              y,
              bytes,
              dest[p],
            )
          }
          if x + 1 < width {
            stack.push((x + 1, y))
          }
          if x > 0 {
            stack.push((x - 1, y))
          }
          if y + 1 < height {
            stack.push((x, y + 1))
          }
          if y > 0 {
            stack.push((x, y - 1))
          }
        }
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}

///|
fn video_extra17_abs(value : Int32) -> Int32 {
  if value < 0 {
    -value
  } else {
    value
  }
}

///|
fn video_extra17_deblock_h(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  col_start : Int32,
  count : Int32,
  y0 : Int32,
  strong : Bool,
  ath : Int32,
  bth : Int32,
  gth : Int32,
  dth : Int32,
  max_value : Int32,
) -> Unit {
  let height = span.height
  if strong {
    if y0 < 3 || y0 + 2 >= height {
      return
    }
  } else if y0 < 2 || y0 + 1 >= height {
    return
  }
  for x in col_start..<(col_start + count) {
    let d0 = video_extra17_pixel_read(data, span, x, y0, bytes)
    let c = video_extra17_pixel_read(data, span, x, y0 - 1, bytes)
    let delta = d0 - c
    if video_extra17_abs(delta) >= ath {
      continue
    }
    if video_extra17_abs(
      video_extra17_pixel_read(data, span, x, y0 - 1, bytes) -
      video_extra17_pixel_read(data, span, x, y0 - 2, bytes),
    ) >= bth {
      continue
    }
    if strong {
      if video_extra17_abs(
        video_extra17_pixel_read(data, span, x, y0 + 1, bytes) -
        video_extra17_pixel_read(data, span, x, y0 + 2, bytes),
      ) >= gth {
        continue
      }
      if video_extra17_abs(
        d0 - video_extra17_pixel_read(data, span, x, y0 + 1, bytes),
      ) >= dth {
        continue
      }
      let a0 = video_extra17_pixel_read(data, span, x, y0 - 3, bytes)
      let b0 = video_extra17_pixel_read(data, span, x, y0 - 2, bytes)
      let c0 = video_extra17_pixel_read(data, span, x, y0 - 1, bytes)
      let e0 = video_extra17_pixel_read(data, span, x, y0 + 1, bytes)
      let f0 = video_extra17_pixel_read(data, span, x, y0 + 2, bytes)
      let a = a0 + delta / 8
      let b = b0 + delta / 4
      let cc = c0 + delta / 2
      let d = d0 - delta / 2
      let e = e0 - delta / 4
      let f = f0 - delta / 8
      video_extra17_pixel_write(
        data, span, x, y0 - 3, bytes, video_pixel_clip(a, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 - 2, bytes, video_pixel_clip(b, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 - 1, bytes, video_pixel_clip(cc, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0, bytes, video_pixel_clip(d, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 + 1, bytes, video_pixel_clip(e, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 + 2, bytes, video_pixel_clip(f, 0, max_value),
      )
    } else {
      if video_extra17_abs(
        video_extra17_pixel_read(data, span, x, y0, bytes) -
        video_extra17_pixel_read(data, span, x, y0 + 1, bytes),
      ) >= gth {
        continue
      }
      let a0 = video_extra17_pixel_read(data, span, x, y0 - 2, bytes)
      let b0 = video_extra17_pixel_read(data, span, x, y0 - 1, bytes)
      let d = video_extra17_pixel_read(data, span, x, y0 + 1, bytes)
      let a = a0 + delta / 8
      let b = b0 + delta / 2
      let cc = d0 - delta / 2
      let dd = d - delta / 8
      video_extra17_pixel_write(
        data, span, x, y0 - 2, bytes, video_pixel_clip(a, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 - 1, bytes, video_pixel_clip(b, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0, bytes, video_pixel_clip(cc, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x, y0 + 1, bytes, video_pixel_clip(dd, 0, max_value),
      )
    }
  }
}

///|
fn video_extra17_deblock_v(
  data : FixedArray[Byte],
  span : VideoPlaneSpan,
  bytes : Int32,
  x0 : Int32,
  row_start : Int32,
  rows : Int32,
  strong : Bool,
  ath : Int32,
  bth : Int32,
  gth : Int32,
  dth : Int32,
  max_value : Int32,
) -> Unit {
  if rows <= 0 {
    return
  }
  let width = span.width
  if strong {
    if x0 < 3 || x0 + 2 >= width {
      return
    }
  } else if x0 < 2 || x0 + 1 >= width {
    return
  }
  for i in 0..<rows {
    let y = row_start + i
    let d0 = video_extra17_pixel_read(data, span, x0, y, bytes)
    let c = video_extra17_pixel_read(data, span, x0 - 1, y, bytes)
    let delta = d0 - c
    if video_extra17_abs(delta) >= ath {
      continue
    }
    if video_extra17_abs(
      video_extra17_pixel_read(data, span, x0 - 1, y, bytes) -
      video_extra17_pixel_read(data, span, x0 - 2, y, bytes),
    ) >= bth {
      continue
    }
    if strong {
      if video_extra17_abs(
        video_extra17_pixel_read(data, span, x0 + 1, y, bytes) -
        video_extra17_pixel_read(data, span, x0 + 2, y, bytes),
      ) >= gth {
        continue
      }
      if video_extra17_abs(
        d0 - video_extra17_pixel_read(data, span, x0 + 1, y, bytes),
      ) >= dth {
        continue
      }
      let a0 = video_extra17_pixel_read(data, span, x0 - 3, y, bytes)
      let b0 = video_extra17_pixel_read(data, span, x0 - 2, y, bytes)
      let c0 = video_extra17_pixel_read(data, span, x0 - 1, y, bytes)
      let e0 = video_extra17_pixel_read(data, span, x0 + 1, y, bytes)
      let f0 = video_extra17_pixel_read(data, span, x0 + 2, y, bytes)
      let a = a0 + delta / 8
      let b = b0 + delta / 4
      let cc = c0 + delta / 2
      let d = d0 - delta / 2
      let e = e0 - delta / 4
      let f = f0 - delta / 8
      video_extra17_pixel_write(
        data, span, x0 - 3, y, bytes, video_pixel_clip(a, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 - 2, y, bytes, video_pixel_clip(b, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 - 1, y, bytes, video_pixel_clip(cc, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0, y, bytes, video_pixel_clip(d, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 + 1, y, bytes, video_pixel_clip(e, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 + 2, y, bytes, video_pixel_clip(f, 0, max_value),
      )
    } else {
      if video_extra17_abs(
        video_extra17_pixel_read(data, span, x0, y, bytes) -
        video_extra17_pixel_read(data, span, x0 + 1, y, bytes),
      ) >= gth {
        continue
      }
      let a0 = video_extra17_pixel_read(data, span, x0 - 2, y, bytes)
      let b0 = video_extra17_pixel_read(data, span, x0 - 1, y, bytes)
      let d1 = video_extra17_pixel_read(data, span, x0 + 1, y, bytes)
      let a = a0 + delta / 8
      let b = b0 + delta / 2
      let cc = d0 - delta / 2
      let d = d1 - delta / 8
      video_extra17_pixel_write(
        data, span, x0 - 2, y, bytes, video_pixel_clip(a, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 - 1, y, bytes, video_pixel_clip(b, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0, y, bytes, video_pixel_clip(cc, 0, max_value),
      )
      video_extra17_pixel_write(
        data, span, x0 + 1, y, bytes, video_pixel_clip(d, 0, max_value),
      )
    }
  }
}

///|
fn video_pixel_deblock(
  frame : TransformedVideoFrame,
  layout : VideoLayout,
  info : VideoPixelInfo,
  options : VideoDeblockOptions,
) -> TransformedVideoFrame raise VideoGeometryError {
  if !video_extra11_format_compatible(layout, info, true) {
    raise VideoGeometryError("deblock does not support this pixel format")
  }
  let out = video_pixel_copy(frame)
  let spans = video_pixel_plane_spans(
    frame.width,
    frame.height,
    video_planes(layout),
  )
  let bytes = info.component_bytes
  let max_value = (1 << info.depth) - 1
  let alpha = Float::from_double(options.alpha)
  let beta = Float::from_double(options.beta)
  let gamma = Float::from_double(options.gamma)
  let delta = Float::from_double(options.delta)
  let max_f = Float::from_int(max_value)
  let ath = video_pixel_trunc((alpha * max_f).to_double())
  let bth = video_pixel_trunc((beta * max_f).to_double())
  let gth = video_pixel_trunc((gamma * max_f).to_double())
  let dth = video_pixel_trunc((delta * max_f).to_double())
  let block = options.block
  let strong = options.filter != 0
  for p in 0..<spans.length() {
    if (options.planes & (1 << p)) == 0 {
      continue
    }
    let span = spans[p]
    let width = span.width
    let height = span.height
    let mut x = block
    while x < width {
      video_extra17_deblock_v(
        out,
        span,
        bytes,
        x,
        0,
        video_extra17_min_i(block, height),
        strong,
        ath,
        bth,
        gth,
        dth,
        max_value,
      )
      x += block
    }
    let mut y = block
    let mut row = 0
    while y < height - block {
      row += block
      video_extra17_deblock_h(
        out,
        span,
        bytes,
        0,
        video_extra17_min_i(block, width),
        row,
        strong,
        ath,
        bth,
        gth,
        dth,
        max_value,
      )
      let mut xx = block
      while xx < width {
        video_extra17_deblock_h(
          out,
          span,
          bytes,
          xx,
          video_extra17_min_i(block, width - xx),
          row,
          strong,
          ath,
          bth,
          gth,
          dth,
          max_value,
        )
        video_extra17_deblock_v(
          out,
          span,
          bytes,
          xx,
          row,
          video_extra17_min_i(block, height - y),
          strong,
          ath,
          bth,
          gth,
          dth,
          max_value,
        )
        xx += block
      }
      y += block
    }
    row += block
    let rows = video_extra17_min_i(block, height - y)
    if rows > 0 {
      let mut xx = block
      while xx < width {
        video_extra17_deblock_v(
          out,
          span,
          bytes,
          xx,
          row,
          rows,
          strong,
          ath,
          bth,
          gth,
          dth,
          max_value,
        )
        xx += block
      }
    }
  }
  { width: frame.width, height: frame.height, data: Bytes::from_array(out[:]) }
}
