///|
/// Matroska/WebM slice 3: Tracks — the `TrackEntry` family of
/// `libavformat/matroskadec.c` (`matroska_tracks[]`, `matroska_track[]`,
/// `matroska_track_video[]`, `matroska_track_audio[]`,
/// `matroska_track_encodings[]`, `matroska_block_addition_mapping[]`).
///
/// Copyright (c) 2003-2008 The FFmpeg Project.
/// LGPL-2.1-or-later. Modified for MoonBit on 2026-12-04.
///
/// Out of scope (later slices, per README): TrackOperation (3D plane
/// combining), VideoColour/VideoProjection masters and content encryption —
/// recognised and skipped. Content encodings are parsed into records but not
/// applied (header stripping happens at block demux).

// ---------------------------------------------------------------------------
// element ids (matroska.h)
// ---------------------------------------------------------------------------

pub let matroska_id_trackentry : UInt32 = 0xAE

///|
pub let matroska_id_tracknumber : UInt32 = 0xD7

///|
pub let matroska_id_trackuid : UInt32 = 0x73C5

///|
pub let matroska_id_tracktype : UInt32 = 0x83

///|
pub let matroska_id_trackvideo : UInt32 = 0xE0

///|
pub let matroska_id_trackaudio : UInt32 = 0xE1

///|
pub let matroska_id_trackoperation : UInt32 = 0xE2

///|
pub let matroska_id_codecid : UInt32 = 0x86

///|
pub let matroska_id_codecprivate : UInt32 = 0x63A2

///|
pub let matroska_id_codecdelay : UInt32 = 0x56AA

///|
pub let matroska_id_seekpreroll : UInt32 = 0x56BB

///|
pub let matroska_id_trackname : UInt32 = 0x536E

///|
pub let matroska_id_tracklanguage : UInt32 = 0x22B59C

///|
pub let matroska_id_trackflagdefault : UInt32 = 0x88

///|
pub let matroska_id_trackflagforced : UInt32 = 0x55AA

///|
pub let matroska_id_trackflaghearingimpaired : UInt32 = 0x55AB

///|
pub let matroska_id_trackflagvisualimpaired : UInt32 = 0x55AC

///|
pub let matroska_id_trackflagtextdescriptions : UInt32 = 0x55AD

///|
pub let matroska_id_trackflagoriginal : UInt32 = 0x55AE

///|
pub let matroska_id_trackflagcommentary : UInt32 = 0x55AF

///|
pub let matroska_id_trackdefaultduration : UInt32 = 0x23E383

///|
pub let matroska_id_trackcontentencodings : UInt32 = 0x6D80

///|
pub let matroska_id_trackcontentencoding : UInt32 = 0x6240

///|
pub let matroska_id_tracktimecodescale : UInt32 = 0x23314F

///|
pub let matroska_id_trackmaxblkaddid : UInt32 = 0x55EE

///|
pub let matroska_id_trackblkaddmapping : UInt32 = 0x41E4

///|
pub let matroska_id_videoframerate : UInt32 = 0x2383E3

///|
pub let matroska_id_videodisplaywidth : UInt32 = 0x54B0

///|
pub let matroska_id_videodisplayheight : UInt32 = 0x54BA

///|
pub let matroska_id_videopixelwidth : UInt32 = 0xB0

///|
pub let matroska_id_videopixelheight : UInt32 = 0xBA

///|
pub let matroska_id_videopixelcropb : UInt32 = 0x54AA

///|
pub let matroska_id_videopixelcropt : UInt32 = 0x54BB

///|
pub let matroska_id_videopixelcropl : UInt32 = 0x54CC

///|
pub let matroska_id_videopixelcropr : UInt32 = 0x54DD

///|
pub let matroska_id_videodisplayunit : UInt32 = 0x54B2

///|
pub let matroska_id_videoflaginterlaced : UInt32 = 0x9A

///|
pub let matroska_id_videofieldorder : UInt32 = 0x9D

///|
pub let matroska_id_videostereomode : UInt32 = 0x53B8

///|
pub let matroska_id_videoalphamode : UInt32 = 0x53C0

///|
pub let matroska_id_videocolorspace : UInt32 = 0x2EB524
pub let matroska_id_videocolor : UInt32 = 0x55B0
pub let matroska_id_videocolorrange : UInt32 = 0x55B9

///|
pub let matroska_id_audiosamplingfreq : UInt32 = 0xB5

///|
pub let matroska_id_audiooutsamplingfreq : UInt32 = 0x78B5

///|
pub let matroska_id_audiobitdepth : UInt32 = 0x6264

///|
pub let matroska_id_audiochannels : UInt32 = 0x9F

///|
pub let matroska_id_encodingscope : UInt32 = 0x5032

///|
pub let matroska_id_encodingtype : UInt32 = 0x5033

///|
pub let matroska_id_encodingcompression : UInt32 = 0x5034

///|
pub let matroska_id_encodingcompalgo : UInt32 = 0x4254

