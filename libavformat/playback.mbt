///|
/// The unified playback API (proposal deliverable ①), audio-line first slice:
/// `MediaFile::open` probes a byte buffer with the §270 format-probe layer,
/// opens the matching demuxer and exposes every stream as a `StreamInfo`, and
/// `next_packet` walks the container's packets in stream order. On top of that
/// `AudioDecoder::open` dispatches the stream's codec to the ported decoder
/// and `decode` turns packets into `AudioFrame`s - the pipeline the JSON CLI's
/// `decode-audio` command and `libswresample` slice build on.
///
/// The adapters keep each demuxer's own semantics: MP4 samples are sliced from
/// the file buffer at their `stco` offsets and merged across tracks by DTS
/// (the C's `AVPacket.stream_index` ordering), Matroska/Ogg packets come out
/// of the demuxers' own queues, and WAV packets are the data-chunk slices the
/// packetiser already laid out.
///
/// Errors are a closed taxonomy (`MediaError`) instead of strings, so callers
/// can match on the failure class; the human-readable detail rides along.

///|
/// The failure classes of the playback pipeline.
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
#derive(Debug)
pub(all) suberror MediaError {
  /// The probe layer found no matching demuxer.
  FormatNotFound
  /// A demuxer matched but this build has no adapter for it yet.
  UnsupportedFormat(String)
  /// The container failed to open (truncated, malformed, ...).
  DemuxError(String)
  /// The stream's codec has no decoder wired into the facade yet.
  UnsupportedCodec(String)
  /// A packet failed to decode.
  DecodeError(String)
}

///|
pub extend MediaError with @moonbitlang/core/debug.Debug::{to_repr}

///|
/// Render the error the way a CLI would print it.
pub fn MediaError::message(self : MediaError) -> String {
  match self {
    FormatNotFound => "Format not found"
    UnsupportedFormat(f) => "Unsupported format: \{f}"
    DemuxError(e) => "Demux error: \{e}"
    UnsupportedCodec(c) => "Unsupported codec: \{c}"
    DecodeError(e) => "Decode error: \{e}"
  }
}

///|
/// Machine-readable stable error code (one per constructor, ASCII
/// UPPER_SNAKE). This is the unified error-code surface of the facade: the
/// wasm/browser layer reports `{code, message}` envelopes and callers match
/// on `code` without parsing `message()`.
pub fn MediaError::code(self : MediaError) -> String {
  match self {
    FormatNotFound => "FORMAT_NOT_FOUND"
    UnsupportedFormat(_) => "UNSUPPORTED_FORMAT"
    DemuxError(_) => "DEMUX_ERROR"
    UnsupportedCodec(_) => "UNSUPPORTED_CODEC"
    DecodeError(_) => "DECODE_ERROR"
  }
}

///|
/// One elementary stream's parameters, the subset the facade's consumers
/// need (the per-codec decoders read the rest from `extradata`).
#derive(Eq)
pub(all) struct StreamInfo {
  index : Int32
  media_type : MediaType
  /// FFmpeg codec name ("aac", "opus", "pcm_s16le", "h264", ...).
  codec_id : String
  /// Audio only (0 on other streams).
  sample_rate : Int32
  channels : Int32
  /// Video only (0 on other streams).
  width : Int32
  height : Int32
  extradata : Bytes?
  /// Video only (0 on other streams): FFmpeg's `bits_per_coded_sample`
  /// (QuickTime depth, VfW `biBitCount`, ...).
  bits_per_coded_sample : Int32
  /// Video only: packed 256-entry RGB palette (768 bytes) for indexed
  /// legacy codecs from a QuickTime colour table or VfW palette.
  palette : Bytes?
}

///|
pub extend StreamInfo with Eq::{not_equal, equal}

///|
/// One compressed packet as the container delivered it.
pub(all) struct MediaPacket {
  stream_index : Int32
  data : Bytes
  pts : Int64
  keyframe : Bool
}

///|
/// One decoded audio frame: `samples[channel][i]` in `[-1, 1)` float range.
pub struct AudioFrame {
  samples : Array[Array[Double]]
  nb_samples : Int32
  sample_rate : Int32
  /// The source packet's presentation timestamp (container units), when the
  /// container carries one.
  pts : Int64?
}

///|
/// The demuxer behind a `MediaFile`.
pub(all) enum Source {
  Mov(Mp4Movie, Bytes)
  RawH264(RawH264Track)
  RawMpegVideo(Array[MediaPacket])
  Mkv(MatroskaHeader)
  OggOpus(OggOpusDemux)
  OggVorbis(OggVorbisDemux)
  OggFlac(OggFlacDemux)
  OggSpeex(OggSpeexDemux)
  OggTheora(OggTheoraDemux)
  OggAv(OggAvDemux)
  StillImage(Bytes)
  Ico(IcoDemux)
  /// image2pipe: the images cut from the stream, in order
  ImageSeq(String, Array[Bytes])
  /// SRT and WebVTT files: the events in time order, milliseconds
  TextSubs(Array[TextCue])
  /// raw pictures of one pixel format, played at `frame_rate_num` /
  /// `frame_rate_den` frames per second
  RawVideo(RawPixFmt, Int32, Int32, Int32, Int32, Array[Bytes])
  /// GIF: the packets of the pictures, their times and the whole duration,
  /// in hundredths of a second
  GifPackets(Array[Bytes], Array[Int64], Int64)
  Wav(WavDemux, Bytes)
  AiffAudio(AiffDemux, Bytes)
  AuAudio(AuDemux, Bytes)
  CafAudio(CafDemux, Bytes)
  FlvAudio(FlvAudioDemux, Bytes)
  Flv(FlvFile)
  SmjpegAudio(RawAudioTrack, Bytes, Int64)
  RawDts(DtsTrack, Bytes)
  RawSpdif(SpdifTrack, Bytes)
  RawAdts(RawAudioTrack, Bytes, Int32)
  RawMpegAudio(RawAudioTrack, Bytes, Int32, Int32)
  NativeFlac(FlacDemux, Bytes)
  LoasAac(@libavcodec.LatmStream, Int32, Int32)
  RawTak(TakTrack, Bytes)
  RawTta(TtaTrack, Bytes)
  RawGsm(RawAudioTrack, Bytes)
  RawTelephony(RawAudioTrack, Bytes, Int32)
  WestwoodAud(RawAudioTrack, Bytes)
  RawSbc(RawAudioTrack, Bytes)
  DsdAudio(DsdTrack, Bytes)
  RawAdx(AdxTrack, Bytes)
  RetroAudio(RawAudioTrack, Bytes)
  ProPinball(PpBnk, Bytes)
  RawQoa(RawAudioTrack, Bytes)
  AsfAudio(AsfDemux)
  Avi(AviDemux, Array[MediaPacket])
  MpegPs(MpegPsDemux, Array[MediaPacket])
  Wv(WvDemux, Bytes)
  Nut(NutDemux, Bytes)
  RawMlp(MlpDemux, Bytes)
  RawShorten(ShortenDemux, Bytes)
  Xwma(XwmaDemux, Bytes)
  Oma(OmaDemux, Bytes)
  RawAea(AeaTrack, Bytes)
  Brstm(BrstmDemux)
  Fsb(FsbDemux)
  Msf(MsfDemux)
  Vag(VagDemux)
  Dtshd(DtshdDemux, Bytes)
  Swf(SwfDemux)
  Sds(SdsDemux)
  Gxf(GxfDemux)
  Mxf(MxfDemux, Bytes)
  Ivf(IvfDemux)
  Lxf(LxfDemux)
  Genh(GenhDemux)
  Aix(AixDemux)
  PsxContainer(PsxContainerDemux)
  Aax(AaxDemux)
  Scd(ScdDemux)
  Thp(ThpDemux)
  ThpAudio(ThpAudioDemux)
  SimpleAudio(SimpleAudioDemux)
  Aa(AaDemux)
  Nuv(NuvDemux)
  Mv(MvDemux)
  WsVqa(WsVqaDemux)
  Siff(SiffDemux)
  ConsoleAudio(ConsoleAudioDemux)
  VivoAudio(VivoDemux, Bytes)
  RawAc3(RawAudioTrack, Bytes)
  /// A raw AMR-NB / AMR-WB stream (`av_amr_open`), in one channel.
  Amr(RawAudioTrack, Bytes)
  ApeAudio(ApeDemux)
  MusepackAudio(Mpc7Demux)
  Musepack8Audio(Mpc8Demux)
  /// The RealMedia demuxer's packets in file (interleave) order.
  RealMediaAudio(RealMediaDemux)
  Ts(TsDemux, Map[Int32, TsAudioPes])
  Concat(ConcatDemux)
}

///|
/// An opened media file: the probed format, the stream table and the packet
/// cursor. The internals are private; read them through the methods.
pub struct MediaFile {
  format_name : String
  streams : Array[StreamInfo]
  source : Source
  /// Per-track read cursors for the MP4 k-way DTS merge; a plain FIFO
  /// position on the other sources.
  cursor : Array[Int32]
}

///|
/// The probed format's name (what ffprobe prints as `format_name`).
pub fn MediaFile::format_name(self : MediaFile) -> String {
  self.format_name
}

///|
/// The stream table, in container order.
pub fn MediaFile::streams(self : MediaFile) -> Array[StreamInfo] {
  self.streams
}

///|
/// MP4 stsd fourcc → FFmpeg codec name for the facade's video dispatch
/// (still-image tracks included). Unknown tags pass through unchanged so
/// `VideoDecoder::open` reports the original fourcc.
fn playback_mov_video_codec(fourcc : String) -> String {
  match fourcc {
    "avc1" | "avc2" | "avc3" | "avc4" => "h264"
    "hvc1" | "hev1" => "hevc"
    "vp09" => "vp9"
    "av01" => "av1"
    "mp4v" => "mpeg4"
    "jpeg" => "mjpeg"
    "png " => "png"
    "apco" | "apcs" | "apcn" | "apch" | "ap4h" | "ap4x" => "prores"
    "h263" | "s263" | "H263" | "S263" => "h263"
    "h261" | "H261" => "h261"
    "flv1" | "FLV1" => "flv1"
    "FFV1" | "ffv1" => "ffv1"
    "cvid" | "CVID" => "cinepak"
    "rle " | "RLE " => "qtrle"
    "rpza" | "RPZA" => "rpza"
    "smc " | "SMC " => "smc"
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
    other => other
  }
}

///|
/// Probe a byte buffer, open its demuxer and build the stream table.
/// Supply `filename` for headerless inputs such as `call.g722` or
/// `call.g726le`. Raw G.722 uses 8-bit codewords and raw G.726 uses
/// 4-bit codewords by default. Raw aptX and aptX HD default to 48 kHz.
pub fn MediaFile::open(
  data : Bytes,
  filename~ : String = "",
  g726_bits~ : Int32 = 4,
  g722_bits~ : Int32 = 8,
  aptx_rate~ : Int32 = 48000,
  tta_verify_crc~ : Bool = false,
  fetch~ : MediaFetch? = None,
) -> MediaFile raise MediaError {
  let pd = ProbeData::new(data, filename~)
  let (found, _) = av_probe_input_format(pd)
  let format = match found {
    Some(f) => f
    None => raise FormatNotFound
  }
  match format {
    Ico => {
      let demux = match av_ico_open(data) {
        Ok(demux) => demux
        Err(error) => raise DemuxError(error)
      }
      { format_name: format.name(), streams: demux.streams(), source: Ico(demux), cursor: [0] }
    }
    Concat => {
      let resource_fetch = match fetch {
        Some(v) => v
        None => raise DemuxError("concat requires a resource fetch callback")
      }
      let demux = match av_concat_open(data, filename~, fetch=resource_fetch) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: demux.streams(),
        source: Concat(demux),
        cursor: [0],
      }
    }
    Mov => {
      let movie = match av_mov_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      let streams : Array[StreamInfo] = []
      for i = 0; i < movie.tracks.length(); i = i + 1 {
        let t = movie.tracks[i]
        let (mt, rate, ch, w, h) = match t.media_type {
          Mp4MediaType::Audio =>
            (
              MediaType::Audio,
              t.sample_rate.reinterpret_as_int(),
              t.channels.reinterpret_as_int(),
              0,
              0,
            )
          Mp4MediaType::Video => (MediaType::Video, 0, 0, t.width, t.height)
          _ => (MediaType::Subtitle, 0, 0, 0, 0)
        }
        // Video tracks carry the raw stsd fourcc ("avc1", ...); the
        // facade's decoder dispatch speaks FFmpeg codec names.
        let raw = if t.codec_id != "" { t.codec_id } else { t.codec }
        let codec_id = match t.media_type {
          Mp4MediaType::Video => playback_mov_video_codec(raw)
          Mp4MediaType::Audio => mov_codec_name(t.codec, t.codec_id)
          _ => raw
        }
        streams.push({
          index: i,
          media_type: mt,
          codec_id,
          sample_rate: rate,
          channels: ch,
          width: w,
          height: h,
          extradata: t.extradata,
          bits_per_coded_sample: match mt {
            MediaType::Video =>
              if codec_id == "prores" {
                match raw {
                  "ap4h" | "ap4x" => 12
                  _ => 10
                }
              } else {
                t.bits_per_sample.reinterpret_as_int()
              }
            _ => 0
          },
          palette: t.palette,
        })
      }
      {
        format_name: format.name(),
        streams,
        source: Mov(movie, data),
        cursor: Array::make(movie.tracks.length(), 0),
      }
    }
    H264 => {
      let track = match av_h264_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [{
          index: 0,
          media_type: MediaType::Video,
          codec_id: "h264",
          sample_rate: 0,
          channels: 0,
          width: track.width,
          height: track.height,
          extradata: Some(track.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        }],
        source: RawH264(track),
        cursor: [0],
      }
    }
    Matroska => {
      let mh = match av_matroska_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      let streams : Array[StreamInfo] = []
      for i = 0; i < mh.tracks.length(); i = i + 1 {
        let t = mh.tracks[i]
        let params = mkv_track_codec_parameters(t)
        let mt = if t.track_type == 1 {
          MediaType::Video
        } else if t.track_type == 0x11 {
          MediaType::Subtitle
        } else {
          MediaType::Audio
        }
        let extradata = match t.codec_priv {
          Some(v) => Some(v)
          None =>
            if params.codec == "h264" {
              playback_mkv_h264_seed(mh, i)
            } else {
              None
            }
        }
        streams.push({
          index: i,
          media_type: mt,
          codec_id: params.codec,
          sample_rate: params.sample_rate,
          channels: params.channels,
          width: params.width,
          height: params.height,
          extradata,
          bits_per_coded_sample: t.bits_per_coded_sample,
          palette: t.palette,
        })
      }
      { format_name: format.name(), streams, source: Mkv(mh), cursor: [0], }
    }
    Ogg =>
      match playback_ogg_open_multiplexed(data, format.name()) {
        Some(file) => file
        None =>
          if playback_ogg_codec(data) is Some(Theora) {
            playback_ogg_open_theora(data, format.name())
          } else if playback_ogg_codec(data) is Some(codec) {
            playback_ogg_open(data, format.name(), codec)
          } else {
            let demux = match av_ogg_opus_open(data) {
              Ok(v) => v
              Err(e) => raise DemuxError(e)
            }
            let streams : Array[StreamInfo] = [
              {
                index: 0,
                media_type: Audio,
                codec_id: "opus",
                sample_rate: 48000,
                channels: demux.channels,
                width: 0,
                height: 0,
                extradata: Some(demux.extradata),
                bits_per_coded_sample: 0,
                palette: None,
              },
            ]
            {
              format_name: format.name(),
              streams,
              source: OggOpus(demux),
              cursor: [0],
            }
          }
      }
    Aiff => {
      let demux = match av_aiff_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: demux.format.codec,
            sample_rate: demux.format.sample_rate,
            channels: demux.format.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: AiffAudio(demux, data),
        cursor: [0],
      }
    }
    Au => {
      let demux = match av_au_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: demux.format.codec,
            sample_rate: demux.format.sample_rate,
            channels: demux.format.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: AuAudio(demux, data),
        cursor: [0],
      }
    }
    Caf => {
      let demux = match av_caf_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: demux.format.codec,
            sample_rate: demux.format.sample_rate,
            channels: demux.format.channels,
            width: 0,
            height: 0,
            extradata: if demux.extradata.is_empty() {
              None
            } else {
              Some(demux.extradata)
            },
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: CafAudio(demux, data),
        cursor: [0],
      }
    }
    Flv => {
      // A file with a supported video track keeps its packets in file order.
      if av_flv_open(data) is Ok(file) {
        let video = file.video.unwrap()
        let streams : Array[StreamInfo] = [
          {
            index: 0,
            media_type: MediaType::Video,
            codec_id: video.codec,
            sample_rate: 0,
            channels: 0,
            width: video.width,
            height: video.height,
            extradata: Some(video.extradata),
            bits_per_coded_sample: 0,
            palette: None,
          },
        ]
        if file.audio is Some(audio) {
          streams.push({
            index: 1,
            media_type: MediaType::Audio,
            codec_id: audio.codec,
            sample_rate: audio.sample_rate,
            channels: audio.channels,
            width: 0,
            height: 0,
            extradata: audio.extradata,
            bits_per_coded_sample: 0,
            palette: None,
          })
        }
        return { format_name: format.name(), streams, source: Flv(file), cursor: [0] }
      }
      let demux = match av_flv_audio_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: demux.codec,
            sample_rate: demux.sample_rate,
            channels: demux.channels,
            width: 0,
            height: 0,
            extradata: demux.extradata,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: FlvAudio(demux, data),
        cursor: [0],
      }
    }
    Dsf | Dff | Wsd => {
      let opened = match format {
        Dsf => av_dsf_open(data)
        Dff => av_dff_open(data)
        _ =>
          match av_wsd_open(data) {
            Ok(w) => Ok(w.track)
            Err(e) => Err(e)
          }
      }
      let track = match opened {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: track.codec,
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: DsdAudio(track, data),
        cursor: [0],
      }
    }
    Gsm
    | Sbc
    | Svx
    | Maud
    | Nsp
    | Avr
    | Voc
    | Qoa
    | G722
    | G7231
    | G726
    | G726Le
    | Wsaud
    | Dfpwm
    | Aptx
    | AptxHd
    | Roq
    | Rsd
    | Iss
    | Fwse
    | Sol
    | Sox
    | Epaf
    | Pvf
    | Mmf
    | Ircam
    | Daud
    | Ast
    | Rso
    | Wve
    | NistSphere
    | Derf
    | Wady
    | Gdv
    | Apc
    | Apm
    | Kvag
    | ArgoAsf
    | Alp => {
      let telephony_bits = if format is G722 { g722_bits } else { g726_bits }
      let opened = match format {
        Sbc => av_sbc_open(data)
        Svx => av_svx_open(data)
        Maud => maud_open(data)
        Nsp => nsp_open(data)
        Avr => avr_open(data)
        Voc => av_voc_open(data)
        Qoa => av_qoa_open(data)
        Wsaud => av_wsaud_open(data)
        Roq => roq_audio_open(data)
        Rsd => rsd_open(data)
        Iss => iss_open(data)
        Alp => alp_open(data)
        Apc => apc_open(data)
        Fwse => fwse_open(data)
        Sol => sol_open(data)
        Sox => sox_open(data)
        Epaf => av_epaf_open(data)
        Pvf => av_pvf_open(data)
        Mmf => mmf_open(data)
        Ircam => ircam_open(data)
        Daud => daud_open(data)
        Ast => ast_open(data)
        Rso => rso_open(data)
        Wve => wve_open(data)
        NistSphere => sphere_open(data)
        Derf | Wady => derf_wady_open(data, wady=format is Wady)
        Gdv => gdv_audio_open(data)
        Apm | Kvag => ima_game_open(data, apm=format is Apm)
        ArgoAsf => argo_asf_open(data)
        Dfpwm => dfpwm_open(data)
        Aptx | AptxHd => aptx_open(data, format, aptx_rate)
        G722 | G726 | G726Le => telephony_open(data, format, telephony_bits)
        G7231 => g7231_open(data)
        _ => av_gsm_open(data)
      }
      let track = match opened {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: track.codec,
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: match format {
              Apc => Some(data[20:28].to_owned())
              Apm => Some(data[40:68].to_owned())
              Wady => Some(data[5:6].to_owned())
              Rsd => rsd_dsp_extradata(data, track.codec, track.channels)
              Sol if track.codec == "sol_dpcm" =>
                Some(Bytes::make(1, sol_dpcm_mode(data).to_byte()))
              _ => None
            },
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: match format {
          Sbc => RawSbc(track, data)
          Gsm => RawGsm(track, data)
          Qoa => RawQoa(track, data)
          Wsaud => WestwoodAud(track, data)
          G722 | G726 | G726Le => RawTelephony(track, data, telephony_bits)
          _ => RetroAudio(track, data)
        },
        cursor: [0],
      }
    }
    Vivo => {
      let demux = match av_vivo_open(data) {
        Ok(d) => d
        Err(error) => raise DemuxError(error)
      }
      {
        format_name: "vivo",
        streams: [
          {
            index: 1,
            media_type: Audio,
            codec_id: demux.track.codec,
            sample_rate: demux.sample_rate,
            channels: 1,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: VivoAudio(demux, data),
        cursor: [0],
      }
    }
    PpBnk => {
      let bank = match pp_bnk_open(data) {
        Ok(bank) => bank
        Err(error) => raise DemuxError(error)
      }
      let count = if bank.stereo { 1 } else { bank.tracks.length() }
      {
        format_name: "pp_bnk",
        streams: Array::makei(count, index => {
          index,
          media_type: Audio,
          codec_id: "adpcm_ima_cunning",
          sample_rate: bank.sample_rate,
          channels: if bank.stereo {
            2
          } else {
            1
          },
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        }),
        source: ProPinball(bank, data),
        cursor: Array::make(count + 1, 0),
      }
    }
    Film => {
      let track = match film_audio_open(data) {
        Ok(audio) => audio
        Err(error) => raise DemuxError(error)
      }
      let (source, extradata) = if track.codec == "adpcm_adx" {
        let audio = film_adx_payload(data, track)
        let adx = match av_adx_open(audio) {
          Ok(adx) => adx
          Err(error) => raise DemuxError(error)
        }
        guard adx.channels == track.channels &&
          adx.sample_rate == track.sample_rate &&
          !adx.frames.is_empty() else {
          raise DemuxError("film: inconsistent ADX stream parameters")
        }
        (RawAdx(adx, audio), Some(adx.extradata))
      } else {
        (RetroAudio(track, data), None)
      }
      {
        format_name: "film_cpk",
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: track.codec,
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source,
        cursor: [0],
      }
    }
    Smjpeg => {
      let (track, duration_ms) = match smjpeg_audio_open(data) {
        Ok(audio) => audio
        Err(error) => raise DemuxError(error)
      }
      {
        format_name: "smjpeg",
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: track.codec,
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: SmjpegAudio(track, data, duration_ms),
        cursor: [0],
      }
    }
    Adx => {
      let track = match av_adx_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "adpcm_adx",
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: Some(track.extradata),
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: RawAdx(track, data),
        cursor: [0],
      }
    }
    Tak => {
      let track = match av_tak_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "tak",
            sample_rate: track.info.sample_rate,
            channels: track.info.channels,
            width: 0,
            height: 0,
            extradata: Some(track.extradata),
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: RawTak(track, data),
        cursor: [0],
      }
    }
    Tta => {
      let track = match av_tta_open(data, verify_crc=tta_verify_crc) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "tta",
            sample_rate: track.header.sample_rate,
            channels: track.header.channels,
            width: 0,
            height: 0,
            extradata: Some(track.extradata),
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: RawTta(track, data),
        cursor: [0],
      }
    }
    Dts => {
      let track = match av_dts_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "dts",
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: RawDts(track, data),
        cursor: [0],
      }
    }
    Spdif => {
      let track = match av_spdif_open(data) {
        Ok(track) => track
        Err(e) => raise DemuxError(e)
      }
      let info : StreamInfo = {
        index: 0,
        media_type: Audio,
        codec_id: track.codec,
        sample_rate: track.sample_rate,
        channels: track.channels,
        width: 0,
        height: 0,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      }
      let info = if track.codec == "aac" {
        guard track.frames.iter().all(frame => frame.duration == 1024) else {
          raise UnsupportedCodec(
            "spdif: ADTS playback requires one raw data block per frame",
          )
        }
        playback_adts_stream_info(
          info,
          track.packet_data(data, track.frames[0]),
        )
      } else {
        info
      }
      {
        format_name: format.name(),
        streams: [info],
        source: RawSpdif(track, data),
        cursor: [0],
      }
    }
    Aac => playback_open_adts(data)
    Flac => {
      let track = match av_flac_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "flac",
            sample_rate: track.sample_rate,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: Some(track.streaminfo),
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: NativeFlac(track, data),
        cursor: [0],
      }
    }
    Mp3 => playback_open_mpeg_audio(data, format.name())
    Loas => playback_open_loas(data, format.name())
    Wav | W64 => {
      let opened = if format is W64 {
        av_w64_open(data)
      } else {
        av_wav_open(data)
      }
      let demux = match opened {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      if format is Wav && demux.format.codec == "aac_latm" {
        let start = demux.data_offset.to_int()
        let end = start + demux.data_size.to_int()
        return playback_open_loas(data[start:end].to_owned(), format.name())
      }
      let info : StreamInfo = {
        index: 0,
        media_type: Audio,
        codec_id: demux.format.codec,
        sample_rate: demux.format.sample_rate,
        channels: demux.format.channels,
        width: 0,
        height: 0,
        extradata: if demux.format.extradata.length() > 0 {
          Some(demux.format.extradata)
        } else {
          None
        },
        bits_per_coded_sample: 0,
        palette: None,
      }
      let info = if demux.spdif_big_endian is Some(_) && info.codec_id == "aac" {
        guard demux.packets.iter().all(packet => packet.duration == 1024) else {
          raise UnsupportedCodec(
            "spdif: ADTS playback requires one raw data block per frame",
          )
        }
        playback_adts_stream_info(
          info,
          demux.packet_data(data, demux.packets[0]),
        )
      } else if info.codec_id == "aac" &&
        demux.packets.get(0) is Some(first) &&
        first.duration == 1024 {
        // ADTS samples in fmt/fact describe the core; probe the first frame
        // for SBR/PS without making the packet reader require a decoder.
        playback_adts_stream_info(
          info,
          demux.packet_data(data, first),
          asc?=info.extradata,
        ) catch {
          _ => info
        }
      } else {
        info
      }
      {
        format_name: format.name(),
        streams: [info],
        source: Wav(demux, data),
        cursor: [0],
      }
    }
    Asf => {
      let demux = match av_asf_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.tracks.mapi((index, track) => StreamInfo::{
        index,
        media_type: if track.is_audio { Audio } else { Video },
        codec_id: track.codec,
        sample_rate: track.sample_rate,
        channels: track.channels,
        width: track.width,
        height: track.height,
        extradata: if track.extradata.is_empty() {
          None
        } else {
          Some(track.extradata)
        },
        bits_per_coded_sample: 0,
        palette: None,
      })
      {
        format_name: format.name(),
        streams,
        source: AsfAudio(demux),
        cursor: [0],
      }
    }
    Ac3 | Eac3 => {
      let track = match av_ac3_open(data) {
        Ok(track) => track
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: track.codec,
          sample_rate: track.sample_rate,
          channels: track.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: track.codec,
        streams,
        source: RawAc3(track, data),
        cursor: [0],
      }
    }
    Ape => {
      let demux = match av_ape_open(data) {
        Ok(demux) => demux
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "ape",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "ape", streams, source: ApeAudio(demux), cursor: [0], }
    }
    Amr => {
      let track = match av_amr_open(data) {
        Ok(track) => track
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: track.codec,
          sample_rate: track.sample_rate,
          channels: track.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: format.name(),
        streams,
        source: Amr(track, data),
        cursor: [0],
      }
    }
    Mpc7 => {
      let demux = match av_mpc7_open(data) {
        Ok(demux) => demux
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "musepack7",
          sample_rate: demux.sample_rate,
          channels: 2,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: "mpc",
        streams,
        source: MusepackAudio(demux),
        cursor: [0],
      }
    }
    Mpc8 => {
      let demux = match av_mpc8_open(data) {
        Ok(demux) => demux
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "musepack8",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: "mpc8",
        streams,
        source: Musepack8Audio(demux),
        cursor: [0],
      }
    }
    RealMedia => {
      let demux = match av_realmedia_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.tracks.mapi((index, track) => StreamInfo::{
        index,
        media_type: track.media_type,
        // Already the FFmpeg codec name (cook, sipr, ra_144, ra_288, ac3,
        // aac, rv40, ...).
        codec_id: track.codec,
        sample_rate: track.sample_rate,
        channels: track.channels,
        width: track.width,
        height: track.height,
        extradata: if track.extradata.length() > 0 {
          Some(track.extradata)
        } else {
          None
        },
        bits_per_coded_sample: 0,
        palette: None,
      })
      {
        format_name: format.name(),
        streams,
        source: RealMediaAudio(demux),
        cursor: [0],
      }
    }
    Jpegls => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_mjpeg_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "jpegls",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Png => playback_open_png(data, format.name())
    Pnm => {
      // the size comes from decoding the picture, the codec is its type
      let image = match @libavcodec.av_pnm_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let codec = match data[1] {
        b'1' | b'4' => "pbm"
        b'2' | b'5' => "pgm"
        b'3' | b'6' => "ppm"
        _ => "pam"
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: codec,
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Tiff => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_tiff_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "tiff",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Targa => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_targa_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "targa",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Qoi => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_qoi_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "qoi",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Hdr => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_hdr_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "hdr",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Sgi => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_sgi_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "sgi",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Sunrast => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_sunrast_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "sunrast",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Dds => {
      let image = match @libavcodec.av_dds_decode(data) {
        Ok(image) => image
        Err(error) => raise DemuxError(error)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "dds",
          sample_rate: 0,
          channels: 0,
          width: image.width(),
          height: image.height(),
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Pcx => {
      let image = match @libavcodec.av_pcx_decode(data) {
        Ok(image) => image
        Err(error) => raise DemuxError(error)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "pcx",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Dpx => {
      let image = match @libavcodec.av_dpx_decode(data) {
        Ok(image) => image
        Err(error) => raise DemuxError(error)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "dpx",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Jpeg2000 => {
      let image = match @libavcodec.av_jpeg2000_decode(data) {
        Ok(image) => image
        Err(error) => raise DemuxError(error)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "jpeg2000",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Bmp => {
      // the size comes from decoding the picture
      let image = match @libavcodec.av_bmp_decode(data) {
        Ok(i) => i
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "bmp",
          sample_rate: 0,
          channels: 0,
          width: image.width,
          height: image.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: StillImage(data), cursor: [0] }
    }
    Avi => avi_playback_open(data, format.name())
    MpegPs => mpegps_playback_open(data, format.name())
    MpegVideo => mpegvideo_playback_open(data)
    Wv => {
      let demux = match av_wv_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "wavpack",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: format.name(),
        streams,
        source: Wv(demux, data),
        cursor: [0],
      }
    }
    Nut => {
      let demux = match av_nut_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams : Array[StreamInfo] = []
      for st in demux.streams {
        let mtype : MediaType = match st.stream_class {
          Audio => Audio
          Video => Video
          Subtitle => Subtitle
          Data => Subtitle
        }
        streams.push({
          index: st.index,
          media_type: mtype,
          codec_id: st.codec,
          sample_rate: st.sample_rate,
          channels: st.channels,
          width: st.width,
          height: st.height,
          extradata: if st.extradata.is_empty() {
            None
          } else {
            Some(st.extradata)
          },
          bits_per_coded_sample: 0,
          palette: None,
        })
      }
      {
        format_name: format.name(),
        streams,
        source: Nut(demux, data),
        cursor: [0],
      }
    }
    Mlp | TrueHd => {
      let is_thd = format is TrueHd
      let demux = match
        (if is_thd { av_truehd_open(data) } else { av_mlp_open(data) }) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let codec = if is_thd { "truehd" } else { "mlp" }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: codec, streams, source: RawMlp(demux, data), cursor: [0], }
    }
    Shorten => {
      let demux = match av_shorten_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "shorten",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: "shn",
        streams,
        source: RawShorten(demux, data),
        cursor: [0],
      }
    }
    Xwma => {
      let demux = match av_xwma_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: if demux.extradata.is_empty() {
            None
          } else {
            Some(demux.extradata)
          },
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "xwma", streams, source: Xwma(demux, data), cursor: [0], }
    }
    Oma => {
      let demux = match av_oma_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let mut sr = demux.sample_rate
      let mut ch = demux.channels
      let mut extradata : Bytes? = if demux.extradata.is_empty() {
        None
      } else {
        Some(demux.extradata)
      }
      if demux.codec == "aac" && !demux.packets.is_empty() {
        let p0 = demux.packets[0]
        let raw0 = match demux.packet_data(data, p0) {
          Ok(b) => b
          Err(e) => raise DemuxError(e)
        }
        let (asc, mult, aac_ch) = playback_adts_packet_config(
          raw0,
          p0.duration.to_int(),
        )
        sr = demux.sample_rate * mult
        ch = aac_ch
        extradata = Some(asc)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: sr,
          channels: ch,
          width: 0,
          height: 0,
          extradata,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "oma", streams, source: Oma(demux, data), cursor: [0], }
    }
    Aea => {
      let track = match av_aea_open(data) {
        Ok(v) => v
        Err(e) => raise DemuxError(e)
      }
      {
        format_name: format.name(),
        streams: [
          {
            index: 0,
            media_type: Audio,
            codec_id: "atrac1",
            sample_rate: 44100,
            channels: track.channels,
            width: 0,
            height: 0,
            extradata: None,
            bits_per_coded_sample: 0,
            palette: None,
          },
        ],
        source: RawAea(track, data),
        cursor: [0],
      }
    }
    Brstm | Bfstm => {
      let demux = match
        (if format is Bfstm {
          av_bfstm_open(data)
        } else {
          av_brstm_open(data)
        }) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: demux.format_name,
        streams,
        source: Brstm(demux),
        cursor: [0],
      }
    }
    Fsb => {
      let demux = match av_fsb_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: if demux.extradata.is_empty() {
            None
          } else {
            Some(demux.extradata)
          },
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "fsb", streams, source: Fsb(demux), cursor: [0], }
    }
    Msf => {
      let demux = match av_msf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: if demux.extradata.is_empty() {
            None
          } else {
            Some(demux.extradata)
          },
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "msf", streams, source: Msf(demux), cursor: [0], }
    }
    Vag => {
      let demux = match av_vag_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "vag", streams, source: Vag(demux), cursor: [0], }
    }
    Dtshd => {
      let demux = match av_dtshd_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "dts",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: "dtshd",
        streams,
        source: Dtshd(demux, data),
        cursor: [0],
      }
    }
    Swf => {
      let demux = match av_swf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "swf", streams, source: Swf(demux), cursor: [0], }
    }
    Sds => {
      let demux = match av_sds_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "pcm_u32le",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "sds", streams, source: Sds(demux), cursor: [0], }
    }
    Y4m => {
      let demux = match av_y4m_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      playback_open_raw_video(
        demux.frames,
        demux.width,
        demux.height,
        demux.pix_fmt,
        demux.frame_rate_num,
        demux.frame_rate_den,
        "yuv4mpegpipe",
      )
    }
    Gif => {
      let demux = match av_gif_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: "gif",
          sample_rate: 0,
          channels: 0,
          width: demux.width,
          height: demux.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: "gif",
        streams,
        source: GifPackets(demux.packets, demux.pts, demux.duration),
        cursor: [0],
      }
    }
    Srt | WebVtt => {
      // the format decides the parser; both give the same event list
      let parsed = match format {
        Srt => av_srt_parse(data)
        WebVtt => av_webvtt_parse(data)
        _ => abort("unreachable")
      }
      let cues = match parsed {
        Ok(c) => c
        Err(e) => raise DemuxError(e)
      }
      let codec = match format {
        Srt => "subrip"
        WebVtt => "webvtt"
        _ => abort("unreachable")
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Subtitle,
          codec_id: codec,
          sample_rate: 0,
          channels: 0,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: format.name(), streams, source: TextSubs(cues), cursor: [0] }
    }
    Ivf => {
      let demux = match av_ivf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: demux.codec,
          sample_rate: 0,
          channels: 0,
          width: demux.width,
          height: demux.height,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "ivf", streams, source: Ivf(demux), cursor: [0] }
    }
    Mxf => {
      let demux = match av_mxf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      // The Program has no codec-private configuration: the first Annex B
      // picture carries the parameter sets, as in MPEG-TS.
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: match mxf_first_packet(demux, data, st.index) {
          Some(payload) if st.codec == "h264" || st.codec == "hevc" => Some(payload)
          _ => None
        },
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "mxf", streams, source: Mxf(demux, data), cursor: [0] }
    }
    Gxf => {
      let demux = match av_gxf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "gxf", streams, source: Gxf(demux), cursor: [0], }
    }
    Lxf => {
      let demux = match av_lxf_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Video,
          codec_id: demux.video_codec,
          sample_rate: 0,
          channels: 0,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
        StreamInfo::{
          index: 1,
          media_type: Audio,
          codec_id: demux.audio_codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "lxf", streams, source: Lxf(demux), cursor: [0], }
    }
    Genh => {
      let demux = match av_genh_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: if demux.extradata.is_empty() {
            None
          } else {
            Some(demux.extradata)
          },
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "genh", streams, source: Genh(demux), cursor: [0], }
    }
    Aix => {
      let demux = match av_aix_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: Audio,
        codec_id: "adpcm_adx",
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: 0,
        height: 0,
        extradata: Some(st.extradata),
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "aix", streams, source: Aix(demux), cursor: [0], }
    }
    Ads | Vpk | Svag | Xvag => {
      let res = match format {
        Ads => av_ads_open(data)
        Vpk => av_vpk_open(data)
        Svag => av_svag_open(data)
        _ => av_xvag_open(data)
      }
      let demux = match res {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: demux.format_name,
        streams,
        source: PsxContainer(demux),
        cursor: [0],
      }
    }
    Aax => {
      let demux = match av_aax_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: "adpcm_adx",
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "aax", streams, source: Aax(demux), cursor: [0], }
    }
    Scd => {
      let demux = match av_scd_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.tracks.map(t => StreamInfo::{
        index: t.index,
        media_type: Audio,
        codec_id: t.codec,
        sample_rate: t.sample_rate,
        channels: t.channels,
        width: 0,
        height: 0,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "scd", streams, source: Scd(demux), cursor: [0], }
    }
    Thp => {
      let demux = match av_thp_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "thp", streams, source: Thp(demux), cursor: [0], }
    }
    Mca | RedSpark => {
      let res = match format {
        Mca => av_mca_open(data)
        _ => av_redspark_open(data)
      }
      let demux = match res {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: Some(demux.extradata),
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: demux.format_name,
        streams,
        source: ThpAudio(demux),
        cursor: [0],
      }
    }
    Svs | Boa | Sdx => {
      let res = match format {
        Svs => av_svs_open(data)
        Boa => av_boa_open(data)
        _ => av_sdx_open(data)
      }
      let demux = match res {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: demux.format_name,
        streams,
        source: SimpleAudio(demux),
        cursor: [0],
      }
    }
    Aa => {
      let demux = match av_aa_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      { format_name: "aa", streams, source: Aa(demux), cursor: [0], }
    }
    Nuv => {
      let demux = match av_nuv_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "nuv", streams, source: Nuv(demux), cursor: [0], }
    }
    Mv => {
      let demux = match av_mv_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "mv", streams, source: Mv(demux), cursor: [0], }
    }
    Wsvqa => {
      let demux = match av_wsvqa_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: if st.extradata.is_empty() {
          None
        } else {
          Some(st.extradata)
        },
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "wsvqa", streams, source: WsVqa(demux), cursor: [0], }
    }
    Siff => {
      let demux = match av_siff_open(data) {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = demux.streams.map(st => StreamInfo::{
        index: st.index,
        media_type: st.media_type,
        codec_id: st.codec,
        sample_rate: st.sample_rate,
        channels: st.channels,
        width: st.width,
        height: st.height,
        extradata: None,
        bits_per_coded_sample: 0,
        palette: None,
      })
      { format_name: "siff", streams, source: Siff(demux), cursor: [0], }
    }
    Dcstr | Musx | ArgoCvg => {
      let res = match format {
        Dcstr => av_dcstr_open(data)
        Musx => av_musx_open(data)
        _ => av_argo_cvg_open(data)
      }
      let demux = match res {
        Ok(d) => d
        Err(e) => raise DemuxError(e)
      }
      let streams = [
        StreamInfo::{
          index: 0,
          media_type: Audio,
          codec_id: demux.codec,
          sample_rate: demux.sample_rate,
          channels: demux.channels,
          width: 0,
          height: 0,
          extradata: None,
          bits_per_coded_sample: 0,
          palette: None,
        },
      ]
      {
        format_name: demux.format_name,
        streams,
        source: ConsoleAudio(demux),
        cursor: [0],
      }
    }
    MpegTs => playback_ts_build(data)
    other => raise UnsupportedFormat(other.name())
  }
}

