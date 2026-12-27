///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/md5.c` / `md5.h`.
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (C) 2006
/// Michael Niedermayer and Copyright (C) 2003-2005 Christopher R. Hertel.
/// This port keeps the same license.
///
/// The implementation lives in `restricted/shared/md5.mbt` — the only copy
/// the restricted snapshot can import — and this facade re-exports it, so
/// `@libavutil.av_md5_*` call sites are unchanged. The scalar round
/// constants (`md5_t`/`md5_s`) and `md5_x_index` are exposed there as well
/// for the multi-buffer SIMD kernel in `md5_v128.mbt`.
pub using @shared {
  type AVMD5,
  av_md5_alloc,
  av_md5_init,
  av_md5_update,
  av_md5_final,
  av_md5_sum,
}
