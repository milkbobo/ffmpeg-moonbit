// Ported from FFmpeg n9.0.3 (D:/project/FFmpeg), fftools/ffprobe.c
// (`opt_formats`, `opt_demuxers`, `opt_muxers`, `print_format_list`): the
// lists `-formats`, `-demuxers` and `-muxers` print, restricted to the
// formats this port implements (the demuxers registered for probing; the
// output formats of `av_remux_to` and libavformat's other muxers). Generated
// by scratch/lists/gen.py from the reference lists; do not edit by hand.
// Copyright (c) 2007-2010 Stefano Sabatini
// MoonBit port by the project contributors, 2026-12-27.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including implied warranties of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.

///|
/// Name, demuxing flags, muxing flags, the long name of `-demuxers` /
/// `-muxers` and the one of `-formats`, in the reference's order (flags are
/// three characters: D or E, E or the device mark, a space).
fn ffprobe_format_rows() -> Array[(String, String, String, String, String, String)] {
  [
  ("aa", "D  ", "   ", "Audible AA format files", "", "Audible AA format files"),
  ("aac", "D  ", "   ", "raw ADTS AAC (Advanced Audio Coding)", "", "raw ADTS AAC (Advanced Audio Coding)"),
  ("aax", "D  ", "   ", "CRI AAX", "", "CRI AAX"),
  ("ac3", "D  ", "   ", "raw AC-3", "", "raw AC-3"),
  ("ads", "D  ", "   ", "Sony PS2 ADS", "", "Sony PS2 ADS"),
  ("adts", "   ", " E ", "", "ADTS AAC (Advanced Audio Coding)", "ADTS AAC (Advanced Audio Coding)"),
  ("adx", "D  ", "   ", "CRI ADX", "", "CRI ADX"),
  ("aea", "D  ", "   ", "MD STUDIO audio", "", "MD STUDIO audio"),
  ("aiff", "D  ", " E ", "Audio IFF", "Audio IFF", "Audio IFF"),
  ("aix", "D  ", "   ", "CRI AIX", "", "CRI AIX"),
  ("alp", "D  ", "   ", "LEGO Racers ALP", "", "LEGO Racers ALP"),
  ("amr", "D  ", " E ", "3GPP AMR", "3GPP AMR", "3GPP AMR"),
  ("apc", "D  ", "   ", "CRYO APC", "", "CRYO APC"),
  ("ape", "D  ", "   ", "Monkey's Audio", "", "Monkey's Audio"),
  ("apm", "D  ", "   ", "Ubisoft Rayman 2 APM", "", "Ubisoft Rayman 2 APM"),
  ("aptx", "D  ", "   ", "raw aptX", "", "raw aptX (Audio Processing Technology for Bluetooth)"),
  ("aptx_hd", "D  ", "   ", "raw aptX HD", "", "raw aptX HD (Audio Processing Technology for Bluetooth)"),
  ("argo_asf", "D  ", "   ", "Argonaut Games ASF", "", "Argonaut Games ASF"),
  ("argo_cvg", "D  ", "   ", "Argonaut Games CVG", "", "Argonaut Games CVG"),
  ("asf", "D  ", " E ", "ASF (Advanced / Active Streaming Format)", "ASF (Advanced / Active Streaming Format)", "ASF (Advanced / Active Streaming Format)"),
  ("ast", "D  ", "   ", "AST (Audio Stream)", "", "AST (Audio Stream)"),
  ("au", "D  ", " E ", "Sun AU", "Sun AU", "Sun AU"),
  ("avi", "D  ", " E ", "AVI (Audio Video Interleaved)", "AVI (Audio Video Interleaved)", "AVI (Audio Video Interleaved)"),
  ("avr", "D  ", "   ", "AVR (Audio Visual Research)", "", "AVR (Audio Visual Research)"),
  ("bfstm", "D  ", "   ", "BFSTM (Binary Cafe Stream)", "", "BFSTM (Binary Cafe Stream)"),
  ("bmp_pipe", "D  ", "   ", "piped bmp sequence", "", "piped bmp sequence"),
  ("boa", "D  ", "   ", "Black Ops Audio", "", "Black Ops Audio"),
  ("brstm", "D  ", "   ", "BRSTM (Binary Revolution Stream)", "", "BRSTM (Binary Revolution Stream)"),
  ("caf", "D  ", " E ", "Apple CAF (Core Audio Format)", "Apple CAF (Core Audio Format)", "Apple CAF (Core Audio Format)"),
  ("concat", "D  ", "   ", "Virtual concatenation script", "", "Virtual concatenation script"),
  ("dash", "D  ", "   ", "Dynamic Adaptive Streaming over HTTP", "", "DASH Muxer"),
  ("daud", "D  ", "   ", "D-Cinema audio", "", "D-Cinema audio"),
  ("dcstr", "D  ", "   ", "Sega DC STR", "", "Sega DC STR"),
  ("dds_pipe", "D  ", "   ", "piped dds sequence", "", "piped dds sequence"),
  ("derf", "D  ", "   ", "Xilam DERF", "", "Xilam DERF"),
  ("dfpwm", "D  ", "   ", "raw DFPWM1a", "", "raw DFPWM1a"),
  ("dpx_pipe", "D  ", "   ", "piped dpx sequence", "", "piped dpx sequence"),
  ("dsf", "D  ", "   ", "DSD Stream File (DSF)", "", "DSD Stream File (DSF)"),
  ("dts", "D  ", "   ", "raw DTS", "", "raw DTS"),
  ("dtshd", "D  ", "   ", "raw DTS-HD", "", "raw DTS-HD"),
  ("eac3", "D  ", "   ", "raw E-AC-3", "", "raw E-AC-3"),
  ("epaf", "D  ", "   ", "Ensoniq Paris Audio File", "", "Ensoniq Paris Audio File"),
  ("film_cpk", "D  ", "   ", "Sega FILM / CPK", "", "Sega FILM / CPK"),
  ("flac", "D  ", " E ", "raw FLAC", "raw FLAC", "raw FLAC"),
  ("flv", "D  ", " E ", "FLV (Flash Video)", "FLV (Flash Video)", "FLV (Flash Video)"),
  ("fsb", "D  ", "   ", "FMOD Sample Bank", "", "FMOD Sample Bank"),
  ("fwse", "D  ", "   ", "Capcom's MT Framework sound", "", "Capcom's MT Framework sound"),
  ("g722", "D  ", "   ", "raw G.722", "", "raw G.722"),
  ("g723_1", "D  ", "   ", "G.723.1", "", "raw G.723.1"),
  ("g726", "D  ", "   ", "raw big-endian G.726 (\"left aligned\")", "", "raw big-endian G.726 (\"left-justified\")"),
  ("g726le", "D  ", "   ", "raw little-endian G.726 (\"right aligned\")", "", "raw little-endian G.726 (\"right-justified\")"),
  ("gdv", "D  ", "   ", "Gremlin Digital Video", "", "Gremlin Digital Video"),
  ("genh", "D  ", "   ", "GENeric Header", "", "GENeric Header"),
  ("gif", "D  ", "   ", "CompuServe Graphics Interchange Format (GIF)", "", "CompuServe Graphics Interchange Format (GIF)"),
  ("gsm", "D  ", "   ", "raw GSM", "", "raw GSM"),
  ("gxf", "D  ", "   ", "GXF (General eXchange Format)", "", "GXF (General eXchange Format)"),
  ("h264", "D  ", "   ", "raw H.264 video", "", "raw H.264 video"),
  ("hdr_pipe", "D  ", "   ", "piped hdr sequence", "", "piped hdr sequence"),
  ("hls", "D  ", "   ", "Apple HTTP Live Streaming", "", "Apple HTTP Live Streaming"),
  ("ico", "D  ", "   ", "Microsoft Windows ICO", "", "Microsoft Windows ICO"),
  ("iff", "D  ", "   ", "IFF (Interchange File Format)", "", "IFF (Interchange File Format)"),
  ("ircam", "D  ", "   ", "Berkeley/IRCAM/CARL Sound Format", "", "Berkeley/IRCAM/CARL Sound Format"),
  ("iss", "D  ", "   ", "Funcom ISS", "", "Funcom ISS"),
  ("ivf", "D  ", " E ", "On2 IVF", "On2 IVF", "On2 IVF"),
  ("j2k_pipe", "D  ", "   ", "piped j2k sequence", "", "piped j2k sequence"),
  ("jpeg_pipe", "D  ", "   ", "piped jpeg sequence", "", "piped jpeg sequence"),
  ("jpegls_pipe", "D  ", "   ", "piped jpegls sequence", "", "piped jpegls sequence"),
  ("kvag", "D  ", "   ", "Simon & Schuster Interactive VAG", "", "Simon & Schuster Interactive VAG"),
  ("loas", "D  ", "   ", "LOAS AudioSyncStream", "", "LOAS AudioSyncStream"),
  ("lxf", "D  ", "   ", "VR native stream (LXF)", "", "VR native stream (LXF)"),
  ("matroska", "   ", " E ", "", "Matroska", "Matroska"),
  ("matroska,webm", "D  ", "   ", "Matroska / WebM", "", "Matroska / WebM"),
  ("mca", "D  ", "   ", "MCA Audio Format", "", "MCA Audio Format"),
  ("mlp", "D  ", "   ", "raw MLP", "", "raw MLP"),
  ("mmf", "D  ", "   ", "Yamaha SMAF", "", "Yamaha SMAF"),
  ("mov,mp4,m4a,3gp,3g2,mj2", "D  ", "   ", "QuickTime / MOV", "", "QuickTime / MOV"),
  ("mp3", "D  ", " E ", "MP2/3 (MPEG audio layer 2/3)", "MP3 (MPEG audio layer 3)", "MP3 (MPEG audio layer 3)"),
  ("mp4", "   ", " E ", "", "MP4 (MPEG-4 Part 14)", "MP4 (MPEG-4 Part 14)"),
  ("mpc", "D  ", "   ", "Musepack", "", "Musepack"),
  ("mpc8", "D  ", "   ", "Musepack SV8", "", "Musepack SV8"),
  ("mpeg", "D  ", "   ", "MPEG-PS (MPEG-2 Program Stream)", "", "MPEG-1 Systems / MPEG program stream"),
  ("mpegts", "D  ", " E ", "MPEG-TS (MPEG-2 Transport Stream)", "MPEG-TS (MPEG-2 Transport Stream)", "MPEG-TS (MPEG-2 Transport Stream)"),
  ("mpegvideo", "D  ", "   ", "raw MPEG video", "", "raw MPEG video"),
  ("msf", "D  ", "   ", "Sony PS3 MSF", "", "Sony PS3 MSF"),
  ("musx", "D  ", "   ", "Eurocom MUSX", "", "Eurocom MUSX"),
  ("mv", "D  ", "   ", "Silicon Graphics Movie", "", "Silicon Graphics Movie"),
  ("mxf", "D  ", " E ", "MXF (Material eXchange Format)", "MXF (Material eXchange Format)", "MXF (Material eXchange Format)"),
  ("nistsphere", "D  ", "   ", "NIST SPeech HEader REsources", "", "NIST SPeech HEader REsources"),
  ("nsp", "D  ", "   ", "Computerized Speech Lab NSP", "", "Computerized Speech Lab NSP"),
  ("nut", "D  ", " E ", "NUT", "NUT", "NUT"),
  ("nuv", "D  ", "   ", "NuppelVideo", "", "NuppelVideo"),
  ("ogg", "D  ", " E ", "Ogg", "Ogg", "Ogg"),
  ("oma", "D  ", "   ", "Sony OpenMG audio", "", "Sony OpenMG audio"),
  ("pcx_pipe", "D  ", "   ", "piped pcx sequence", "", "piped pcx sequence"),
  ("png_pipe", "D  ", "   ", "piped png sequence", "", "piped png sequence"),
  ("pp_bnk", "D  ", "   ", "Pro Pinball Series Soundbank", "", "Pro Pinball Series Soundbank"),
  ("pvf", "D  ", "   ", "PVF (Portable Voice Format)", "", "PVF (Portable Voice Format)"),
  ("qoa", "D  ", "   ", "QOA", "", "QOA"),
  ("qoi_pipe", "D  ", "   ", "piped qoi sequence", "", "piped qoi sequence"),
  ("redspark", "D  ", "   ", "RedSpark", "", "RedSpark"),
  ("rm", "D  ", "   ", "RealMedia", "", "RealMedia"),
  ("roq", "D  ", "   ", "id RoQ", "", "raw id RoQ"),
  ("rsd", "D  ", "   ", "GameCube RSD", "", "GameCube RSD"),
  ("rso", "D  ", "   ", "Lego Mindstorms RSO", "", "Lego Mindstorms RSO"),
  ("sbc", "D  ", "   ", "raw SBC (low-complexity subband codec)", "", "raw SBC"),
  ("scd", "D  ", "   ", "Square Enix SCD", "", "Square Enix SCD"),
  ("sds", "D  ", "   ", "MIDI Sample Dump Standard", "", "MIDI Sample Dump Standard"),
  ("sdx", "D  ", "   ", "Sample Dump eXchange", "", "Sample Dump eXchange"),
  ("sgi_pipe", "D  ", "   ", "piped sgi sequence", "", "piped sgi sequence"),
  ("shn", "D  ", "   ", "raw Shorten", "", "raw Shorten"),
  ("siff", "D  ", "   ", "Beam Software SIFF", "", "Beam Software SIFF"),
  ("smjpeg", "D  ", "   ", "Loki SDL MJPEG", "", "Loki SDL MJPEG"),
  ("sol", "D  ", "   ", "Sierra SOL", "", "Sierra SOL"),
  ("sox", "D  ", "   ", "SoX (Sound eXchange) native", "", "SoX (Sound eXchange) native"),
  ("spdif", "D  ", "   ", "IEC 61937 (compressed data in S/PDIF)", "", "IEC 61937 (used on S/PDIF - IEC958)"),
  ("srt", "D  ", "   ", "SubRip subtitle", "", "SubRip subtitle"),
  ("sunrast_pipe", "D  ", "   ", "piped sunrast sequence", "", "piped sunrast sequence"),
  ("svag", "D  ", "   ", "Konami PS2 SVAG", "", "Konami PS2 SVAG"),
  ("svs", "D  ", "   ", "Square SVS", "", "Square SVS"),
  ("swf", "D  ", "   ", "SWF (ShockWave Flash)", "", "SWF (ShockWave Flash)"),
  ("tak", "D  ", "   ", "raw TAK", "", "raw TAK"),
  ("thp", "D  ", "   ", "THP", "", "THP"),
  ("tiff_pipe", "D  ", "   ", "piped tiff sequence", "", "piped tiff sequence"),
  ("truehd", "D  ", "   ", "raw TrueHD", "", "raw TrueHD"),
  ("tta", "D  ", "   ", "TTA (True Audio)", "", "TTA (True Audio)"),
  ("vag", "D  ", "   ", "Sony PS2 VAG", "", "Sony PS2 VAG"),
  ("vivo", "D  ", "   ", "Vivo", "", "Vivo"),
  ("vob", "   ", " E ", "", "MPEG-2 PS (VOB)", "MPEG-2 PS (VOB)"),
  ("voc", "D  ", "   ", "Creative Voice", "", "Creative Voice"),
  ("vpk", "D  ", "   ", "Sony PS2 VPK", "", "Sony PS2 VPK"),
  ("w64", "D  ", "   ", "Sony Wave64", "", "Sony Wave64"),
  ("wady", "D  ", "   ", "Marble WADY", "", "Marble WADY"),
  ("wav", "D  ", " E ", "WAV / WAVE (Waveform Audio)", "WAV / WAVE (Waveform Audio)", "WAV / WAVE (Waveform Audio)"),
  ("webm", "   ", " E ", "", "WebM", "WebM"),
  ("webvtt", "D  ", "   ", "WebVTT subtitle", "", "WebVTT subtitle"),
  ("wsaud", "D  ", "   ", "Westwood Studios audio", "", "Westwood Studios audio"),
  ("wsd", "D  ", "   ", "Wideband Single-bit Data (WSD)", "", "Wideband Single-bit Data (WSD)"),
  ("wsvqa", "D  ", "   ", "Westwood Studios VQA", "", "Westwood Studios VQA"),
  ("wv", "D  ", "   ", "WavPack", "", "raw WavPack"),
  ("wve", "D  ", "   ", "Psion 3 audio", "", "Psion 3 audio"),
  ("xvag", "D  ", "   ", "Sony PS3 XVAG", "", "Sony PS3 XVAG"),
  ("xwma", "D  ", "   ", "Microsoft xWMA", "", "Microsoft xWMA"),
  ("yuv4mpegpipe", "D  ", "   ", "YUV4MPEG pipe", "", "YUV4MPEG pipe"),
  ("pnm_pipe", "D  ", "   ", "piped pnm sequence", "", "piped pnm sequence"),
  ]
}