///|
pub let matroska_id_encodingcompsettings : UInt32 = 0x4255

///|
pub let matroska_id_blkaddidvalue : UInt32 = 0x41E7

///|
pub let matroska_id_blkaddidname : UInt32 = 0x41E6

///|
pub let matroska_id_blkaddidtype : UInt32 = 0x41E5

///|
pub let matroska_id_blkaddidextradata : UInt32 = 0x41E8

///|
/// `MatroskaTrackType`: 1 video, 2 audio, 3 complex, 16 logo, 17 subtitle,
/// 18 buttons, 32 control. */
pub let mkv_track_type_video : UInt64 = 1

///|
pub let mkv_track_type_audio : UInt64 = 2

///|
pub let mkv_track_type_subtitle : UInt64 = 17

///|
/// `MATROSKA_TRACK_ENCODING_COMP_*`: 0 zlib, 1 bzlib, 2 lzo1x, 3 header
/// strip. */
pub let mkv_comp_header_strip : UInt64 = 3

// ---------------------------------------------------------------------------
// data model
// ---------------------------------------------------------------------------

///|
/// `MatroskaTrackVideo` (the fields this slice consumes; colour/projection
/// masters are skipped). */
pub struct MkvTrackVideo {
  mut frame_rate : Double
  /// Display dimensions default to -1 ("unset") as in the C.
  mut display_width : UInt64
  mut display_height : UInt64
  mut pixel_width : UInt64
  mut pixel_height : UInt64
  mut pixel_crop_bottom : UInt64
  mut pixel_crop_top : UInt64
  mut pixel_crop_left : UInt64
  mut pixel_crop_right : UInt64
  mut display_unit : UInt64
  mut interlaced : UInt64
  mut field_order : UInt64
  /// `Colour` `Range`: 1 broadcast (limited), 2 full.
  mut color_range : UInt64
  mut stereo_mode : UInt64
  mut alpha_mode : UInt64
  mut color_space : Bytes?
}

///|
/// `MatroskaTrackAudio`. */
pub struct MkvTrackAudio {
  /// SamplingFrequency, default 8000.0.
  mut samplerate : Double
  /// OutputSamplingFrequency.
  mut out_samplerate : Double
  mut bitdepth : UInt64
  /// Channels, default 1.
  mut channels : UInt64
}

///|
/// `MatroskaTrackEncoding` (compression only; encryption is skipped). */
pub struct MkvTrackEncoding {
  /// ContentEncodingScope, default 1.
  mut scope : UInt64
  /// ContentEncodingType, default 0 (compression).
  mut encoding_type : UInt64
  /// ContentCompAlgo, default 0 (zlib).
  mut comp_algo : UInt64
  /// ContentCompSettings raw bytes.
  mut comp_settings : Bytes?
}

///|
/// `MatroskaBlockAdditionMapping`. */
pub struct MkvBlockAddition {
  mut value : UInt64
  mut name : String?
  /// ContentElemType, default 0.
  mut elem_type : UInt64
  mut extradata : Bytes?
}

///|
/// `MatroskaTrack` (the fields this slice consumes). */
pub struct MkvTrack {
  /// TrackNumber.
  mut num : UInt64
  mut name : String?
  /// TrackUID.
  mut uid : UInt64
  /// TrackType (see `mkv_track_type_*`).
  mut track_type : UInt64
  /// CodecID string ("V_VP9", "A_OPUS", ...).
  mut codec_id : String?
  /// CodecPrivate payload (extradata).
  mut codec_priv : Bytes?
  /// VfW `biBitCount` or QuickTime sample depth (0 when unset).
  mut bits_per_coded_sample : Int32
  /// Packed 256-entry RGB palette from a `V_QUICKTIME` sample description.
  mut palette : Bytes?
  /// `A_MS/ACM` WAVEFORMATEX `nBlockAlign` (0 when unset).
  mut block_align : Int32
  /// `A_MS/ACM` WAVEFORMATEX average bit rate in bits/s (0 when unset).
  mut bit_rate : Int32
  /// True when a fixup replaced `codec_id` with a resolved codec name.
  mut codec_resolved : Bool
  /// CodecDelay, in time_scale units.
  mut codec_delay : UInt64
  /// TrackLanguage, default "eng".
  mut language : String
  /// DefaultDuration (ns).
  mut default_duration : UInt64
  /// TrackTimecodeScale, default 1.0.
  mut time_scale : Double
  mut flag_commentary : UInt64
  /// TrackFlagDefault, default 1.
  mut flag_default : UInt64
  mut flag_forced : UInt64
  mut flag_hearingimpaired : UInt64
  mut flag_visualimpaired : UInt64
  mut flag_textdescriptions : UInt64
  mut flag_original : UInt64
  /// MaxBlockAdditionID.
  mut max_block_additional_id : UInt64
  /// SeekPreRoll.
  mut seek_preroll : UInt64
  video : MkvTrackVideo
  audio : MkvTrackAudio
  encodings : Array[MkvTrackEncoding]
  block_additions : Array[MkvBlockAddition]
}

