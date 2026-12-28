///|
/// Pure MoonBit zlib/DEFLATE decoder (RFC 1950/1951), used by the TSCC/Camtasia
/// slice. The canonical core lives in `restricted/shared/inflate.mbt` (merged
/// with the identical `restricted/image_decode/inflate.mbt` copy); this file
/// binds the entry points the legacy package calls by bare name.
///
/// FFmpeg delegates PNG decompression to zlib (`libavcodec/pngdec.c` via
/// `z_stream`); this port keeps the algorithm in-tree so the wasm build has no
/// external dependency. The decoding strategy follows Mark Adler's `puff`
/// reference: canonical Huffman tables decoded bit by bit, LZ77 with
/// overlapping copies, stored/fixed/dynamic blocks.
/// Copyright (c) 2003 Fabrice Bellard
using @shared {inflate_zlib, inflate_deflate_raw}
