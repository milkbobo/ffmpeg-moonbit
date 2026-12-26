// Moved to the restricted format_shared package on 2026-12-08.
///|
/// Codec identifier mapping for the two containers ported so far.
///
/// * Matroska: `ff_mkv_codec_tags[]` from `libavformat/matroska.c` (WebM
///   restrictions are implicit in the IDs the muxer writes).
/// Copyright (c) 2001 Fabrice Bellard
/// Copyright (c) 2002 Francois Revol <revol@free.fr>
/// Copyright (c) 2006 Baptiste Coudurier <baptiste.coudurier@free.fr>
/// Copyright (c) 2003-2004 The FFmpeg project
/// * MP4/MOV: the subset of `ff_codec_movvideo_tags[]` /
///   `ff_codec_movaudio_tags[]` (`libavformat/isom_tags.c`) covering the
///   codecs of this project plus the common neighbours.
///
/// The identifiers are FFmpeg's `AVCodecID` names (lower case: "h264",
/// "hevc", "aac", "mp3", ...). An unknown tag returns "".

///|
/// `ff_mkv_codec_tags`: Matroska CodecID → codec name.
pub fn ff_mkv_codec_id(codec_id : String) -> String {
  match codec_id {
    "A_AAC" => "aac"
    "A_AC3" => "ac3"
    "A_EAC3" => "eac3"
    "A_ALAC" => "alac"
    "A_DTS" => "dts"
    "A_FLAC" => "flac"
    "A_MLP" => "mlp"
    "A_MPEG/L1" => "mp1"
    "A_MPEG/L2" => "mp2"
    "A_MPEG/L3" => "mp3"
    "A_OPUS" => "opus"
    "A_OPUS/EXPERIMENTAL" => "opus"
    "A_TRUEHD" => "truehd"
    "A_TTA1" => "tta"
    "A_VORBIS" => "vorbis"
    "A_WAVPACK4" => "wavpack"
    "A_PCM/INT/LIT" => "pcm_s16le"
    "A_PCM/INT/BIG" => "pcm_s16be"
    "A_PCM/FLOAT/IEEE" => "pcm_f32le"
    "D_WEBVTT/SUBTITLES"
    | "D_WEBVTT/CAPTIONS"
    | "D_WEBVTT/DESCRIPTIONS"
    | "D_WEBVTT/METADATA" => "webvtt"
    "S_TEXT/UTF8" | "S_TEXT/ASCII" => "subrip"
    "S_TEXT/ASS" | "S_ASS" => "ass"
    "S_TEXT/SSA" | "S_SSA" => "ass"
    "S_VOBSUB" => "dvd_subtitle"
    "S_DVBSUB" => "dvb_subtitle"
    "S_HDMV/PGS" => "hdmv_pgs_subtitle"
    "V_AV1" => "av1"
    "V_AVS2" => "avs2"
    "V_AVS3" => "avs3"
    "V_DIRAC" => "dirac"
    "V_FFV1" => "ffv1"
    "V_JPEG2000" => "jpeg2000"
    "V_MJPEG" => "mjpeg"
    "V_MPEG1" => "mpeg1video"
    "V_MPEG2" => "mpeg2video"
    "V_MPEG4/ISO/ASP" | "V_MPEG4/ISO/AP" | "V_MPEG4/ISO/SP" => "mpeg4"
    "V_MPEG4/ISO/AVC" => "h264"
    "V_MPEGH/ISO/HEVC" => "hevc"
    "V_MPEGI/ISO/VVC" => "vvc"
    "V_MPEG4/MS/V3" => "msmpeg4v3"
    "V_PRORES" => "prores"
    "V_REAL/RV10" => "rv10"
    "V_REAL/RV20" => "rv20"
    "V_REAL/RV30" => "rv30"
    "V_REAL/RV40" => "rv40"
    "V_SNOW" => "snow"
    "V_THEORA" => "theora"
    "V_UNCOMPRESSED" => "rawvideo"
    "V_VP3" => "vp3"
    "V_VP8" => "vp8"
    "V_VP9" => "vp9"
    _ => ""
  }
}

///|
/// `mov_codec_id`: a tag the MOV table does not know that starts with `ms`
/// or `TS` is a WAVEFORMAT tag in its low 16 bits (byte-swapped), e.g.
/// `ms\x00\x02` is MS ADPCM and `ms\x00\x11` IMA ADPCM. The resolved
/// codec name, or `""` when the tag is not such a fallback.
pub fn mov_wav_fallback_codec(codec : String) -> String {
  if codec.length() == 4 {
    let c = codec.to_array()
    if (c[0] == 'm' && c[1] == 's') || (c[0] == 'T' && c[1] == 'S') {
      return ff_wav_codec_id(c[3].to_int() | (c[2].to_int() << 8), 0)
    }
  }
  ""
}

