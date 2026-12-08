///|
/// MoonBit port of the FFmpeg 9.0.3 input-format probing layer:
/// `libavformat/format.c` (`av_probe_input_format3`, `av_probe_input_buffer2`,
/// `av_match_ext`) plus the `read_probe` callbacks of every demuxer this
/// port already implements.
///
/// Copyright (c) 2000, 2001, 2002 Fabrice Bellard.
/// LGPL-2.1-or-later. Modified for MoonBit on 2026-12-04.
///
/// Design notes:
/// - FFmpeg walks a table of `AVInputFormat` and keeps the highest `read_probe`
///   score; a tie clears the result (`fmt = NULL`). The registry below keeps
///   the `libavformat/allformats.c` declaration order so ties behave the same.
/// - C code may over-read into `AVPROBE_PADDING_SIZE` zero bytes; here every
///   byte read is bounds-checked and yields 0 outside the buffer, which is
///   equivalent for the probe callbacks (they only read what they check).
/// - The demuxer set is the subset this port implements, so a format that
///   only FFmpeg knows is reported as unknown instead of mis-scored.

///|
/// `AVPROBE_SCORE_RETRY` (`avformat.h`). */
pub let probe_score_retry : Int32 = 25

///|
/// `AVPROBE_SCORE_EXTENSION` (`avformat.h`). */
pub let probe_score_extension : Int32 = 50

///|
/// `AVPROBE_SCORE_MIME_BONUS` (`avformat.h`). */
pub let probe_score_mime_bonus : Int32 = 30

///|
/// `AVPROBE_SCORE_MAX` (`avformat.h`). */
pub let probe_score_max : Int32 = 100

///|
/// `PROBE_BUF_MIN` (`internal.h`). */
pub let probe_buf_min : Int32 = 2048

///|
/// `PROBE_BUF_MAX` (`internal.h`). */
pub let probe_buf_max : Int32 = 1048576

///|
/// The input formats this port can actually open, named after FFmpeg's
/// `AVInputFormat::name` so a probe result can be compared with `ffprobe`.
pub(all) enum FormatId {
  Aa
  Aac
  Aax
  Ads
  Adx
  Ac3
  Aiff
  Aix
  Alp
  Amr
  Apc
  Apm
  Ape
  Aptx
  AptxHd
  ArgoAsf
  ArgoCvg
  Png
  Asf
  Au
  Avi
  Bfstm
  Brstm
  Boa
  Caf
  Concat
  Dash
  Dcstr
  Derf
  Dff
  Dsf
  Dts
  Dtshd
  Eac3
  Epaf
  Flac
  Film
  Flv
  Fsb
  Fwse
  G722
  G7231
  G726
  G726Le
  Dfpwm
  Gsm
  Gdv
  Genh
  Gxf
  H264
  Mxf
  Ivf
  Y4m
  Gif
  Bmp
  Pnm
  Tiff
  Targa
  Qoi
  Hdr
  Sgi
  Sunrast
  Dds
  Pcx
  Dpx
  Jpeg2000
  Ico
  Srt
  WebVtt
  Hls
  Iss
  Kvag
  Loas
  Lxf
  Mca
  Matroska
  Jpegls
  Mjpeg
  Mlp
  Mpc7
  Mpc8
  Mov
  Mp3
  MpegPs
  MpegTs
  MpegVideo
  Msf
  Musx
  Mv
  Nut
  Nuv
  Ogg
  Oma
  RedSpark
  RealMedia
  Roq
  Rsd
  Qoa
  PpBnk
  Pvf
  Sbc
  Scd
  Sds
  Sdx
  Shorten
  Siff
  Smjpeg
  Mmf
  Ircam
  Daud
  Ast
  Rso
  Wve
  NistSphere
  Sol
  Sox
  Spdif
  Svag
  Svs
  Svx
  Swf
  Maud
  Nsp
  Avr
  Tak
  Thp
  TrueHd
  Tta
  Vag
  Voc
  Vpk
  W64
  Wav
  Wady
  Wsaud
  Wsd
  Wsvqa
  Wv
  Xvag
  Xwma
  Vivo
}