///|
/// A track with the table defaults applied (the C's zero-init plus the
/// `ebml_parse_nest` pre-pass).
fn new_mkv_track() -> MkvTrack {
  {
    num: 0,
    name: None,
    uid: 0,
    track_type: 0,
    codec_id: None,
    codec_priv: None,
    bits_per_coded_sample: 0,
    palette: None,
    block_align: 0,
    bit_rate: 0,
    codec_resolved: false,
    codec_delay: 0,
    language: "eng",
    default_duration: 0,
    time_scale: 1.0,
    flag_commentary: 0,
    flag_default: 1,
    flag_forced: 0,
    flag_hearingimpaired: 0,
    flag_visualimpaired: 0,
    flag_textdescriptions: 0,
    flag_original: 0,
    max_block_additional_id: 0,
    seek_preroll: 0,
    video: {
      frame_rate: 0.0,
      display_width: 0xFFFFFFFFFFFFFFFFUL, // -1: unset
      display_height: 0xFFFFFFFFFFFFFFFFUL,
      pixel_width: 0,
      pixel_height: 0,
      pixel_crop_bottom: 0,
      pixel_crop_top: 0,
      pixel_crop_left: 0,
      pixel_crop_right: 0,
      display_unit: 0,
      interlaced: 0,
      field_order: 0,
      color_range: 0,
      stereo_mode: 0,
      alpha_mode: 0,
      color_space: None,
    },
    audio: {
      samplerate: 8000.0,
      out_samplerate: 0.0,
      bitdepth: 0,
      channels: 1,
    },
    encodings: [],
    block_additions: [],
  }
}

// ---------------------------------------------------------------------------
// table factories
// ---------------------------------------------------------------------------

///|
/// A scalar sink helper: match and assign, or `EINVAL` on a kind mismatch. */
fn sink_u64(
  dst : (UInt64) -> Unit,
) -> (EbmlValue, Int64) -> Result[Unit, String] {
  (v, _) => {
    match v {
      U(u) => {
        dst(u)
        Ok(())
      }
      _ => Err("EINVAL")
    }
  }
}

///|
/// Float sink. */
fn sink_f64(
  dst : (Double) -> Unit,
) -> (EbmlValue, Int64) -> Result[Unit, String] {
  (v, _) => {
    match v {
      F(f) => {
        dst(f)
        Ok(())
      }
      _ => Err("EINVAL")
    }
  }
}

///|
/// String sink. */
fn sink_str(
  dst : (String) -> Unit,
) -> (EbmlValue, Int64) -> Result[Unit, String] {
  (v, _) => {
    match v {
      S(s) => {
        dst(s)
        Ok(())
      }
      _ => Err("EINVAL")
    }
  }
}

///|
/// Bytes sink. */
fn sink_bin(
  dst : (Bytes) -> Unit,
) -> (EbmlValue, Int64) -> Result[Unit, String] {
  (v, _) => {
    match v {
      B(b) => {
        dst(b)
        Ok(())
      }
      _ => Err("EINVAL")
    }
  }
}

///|
/// `matroska_track_video[]` (colour/projection masters skipped). */
fn matroska_track_video_table(t : MkvTrack) -> Array[EbmlSyntax] {
  // sinks write through `t.video.<f>`: MkvTrackVideo is a value struct, so a
  // captured local copy would lose every assignment
  [
    {
      id: matroska_id_videoframerate,
      kind: Float(0.0),
      sink: Some(sink_f64(f => t.video.frame_rate = f)),
    },
    {
      id: matroska_id_videodisplaywidth,
      kind: Uint(0xFFFFFFFFFFFFFFFFUL),
      sink: Some(sink_u64(u => t.video.display_width = u)),
    },
    {
      id: matroska_id_videodisplayheight,
      kind: Uint(0xFFFFFFFFFFFFFFFFUL),
      sink: Some(sink_u64(u => t.video.display_height = u)),
    },
    {
      id: matroska_id_videopixelwidth,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_width = u)),
    },
    {
      id: matroska_id_videopixelheight,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_height = u)),
    },
    {
      id: matroska_id_videopixelcropb,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_crop_bottom = u)),
    },
    {
      id: matroska_id_videopixelcropt,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_crop_top = u)),
    },
    {
      id: matroska_id_videopixelcropl,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_crop_left = u)),
    },
    {
      id: matroska_id_videopixelcropr,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.pixel_crop_right = u)),
    },
    {
      id: matroska_id_videodisplayunit,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.display_unit = u)),
    },
    {
      id: matroska_id_videoflaginterlaced,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.interlaced = u)),
    },
    {
      id: matroska_id_videofieldorder,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.field_order = u)),
    },
    {
      id: matroska_id_videostereomode,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.stereo_mode = u)),
    },
    {
      id: matroska_id_videoalphamode,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.video.alpha_mode = u)),
    },
    {
      id: matroska_id_videocolorspace,
      kind: Bin,
      sink: Some(sink_bin(b => t.video.color_space = Some(b))),
    },
    {
      id: matroska_id_videocolor,
      kind: Bin,
      sink: Some(sink_bin(b => t.video.color_range = matroska_colour_range(b))),
    },
  ]
}