///|
/// The text `-formats` (`"formats"`), `-demuxers` or `-muxers` prints.
pub fn ffprobe_format_list(which : String) -> String {
  let out = StringBuilder()
  out.write_string(
    "Formats:\n D.. = Demuxing supported\n .E. = Muxing supported\n ..d = Is a device\n ---\n",
  )
  for row in ffprobe_format_rows() {
    let (name, demux, mux, long_d, long_m, long_f) = row
    let keep = which is "formats" ||
      (which is "demuxers" && demux != "   ") ||
      (which is "muxers" && mux != "   ")
    if keep {
      let flags = if which is "demuxers" {
        demux
      } else if which is "muxers" {
        mux
      } else {
        (if demux[0] is 'D' { "D" } else { " " }) +
        (if mux[1] is 'E' { "E" } else { " " }) +
        " "
      }
      out.write_char(' ')
      out.write_string(flags)
      out.write_char(' ')
      out.write_string(name)
      // one space at least between a long name column and the description
      for _ in 0..<(if name.length() < 16 { 16 - name.length() } else { 1 }) {
        out.write_char(' ')
      }
      out.write_string(
        if which is "formats" { long_f } else if which is "demuxers" { long_d } else { long_m },
      )
      out.write_char('\n')
    }
  }
  out.to_string()
}