///|
/// `AVInputFormat::name` of the format (the string `ffprobe` prints in
/// `format_name` for a single-demuxer match). */
pub fn FormatId::name(self : FormatId) -> String {
  match self {
    Aa => "aa"
    Aac => "aac"
    Aax => "aax"
    Ads => "ads"
    Adx => "adx"
    Ac3 => "ac3"
    Aiff => "aiff"
    Aix => "aix"
    Alp => "alp"
    Amr => "amr"
    Apc => "apc"
    Apm => "apm"
    Ape => "ape"
    Aptx => "aptx"
    AptxHd => "aptx_hd"
    ArgoAsf => "argo_asf"
    ArgoCvg => "argo_cvg"
    Png => "png_pipe"
    Asf => "asf"
    Au => "au"
    Avi => "avi"
    Bfstm => "bfstm"
    Brstm => "brstm"
    Boa => "boa"
    Caf => "caf"
    Concat => "concat"
    Dash => "dash"
    Dcstr => "dcstr"
    Derf => "derf"
    Dff => "iff"
    Dsf => "dsf"
    Dts => "dts"
    Dtshd => "dtshd"
    Eac3 => "eac3"
    Epaf => "epaf"
    Flac => "flac"
    Film => "film_cpk"
    Flv => "flv"
    Fsb => "fsb"
    Fwse => "fwse"
    G722 => "g722"
    G7231 => "g723_1"
    G726 => "g726"
    G726Le => "g726le"
    Dfpwm => "dfpwm"
    Gsm => "gsm"
    Gdv => "gdv"
    Genh => "genh"
    Gxf => "gxf"
    H264 => "h264"
    Mxf => "mxf"
    Ivf => "ivf"
    Y4m => "yuv4mpegpipe"
    Gif => "gif"
    Bmp => "bmp_pipe"
    Pnm => "pnm_pipe"
    Tiff => "tiff_pipe"
    Targa => "targa"
    Qoi => "qoi_pipe"
    Hdr => "hdr_pipe"
    Sgi => "sgi_pipe"
    Sunrast => "sunrast_pipe"
    Dds => "dds_pipe"
    Pcx => "pcx_pipe"
    Dpx => "dpx_pipe"
    Jpeg2000 => "j2k_pipe"
    Ico => "ico"
    Srt => "srt"
    WebVtt => "webvtt"
    Hls => "hls"
    Iss => "iss"
    Kvag => "kvag"
    Loas => "loas"
    Lxf => "lxf"
    Mca => "mca"
    Matroska => "matroska,webm"
    // `mjpeg_probe` is shared by the `mjpeg` and `jpeg_pipe` demuxers; on a
    // single JPEG file FFmpeg 9.0.3 wins with `jpeg_pipe` (verified with
    // ffprobe), so that is the name reported here.
    Jpegls => "jpegls_pipe"
    Mjpeg => "jpeg_pipe"
    Mlp => "mlp"
    Mov => "mov,mp4,m4a,3gp,3g2,mj2"
    Mp3 => "mp3"
    MpegPs => "mpeg"
    MpegTs => "mpegts"
    MpegVideo => "mpegvideo"
    Mpc7 => "mpc"
    Mpc8 => "mpc8"
    Msf => "msf"
    Musx => "musx"
    Mv => "mv"
    Nut => "nut"
    Nuv => "nuv"
    Ogg => "ogg"
    Oma => "oma"
    RedSpark => "redspark"
    RealMedia => "rm"
    Roq => "roq"
    Rsd => "rsd"
    Qoa => "qoa"
    PpBnk => "pp_bnk"
    Pvf => "pvf"
    Sbc => "sbc"
    Scd => "scd"
    Sds => "sds"
    Sdx => "sdx"
    Shorten => "shn"
    Siff => "siff"
    Smjpeg => "smjpeg"
    Mmf => "mmf"
    Ircam => "ircam"
    Daud => "daud"
    Ast => "ast"
    Rso => "rso"
    Wve => "wve"
    NistSphere => "nistsphere"
    Sol => "sol"
    Sox => "sox"
    Spdif => "spdif"
    Svag => "svag"
    Svs => "svs"
    Svx => "iff"
    Swf => "swf"
    Maud => "iff"
    Nsp => "nsp"
    Avr => "avr"
    Tak => "tak"
    Thp => "thp"
    TrueHd => "truehd"
    Tta => "tta"
    Vag => "vag"
    Voc => "voc"
    Vpk => "vpk"
    W64 => "w64"
    Wav => "wav"
    Wady => "wady"
    Wsaud => "wsaud"
    Wsd => "wsd"
    Wsvqa => "wsvqa"
    Wv => "wv"
    Xvag => "xvag"
    Xwma => "xwma"
    Vivo => "vivo"
  }
}