///|
/// The `Range` child (0x55B9, one byte) of a `Colour` element's payload.
fn matroska_colour_range(body : Bytes) -> UInt64 {
  let n = body.length()
  let mut i = 0
  while i + 2 < n {
    let id = (body[i].to_int() << 8) | body[i + 1].to_int()
    // a one-byte length descriptor (the marker bit is masked off)
    let len = body[i + 2].to_int() & 0x7F
    let head = 3
    if id == 0x55B9 {
      if len == 1 && i + head < n {
        return body[i + head].to_int64().reinterpret_as_uint64()
      }
      return 0UL
    }
    i = i + head + len
  }
  0UL
}

///|
/// `matroska_track_audio[]`. */
fn matroska_track_audio_table(t : MkvTrack) -> Array[EbmlSyntax] {
  // through `t.audio.<f>`: same value-struct reasoning as video
  [
    {
      id: matroska_id_audiosamplingfreq,
      kind: Float(8000.0),
      sink: Some(sink_f64(f => t.audio.samplerate = f)),
    },
    {
      id: matroska_id_audiooutsamplingfreq,
      kind: Float(0.0),
      sink: Some(sink_f64(f => t.audio.out_samplerate = f)),
    },
    {
      id: matroska_id_audiobitdepth,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.audio.bitdepth = u)),
    },
    {
      id: matroska_id_audiochannels,
      kind: Uint(1),
      sink: Some(sink_u64(u => t.audio.channels = u)),
    },
  ]
}

///|
/// `matroska_track_encoding_compression[]`. */
fn matroska_track_encoding_compression_table(
  e : MkvTrackEncoding,
) -> Array[EbmlSyntax] {
  [
    {
      id: matroska_id_encodingcompalgo,
      kind: Uint(0),
      sink: Some(sink_u64(u => e.comp_algo = u)),
    },
    {
      id: matroska_id_encodingcompsettings,
      kind: Bin,
      sink: Some(sink_bin(b => e.comp_settings = Some(b))),
    },
  ]
}

///|
/// `matroska_track_encoding[]` (encryption skipped). */
fn matroska_track_encoding_table(e : MkvTrackEncoding) -> Array[EbmlSyntax] {
  [
    {
      id: matroska_id_encodingscope,
      kind: Uint(1),
      sink: Some(sink_u64(u => e.scope = u)),
    },
    {
      id: matroska_id_encodingtype,
      kind: Uint(0),
      sink: Some(sink_u64(u => e.encoding_type = u)),
    },
    {
      id: matroska_id_encodingcompression,
      kind: Nest(() => matroska_track_encoding_compression_table(e)),
      sink: None,
    },
  ]
}

///|
/// `matroska_track_encodings[]`: one ContentEncoding per entry. */
fn matroska_track_encodings_table(t : MkvTrack) -> Array[EbmlSyntax] {
  [
    {
      id: matroska_id_trackcontentencoding,
      kind: Nest(() => {
        let e : MkvTrackEncoding = {
          scope: 1,
          encoding_type: 0,
          comp_algo: 0,
          comp_settings: None,
        }
        t.encodings.push(e)
        matroska_track_encoding_table(t.encodings[t.encodings.length() - 1])
      }),
      sink: None,
    },
  ]
}

///|
/// `matroska_block_addition_mapping[]`. */
fn matroska_block_addition_table(t : MkvTrack) -> Array[EbmlSyntax] {
  [
    {
      id: matroska_id_trackblkaddmapping,
      kind: Nest(() => {
        let b : MkvBlockAddition = {
          value: 0,
          name: None,
          elem_type: 0,
          extradata: None,
        }
        t.block_additions.push(b)
        let idx = t.block_additions.length() - 1
        let ba = t.block_additions[idx]
        [
          {
            id: matroska_id_blkaddidvalue,
            kind: Uint(0),
            sink: Some(sink_u64(u => ba.value = u)),
          },
          {
            id: matroska_id_blkaddidname,
            kind: Str(None),
            sink: Some(sink_str(s => ba.name = Some(s))),
          },
          {
            id: matroska_id_blkaddidtype,
            kind: Uint(0),
            sink: Some(sink_u64(u => ba.elem_type = u)),
          },
          {
            id: matroska_id_blkaddidextradata,
            kind: Bin,
            sink: Some(sink_bin(x => ba.extradata = Some(x))),
          },
        ]
      }),
      sink: None,
    },
  ]
}

