///|
/// The canonical DEFLATE/zlib core moved to `restricted/shared/inflate.mbt`
/// when the identical legacy-video copy (`restricted/video_decode/legacy`) was
/// merged into it. This file re-exports the two entry points used by the image
/// slice (PNG/TIFF) and by `restricted/video_decode/flashsv` through this
/// package.
///
/// FFmpeg delegates PNG decompression to zlib (`libavcodec/pngdec.c` via
/// `z_stream`); this port keeps the algorithm in-tree so the wasm build has no
/// external dependency. The decoding strategy follows Mark Adler's `puff`
/// reference: canonical Huffman tables decoded bit by bit, LZ77 with
/// overlapping copies, stored/fixed/dynamic blocks.
/// Copyright (c) 2003 Fabrice Bellard
pub using @shared {inflate_zlib, inflate_deflate_raw_history}