///|
/// `AVInputFormat::extensions` of the format. */
pub fn FormatId::extensions(self : FormatId) -> String {
  match self {
    Aa => "aa"
    Aac => "aac,adts"
    Aax => "aax"
    Ads => "ads,ss2"
    Adx => "adx"
    Ac3 => "ac3"
    Aiff => "aiff,aif,aifc,afc,afd"
    Aix => "aix"
    Alp => ""
    Amr => "amr"
    Apc
    | Apm
    | ArgoAsf
    | ArgoCvg
    | Gdv
    | Iss
    | Kvag
    | Mv
    | Nuv
    | PpBnk
    | Sol
    | Wsvqa => ""
    Ape => "ape,apl,mac"
    Aptx => "aptx"
    AptxHd => "aptxhd"
    Png => "png"
    Asf => "asf,wmv,wma"
    Au => "au,snd"
    Avi => "avi"
    Bfstm => "bfstm,bcstm"
    Brstm => "brstm"
    Boa => ""
    Caf => "caf"
    Concat => "ffcat,ffconcat"
    Dash => "mpd"
    Dcstr => "str"
    Derf => "adp"
    Dff => "dff"
    Dsf => "dsf"
    Dts => "dts"
    Dtshd => "dtshd"
    Eac3 => "eac3,ec3"
    Epaf => "paf,fap"
    Flac => "flac"
    Film => ""
    Sox => ""
    Flv => "flv"
    Fsb => "fsb"
    Fwse => "fwse"
    G722 => "g722,722"
    G7231 => "tco,rco,g723_1"
    G726 => "g726"
    G726Le => "g726le"
    Dfpwm => "dfpwm"
    Gsm => "gsm"
    Genh => "genh"
    Gxf | Lxf => ""
    H264 => "h26l,h264,264,avc"
    Mxf => "mxf"
    Ivf => "ivf"
    Y4m => "y4m"
    Gif => "gif"
    Bmp => "bmp"
    Pnm => "pgm,ppm,pbm,pam,pgmyuv"
    Tiff => "tiff,tif"
    Targa => "tga"
    Qoi => "qoi"
    Hdr => "hdr"
    Sgi => "sgi"
    Dds => "dds"
    Pcx => "pcx"
    Dpx => "dpx"
    Jpeg2000 => "jp2,j2k,j2c,jpc"
    Ico => "ico"
    Sunrast => "sunras"
    Srt => "srt"
    WebVtt => "vtt,webvtt"
    Hls => "m3u8,m3u"
    Loas => "loas,latm"
    Mca => "mca"
    Matroska => "mkv,mka,mks,webm"
    Jpegls => "jls"
    Mjpeg => "mjpg,mjpeg,mpo"
    Mlp => "mlp"
    Mov => "mov,mp4,m4a,3gp,3g2,mj2,qt"
    Mp3 => "mp3,mp2,mp1,m1a,m2a,mpa"
    MpegPs => ""
    MpegTs => "ts,m2t,m2ts,mts,mpg,mpeg"
    MpegVideo => ""
    Mpc7 => "mpc"
    Mpc8 => "mpc"
    Msf => "msf"
    Musx => "musx"
    Nut => "nut"
    Ogg => "ogg,oga,ogv,ogx,opus,spx"
    Oma => "oma,omg,aa3"
    RedSpark => "rsd"
    RealMedia => ""
    Roq => "roq"
    Rsd => "rsd"
    Qoa => "qoa"
    Pvf => "pvf"
    Sbc => "sbc,msbc"
    Scd => ""
    Sds => "sds"
    Sdx => "sdx"
    Shorten => "shn"
    Siff => "vb,son"
    Smjpeg => "mjpg"
    Mmf => "mmf"
    Ircam => "sf,ircam"
    Daud => "302,daud"
    Ast => "ast"
    Rso => "rso"
    Wve => ""
    NistSphere => "nist,sph"
    Spdif => "spdif"
    Svag => "svag"
    Svs => "svs"
    Svx => "8svx,16sv,svx,iff"
    Swf => ""
    Maud => "maud"
    Nsp => "nsp"
    Avr => "avr"
    Tak => "tak"
    Thp => ""
    TrueHd => "thd"
    Tta => "tta"
    Vag => "vag"
    Voc => "voc"
    Vpk => "vpk"
    W64 => "w64"
    Wav => "wav,rf64,bw64"
    Wady => "way"
    Wsaud => "aud"
    Wsd => "wsd"
    Wv => "wv"
    Xvag => "xvag"
    Xwma => ""
    Vivo => "viv"
  }
}