///|
/// MP4/MOV sample-entry fourcc → codec name. `codec_id` carries the codec
/// resolved from `esds` for `mp4a` or the byte order from `enda` for float PCM.
pub fn mov_codec_name(codec : String, codec_id : String) -> String {
  let wav = mov_wav_fallback_codec(codec)
  if wav != "" {
    return wav
  }
  match codec {
    "avc1" | "avc2" | "avc3" | "avc4" | "aivx" | "dvav" | "dva1" => "h264"
    "hev1" | "hvc1" | "dvhe" | "dvh1" => "hevc"
    "av01" => "av1"
    "vp08" => "vp8"
    "vp09" => "vp9"
    "mp4v" => "mpeg4"
    "h263" | "s263" | "H263" | "S263" => "h263"
    "h261" | "H261" => "h261"
   "cvid" | "CVID" => "cinepak"
   "rle " | "RLE " => "qtrle"
   "rpza" | "RPZA" => "rpza"
   "smc " | "SMC " => "smc"
  "8BPS" | "8bps" => "8bps"
    "WMV1" | "wmv1" => "wmv1"
    "WMV2" | "wmv2" | "GXVE" | "gxve" => "wmv2"
    "rv10" | "RV10" => "rv10"
    "rv20" | "RV20" => "rv20"
    "rv30" | "RV30" => "rv30"
    "rv40" | "RV40" => "rv40"
    "MPG4" | "mpg4" | "MP41" | "mp41" => "msmpeg4v1"
    "MP42" | "mp42" | "DIV2" | "div2" => "msmpeg4v2"
    "MP43" | "mp43" | "DIV3" | "div3" | "DIV4" | "div4" | "DIV5" |
    "div5" | "DIV6" | "div6" | "MPG3" | "mpg3" | "DVX3" | "dvx3" |
    "AP41" | "ap41" | "COL1" | "col1" | "COL0" | "col0" | "3IVD" |
    "3ivd" => "msmpeg4v3"
    "dvcp" | "dvc " | "dvlp" | "dvl " | "dvpp" | "dv5p" | "dv5n" |
    "AVdv" | "AVd1" | "dvhq" | "dvhp" | "dvh2" | "dvh4" | "dvh5" |
    "dvh6" | "dvh3" => "dvvideo"
    "jpeg" | "mjpa" | "mjpg" => "mjpeg"
    "mjpb" => "mjpegb"
    "png " => "png"
    "apco" | "apcs" | "apcn" | "apch" | "ap4h" | "ap4x" => "prores"
    "mp4a" => if codec_id != "" { codec_id } else { "aac" }
    ".mp3" | "mp3 " | "0x6D730055" => "mp3"
    "ac-3" => "ac3"
    "ec-3" => "eac3"
    "dtsc" | "dtsh" | "dtsl" | "dtse" | "DTS " => "dts"
    "mlpa" => "truehd"
    "Opus" => "opus"
    "fLaC" => "flac"
    "alac" => "alac"
    "samr" => "amrnb"
    "sawb" => "amrwb"
    "agsm" => "gsm"
    "ima4" => "adpcm_ima_qt"
    "MAC3" => "mace3"
    "MAC6" => "mace6"
    "alaw" => "pcm_alaw"
    "ulaw" => "pcm_mulaw"
    "twos" => "pcm_s16be"
    "sowt" => "pcm_s16le"
    "raw " => "pcm_u8"
    "in24" => "pcm_s24le"
    "in32" => "pcm_s32le"
    "fl32" => if codec_id == "pcm_f32le" { "pcm_f32le" } else { "pcm_f32be" }
    "fl64" => if codec_id == "pcm_f64le" { "pcm_f64le" } else { "pcm_f64be" }
    "tx3g" => "mov_text"
    "wvtt" => "webvtt"
    _ => codec
  }
}

