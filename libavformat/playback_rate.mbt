// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), libavformat/avformat.h
// (`AVStream.time_base` of the demuxed packets): the tick rate a stream's
// packet timestamps are counted in.
// Copyright (c) The FFmpeg developers
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The tick rate of a stream's packet timestamps (`MediaPacket.pts`), in
/// ticks per second; `None` when the container states none.
pub fn MediaFile::stream_tick_rate(self : MediaFile, index : Int) -> Double? {
  match self.stream_timebase(index) {
    Some((ticks, _)) if ticks > 0.0 => Some(ticks)
    _ => None
  }
}
