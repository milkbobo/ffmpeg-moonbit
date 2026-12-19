# Using the MoonFFmpeg restricted source libraries

The npm README documents the CLI and JavaScript operations. This guide covers the MoonBit libraries in this source release. Build and run the examples from the root of the corresponding source checkout. The [format inventory](../doc/FORMAT_DISTRIBUTION.md) records direction and profile support.

## Build and look up an API

Run `moon doc --serve` from the snapshot root and open the address it prints. It serves the public functions, methods, signatures and source comments for every package, including packages that do not appear in the JavaScript or CLI API. To build a particular package, run `moon build --target wasm --release restricted/<package>`. To run its tests, use `moon test --target wasm restricted/<package>`.

For a MoonBit application in the checkout, add imports to its `moon.pkg` as follows. Add only the directional packages the app uses.

```moonbit
import {
  "milkbobo/ffmpeg-moonbit/restricted/image_decode" @images,
  "milkbobo/ffmpeg-moonbit/restricted/format_decode" @readers,
  "milkbobo/ffmpeg-moonbit/restricted/format_encode" @writers,
}
```

The examples below use aliases. For paths and samples in another application, use that application's filesystem I/O to obtain `Bytes` and write returned bytes. In application code, handle `Err` from input parsing and file writes. The examples use `unwrap()` to keep the data flow visible.

## Still images and animation

Use the matching decoder in [image_decode](image_decode) and encoder in [image_encode](image_encode). Supply the entire file for the one-shot decoders. Preserve dimensions, pixel format, row layout and palette when passing decoded pixels to an encoder. Pixel formats do not imply a conversion between RGB, BGR and YUV.

| Input | MoonBit entry point and usage |
| --- | --- |
| PNG | `av_png_decode_ex(file, true)` retains indexed pixels and palette. Use `av_png_encode(width, height, pixels, format=...)` with a supported input format. |
| APNG | `av_apng_decode(file)` returns the animation. Keep frame timing and play count when working with `av_apng_encode`. The npm `decode` call returns the default PNG image. |
| GIF | `av_gif_open(file)` yields the packet list and frame delays. Feed packets in order to one `gif_decoder_new()` session and retain each decoded screen image. Use `gif_encoder_new` and finish the encoded image stream with its GIF trailer when writing a GIF. |
| QOI | `av_qoi_decode(file)` returns dimensions, format and pixels. Pass that image to `av_qoi_encode`. Use RGB24 or RGBA for new input. |
| PNM | `av_pnm_decode(file)` parses PBM, PGM, PPM or PAM. `av_pnm_encode` writes P4/P5/P6 from its accepted planar or packed sample format. Read the bit depth and pixel format separately. |
| BMP, PCX, DPX | Use `av_bmp_decode(file)`, `av_pcx_decode(file[:])` or `av_dpx_decode(file[:])`. Their corresponding `av_*_encode` APIs take dimensions and a native-format pixel buffer. Preserve BMP palette entries when encoding indexed pixels; pass them as the `palette` argument (1024 BGRA bytes) through `encode_image`, `encodeImage` or `encode-image`. |
| TGA, Sun Raster, SGI | Call `av_targa_decode`, `av_sunrast_decode` or `av_sgi_decode`. Pass the returned image to the corresponding encoder and set its `rle` option as needed; the same `rle` switch is exposed through `encode_image`, `encodeImage` and `encode-image`. TGA and SunRaster `pal8` take the same 1024-byte BGRA `palette` input. |
| TIFF | `av_tiff_decode(file)` provides pixels, palette and depth. Construct a `TiffEncImage` with the dimensions, format, pixels and palette and pass it to `av_tiff_encode`. Pick a supported compression from the encoder documentation (`packbits`, `raw`, `lzw` or `deflate`). Compression, `dpi` and `software` are also exposed through `encode_image`, `encodeImage` and `encode-image`. |
| Radiance HDR | `av_hdr_decode(file)` returns little-endian float32 planes in G, B, R order. `av_hdr_encode` accepts the same shape. |
| JPEG/MJPEG | `av_mjpeg_decode` exposes visible plane dimensions and planar samples. Pass the matching planes and layout (`rgb24`, `gray`, `yuvj420p`, `yuvj422p` or `yuvj444p`) to `av_mjpeg_encode` for baseline JPEG output. |
| JPEG-LS and JPEG 2000 Part 1 | Use the JPEG-LS and JPEG 2000 decoder modules for coded image bytes. JPEG 2000 accepts a codestream or JP2 file via `av_jpeg2000_decode`; honor the native pixel layout and optional palette. 5/3 lossless layouts match FFmpeg byte-for-byte; 9/7 irreversible results can differ by 1 LSB on isolated samples. |
| DDS | `av_dds_decode(file[:])` returns the visible width, height, packed pixels in its reported format and (for `pal8`) the 1024-byte palette. It supports DXT1–5, ATI1/2, BC1–5, DX10 uncompressed formats, UYVY/YUY2, 8-bit and 4-bit `pal8` (4-bit palettes are zero-padded to 1024 bytes), `G1  ` monochrome (`monob`) and AEXP/YCoCg/normal-map/swizzle post-processing. |