///|
/// `AVInputFormat::mime_type` (used by the MIME bonus). */
pub fn FormatId::mime_type(self : FormatId) -> String {
  match self {
    Aac => "audio/aac"
    Adx => ""
    Ac3 => "audio/ac3"
    Aiff => "audio/aiff"
    Alp => ""
    Amr => "audio/amr"
    Apc | Apm | ArgoAsf | Gdv | Iss | Kvag | PpBnk | Sol => ""
    Ape => ""
    Png => "image/png"
    Y4m => ""
    Gif => "image/gif"
    Bmp => "image/bmp"
    Pnm => ""
    Tiff => "image/tiff"
    Targa => "image/x-tga"
    Qoi => "image/qoi"
    Hdr => "image/vnd.radiance"
    Sgi => ""
    Dds => ""
    Pcx => ""
    Dpx => ""
    Jpeg2000 => "image/jp2"
    Ico => "image/vnd.microsoft.icon"
    Sunrast => ""
    Srt => "application/x-subrip"
    WebVtt => "text/vtt"
    Asf => "video/x-ms-asf"
    Au => "audio/basic"
    Avi => "video/x-msvideo"
    Aa
    | Aax
    | Ads
    | Aix
    | ArgoCvg
    | Bfstm
    | Boa
    | Brstm
    | Dcstr
    | Dtshd
    | Epaf
    | Fsb
    | Genh
    | Gxf
    | Lxf
    | Mxf
    | Ivf
    | Mca
    | Msf
    | Musx
    | Mv
    | Nuv
    | Pvf
    | RedSpark
    | Scd
    | Sds
    | Sdx
    | Siff
    | Svag
    | Svs
    | Swf
    | Thp
    | Vag
    | Vpk
    | Wsvqa
    | Xvag => ""
    Caf => "audio/x-caf"
    Concat => ""
    Dash => "application/dash+xml"
    Derf | Wady => ""
    Dts => ""
    Dff | Dsf => ""
    Eac3 => "audio/eac3"
    Flac => "audio/flac"
    Film | Sox => ""
    Flv => "video/x-flv"
    Fwse => ""
    G722 | G7231 | G726 | G726Le | Dfpwm | Aptx | AptxHd => ""
    Gsm => ""
    H264 => ""
    Hls => "application/vnd.apple.mpegurl"
    Loas => ""
    Matroska => "video/x-matroska"
    Jpegls => ""
    Mjpeg => "video/x-mjpeg"
    Mlp => ""
    Mov => "video/mp4"
    Mp3 => "audio/mpeg"
    MpegPs => ""
    MpegTs => "video/mp2t"
    MpegVideo => ""
    Mpc7 => ""
    Mpc8 => ""
    Nut => ""
    Ogg => "application/ogg"
    Oma => "audio/x-oma"
    RealMedia => ""
    Qoa => ""
    Roq => ""
    Rsd => ""
    Sbc => ""
    Shorten => ""
    Smjpeg => ""
    Mmf => "application/vnd.smaf"
    Ircam => ""
    Daud => ""
    Ast => ""
    Rso | Wve => ""
    NistSphere => ""
    Spdif => ""
    Svx => ""
    Maud => ""
    Nsp => ""
    Avr => ""
    Tak => ""
    TrueHd => ""
    Tta => ""
    Voc => "audio/x-voc"
    W64 => "audio/x-w64"
    Wav => "audio/x-wav"
    Wsaud => ""
    Wsd => ""
    Wv => "audio/x-wavpack"
    Xwma => ""
    Vivo => ""
  }
}

///|
/// `AVProbeData`: the probe window plus the two optional hints FFmpeg also
/// scores (`filename` for the extension, `mime_type` for the MIME bonus). */
pub struct ProbeData {
  buf : Bytes
  filename : String
  mime_type : String
}

///|
/// Build a `ProbeData`. `filename` / `mime_type` default to "" (NULL in C). */
pub fn ProbeData::new(
  buf : Bytes,
  filename~ : String = "",
  mime_type~ : String = "",
) -> ProbeData {
  { buf, filename, mime_type, }
}

// ---------------------------------------------------------------------------
// Bounds-checked byte readers (AV_RB*/AV_RL* on a possibly short buffer)
// ---------------------------------------------------------------------------

///|
fn pb_u8(b : Bytes, i : Int32) -> UInt32 {
  if i < 0 || i >= b.length() {
    0U
  } else {
    b[i].to_uint()
  }
}

///|
fn pb_be16(b : Bytes, i : Int32) -> UInt32 {
  (pb_u8(b, i) << 8) | pb_u8(b, i + 1)
}

///|
/// One byte, zero outside the buffer (the C reads padding there). */
fn pb_byte(b : Bytes, i : Int32) -> Byte {
  if i < 0 || i >= b.length() {
    b'\x00'
  } else {
    b[i]
  }
}

///|
fn pb_be24(b : Bytes, i : Int32) -> UInt32 {
  (pb_u8(b, i) << 16) | (pb_u8(b, i + 1) << 8) | pb_u8(b, i + 2)
}

///|
fn pb_be32(b : Bytes, i : Int32) -> UInt32 {
  (pb_u8(b, i) << 24) |
  (pb_u8(b, i + 1) << 16) |
  (pb_u8(b, i + 2) << 8) |
  pb_u8(b, i + 3)
}

///|
fn pb_le32(b : Bytes, i : Int32) -> UInt32 {
  pb_u8(b, i) |
  (pb_u8(b, i + 1) << 8) |
  (pb_u8(b, i + 2) << 16) |
  (pb_u8(b, i + 3) << 24)
}

