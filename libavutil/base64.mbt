///|
/// MoonBit port of FFmpeg 9.0.3 `libavutil/base64.c` / `base64.h` (encode
/// path).
///
/// Original FFmpeg code is LGPL-2.1-or-later, Copyright (c) 2006
/// Ryan Martell. This port keeps the same license.
///
/// API note: the C functions take raw `char *` buffers and report failure with
/// `NULL` / a negative return code. Here encoding returns a `String` and
/// decoding returns `Result[Bytes, String]`, reporting invalid input as `Err`.
///
/// The decoder is the single copy in `restricted/shared/base64.mbt` (the
/// restricted snapshot cannot import this package); it is re-exported here.
/// The alphabet table is shared from the same package.
pub using @shared {av_base64_decode}

///|
/// Encoded size for `n` input bytes (the `AV_BASE64_SIZE` macro). */
pub fn av_base64_size(n : Int32) -> Int32 {
  (n + 2) / 3 * 4
}

///|
/// Build a `String` from an ASCII byte buffer.
/// MoonBit strings are UTF-16, so the bytes are mapped one code point at a
/// time; `Bytes::to_string()` cannot be used because it renders the `b"..."`
/// literal form rather than decoding the bytes.
fn ascii_to_string(buf : FixedArray[Byte], len : Int32) -> String {
  let chars : Array[Char] = []
  for i = 0; i < len; i = i + 1 {
    chars.push(buf[i].to_char())
  }
  String::from_array(chars[:])
}

///|
/// `av_base64_encode`: encode binary data as a base64 string. */
#cfg(any(target="native", target="wasm"))
pub fn av_base64_encode(input : Bytes) -> String {
  av_base64_encode_v128(input)
}

///|
#cfg(not(any(target="native", target="wasm")))
pub fn av_base64_encode(input : Bytes) -> String {
  let n = input.length()
  let out : FixedArray[Byte] = FixedArray::make(av_base64_size(n), b'=')
  let mut i = 0
  let mut o = 0
  while i + 3 <= n {
    let bits = (input[i].to_uint() << 16) |
      (input[i + 1].to_uint() << 8) |
      input[i + 2].to_uint()
    out[o] = @shared.b64_alphabet[((bits >> 18) & 0x3F).reinterpret_as_int()]
    out[o + 1] = @shared.b64_alphabet[((bits >> 12) & 0x3F).reinterpret_as_int()]
    out[o + 2] = @shared.b64_alphabet[((bits >> 6) & 0x3F).reinterpret_as_int()]
    out[o + 3] = @shared.b64_alphabet[(bits & 0x3F).reinterpret_as_int()]
    i = i + 3
    o = o + 4
  }
  let rem = n - i
  if rem == 1 {
    let bits = input[i].to_uint() << 16
    out[o] = @shared.b64_alphabet[((bits >> 18) & 0x3F).reinterpret_as_int()]
    out[o + 1] = @shared.b64_alphabet[((bits >> 12) & 0x3F).reinterpret_as_int()]
  } else if rem == 2 {
    let bits = (input[i].to_uint() << 16) | (input[i + 1].to_uint() << 8)
    out[o] = @shared.b64_alphabet[((bits >> 18) & 0x3F).reinterpret_as_int()]
    out[o + 1] = @shared.b64_alphabet[((bits >> 12) & 0x3F).reinterpret_as_int()]
    out[o + 2] = @shared.b64_alphabet[((bits >> 6) & 0x3F).reinterpret_as_int()]
  }
  ascii_to_string(out, out.length())
}

///|
/// Validity check for a base64 string, corresponding to decoding to `NULL`. */
pub fn av_base64_decode_syntax(in_str : Bytes) -> Bool {
  match av_base64_decode(in_str, 0) {
    Ok(_) => true
    Err(_) => false
  }
}
