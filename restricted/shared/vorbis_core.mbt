// Moved to the restricted shared package on 2026-12-08.
///|
/// Vorbis floor1/codebook helpers shared by both decoder and encoder, ported
/// from FFmpeg 9.0.3 `libavcodec/vorbis.c`.
/// Upstream libavcodec/vorbis.c carries no copyright line (LGPL-2.1-or-later only).
/// Kept in `restricted/shared` so `audio_decode` and `audio_encode` remain
/// mutually independent.
///
/// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// One floor1 entry: `x` coordinate plus the neighbours and sort order
/// computed by `ff_vorbis_ready_floor1_list`.
pub(all) struct VorbisFloor1Entry {
  mut x : Int32
  mut sort : Int32
  mut low : Int32
  mut high : Int32
}

///|
fn vorbis_shared_clip_uint8(v : Int32) -> Int32 {
  if v < 0 {
    0
  } else if v > 255 {
    255
  } else {
    v
  }
}

///|
/// `ff_vorbis_nth_root`: floor(x^(1/n)) by integer search.
pub fn vorbis_nth_root(x : Int32, n : Int32) -> Int32 {
  let mut ret = 0
  while true {
    ret = ret + 1
    let mut j = ret
    for i = 1; i < n; i = i + 1 {
      j = j * ret
    }
    if j > x {
      break
    }
  }
  ret - 1
}

///|
/// `ff_vorbis_len2vlc`: canonical codes from code lengths in Vorbis
/// (least-significant-bit first) order.
pub fn vorbis_len2vlc(
  bits : Array[Int32],
  codes : Array[Int64],
  num : Int32,
) -> Result[Unit, String] {
  let exit_at_level : Array[Int64] = Array::make(33, 0L)
  let mut p = 0
  while p < num && bits[p] == 0 {
    p = p + 1
  }
  if p == num {
    return Ok(())
  }
  codes[p] = 0L
  if bits[p] > 32 {
    return Err("vorbis: code length above 32")
  }
  for i = 0; i < bits[p]; i = i + 1 {
    exit_at_level[i + 1] = 1L << i
  }
  p = p + 1
  let mut i = p
  while i < num && bits[i] == 0 {
    i = i + 1
  }
  if i == num {
    return Ok(())
  }
  while p < num {
    if bits[p] > 32 {
      return Err("vorbis: code length above 32")
    }
    if bits[p] == 0 {
      p = p + 1
      continue
    }
    let mut level = bits[p]
    while level > 0 && exit_at_level[level] == 0L {
      level = level - 1
    }
    if level == 0 {
      return Err("vorbis: overspecified Huffman tree")
    }
    let code = exit_at_level[level]
    exit_at_level[level] = 0L
    for j = level + 1; j <= bits[p]; j = j + 1 {
      exit_at_level[j] = code + (1L << (j - 1))
    }
    codes[p] = code
    p = p + 1
  }
  for j = 1; j < 33; j = j + 1 {
    if exit_at_level[j] != 0L {
      return Err("vorbis: underspecified Huffman tree")
    }
  }
  Ok(())
}

///|
/// `ff_vorbis_ready_floor1_list`: neighbour and sort order of floor1 points.
pub fn vorbis_ready_floor1_list(
  list : Array[VorbisFloor1Entry],
) -> Result[Unit, String] {
  let values = list.length()
  list[0].sort = 0
  list[1].sort = 1
  for i = 2; i < values; i = i + 1 {
    list[i].low = 0
    list[i].high = 1
    list[i].sort = i
    for j = 2; j < i; j = j + 1 {
      let tmp = list[j].x
      if tmp < list[i].x {
        if tmp > list[list[i].low].x {
          list[i].low = j
        }
      } else if tmp < list[list[i].high].x {
        list[i].high = j
      }
    }
  }
  for i = 0; i < values - 1; i = i + 1 {
    for j = i + 1; j < values; j = j + 1 {
      if list[i].x == list[j].x {
        return Err("vorbis: duplicate floor1 X coordinate")
      }
      if list[list[i].sort].x > list[list[j].sort].x {
        let tmp = list[i].sort
        list[i].sort = list[j].sort
        list[j].sort = tmp
      }
    }
  }
  Ok(())
}

///|
/// `render_line` from `vorbis.c`: integer line rasterisation over the
/// floor1 inverse-dB table.
fn vorbis_render_line(
  x0 : Int32,
  y0 : Int32,
  x1 : Int32,
  y1 : Int32,
  buf : Array[Double],
) -> Unit {
  let dy = y1 - y0
  let adx = x1 - x0
  let ady = if dy < 0 { -dy } else { dy }
  let sy = if dy < 0 { -1 } else { 1 }
  buf[x0] = vorbis_floor1_inverse_db_table[vorbis_shared_clip_uint8(y0)]
  if ady * 2 <= adx {
    let mut err = -adx
    let mut x = x0 - (x1 - 1)
    let mut y = y0
    while true {
      x = x + 1
      if x >= 0 {
        break
      }
      err = err + ady
      if err >= 0 {
        err = err + ady - adx
        y = y + sy
        buf[x1 - 1 + x] = vorbis_floor1_inverse_db_table[vorbis_shared_clip_uint8(y)]
        x = x + 1
      }
      buf[x1 - 1 + x] = vorbis_floor1_inverse_db_table[vorbis_shared_clip_uint8(y)]
    }
    if x <= 0 {
      if err + ady >= 0 {
        y = y + sy
      }
      buf[x1 - 1 + x] = vorbis_floor1_inverse_db_table[vorbis_shared_clip_uint8(y)]
    }
  } else {
    let base = dy / adx
    let mut x = x0
    let mut y = y0
    let mut err = -adx
    let ady2 = ady - (if base < 0 { -base } else { base }) * adx
    while true {
      x = x + 1
      if x >= x1 {
        break
      }
      y = y + base
      err = err + ady2
      if err >= 0 {
        err = err - adx
        y = y + sy
      }
      buf[x] = vorbis_floor1_inverse_db_table[vorbis_shared_clip_uint8(y)]
    }
  }
}

///|
/// `ff_vorbis_floor1_render_list`.
pub fn vorbis_floor1_render(
  list : Array[VorbisFloor1Entry],
  y_list : Array[Int32],
  flag : Array[Int32],
  multiplier : Int32,
  out : Array[Double],
  samples : Int32,
) -> Unit {
  let mut lx = 0
  let mut ly = y_list[0] * multiplier
  let mut i = 1
  while i < list.length() {
    let pos = list[i].sort
    if flag[pos] != 0 {
      let x1 = list[pos].x
      let y1 = y_list[pos] * multiplier
      if lx < samples {
        vorbis_render_line(
          lx,
          ly,
          if x1 < samples {
            x1
          } else {
            samples
          },
          y1,
          out,
        )
      }
      lx = x1
      ly = y1
    }
    if lx >= samples {
      break
    }
    i = i + 1
  }
  if lx < samples {
    vorbis_render_line(lx, ly, samples, ly, out)
  }
}