## Audio

Keep one decoder or encoder session per stream for stateful codecs. Pass packet boundaries supplied by the matching container reader and pass codec extradata when the constructor requires it. For raw PCM, retain its signedness, channel count, byte order, sample rate and interleaving. Frame lengths count PCM sample frames unless the specific signature documents bytes.

| Family | How to use the source library |
| --- | --- |
| WAV and Wave64 | `wav_decode.pcm_wav_read` reads integer RIFF/WAVE samples. `wav_encode.pcm_wav_write` wraps the resulting PCM struct. For Wave64, use `format_decode.w64_pcm_open` to examine the payload and `format_encode.w64_muxer_new` for writing. |
| Native FLAC and Ogg FLAC | `audio_decode.ff_flac_decode` reads native FLAC; `flac_decode_packet` handles container packets with STREAMINFO. `audio_encode.flac_encode` takes signed interleaved samples, channels, sample rate and valid bit depth. For Ogg, use `av_ogg_flac_open` or `ogg_flac_muxer_new` with STREAMINFO and the FLAC frames. |
| MP1, MP2, MP3 | Use the MPEG audio frame index and the matching decoder. MP3 encoding starts with `mp3_encode_config` and `mp3_encoder_new` (CBR; `Mp3Encoder::set_bit_rate` switches the per-frame bitrate for VBR), and `audio_encode.wav_to_mp3_vbr` produces quality 0–9 VBR streams (optional Xing frame and ID3v2.4 tags via `wav_to_mp3_vbr_tagged`); MP2 uses its encoder in `audio_encode`. Preserve rate, mode and packet boundaries when remuxing. |
| Vorbis and Speex | Read Ogg packets with the corresponding `format_decode` reader. For Vorbis initialize from identification/comment/setup headers, feed the packets in order and use container timing for end trim. Vorbis encoding uses `vorbis_encoder_new`, then `ogg_vorbis_muxer_new` if an Ogg file is required. Speex is a decoder path. |
| PCM and telephony | Select the exact PCM, G.711, G.722, G.726, G.723.1, GSM, SBC/mSBC, classic aptX or DFPWM module. Supply its rate, channel layout, bit width or mode explicitly. The write side provides only the codecs with modules in `audio_encode`. |
| ADPCM and DPCM | Use the format-specific block decoder, for example `adpcm_decoder_new` and `decode_block`. Supply the block size and channels from the enclosing file. Use a corresponding ADPCM/RoQ encoder where provided; the WAV writer covers IMA WAV, MS, Yamaha, OKI, CT, DK4 and DK3 blocks. |
| Lossless and archival | ALAC, WavPack, TTA and QOA have read and write directions. Shorten, APE, MLP/TrueHD and DST have decode APIs. Keep block sizes and track metadata supplied by the reader; do not concatenate packets before decoding unless the API accepts a full stream. CAF containers are decoded by `caf_alac_to_wav` (ALAC), `caf_ima4_to_wav` (Apple IMA4) and `caf_pcm_to_wav` (linear PCM), and written by `wav_to_caf_alac` and `wav_to_caf_pcm`. |
| Other audio | Musepack SV7/SV8, WMA families, MACE, MSN Siren, DSD, RealAudio 14.4/28.8, ATRAC1, ATRAC3 and ATRAC3AL base layer have distinct decoders. Use the exact codec/profile and initialize using its track parameters. WMA v1/v2 also have encoders. Audio-only Matroska tracks for FLAC/Vorbis/MP1/MP2/MP3/ALAC, Speex (`A_MS/ACM`, `speex_to_mkv`, `mkv_speex_to_wav`), TTA (`A_TTA1`, `tta_to_mkv`, `mkv_tta_to_wav`), WavPack (`A_WAVPACK4`, `wavpack_to_mkv`, `mkv_wavpack_to_wav`) and integer or IEEE-float PCM (`A_PCM/INT/LIT`/`BIG`, `A_PCM/FLOAT/IEEE`) are produced and decoded through the media helpers (`wav_to_mkv_pcm`, `mkv_pcm_to_wav`). |

The public signatures and per-family sample and packet types are in [audio_decode](audio_decode) and [audio_encode](audio_encode).

## Video decoder sessions

Open the corresponding codec package and initialize one decoder per stream. Pass packets in decoding order, collect every returned frame, and call `flush()` at end of stream where implemented. A call can return zero or multiple frames. Use the returned dimensions and pixel format to calculate strides. Reinitialize after a discontinuity unless the decoder documents a reset operation.