///|
/// `ff_wav_codec_id`: the subset of `ff_codec_wav_tags` this port names,
/// resolved by bits per sample where the tag table has several entries.
pub fn ff_wav_codec_id(tag : Int32, bits : Int32) -> String {
  match tag {
    0x0001 =>
      if bits <= 8 {
        "pcm_u8"
      } else if bits <= 16 {
        "pcm_s16le"
      } else if bits <= 24 {
        "pcm_s24le"
      } else if bits <= 32 {
        "pcm_s32le"
      } else {
        "pcm_s64le"
      }
    0x0003 => if bits > 32 { "pcm_f64le" } else { "pcm_f32le" }
    0x0002 => "adpcm_ms"
    0x0006 => "pcm_alaw"
    0x0007 => "pcm_mulaw"
    0x000A => "wmavoice"
    0x0010 | 0x0017 => "adpcm_ima_oki"
    0x0011 => "adpcm_ima_wav"
    0x0020 => "adpcm_yamaha"
    0x0031 | 0x0032 | 0x1500 => "gsm_ms"
    0x028F => "adpcm_g722"
    0x028E => "msnsiren"
    0x0042 | 0x0111 | 0xA100 => "g723_1"
    0x0045 | 0x0014 | 0x0040 | 0x0064 => "adpcm_g726"
    0x0050 => "mp2"
    0x0055 => "mp3"
    0x0061 => "adpcm_ima_dk4"
    0x0062 => "adpcm_ima_dk3"
    0x0083 | 0x2222 => "g729"
    0x00FF | 0x1600 | 0x1610 => "aac"
    0x0130 => "sipr"
    0x1602 => "aac_latm"
    0x0160 => "wmav1"
    0x0161 => "wmav2"
    0x0162 => "wmapro"
    0x0163 => "wmalossless"
    0x0200 => "adpcm_ct"
    0x0270 => "atrac3"
    0x2000 => "ac3"
    0x2001 => "dts"
    0x5346 => "adpcm_swf"
    0x594A => "xan_dpcm"
    0xF1AC => "flac"
    _ => ""
  }
}


///|
/// `av_get_bits_per_sample` for the PCM/ADPCM codecs this demuxer names. */
pub fn wav_bits_per_sample(codec : String) -> Int32 {
  match codec {
    "dfpwm" => 1
    "pcm_u8"
    | "pcm_s8"
    | "pcm_alaw"
    | "pcm_mulaw"
    | "derf_dpcm"
    | "wady_dpcm" => 8
    "pcm_s16le" | "pcm_s16be" | "pcm_u16le" | "pcm_u16be" => 16
    "pcm_s24le" | "pcm_s24be" | "pcm_u24le" | "pcm_u24be" => 24
    "pcm_s32le"
    | "pcm_s32be"
    | "pcm_u32le"
    | "pcm_u32be"
    | "pcm_f32le"
    | "pcm_f32be"
    | "pcm_f24le"
    | "pcm_f16le" => 32
    "pcm_f64le" | "pcm_f64be" | "pcm_s64le" | "pcm_s64be" => 64
    "adpcm_ms"
    | "adpcm_ima_wav"
    | "adpcm_ima_oki"
    | "adpcm_ct"
    | "adpcm_yamaha"
    | "adpcm_g722" => 4
    _ => 0
  }
}


///|
/// `ff_pcm_default_packet_size`; a negative result becomes the C's 4096
/// fallback in `set_max_size`. */
pub fn wav_pcm_default_packet_size(
  block_align : Int32,
  codec : String,
  sample_rate : Int32,
  channels : Int32,
  bit_rate : Int32,
) -> Int32 {
  if block_align <= 0 {
    return -1
  }
  let max_samples = 2147483647 / block_align
  let bits = wav_bits_per_sample(codec)
  let mut br = bit_rate.to_int64()
  if bits > 0 && sample_rate > 0 && channels > 0 {
    br = bits.to_int64() * sample_rate.to_int64() * channels.to_int64()
  }
  let mut nb_samples = 0
  if br > 0 {
    let mut n = br /
      8L /
      pcm_demux_target_fps.to_int64() /
      block_align.to_int64()
    if n < 1L {
      n = 1L
    }
    if n > max_samples.to_int64() {
      n = max_samples.to_int64()
    }
    nb_samples = 1 << wav_log2(n.to_int())
  } else {
    nb_samples = 4096 / block_align
    if nb_samples < 1 {
      nb_samples = 1
    }
    if nb_samples > max_samples {
      nb_samples = max_samples
    }
  }
  block_align * nb_samples
}

///|
/// `PCM_DEMUX_TARGET_FPS`: the packetiser aims for this many PCM packets
/// per second. */
pub let pcm_demux_target_fps : Int32 = 10

///|
/// `av_log2` for a positive value. */
pub fn wav_log2(v : Int32) -> Int32 {
  let mut n = -1
  let mut x = v
  while x > 0 {
    x = x >> 1
    n = n + 1
  }
  n
}

