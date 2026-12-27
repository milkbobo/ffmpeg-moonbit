// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c
// (`opt_protocols`, `opt_devices`, `opt_bsfs`): the lists `-protocols`,
// `-devices` and `-bsfs` print, restricted to what this port implements: it
// reads and writes local files only and has no devices or bitstream filters.
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// The text `-protocols` (`"protocols"`), `-devices` or `-bsfs` prints.
pub fn ffprobe_small_list(which : String) -> String {
  match which {
    "protocols" =>
      "Supported file protocols:\nInput:\n  file\nOutput:\n  file\n"
    "devices" => "Devices:\n D. = Demuxing supported\n .E = Muxing supported\n ---\n"
    _ => "Bitstream filters:\n"
  }
}
