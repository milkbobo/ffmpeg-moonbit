// Moved from pending_review/format_decode/smjpeg_audio.mbt on 2026-12-09:
// the Loki SMJPEG signature is shared by the demuxer and the muxer, which
// live in different direction packages.

///|
/// Loki SMJPEG file signature from FFmpeg 9.0.3 smjpegdec.c.
/// Copyright (c) 2011 Paul B Mahol
/// LGPL-2.1-or-later.
pub let smjpeg_magic : Bytes = b"\x00\x0aSMJPEG"