///|
/// The EBML_NONE rows of `matroska_track[]` (skipped in the C). */
fn track_skip_ids() -> Array[UInt32] {
  [
    0xB9, // TrackFlagEnabled
     0x9C, // TrackFlagLacing
     0x258688, // CodecName
     0xAA, // CodecDecodeAll
     0x3B4040, // CodecInfoURL
     0x26B240, // CodecDownloadURL
     0x2D80, // TrackMinCache
     0x2DE84F, // TrackMaxCache
     0x54B3, // VideoAspectRatio
     0x5031, // EncodingOrder
  ]
}

///|
/// `matroska_track[]` for one TrackEntry. */
fn matroska_track_table(t : MkvTrack) -> Array[EbmlSyntax] {
  let rows : Array[EbmlSyntax] = [
    {
      id: matroska_id_tracknumber,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.num = u)),
    },
    {
      id: matroska_id_trackname,
      kind: Str(None),
      sink: Some(sink_str(s => t.name = Some(s))),
    },
    {
      id: matroska_id_trackuid,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.uid = u)),
    },
    {
      id: matroska_id_tracktype,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.track_type = u)),
    },
    {
      id: matroska_id_codecid,
      kind: Str(None),
      sink: Some(sink_str(s => t.codec_id = Some(s))),
    },
    {
      id: matroska_id_codecprivate,
      kind: Bin,
      sink: Some(sink_bin(b => t.codec_priv = Some(b))),
    },
    {
      id: matroska_id_codecdelay,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.codec_delay = u)),
    },
    {
      id: matroska_id_tracklanguage,
      kind: Str(Some("eng")),
      sink: Some(sink_str(s => t.language = s)),
    },
    {
      id: matroska_id_trackdefaultduration,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.default_duration = u)),
    },
    {
      id: matroska_id_tracktimecodescale,
      kind: Float(1.0),
      sink: Some(sink_f64(f => t.time_scale = f)),
    },
    {
      id: matroska_id_trackflagcommentary,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_commentary = u)),
    },
    {
      id: matroska_id_trackflagdefault,
      kind: Uint(1),
      sink: Some(sink_u64(u => t.flag_default = u)),
    },
    {
      id: matroska_id_trackflagforced,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_forced = u)),
    },
    {
      id: matroska_id_trackflaghearingimpaired,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_hearingimpaired = u)),
    },
    {
      id: matroska_id_trackflagvisualimpaired,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_visualimpaired = u)),
    },
    {
      id: matroska_id_trackflagtextdescriptions,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_textdescriptions = u)),
    },
    {
      id: matroska_id_trackflagoriginal,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.flag_original = u)),
    },
    {
      id: matroska_id_trackvideo,
      kind: Nest(() => matroska_track_video_table(t)),
      sink: None,
    },
    {
      id: matroska_id_trackaudio,
      kind: Nest(() => matroska_track_audio_table(t)),
      sink: None,
    },
    // TrackOperation (3D) and colour/projection are later slices; skip.
    { id: matroska_id_trackoperation, kind: Skip, sink: None, },
    {
      id: matroska_id_trackcontentencodings,
      kind: Nest(() => matroska_track_encodings_table(t)),
      sink: None,
    },
    {
      id: matroska_id_trackmaxblkaddid,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.max_block_additional_id = u)),
    },
    {
      id: matroska_id_seekpreroll,
      kind: Uint(0),
      sink: Some(sink_u64(u => t.seek_preroll = u)),
    },
  ]
  rows.push({
    id: matroska_id_trackblkaddmapping,
    kind: Nest(() => matroska_block_addition_table(t)),
    sink: None,
  })
  let ids = track_skip_ids()
  for i = 0; i < ids.length(); i = i + 1 {
    rows.push({ id: ids[i], kind: Skip, sink: None, })
  }
  rows
}

///|
/// FourCC helpers mirroring `AV_RL32`/`av_fourcc2str` for VfW and QuickTime
/// sample descriptions.
fn matroska_fourcc_value(data : Bytes, pos : Int) -> UInt32 {
  data[pos].to_uint() |
  (data[pos + 1].to_uint() << 8) |
  (data[pos + 2].to_uint() << 16) |
  (data[pos + 3].to_uint() << 24)
}

///|
fn matroska_fourcc_string(tag : UInt32) -> String {
  let chars : Array[Char] = [
    (tag & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 8) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 16) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
    ((tag >> 24) & 0xFFU).reinterpret_as_int().unsafe_to_char(),
  ]
  String::from_array(chars)
}

