///|
/// The kind of an elementary stream.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
#derive(Eq)
pub(all) enum MediaType {
  Audio
  Video
  Subtitle
}

///|
pub extend MediaType with Eq::{not_equal, equal}