///|
/// Earliest packet presentation time in seconds. MPEG-TS commonly starts at
/// 1.4 s because of PCR/PTS offset; CLI relative seeks add this to their target.
pub fn MediaFile::start_time_seconds(self : MediaFile) -> Double? {
  let mut earliest : Double? = None
  let consider = fn(pts : Int64, rate : Double) -> Unit {
    let seconds = pts.to_double() / rate
    earliest = Some(match earliest {
      Some(value) => if seconds < value { seconds } else { value }
      None => seconds
    })
  }
  match self.source {
    Mkv(mh) =>
      for packet in mh.packets {
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 1000000.0
        }
        consider(packet.pts, rate)
      }
    Ts(demux, _) =>
      for packet in demux.packets {
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 90000.0
        }
        consider(if packet.pts != ts_nopts { packet.pts } else { packet.dts }, rate)
      }
    Concat(demux) =>
      if demux.packets.length() > 0 {
        let packet = demux.packets[0]
        consider(packet.pts, demux.rates[packet.stream_index.to_int()])
      }
    OggTheora(demux) =>
      if demux.fps_num > 0 && demux.fps_den > 0 {
        let rate = demux.fps_num.to_double() / demux.fps_den.to_double()
        for packet in demux.packets {
          if packet.pts >= 0L {
            consider(packet.pts, rate)
          }
        }
      }
    OggAv(demux) =>
      for packet in demux.packets {
        if packet.pts >= 0L {
          let rate = match self.stream_timebase(packet.stream_index) {
            Some((rate, _)) => rate
            None => 1000000.0
          }
          consider(packet.pts, rate)
        }
      }
    _ => ()
  }
  earliest
}

///|
/// Seek the in-memory packet cursor to a random-access point at or before a
/// presentation time in seconds. Concat uses its materialized packet table;
/// MKV and MPEG-TS use their parsed keyframe flags. Other sources return false.
pub fn MediaFile::seek(
  self : MediaFile,
  seconds : Double,
) -> Bool raise MediaError {
  if seconds.is_nan() || seconds < 0.0 {
    return false
  }
  match self.source {
    Concat(demux) => demux.seek(seconds)
    Mkv(mh) => {
      let mut selected = -1
      let mut first_keyframe = -1
      for i, packet in mh.packets {
        if !packet.is_keyframe {
          continue
        }
        if first_keyframe < 0 {
          first_keyframe = i
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((r, _)) => r
          None => 1000000.0
        }
        if packet.pts.to_double() / rate <= seconds {
          selected = i
        }
      }
      if selected < 0 {
        selected = first_keyframe
      }
      if selected < 0 {
        return false
      }
      self.cursor[0] = selected
      true
    }
    Ts(demux, _) => {
      let mut selected = -1
      let mut first_keyframe = -1
      for i, packet in demux.packets {
        if self.streams[packet.stream_index].media_type != MediaType::Video {
          continue
        }
        let candidate = ts_video_packet(self, demux, i)
        let video = match candidate {
          Some(p) => p
          None => continue
        }
        if !video.keyframe {
          continue
        }
        if first_keyframe < 0 {
          first_keyframe = i
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((r, _)) => r
          None => 90000.0
        }
        if video.pts != ts_nopts && video.pts.to_double() / rate <= seconds {
          selected = i
        }
      }
      if selected < 0 {
        selected = first_keyframe
      }
      if selected < 0 {
        return false
      }
      while self.cursor.length() < 3 {
        self.cursor.push(0)
      }
      self.cursor[0] = selected
      self.cursor[1] = 0
      self.cursor[2] = -1
      true
    }
    OggTheora(demux) => {
      let rate = match self.stream_timebase(0) {
        Some((rate, _)) => rate
        None => return false
      }
      let mut selected = -1
      let mut first_keyframe = -1
      for i, packet in demux.packets {
        if !packet.keyframe || packet.pts < 0L {
          continue
        }
        if first_keyframe < 0 {
          first_keyframe = i
        }
        if packet.pts.to_double() / rate <= seconds {
          selected = i
        }
      }
      if selected < 0 {
        selected = first_keyframe
      }
      if selected < 0 {
        return false
      }
      self.cursor[0] = selected
      true
    }
    OggAv(demux) => {
      let mut selected = -1
      let mut first_keyframe = -1
      for i, packet in demux.packets {
        if self.streams[packet.stream_index].media_type != MediaType::Video ||
          !packet.keyframe || packet.pts < 0L {
          continue
        }
        if first_keyframe < 0 {
          first_keyframe = i
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 0.0
        }
        if rate > 0.0 && packet.pts.to_double() / rate <= seconds {
          selected = i
        }
      }
      if selected < 0 {
        selected = first_keyframe
      }
      if selected < 0 {
        return false
      }
      self.cursor[0] = selected
      true
    }
    _ => false
  }
}

///|
/// Seek an audio stream to the last audio packet at or before an absolute
/// presentation time in seconds. Audio packets are independently decodable, so
/// no video keyframe constraint applies.
pub fn MediaFile::seek_audio(self : MediaFile, seconds : Double) -> Bool {
  if seconds.is_nan() { return false }
  match self.source {
    Mkv(mh) => {
      let mut selected = -1
      for i, packet in mh.packets {
        if self.streams[packet.stream_index].media_type != MediaType::Audio {
          continue
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 1000000.0
        }
        if packet.pts.to_double() / rate <= seconds { selected = i }
      }
      if selected < 0 { return false }
      self.cursor[0] = selected
      true
    }
    Ts(demux, _) => {
      let mut selected = -1
      for i, packet in demux.packets {
        if self.streams[packet.stream_index].media_type != MediaType::Audio {
          continue
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 90000.0
        }
        let pts = if packet.pts != ts_nopts { packet.pts } else { packet.dts }
        if pts.to_double() / rate <= seconds { selected = i }
      }
      if selected < 0 { return false }
      while self.cursor.length() < 3 { self.cursor.push(0) }
      self.cursor[0] = selected
      self.cursor[1] = 0
      self.cursor[2] = -1
      true
    }
    Concat(demux) => {
      let mut selected = -1
      for i, packet in demux.packets {
        if self.streams[packet.stream_index.to_int()].media_type != MediaType::Audio {
          continue
        }
        let rate = demux.rates[packet.stream_index.to_int()]
        if packet.pts.to_double() / rate <= seconds { selected = i }
      }
      if selected < 0 { return false }
      demux.cursor = selected
      true
    }
    OggOpus(demux) => {
      let mut selected = -1
      for i, packet in demux.packets {
        if packet.pts.to_double() / 48000.0 <= seconds { selected = i }
      }
      if selected < 0 { return false }
      self.cursor[0] = selected
      true
    }
    OggVorbis(demux) => {
      guard demux.sample_rate > 0 else { return false }
      let mut selected = -1
      for i, packet in demux.packets {
        if packet.pts.to_double() / demux.sample_rate.to_double() <= seconds {
          selected = i
        }
      }
      if selected < 0 { return false }
      self.cursor[0] = selected
      true
    }
    OggFlac(demux) => {
      guard demux.sample_rate > 0 else { return false }
      let mut selected = -1
      for i, frame in demux.frames {
        if frame.pts.to_double() / demux.sample_rate.to_double() <= seconds {
          selected = i
        }
      }
      if selected < 0 { return false }
      self.cursor[0] = selected
      true
    }
    OggSpeex(demux) => {
      guard demux.rate > 0 else { return false }
      let mut selected = -1
      for i, packet in demux.packets {
        if packet.pts.to_double() / demux.rate.to_double() <= seconds {
          selected = i
        }
      }
      if selected < 0 { return false }
      self.cursor[0] = selected
      true
    }
    OggAv(demux) => {
      let mut selected = -1
      for i, packet in demux.packets {
        if self.streams[packet.stream_index].media_type != MediaType::Audio {
          continue
        }
        let rate = match self.stream_timebase(packet.stream_index) {
          Some((rate, _)) => rate
          None => 0.0
        }
        if rate > 0.0 && packet.pts.to_double() / rate <= seconds {
          selected = i
        }
      }
      if selected < 0 {
        return false
      }
      self.cursor[0] = selected
      true
    }
    _ => false
  }
}