///|
/// `ff_codec_bmp_tags` subset for `V_MS/VFW/FOURCC` tracks: FFmpeg resolves
/// the BITMAPINFOHEADER `biCompression` fourcc through the RIFF table, then
/// falls back to the QuickTime video tags.
fn matroska_vfw_codec(fourcc : UInt32) -> String {
  if fourcc == 1U || fourcc == 2U {
    return "msrle"
  }
  match fourcc {
    0x474E504DU => "png" // "MPNG"
    0x31474E50U => "png" // "PNG1"
    0x20676E70U => "png" // "png "
    0x47504A4DU => "mjpeg" // "MJPG"
    0x6765706AU => "mjpeg" // "jpeg"
    0x67706A6DU => "mjpeg" // "mjpg"
    0x656C726DU => "msrle" // "mrle"
    0x4356534DU => "msvideo1" // "MSVC"
    0x63637374U => "camtasia" // "tscc"
    0x53504238U => "8bps" // "8BPS"
    0x33363248U => "h263" // "H263"
    0x33363258U => "h263" // "X263"
    0x33363254U => "h263" // "T263"
    0x3336324CU => "h263" // "L263"
    0x4B315856U => "h263" // "VX1K"
    0x6F47795AU => "h263" // "ZyGo"
    0x3336324DU => "h263" // "M263"
    0x6D76736CU => "h263" // "lsvm"
    0x33363255U => "h263" // "U263"
    0x34534D56U => "h263" // "VSM4"
    0x31363248U => "h261" // "H261"
    0x31564D57U => "wmv1" // "WMV1"
    0x32564D57U => "wmv2" // "WMV2"
    0x45565847U => "wmv2" // "GXVE"
    0x3447504DU => "msmpeg4v1" // "MPG4"
    0x3134504DU => "msmpeg4v1" // "MP41"
    0x3234504DU => "msmpeg4v2" // "MP42"
    0x32564944U => "msmpeg4v2" // "DIV2"
    0x3334504DU => "msmpeg4v3" // "MP43"
    0x33564944U => "msmpeg4v3" // "DIV3"
    0x34564944U => "msmpeg4v3" // "DIV4"
    0x35564944U => "msmpeg4v3" // "DIV5"
    0x36564944U => "msmpeg4v3" // "DIV6"
    0x33585644U => "msmpeg4v3" // "DVX3"
    0x31345041U => "msmpeg4v3" // "AP41"
    0x314C4F43U => "msmpeg4v3" // "COL1"
    0x304C4F43U => "msmpeg4v3" // "COL0"
    0x44564933U => "msmpeg4v3" // "3IVD"
    4U => "mpeg4" // MKTAG(4, 0, 0, 0)
    0x10000001U => "mpeg1video" // MKTAG(1, 0, 0, 16)
    0x10000002U => "mpeg2video" // MKTAG(2, 0, 0, 16)
    0x10000004U => "mpeg4" // MKTAG(4, 0, 0, 16)
    _ =>
      match matroska_fourcc_string(fourcc) {
        "mrle" | "MRLE" => "msrle"
        "msvc" | "cram" | "CRAM" | "wham" | "WHAM" => "msvideo1"
        "TSCC" => "camtasia"
        "8bps" => "8bps"
        "cvid" | "CVID" => "cinepak"
        "rle " | "RLE " => "qtrle"
        "rpza" | "RPZA" | "azpr" => "rpza"
        "smc " | "SMC " | "SMC" | "smc" => "smc"
        "FLV1" | "flv1" | "S263" => "flv1"
        "h263" | "s263" => "h263"
        "h261" | "H261" => "h261"
        "jpeg" | "JPEG" | "mjpa" | "MJPG" | "mjpg" => "mjpeg"
        "dmb1" => "mjpeg"
        "H264" | "h264" | "X264" | "x264" | "avc1" | "DAVC" | "SMV2" |
        "VSSH" | "Q264" | "V264" | "GAVC" | "UMSV" | "tshd" | "INMC" =>
          "h264"
        "FMP4" | "DIVX" | "DX50" | "XVID" | "MP4S" | "M4S2" | "ZMP4" |
        "DIV1" | "BLZ0" | "mp4v" | "UMP4" | "WV1F" | "SEDG" | "RMP4" |
        "3IV2" | "WAWV" | "FFDS" | "FVFW" | "DCOD" | "MVXM" | "PM4V" |
        "SMP4" | "DXGM" | "VIDM" | "M4T3" | "GEOX" | "G264" | "HDX4" |
        "DM4V" | "DMK2" | "DYM4" | "DIGI" | "EPHV" | "EM4A" | "M4CC" |
        "SN40" | "VSPX" | "ULDX" | "GEOV" | "SIPP" | "SM4V" | "XVIX" |
        "DreX" | "QMP4" | "PLV1" | "GLV4" | "GMP4" | "MNM4" | "GTM4" =>
          "mpeg4"
        "mpg1" | "PIM1" | "BW10" | "XMPG" => "mpeg1video"
        "mpg2" | "MPEG" | "PIM2" | "VCR2" | "DVR " | "MMES" | "LMP2" |
        "slif" | "EM2V" | "mpgv" | "M701" | "M702" | "M703" | "M704" |
        "M705" => "mpeg2video"
        "VP31" | "VP30" => "vp3"
        "theo" => "theora"
        "VP90" => "vp9"
        "AV01" => "av1"
        "dvsd" | "dvhd" | "dvh1" | "dvsl" | "dv25" | "dv50" | "cdvc" |
        "CDVH" | "CDV5" | "dvc " | "dvcs" | "dvis" | "pdvc" | "SL25" |
        "SLDV" | "AVd1" | "AVdv" | "dvcp" | "dvpp" | "dv5p" | "dv5n" |
        "dvhq" | "dvhp" | "dvh2" | "dvh3" | "dvh4" | "dvh5" | "dvh6" =>
          "dvvideo"
        _ => ""
      }
  }
}