| Format | Session setup and input |
| --- | --- |
| H.261 | `H261Decoder::new()`; supply coded H.261 pictures. |
| H.263 and FLV1 | `H263Decoder::new()` for H.263, or `H263Decoder::new_flv1()` for Sorenson Spark payloads. |
| MPEG-4 Part 2 | `Mpeg4Decoder::new()`; call `parse_extradata` for a separate VOL header, then `decode` on VOP packets. Flush delayed pictures. `read_vop_timing` returns per-packet VOP timing and picture type; `media.mpeg4_to_mkv` wraps a raw `.m4v` stream in Matroska (`V_MPEG4/ISO/ASP`, stream copy) and `media.mkv_to_m4v` / `media.mkv_to_mjpeg` extract the raw MPEG-4 or concatenated JPEG stream back from a Matroska track, and `media.mjpeg_to_mkv` wraps a JPEG stream in a `V_MJPEG` Matroska track; `media.mkv_to_png` / `media.png_to_mkv` convert a Matroska MPNG still track to/from a concatenated PNG stream; `media.mkv_decode_frames` decodes the MPEG-4 (`V_MPEG4/ISO/*`, packed yuv420p), MJPEG (`V_MJPEG`, native JPEG planes) or PNG still (`V_MS/VFW/FOURCC` MPNG, `decode` images) video track of a Matroska/WebM file. |
| DV/DVCPRO | `DvDecoder::new()`; feed complete DV frames. Use the reported chroma sampling when reading planes. |
| Theora or VP3 | `TheoraDecoder::new()` with Theora header extradata, or `new_vp3` with the VP3 dimensions and version. Feed packet bodies; use the Ogg reader for Theora packet boundaries. |
| MSMPEG4, WMV7 and WMV8 | Select `new_msmpeg4v1`, `new_msmpeg4v2`, `new_msmpeg4v3`, `new_wmv1` or `new_wmv2` and give the coded dimensions. Pass WMV2 extradata to `parse_extradata`. |
| RealVideo | Use `RvDecoder::new_rv10` or `new_rv20`, or `Rv34Decoder::new_rv30` or `new_rv40`. Configure from track data and pass the reassembled coded frame with its slice table as documented by the decoder. |
| Legacy codecs | Select `CinepakDecoder`, `QtrleDecoder`, `RpzaDecoder`, `SmcDecoder`, `MsrleDecoder`, `Msvideo1Decoder`, `TsccDecoder` or `EightBpsDecoder`. Pass the track dimensions and bit depth and, where applicable, palette or compression metadata. Output is packed RGB24. |

See the [video decoder packages](video_decode) for profile limits and frame types. The restricted decoder libraries do not require the complete playback facade.

## Containers, subtitles and utilities