///|
/// The next packet in stream order, or `None` at end of file.
pub fn MediaFile::next_packet(
  self : MediaFile,
) -> MediaPacket? raise MediaError {
  if self.source is Ts(demux, audio_frames) {
    return self.playback_ts_next(demux, audio_frames)
  }
  match self.source {
    Concat(demux) => demux.next_packet()
    Mov(movie, data) => {
      // `mov_find_next_sample` for a seekable file: the DTS values are
      // compared in microseconds, and within a second of each other the
      // sample earlier in the file comes first; further apart the earlier
      // DTS wins.
      let mut best_track = -1
      let mut best_dts = 0L
      let mut best_pos = 0L
      for t = 0; t < movie.tracks.length(); t = t + 1 {
        let cur = self.cursor[t]
        let track = movie.tracks[t]
        if cur < track.samples.length() {
          let current = track.samples[cur]
          let dts = @libavutil.av_rescale(
            current.dts,
            1000000L,
            track.timescale.to_int64(),
          )
          let first = if best_track < 0 {
            true
          } else {
            let diff = if best_dts > dts { best_dts - dts } else { dts - best_dts }
            if diff <= 1000000L {
              current.offset < best_pos
            } else {
              dts < best_dts
            }
          }
          if first {
            best_track = t
            best_dts = dts
            best_pos = current.offset
          }
        }
      }
      if best_track < 0 {
        return None
      }
      let t = movie.tracks[best_track]
      let sample = t.samples[self.cursor[best_track]]
      self.cursor[best_track] = self.cursor[best_track] + 1
      let start = sample.offset.to_int()
      let end = start + sample.size.reinterpret_as_int()
      if end > data.length() {
        raise DemuxError("sample extends past end of file")
      }
      Some({
        stream_index: best_track,
        data: data[start:end].to_owned(),
        pts: sample.pts,
        keyframe: sample.keyframe,
      })
    }
    ProPinball(bank, data) =>
      pp_bnk_next_packet(bank, data, self.cursor).map(packet => {
        {
          stream_index: packet.0,
          data: packet.1,
          pts: packet.2,
          keyframe: packet.3,
        }
      })
    RawH264(track) => {
      let index = self.cursor[0]
      guard index < track.packets.length() else { return None }
      self.cursor[0] = index + 1
      let p = track.packets[index]
      Some({
        stream_index: 0,
        data: p.data,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    Flv(file) => {
      let index = self.cursor[0]
      guard file.packets.get(index) is Some(packet) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: packet.stream,
        data: packet.data,
        pts: packet.pts,
        keyframe: packet.keyframe,
      })
    }
    Mkv(mh) => {
      let cur = self.cursor[0]
      if cur >= mh.packets.length() {
        return None
      }
      self.cursor[0] = cur + 1
      let p = mh.packets[cur]
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    OggOpus(demux) => {
      let cur = self.cursor[0]
      if cur >= demux.packets.length() {
        return None
      }
      self.cursor[0] = cur + 1
      let p = demux.packets[cur]
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    OggVorbis(demux) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let packet = demux.packets[index]
      Some({
        stream_index: 0,
        data: packet.data,
        pts: packet.pts.max(0L),
        keyframe: true,
      })
    }
    OggFlac(demux) => {
      let index = self.cursor[0]
      guard index < demux.frames.length() else { return None }
      self.cursor[0] = index + 1
      let frame = demux.frames[index]
      Some({
        stream_index: 0,
        data: frame.data,
        pts: frame.pts,
        keyframe: true,
      })
    }
    OggSpeex(demux) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let packet = demux.packets[index]
      Some({
        stream_index: 0,
        data: packet.data,
        pts: packet.pts,
        keyframe: true,
      })
    }
    OggTheora(demux) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let packet = demux.packets[index]
      Some({
        stream_index: 0,
        data: packet.data,
        pts: packet.pts,
        keyframe: packet.keyframe,
      })
    }
    OggAv(demux) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let packet = demux.packets[index]
      Some({
        stream_index: packet.stream_index,
        data: packet.data,
        pts: packet.pts,
        keyframe: packet.keyframe,
      })
    }
    Wav(demux, data) => {
      let cur = self.cursor[0]
      if cur >= demux.packets.length() {
        return None
      }
      self.cursor[0] = cur + 1
      let p = demux.packets[cur]
      let bytes = match demux.packet_data(data, p) {
        Ok(bytes) => bytes
        Err(e) => raise DemuxError(e)
      }
      Some({
        stream_index: 0,
        data: bytes,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    StillImage(data) =>
      if self.cursor[0] == 0 {
        self.cursor[0] = 1
        Some({ stream_index: 0, data, pts: 0L, keyframe: true, })
      } else {
        None
      }
    Ico(demux) => {
      let index = self.cursor[0]
      guard demux.packet(index) is Some(packet) else { return None }
      self.cursor[0] = index + 1
      Some(packet)
    }
    ImageSeq(_, images) => {
      let index = self.cursor[0]
      guard images.get(index) is Some(data) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data, pts: index.to_int64(), keyframe: true, })
    }
    RawVideo(_, _, _, _, _, frames) => {
      let index = self.cursor[0]
      guard frames.get(index) is Some(data) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data, pts: index.to_int64(), keyframe: true, })
    }
    GifPackets(packets, pts, _) => {
      let index = self.cursor[0]
      guard packets.get(index) is Some(data) else { return None }
      self.cursor[0] = index + 1
      let time = match pts.get(index) {
        Some(t) => t
        None => 0L
      }
      // the first picture, which starts the file, is the key frame
      Some({
        stream_index: 0,
        data,
        pts: time,
        keyframe: index == 0,
      })
    }
    TextSubs(cues) => {
      let index = self.cursor[0]
      guard cues.get(index) is Some(cue) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: 0,
        data: utf8_from_string(cue.text),
        pts: cue.pts,
        keyframe: true,
      })
    }
    AsfAudio(demux) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let p = demux.packets[index]
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    Avi(_, packets) | MpegPs(_, packets) | RawMpegVideo(packets) => {
      let index = self.cursor[0]
      guard index < packets.length() else { return None }
      self.cursor[0] = index + 1
      Some(packets[index])
    }
    Wv(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let payload = match demux.packet_data(data, p) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      Some({ stream_index: 0, data: payload, pts: p.pts, keyframe: true, })
    }
    Nut(demux, data) => {
      while self.cursor[0] < demux.packets.length() {
        let index = self.cursor[0]
        self.cursor[0] = index + 1
        let p = demux.packets[index]
        if p.size == 0 {
          continue
        }
        let payload = match demux.packet_data(data, p) {
          Ok(b) => b
          Err(e) => raise DemuxError(e)
        }
        return Some({
          stream_index: p.stream_index,
          data: payload,
          pts: p.pts,
          keyframe: p.is_keyframe,
        })
      }
      None
    }
    RawMlp(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let payload = match demux.packet_data(data, p) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      Some({
        stream_index: 0,
        data: payload,
        pts: p.pts,
        keyframe: p.is_major_sync,
      })
    }
    RawShorten(_, data) => {
      if self.cursor[0] != 0 {
        return None
      }
      self.cursor[0] = 1
      Some({ stream_index: 0, data, pts: 0L, keyframe: true, })
    }
    Xwma(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let payload = match demux.packet_data(data, p) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      Some({ stream_index: 0, data: payload, pts: p.pts, keyframe: true, })
    }
    Oma(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let payload = match demux.packet_data(data, p) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      Some({ stream_index: 0, data: payload, pts: p.pts, keyframe: true, })
    }
    Brstm(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Fsb(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Msf(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Vag(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Dtshd(demux, data) => {
      let index = self.cursor[0]
      guard demux.frames.get(index) is Some(frame) else { return None }
      self.cursor[0] = index + 1
      let start = frame.pos.to_int()
      Some({
        stream_index: 0,
        data: data[start:start + frame.size].to_owned(),
        pts: frame.pts,
        keyframe: frame.is_keyframe,
      })
    }
    Swf(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Sds(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Ivf(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: 0,
        data: p.data,
        pts: p.pts,
        keyframe: ivf_is_keyframe(p.data, demux.codec),
      })
    }
    Mxf(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let payload = match demux.packet_data(data, p) {
        Ok(b) => b
        Err(e) => raise DemuxError(e)
      }
      Some({
        stream_index: p.stream_index,
        data: payload,
        pts: p.pts,
        keyframe: p.keyframe,
      })
    }
    Gxf(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    Lxf(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.keyframe,
      })
    }
    Genh(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Aix(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    PsxContainer(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Aax(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Scd(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    Thp(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    ThpAudio(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    SimpleAudio(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Aa(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    Nuv(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.keyframe,
      })
    }
    Mv(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    WsVqa(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: true,
      })
    }
    Siff(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.keyframe,
      })
    }
    ConsoleAudio(demux) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data: p.data, pts: p.pts, keyframe: true, })
    }
    AiffAudio(demux, data) => {
      let index = self.cursor[0]
      guard index < demux.packets.length() else { return None }
      self.cursor[0] = index + 1
      let p = demux.packets[index]
      let start = p.pos.to_int()
      Some({
        stream_index: 0,
        data: data[start:start + p.size].to_owned(),
        pts: p.pts,
        keyframe: true,
      })
    }
    AuAudio(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let start = p.pos.to_int()
      Some({
        stream_index: 0,
        data: data[start:start + p.size].to_owned(),
        pts: p.pts,
        keyframe: true,
      })
    }
    CafAudio(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(p) else { return None }
      self.cursor[0] = index + 1
      let start = p.pos.to_int()
      Some({
        stream_index: 0,
        data: data[start:start + p.size].to_owned(),
        pts: p.pts,
        keyframe: true,
      })
    }
    FlvAudio(demux, data) => {
      let index = self.cursor[0]
      guard demux.packets.get(index) is Some(packet) else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: 0,
        data: data[packet.pos:packet.pos + packet.size].to_owned(),
        pts: packet.pts,
        keyframe: true,
      })
    }
    DsdAudio(track, data) => {
      let index = self.cursor[0]
      guard track.frames.get(index) is Some(frame) else { return None }
      self.cursor[0] = index + 1
      let start = frame.pos.to_int()
      let stride = track.padded_plane_stride
      let packet = if stride > frame.duration {
        Bytes::makei(frame.size, i => {
          let ch = i / frame.duration
          data[start + ch * stride + i % frame.duration]
        })
      } else {
        data[start:start + frame.size].to_owned()
      }
      Some({ stream_index: 0, data: packet, pts: frame.pts, keyframe: true, })
    }
    RawSpdif(track, data) => {
      let index = self.cursor[0]
      guard index < track.frames.length() else { return None }
      self.cursor[0] = index + 1
      let p = track.frames[index]
      let payload = match track.packet_data(data, p) {
        Ok(bytes) => bytes
        Err(e) => raise DemuxError(e)
      }
      Some({
        stream_index: 0,
        data: payload,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    VivoAudio({ track: { frames, .. }, .. }, data)
    | RawDts({ frames, .. }, data)
    | RawTak({ frames, .. }, data)
    | RawTta({ frames, .. }, data)
    | RawAea({ frames, .. }, data)
    | RawAdx({ frames, .. }, data)
    | RetroAudio({ frames, .. }, data)
    | SmjpegAudio({ frames, .. }, data, _)
    | RawQoa({ frames, .. }, data)
    | RawGsm({ frames, .. }, data)
    | RawMpegAudio({ frames, .. }, data, _, _)
    | NativeFlac({ frames, .. }, data)
    | RawTelephony({ frames, .. }, data, _)
    | WestwoodAud({ frames, .. }, data)
    | RawSbc({ frames, .. }, data)
    | RawAc3({ frames, .. }, data)
    | Amr({ frames, .. }, data) => {
      let index = self.cursor[0]
      guard index < frames.length() else { return None }
      self.cursor[0] = index + 1
      let p = frames[index]
      let start = p.pos.to_int()
      let payload = data[start:start + p.size].to_owned()
      let packet = if self.source is WestwoodAud({ codec: "ws_snd1", .. }, _) {
        // SND1 expects decoded size followed by coded size, without the marker.
        data[start - 6:start - 4].to_owned() +
        data[start - 8:start - 6].to_owned() +
        payload
      } else {
        payload
      }
      Some({
        stream_index: 0,
        data: packet,
        pts: p.pts,
        keyframe: p.is_keyframe,
      })
    }
    RawAdts(track, data, sample_multiplier) => {
      let index = self.cursor[0]
      guard index < track.frames.length() else { return None }
      self.cursor[0] = index + 1
      let p = track.frames[index]
      let start = p.pos.to_int()
      Some({
        stream_index: 0,
        data: data[start:start + p.size].to_owned(),
        pts: p.pts * sample_multiplier.to_int64(),
        keyframe: true,
      })
    }
    LoasAac(track, _, samples_per_frame) => {
      let index = self.cursor[0]
      guard index < track.frames.length() else { return None }
      self.cursor[0] = index + 1
      Some({
        stream_index: 0,
        data: track.frames[index],
        pts: index.to_int64() * samples_per_frame.to_int64(),
        keyframe: true,
      })
    }
    ApeAudio(demux) => {
      let index = self.cursor[0]
      guard demux.packet(index) is Some((data, pts)) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data, pts, keyframe: true, })
    }
    MusepackAudio(demux) => {
      let index = self.cursor[0]
      guard demux.packet(index) is Some(data) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data, pts: index.to_int64(), keyframe: true, })
    }
    Musepack8Audio(demux) => {
      let index = self.cursor[0]
      guard demux.packet(index) is Some(data) else { return None }
      self.cursor[0] = index + 1
      Some({ stream_index: 0, data, pts: index.to_int64(), keyframe: true, })
    }
    RealMediaAudio(demux) => {
      let index = self.cursor[0]
      let count = demux.packets.length()
      guard index < count else {
        // The demuxer keeps the packets it read before a truncated or
        // damaged chunk stopped it. Like `av_read_frame`, hand those out
        // first and report the error once the walk is over (the cursor then
        // moves past the error so the next call is a plain end of file).
        if index == count && demux.read_error != "" {
          self.cursor[0] = index + 1
          raise DemuxError(demux.read_error)
        }
        return None
      }
      self.cursor[0] = index + 1
      let p = demux.packets[index]
      Some({
        stream_index: p.stream_index,
        data: p.data,
        pts: p.pts,
        keyframe: p.keyframe,
      })
    }
    Ts(_, _) => abort("unreachable: TS is routed above")
  }
}

///|
/// The audio decoder behind an `AudioDecoder`.
pub(all) enum AudioDec {
  Musepack7(@libavcodec.Mpc7Decoder)
  Musepack8(@libavcodec.Mpc8Decoder)
  Aac(@libavcodec.AacDecoder)
  Opus(@libavcodec.OpusDecoder)
  TsOpus(@libavcodec.OpusDecoder)
  Vorbis(@libavcodec.VorbisDecoder, Ref[Int32])
  Flac(Bytes)
  Mp3(@libavcodec.Mp3Decoder)
  DolbyAc3(@libavcodec.Ac3Decoder)
  Dts(@libavcodec.DcaCoreDecoder)
  Mlp(@libavcodec.MlpDecoder)
  Wma(@libavcodec.WmaDecoder, Ref[Int32])
  /// WMA Pro; the queue holds the frames of a packet that a single
  /// `decode` call did not return yet.
  WmaPro(@libavcodec.WmaProDecoder, Ref[Array[AudioFrame]])
  WmaLossless(@libavcodec.WmaLosslessDecoder, Ref[Array[AudioFrame]])
  /// WMA Voice; the queue holds the superframes of a packet that a single
  /// `decode` call did not return yet.
  WmaVoice(@libavcodec.WmaVoiceDecoder, Ref[Array[AudioFrame]])
  Siren(@libavcodec.SirenDecoder, Ref[Array[AudioFrame]])
  /// G.723.1; a WAV packet or a merged Vivo packet can hold several frames,
  /// so the queue holds what one `decode` call has not returned yet.
  G7231(@libavcodec.G7231Decoder, Ref[Array[AudioFrame]])
  /// ATRAC1: one 212 * channels sound unit per packet.
  Atrac1(@libavcodec.Atrac1Decoder)
  Atrac3(@libavcodec.Atrac3Decoder)
  MonkeyAudio(@libavcodec.ApeDecoder)
  Cook(@libavcodec.CookDecoder)
  Sipr(@libavcodec.SiprDecoder)
  Nellymoser(@libavcodec.NellymoserDecoder)
  Speex(@libavcodec.SpeexDecoder)
  RealAudio144(@libavcodec.Ra144Decoder)
  RealAudio288(@libavcodec.Ra288Decoder)
  AmrNb(@libavcodec.AmrNbDecoder)
  AmrWb(@libavcodec.AmrWbDecoder)
  /// ADPCM blocks (`adpcm_ima_wav`, `adpcm_ms`, `adpcm_yamaha`,
  /// `adpcm_ima_oki`); `block_align` is the WAV / MOV block size.
  Adpcm(@libavcodec.AdpcmDecoder)
  AdpcmImaQt(@libavcodec.AdpcmImaQtDecoder)
  AdpcmSwf
  AiffDpcm(@libavcodec.AiffDpcmDecoder)
  Snd1
  Alac(@libavcodec.AlacDecoder)
  G711(Bool)
  G726(@libavcodec.G726Decoder)
  Adx(@libavcodec.AdxDecoder)
  Svx(String)
  Sbpro(@libavcodec.SbproDecoder)
  Qoa
  BlurayLpcm
  PcmDvd(@libavcodec.PcmDvdDecoder)
  WavPack
  Shorten
  S302m
  G722(@libavcodec.G722Decoder)
  Dfpwm(@libavcodec.DfpwmDecoder)
  Aptx(@libavcodec.AptxDecoder)
  RoqDpcm
  ImaAlp(@libavcodec.AlpDecoder)
  ArgoAdpcm(@libavcodec.ArgoAdpcmDecoder)
  SolDpcm(@libavcodec.SolDpcmDecoder)
  DerfWady(@libavcodec.DerfWadyDecoder)
  GremlinDpcm(@libavcodec.GremlinDpcmDecoder)
  XanDpcm
  ImaRad
  ImaIss
  ImaSmjpeg
  RsdDsp(@libavcodec.RsdDspDecoder)
  ThpAdpcm(@libavcodec.ThpAdpcmDecoder)
  Afc(@libavcodec.AfcDecoder)
  PsxAdpcm(@libavcodec.PsxAdpcmDecoder)
  CunningIma(@libavcodec.CunningImaDecoder)
  /// The flag selects WAV49's little-endian two-frame packing.
  Gsm(@libavcodec.GsmDecoder, Bool)
  Sbc(@libavcodec.SbcDecoder)
  Mace(@libavcodec.MaceDecoder)
  Dsd(@libavcodec.DsdDecoder)
  Dst(@libavcodec.DstDecoder)
  NativeTak(@libavcodec.TakDecoder)
  NativeTta(@libavcodec.TtaHeader)
  /// Raw signed PCM: (little_endian, bytes_per_sample).
  Pcm(Bool, Int32)
  /// Raw planar signed PCM: (little_endian, bytes_per_sample).
  PcmPlanar(Bool, Int32)
  PcmUnsigned8
  PcmUnsigned16(Bool)
  PcmUnsigned24(Bool)
  PcmUnsigned32(Bool)
  PcmDaud
  PcmFloat(Bool, Int32)
}

///|
priv enum PlaybackPcmEncoding {
  SignedPcm
  UnsignedPcm
  FloatPcm
}

///|
fn playback_open_atrac3(info : StreamInfo, block_align : Int, extra : Bytes) -> AudioDec raise MediaError {
  match @libavcodec.Atrac3Decoder::new(
    info.channels, block_align, extra, advanced_lossless=info.codec_id == "atrac3al",
  ) {
    Ok(decoder) => Atrac3(decoder)
    Err(error) => raise DecodeError(error)
  }
}

///|
/// A codec dispatch on top of the ported decoders. Open it from the
/// `StreamInfo` a `MediaFile` handed out; `decode` turns each packet into an
/// `AudioFrame` (`None` when the codec suppresses the packet, e.g. Opus
/// packets that carry no new frame).
pub struct AudioDecoder {
  dec : AudioDec
  channels : Int32
  sample_rate : Int32
}

///|
/// The frame's channel count.
pub fn AudioDecoder::channels(self : AudioDecoder) -> Int32 {
  self.channels
}

///|
/// The decoded PCM's sample rate.
pub fn AudioDecoder::sample_rate(self : AudioDecoder) -> Int32 {
  self.sample_rate
}