///|
fn pb_be64(b : Bytes, i : Int32) -> UInt64 {
  (pb_be32(b, i).to_uint64() << 32) | pb_be32(b, i + 4).to_uint64()
}

///|
/// Compare `n` bytes at `pos` against an ASCII tag; out-of-range is false so a
/// short probe window never matches. */
fn pb_match(b : Bytes, pos : Int32, tag : String) -> Bool {
  let n = tag.length()
  if pos < 0 || pos + n > b.length() {
    return false
  }
  for i in 0..<n {
    if b[pos + i].to_int() != tag[i].to_int() {
      return false
    }
  }
  true
}

///|
/// `strncmp` against an ASCII prefix. */
fn pb_prefix(b : Bytes, tag : String) -> Bool {
  pb_match(b, 0, tag)
}

// ---------------------------------------------------------------------------
// Extension matching (`av_match_ext`)
// ---------------------------------------------------------------------------

///|
/// The extension of `filename` (text after the last '.'), "" when absent. */
fn probe_file_ext(filename : String) -> String {
  let n = filename.length()
  let mut i = n - 1
  while i >= 0 {
    if filename[i] == '.' {
      return filename[i + 1:].to_owned()
    }
    i = i - 1
  }
  ""
}

///|
/// `av_match_ext`: the extension of `filename` matched against a
/// comma-separated list, case-insensitively. */
fn probe_match_ext(filename : String, extensions : String) -> Bool {
  if filename == "" || extensions == "" {
    return false
  }
  let ext = probe_file_ext(filename)
  if ext == "" {
    return false
  }
  @libavutil.av_match_name(ext, extensions)
}

// ---------------------------------------------------------------------------
// ASCII helpers for the text-based probes (HLS playlists, DASH MPD)
// ---------------------------------------------------------------------------

///|
/// Copy bytes up to the first NUL (the C string view `av_stristr` sees). */
fn probe_ascii(buf : Bytes) -> String {
  let chars : Array[Char] = []
  for i in 0..<buf.length() {
    let c = buf[i].to_int()
    if c == 0 {
      break
    }
    chars.push(c.unsafe_to_char())
  }
  String::from_array(chars)
}

///|
/// `av_stristr` over the C-string prefix of `buf`. */
fn probe_stristr(buf : Bytes, needle : String) -> Bool {
  @libavutil.av_stristr(probe_ascii(buf), needle) is Some(_)
}

// ---------------------------------------------------------------------------
// ID3v2 skipping (`av_probe_input_format3` prologue)
// ---------------------------------------------------------------------------

///|
/// `ff_id3v2_match` at a byte offset. */
fn probe_id3v2_match_at(buf : Bytes, off : Int32) -> Bool {
  if buf.length() - off < 10 {
    return false
  }
  pb_match(buf, off, "ID3") &&
  pb_u8(buf, off + 3) != 0xFFU &&
  pb_u8(buf, off + 4) != 0xFFU &&
  (pb_u8(buf, off + 6) & 0x80U) == 0U &&
  (pb_u8(buf, off + 7) & 0x80U) == 0U &&
  (pb_u8(buf, off + 8) & 0x80U) == 0U &&
  (pb_u8(buf, off + 9) & 0x80U) == 0U
}

///|
/// `ff_id3v2_tag_len` at a byte offset. */
fn probe_id3v2_tag_len_at(buf : Bytes, off : Int32) -> Int32 {
  if buf.length() - off < 10 {
    return 0
  }
  let mut len = ((pb_u8(buf, off + 6).reinterpret_as_int() & 0x7F) << 21) +
    ((pb_u8(buf, off + 7).reinterpret_as_int() & 0x7F) << 14) +
    ((pb_u8(buf, off + 8).reinterpret_as_int() & 0x7F) << 7) +
    (pb_u8(buf, off + 9).reinterpret_as_int() & 0x7F) +
    10
  if (pb_u8(buf, off + 5).reinterpret_as_int() & 0x10) != 0 {
    len = len + 10
  }
  len
}

///|
/// The `nodat` state of `av_probe_input_format3`: whether a leading ID3v2 tag
/// hid the real header, and therefore how much the extension may lift the
/// score.
pub(all) enum ProbeNoData {
  /// No ID3v2 tag was skipped.
  ProbeNoId3
  /// A tag was skipped but a second tag nearly filled the window.
  ProbeId3AlmostGreater
  /// The tag alone is larger than the probe window.
  ProbeId3Greater
  /// The tag is at least `PROBE_BUF_MAX`.
  ProbeId3GreaterMax
}

