// Psion 3 WVE header fields.
// Based on FFmpeg n9.0.3 libavformat/wvedec.c.
// Copyright (c) 2015 Paul B Mahol.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Psion 3 WVE header from FFmpeg 9.0.3 wvedec.c (LGPL-2.1-or-later).
pub let wve_magic : Bytes = b"ALawSoundFile**\x00\x0f\x10"

///|
pub let wve_header_suffix : Bytes = b"\x00\x00\x00\x01\x00\x00\x00\x00\x00\x00"