///|
/// Resolve a QuickTime video fourcc strictly: `mov_codec_name` returns the
/// fourcc unchanged for unknown tags, so the self-mapped canonical names are
/// listed explicitly and every other unknown tag maps to the empty string.
fn matroska_qt_fourcc_codec(fourcc : String) -> String {
  match fourcc {
    "h263" | "h261" | "rpza" | "8bps" | "wmv1" | "wmv2" | "rv10" | "rv20" |
    "rv30" | "rv40" => fourcc
    _ => {
      let codec = mov_codec_name(fourcc, "")
      if codec == fourcc {
        ""
      } else {
        codec
      }
    }
  }
}

///|
/// `A_MS/ACM`: parse the WAVEFORMATEX/WAVEFORMATEXTENSIBLE header with the
/// same `wav_parse_fmt` used by the WAV/AVI demuxers, store the resolved
/// codec and channel count, and keep only the extradata bytes FFmpeg would
/// expose (the `cbSize` payload, or `codec_priv[min(size, 18)..]`).
fn matroska_fixup_acm(track : MkvTrack) -> Unit {
  match track.codec_priv {
    Some(cp) =>
      if cp.length() >= 14 {
        match wav_parse_fmt(cp[:], 0, cp.length(), false) {
          Ok(wf) => {
            if wf.codec != "" {
              track.codec_id = Some(wf.codec)
              track.codec_resolved = true
            }
            if wf.channels > 0 {
              track.audio.channels = wf.channels.reinterpret_as_uint().to_uint64()
            }
            track.bits_per_coded_sample = if wf.codec == "adpcm_g726" &&
              wf.sample_rate > 0 {
              wf.bit_rate / wf.sample_rate
            } else {
              wf.bits_per_sample
            }
            track.block_align = wf.block_align
            track.bit_rate = wf.bit_rate
            if wf.extradata.length() > 0 {
              track.codec_priv = Some(wf.extradata)
            } else {
              let off = if cp.length() > 18 { 18 } else { cp.length() }
              if cp.length() > off {
                track.codec_priv = Some(cp[off:].to_owned())
              } else {
                track.codec_priv = None
              }
            }
          }
          Err(_) => ()
        }
      }
    None => ()
  }
}

///|
/// Resolve a QuickTime audio fourcc strictly: `mov_codec_name` returns the
/// fourcc unchanged for unknown tags, so an unchanged result maps to `""`.
fn matroska_qt_audio_codec(fourcc : String) -> String {
  let codec = mov_codec_name(fourcc, "")
  if codec == fourcc {
    ""
  } else {
    codec
  }
}

///|
/// `get_qt_codec` for `A_QUICKTIME` in `mka_parse_audio_codec`: normalize
/// noncompliant private data that starts with a known audio fourcc, resolve
/// the fourcc through the MOV audio tags, and apply the `raw `/`twos`
/// sample-size fallbacks and the 8-bit `twos`/`sowt` sign rule.
fn matroska_fixup_quicktime_audio(track : MkvTrack) -> Unit {
  match track.codec_priv {
    Some(cp) =>
      if cp.length() >= 32 {
        let mut data = cp
        let first = matroska_fourcc_string(matroska_fourcc_value(data, 0))
        if matroska_qt_audio_codec(first) != "" {
          let out : Array[Byte] = []
          let newsize = data.length() + 4
          out.push(((newsize >> 24) & 0xFF).to_byte())
          out.push(((newsize >> 16) & 0xFF).to_byte())
          out.push(((newsize >> 8) & 0xFF).to_byte())
          out.push((newsize & 0xFF).to_byte())
          for b in data {
            out.push(b)
          }
          data = Bytes::from_array(out)
          track.codec_priv = Some(data)
        }
        let fourcc_val = matroska_fourcc_value(data, 4)
        let sample_size = (data[26].to_int() << 8) | data[27].to_int()
        let mut fourcc = matroska_fourcc_string(fourcc_val)
        let mut codec = matroska_qt_audio_codec(fourcc)
        if fourcc_val == 0U {
          if sample_size == 8 {
            fourcc = "raw "
            codec = "pcm_u8"
          } else if sample_size == 16 {
            fourcc = "twos"
            codec = "pcm_s16be"
          }
        }
        if (fourcc == "twos" || fourcc == "sowt") && sample_size == 8 {
          codec = "pcm_s8"
        }
        if codec != "" {
          track.codec_id = Some(codec)
          track.codec_resolved = true
        }
      }
    None => ()
  }
}