///|
/// Strip leading ID3v2 tags the way `av_probe_input_format3` does, returning
/// the remaining view and the `nodat` state. */
fn probe_skip_id3(buf : Bytes) -> (Bytes, ProbeNoData) {
  let size = buf.length()
  let mut off = 0
  let mut nodat = ProbeNoId3
  while size - off > 10 && probe_id3v2_match_at(buf, off) {
    let id3len = probe_id3v2_tag_len_at(buf, off)
    if size - off > id3len + 16 {
      if size - off < 2 * id3len + 16 {
        nodat = ProbeId3AlmostGreater
      }
      off = off + id3len
    } else if id3len >= probe_buf_max {
      nodat = ProbeId3GreaterMax
      break
    } else {
      nodat = ProbeId3Greater
      break
    }
  }
  (if off == 0 { buf } else { buf[off:].to_owned() }, nodat)
}

// ---------------------------------------------------------------------------
// Registry
// ---------------------------------------------------------------------------

///|
/// One entry of the probe registry: what `FFInputFormat` carries that the
/// scoring loop needs, plus the `read_probe` callback. */
priv struct ProbeEntry {
  id : FormatId
  probe : (ProbeData) -> Int32
}

///|
/// `ff_format_probe_table[]` in `libavformat/allformats.c` declaration order,
/// restricted to the demuxers this port implements. */
fn probe_registry() -> Array[ProbeEntry] {
  [
    { id: Aa, probe: probe_aa, },
    { id: Aac, probe: probe_adts_aac, },
    { id: Aax, probe: probe_aax, },
    { id: Ads, probe: probe_ads, },
    { id: Adx, probe: probe_adx, },
    { id: Ac3, probe: probe_ac3, },
    { id: Aiff, probe: probe_aiff, },
    { id: Aix, probe: probe_aix, },
    { id: Amr, probe: probe_amr, },
    { id: Ape, probe: probe_ape, },
    { id: Png, probe: probe_png, },
    { id: Asf, probe: probe_asf, },
    { id: Au, probe: probe_au, },
    { id: Avi, probe: probe_avi, },
    { id: Bfstm, probe: probe_bfstm, },
    { id: Brstm, probe: probe_brstm, },
    { id: Boa, probe: probe_boa, },
    { id: Caf, probe: probe_caf, },
    { id: Concat, probe: probe_concat, },
    { id: Dash, probe: probe_dash, },
    { id: Dcstr, probe: probe_dcstr, },
    { id: Dff, probe: probe_dff, },
    { id: Dsf, probe: probe_dsf, },
    { id: Dts, probe: probe_dts, },
    { id: Dtshd, probe: probe_dtshd, },
    { id: Eac3, probe: probe_eac3, },
    { id: Epaf, probe: probe_epaf, },
    { id: Flac, probe: probe_flac, },
    { id: Flv, probe: probe_flv, },
    { id: Fsb, probe: probe_fsb, },
    { id: G722, probe: pd => probe_telephony(pd, G722), },
    { id: G7231, probe: pd => probe_telephony(pd, G7231), },
    { id: G726, probe: pd => probe_telephony(pd, G726), },
    { id: G726Le, probe: pd => probe_telephony(pd, G726Le), },
    { id: Dfpwm, probe: pd => probe_telephony(pd, Dfpwm), },
    { id: Aptx, probe: pd => probe_telephony(pd, Aptx), },
    { id: AptxHd, probe: pd => probe_telephony(pd, AptxHd), },
    { id: Genh, probe: probe_genh, },
    { id: Gsm, probe: probe_gsm, },
    { id: Gxf, probe: probe_gxf, },
    { id: Mxf, probe: pd => av_mxf_probe(pd.buf), },
    { id: Ivf, probe: pd => av_ivf_probe(pd.buf), },
    { id: Y4m, probe: pd => av_y4m_probe(pd.buf), },
    { id: Gif, probe: pd => av_gif_probe(pd.buf), },
    { id: Bmp, probe: pd => av_bmp_probe(pd.buf), },
    { id: Pnm, probe: pd => av_pnm_probe(pd.buf), },
    { id: Tiff, probe: pd => av_tiff_probe(pd.buf), },
    { id: Qoi, probe: pd => av_qoi_probe(pd.buf), },
    { id: Hdr, probe: pd => av_hdr_probe(pd.buf), },
    { id: Sgi, probe: pd => av_sgi_probe(pd.buf), },
    { id: Sunrast, probe: pd => av_sunrast_probe(pd.buf), },
    { id: Dds, probe: pd => av_dds_probe(pd.buf), },
    { id: Pcx, probe: pd => av_pcx_probe(pd.buf), },
    { id: Dpx, probe: pd => av_dpx_probe(pd.buf), },
    { id: Jpeg2000, probe: pd => av_jpeg2000_probe(pd.buf), },
    { id: Ico, probe: pd => av_ico_probe(pd.buf), },
    { id: Srt, probe: pd => av_srt_probe(pd.buf), },
    { id: WebVtt, probe: pd => av_webvtt_probe(pd.buf), },
    { id: H264, probe: probe_h264, },
    { id: Hls, probe: probe_hls, },
    { id: Loas, probe: probe_loas, },
    { id: Lxf, probe: probe_lxf, },
    { id: Mca, probe: probe_mca, },
    { id: Matroska, probe: probe_matroska, },
    { id: Jpegls, probe: pd => av_jpegls_probe(pd.buf), },
    { id: Mjpeg, probe: probe_mjpeg, },
    { id: Mlp, probe: probe_mlp, },
    { id: Mov, probe: probe_mov, },
    { id: Mp3, probe: probe_mp3, },
    { id: MpegPs, probe: probe_mpegps, },
    { id: MpegTs, probe: probe_mpegts, },
    { id: MpegVideo, probe: probe_mpegvideo, },
    { id: Mpc7, probe: probe_mpc7, },
    { id: Mpc8, probe: probe_mpc8, },
    { id: Msf, probe: probe_msf, },
    { id: Musx, probe: probe_musx, },
    { id: Mv, probe: probe_mv, },
    { id: Nut, probe: probe_nut, },
    { id: Nuv, probe: probe_nuv, },
    { id: Ogg, probe: probe_ogg, },
    { id: Oma, probe: probe_oma, },
    { id: RedSpark, probe: probe_redspark, },
    { id: RealMedia, probe: probe_realmedia, },
    { id: Qoa, probe: probe_qoa, },
    { id: Pvf, probe: probe_pvf, },
    { id: Sbc, probe: probe_sbc, },
    { id: Scd, probe: probe_scd, },
    { id: Sds, probe: probe_sds, },
    { id: Sdx, probe: probe_sdx, },
    { id: Shorten, probe: probe_shorten, },
    { id: Siff, probe: probe_siff, },
    { id: Spdif, probe: probe_spdif, },
    { id: Svag, probe: probe_svag, },
    { id: Svs, probe: probe_svs, },
    { id: Svx, probe: probe_svx, },
    { id: Swf, probe: probe_swf, },
    { id: Maud, probe: probe_maud, },
    { id: Nsp, probe: probe_nsp, },
    { id: Avr, probe: probe_avr, },
    { id: Tak, probe: probe_tak, },
    { id: Thp, probe: probe_thp, },
    { id: TrueHd, probe: probe_truehd, },
    { id: Tta, probe: probe_tta, },
    { id: Vag, probe: probe_vag, },
    { id: Voc, probe: probe_voc, },
    { id: Vpk, probe: probe_vpk, },
    { id: Xvag, probe: probe_xvag, },
    { id: Alp, probe: probe_alp, },
    { id: Apm, probe: probe_apm, },
    { id: Apc, probe: probe_apc, },
    { id: Fwse, probe: probe_fwse, },
    { id: Sol, probe: probe_sol, },
    { id: Derf, probe: probe_derf, },
    { id: Wady, probe: probe_wady, },
    { id: Gdv, probe: probe_gdv, },
    { id: Rsd, probe: probe_rsd, },
    { id: Iss, probe: probe_iss, },
    { id: Smjpeg, probe: probe_smjpeg, },
    { id: Mmf, probe: probe_mmf, },
    { id: Ircam, probe: probe_ircam, },
    { id: Daud, probe: _ => 0, },
    { id: Ast, probe: probe_ast, },
    { id: Rso, probe: _ => 0, },
    { id: Wve, probe: probe_wve, },
    { id: NistSphere, probe: probe_sphere, },
    { id: Film, probe: probe_film, },
    { id: Sox, probe: probe_sox, },
    { id: PpBnk, probe: probe_pp_bnk, },
    { id: Kvag, probe: probe_kvag, },
    { id: ArgoAsf, probe: probe_argo_asf, },
    { id: ArgoCvg, probe: probe_argo_cvg, },
    { id: Roq, probe: probe_roq, },
    { id: W64, probe: probe_w64, },
    { id: Wsaud, probe: probe_wsaud, },
    { id: Wsd, probe: probe_wsd, },
    { id: Wsvqa, probe: probe_wsvqa, },
    { id: Wv, probe: probe_wv, },
    { id: Xwma, probe: probe_xwma, },
    { id: Vivo, probe: probe_vivo, },
    { id: Wav, probe: probe_wav, },
  ]
}