- Use [format_decode](format_decode) to open supported AIFF, AU, Wave64, IRCAM, SoX, NIST SPHERE, AVR, Psion WVE, Yamaha SMAF MMF, Sierra SOL, CRYO APC, Amiga MAUD, Xilam DERF/WADY, raw or containerized PCM, image sequences, raw coded audio, Ogg and Y4M inputs. The results expose stream fields and packet offsets or payload bytes. Keep time bases when converting timestamps. The media helper `probe_media(bytes)` inspects these containers and returns an ffprobe-style JSON envelope shared by the JS and CLI `probe` commands. Video probes also cover AVI, MOV/MP4, FLV, RealMedia, raw DV and raw MPEG-4 (.m4v) containers, plus Ogg Theora, SIFF VBV1, Westwood VQA and LXF DV/MJPEG video streams, with dimensions, pixel format and frame rate. Audio probes cover MP4/M4A/MOV tracks for ALAC (`alac`), Apple IMA4 (`adpcm_ima_qt`), `mp4a` (AAC with AudioSpecificConfig channels, or MP3/AC3/E-AC3/DTS/Vorbis from the `esds` object type), MOV PCM (`sowt`/`twos`/`raw `/`in24`/`in32`/`fl32`/`fl64`/`alaw`/`ulaw`), `.mp3`, `ac-3`/`ec-3`, `Opus`/`fLaC`, `dtsc`/`mlpa`/`agsm`/`MAC3`/`MAC6` and WAV-tag (`ms..`) sample entries such as FLAC and ADPCM; duration comes from `mdhd` and sample counts from `stsz` without resolving payload ranges. `media.mov_decode_frames` decodes MOV/MP4 MJPEG (`jpeg`/`mjpa`/`mjpg` sample entries) tracks to planar yuvj420p/yuvj422p/yuvj444p/gray frames, and MOV/MP4 video probes report MJPEG pix_fmt from the first JPEG SOF. `media.avi_decode_frames` decodes AVI MJPEG (`MJPG`/`mjpg`/`JPEG`/`jpeg`) streams the same way, and AVI probes report its pix_fmt from the first JPEG SOF.
- Use [format_encode](format_encode) to write supported AIFF/AU/WAV/Wave64, IVF, SWF, WavPack, Ogg audio, Ogg Theora packets, generic MP4/EBML boxes, still-video and subtitle tracks, WAV/Matroska metadata, and Y4M. Create a muxer with stream parameters, write timestamped packets in order, then call its finish method. A container writer does not encode the supplied payload. For AIFF-C `ima4`/`ADP4` and CAF `ima4` output, `media.wav_to_aiff_ima4`, `media.wav_to_aiff_adp4` and `media.wav_to_caf_ima4` encode mono/stereo integer PCM into IMA4 blocks or Westwood IMA (ADP4). AIFF-C G.711/G.722/G.726LE/GSM exports use `media.wav_to_aiff_g711`, `media.wav_to_aiff_g722`, `media.wav_to_aiff_g726le` and `media.wav_to_aiff_gsm` (G.722 requires 16 kHz mono, G.726LE and GSM require 8 kHz mono; G.711 supports mono/stereo). Ogg/Theora requires correctly formed headers and coded Theora packets. Ogg Speex stream-copy remuxing uses `media.ogg_speex_remux` to preserve or replace the Vorbis comment packet. Ogg FLAC and Matroska FLAC stream-copy extraction to native FLAC use `media.ogg_flac_to_flac` and `media.mkv_flac_to_flac`. Matroska Vorbis track stream-copy extraction to Ogg Vorbis uses `media.mkv_vorbis_to_ogg`. Matroska WavPack track stream-copy extraction to native WavPack uses `media.mkv_wavpack_to_wavpack`. Matroska TTA track stream-copy extraction to native TTA uses `media.mkv_tta_to_tta`. Matroska MPEG audio track stream-copy extraction to a raw MPEG audio stream uses `media.mkv_mpeg_audio_to_raw`. Matroska Speex track stream-copy extraction to Ogg Speex uses `media.mkv_speex_to_ogg`. Matroska ALAC track stream-copy extraction to CAF ALAC uses `media.mkv_alac_to_caf`. MP4/M4A/MOV ALAC track stream-copy extraction to CAF ALAC uses `media.mp4_alac_to_caf` (the sample cookie may be direct or inside MOV's `wave` box). MOV/MP4 IMA4 track stream-copy extraction to CAF uses `media.mov_ima4_to_caf`. WAV to M4A/MP4 ALAC encoding uses `media.wav_to_m4a_alac` (format_encode exposes the underlying `mp4_alac_document`). MP4/M4A/MOV ALAC track stream-copy extraction to M4A uses `media.mp4_alac_to_m4a`. CAF ALAC stream-copy extraction to M4A uses `media.caf_alac_to_m4a`. CAF IMA4 stream-copy extraction to MOV uses `media.caf_ima4_to_mov`, and WAV to MOV Apple IMA4 encoding uses `media.wav_to_mov_ima4` (the underlying `mp4_ima4_document` is exposed by [format_encode](format_encode)).
- Parse `av_srt_parse(file)` or `av_webvtt_parse(file)` into timed cues, then write with `av_srt_write(cues)` or `av_webvtt_write(cues)`. For a container subtitle track, create the matching Matroska or MP4 subtitle muxer and feed timed cues.
- To move MP4 metadata before media data, call `format_encode.mp4_faststart(file)` and save its result. To stream-copy a VP8/VP9 IVF file into a WebM video track, use `media.ivf_to_webm`; `media.webm_to_ivf` extracts a Matroska VP8/VP9 track back to IVF. `probe_media` reports the resulting Matroska VP8/VP9 stream (VP9 pix_fmt from the first keyframe header). To write raw video with Y4M headers, use `av_y4m_write` with the dimensions, chroma layout, rational frame rate and complete raw frames. `av_y4m_open` reads the same framing.
- For zlib, call `image_encode.av_zlib_compress(bytes)` and `image_decode.inflate_zlib(bytes, max_output)`. The output limit is in bytes. Keep this limit when reading externally supplied compressed data.
- [format_shared](format_shared) contains byte-order routines, raw packet types, metadata helpers, pixel/format tag lookups and text cue types. [shared](shared) contains CRC, MD5, Base64, bit readers and writers, transform and codec shared utilities. For MD5, allocate a 16-byte output and call `av_md5_sum(output, input, input.length())`. For DSP, use the directional package from the inventory and the matching scalar or Wasm SIMD API documented in `moon doc`.

## Supported scope

The [restricted package inventory](README.md) describes direction and codec coverage and lists build commands for read-only and write-only use. The source tag includes these libraries and the restricted tools. The npm Wasm entry points expose the operations listed in the [npm README](browser/README.md).