///|
/// `get_qt_codec` + the QuickTime palette block of `mkv_parse_video_codec`:
/// normalize noncompliant CodecPrivate that starts with the fourcc by
/// prepending the 4-byte sample-description size, resolve the video fourcc
/// through the MOV tags, then read the depth and colour table (offsets 82..)
/// when the private data is at least 86 bytes long.
fn matroska_fixup_quicktime(track : MkvTrack) -> Unit {
  match track.codec_priv {
    Some(cp) =>
      if cp.length() >= 21 {
        let mut data = cp
        let first = matroska_fourcc_string(matroska_fourcc_value(data, 0))
        if matroska_qt_fourcc_codec(first) != "" {
          let out : Array[Byte] = []
          let newsize = data.length() + 4
          out.push(((newsize >> 24) & 0xFF).to_byte())
          out.push(((newsize >> 16) & 0xFF).to_byte())
          out.push(((newsize >> 8) & 0xFF).to_byte())
          out.push((newsize & 0xFF).to_byte())
          for b in data {
            out.push(b)
          }
          data = Bytes::from_array(out)
          track.codec_priv = Some(data)
        }
        if data.length() >= 8 {
          let fourcc = matroska_fourcc_string(matroska_fourcc_value(data, 4))
          let codec = matroska_qt_fourcc_codec(fourcc)
          if codec != "" {
            track.codec_id = Some(codec)
            track.codec_resolved = true
          }
          if data.length() >= 86 {
            let depth = (data[82].to_int() << 8) | data[83].to_int()
            let color_table_id = (data[84].to_int() << 8) | data[85].to_int()
            let r = AvioContext::init_read_context(data)
            let _ = r.avio_skip(86L)
            let (bits, palette) = mov_read_qtpalette(depth, color_table_id, codec, r)
            track.bits_per_coded_sample = bits
            track.palette = palette
          }
        }
      }
    None => ()
  }
}

///|
/// ALAC's Matroska CodecPrivate holds only the 24-byte ALACSpecificConfig;
/// the decoder expects the 36-byte QuickTime atom (matroskadec.c fabricates
/// the size/tag/version header). `V_MS/VFW/FOURCC` tracks are resolved
/// through the embedded BITMAPINFOHEADER fourcc, as matroskadec.c does.
fn matroska_fixup_codec_priv(mh : MatroskaHeader) -> Unit {
  for track in mh.tracks {
    if track.codec_id == Some("V_MS/VFW/FOURCC") {
      match track.codec_priv {
        Some(cp) =>
          if cp.length() >= 20 {
            let fourcc = cp[16].to_uint() |
              (cp[17].to_uint() << 8) |
              (cp[18].to_uint() << 16) |
              (cp[19].to_uint() << 24)
            let codec = matroska_vfw_codec(fourcc)
            if codec != "" {
              track.codec_id = Some(codec)
              track.codec_resolved = true
              if cp.length() >= 40 {
                track.bits_per_coded_sample = cp[14].to_int() |
                  (cp[15].to_int() << 8)
                // As in matroskadec.c, the 40-byte BITMAPINFOHEADER is
                // skipped for every VfW track (with an odd-size padding
                // correction driven by the header size word); the remaining
                // bytes become extradata.
                let size = cp[0].to_int() | (cp[1].to_int() << 8) |
                  (cp[2].to_int() << 16) | (cp[3].to_int() << 24)
                let mut total = cp.length()
                if (size & 1) != 0 && size == total - 1 {
                  total = total - 1
                }
                if total > 40 {
                  track.codec_priv = Some(cp[40:total].to_owned())
                } else {
                  track.codec_priv = None
                }
              }
            }
          }
        None => ()
      }
    }
    if track.codec_id == Some("V_QUICKTIME") {
     matroska_fixup_quicktime(track)
   }
   if track.codec_id == Some("A_QUICKTIME") {
     matroska_fixup_quicktime_audio(track)
   }
   if track.codec_id == Some("A_MS/ACM") {
     matroska_fixup_acm(track)
   }
   if track.codec_id == Some("A_ALAC") {
      match track.codec_priv {
        Some(cp) => {
          let out : Array[Byte] = [
            b' ', b' ', b' ', b'$', b'a', b'l', b'a', b'c', b' ', b' ', b' ', b' ',
          ]
          for b in cp {
            out.push(b)
          }
          track.codec_priv = Some(Bytes::from_array(out))
        }
        None => ()
      }
    }
  }
}

///|
/// `matroska_tracks[]`: one TrackEntry per TrackElement append. */
fn matroska_tracks_table(mh : MatroskaHeader) -> Array[EbmlSyntax] {
  [
    {
      id: matroska_id_trackentry,
      kind: Nest(() => {
        let t = new_mkv_track()
        mh.tracks.push(t)
        matroska_track_table(mh.tracks[mh.tracks.length() - 1])
      }),
      sink: None,
    },
  ]
}