///|
/// `av_probe_input_format3`: score every registered demuxer over the same
/// window and return the winner. A tie yields `None` (FFmpeg clears `fmt`),
/// and `is_opened` is not modelled because every format here is a file format
/// (`AVFMT_NOFILE` is never set).
///
/// Scores are the raw `read_probe` values in `0..=100`, optionally lifted by
/// the filename extension and the MIME bonus exactly as in `format.c`.
pub fn av_probe_input_format(pd : ProbeData) -> (FormatId?, Int32) {
  let (view, nodat) = probe_skip_id3(pd.buf)
  let lpd : ProbeData = {
    buf: view,
    filename: pd.filename,
    mime_type: pd.mime_type,
  }
  let mut score_max = 0
  let mut found : FormatId? = None
  for entry in probe_registry() {
    let mut score = (entry.probe)(lpd)
    if probe_match_ext(lpd.filename, entry.id.extensions()) {
      let ext_score = match nodat {
        ProbeNoId3 => 1
        ProbeId3Greater | ProbeId3AlmostGreater => probe_score_extension / 2 - 1
        ProbeId3GreaterMax => probe_score_extension
      }
      score = imax(score, ext_score)
    }
    if lpd.mime_type != "" &&
      @libavutil.av_match_name(lpd.mime_type, entry.id.mime_type()) {
      score = imin(score + probe_score_mime_bonus, probe_score_max)
    }
    if score > score_max {
      score_max = score
      found = Some(entry.id)
    } else if score == score_max {
      found = None
    }
  }
  if nodat is ProbeId3Greater {
    score_max = imin(probe_score_extension / 2 - 1, score_max)
  }
  (found, score_max)
}