///|
/// Build the decoder for one audio stream. Codecs without a ported decoder
/// come back as `UnsupportedCodec` with the stream's name.
pub fn AudioDecoder::open(info : StreamInfo) -> AudioDecoder raise MediaError {
  if info.media_type != MediaType::Audio {
    raise UnsupportedCodec(info.codec_id)
  }
  match info.codec_id {
    "musepack8" => {
      guard info.extradata is Some(extra) else {
        raise DecodeError("musepack: missing SV8 stream header")
      }
      let dec = match @libavcodec.Mpc8Decoder::new(extra) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Musepack8(dec),
        channels: dec.channels,
        sample_rate: info.sample_rate,
      }
    }
    "musepack7" => {
      guard info.extradata is Some(extra) else {
        raise DecodeError("musepack: missing SV7 stream header")
      }
      let dec = match @libavcodec.Mpc7Decoder::new(extra) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      { dec: Musepack7(dec), channels: 2, sample_rate: info.sample_rate, }
    }
    "aac" | "aac_latm" => {
      let extradata = match info.extradata {
        Some(v) => v
        None => raise UnsupportedCodec("aac without extradata")
      }
      let dec = match @libavcodec.new_aac_decoder_from_asc(extradata) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: Aac(dec), channels: info.channels, sample_rate: info.sample_rate, }
    }
    "mp3" | "mp2" | "mp1" =>
      // The MPEG audio decoder reads the format from each frame header; the
      // container's rate/channels pair (WAV fmt, MP4 esds) is authoritative
      // for the facade's StreamInfo.
      {
        dec: Mp3(@libavcodec.new_mp3_decoder()),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "opus" => {
      let extradata = match info.extradata {
        Some(v) => v
        None => raise UnsupportedCodec("opus without extradata")
      }
      let head = match @libavcodec.opus_parse_head(extradata) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let dec = match @libavcodec.OpusDecoder::new(head) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: Opus(dec), channels: head.channels, sample_rate: 48000, }
    }
    "vorbis" | "flac" => playback_ogg_audio_decoder(info)
    "alac" => {
      guard info.extradata is Some(extra) else {
        raise DecodeError("alac: missing magic cookie")
      }
      let dec = match @libavcodec.alac_decoder_new(extra) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      guard dec.sample_rate > 0 else {
        raise DecodeError("alac: invalid sample rate")
      }
      { dec: Alac(dec), channels: dec.channels, sample_rate: dec.sample_rate, }
    }
    "ac3" | "eac3" | "dts" | "mlp" | "truehd" => {
      let dec : AudioDec = match info.codec_id {
        "ac3" | "eac3" => DolbyAc3(@libavcodec.ac3_decoder_new())
        "dts" => Dts(@libavcodec.DcaCoreDecoder::new())
        codec => Mlp(@libavcodec.MlpDecoder::new(codec == "truehd"))
      }
      { dec, channels: info.channels, sample_rate: info.sample_rate, }
    }
    // G.723.1 carries no codec parameters: 8 kHz mono, from the raw stream,
    // the WAV fmt chunk, or the Vivo v1 text header.
    "g723_1" =>
      {
        dec: G7231(
          match @libavcodec.G7231Decoder::new(info.channels) {
            Ok(dec) => dec
            Err(e) => raise DecodeError(e)
          },
          Ref([]),
        ),
        channels: info.channels,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          8000
        },
      }
    "atrac1" =>
      {
        dec: Atrac1(
          match @libavcodec.Atrac1Decoder::new(info.channels) {
            Ok(dec) => dec
            Err(e) => raise DecodeError(e)
          },
        ),
        channels: info.channels,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          44100
        },
      }
    "ra_144" =>
      // RealAudio 1.0 carries no codec parameters: 8 kHz mono, as the C
      // decoder's init fixes it.
      {
        dec: RealAudio144(@libavcodec.Ra144Decoder::new()),
        channels: 1,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          8000
        },
      }
    // AMR carries no codec parameters either: NB is 8 kHz and WB 16 kHz
    // mono, from the raw stream or the MP4/3GP sample entry.
    "amrnb" =>
      {
        dec: AmrNb(@libavcodec.amrnb_decoder_new()),
        channels: 1,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          8000
        },
      }
    "amrwb" =>
      {
        dec: AmrWb(@libavcodec.amrwb_decoder_new()),
        channels: 1,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          16000
        },
      }
    // These codecs retain predictor state between packets. APM can supply
    // starting predictors and step indices in the stream extradata.
    "adpcm_yamaha"
    | "adpcm_ima_oki"
    | "adpcm_ct"
    | "adpcm_ima_ws"
    | "adpcm_ima_ssi"
    | "adpcm_ima_apc"
    | "adpcm_ima_mtf"
    | "adpcm_ima_apm" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          info.channels,
          extradata=info.extradata,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    "ws_snd1" => {
      if info.channels != 1 {
        raise DecodeError("ws_snd1: expected mono")
      }
      { dec: Snd1, channels: 1, sample_rate: info.sample_rate, }
    }
    "sdx2_dpcm" | "cbd2_dpcm" => {
      let dec = match
        @libavcodec.aiff_dpcm_decoder_new(info.codec_id, info.channels) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      {
        dec: AiffDpcm(dec),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "adpcm_swf" => {
      guard info.channels == 1 || info.channels == 2 else {
        raise DecodeError("adpcm_swf: expected one or two channels")
      }
      { dec: AdpcmSwf, channels: info.channels, sample_rate: info.sample_rate, }
    }
    "nellymoser" =>
      {
        dec: Nellymoser(@libavcodec.nellymoser_decoder_new()),
        channels: 1,
        sample_rate: info.sample_rate,
      }
    "speex" => {
      let dec = match
        @libavcodec.speex_decoder_new(
          info.extradata,
          info.sample_rate,
          info.channels,
        ) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      { dec: Speex(dec), channels: dec.nb_channels, sample_rate: dec.rate, }
    }
    "siren" | "msnsiren" => {
      if info.channels != 1 {
        raise DecodeError("siren: expected mono")
      }
      let dec = match
        @libavcodec.SirenDecoder::new(
          info.codec_id == "msnsiren",
          info.sample_rate,
        ) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      { dec: Siren(dec, Ref([])), channels: 1, sample_rate: info.sample_rate, }
    }
    "adpcm_ima_qt" =>
      match @libavcodec.adpcm_ima_qt_decoder_new(info.channels) {
        Ok(dec) =>
          {
            dec: AdpcmImaQt(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    // Block-header ADPCM reads `block_align` (and IMA WAV the code width)
    // off the container's stream description: open them through
    // `MediaFile::audio_decoder`.
    "adpcm_ms" | "adpcm_ima_wav" | "adpcm_ima_dk3" | "adpcm_ima_dk4" =>
      raise UnsupportedCodec(
        "\{info.codec_id} outside its WAV / MOV container (block_align missing)",
      )
    // These read `block_align` (and the bit rate) off the RealMedia track,
    // which a `StreamInfo` does not carry: open them through
    // `MediaFile::audio_decoder`.
    "cook" | "sipr" | "ra_288" =>
      raise UnsupportedCodec(
        "\{info.codec_id} outside its RealMedia container (block_align missing)",
      )
    // WMA Pro reads `block_align` and its extradata off the ASF stream
    // properties or the WAV format chunk: open it through
    // `MediaFile::audio_decoder`.
    "wmapro" =>
      raise UnsupportedCodec(
        "wmapro outside its ASF / WAV container (block_align missing)",
      )
    "dst" => {
      let dec = match
        @libavcodec.dst_decoder_new(info.channels, info.sample_rate) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: Dst(dec), channels: info.channels, sample_rate: info.sample_rate, }
    }
    "dsd_lsbf" | "dsd_msbf" | "dsd_lsbf_planar" | "dsd_msbf_planar" => {
      let little_endian_bits = info.codec_id.has_prefix("dsd_lsbf")
      let planar = info.codec_id.has_suffix("_planar")
      let dec = match
        @libavcodec.dsd_decoder_new(info.channels, little_endian_bits~, planar~) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: Dsd(dec), channels: info.channels, sample_rate: info.sample_rate, }
    }
    "qoa" =>
      { dec: Qoa, channels: info.channels, sample_rate: info.sample_rate, }
    "roq_dpcm" =>
      { dec: RoqDpcm, channels: info.channels, sample_rate: info.sample_rate, }
    "xan_dpcm" => {
      guard info.channels == 1 || info.channels == 2 else {
        raise UnsupportedCodec("Xan DPCM requires mono or stereo")
      }
      { dec: XanDpcm, channels: info.channels, sample_rate: info.sample_rate, }
    }
    "adpcm_psx" =>
      match @libavcodec.PsxAdpcmDecoder::new(info.channels) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    "adpcm_thp" | "adpcm_thp_le" => {
      guard info.extradata is Some(data) else {
        raise DecodeError("Nintendo DSP: missing coefficient table")
      }
      match
        @libavcodec.RsdDspDecoder::new(
          info.channels,
          data,
          little_endian=info.codec_id == "adpcm_thp_le",
        ) {
        Ok(dec) =>
          {
            dec: RsdDsp(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    }
    "adpcm_ima_rad" =>
      { dec: ImaRad, channels: info.channels, sample_rate: info.sample_rate, }
    "adpcm_ima_iss" =>
      { dec: ImaIss, channels: info.channels, sample_rate: info.sample_rate, }
    "adpcm_ima_smjpeg" =>
      {
        dec: ImaSmjpeg,
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "gremlin_dpcm" =>
      {
        dec: GremlinDpcm(@libavcodec.GremlinDpcmDecoder::new()),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "adpcm_ima_cunning" =>
      match @libavcodec.CunningImaDecoder::new(info.channels) {
        Ok(dec) =>
          {
            dec: CunningIma(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    "sol_dpcm" => {
      guard info.extradata is Some(extra) && extra.length() == 1 else {
        raise DecodeError("SOL DPCM: missing variant")
      }
      match @libavcodec.SolDpcmDecoder::new(extra[0].to_int(), info.channels) {
        Ok(dec) =>
          {
            dec: SolDpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    }
    "derf_dpcm" | "wady_dpcm" => {
      let wady_scale = if info.codec_id == "wady_dpcm" {
        Some(
          if info.extradata is Some(extra) && !extra.is_empty() {
            extra[0].to_int()
          } else {
            1
          },
        )
      } else {
        None
      }
      match @libavcodec.DerfWadyDecoder::new(info.channels, wady_scale~) {
        Ok(dec) =>
          {
            dec: DerfWady(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    }
    "adpcm_ima_alp" =>
      match @libavcodec.AlpDecoder::new(info.channels) {
        Ok(dec) =>
          {
            dec: ImaAlp(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    "pcm_bluray" =>
      {
        dec: BlurayLpcm,
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "pcm_dvd" =>
      {
        dec: PcmDvd(@libavcodec.PcmDvdDecoder::new()),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "wavpack" =>
      { dec: WavPack, channels: info.channels, sample_rate: info.sample_rate, }
    "shorten" =>
      { dec: Shorten, channels: info.channels, sample_rate: info.sample_rate, }
    "s302m" =>
      { dec: S302m, channels: info.channels, sample_rate: info.sample_rate, }
    "sbc" =>
      {
        dec: Sbc(@libavcodec.sbc_decoder_new()),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "adpcm_argo" =>
      match @libavcodec.ArgoAdpcmDecoder::new(info.channels) {
        Ok(dec) =>
          {
            dec: ArgoAdpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    "mace3" | "mace6" => {
      let dec = match
        @libavcodec.mace_decoder_new(info.codec_id, info.channels) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Mace(dec),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "gsm" | "gsm_ms" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel GSM")
      }
      {
        dec: Gsm(@libavcodec.gsm_decoder_new(), info.codec_id == "gsm_ms"),
        channels: 1,
        sample_rate: if info.sample_rate > 0 {
          info.sample_rate
        } else {
          8000
        },
      }
    }
    "adpcm_afc" =>
      match @libavcodec.AfcDecoder::new(info.channels) {
        Ok(dec) =>
          {
            dec: Afc(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    "pcm_s8_planar"
    | "pcm_s16be_planar"
    | "pcm_s16le_planar"
    | "8svx_fib"
    | "8svx_exp" =>
      {
        dec: Svx(info.codec_id),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    "adpcm_sbpro_2" | "adpcm_sbpro_3" | "adpcm_sbpro_4" => {
      let width = match info.codec_id {
        "adpcm_sbpro_2" => 2
        "adpcm_sbpro_3" => 3
        _ => 4
      }
      let dec = match @libavcodec.sbpro_decoder_new(info.channels, width) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Sbpro(dec),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "adpcm_adx" => {
      guard info.extradata is Some(extra) else {
        raise DecodeError("adx: missing codec header")
      }
      let dec = match @libavcodec.adx_decoder_new(extra) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Adx(dec),
        channels: dec.header.channels,
        sample_rate: dec.header.sample_rate,
      }
    }
    "aptx" | "aptx_hd" =>
      {
        dec: Aptx(@libavcodec.AptxDecoder::new(hd=info.codec_id == "aptx_hd")),
        channels: 2,
        sample_rate: info.sample_rate,
      }
    "dfpwm" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel DFPWM")
      }
      {
        dec: Dfpwm(@libavcodec.DfpwmDecoder::new()),
        channels: 1,
        sample_rate: info.sample_rate,
      }
    }
    "adpcm_g722" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel G.722")
      }
      {
        dec: G722(@libavcodec.g722_decoder_new()),
        channels: 1,
        sample_rate: info.sample_rate,
      }
    }
    "pcm_alaw" | "pcm_mulaw" => {
      guard info.channels > 0 else {
        raise DecodeError("pcm: invalid channel count")
      }
      {
        dec: G711(info.codec_id == "pcm_alaw"),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "pcm_s24daud" =>
      { dec: PcmDaud, channels: info.channels, sample_rate: info.sample_rate, }
    "pcm_s24le_planar"
    | "pcm_s24be_planar"
    | "pcm_s32le_planar"
    | "pcm_s32be_planar" => {
      let width = if info.codec_id.has_prefix("pcm_s24") { 3 } else { 4 }
      let le = info.codec_id.contains("le")
      guard info.channels > 0 && info.channels <= 0x7fffffff / width else {
        raise DecodeError("pcm_planar: invalid channel count")
      }
      {
        dec: PcmPlanar(le, width),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "pcm_u8"
    | "pcm_u16le"
    | "pcm_u16be"
    | "pcm_u24le"
    | "pcm_u24be"
    | "pcm_u32le"
    | "pcm_u32be"
    | "pcm_s8"
    | "pcm_s16le"
    | "pcm_s16be"
    | "pcm_s24le"
    | "pcm_s24be"
    | "pcm_s32le"
    | "pcm_s32be"
    | "pcm_s64le"
    | "pcm_s64be"
    | "pcm_f32le"
    | "pcm_f32be"
    | "pcm_f64le"
    | "pcm_f64be" => {
      let (width, encoding) = match info.codec_id {
        "pcm_u8" => (1, UnsignedPcm)
        "pcm_u16le" | "pcm_u16be" => (2, UnsignedPcm)
        "pcm_u24le" | "pcm_u24be" => (3, UnsignedPcm)
        "pcm_u32le" | "pcm_u32be" => (4, UnsignedPcm)
        "pcm_s8" => (1, SignedPcm)
        "pcm_s16le" | "pcm_s16be" => (2, SignedPcm)
        "pcm_s24le" | "pcm_s24be" => (3, SignedPcm)
        "pcm_s32le" | "pcm_s32be" => (4, SignedPcm)
        "pcm_s64le" | "pcm_s64be" => (8, SignedPcm)
        "pcm_f32le" | "pcm_f32be" => (4, FloatPcm)
        _ => (8, FloatPcm)
      }
      guard info.channels > 0 && info.channels <= 0x7fffffff / width else {
        raise DecodeError("pcm: invalid channel count")
      }
      {
        dec: match encoding {
          SignedPcm => Pcm(info.codec_id.has_suffix("le"), width)
          UnsignedPcm =>
            if width == 1 {
              PcmUnsigned8
            } else if width == 2 {
              PcmUnsigned16(info.codec_id.has_suffix("le"))
            } else if width == 3 {
              PcmUnsigned24(info.codec_id.has_suffix("le"))
            } else {
              PcmUnsigned32(info.codec_id.has_suffix("le"))
            }
          FloatPcm => PcmFloat(info.codec_id.has_suffix("le"), width)
        },
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    other => raise UnsupportedCodec(other)
  }
}

///|
/// Open a track using any decoder parameters carried by its container.
pub fn MediaFile::audio_decoder(
  self : MediaFile,
  index : Int32,
) -> AudioDecoder raise MediaError {
  guard self.streams.get(index) is Some(info) else {
    raise UnsupportedCodec("invalid audio stream index")
  }
  match self.source {
    Ts(_, _) if info.codec_id == "opus" => {
      let decoder = AudioDecoder::open(info)
      guard decoder.dec is Opus(dec) else { return decoder }
      { ..decoder, dec: TsOpus(dec), }
    }
    RawTak(track, _) => {
      let decoder = match @libavcodec.TakDecoder::new(track.info) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      {
        dec: NativeTak(decoder),
        channels: track.info.channels,
        sample_rate: track.info.sample_rate,
      }
    }
    RawTta(track, _) =>
      {
        dec: NativeTta(track.header),
        channels: track.header.channels,
        sample_rate: track.header.sample_rate,
      }
    ApeAudio(demux) => {
      let dec = match
        @libavcodec.ape_decoder_new(demux.extradata, demux.channels, demux.bits) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: MonkeyAudio(dec),
        channels: demux.channels,
        sample_rate: demux.sample_rate,
      }
    }
    AsfAudio(demux) => {
      let track = demux.tracks[index]
      if track.codec == "wmapro" {
        let dec = match
          @libavcodec.wmapro_decoder_new(
            track.extradata,
            track.sample_rate,
            track.channels,
            track.block_align,
          ) {
          Ok(dec) => dec
          Err(e) => raise DecodeError(e)
        }
        return {
          dec: WmaPro(dec, Ref([])),
          channels: dec.channels(),
          sample_rate: track.sample_rate,
        }
      }
      if track.codec == "wmalossless" {
        let dec = match
          @libavcodec.wmalossless_decoder_new(
            track.extradata,
            track.sample_rate,
            track.channels,
            track.block_align,
          ) {
          Ok(dec) => dec
          Err(e) => raise DecodeError(e)
        }
        return {
          dec: WmaLossless(dec, Ref([])),
          channels: track.channels,
          sample_rate: track.sample_rate,
        }
      }
      if track.codec == "wmavoice" {
        let dec = match
          @libavcodec.wmavoice_decoder_new(
            track.extradata,
            track.sample_rate,
            track.block_align,
          ) {
          Ok(dec) => dec
          Err(e) => raise DecodeError(e)
        }
        return {
          dec: WmaVoice(dec, Ref([])),
          channels: 1,
          sample_rate: track.sample_rate,
        }
      }
      let version = if track.codec == "wmav1" { 1 } else { 2 }
      let offset = if version == 1 { 2 } else { 4 }
      let flags2 = if track.extradata.length() >= offset + 2 {
        track.extradata[offset].to_int() |
        (track.extradata[offset + 1].to_int() << 8)
      } else {
        0
      }
      let flags2 = if version == 2 &&
        track.extradata.length() >= 8 &&
        flags2 == 0xD {
        flags2 & -5
      } else {
        flags2
      }
      let dec = match
        @libavcodec.wma_decoder_new(
          version,
          track.sample_rate,
          track.channels,
          track.bit_rate,
          track.block_align,
          flags2,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Wma(dec, Ref(dec.frame_len * 2)),
        channels: track.channels,
        sample_rate: track.sample_rate,
      }
    }
    Xwma(demux, _) => {
      if demux.codec == "wmapro" {
        let dec = match
          @libavcodec.wmapro_decoder_new(
            demux.extradata,
            demux.sample_rate,
            demux.channels,
            demux.block_align,
          ) {
          Ok(dec) => dec
          Err(e) => raise DecodeError(e)
        }
        return {
          dec: WmaPro(dec, Ref([])),
          channels: dec.channels(),
          sample_rate: demux.sample_rate,
        }
      }
      if demux.codec == "wmav2" || demux.codec == "wmav1" {
        let version = if demux.codec == "wmav1" { 1 } else { 2 }
        let offset = if version == 1 { 2 } else { 4 }
        let flags2 = if demux.extradata.length() >= offset + 2 {
          demux.extradata[offset].to_int() |
          (demux.extradata[offset + 1].to_int() << 8)
        } else {
          0
        }
        let dec = match
          @libavcodec.wma_decoder_new(
            version,
            demux.sample_rate,
            demux.channels,
            demux.bit_rate,
            demux.block_align,
            flags2,
          ) {
          Ok(dec) => dec
          Err(e) => raise DecodeError(e)
        }
        return {
          dec: Wma(dec, Ref(dec.frame_len * 2)),
          channels: demux.channels,
          sample_rate: demux.sample_rate,
        }
      }
      raise UnsupportedCodec(demux.codec)
    }
    RealMediaAudio(demux) => {
      let track = demux.tracks[index]
      let dec : AudioDec = match track.codec {
        "cook" => {
          let dec = match
            @libavcodec.CookDecoder::new(
              track.extradata,
              track.channels,
              track.block_align,
              sample_rate=track.sample_rate,
            ) {
            Ok(dec) => dec
            Err(e) => raise DecodeError(e)
          }
          Cook(dec)
        }
        "sipr" =>
          Sipr(
            @libavcodec.SiprDecoder::new(
              track.block_align,
              bit_rate=track.bit_rate,
            ),
          )
        "atrac3" => playback_open_atrac3(info, track.block_align, track.extradata)
        "ra_144" => RealAudio144(@libavcodec.Ra144Decoder::new())
        "ra_288" =>
          match @libavcodec.Ra288Decoder::new(track.block_align) {
            Ok(dec) => RealAudio288(dec)
            Err(e) => raise DecodeError(e)
          }
        // ac3 (dnet, already byte-swapped by the demuxer) and aac (raac /
        // racp, extradata is an AudioSpecificConfig) take everything they
        // need from the `StreamInfo`.
        _ => return AudioDecoder::open(info)
      }
      let (channels, sample_rate) = match track.codec {
        "ra_144" =>
          (1, if track.sample_rate > 0 { track.sample_rate } else { 8000 })
        _ => (track.channels, track.sample_rate)
      }
      { dec, channels, sample_rate, }
    }
    RawTelephony(_, _, bits) if info.codec_id == "adpcm_g722" => {
      let dec = match @libavcodec.G722Decoder::with_codeword_bits(bits) {
        Ok(dec) => dec
        Err(error) => raise DecodeError(error)
      }
      { dec: G722(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    // Block-header ADPCM: `block_align` (WAVEFORMAT's, or the MOV sample
    // entry's `bytes_per_frame`) and IMA WAV's code width come from the
    // container, as `ff_pcm_read_packet` and `mov_read_header` hand them to
    // the C decoder.
    RawTelephony(_, _, bits) if info.codec_id == "adpcm_g726" ||
      info.codec_id == "adpcm_g726le" => {
      let dec = match
        @libavcodec.g726_decoder_new(
          bits,
          little_endian=info.codec_id == "adpcm_g726le",
        ) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: G726(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    AuAudio({ format: { bits, .. }, .. }, _)
    | AiffAudio({ format: { bits, .. }, .. }, _) if info.codec_id ==
      "adpcm_g726le" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel G.726LE")
      }
      let dec = match @libavcodec.g726_decoder_new(bits, little_endian=true) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: G726(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    Wav(demux, _) if info.codec_id == "adpcm_g726" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel G.726")
      }
      let dec = match
        @libavcodec.g726_decoder_new(demux.format.bits_per_sample) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: G726(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    Wav(demux, _) if info.codec_id == "gsm_ms" && demux.format.block_align != 65 =>
      raise UnsupportedCodec(
        "GSM: unsupported WAV block alignment \{demux.format.block_align}",
      )
    Wav(demux, _) if info.codec_id == "adpcm_ms" ||
      info.codec_id == "adpcm_ima_wav" ||
      info.codec_id == "adpcm_ima_dk3" ||
      info.codec_id == "adpcm_ima_dk4" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          demux.format.channels,
          block_align=demux.format.block_align,
          bits_per_coded_sample=demux.format.bits_per_sample,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    Wav(demux, _) if info.codec_id == "atrac3" => {
      let dec = playback_open_atrac3(info, demux.format.block_align, demux.format.extradata)
      { dec, channels: info.channels, sample_rate: info.sample_rate, }
    }
    Oma(demux, _) if info.codec_id == "atrac3" || info.codec_id == "atrac3al" => {
      let dec = playback_open_atrac3(info, demux.block_align, demux.extradata)
      { dec, channels: info.channels, sample_rate: info.sample_rate, }
    }
    // WMA Pro's WAVEFORMATEX extension carries the decoder configuration.
    Wav(demux, _) if info.codec_id == "wmapro" => {
      let dec = match
        @libavcodec.wmapro_decoder_new(
          demux.format.extradata,
          demux.format.sample_rate,
          demux.format.channels,
          demux.format.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaPro(dec, Ref([])),
        channels: dec.channels(),
        sample_rate: demux.format.sample_rate,
      }
    }
    Wav(demux, _) if info.codec_id == "wmalossless" => {
      let dec = match
        @libavcodec.wmalossless_decoder_new(
          demux.format.extradata,
          demux.format.sample_rate,
          demux.format.channels,
          demux.format.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaLossless(dec, Ref([])),
        channels: demux.format.channels,
        sample_rate: demux.format.sample_rate,
      }
    }
    RetroAudio(_, _) if info.codec_id == "adpcm_ima_wav" =>
      match @libavcodec.adpcm_decoder_new(info.codec_id, info.channels) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Brstm(demux) if demux.codec == "adpcm_thp" || demux.codec == "adpcm_thp_le" =>
      match
        @libavcodec.ThpAdpcmDecoder::new(
          demux.channels,
          extradata=None,
          little_endian=demux.codec == "adpcm_thp_le",
        ) {
        Ok(dec) =>
          {
            dec: ThpAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Fsb(demux) if demux.codec == "adpcm_thp" =>
      match
        @libavcodec.ThpAdpcmDecoder::new(
          demux.channels,
          extradata=Some(demux.extradata),
          little_endian=false,
        ) {
        Ok(dec) =>
          {
            dec: ThpAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Fsb(demux) if demux.codec == "adpcm_ima_wav" =>
      match
        @libavcodec.adpcm_decoder_new(
          "adpcm_ima_wav",
          demux.channels,
          block_align=demux.block_align,
          bits_per_coded_sample=4,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Fsb(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Msf(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Vag(demux) =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Genh(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Genh(demux) if demux.codec == "adpcm_ima_wav" =>
      match
        @libavcodec.adpcm_decoder_new(
          "adpcm_ima_wav",
          demux.channels,
          block_align=demux.block_align,
          bits_per_coded_sample=4,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Genh(demux) if demux.codec == "adpcm_thp" =>
      match
        @libavcodec.ThpAdpcmDecoder::new(
          demux.channels,
          extradata=Some(demux.extradata),
        ) {
        Ok(dec) =>
          {
            dec: ThpAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    PsxContainer(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Thp(_) if info.codec_id == "adpcm_thp" =>
      match @libavcodec.ThpAdpcmDecoder::new(info.channels, extradata=None) {
        Ok(dec) =>
          {
            dec: ThpAdpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    ThpAudio(demux) if demux.codec == "adpcm_thp" ||
      demux.codec == "adpcm_thp_le" =>
      match
        @libavcodec.ThpAdpcmDecoder::new(
          demux.channels,
          extradata=Some(demux.extradata),
          little_endian=demux.codec == "adpcm_thp_le",
        ) {
        Ok(dec) =>
          {
            dec: ThpAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    SimpleAudio(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    SimpleAudio(demux) if demux.codec == "adpcm_ms" =>
      match
        @libavcodec.adpcm_decoder_new(
          "adpcm_ms",
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Aa(demux) if demux.codec == "sipr" =>
      {
        dec: Sipr(
          @libavcodec.SiprDecoder::new(
            demux.block_align,
            bit_rate=demux.bit_rate.to_int64(),
          ),
        ),
        channels: demux.channels,
        sample_rate: demux.sample_rate,
      }
    ConsoleAudio(demux) if demux.codec == "adpcm_psx" =>
      match
        @libavcodec.PsxAdpcmDecoder::new(
          demux.channels,
          block_align=demux.block_align,
        ) {
        Ok(dec) =>
          {
            dec: PsxAdpcm(dec),
            channels: demux.channels,
            sample_rate: demux.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    CafAudio(demux, _) if info.codec_id == "adpcm_ms" ||
      info.codec_id == "adpcm_ima_wav" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          info.channels,
          block_align=demux.format.block_align,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(error) => raise DecodeError(error)
      }
    Mov(movie, _) if info.codec_id == "adpcm_ms" ||
      info.codec_id == "adpcm_ima_wav" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          info.channels,
          block_align=movie.tracks[index].bytes_per_frame.reinterpret_as_int(),
          bits_per_coded_sample=movie.tracks[index].bits_per_sample.reinterpret_as_int(),
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    Avi(demux, _) => avi_open_audio_decoder(demux, index, info)
    Mkv(mh) if index >= 0 && index < mh.tracks.length() =>
      playback_mkv_audio_decoder(mh.tracks[index], info)
    _ => AudioDecoder::open(info)
  }
}

///|
fn playback_wma_frame(
  samples : Array[Array[Double]],
  delay : Ref[Int32],
  rate : Int32,
  pts : Int64?,
) -> AudioFrame? {
  guard samples.get(0) is Some(first) else { return None }
  let skip = first.length().min(delay.val)
  delay.val -= skip
  guard first.length() > skip else { return None }
  let samples = if skip == 0 {
    samples
  } else {
    samples.map(ch => ch[skip:].to_owned())
  }
  Some({ samples, nb_samples: first.length() - skip, sample_rate: rate, pts, })
}

///|
/// One WMA Pro packet holds several frames: step the decoder until the
/// packet is used up. A packet the decoder drops (broken, or shorter than
/// `block_align` at the end of a file) yields no frame, as in the C.
fn playback_wmapro_frames(
  dec : @libavcodec.WmaProDecoder,
  data : Bytes,
  rate : Int32,
  pts : Int64?,
) -> Array[AudioFrame] raise MediaError {
  let frames : Array[AudioFrame] = []
  let mut pos = 0
  while pos < data.length() {
    let (used, frame) = match dec.decode_packet(data[pos:].to_owned()) {
      Ok(v) => v
      Err(e) => raise DecodeError(e)
    }
    match frame {
      Some(rows) =>
        frames.push({
          samples: rows,
          nb_samples: rows[0].length(),
          sample_rate: rate,
          pts,
        })
      None => ()
    }
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
fn playback_wmalossless_frames(
  dec : @libavcodec.WmaLosslessDecoder,
  data : Bytes,
  rate : Int32,
  pts : Int64,
) -> Array[AudioFrame] raise MediaError {
  let frames : Array[AudioFrame] = []
  let mut pos = 0
  while pos < data.length() {
    let (used, frame) = match dec.decode_packet(data[pos:].to_owned()) {
      Ok(v) => v
      Err(e) => raise DecodeError(e)
    }
    let mut produced = false
    match frame {
      Some(out) => {
        produced = true
        let scale = if out.bits <= 16 { 32768.0 } else { 2147483648.0 }
        frames.push(
          playback_integer_audio_frame(
            out.samples,
            out.channels,
            rate,
            scale,
            pts,
          ),
        )
      }
      None => ()
    }
    if used == 0 && produced {
      continue
    }
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
/// A WMA Voice packet holds up to a few superframes, and a superframe can
/// spill over into the next packet, so the packet is fed to the decoder
/// until it is used up; each completed superframe is one 480-sample frame.
fn playback_wmavoice_frames(
  dec : @libavcodec.WmaVoiceDecoder,
  data : Bytes,
  rate : Int32,
  pts : Int64,
) -> Array[AudioFrame] raise MediaError {
  let frames : Array[AudioFrame] = []
  let mut pos = 0
  while pos < data.length() {
    // The C decoder reports errors per packet; ffmpeg drops the packet and
    // keeps decoding, so a failed packet discards only its remainder.
    let (used, frame) = match dec.decode_packet(data[pos:].to_owned()) {
      Ok(v) => v
      Err(_) => break
    }
    match frame {
      Some(samples) =>
        frames.push({
          samples: [Array::makei(samples.length(), i => samples[i].to_double())],
          nb_samples: samples.length(),
          sample_rate: rate,
          pts: Some(pts),
        })
      None => ()
    }
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
/// Drain a superframe left in the decoder's cache at EOF: the C decoder has
/// `AV_CODEC_CAP_DELAY` and completes the spanning superframe when ffmpeg
/// feeds empty packets.
fn playback_wmavoice_flush(
  dec : @libavcodec.WmaVoiceDecoder,
  rate : Int32,
) -> AudioFrame? raise MediaError {
  let mut tries = 0
  while tries < 8 {
    tries += 1
    let frame = match dec.decode_packet(b"") {
      Ok((_, frame)) => frame
      Err(_) => None
    }
    match frame {
      Some(samples) => {
        let rows = [Array::makei(samples.length(), i => samples[i].to_double())]
        return Some({
          samples: rows,
          nb_samples: samples.length(),
          sample_rate: rate,
          pts: None,
        })
      }
      None => return None
    }
  }
  None
}

///|
fn playback_siren_frames(
  dec : @libavcodec.SirenDecoder,
  data : Bytes,
  rate : Int32,
  pts : Int64,
) -> Array[AudioFrame] raise MediaError {
  let frames : Array[AudioFrame] = []
  let mut pos = 0
  let mut frame_index = 0
  let frame_bytes = dec.frame_bytes()
  while pos < data.length() &&
        (frame_bytes == 0 || pos + frame_bytes <= data.length()) {
    let (used, frame) = match dec.decode_packet(data[pos:].to_owned()) {
      Ok(value) => value
      Err(e) => raise DecodeError(e)
    }
    match frame {
      Some(samples) =>
        frames.push({
          samples: [samples],
          nb_samples: samples.length(),
          sample_rate: rate,
          pts: Some(pts + frame_index.to_int64() * 320L),
        })
      None => ()
    }
    frame_index += 1
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
/// G.723.1 frames from one packet: a WAV block or a merged Vivo packet can
/// hold several frames, each advancing 240 samples. A tail shorter than the
/// frame type its first byte declares is skipped whole (the C decoder
/// consumes it without output), matching `g723_1_decode_frame`.
fn playback_g7231_frames(
  dec : @libavcodec.G7231Decoder,
  data : Bytes,
  channels : Int32,
  rate : Int32,
  pts : Int64,
) -> Array[AudioFrame] raise MediaError {
  let frames : Array[AudioFrame] = []
  let mut pos = 0
  let mut frame_index = 0
  while pos < data.length() {
    let (used, pcm) = match dec.decode_packet(data[pos:].to_owned()) {
      Ok(value) => value
      Err(e) => raise DecodeError(e)
    }
    match pcm {
      Some(samples) =>
        frames.push(
          playback_adpcm_frame(
            samples,
            channels,
            rate,
            pts + frame_index.to_int64() * 240L,
          ),
        )
      None => break
    }
    frame_index += 1
    if used <= 0 {
      break
    }
    pos += used
  }
  frames
}

///|
fn playback_integer_audio_frame(
  pcm : Array[Int32],
  channels : Int32,
  rate : Int32,
  scale : Double,
  pts : Int64,
) -> AudioFrame {
  let nb_samples = pcm.length() / channels
  let samples = Array::makei(channels, ch => {
    Array::makei(nb_samples, i => pcm[i * channels + ch].to_double() / scale)
  })
  { samples, nb_samples, sample_rate: rate, pts: Some(pts), }
}

///|
/// The packet's timestamp as the frame's optional `pts`: the RealMedia
/// demuxer hands `av_nopts_value` for packets whose timestamp it could not
/// derive, which the public frame reports as `None`.
fn playback_optional_pts(pts : Int64) -> Int64? {
  if pts == av_nopts_value {
    None
  } else {
    Some(pts)
  }
}

///|
/// One ADPCM frame: the decoders' interleaved s16 values as one float row
/// per channel.
fn playback_adpcm_frame(
  samples : Array[Int32],
  channels : Int32,
  rate : Int32,
  pts : Int64,
) -> AudioFrame {
  let nb = if channels > 0 { samples.length() / channels } else { 0 }
  let rows = Array::makei(channels, c => {
    Array::makei(nb, i => samples[i * channels + c].to_double() / 32768.0)
  })
  { samples: rows, nb_samples: nb, sample_rate: rate, pts: Some(pts), }
}

///|
/// Decode one packet. `Ok(None)` means the packet produced no frame.
pub fn AudioDecoder::decode(
  self : AudioDecoder,
  pkt : MediaPacket,
) -> AudioFrame? raise MediaError {
  match self.dec {
    Musepack8(dec) => {
      let pcm = match dec.decode_packet(pkt.data) {
        Ok(pcm) => pcm
        Err(e) => raise DecodeError(e)
      }
      let samples = pcm.map(ch => ch.map(sample => sample.to_double() / 32768.0))
      Some({
        samples,
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Musepack7(dec) => {
      let pcm = match dec.decode_packet(pkt.data) {
        Ok(pcm) => pcm
        Err(e) => raise DecodeError(e)
      }
      let samples = pcm.map(ch => ch.map(sample => sample.to_double() / 32768.0))
      Some({
        samples,
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Aac(dec) => {
      let out = match dec.decode_frame(aac_strip_adts(pkt.data)) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      if out.length() == 0 {
        return None
      }
      // `AacPcm.samples` is one flat channel array per element (an SCE is
      // one channel, a CPE arrives as two elements), so the facade's frame
      // channels are the elements in order.
      let channels : Array[Array[Double]] = []
      let mut nb = 0
      for element in out {
        channels.push(element.samples)
        nb = element.samples.length()
      }
      Some({
        samples: channels,
        nb_samples: nb,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Opus(dec) | TsOpus(dec) => {
      let (data, start, end) = if self.dec is TsOpus(_) {
        let control = match ts_opus_control(pkt.data[:]) {
          Ok(v) => v
          Err(e) => raise DecodeError(e)
        }
        (
          pkt.data[control.payload_start:control.payload_end].to_owned(),
          control.trim_start,
          control.trim_end,
        )
      } else {
        (pkt.data, 0, 0)
      }
      let (pcm, n) = match dec.decode_packet(Some(data)) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let stop = n - end
      if start >= stop {
        return None
      }
      let channels : Array[Array[Double]] = []
      for ch = 0; ch < pcm.length(); ch = ch + 1 {
        let row : Array[Double] = []
        for i = start; i < stop; i = i + 1 {
          row.push(pcm[ch][i].to_double())
        }
        channels.push(row)
      }
      Some({
        samples: channels,
        nb_samples: stop - start,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Vorbis(dec, first) => {
      let samples = match dec.decode_packet_native(pkt.data) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      let nb_samples = samples[0].length()
      if first.val < 0 {
        first.val = nb_samples
        return None
      }
      Some({
        samples,
        nb_samples,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Flac(streaminfo) => {
      let out = match @libavcodec.flac_decode_packet(streaminfo, pkt.data) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      let scale = if out.bits <= 16 { 32768.0 } else { 2147483648.0 }
      Some(
        playback_integer_audio_frame(
          out.samples,
          out.channels,
          out.sample_rate,
          scale,
          pkt.pts,
        ),
      )
    }
    DolbyAc3(dec) =>
      match dec.decode_frame(pkt.data) {
        Ok(out) =>
          Some({
            samples: out.samples,
            nb_samples: out.samples[0].length(),
            sample_rate: out.sample_rate,
            pts: Some(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    Dts(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(Some(out)) =>
          Some(
            playback_integer_audio_frame(
              out.samples,
              out.channels,
              out.sample_rate,
              2147483648.0,
              pkt.pts,
            ),
          )
        Ok(None) => None
        Err(e) => raise DecodeError(e)
      }
    Mlp(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(Some(out)) => {
          let scale = if out.bits <= 16 { 32768.0 } else { 2147483648.0 }
          Some(
            playback_integer_audio_frame(
              out.samples,
              out.channels,
              out.sample_rate,
              scale,
              pkt.pts,
            ),
          )
        }
        Ok(None) => None
        Err(e) => raise DecodeError(e)
      }
    Wma(dec, delay) =>
      match dec.decode_packet(pkt.data) {
        Ok(samples) =>
          playback_wma_frame(samples, delay, self.sample_rate, Some(pkt.pts))
        Err(e) => raise DecodeError(e)
      }
    // A packet holds several frames: decode it whole and return the first;
    // the rest follow from the queue.
    WmaPro(dec, pending) => {
      if pending.val.length() == 0 {
        pending.val = playback_wmapro_frames(
          dec,
          pkt.data,
          self.sample_rate,
          Some(pkt.pts),
        )
      }
      if pending.val.length() == 0 {
        None
      } else {
        let first = pending.val[0]
        pending.val = pending.val[1:].to_owned()
        Some(first)
      }
    }
    WmaLossless(dec, pending) => {
      if pending.val.length() == 0 {
        pending.val = playback_wmalossless_frames(
          dec,
          pkt.data,
          self.sample_rate,
          pkt.pts,
        )
      }
      if pending.val.length() == 0 {
        None
      } else {
        let first = pending.val[0]
        pending.val = pending.val[1:].to_owned()
        Some(first)
      }
    }
    WmaVoice(dec, pending) => {
      if pending.val.length() == 0 {
        pending.val = playback_wmavoice_frames(
          dec,
          pkt.data,
          self.sample_rate,
          pkt.pts,
        )
      }
      if pending.val.length() == 0 {
        None
      } else {
        let first = pending.val[0]
        pending.val = pending.val[1:].to_owned()
        Some(first)
      }
    }
    Siren(dec, pending) => {
      if pending.val.length() == 0 {
        pending.val = playback_siren_frames(
          dec,
          pkt.data,
          self.sample_rate,
          pkt.pts,
        )
      }
      if pending.val.length() == 0 {
        None
      } else {
        let first = pending.val[0]
        pending.val = pending.val[1:].to_owned()
        Some(first)
      }
    }
    G7231(dec, pending) => {
      if pending.val.length() == 0 {
        pending.val = playback_g7231_frames(
          dec,
          pkt.data,
          self.channels,
          self.sample_rate,
          pkt.pts,
        )
      }
      if pending.val.length() == 0 {
        None
      } else {
        let first = pending.val[0]
        pending.val = pending.val[1:].to_owned()
        Some(first)
      }
    }
    MonkeyAudio(dec) => {
      let samples = Array::makei(self.channels, _ => [])
      let mut nb_samples = 0
      for ;; {
        let chunk = match dec.decode_frame(pkt.data) {
          Ok(chunk) => chunk
          Err(e) => raise DecodeError(e)
        }
        let frame = chunk.frame
        let (center, scale) = match frame.bps {
          8 => (128, 128.0)
          16 => (0, 32768.0)
          _ => (0, 2147483648.0)
        }
        for ch, row in samples {
          for i in 0..<frame.nb_samples {
            row.push(
              (frame.samples[i * self.channels + ch] - center).to_double() /
              scale,
            )
          }
        }
        nb_samples += frame.nb_samples
        if chunk.packet_done {
          break
        }
      }
      Some({
        samples,
        nb_samples,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Cook(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(Some(frame)) =>
          Some({
            samples: frame.samples.map(row => {
              Array::makei(row.length(), i => row[i])
            }),
            nb_samples: frame.samples[0].length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        // The decoder's two warm-up packets, or one shorter than
        // `block_align`.
        Ok(None) => None
        Err(e) => raise DecodeError(e)
      }
    Sipr(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(pcm) =>
          Some({
            samples: [pcm],
            nb_samples: pcm.length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    Nellymoser(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(pcm) =>
          Some({
            samples: [pcm],
            nb_samples: pcm.length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    Speex(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(rows) =>
          Some({
            samples: rows,
            nb_samples: rows[0].length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    RealAudio144(dec) => {
      // The C decoder consumes a packet 20 bytes at a time and refuses only
      // a trailing partial frame (`Frame too small`) - after the complete
      // frames went out - and fftools logs that and carries on. The last
      // packet of a truncated file arrives this way, flagged corrupt by the
      // demuxer: decode its whole frames and drop the remainder; a packet
      // without a whole frame yields none.
      let whole = pkt.data.length() - pkt.data.length() % 20
      if whole == 0 {
        return None
      }
      let pcm = match dec.decode_packet(pkt.data[:whole].to_owned()) {
        Ok(pcm) => pcm
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: [pcm.map(sample => sample.to_double() / 32768.0)],
        nb_samples: pcm.length(),
        sample_rate: self.sample_rate,
        pts: playback_optional_pts(pkt.pts),
      })
    }
    RealAudio288(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(pcm) =>
          Some({
            samples: [pcm],
            nb_samples: pcm.length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    AmrNb(dec) =>
      match dec.decode_frame(pkt.data) {
        Ok(pcm) =>
          Some({
            samples: [pcm],
            nb_samples: pcm.length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    AmrWb(dec) =>
      match dec.decode_frame(pkt.data) {
        Ok(pcm) =>
          Some({
            samples: [pcm],
            nb_samples: pcm.length(),
            sample_rate: self.sample_rate,
            pts: playback_optional_pts(pkt.pts),
          })
        Err(e) => raise DecodeError(e)
      }
    Adpcm(dec) =>
      match dec.decode_block(pkt.data) {
        Ok(audio) =>
          Some(
            playback_adpcm_frame(
              audio.samples,
              audio.channels,
              self.sample_rate,
              pkt.pts,
            ),
          )
        Err(e) => raise DecodeError(e)
      }
    Snd1 => {
      let pcm = match @libavcodec.decode_ws_snd1(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(playback_adpcm_frame(pcm, 1, self.sample_rate, pkt.pts))
    }
    AiffDpcm(dec) => {
      let samples = match dec.decode_packet(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(
        playback_adpcm_frame(samples, self.channels, self.sample_rate, pkt.pts),
      )
    }
    AdpcmSwf => {
      let samples = match
        @libavcodec.decode_swf_adpcm(pkt.data, self.channels) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(
        playback_adpcm_frame(samples, self.channels, self.sample_rate, pkt.pts),
      )
    }
    AdpcmImaQt(dec) => {
      // one 34-byte block per channel per frame
      let block = 34 * self.channels
      if pkt.data.length() < block {
        raise DecodeError("adpcm: truncated IMA QuickTime block")
      }
      match dec.decode_block(pkt.data[:block].to_owned()) {
        Ok(samples) =>
          Some(
            playback_adpcm_frame(
              samples,
              self.channels,
              self.sample_rate,
              pkt.pts,
            ),
          )
        Err(e) => raise DecodeError(e)
      }
    }
    Alac(dec) => {
      let pcm = match dec.decode_frame(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let scale = if pcm.bits == 16 { 32768.0 } else { 2147483648.0 }
      Some(
        playback_integer_audio_frame(
          pcm.samples,
          pcm.channels,
          self.sample_rate,
          scale,
          pkt.pts,
        ),
      )
    }
    G711(alaw) => {
      let pcm = if alaw {
        @libavcodec.pcm_alaw_decode(pkt.data)
      } else {
        @libavcodec.pcm_mulaw_decode(pkt.data)
      }
      Some(
        playback_integer_audio_frame(
          pcm,
          self.channels,
          self.sample_rate,
          32768.0,
          pkt.pts,
        ),
      )
    }
    NativeTak(decoder) => {
      let pcm = match decoder.decode_frame(pkt.data) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      Some(
        playback_integer_audio_frame(
          pcm.samples,
          pcm.channels,
          pcm.sample_rate,
          32768.0,
          pkt.pts,
        ),
      )
    }
    NativeTta(header) => {
      let pcm = match header.decode_frame(pkt.data, pkt.pts) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let scale = match pcm.bits {
        8 => 128.0
        16 => 32768.0
        _ => 2147483648.0
      }
      Some(
        playback_integer_audio_frame(
          pcm.samples,
          pcm.channels,
          pcm.sample_rate,
          scale,
          pkt.pts,
        ),
      )
    }
    Atrac1(dec) => {
      let rows = match dec.decode_frame(pkt.data) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: rows,
        nb_samples: rows[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Atrac3(dec) => {
      let rows = match dec.decode_frame(pkt.data) {
        Ok(value) => value
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: rows,
        nb_samples: rows[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Dsd(_) | Dst(_) => {
      let decoded = match self.dec {
        Dsd(dec) => dec.decode_packet(pkt.data)
        Dst(dec) => dec.decode_packet(pkt.data)
        _ => abort("unreachable DSD decoder")
      }
      let samples = match decoded {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples,
        nb_samples: samples[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Sbc(dec) => {
      let pcm = match dec.decode_frame(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: pcm.map(row => row.map(v => v.to_double() / 32768.0)),
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Mace(dec) => {
      let pcm = match dec.decode_packet(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    Gsm(dec, wav49) => {
      let pcm = match dec.decode_packet(pkt.data, wav49~) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(playback_adpcm_frame(pcm, 1, self.sample_rate, pkt.pts))
    }
    ImaAlp(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    ArgoAdpcm(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    SolDpcm(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    DerfWady(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    GremlinDpcm(dec) =>
      Some(
        playback_adpcm_frame(
          dec.decode(pkt.data[:]),
          self.channels,
          self.sample_rate,
          pkt.pts,
        ),
      )
    XanDpcm => {
      let pcm = match @libavcodec.decode_xan_dpcm(pkt.data[:], self.channels) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    PsxAdpcm(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    RsdDsp(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    ThpAdpcm(dec) => {
      let pcm = match dec.decode_planar(pkt.data[:]) {
        Ok(planes) => planes
        Err(error) => raise DecodeError(error)
      }
      Some({
        samples: pcm.map(row => row.map(v => v.to_double() / 32768.0)),
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Afc(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    ImaIss => {
      let pcm = match @libavcodec.decode_ima_iss(pkt.data, self.channels) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    ImaSmjpeg => {
      let pcm = match
        @libavcodec.decode_ima_smjpeg(pkt.data[:], self.channels) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    ImaRad => {
      let pcm = match @libavcodec.decode_ima_rad(pkt.data, self.channels) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    CunningIma(dec) => {
      let pcm = match dec.decode(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    RoqDpcm => {
      let pcm = match @libavcodec.decode_roq_dpcm(pkt.data[:], self.channels) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    Aptx(dec) => {
      let pcm = match dec.decode_packet(pkt.data[:]) {
        Ok(audio) => audio.samples
        Err(error) => raise DecodeError(error)
      }
      Some(
        playback_integer_audio_frame(
          pcm,
          2,
          self.sample_rate,
          2147483648.0,
          pkt.pts,
        ),
      )
    }
    Dfpwm(dec) => {
      let pcm = dec.decode(pkt.data[:])
      Some({
        samples: [
          Array::makei(pcm.length(), i => {
            (pcm[i].to_int() - 128).to_double() / 128.0
          }),
        ],
        nb_samples: pcm.length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    G722(dec) =>
      Some(
        playback_adpcm_frame(dec.decode(pkt.data), 1, self.sample_rate, pkt.pts),
      )
    S302m => {
      let (header, pcm) = match @libavcodec.decode_s302m_pcm(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(
        playback_integer_audio_frame(
          pcm,
          header.channels,
          header.sample_rate,
          2147483648.0,
          pkt.pts,
        ),
      )
    }
    BlurayLpcm => {
      let (header, pcm) = match @libavcodec.decode_bluray_lpcm(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let scale = if header.bits == 16 { 32768.0 } else { 8388608.0 }
      Some(
        playback_integer_audio_frame(
          pcm,
          header.channels,
          header.sample_rate,
          scale,
          pkt.pts,
        ),
      )
    }
    PcmDvd(dec) => {
      let (ch, sr, bits, pcm) = match dec.decode_packet(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      if pcm.is_empty() {
        return None
      }
      let scale = if bits == 16 { 32768.0 } else { 2147483648.0 }
      Some(playback_integer_audio_frame(pcm, ch, sr, scale, pkt.pts))
    }
    WavPack => Some(playback_decode_wavpack_packet(pkt.data, pkt.pts))
    Shorten => {
      let out = match
        @libavcodec.ff_shorten_decode(pkt.data, allow_truncated=true) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let count = out.samples.length() / out.channels
      let (center, scale) = if out.bits == 8 {
        (128, 128.0)
      } else {
        (0, 32768.0)
      }
      let samples = Array::makei(out.channels, ch => {
        Array::makei(count, i => {
          (out.samples[i * out.channels + ch] - center).to_double() / scale
        })
      })
      Some({
        samples,
        nb_samples: count,
        sample_rate: out.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Qoa => {
      let (header, pcm) = match @libavcodec.decode_qoa_frame(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(
        playback_integer_audio_frame(
          pcm,
          header.channels,
          header.sample_rate,
          32768.0,
          pkt.pts,
        ),
      )
    }
    Svx(codec) => {
      let decoded = if codec == "pcm_s16be_planar" {
        @libavcodec.decode_pcm_s16be_planar(self.channels, pkt.data)
      } else if codec == "pcm_s16le_planar" {
        @libavcodec.decode_pcm_s16le_planar(self.channels, pkt.data)
      } else {
        @libavcodec.decode_svx_body(codec, self.channels, pkt.data)
      }
      let pcm = match decoded {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: pcm.map(row => row.map(v => v.to_double() / 32768.0)),
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    Sbpro(dec) => {
      let pcm = match dec.decode_packet(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some(playback_adpcm_frame(pcm, self.channels, self.sample_rate, pkt.pts))
    }
    Adx(dec) => {
      let pcm = match dec.decode_packet(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      Some({
        samples: pcm.map(row => row.map(v => v.to_double() / 32768.0)),
        nb_samples: pcm[0].length(),
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    G726(dec) =>
      Some(
        playback_integer_audio_frame(
          dec.decode(pkt.data),
          1,
          self.sample_rate,
          32768.0,
          pkt.pts,
        ),
      )
    Pcm(_, _)
    | PcmUnsigned8
    | PcmUnsigned16(_)
    | PcmUnsigned24(_)
    | PcmUnsigned32(_)
    | PcmFloat(_, _) => {
      let (little_endian, bytes_per_sample, encoding) = match self.dec {
        Pcm(le, width) => (le, width, SignedPcm)
        PcmFloat(le, width) => (le, width, FloatPcm)
        PcmUnsigned16(le) => (le, 2, UnsignedPcm)
        PcmUnsigned24(le) => (le, 3, UnsignedPcm)
        PcmUnsigned32(le) => (le, 4, UnsignedPcm)
        _ => (false, 1, UnsignedPcm)
      }
      let frame_bytes = self.channels * bytes_per_sample
      if pkt.data.length() < frame_bytes {
        return None
      }
      let nb = pkt.data.length() / frame_bytes
      let pad_bits = 64 - bytes_per_sample * 8
      let scale = if bytes_per_sample == 8 {
        9223372036854775808.0
      } else {
        (1L << (63 - pad_bits)).to_double()
      }
      let channels : Array[Array[Double]] = []
      for ch in 0..<self.channels {
        let row : Array[Double] = Array::make(nb, 0.0)
        for i in 0..<nb {
          let base = (i * self.channels + ch) * bytes_per_sample
          let raw = for j in 0..<bytes_per_sample; raw = 0L {
            let index = if little_endian { bytes_per_sample - 1 - j } else { j }
            continue (raw << 8) | pkt.data[base + index].to_int().to_int64()
          } nobreak {
            raw
          }
          row[i] = match encoding {
            SignedPcm => (raw << pad_bits >> pad_bits).to_double() / scale
            UnsignedPcm => (raw - scale.to_int64()).to_double() / scale
            FloatPcm =>
              if bytes_per_sample == 4 {
                Float::reinterpret_from_int(raw.to_int()).to_double()
              } else {
                raw.reinterpret_as_uint64().reinterpret_as_double()
              }
          }
        }
        channels.push(row)
      }
      Some({
        samples: channels,
        nb_samples: nb,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    PcmPlanar(little_endian, bytes_per_sample) => {
      let frame_bytes = self.channels * bytes_per_sample
      if pkt.data.length() < frame_bytes {
        return None
      }
      let nb = pkt.data.length() / frame_bytes
      let pad_bits = 64 - bytes_per_sample * 8
      let scale = (1L << (63 - pad_bits)).to_double()
      let channels : Array[Array[Double]] = []
      for ch in 0..<self.channels {
        let row : Array[Double] = Array::make(nb, 0.0)
        for i in 0..<nb {
          let base = (ch * nb + i) * bytes_per_sample
          let raw = for j in 0..<bytes_per_sample; raw = 0L {
            let index = if little_endian { bytes_per_sample - 1 - j } else { j }
            continue (raw << 8) | pkt.data[base + index].to_int().to_int64()
          } nobreak {
            raw
          }
          row[i] = (raw << pad_bits >> pad_bits).to_double() / scale
        }
        channels.push(row)
      }
      Some({
        samples: channels,
        nb_samples: nb,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
    PcmDaud => {
      let pcm = match @libavcodec.decode_pcm_daud(pkt.data[:]) {
        Ok(samples) => samples
        Err(error) => raise DecodeError(error)
      }
      Some(
        playback_integer_audio_frame(
          pcm,
          self.channels,
          self.sample_rate,
          32768.0,
          pkt.pts,
        ),
      )
    }
    Mp3(dec) => {
      let out = match dec.decode_frame(pkt.data) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let ch = out.channels
      if ch <= 0 || out.samples.length() == 0 {
        return None
      }
      // `Mp3Pcm.samples` is interleaved (the same layout `pcm_bytes` packs).
      let nb = out.samples.length() / ch
      let channels : Array[Array[Double]] = []
      for c = 0; c < ch; c = c + 1 {
        let row : Array[Double] = Array::make(nb, 0.0)
        for i = 0; i < nb; i = i + 1 {
          row[i] = out.samples[i * ch + c].to_double() / 32768.0
        }
        channels.push(row)
      }
      Some({
        samples: channels,
        nb_samples: nb,
        sample_rate: self.sample_rate,
        pts: Some(pkt.pts),
      })
    }
  }
}

///|
/// Decode every frame a packet carries. One packet can hold several access
/// units (RAW AAC in WAV is demuxed as one blob; the C's decoder consumes
/// concatenated frames from a single packet the same way), so the facade's
/// bulk decode goes through here; `decode` stays the one-frame contract.
pub fn AudioDecoder::decode_all(
  self : AudioDecoder,
  pkt : MediaPacket,
) -> Array[AudioFrame] raise MediaError {
  match self.dec {
    Aac(dec) => {
      let frames : Array[AudioFrame] = []
      // In-band ADTS headers are the decoder's own sniff in C
      // (`aac_decode_frame_int`); the port does it at the facade. Strip
      // before slicing so `consumed` and `rest` share one coordinate system.
      let mut rest = aac_strip_adts(pkt.data)
      while rest.length() > 0 {
        let out = match dec.decode_frame_with_consumed(rest) {
          Ok(v) => v
          Err(e) => raise DecodeError(e)
        }
        let (elements, consumed) = out
        if consumed <= 0 || elements.length() == 0 {
          break
        }
        // `AacPcm.samples` is one flat channel array per element (an SCE is
        // one channel, a CPE arrives as two elements).
        let channels : Array[Array[Double]] = []
        let mut nb = 0
        for element in elements {
          channels.push(element.samples)
          nb = element.samples.length()
        }
        frames.push({
          samples: channels,
          nb_samples: nb,
          sample_rate: self.sample_rate,
          pts: Some(pkt.pts),
        })
        rest = rest[consumed:rest.length()].to_owned()
      }
      frames
    }
    WmaPro(dec, _) =>
      playback_wmapro_frames(dec, pkt.data, self.sample_rate, Some(pkt.pts))
    WmaLossless(dec, _) =>
      playback_wmalossless_frames(dec, pkt.data, self.sample_rate, pkt.pts)
    WmaVoice(dec, _) =>
      playback_wmavoice_frames(dec, pkt.data, self.sample_rate, pkt.pts)
    Siren(dec, _) =>
      playback_siren_frames(dec, pkt.data, self.sample_rate, pkt.pts)
    G7231(dec, _) =>
      playback_g7231_frames(
        dec,
        pkt.data,
        self.channels,
        self.sample_rate,
        pkt.pts,
      )
    Mlp(_) | Wma(_, _) => {
      let frames = []
      let mut pos = 0
      while pos < pkt.data.length() {
        let size = match self.dec {
          Wma(dec, _) => dec.block_align
          _ => @libavcodec.mlp_access_unit_size(pkt.data[pos:])
        }
        if size < 4 || size > pkt.data.length() - pos {
          raise DecodeError("invalid audio access unit length at \{pos}")
        }
        let data = pkt.data[pos:pos + size].to_owned()
        if self.decode({ ..pkt, data, }) is Some(frame) {
          frames.push(frame)
        }
        pos += size
      }
      frames
    }
    // A packet holds as many blocks as its block size allows; a block that
    // fails after the first one ends the packet silently (a truncated tail
    // past the last complete block, which the C logs and drops as well).
    Adpcm(dec) => {
      let frames = []
      let mut rest = pkt.data
      let mut first = true
      while rest.length() > 0 {
        match dec.decode_block(rest) {
          Ok(audio) => {
            frames.push(
              playback_adpcm_frame(
                audio.samples,
                audio.channels,
                self.sample_rate,
                pkt.pts,
              ),
            )
            rest = rest[dec.packet_consumed(rest.length()):].to_owned()
          }
          Err(e) => if first { raise DecodeError(e) } else { break }
        }
        first = false
      }
      frames
    }
    AdpcmImaQt(dec) => {
      let frames = []
      let block = 34 * self.channels
      let mut rest = pkt.data
      let mut first = true
      while rest.length() >= block {
        match dec.decode_block(rest[:block].to_owned()) {
          Ok(samples) => {
            frames.push(
              playback_adpcm_frame(
                samples,
                self.channels,
                self.sample_rate,
                pkt.pts,
              ),
            )
            rest = rest[block:].to_owned()
          }
          Err(e) => if first { raise DecodeError(e) } else { break }
        }
        first = false
      }
      frames
    }
    _ =>
      match self.decode(pkt) {
        Some(f) => [f]
        None => []
      }
  }
}

///|
fn playback_wmalossless_flush(
  dec : @libavcodec.WmaLosslessDecoder,
  rate : Int32,
) -> AudioFrame? raise MediaError {
  let frames = match dec.flush() {
    Ok(v) => v
    Err(e) => raise DecodeError(e)
  }
  guard frames.get(0) is Some(first) else { return None }
  let rows = Array::makei(first.channels, _ => [])
  let mut nb_samples = 0
  for frame in frames {
    let scale = if frame.bits <= 16 { 32768.0 } else { 2147483648.0 }
    let frame_len = frame.samples.length() / frame.channels
    for ch in 0..<frame.channels {
      for i in 0..<frame_len {
        rows[ch].push(
          frame.samples[i * frame.channels + ch].to_double() / scale,
        )
      }
    }
    nb_samples += frame_len
  }
  Some({ samples: rows, nb_samples, sample_rate: rate, pts: None, })
}

///|
/// Drain a buffered final audio frame at EOF. Call once after the last packet.
pub fn AudioDecoder::flush(self : AudioDecoder) -> AudioFrame? raise MediaError {
  match self.dec {
    Wma(dec, delay) =>
      match dec.decode_flush() {
        Ok(samples) =>
          playback_wma_frame(samples, delay, self.sample_rate, None)
        Err(e) => raise DecodeError(e)
      }
    WmaLossless(dec, _) => playback_wmalossless_flush(dec, self.sample_rate)
    WmaVoice(dec, _) => playback_wmavoice_flush(dec, self.sample_rate)
    // WMA Pro has no end-of-stream frame to drain here: the decoder can
    // emit the last half frame (`WmaProDecoder::flush`), but the C codec
    // lacks AV_CODEC_CAP_DELAY, so fftools never asks for it.
    _ => None
  }
}

///|
/// The container's total duration in seconds, when it declares one:
/// MP4 `mdhd`/`mvhd` rescaled through the movie timescale, Matroska's Info
/// Duration in time-scale units, Ogg Opus's last granule minus pre-skip over
/// 48 kHz, WAV's sample count over the rate. `None` when the container
/// carries no duration.
pub fn MediaFile::duration_seconds(self : MediaFile) -> Double? {
  match self.source {
    Concat(demux) => demux.duration_seconds()
    StillImage(_) | Ico(_) | MpegPs(_, _) | RawMpegVideo(_) => None
    ImageSeq(_, images) => Some(images.length().to_double() / 25.0)
    RawVideo(_, _, _, num, den, frames) =>
      if num > 0 {
        Some(frames.length().to_double() * den.to_double() / num.to_double())
      } else {
        None
      }
    GifPackets(_, _, duration) => Some(duration.to_double() / 100.0)
    TextSubs(cues) =>
      if cues.length() > 0 {
        let last = cues[cues.length() - 1]
        Some(last.end_ms().to_double() / 1000.0)
      } else {
        None
      }
    AsfAudio(demux) =>
      if demux.play_duration > 0L {
        Some(demux.play_duration.to_double() / 1000.0)
      } else {
        None
      }
    Avi(demux, _) => {
      let mut best = 0.0
      for track in demux.tracks {
        if track.scale > 0U && track.rate > 0U && track.nb_frames > 0U {
          let sec = track.nb_frames.to_double() *
            track.scale.to_double() /
            track.rate.to_double()
          if sec > best {
            best = sec
          }
        }
      }
      if best > 0.0 {
        Some(best)
      } else {
        None
      }
    }
    Wv(demux, _) =>
      if demux.total_samples > 0L && demux.sample_rate > 0 {
        Some(demux.total_samples.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Nut(demux, _) =>
      if demux.duration_us > 0L {
        Some(demux.duration_us.to_double() / 1000000.0)
      } else {
        None
      }
    RawMlp(demux, _) =>
      if demux.sample_rate > 0 && demux.access_unit_samples > 0 {
        Some(
          (demux.packets.length().to_int64() *
          demux.access_unit_samples.to_int64()).to_double() /
          demux.sample_rate.to_double(),
        )
      } else {
        None
      }
    RawShorten(_, _) => None
    Xwma(demux, _) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Oma(demux, _) =>
      if demux.sample_rate > 0 && !demux.packets.is_empty() {
        let last = demux.packets[demux.packets.length() - 1]
        let total = last.pts + last.duration
        if total > 0L {
          Some(total.to_double() / demux.sample_rate.to_double())
        } else {
          None
        }
      } else {
        None
      }
    RawAea(track, _) => {
      guard !track.frames.is_empty() else { None }
      let last = track.frames[track.frames.length() - 1]
      let total = last.pts.to_int() + last.duration
      let samples = (total.to_int64() + 1L).to_int()
      Some(samples.to_double() / 44100.0)
    }
    Brstm(demux) =>
      if demux.sample_rate > 0 && demux.total_samples > 0L {
        Some(demux.total_samples.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Fsb(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Msf(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Vag(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Dtshd(demux, _) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Swf(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Sds(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Mxf(demux, _) => Some(demux.duration_seconds())
    Ivf(demux) => demux.duration_seconds()
    Gxf(demux) => {
      let mut max_dur = 0L
      for st in demux.streams {
        if st.duration > max_dur {
          max_dur = st.duration
        }
      }
      if max_dur > 0L && demux.time_base_num > 0 && demux.time_base_den > 0 {
        Some(
          max_dur.to_double() *
          demux.time_base_num.to_double() /
          demux.time_base_den.to_double(),
        )
      } else {
        None
      }
    }
    Lxf(demux) =>
      if demux.duration > 0L && demux.video_tb_num > 0 && demux.video_tb_den > 0 {
        Some(
          demux.duration.to_double() *
          demux.video_tb_num.to_double() /
          demux.video_tb_den.to_double(),
        )
      } else {
        None
      }
    Genh(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Aix(demux) => {
      let mut best : Double? = None
      for st in demux.streams {
        if st.sample_rate > 0 {
          let mut tot = 0L
          for p in demux.packets {
            if p.stream_index == st.index {
              tot += p.duration
            }
          }
          if tot > 0L {
            let secs = tot.to_double() / st.sample_rate.to_double()
            match best {
              Some(prev) => if secs > prev { best = Some(secs) }
              None => best = Some(secs)
            }
          }
        }
      }
      best
    }
    PsxContainer(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Aax(demux) =>
      if demux.sample_rate > 0 && !demux.packets.is_empty() {
        Some(
          (demux.packets.length().to_int64() * 32L).to_double() /
          demux.sample_rate.to_double(),
        )
      } else {
        None
      }
    Scd(demux) => {
      let mut best : Double? = None
      for t in demux.tracks {
        if t.codec == "pcm_s16be" && t.sample_rate > 0 && t.channels > 0 {
          let secs = (t.length / (t.channels * 2)).to_double() /
            t.sample_rate.to_double()
          match best {
            Some(prev) => if secs > prev { best = Some(secs) }
            None => best = Some(secs)
          }
        }
      }
      best
    }
    Thp(demux) => {
      let mut best : Double? = None
      for st in demux.streams {
        if st.media_type == Audio && st.sample_rate > 0 && st.duration > 0L {
          best = Some(st.duration.to_double() / st.sample_rate.to_double())
        }
      }
      match best {
        Some(_) => best
        None =>
          if demux.fps > 0.0 && !demux.streams.is_empty() {
            Some(demux.streams[0].duration.to_double() / demux.fps)
          } else {
            None
          }
      }
    }
    ThpAudio(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    SimpleAudio(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Aa(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    Nuv(demux) => {
      let mut last_ms = 0L
      for p in demux.packets {
        if p.pts > last_ms {
          last_ms = p.pts
        }
      }
      if last_ms > 0L {
        Some(last_ms.to_double() / 1000.0)
      } else {
        None
      }
    }
    Mv(demux) => {
      let mut best : Double? = None
      for st in demux.streams {
        if st.media_type == Audio && st.sample_rate > 0 {
          let mut tot = 0L
          let bps = if st.codec == "pcm_s8" { 1 } else { 2 }
          for p in demux.packets {
            if p.stream_index == st.index && st.channels > 0 {
              tot += (p.data.length() / (st.channels * bps)).to_int64()
            }
          }
          if tot > 0L {
            best = Some(tot.to_double() / st.sample_rate.to_double())
          }
        }
      }
      best
    }
    WsVqa(demux) => {
      let mut best : Double? = None
      for st in demux.streams {
        if st.media_type == Audio && st.sample_rate > 0 {
          let mut tot = 0L
          for p in demux.packets {
            if p.stream_index == st.index {
              tot += p.duration
            }
          }
          if tot > 0L {
            best = Some(tot.to_double() / st.sample_rate.to_double())
          }
        }
      }
      best
    }
    Siff(demux) => {
      let mut best : Double? = None
      for st in demux.streams {
        if st.media_type == Audio && st.sample_rate > 0 {
          let mut tot = 0L
          for p in demux.packets {
            if p.stream_index == st.index {
              tot += p.data.length().to_int64()
            }
          }
          if tot > 0L {
            best = Some(tot.to_double() / st.sample_rate.to_double())
          }
        }
      }
      best
    }
    ConsoleAudio(demux) =>
      if demux.sample_rate > 0 && demux.duration > 0L {
        Some(demux.duration.to_double() / demux.sample_rate.to_double())
      } else {
        None
      }
    FlvAudio(demux, _) => Some(demux.duration)
    Flv(file) => Some(file.duration)
    SmjpegAudio(track, _, duration_ms) =>
      Some(
        if duration_ms > 0L {
          duration_ms.to_double() / 1000.0
        } else {
          track.total_samples.to_double() / track.sample_rate.to_double()
        },
      )
    ProPinball(bank, _) => {
      let mut longest = 0
      for track in bank.tracks {
        longest = longest.max(track.1)
      }
      Some(longest.to_double() * 2.0 / bank.sample_rate.to_double())
    }
    RawMpegAudio(track, _, head, tail) =>
      Some(
        (track.total_samples - head.to_int64() - tail.to_int64())
        .max(0L)
        .to_double() /
        track.sample_rate.to_double(),
      )
    LoasAac(track, sample_rate, samples_per_frame) =>
      Some(
        track.frames.length().to_double() *
        samples_per_frame.to_double() /
        sample_rate.to_double(),
      )
    RawDts({ total_samples, sample_rate, .. }, _)
    | RawSpdif({ total_samples, sample_rate, .. }, _)
    | RawAdts({ total_samples, sample_rate, .. }, _, _)
    | NativeFlac({ total_samples, sample_rate, .. }, _)
    | RawGsm({ total_samples, sample_rate, .. }, _)
    | RawTelephony({ total_samples, sample_rate, .. }, _, _)
    | WestwoodAud({ total_samples, sample_rate, .. }, _)
    | RawSbc({ total_samples, sample_rate, .. }, _)
    | VivoAudio({ track: { total_samples, sample_rate, .. }, .. }, _)
    | RawAdx({ total_samples, sample_rate, .. }, _)
    | RetroAudio({ total_samples, sample_rate, .. }, _)
    | RawQoa({ total_samples, sample_rate, .. }, _)
    | DsdAudio({ total_samples, sample_rate, .. }, _)
    | RawAc3({ total_samples, sample_rate, .. }, _)
    | Amr({ total_samples, sample_rate, .. }, _) =>
      Some(total_samples.to_double() / sample_rate.to_double())
    AiffAudio(demux, _) =>
      Some(
        demux.sample_count.to_double() / demux.format.sample_rate.to_double(),
      )
    RawTak(track, _) =>
      Some(track.total_samples.to_double() / track.info.sample_rate.to_double())
    RawTta(track, _) =>
      Some(
        track.header.total_samples.to_double() /
        track.header.sample_rate.to_double(),
      )
    AuAudio({ sample_count, format: { sample_rate, .. }, .. }, _)
    | CafAudio({ sample_count, format: { sample_rate, .. }, .. }, _) =>
      Some(sample_count.to_double() / sample_rate.to_double())
    ApeAudio(demux) =>
      Some(demux.total_samples.to_double() / demux.sample_rate.to_double())
    MusepackAudio(demux) =>
      Some(
        demux.frame_count.to_double() * 1152.0 / demux.sample_rate.to_double(),
      )
    Musepack8Audio(demux) =>
      Some(demux.samples.to_double() / demux.sample_rate.to_double())
    RealMediaAudio(demux) =>
      // `rm_read_header`: the PROP chunk's duration in ms while no stream
      // declares one of its own (a stream duration resets the file's), else
      // the longest stream - the format duration `update_stream_timings`
      // derives. ffprobe may refine stream durations from the packets
      // (`estimate_timings_from_pts`); that is not reproduced.
      if demux.duration != av_nopts_value && demux.duration > 0L {
        Some(demux.duration.to_double() / 1000.0)
      } else {
        let mut longest = 0L
        for track in demux.tracks {
          if track.duration > longest {
            longest = track.duration
          }
        }
        if longest > 0L {
          Some(longest.to_double() / 1000.0)
        } else {
          None
        }
      }
    OggVorbis(demux) if demux.total_samples > 0L =>
      Some(demux.total_samples.to_double() / demux.sample_rate.to_double())
    OggFlac(demux) if demux.total_samples > 0L =>
      Some(demux.total_samples.to_double() / demux.sample_rate.to_double())
    OggSpeex(demux) if demux.total_samples > 0L =>
      Some(demux.total_samples.to_double() / demux.rate.to_double())
    OggTheora(demux) =>
      if demux.fps_num > 0 && demux.fps_den > 0 && demux.total_frames > 0L {
        Some(
          demux.total_frames.to_double() * demux.fps_den.to_double() /
          demux.fps_num.to_double(),
        )
      } else {
        None
      }
    OggAv(demux) => {
      let best : Double? = if demux.theora.fps_num > 0 &&
        demux.theora.fps_den > 0 &&
        demux.theora.total_frames > 0L {
        Some(
          demux.theora.total_frames.to_double() *
          demux.theora.fps_den.to_double() /
          demux.theora.fps_num.to_double(),
        )
      } else {
        None
      }
      let audio_sec : Double? = match demux.audio {
        PlaybackOggOpus(d) =>
          if d.packets.length() > 0 {
            let last = d.packets[d.packets.length() - 1].granule
            let samples = last - d.pre_skip.to_int64()
            if samples > 0L {
              Some(samples.to_double() / 48000.0)
            } else {
              None
            }
          } else {
            None
          }
        PlaybackOggVorbis(d) =>
          if d.total_samples > 0L && d.sample_rate > 0 {
            Some(d.total_samples.to_double() / d.sample_rate.to_double())
          } else {
            None
          }
        PlaybackOggFlac(d) =>
          if d.total_samples > 0L && d.sample_rate > 0 {
            Some(d.total_samples.to_double() / d.sample_rate.to_double())
          } else {
            None
          }
        PlaybackOggSpeex(d) =>
          if d.total_samples > 0L && d.rate > 0 {
            Some(d.total_samples.to_double() / d.rate.to_double())
          } else {
            None
          }
      }
      match (best, audio_sec) {
        (Some(a), Some(b)) => Some(if a > b { a } else { b })
        (Some(a), _) => Some(a)
        (None, b) => b
      }
    }
    OggVorbis(_) | OggFlac(_) | OggSpeex(_) => None
    Mov(movie, _) =>
      if movie.timescale != 0U && movie.duration > 0UL {
        Some(movie.duration.to_double() / movie.timescale.to_double())
      } else {
        None
      }
    RawH264(track) =>
      if track.packets.is_empty() {
        None
      } else {
        Some(track.packets.length().to_double() / 25.0)
      }
    Mkv(mh) =>
      if mh.duration > 0.0 && mh.time_scale > 0UL {
        // Info Duration is in time-scale units (ns at the default 1e6).
        Some(mh.duration * mh.time_scale.to_double() / 1.0e9)
      } else {
        None
      }
    Ts(demux, audio_frames) => {
      // Span between the first and last packet timestamp (90 kHz), like
      // ffprobe's stream duration when the container has no explicit end.
      let mut first : Int64 = ts_nopts
      let mut last : Int64 = ts_nopts
      for index, p in demux.packets {
        if ts_stream_uses_audio_index(self.streams[p.stream_index]) {
          if audio_frames.get(index) is Some(batch) {
            for frame in batch.packets {
              if first == ts_nopts || frame.pts < first {
                first = frame.pts
              }
            }
            if last == ts_nopts || batch.end_pts > last {
              last = batch.end_pts
            }
          }
          continue
        }
        let t = if p.dts != ts_nopts { p.dts } else { p.pts }
        if t == ts_nopts {
          continue
        }
        if first == ts_nopts || t < first {
          first = t
        }
        let end = if ts_pcm_packet_params(
            self.streams[p.stream_index].codec_id,
            p.payload,
          )
          is Some((rate, _, count)) {
          t +
          @libavutil.av_rescale_q(
            count.to_int64(),
            @libavutil.av_make_q(1, rate),
            @libavutil.av_make_q(1, 90000),
          )
        } else {
          t
        }
        if last == ts_nopts || end > last {
          last = end
        }
      }
      if first != ts_nopts && last > first {
        Some((last - first).to_double() / 90000.0)
      } else {
        None
      }
    }
    OggOpus(demux) => {
      let last = if demux.packets.length() > 0 {
        demux.packets[demux.packets.length() - 1].granule
      } else {
        -1L
      }
      if last >= 0L {
        let samples = last - demux.pre_skip.to_int64()
        if samples > 0L {
          Some(samples.to_double() / 48000.0)
        } else {
          None
        }
      } else {
        None
      }
    }
    Wav(demux, _) =>
      if demux.format.sample_rate > 0 && demux.sample_count > 0L {
        Some(
          demux.sample_count.to_double() / demux.format.sample_rate.to_double(),
        )
      } else {
        None
      }
  }
}

///|
/// A fully decoded audio stream: one flat sample row per channel in
/// `[-1, 1)`, plus everything a consumer needs to label it.
pub struct DecodedAudio {
  samples : Array[Array[Double]]
  sample_rate : Int32
  channels : Int32
  channel_mask : UInt32
  format_name : String
  codec_id : String
  duration_seconds : Double?
  /// Why the container's packet walk ended early (a truncated or damaged
  /// RealMedia chunk, ...); empty when the file was read to its end. The
  /// packets before the failure are complete and are all decoded, as
  /// fftools keeps the output of a damaged input.
  read_error : String
  s16_shift : Int32
}

///|
/// The demuxer error that ended the packet walk early, or `""` when the
/// container was read to its end.
pub fn DecodedAudio::read_error(self : DecodedAudio) -> String {
  self.read_error
}

///|
fn playback_append_audio(
  rows : Array[Array[Double]],
  rate : Int32,
  frame : AudioFrame,
  from : Int32,
  end? : Int32,
) -> Int32 raise MediaError {
  if rows.is_empty() {
    for channel in frame.samples {
      rows.push(channel[from:end.unwrap_or(channel.length())].to_owned())
    }
    return frame.sample_rate
  }
  guard rows.length() == frame.samples.length() && rate == frame.sample_rate else {
    raise DecodeError("decoded audio format changed within the stream")
  }
  for ch, row in rows {
    let channel = frame.samples[ch]
    for sample in channel[from:end.unwrap_or(channel.length())] {
      row.push(sample)
    }
  }
  rate
}

///|
fn mkv_audio_padding_samples(ns : Int64, rate : Int32) -> Int32 {
  @libavutil.av_rescale(ns, rate.to_int64(), 1000000000L)
  .max(-0x7fffffffL)
  .min(0x7fffffffL)
  .to_int()
}

///|
/// `next_packet` for the bulk walks (the decode engine, the packet dumps).
/// A demuxer's end-of-stream error - the packets it read before a damaged
/// chunk are complete - ends the walk with `Err(reason)` instead of raising,
/// the way fftools logs it and treats the input as ended. Only the RealMedia
/// adapter reports such an error; every other source keeps raising.
fn MediaFile::next_packet_tolerant(
  self : MediaFile,
) -> Result[MediaPacket?, String] raise MediaError {
  match self.source {
    RealMediaAudio(_) =>
      Ok(self.next_packet()) catch {
        DemuxError(e) => Err(e)
        other => raise other
      }
    _ => Ok(self.next_packet())
  }
}

///|
/// Decode the first audio stream of a container to PCM - the engine the JSON
/// CLI's `decode-audio` command and the libswresample slice build on. Files
/// without an audio stream raise `UnsupportedCodec` with the format name.
/// Raw G.722 and G.726 use the filename hint and codeword widths from
/// `MediaFile::open`.
pub fn decode_audio_file(
  data : Bytes,
  sample_budget? : Int64,
  filename~ : String = "",
  g726_bits~ : Int32 = 4,
  g722_bits~ : Int32 = 8,
  aptx_rate~ : Int32 = 48000,
  tta_verify_crc~ : Bool = false,
  fetch~ : MediaFetch? = None,
  seek_seconds~ : Double? = None,
) -> DecodedAudio raise MediaError {
  let mf = MediaFile::open(
    data,
    filename~,
    g726_bits~,
    g722_bits~,
    aptx_rate~,
    tta_verify_crc~,
    fetch=fetch,
  )
  match seek_seconds {
    Some(seconds) => {
      let target = match mf.start_time_seconds() {
        Some(start) => seconds + start
        None => seconds
      }
      if !mf.seek_audio(target) {
        raise DecodeError("audio seek is unsupported or invalid")
      }
    }
    None => ()
  }
  if mf.source is RawShorten(_, _) {
    return playback_decode_shorten(data, sample_budget)
  }
  if mf.source is RawQoa(track, _) && sample_budget is Some(limit) {
    guard track.total_samples * track.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is Wv(demux, _) && sample_budget is Some(limit) {
    if demux.total_samples > 0L {
      guard demux.total_samples * demux.channels.to_int64() <= limit else {
        raise DecodeError("decoded audio sample budget exceeded")
      }
    }
  }
  if mf.source is (RetroAudio(track, _) | WestwoodAud(track, _)) &&
    sample_budget is Some(limit) {
    guard track.total_samples * track.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is RawTelephony(track, _, _) && sample_budget is Some(limit) {
    guard track.total_samples <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is DsdAudio(track, _) && sample_budget is Some(limit) {
    guard track.total_samples * track.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is RawTak(track, _) && sample_budget is Some(limit) {
    guard track.total_samples * track.info.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is RawTta(track, _) && sample_budget is Some(limit) {
    guard track.header.total_samples * track.header.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  if mf.source is ApeAudio(demux) && sample_budget is Some(limit) {
    guard demux.total_samples * demux.channels.to_int64() <= limit else {
      raise DecodeError("decoded audio sample budget exceeded")
    }
  }
  let mut audio = -1
  for i = 0; i < mf.streams().length(); i = i + 1 {
    if audio < 0 && mf.streams()[i].media_type == MediaType::Audio {
      audio = i
    }
  }
  if audio < 0 {
    raise UnsupportedCodec("no audio stream in \{mf.format_name()}")
  }
  let dec = mf.audio_decoder(audio)
  let source_bits = match mf.source {
    AsfAudio(demux) => demux.tracks[audio].bits_per_sample
    Wav(demux, _) => demux.format.bits_per_sample
    _ => 0
  }
  let s16_shift = if mf.streams()[audio].codec_id == "wmalossless" &&
    source_bits > 16 {
    16
  } else {
    0
  }
  let rows : Array[Array[Double]] = []
  let mut rate = dec.sample_rate()
  // Encoder priming and end padding are not presentation audio; FFmpeg drops
  // them in decode.c's `discard_samples`. For MP4 the demuxer supplies
  // `skip_samples` and flags edit-list-cut packets AV_PKT_FLAG_DISCARD: a
  // discarded frame is dropped whole and consumes `skip_samples` by its own
  // length, the remainder trims the head of the next kept frame, and the
  // last packet's `discard_padding` trims the tail.
  let (mov_track, tail) = match mf.source {
    Mov(movie, _) => {
      let track = movie.tracks[audio]
      (Some(track), mov_audio_tail_discard(movie, track))
    }
    _ => (None, 0)
  }
  let mkv_audio = match mf.source {
    Mkv(mkv) => Some(mkv)
    _ => None
  }
  // Matroska stores priming in the track and signed trim in each block.
  let mut skip = match (mov_track, mkv_audio) {
    (Some(t), _) => t.skip_samples
    (_, Some(mkv)) =>
      mkv_audio_padding_samples(
        mkv.tracks[audio].codec_delay
        .min(0x7fffffffffffffffUL)
        .reinterpret_as_int64(),
        rate,
      )
    _ => 0
  }
  let mut nth = 0
  let mut decoded = 0L
  let mut read_error = ""
  let mut channel_mask = match mf.source {
    RetroAudio(track, _) if track.codec == "pcm_s24daud" => daud_channel_mask
    RetroAudio(track, _) if mf.format_name == "ast" && track.channels == 4 =>
      0x107U
    OggOpus(demux) => demux.channel_mask
    OggFlac(demux) if demux.channels > 2 =>
      flac_default_channel_mask(demux.channels)
    OggAv(demux) =>
      match demux.audio {
        PlaybackOggOpus(a) => a.channel_mask
        PlaybackOggFlac(a) =>
          if a.channels > 2 {
            flac_default_channel_mask(a.channels)
          } else {
            0U
          }
        _ => 0U
      }
    Mov(_, _) | Mkv(_) | FlvAudio(_, _) | Flv(_) if dec.dec is Flac(_) &&
      dec.channels > 2 &&
      dec.channels <= 8 => flac_default_channel_mask(dec.channels)
    CafAudio(demux, _) if demux.format.channels > 2 => demux.channel_mask
    Wav(demux, _) => demux.format.channel_mask
    Ts(_, _) if dec.dec is S302m =>
      match dec.channels {
        4 => 0x33U // quad
        6 => 0x3fU // 5.1 with back channels
        8 => 0x6000003fU // 5.1 with back channels and stereo downmix
        _ => 0U // stereo is implicit in WAV
      }
    Ts(_, _) if dec.dec is TsOpus(_) &&
      mf.streams()[audio].extradata is Some(extra) &&
      @libavcodec.opus_parse_head(extra) is Ok(head) =>
      opus_wave_channel_mask(head)
    _ => 0U
  }
  while true {
    let pkt = match mf.next_packet_tolerant() {
      Ok(pkt) => pkt
      Err(e) => {
        read_error = e
        None
      }
    }
    if pkt is None {
      break
    }
    let p = pkt.unwrap()
    if p.stream_index != audio {
      continue
    }
    if nth == 0 &&
      mf.streams()[audio].codec_id == "dts" &&
      @libavcodec.parse_dca_core_header(p.data[:]) is Ok(header) &&
      header.channels > 2 {
      channel_mask = header.channel_mask
    }
    if nth == 0 &&
      dec.dec is BlurayLpcm &&
      @libavcodec.parse_bluray_lpcm_header(p.data) is Ok(header) &&
      header.channels > 2 {
      channel_mask = header.channel_mask()
    }
    if nth == 0 &&
      channel_mask == 0U &&
      mf.streams()[audio].codec_id == "ac3" &&
      @libavcodec.ac3_parse_header(p.data) is Ok(header) &&
      header.channels > 2 {
      channel_mask = ac3_channel_mask(header)
    }
    let frames = dec.decode_all(p)
    let padding = match mkv_audio {
      Some(mkv) =>
        mkv_audio_padding_samples(
          mkv.packets[mf.cursor[0] - 1].discard_padding,
          dec.sample_rate(),
        )
      None => 0
    }
    let mut packet_skip = (-padding).max(0)
    let mut keep = if padding > 0 {
      let mut size = 0L
      for frame in frames {
        size += frame.nb_samples.to_int64()
      }
      (size - padding.to_int64()).max(0L)
    } else {
      0L
    }
    let discarded = match mov_track {
      Some(t) => nth < t.samples.length() && t.samples[nth].discard
      None => false
    }
    nth = nth + 1
    for f in frames {
      if sample_budget is Some(limit) {
        decoded += f.nb_samples.to_int64() * f.samples.length().to_int64()
        guard decoded <= limit else {
          raise DecodeError("decoded audio sample budget exceeded")
        }
      }
      if discarded {
        skip = if skip > f.nb_samples { skip - f.nb_samples } else { 0 }
        continue
      }
      let from = skip.max(packet_skip).min(f.nb_samples)
      skip = (skip - f.nb_samples).max(0)
      packet_skip = (packet_skip - f.nb_samples).max(0)
      let end = if padding > 0 {
        let limit = keep.min(f.nb_samples.to_int64()).to_int().max(from)
        keep = (keep - f.nb_samples.to_int64()).max(0L)
        Some(limit)
      } else {
        None
      }
      rate = playback_append_audio(rows, rate, f, from, end?)
    }
  }
  if nth > 0 {
    if dec.flush() is Some(f) {
      if sample_budget is Some(limit) {
        decoded += f.nb_samples.to_int64() * f.samples.length().to_int64()
        guard decoded <= limit else {
          raise DecodeError("decoded audio sample budget exceeded")
        }
      }
      rate = playback_append_audio(rows, rate, f, 0)
    }
  }
  if rows.is_empty() {
    for _ in 0..<dec.channels() {
      rows.push([])
    }
  }
  // The container supplies leading samples outside the presentation.
  let head = match mf.source {
    RawMpegAudio(_, _, head, _) => head
    OggOpus(demux) => demux.pre_skip
    OggAv(demux) =>
      match demux.audio {
        PlaybackOggOpus(a) => a.pre_skip
        _ => 0
      }
    FlvAudio(demux, _) => demux.priming
    Flv(file) => match file.audio {
      Some(audio) => audio.priming
      None => 0
    }
    CafAudio(demux, _) => demux.priming
    _ => 0
  }
  let tail = match (mf.source, dec.dec) {
    (OggOpus(demux), _) => demux.end_trim
    (RawMpegAudio(_, _, _, tail), _) => tail
    (Wav(demux, _), Gsm(_, true)) if !rows.is_empty() =>
      (rows[0].length().to_int64() - demux.sample_count).max(0L).to_int()
    (Wav(demux, _), Adpcm(_)) if mf.format_name == "w64" && !rows.is_empty() =>
      w64_adpcm_tail(demux, rows[0].length())
    (CafAudio(demux, _), _) if !rows.is_empty() =>
      (rows[0].length().to_int64() - head.to_int64() - demux.sample_count)
      .max(0L)
      .to_int()
    (OggVorbis(demux), Vorbis(_, first)) if demux.total_samples > 0L &&
      !rows.is_empty() => {
      // A priming packet with granule zero contributes no presentation
      // samples. Preserve the existing offset for positive initial granules.
      let offset = if demux.packets[0].granule == 0L {
        0L
      } else {
        first.val.max(0).to_int64()
      }
      (rows[0].length().to_int64() - (demux.total_samples - offset).max(0L))
      .max(0L)
      .to_int()
    }
    (OggAv(av), Vorbis(_, first)) =>
      match av.audio {
        PlaybackOggVorbis(demux) =>
          if rows.is_empty() {
            0
          } else {
            playback_ogg_vorbis_tail(
              demux,
              first.val.max(0).to_int64(),
              rows[0].length(),
            )
          }
        _ => 0
      }
    (OggAv(av), _) =>
      match av.audio {
        PlaybackOggOpus(demux) => demux.end_trim
        _ => tail
      }
    _ => tail
  }
  if rows.length() > 0 && (head > 0 || tail > 0) {
    let total = rows[0].length()
    let start = if head < total { head } else { total }
    let end = if total - tail > start { total - tail } else { start }
    for ch = 0; ch < rows.length(); ch = ch + 1 {
      rows[ch] = rows[ch][start:end].to_owned()
    }
  }
  {
    samples: rows,
    sample_rate: rate,
    channels: rows.length(),
    channel_mask,
    format_name: mf.format_name(),
    codec_id: mf.streams()[audio].codec_id,
    duration_seconds: mf.duration_seconds(),
    read_error,
    s16_shift,
  }
}

///|
/// Samples to drop from the end of an MP4 audio track: `mov_read_packet`
/// derives `first_discard_sample` from the last packet and the track
/// duration, and `read_frame_internal` turns that into the packet's
/// `discard_padding`. Fragmented files skip this in the C (`found_tfhd`);
/// fragments are also what switches `advanced_editlist` off, so that flag
/// tells them apart here. The iTunSMPB gapless path is not covered.
fn mov_audio_tail_discard(movie : Mp4Movie, track : Mp4Track) -> Int32 {
  let n = track.samples.length()
  let rate = track.sample_rate.reinterpret_as_int()
  let scale = track.timescale.reinterpret_as_int()
  if !movie.advanced_editlist || n == 0 || rate <= 0 || scale <= 0 {
    return 0
  }
  let to_samples = fn(ts : Int64) -> Int64 {
    @libavutil.av_rescale_q(
      ts,
      @libavutil.av_make_q(1, scale),
      @libavutil.av_make_q(1, rate),
    )
  }
  let last = track.samples[n - 1]
  let st_duration = track.duration.reinterpret_as_int64()
  let last_duration = last.duration.to_int64()
  let kept = if st_duration < last.pts {
    0L
  } else if last_duration < st_duration - last.pts {
    last_duration
  } else {
    st_duration - last.pts
  }
  let sample = to_samples(last.pts)
  let first_discard = sample + to_samples(kept)
  if first_discard == 0L {
    return 0
  }
  // `FFMAX(codecpar->frame_size, ts_to_samples(pkt->duration))`.
  // Lossless codecs and these PCM entries can vary the sample count per packet.
  let frame_size = match track.codec {
    "alac" | "fLaC" | "MAC3" | "MAC6" | "alaw" | "ulaw" | "fl32" | "fl64" => 0L
    "agsm" => track.samples_per_frame.to_int64()
    _ => to_samples(track.samples[0].duration.to_int64())
  }
  let in_samples = to_samples(last_duration)
  let duration = if frame_size > in_samples { frame_size } else { in_samples }
  let end_sample = sample + duration
  if duration > 0L &&
    end_sample >= first_discard &&
    sample < to_samples(st_duration) {
    let excess = end_sample - first_discard
    (if excess < duration { excess } else { duration }).to_int()
  } else {
    0
  }
}

///|
/// The frame's channel count.
pub fn DecodedAudio::channels(self : DecodedAudio) -> Int32 {
  self.channels
}

///|
/// The decoded PCM's sample rate.
pub fn DecodedAudio::sample_rate(self : DecodedAudio) -> Int32 {
  self.sample_rate
}

///|
/// Per-channel sample rows.
pub fn DecodedAudio::samples(self : DecodedAudio) -> Array[Array[Double]] {
  self.samples
}

///|
/// The container's declared duration in seconds (when present).
pub fn DecodedAudio::duration_seconds(self : DecodedAudio) -> Double? {
  self.duration_seconds
}

///|
/// The probed format's name.
pub fn DecodedAudio::format_name(self : DecodedAudio) -> String {
  self.format_name
}

///|
/// The audio stream's codec name.
pub fn DecodedAudio::codec_id(self : DecodedAudio) -> String {
  self.codec_id
}

///|
/// Render the decoded PCM as a 16-bit little-endian WAV file (the output
/// format of the CLI's `decode-audio`): samples are clipped into the s16
/// range and interleaved.
pub fn DecodedAudio::to_wav_s16(self : DecodedAudio) -> Bytes raise MediaError {
  let mux = match
    wav_muxer_new(
      self.sample_rate,
      self.channels,
      16,
      channel_mask=self.channel_mask,
    ) {
    Ok(v) => v
    Err(e) => raise DemuxError(e)
  }
  let inter = if self.s16_shift > 0 {
    let count = if self.samples.length() > 0 {
      self.samples[0].length() * self.channels
    } else {
      0
    }
    Array::makei(count, index => {
      let channel = index % self.channels
      let sample = index / self.channels
      let value = (self.samples[channel][sample] * 2147483648.0).to_int() >>
        self.s16_shift
      let low = value & 0xFFFF
      if low >= 0x8000 {
        low - 0x10000
      } else {
        low
      }
    })
  } else {
    @swr.swr_flt_planar_to_s16(self.samples, self.channels) catch {
      e => raise DecodeError(e.to_string())
    }
  }
  mux.write_samples(inter[:])
  mux.finish()
}

///|
/// One decoded video picture, wrapped without copying. `yuv_bytes` renders
/// the visible planes as planar YUV (8-bit samples, little-endian words above
/// 8 bits) - the layout FFmpeg's rawvideo output and the CLI's
/// `extract-frame` use.
pub(all) enum VideoFrameData {
  H264(@libavcodec.H264Frame)
  Hevc(@libavcodec.HevcDecodedFrame)
  Vp9(@libavcodec.Vp9Frame)
  Av1(@libavcodec.Av1FrameOutput)
  Mjpeg(@libavcodec.JpegImage)
  Png(@libavcodec.PngImage)
  Raw(RawVideoFrame)
  Bmp(@libavcodec.BmpImage)
}

///|
/// An uncompressed picture: its pixel format and the bytes of its planes one
/// after the other (packed formats as they are stored).
pub struct RawVideoFrame {
  width : Int32
  height : Int32
  pix_fmt : String
  bit_depth : Int32
  log2_chroma_w : Int32
  log2_chroma_h : Int32
  /// false for gray and the packed RGB formats, which have no chroma
  has_chroma : Bool
  data : Bytes
  /// Frame metadata carried over from the codec decoder. Defaults describe
  /// frames whose codec does not report it: progressive, top field first,
  /// no repeat, unknown pict_type/profile/level (-1 or 0), unspecified colour.
  interlaced_frame : Bool
  top_field_first : Bool
  repeat_pict : Int32
  temporal_reference : Int32
  /// 1 = I, 2 = P, 3 = B, 0 when unknown.
  pict_type : Int32
  closed_gop : Bool
  frame_rate_num : Int32
  frame_rate_den : Int32
  profile : Int32
  level : Int32
  gop_timecode : Int32
  aspect_ratio_info : Int32
  video_format : Int32
  color_primaries : Int32
  color_transfer : Int32
  color_matrix : Int32
  display_width : Int32
  display_height : Int32
  display_offsets : Array[(Int32, Int32)]
  /// Raw A/53 closed-caption triplets, empty when absent.
  a53_cc : Bytes
  afd : Int32
  stereo_3d : String
  corrupt : Bool
  concealed_macroblocks : Int32
  composite_display_flag : Bool
  v_axis : Bool
  field_sequence : Int32
  sub_carrier : Bool
  burst_amplitude : Int32
  sub_carrier_phase : Int32
}

///|
pub struct VideoFrame {
  data : VideoFrameData
}

///|
/// The visible (cropped) width.
pub fn VideoFrame::width(self : VideoFrame) -> Int32 {
  match self.data {
    H264(f) => f.width
    Hevc(f) => f.pic.width
    Vp9(f) => f.width
    Av1(f) => f.width
    Mjpeg(f) => f.width
    Png(f) => f.width
    Raw(f) => f.width
    Bmp(f) => f.width
  }
}

///|
/// The visible (cropped) height.
pub fn VideoFrame::height(self : VideoFrame) -> Int32 {
  match self.data {
    H264(f) => f.height
    Hevc(f) => f.pic.height
    Vp9(f) => f.height
    Av1(f) => f.height
    Mjpeg(f) => f.height
    Png(f) => f.height
    Raw(f) => f.height
    Bmp(f) => f.height
  }
}

///|
/// The H.264 picture's luma plane (only meaningful when the frame came from
/// the H.264 dispatch; other codecs panic — match on `data` first).
pub fn VideoFrame::y(self : VideoFrame) -> Array[Int32] {
  match self.data {
    H264(f) => f.y
    _ => abort("VideoFrame::y on a non-H264 frame")
  }
}

///|
/// The H.264 luma stride.
pub fn VideoFrame::ystride(self : VideoFrame) -> Int32 {
  match self.data {
    H264(f) => f.ystride
    _ => abort("VideoFrame::ystride on a non-H264 frame")
  }
}

///|
/// The presentation-order count where the codec defines one (H.264/HEVC);
/// `-1` for codecs whose output order is the display order (VP9/AV1).
pub fn VideoFrame::poc(self : VideoFrame) -> Int32 {
  match self.data {
    H264(f) => f.poc
    Hevc(f) => f.poc
    _ => -1
  }
}

///|
/// The bit depth the planes are rendered at (8 for 8-bit codecs).
pub fn VideoFrame::bit_depth(self : VideoFrame) -> Int32 {
  match self.data {
    H264(f) => f.bit_depth
    Hevc(f) => f.bit_depth
    Vp9(f) => f.bit_depth
    Av1(f) => f.bitdepth
    Mjpeg(f) => if f.pix_fmt.has_suffix("16le") { 16 } else { 8 }
    Png(f) =>
      if f.bit_depth == 16 {
        16
      } else if f.pix_fmt == "monob" {
        1
      } else {
        8
      }
    Raw(f) => f.bit_depth
    Bmp(f) => f.bit_depth()
  }
}

///|
/// Pack the visible planes as planar YUV. For JPEG/PNG use pixel_bytes and
/// image_pixel_format instead, since their output may be RGB or paletted.
pub fn VideoFrame::yuv_bytes(self : VideoFrame) -> Bytes {
  match self.data {
    Mjpeg(_) | Png(_) =>
      abort("use VideoFrame::pixel_bytes for JPEG/PNG frames")
    H264(f) => f.yuvp()
    Hevc(f) => f.yuvp(f.bit_depth)
    Vp9(f) => f.data
    Raw(f) => f.data
    Bmp(_) => abort("use VideoFrame::pixel_bytes for BMP frames")
    Av1(f) => {
      let out : Array[Byte] = []
      let cw = (f.width + f.ss_h) >> f.ss_h
      let ch = (f.height + f.ss_v) >> f.ss_v
      for row = 0; row < f.height; row = row + 1 {
        let base = row * f.y_stride
        for i = 0; i < f.width; i = i + 1 {
          let sample = f.y[base + i]
          out.push(sample.to_byte())
          if f.bitdepth > 8 {
            out.push((sample >> 8).to_byte())
          }
        }
      }
      if !f.mono {
        for row = 0; row < ch; row = row + 1 {
          let base = row * f.uv_stride
          for i = 0; i < cw; i = i + 1 {
            let sample = f.u[base + i]
            out.push(sample.to_byte())
            if f.bitdepth > 8 {
              out.push((sample >> 8).to_byte())
            }
          }
        }
        for row = 0; row < ch; row = row + 1 {
          let base = row * f.uv_stride
          for i = 0; i < cw; i = i + 1 {
            let sample = f.v[base + i]
            out.push(sample.to_byte())
            if f.bitdepth > 8 {
              out.push((sample >> 8).to_byte())
            }
          }
        }
      }
      Bytes::from_array(out)
    }
  }
}

///|
/// The video codec dispatch behind a `VideoDecoder`.
pub(all) enum VideoDec {
  H264(@libavcodec.H264Decoder, Bool, Int32)
  /// HEVC's ported entry is batch-shaped (a fresh session per call), so the
  /// facade buffers the stream's packets and decodes them in one pass at
  /// `finish_video`.
  Hevc(Int32)
  Vp9(@libavcodec.Vp9Decoder)
  Av1(@libavcodec.Av1Decoder)
  Mpeg12(@mpeg12.Mpeg12Decoder)
  H261(@h261.H261Decoder)
  H263(@h263.H263Decoder)
  Cinepak(@legacy.CinepakDecoder)
  Qtrle(@legacy.QtrleDecoder)
  Rpza(@legacy.RpzaDecoder)
  Smc(@legacy.SmcDecoder)
  Msrle(@legacy.MsrleDecoder)
  Msvideo1(@legacy.Msvideo1Decoder)
  Camtasia(@legacy.TsccDecoder)
  EightBps(@legacy.EightBpsDecoder)
  Mpeg4(@mpeg4.Mpeg4Decoder)
  Dv(@dv.DvDecoder)
  Theora(@theora.TheoraDecoder)
  Wmv(@wmv.WmvDecoder)
  Rv(@realvideo.RvDecoder)
  Rv34(@realvideo.Rv34Decoder)
  Ffv1(@ffv1.Ffv1Decoder)
  Utvideo(@utvideo.UtVideoDecoder)
  Huffyuv(@huffyuv.HuffyuvDecoder)
  Flashsv(@flashsv.FlashSVDecoder)
  Prores(@prores.ProresDecoder)
  Mjpeg(@libavcodec.MjpegDecoder)
  Png
  Raw(RawPixFmt)
  Gif(GifDecoder)
  Bmp
  Pnm
  Tiff
  TargaDec
  QoiDec
  HdrDec
  SgiDec
  DdsDec
  PcxDec
  DpxDec
  Jpeg2000Dec
  SunrastDec
}

///|
/// A codec dispatch for video streams, on top of the ported decoders.
pub struct VideoDecoder {
  dec : VideoDec
  width : Int32
  height : Int32
  /// The HEVC batch's pending packets.
  pending : Array[Bytes]
}

///|
/// The coded width from the stream parameters.
pub fn VideoDecoder::width(self : VideoDecoder) -> Int32 {
  self.width
}

///|
/// The coded height from the stream parameters.
pub fn VideoDecoder::height(self : VideoDecoder) -> Int32 {
  self.height
}

// The HEVC hvcC parameter-set extraction and the Annex B check moved to
// `patented/format_decode` (h264_hevc_probe.mbt) on 2026-12-09 and stay
// visible here through `patented_format_exports.mbt`.

///|
/// Build the decoder for one video stream. Codecs without a ported decoder
/// raise `UnsupportedCodec`.
pub fn VideoDecoder::open(info : StreamInfo) -> VideoDecoder raise MediaError {
  if info.media_type != MediaType::Video {
    raise UnsupportedCodec(info.codec_id)
  }
  match info.codec_id {
    "h264" => {
      let extradata = match info.extradata {
        Some(v) => v
        None => raise UnsupportedCodec("h264 without extradata")
      }
      let dec = @libavcodec.new_h264_decoder()
      let parsed = match
        @libavcodec.ff_h264_decode_extradata(extradata, dec.ps) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      {
        dec: H264(dec, parsed.is_avc, parsed.nal_length_size),
        width: info.width,
        height: info.height,
        pending: [],
      }
    }
    "hevc" => {
      let extradata = match info.extradata {
        Some(v) => v
        None => raise UnsupportedCodec("hevc without extradata")
      }
      // hvcC's lengthSizeMinusOne lives at a fixed offset (byte 21, low two
      // bits) + 1; Annex B private data passes 0 (unused in the batch call).
      let nal_length_size = if extradata.length() > 21 &&
        extradata[0].to_int() == 1 {
        (extradata[21].to_int() & 0x03) + 1
      } else {
        0
      }
      {
        dec: Hevc(nal_length_size),
        width: info.width,
        height: info.height,
        // Seed the batch with the hvcC parameter sets so the first slice
        // finds its VPS/SPS/PPS (Matroska never carries them in band). NUT
        // stores Annex B extradata instead, which seeds the same way.
        pending: match hevc_hvcc_paramsets(extradata, nal_length_size) {
          Some(seed) => [seed]
          None =>
            if hevc_is_annexb(extradata) {
              match playback_hevc_annexb_paramsets(extradata) {
                Some(seed) => [seed]
                None => []
              }
            } else {
              []
            }
        },
      }
    }
    "vp9" =>
      {
        dec: Vp9(@libavcodec.vp9_decoder_new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "av1" =>
      {
        dec: Av1(@libavcodec.Av1Decoder::new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "mpeg1video" | "mpeg2video" =>
      {
        dec: Mpeg12(@mpeg12.Mpeg12Decoder::new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "VCR2" | "BW10" | "SLIF" => {
      let dec = try @mpeg12.Mpeg12Decoder::new_tagged(info.codec_id, info.width, info.height) catch {
        e => raise DecodeError(e.to_string())
      }
      { dec: Mpeg12(dec), width: info.width, height: info.height, pending: [] }
    }
    "h261" =>
      {
        dec: H261(@h261.H261Decoder::new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "h263" | "h263p" =>
      {
        dec: H263(@h263.H263Decoder::new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "flv1" =>
      {
        dec: H263(@h263.H263Decoder::new_flv1()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "flashsv" | "flashsv2" => {
      let ver = if info.codec_id == "flashsv2" { 2 } else { 1 }
      {
        dec: Flashsv(@flashsv.FlashSVDecoder::new(ver~)),
        width: info.width,
        height: info.height,
        pending: [],
      }
    }
    "cinepak" => {
      let dec = if info.bits_per_coded_sample == 8 {
        @legacy.CinepakDecoder::new_palette(
          info.width,
          info.height,
          palette=info.palette,
        )
      } else {
        @legacy.CinepakDecoder::new(info.width, info.height)
      }
      {
        dec: Cinepak(dec),
        width: info.width,
        height: info.height,
        pending: [],
      }
    }
  "qtrle" => {
    let bits = if info.bits_per_coded_sample > 0 {
      info.bits_per_coded_sample.to_int()
    } else {
      24
    }
    {
      dec: Qtrle(
        @legacy.QtrleDecoder::new(
          info.width,
          info.height,
          bits_per_pixel=bits,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "rpza" => {
    {
      dec: Rpza(@legacy.RpzaDecoder::new(info.width, info.height)),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "smc" => {
    {
      dec: Smc(
        @legacy.SmcDecoder::new(
          info.width,
          info.height,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "msrle" => {
    let bits = if info.bits_per_coded_sample > 0 {
      info.bits_per_coded_sample.to_int()
    } else {
      8
    }
    {
      dec: Msrle(
        @legacy.MsrleDecoder::new(
          info.width,
          info.height,
          bits_per_pixel=bits,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "msvideo1" => {
    let bits = if info.bits_per_coded_sample == 16 { 16 } else { 8 }
    {
      dec: Msvideo1(
        @legacy.Msvideo1Decoder::new(
          info.width,
          info.height,
          bits_per_pixel=bits,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "camtasia" => {
    let bits = if info.bits_per_coded_sample > 0 {
      info.bits_per_coded_sample.to_int()
    } else {
      8
    }
    {
      dec: Camtasia(
        @legacy.TsccDecoder::new(
          info.width,
          info.height,
          bits_per_pixel=bits,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "8bps" => {
    let bits = if info.bits_per_coded_sample > 0 {
      info.bits_per_coded_sample.to_int()
    } else {
      24
    }
    {
      dec: EightBps(
        @legacy.EightBpsDecoder::new(
          info.width,
          info.height,
          bits_per_pixel=bits,
          palette=info.palette,
        ),
      ),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
   "mpeg4" =>
     {
       let dec = @mpeg4.Mpeg4Decoder::new()
       match info.extradata {
         Some(v) => dec.parse_extradata(v)
         None => ()
       }
       {
         dec: Mpeg4(dec),
         width: info.width,
         height: info.height,
         pending: [],
       }
     }
   "dvvideo" =>
     {
       dec: Dv(@dv.DvDecoder::new()),
       width: info.width,
       height: info.height,
       pending: [],
     }
   "theora" => {
     let extradata = match info.extradata {
       Some(v) => v
       None => raise UnsupportedCodec("theora without extradata")
     }
     let dec = @theora.TheoraDecoder::new()
     dec.parse_extradata(extradata)
     if dec.error_count() > 0 {
       raise DecodeError("theora: invalid extradata")
     }
     {
       dec: Theora(dec),
       width: info.width,
       height: info.height,
       pending: [],
     }
   }
   "vp3" => {
     let dec = @theora.TheoraDecoder::new_vp3(info.width, info.height)
     if dec.error_count() > 0 {
       raise UnsupportedCodec("vp3: invalid dimensions")
     }
     {
       dec: Theora(dec),
       width: info.width,
       height: info.height,
       pending: [],
     }
   }
   "wmv1" =>
     {
       dec: Wmv(@wmv.WmvDecoder::new_wmv1(info.width, info.height)),
       width: info.width,
       height: info.height,
       pending: [],
     }
   "wmv2" => {
     let extradata = match info.extradata {
       Some(v) => v
       None => raise UnsupportedCodec("wmv2 without extradata")
     }
     let dec = @wmv.WmvDecoder::new_wmv2(info.width, info.height)
     dec.parse_extradata(extradata)
     if dec.error_count() > 0 {
       raise DecodeError("wmv2: invalid extradata")
     }
     {
       dec: Wmv(dec),
       width: info.width,
       height: info.height,
       pending: [],
     }
   }
   "msmpeg4v1" =>
     {
       dec: Wmv(@wmv.WmvDecoder::new_msmpeg4v1(info.width, info.height)),
       width: info.width,
       height: info.height,
       pending: [],
     }
   "msmpeg4v2" =>
     {
       dec: Wmv(@wmv.WmvDecoder::new_msmpeg4v2(info.width, info.height)),
       width: info.width,
       height: info.height,
       pending: [],
     }
   "msmpeg4v3" =>
     {
       dec: Wmv(@wmv.WmvDecoder::new_msmpeg4v3(info.width, info.height)),
       width: info.width,
       height: info.height,
       pending: [],
     }
  "rv10" => {
    let extradata = match info.extradata {
      Some(v) => v
      None => raise UnsupportedCodec("rv10 without extradata")
    }
    let dec = @realvideo.RvDecoder::new_rv10(
      info.width, info.height, extradata,
    )
    if dec.error_count() > 0 {
      raise DecodeError("rv10: invalid extradata or dimensions")
    }
    {
      dec: Rv(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "rv20" => {
    let extradata = match info.extradata {
      Some(v) => v
      None => raise UnsupportedCodec("rv20 without extradata")
    }
    let dec = @realvideo.RvDecoder::new_rv20(
      info.width, info.height, extradata,
    )
    if dec.error_count() > 0 {
      raise DecodeError("rv20: invalid extradata or dimensions")
    }
    {
      dec: Rv(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "rv30" => {
    let extradata = match info.extradata {
      Some(v) => v
      None => raise UnsupportedCodec("rv30 without extradata")
    }
    let dec = @realvideo.Rv34Decoder::new_rv30(
      info.width, info.height, extradata,
    )
    if dec.error_count() > 0 {
      raise DecodeError("rv30: invalid extradata or dimensions")
    }
    {
      dec: Rv34(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "rv40" => {
    let extradata = match info.extradata {
      Some(v) => v
      None => b""
    }
    let dec = @realvideo.Rv34Decoder::new_rv40(
      info.width, info.height, extradata,
    )
    if dec.error_count() > 0 {
      raise DecodeError("rv40: invalid dimensions")
    }
    {
      dec: Rv34(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "ffv1" => {
    let dec = match info.extradata {
      Some(ed) => @ffv1.Ffv1Decoder::new(info.width, info.height, extradata=ed)
      None => @ffv1.Ffv1Decoder::new(info.width, info.height)
    }
    {
      dec: Ffv1(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
  "utvideo" => {
    let dec = match info.extradata {
      Some(ed) =>
        @utvideo.UtVideoDecoder::new(info.width, info.height, extradata=ed)
      None => @utvideo.UtVideoDecoder::new(info.width, info.height)
    }
    if dec.error_count() > 0 {
      raise DecodeError("utvideo: invalid extradata or dimensions")
    }
    {
      dec: Utvideo(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
   "huffyuv" => {
    let dec = match info.extradata {
      Some(ed) =>
        @huffyuv.HuffyuvDecoder::new(
          info.width,
          info.height,
          bits_per_coded_sample=info.bits_per_coded_sample,
          extradata=ed,
        )
      None =>
        @huffyuv.HuffyuvDecoder::new(
          info.width,
          info.height,
          bits_per_coded_sample=info.bits_per_coded_sample,
        )
    }
    if dec.error_count() > 0 {
      raise DecodeError("huffyuv: invalid extradata or dimensions")
    }
    {
      dec: Huffyuv(dec),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
   "prores" => {
    let bit_depth = if info.bits_per_coded_sample == 12 { 12 } else { 10 }
    {
      dec: Prores(@prores.ProresDecoder::new(bit_depth~)),
      width: info.width,
      height: info.height,
      pending: [],
    }
  }
   "jpegls" =>
      { dec: Mjpeg(@libavcodec.MjpegDecoder::new()), width: info.width, height: info.height, pending: [] }
    "mjpeg" =>
      {
        dec: Mjpeg(@libavcodec.MjpegDecoder::new()),
        width: info.width,
        height: info.height,
        pending: [],
      }
    "png" => { dec: Png, width: info.width, height: info.height, pending: [], }
    "rawvideo" => {
      // the pixel format name travels in `extradata`
      let extradata = match info.extradata {
        Some(v) => v
        None => raise UnsupportedCodec("rawvideo without a pixel format")
      }
      let fmt = match av_raw_pix_fmt(mkv_utf8_to_string_bytes(extradata)) {
        Some(f) => f
        None =>
          raise UnsupportedCodec(
            "rawvideo \{mkv_utf8_to_string_bytes(extradata)}",
          )
      }
      { dec: Raw(fmt), width: info.width, height: info.height, pending: [] }
    }
    "bmp" => { dec: Bmp, width: info.width, height: info.height, pending: [] }
    "pgm" | "ppm" | "pbm" | "pam" =>
      { dec: Pnm, width: info.width, height: info.height, pending: [] }
    "tiff" => { dec: Tiff, width: info.width, height: info.height, pending: [] }
    "targa" => { dec: TargaDec, width: info.width, height: info.height, pending: [] }
    "qoi" => { dec: QoiDec, width: info.width, height: info.height, pending: [] }
    "hdr" => { dec: HdrDec, width: info.width, height: info.height, pending: [] }
    "sgi" => { dec: SgiDec, width: info.width, height: info.height, pending: [] }
    "dds" => { dec: DdsDec, width: info.width, height: info.height, pending: [] }
    "pcx" => { dec: PcxDec, width: info.width, height: info.height, pending: [] }
    "dpx" => { dec: DpxDec, width: info.width, height: info.height, pending: [] }
    "jpeg2000" => { dec: Jpeg2000Dec, width: info.width, height: info.height, pending: [] }
    "sunrast" => { dec: SunrastDec, width: info.width, height: info.height, pending: [] }
    "gif" =>
      { dec: Gif(gif_decoder_new()), width: info.width, height: info.height, pending: [] }
    other => raise UnsupportedCodec(other)
  }
}

///|
/// Decode one packet into zero or more pictures. VP9/AV1 emit at most one
/// picture per packet; H.264 may emit a reorder batch; HEVC buffers until
/// `finish_video`.
pub fn VideoDecoder::decode(
  self : VideoDecoder,
  pkt : MediaPacket,
) -> Array[VideoFrame] raise MediaError {
  match self.dec {
    Mjpeg(dec) =>
      match dec.decode(pkt.data) {
        Ok(image) => [{ data: Mjpeg(image), }]
        Err(e) => raise DecodeError(e)
      }
    Png =>
      match @libavcodec.av_png_decode(pkt.data) {
        Ok(image) => [{ data: Png(image), }]
        Err(e) => raise DecodeError(e)
      }
    Raw(fmt) =>
      [{
        data: Raw({
          width: self.width,
          height: self.height,
          pix_fmt: fmt.name,
          bit_depth: fmt.step * 8,
          log2_chroma_w: fmt.log2_chroma_w,
          log2_chroma_h: fmt.log2_chroma_h,
          has_chroma: fmt.planes > 1,
          interlaced_frame: false,
          top_field_first: false,
          repeat_pict: 0,
          temporal_reference: -1,
          pict_type: 0,
          closed_gop: false,
          frame_rate_num: 0,
          frame_rate_den: 1,
          profile: -1,
          level: -1,
          gop_timecode: -1,
          aspect_ratio_info: 0,
          video_format: -1,
          color_primaries: 2,
          color_transfer: 2,
          color_matrix: 2,
          display_width: 0,
          display_height: 0,
          display_offsets: [],
          a53_cc: b"",
          afd: -1,
          stereo_3d: "",
          corrupt: false,
          concealed_macroblocks: 0,
          composite_display_flag: false,
          v_axis: false,
          field_sequence: 0,
          sub_carrier: false,
          burst_amplitude: 0,
          sub_carrier_phase: 0,
          data: pkt.data,
        }),
      }]
    Pnm =>
      // the planes of the picture as an uncompressed frame
      match @libavcodec.av_pnm_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: image.bit_depth,
              log2_chroma_w: 1,
              log2_chroma_h: 1,
              has_chroma: image.pix_fmt.has_prefix("yuv"),
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    Tiff =>
      // the planes of the picture as an uncompressed frame
      match @libavcodec.av_tiff_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: image.bit_depth,
              log2_chroma_w: tiff_log2_chroma(image.pix_fmt).0,
              log2_chroma_h: tiff_log2_chroma(image.pix_fmt).1,
              has_chroma: image.pix_fmt.has_prefix("yuv"),
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    TargaDec =>
      // the picture as an uncompressed frame
      match @libavcodec.av_targa_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    QoiDec =>
      // the picture as an uncompressed frame
      match @libavcodec.av_qoi_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    HdrDec =>
      // the float planes of the picture as an uncompressed frame
      match @libavcodec.av_hdr_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: "gbrpf32le",
              bit_depth: 32,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    SgiDec =>
      // the picture as an uncompressed frame
      match @libavcodec.av_sgi_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    DdsDec =>
      match @libavcodec.av_dds_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width(),
              height: image.height(),
              pix_fmt: image.pix_fmt(),
              bit_depth: if image.pix_fmt() == "gray16le" { 16 } else { 8 },
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data(),
            }),
          },
        ]
        Err(error) => raise DecodeError(error)
      }
    PcxDec =>
      match @libavcodec.av_pcx_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(error) => raise DecodeError(error)
      }
    DpxDec =>
      match @libavcodec.av_dpx_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: image.bit_depth,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(error) => raise DecodeError(error)
      }
    Jpeg2000Dec =>
      match @libavcodec.av_jpeg2000_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: image.bit_depth,
              log2_chroma_w: image.log2_chroma_w,
              log2_chroma_h: image.log2_chroma_h,
              has_chroma: image.has_chroma,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data + image.palette,
            }),
          },
        ]
        Err(error) => raise DecodeError(error)
      }
    SunrastDec =>
      // the picture as an uncompressed frame
      match @libavcodec.av_sunrast_decode(pkt.data) {
        Ok(image) => [
          {
            data: Raw({
              width: image.width,
              height: image.height,
              pix_fmt: image.pix_fmt,
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: image.data,
            }),
          },
        ]
        Err(e) => raise DecodeError(e)
      }
    Bmp =>
      match @libavcodec.av_bmp_decode(pkt.data) {
        Ok(image) => [{ data: Bmp(image), }]
        Err(e) => raise DecodeError(e)
      }
    Gif(dec) =>
      // the canvas carries over from picture to picture in the decoder
      match dec.decode(pkt.data) {
        Ok(canvas) =>
          [{
            data: Raw({
              width: self.width,
              height: self.height,
              pix_fmt: "bgra",
              bit_depth: 8,
              log2_chroma_w: 0,
              log2_chroma_h: 0,
              has_chroma: false,
              interlaced_frame: false,
              top_field_first: false,
              repeat_pict: 0,
              temporal_reference: -1,
              pict_type: 0,
              closed_gop: false,
              frame_rate_num: 0,
              frame_rate_den: 1,
              profile: -1,
              level: -1,
              gop_timecode: -1,
              aspect_ratio_info: 0,
              video_format: -1,
              color_primaries: 2,
              color_transfer: 2,
              color_matrix: 2,
              display_width: 0,
              display_height: 0,
              display_offsets: [],
              a53_cc: b"",
              afd: -1,
              stereo_3d: "",
              corrupt: false,
              concealed_macroblocks: 0,
              composite_display_flag: false,
              v_axis: false,
              field_sequence: 0,
              sub_carrier: false,
              burst_amplitude: 0,
              sub_carrier_phase: 0,
              data: canvas,
            }),
          }]
        Err(e) => raise DecodeError(e)
      }
    H264(dec, is_avc, nal_length_size) => {
      // `decode_avc_sample` yields at most one buffered picture per sample
      // (None while the decoder reorders); the stream entry yields a batch.
      let out : Array[@libavcodec.H264Frame] = if is_avc {
        match dec.decode_avc_sample(pkt.data, nal_length_size, false) {
          Ok(Some(frame)) => [frame]
          Ok(None) => []
          Err(e) => raise DecodeError(e)
        }
      } else {
        match dec.decode_annexb(pkt.data, false) {
          Ok(v) => v
          Err(e) => raise DecodeError(e)
        }
      }
      let frames : Array[VideoFrame] = []
      for frame in out {
        frames.push({ data: H264(frame), })
      }
      frames
    }
    Hevc(_) => {
      self.pending.push(pkt.data)
      []
    }
    Vp9(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(frames) => {
          let out : Array[VideoFrame] = []
          for f in frames {
            out.push({ data: Vp9(f), })
          }
          out
        }
        Err(e) => raise DecodeError(e)
      }
    Mpeg12(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.decode(pkt.data) {
        frames.push({ data: Raw(playback_m12_frame(f)) })
      }
      frames
    }
    H261(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.decode(pkt.data) {
        frames.push({
          data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
        })
      }
      frames
    }
    H263(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.decode(pkt.data) {
        frames.push({
          data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
        })
      }
      frames
    }
    Cinepak(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Qtrle(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Rpza(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Smc(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Msrle(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Msvideo1(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Camtasia(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   EightBps(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_rgb_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Mpeg4(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Dv(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({ data: Raw(playback_dv_frame(f)) })
     }
     frames
   }
   Theora(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.decode(pkt.data) {
        frames.push({ data: Raw(playback_theora_frame(f)) })
      }
      frames
    }
    Wmv(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Rv(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Rv34(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
       })
     }
     frames
   }
   Ffv1(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_ffv1_frame(f)),
       })
     }
     frames
   }
   Utvideo(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_utvideo_frame(f)),
       })
     }
     frames
   }
   Huffyuv(dec) => {
     let frames : Array[VideoFrame] = []
     for f in dec.decode(pkt.data) {
       frames.push({
         data: Raw(playback_huffyuv_frame(f)),
       })
     }
     frames
   }
   Flashsv(dec) =>
     match dec.decode(pkt.data, keyframe=pkt.keyframe) {
       Ok(f) => [{ data: Raw(playback_flashsv_frame(f)) }]
       Err(e) => raise DecodeError(e)
     }
   Prores(dec) =>
      match dec.decode(pkt.data) {
        Ok(frames) => {
          let out : Array[VideoFrame] = []
          for f in frames {
            out.push({ data: Raw(playback_prores_frame(f)) })
          }
          out
        }
        Err(e) => raise DecodeError(e)
      }
   Av1(dec) =>
      match dec.decode_packet(pkt.data) {
        Ok(Some(out)) => [{ data: Av1(out), }]
        Ok(None) => []
        Err(e) => raise DecodeError(e)
      }
  }
}

///|
/// Wrap a decoded MPEG-1/2 picture: its planes are already the packed planar
/// layout of `RawVideoFrame`.
fn playback_yuv420_frame(
  width : Int32,
  height : Int32,
  data : Bytes,
) -> RawVideoFrame {
  {
    width,
    height,
    pix_fmt: "yuv420p",
    bit_depth: 8,
    log2_chroma_w: 1,
    log2_chroma_h: 1,
    has_chroma: true,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data,
  }
}

///|
/// Wrap a decoded FFV1 picture: the frame already carries the pixel format,
/// bit depth, chroma shifts and packed plane bytes.
fn playback_ffv1_frame(f : @ffv1.Ffv1Frame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: f.bit_depth,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: f.has_chroma,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
/// Wrap a decoded Ut Video picture: the frame already carries the pixel
/// format (`yuv420p`/`yuv422p`/`yuv444p`/`gbrp`/`gbrap` and 10-bit
/// `yuv420p10le`/`yuv422p10le`/`gbrp10le`/`gbrap10le`), bit depth, chroma
/// shifts and packed plane bytes.
fn playback_utvideo_frame(f : @utvideo.UtVideoFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: f.bit_depth,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: f.has_chroma,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_huffyuv_frame(f : @huffyuv.HuffyuvFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: f.bit_depth,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: f.has_chroma,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_flashsv_frame(f : @flashsv.FlashSVFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: "bgr24",
    bit_depth: 8,
    log2_chroma_w: 0,
    log2_chroma_h: 0,
    has_chroma: false,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_prores_frame(f : @prores.ProresFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: f.bit_depth,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: f.has_chroma,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_dv_frame(f : @dv.DvFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: 8,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: true,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_theora_frame(f : @theora.TheoraFrame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: 8,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: true,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data: f.data,
  }
}

///|
fn playback_rgb_frame(
  width : Int32,
  height : Int32,
  data : Bytes,
) -> RawVideoFrame {
  {
    width,
    height,
    pix_fmt: "rgb24",
    bit_depth: 8,
    log2_chroma_w: 0,
    log2_chroma_h: 0,
    has_chroma: false,
    interlaced_frame: false,
    top_field_first: false,
    repeat_pict: 0,
    temporal_reference: -1,
    pict_type: 0,
    closed_gop: false,
    frame_rate_num: 0,
    frame_rate_den: 1,
    profile: -1,
    level: -1,
    gop_timecode: -1,
    aspect_ratio_info: 0,
    video_format: -1,
    color_primaries: 2,
    color_transfer: 2,
    color_matrix: 2,
    display_width: 0,
    display_height: 0,
    display_offsets: [],
    a53_cc: b"",
    afd: -1,
    stereo_3d: "",
    corrupt: false,
    concealed_macroblocks: 0,
    composite_display_flag: false,
    v_axis: false,
    field_sequence: 0,
    sub_carrier: false,
    burst_amplitude: 0,
    sub_carrier_phase: 0,
    data,
  }
}

///|
fn playback_m12_frame(f : @mpeg12.Mpeg12Frame) -> RawVideoFrame {
  {
    width: f.width,
    height: f.height,
    pix_fmt: f.pix_fmt,
    bit_depth: 8,
    log2_chroma_w: f.log2_chroma_w,
    log2_chroma_h: f.log2_chroma_h,
    has_chroma: true,
    interlaced_frame: f.interlaced_frame,
    top_field_first: f.top_field_first,
    repeat_pict: f.repeat_pict,
    temporal_reference: f.temporal_reference,
    pict_type: f.pict_type,
    closed_gop: f.closed_gop,
    frame_rate_num: f.frame_rate_num,
    frame_rate_den: f.frame_rate_den,
    profile: f.profile,
    level: f.level,
    gop_timecode: f.gop_timecode,
    aspect_ratio_info: f.aspect_ratio_info,
    video_format: f.video_format,
    color_primaries: f.color_primaries,
    color_transfer: f.color_transfer,
    color_matrix: f.color_matrix,
    display_width: f.display_width,
    display_height: f.display_height,
    display_offsets: f.display_offsets,
    a53_cc: f.a53_cc,
    afd: f.afd,
    stereo_3d: f.stereo_3d,
    corrupt: f.corrupt,
    concealed_macroblocks: f.concealed_macroblocks,
    composite_display_flag: f.composite_display_flag,
    v_axis: f.v_axis,
    field_sequence: f.field_sequence,
    sub_carrier: f.sub_carrier,
    burst_amplitude: f.burst_amplitude,
    sub_carrier_phase: f.sub_carrier_phase,
    data: f.data,
  }
}

///|
/// Flush the pending HEVC batch (a no-op for the other codecs): join the
/// buffered packets and decode them in one session, the shape the ported
/// entry point is built for.
pub fn VideoDecoder::finish_video(
  self : VideoDecoder,
  pixel_budget? : Int64,
) -> Array[VideoFrame] raise MediaError {
  match self.dec {
    Mpeg12(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.flush() {
        frames.push({ data: Raw(playback_m12_frame(f)) })
      }
      frames
    }
    Mpeg4(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.flush() {
        frames.push({
          data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
        })
      }
      frames
    }
    Rv(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.flush() {
        frames.push({
          data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
        })
      }
      frames
    }
    Rv34(dec) => {
      let frames : Array[VideoFrame] = []
      for f in dec.flush() {
        frames.push({
          data: Raw(playback_yuv420_frame(f.width, f.height, f.data)),
        })
      }
      frames
    }
    Hevc(nal_length_size) => {
      if self.pending.length() == 0 {
        return []
      }
      let joined : Array[Byte] = []
      for p in self.pending {
        for i = 0; i < p.length(); i = i + 1 {
          joined.push(p[i])
        }
      }
      let out = match
        @libavcodec.ff_hevc_decode_frames_ex(
          Bytes::from_array(joined[:]),
          nal_length_size > 0,
          nal_length_size,
          true,
          pixel_budget?,
        ) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      let frames : Array[VideoFrame] = []
      for frame in out {
        frames.push({ data: Hevc(frame), })
      }
      // The batch decoder emits pictures in decode order; present them in
      // POC order, the order FFmpeg's receive_frame yields B-frame streams.
      for i = 0; i < frames.length(); i = i + 1 {
        let mut best = i
        for j = i + 1; j < frames.length(); j = j + 1 {
          if frames[j].poc() < frames[best].poc() {
            best = j
          }
        }
        if best != i {
          let tmp = frames[i]
          frames[i] = frames[best]
          frames[best] = tmp
        }
      }
      frames
    }
    _ => []
  }
}

///|
/// JSON string escaping for the probe renderer (RFC 8259 `"` / `\` and the
/// C0 range; everything else passes through as UTF-8).
pub fn probe_json_escape_for_test(s : String) -> String {
  let bs = "\u005C".get_char(0).unwrap()
  let out = StringBuilder()
  for ch in s {
    let code = ch.to_int()
    if code == 34 {
      out.write_char(bs)
      out.write_char(ch)
    } else if code == 92 {
      out.write_char(bs)
      out.write_char(bs)
    } else if code < 0x20 {
      out.write_char(bs)
      out.write_char('u')
      let hexdigits = "0123456789abcdef"
      out.write_char(hexdigits.get_char((code >> 12) & 15).unwrap())
      out.write_char(hexdigits.get_char((code >> 8) & 15).unwrap())
      out.write_char(hexdigits.get_char((code >> 4) & 15).unwrap())
      out.write_char(hexdigits.get_char(code & 15).unwrap())
    } else {
      out.write_char(ch)
    }
  }
  out.to_string()
}

///|
/// Render the opened file the way `ffprobe -show_format -show_streams`
/// structures its JSON (the CLI `probe` command's payload): a `format`
/// object with the probed name and duration, and one `streams` entry per
/// stream carrying the facade's parameters. Numbers are plain; everything
/// else is escaped.
pub fn MediaFile::probe_json(self : MediaFile) -> String {
  let out = StringBuilder()
  out.write_string("{\n  \"format\": {\n    \"format_name\": \"")
  out.write_string(probe_json_escape_for_test(self.format_name()))
  out.write_string("\",\n    \"nb_streams\": ")
  out.write_string("\{self.streams().length()}")
  let dur = match self.duration_seconds() {
    Some(v) => v.to_string()
    None => "null"
  }
  out.write_string(",\n    \"duration\": ")
  out.write_string(dur)
  out.write_string("\n  },\n  \"streams\": [")
  for i = 0; i < self.streams().length(); i = i + 1 {
    let info = self.streams()[i]
    out.write_string(if i == 0 { "\n    " } else { ",\n    " })
    out.write_string(
      "{\n      \"index\": \{info.index},\n      \"codec_type\": \"",
    )
    let kind = match info.media_type {
      Audio => "audio"
      Video => "video"
      Subtitle => "subtitle"
    }
    out.write_string(kind)
    out.write_string("\",\n      \"codec_name\": \"")
    out.write_string(probe_json_escape_for_test(info.codec_id))
    out.write_string("\"")
    if info.media_type == Audio {
      out.write_string(
        ",\n      \"sample_rate\": \{info.sample_rate},\n      \"channels\": \{info.channels}",
      )
    } else {
      out.write_string(
        ",\n      \"width\": \{info.width},\n      \"height\": \{info.height}",
      )
    }
    out.write_string(",\n      \"has_extradata\": ")
    out.write_string(if info.extradata is Some(_) { "true" } else { "false" })
    out.write_string("\n    }")
  }
  if self.streams().length() > 0 {
    out.write_string("\n  ")
  }
  out.write_string("]\n}")
  out.to_string()
}

///|
/// Open an image sequence, the `image2pipe` demuxer over pictures that are
/// already in memory: `images` holds one encoded PNG, JPEG, DPX or JPEG 2000 per frame,
/// played at 25 frames per second (the FFmpeg default). The codec comes from
/// the first picture.
pub fn MediaFile::open_images(images : Array[Bytes]) -> MediaFile raise MediaError {
  let codec = match images.get(0) {
    Some(image) => av_image2_sniff(image)
    None => ""
  }
  guard codec != "" else {
    raise DemuxError("EINVAL: expected PNG, JPEG, DPX or JPEG 2000")
  }
  let (width, height) = match codec {
    "png" =>
      match images.get(0) {
        Some(image) =>
          if image.length() >= 24 {
            (pb_be32(image, 16).reinterpret_as_int(), pb_be32(image, 20).reinterpret_as_int())
          } else {
            (0, 0)
          }
        None => (0, 0)
      }
    "dpx" =>
      match @libavcodec.av_dpx_decode(images[0]) {
        Ok(image) => (image.width, image.height)
        Err(error) => raise DemuxError(error)
      }
    "jpeg2000" =>
      match @libavcodec.av_jpeg2000_decode(images[0]) {
        Ok(image) => (image.width, image.height)
        Err(error) => raise DemuxError(error)
      }
    _ =>
      match images.get(0) {
        Some(image) => img2_jpeg_size(image)
        None => (0, 0)
      }
  }
  let streams = [
    StreamInfo::{
      index: 0,
      media_type: Video,
      codec_id: codec,
      sample_rate: 0,
      channels: 0,
      width,
      height,
      extradata: None,
      bits_per_coded_sample: 0,
      palette: None,
    },
  ]
  { format_name: "image2pipe", streams, source: ImageSeq(codec, images), cursor: [0] }
}

///|
/// The stream table of raw pictures: one `rawvideo` stream whose `extradata`
/// holds the pixel format name.
fn playback_open_raw_video(
  frames : Array[Bytes],
  width : Int32,
  height : Int32,
  pix_fmt : String,
  frame_rate_num : Int32,
  frame_rate_den : Int32,
  format_name : String,
) -> MediaFile raise MediaError {
  let fmt = match av_raw_pix_fmt(pix_fmt) {
    Some(f) => f
    None => raise DemuxError("EINVAL: unknown pixel format: \{pix_fmt}")
  }
  let streams = [
    StreamInfo::{
      index: 0,
      media_type: Video,
      codec_id: "rawvideo",
      sample_rate: 0,
      channels: 0,
      width,
      height,
      extradata: Some(utf8_from_string(pix_fmt)),
      bits_per_coded_sample: 0,
      palette: None,
    },
  ]
  {
    format_name,
    streams,
    source: RawVideo(fmt, width, height, frame_rate_num, frame_rate_den, frames),
    cursor: [0],
  }
}

///|
/// The `rawvideo` demuxer over a buffer in memory: one stream of pictures of
/// `width` x `height` pixels in `pix_fmt` (`"yuv420p"`, `"rgb24"`, ...), at
/// `fps` frames per second. A partial picture at the end is left out.
pub fn MediaFile::open_raw_video(
  data : Bytes,
  width : Int32,
  height : Int32,
  pix_fmt : String,
  fps~ : Double = 25.0,
) -> MediaFile raise MediaError {
  let frames = match av_rawvideo_split(data, width, height, pix_fmt) {
    Ok(f) => f
    Err(e) => raise DemuxError(e)
  }
  // a rate of `num / den`, `den` below 1001
  let den = 1000
  let num = (fps * den.to_double() + 0.5).to_int()
  if num <= 0 {
    raise DemuxError("EINVAL: frame rate must be positive")
  }
  playback_open_raw_video(
    frames,
    width,
    height,
    pix_fmt,
    st_to_i32(num.to_int64()),
    den,
    "rawvideo",
  )
}

///|
/// The chroma site of the TIFF YCbCr layouts.
fn tiff_log2_chroma(pix_fmt : String) -> (Int, Int) {
  match pix_fmt {
    "yuv422p" => (1, 0)
    "yuv411p" => (2, 0)
    "yuv440p" => (0, 1)
    "yuv420p" => (1, 1)
    "yuv410p" => (2, 2)
    _ => (0, 0)
  }
}
///|
/// Matroska VfW H.264 without CodecPrivate extradata is Annex B: like the
/// AVI path, seed the decoder from the first packet that starts with a start
/// code (the first access unit carries SPS/PPS).
fn playback_mkv_h264_seed(mh : MatroskaHeader, index : Int32) -> Bytes? {
  for pkt in mh.packets {
    if pkt.stream_index == index && pkt.data.length() > 4 {
      if avi_h264_annexb_payload(pkt.data) {
        return Some(pkt.data)
      }
      return None
    }
  }
  None
}
///|
/// Open Matroska audio decoders that need fields from the `A_MS/ACM`
/// WAVEFORMATEX (`block_align`, `bit_rate`, extradata); other codecs use
/// the generic `AudioDecoder::open`.
fn playback_mkv_audio_decoder(
  track : MkvTrack,
  info : StreamInfo,
) -> AudioDecoder raise MediaError {
  let extra = match info.extradata {
    Some(v) => v
    None => b""
  }
  match info.codec_id {
    "adpcm_ms"
    | "adpcm_ima_wav"
    | "adpcm_ima_dk3"
    | "adpcm_ima_dk4" =>
      match
        @libavcodec.adpcm_decoder_new(
          info.codec_id,
          info.channels,
          block_align=track.block_align,
          bits_per_coded_sample=track.bits_per_coded_sample,
        ) {
        Ok(dec) =>
          {
            dec: Adpcm(dec),
            channels: info.channels,
            sample_rate: info.sample_rate,
          }
        Err(e) => raise DecodeError(e)
      }
    "wmav1" | "wmav2" => {
      let version = if info.codec_id == "wmav1" { 1 } else { 2 }
      let offset = if version == 1 { 2 } else { 4 }
      let flags2 = if extra.length() >= offset + 2 {
        extra[offset].to_int() | (extra[offset + 1].to_int() << 8)
      } else {
        0
      }
      let flags2 = if version == 2 && extra.length() >= 8 && flags2 == 0xD {
        flags2 & -5
      } else {
        flags2
      }
      let dec = match
        @libavcodec.wma_decoder_new(
          version,
          info.sample_rate,
          info.channels,
          track.bit_rate,
          track.block_align,
          flags2,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: Wma(dec, Ref(dec.frame_len * 2)),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "wmapro" => {
      let dec = match
        @libavcodec.wmapro_decoder_new(
          extra,
          info.sample_rate,
          info.channels,
          track.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaPro(dec, Ref([])),
        channels: dec.channels(),
        sample_rate: info.sample_rate,
      }
    }
    "wmalossless" => {
      let dec = match
        @libavcodec.wmalossless_decoder_new(
          extra,
          info.sample_rate,
          info.channels,
          track.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaLossless(dec, Ref([])),
        channels: info.channels,
        sample_rate: info.sample_rate,
      }
    }
    "wmavoice" => {
      let dec = match
        @libavcodec.wmavoice_decoder_new(
          extra,
          info.sample_rate,
          track.block_align,
        ) {
        Ok(dec) => dec
        Err(e) => raise DecodeError(e)
      }
      {
        dec: WmaVoice(dec, Ref([])),
        channels: 1,
        sample_rate: info.sample_rate,
      }
    }
    "atrac3" => {
      let dec = playback_open_atrac3(info, track.block_align, extra)
      { dec, channels: info.channels, sample_rate: info.sample_rate }
    }
    "adpcm_g726" => {
      guard info.channels == 1 else {
        raise UnsupportedCodec("multichannel G.726")
      }
      let dec = match
        @libavcodec.g726_decoder_new(track.bits_per_coded_sample) {
        Ok(v) => v
        Err(e) => raise DecodeError(e)
      }
      { dec: G726(dec), channels: 1, sample_rate: info.sample_rate, }
    }
    _ => AudioDecoder::open(info)
  }
}
///|
/// Keep only the VPS/SPS/PPS NAL units of an Annex B HEVC stream as a seed.
/// An Annex B extradata from the TS demuxer carries the first access unit
/// (parameter sets plus its slices), and the same payload is also delivered
/// as the first packet; seeding the whole access unit would decode that
/// picture twice and fail the batch decoder. Returns `None` when no
/// parameter set is present.
fn playback_hevc_annexb_paramsets(data : Bytes) -> Bytes? {
  let n = data.length()
  let prefix_starts : Array[Int32] = []
  let data_starts : Array[Int32] = []
  let mut i = 0
  while i + 3 <= n {
    if data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 1 {
      prefix_starts.push(i)
      data_starts.push(i + 3)
      i += 3
    } else if i + 4 <= n &&
      data[i].to_int() == 0 &&
      data[i + 1].to_int() == 0 &&
      data[i + 2].to_int() == 0 &&
      data[i + 3].to_int() == 1 {
      prefix_starts.push(i)
      data_starts.push(i + 4)
      i += 4
    } else {
      i += 1
    }
  }
  let out : Array[Byte] = []
  for j, start in data_starts {
    let end = if j + 1 < prefix_starts.length() {
      prefix_starts[j + 1]
    } else {
      n
    }
    if start < end {
      let nal_type = (data[start].to_int() >> 1) & 0x3F
      if nal_type >= 32 && nal_type <= 34 {
        out.push(b'\x00')
        out.push(b'\x00')
        out.push(b'\x00')
        out.push(b'\x01')
        for k = start; k < end; k = k + 1 {
          out.push(data[k])
        }
      }
    }
  }
  if out.length() == 0 {
    None
  } else {
    Some(Bytes::from_array(out))
  }
}
