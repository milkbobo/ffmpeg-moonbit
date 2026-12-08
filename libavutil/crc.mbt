///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/crc.c` / `crc.h`.
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2006
/// Michael Niedermayer <michaelni@gmx.at>. This port keeps the same license.
///
/// The 1024-entry (4-way) table used by the C fast path is a pure speed
/// optimisation and is omitted here: the 257-entry table plus the byte-at-a-time
/// loop yields identical CRC values. `av_crc_init` therefore always produces a
/// 257-entry table whose element 256 carries the same `1` sentinel that the C
/// hardcoded tables contain.

///|
/// CRC ids, same numeric order as `AVCRCId` in libavutil/crc.h. */
pub(all) enum AVCRCId {
  Crc8Atm
  Crc16Ansi
  Crc16Ccitt
  Crc32Ieee
  Crc32IeeeLe
  Crc16AnsiLe
  Crc24Ieee
  Crc8Ebu
}

///|
/// Number of standard CRC ids (the `AV_CRC_MAX` equivalent). */
pub let av_crc_max : Int32 = 8

///|
/// All standard CRC ids, in the `AVCRCId` order used by libavutil/crc.h. */
pub fn av_crc_ids() -> Array[AVCRCId] {
  [
    Crc8Atm,
    Crc16Ansi,
    Crc16Ccitt,
    Crc32Ieee,
    Crc32IeeeLe,
    Crc16AnsiLe,
    Crc24Ieee,
    Crc8Ebu,
  ]
}

///|
/// `av_crc_get_table`: return the standard table for a CRC id.
/// Equivalent to `av_crc_get_table` in libavutil/crc.c, which lazily
/// initialises the table described by the `DECLARE_CRC_INIT_TABLE_ONCE` rows.
pub fn av_crc_get_table(crc_id : AVCRCId) -> Result[FixedArray[UInt32], String] {
  let spec : (Bool, Int32, UInt32) = match crc_id {
    Crc8Atm => (false, 8, 0x07)
    Crc8Ebu => (false, 8, 0x1D)
    Crc16Ansi => (false, 16, 0x8005)
    Crc16Ccitt => (false, 16, 0x1021)
    Crc24Ieee => (false, 24, 0x864CFB)
    Crc32Ieee => (false, 32, 0x04C11DB7)
    Crc32IeeeLe => (true, 32, 0xEDB88320)
    Crc16AnsiLe => (true, 16, 0xA001)
  }
  let (le, bits, poly) = spec
  av_crc_init(le, bits, poly)
}

///|
pub using @shared {av_crc, av_crc_init}