///|
/// `av_probe_input_format2`: the same probe, additionally refusing a winner
/// whose score is at most `score_max` (FFmpeg's `av_probe_input_format2` drops
/// low-confidence matches).
pub fn av_probe_input_format2(pd : ProbeData) -> (FormatId?, Int32) {
  let (fmt, score) = av_probe_input_format(pd)
  if score <= probe_score_retry {
    (None, score)
  } else {
    (fmt, score)
  }
}

// ---------------------------------------------------------------------------
// Buffer probing (`av_probe_input_buffer2`)
// ---------------------------------------------------------------------------

///|
/// `av_probe_input_buffer2`: read up to `max_probe_size` bytes from `pb`,
/// doubling the window from `PROBE_BUF_MIN` until a format is recognised or
/// the data runs out. The context is rewound to its original position, which
/// is what FFmpeg's `ffio_rewind_with_probe_data` achieves by keeping the
/// probe buffer.
///
/// Returns the format (when any) plus the final score. Unlike C, the rewind is
/// a plain `avio_seek` back to the start; callers that need the buffered bytes
/// already have them in their own source.
pub fn av_probe_input_buffer(
  pb : AvioContext,
  filename~ : String = "",
  mime_type~ : String = "",
  max_probe_size~ : Int32 = probe_buf_max,
) -> Result[(FormatId?, Int32), String] {
  let max_probe_size = if max_probe_size == 0 {
    probe_buf_max
  } else {
    max_probe_size
  }
  if max_probe_size < probe_buf_min {
    return Err("EINVAL")
  }
  let start = pb.avio_tell()
  let mut probe_size = probe_buf_min
  let mut collected = Bytes::make(0, b'\x00')
  let mut result : (FormatId?, Int32) = (None, 0)
  let mut done = false
  while !done && probe_size <= max_probe_size {
    let want = probe_size - collected.length()
    let chunk = match pb.avio_read(want) {
      Ok(b) => b
      Err(_) => Bytes::make(0, b'\x00')
    }
    if chunk.length() > 0 {
      let merged : Array[Byte] = []
      for i in 0..<collected.length() {
        merged.push(collected[i])
      }
      for i in 0..<chunk.length() {
        merged.push(chunk[i])
      }
      collected = Bytes::from_array(merged[:])
    }
    // Re-probe the accumulated bytes with the current retry floor.
    let pd = ProbeData::new(collected, filename~, mime_type~)
    let (fmt, score) = av_probe_input_format(pd)
    let floor = if probe_size < max_probe_size { probe_score_retry } else { 0 }
    if fmt is Some(_) && score > floor {
      result = (fmt, score)
      done = true
    } else {
      // Keep the read cursor where it is: the C accumulates `buf_offset`
      // across iterations and only rewinds once, after probing finishes.
      result = (fmt, score)
      if chunk.length() == 0 {
        done = true
      } else {
        let next = imin(probe_size * 2, imax(max_probe_size, probe_size + 1))
        if next == probe_size {
          done = true
        } else {
          probe_size = next
        }
      }
    }
  }
  let _ = avio_seek_quiet(pb, start)
  match result {
    (Some(_), _) => Ok(result)
    (None, _) => Err("EINVAL")
  }
}

///|
/// Rewind helper: `avio_seek` back to an absolute position, ignoring the
/// result (the C code only logs a warning when the source is non-seekable). */
fn avio_seek_quiet(pb : AvioContext, pos : Int64) -> Unit {
  match pb.avio_seek(pos, SEEK_SET) {
    Ok(_) => ()
    Err(_) => ()
  }
}
