# @milkbobo/ffmpeg.wasm

A WebAssembly build of the reviewed MoonFFmpeg image, audio, Ogg Theora/H.263/H.261/WMV/MSMPEG4 video and file tools. This package does not include H.264, HEVC, AV1, VP9, AAC, Opus, or AC-3 codecs.

See the [JavaScript API guide](https://github.com/milkbobo/ffmpeg-moonbit/blob/lite-9.0.8/restricted/browser/JS_API.md) for all public method signatures, defaults, and links to format-specific examples. The guide ships as `JS_API.md` in the npm package.

## Install and run

```sh
npm install @milkbobo/ffmpeg.wasm
```

Node.js 24 and current browsers with WebAssembly GC and JavaScript String Builtins can use the ESM interface. Methods are synchronous after the asynchronous initialization. They accept a `Uint8Array` (including a Node `Buffer`) or an `ArrayBuffer`. File outputs are `Uint8Array` values. Errors throw with a message and, for Wasm operation errors, a `code`.

```js
import { readFile, writeFile } from "node:fs/promises";
import { createFFmpeg } from "@milkbobo/ffmpeg.wasm";

const ffmpeg = await createFFmpeg();
const input = await readFile("image.ppm");
const { info, data: pixels } = ffmpeg.decode(input);
await writeFile("image.png", ffmpeg.encodeImage(pixels, {
  format: "png", pixelFormat: info.pixel_format,
  width: info.width, height: info.height,
}));
```

For a browser bundler, serve `browser.wasm` alongside the JavaScript package entry or pass its URL to `createFFmpeg(url)`. For an unbundled site, serve `index.mjs`, `client.mjs` and `browser.wasm` together over HTTP, then use the following code in a module script.

```js
import { createFFmpeg } from "/media/index.mjs";

const ffmpeg = await createFFmpeg();
const response = await fetch("/examples/image.png");
if (!response.ok) throw new Error(`HTTP ${response.status}`);
const bytes = await response.arrayBuffer();
console.log(ffmpeg.probe(bytes));
```

## Image operations

- **`probe(input)`** returns `{ format, streams }`. Image streams report dimensions and native pixel format. WAV and Wave64 report codec, channels, sample rate, and duration in seconds (WAV RIFF `LIST`/`INFO`, Broadcast Wave `bext` fields and Wave64 `summarylist` tags are exposed in `format.tags` when present; `bext` fields use FFmpeg's metadata names `comment`, `encoded_by`, `originator_reference`, `date`, `creation_time`, `time_reference`, `umid` and `coding_history`). The Wave64 probe accepts integer PCM, float PCM and G.711. Audio and raw-video containers are also probed ffprobe-style: AIFF/AIFC, Wave64, IRCAM, SoX, NIST SPHERE, AVR, Psion WVE, Yamaha SMAF MMF, Sierra SOL, CRYO APC, Amiga MAUD, Xilam DERF/WADY, AU, VOC, PVF, EPAF, Amiga SVX, QOA, WavPack, APE, Shorten, TTA, CAF (ALAC/IMA4/LPCM), OMA/AA3, ASF (WMA v1/v2/Pro/Lossless/Voice), native FLAC (Vorbis comments included in `format.tags`), Ogg (FLAC/Vorbis/Speex audio and Theora video), Matroska/WebM audio (FLAC/Vorbis/MP1/MP2/MP3/ALAC/Speex/TTA/WavPack/PCM, including integer and IEEE float) and video tracks (V_MPEG4/ISO/*, V_MJPEG, V_MS/VFW/FOURCC MPNG PNG stills or V_VP8/V_VP9: codec, dimensions, pix_fmt, r_frame_rate, duration; MJPEG pix_fmt comes from the JPEG SOF sampling factors, PNG pix_fmt from decoding the first frame, VP9 pix_fmt from the first keyframe's uncompressed header), MLP, TrueHD, DSF/DFF, WSD, SDS, AEA, xWMA, SIFF (sound-only and VBV1 video), LXF audio and DV/MJPEG/MPEG-1/2 video, SWF audio, Westwood VQA audio and video, Y4M, IVF, AVI (including MJPEG, pix_fmt from the first JPEG SOF), MOV/MP4 (video, plus audio tracks reporting codec name, sample rate, channels and duration: ALAC channels and rate from the magic cookie, IMA4 as adpcm_ima_qt, mp4a by esds object type — aac by default, or mp3/ac3/eac3/dts/vorbis — with AAC channels from the AudioSpecificConfig; PCM entries sowt/twos (pcm_s8 for 8-bit)/raw /in24/in32/fl32/fl64/alaw/ulaw, .mp3, ac-3/ec-3, Opus/fLaC, dtsc/mlpa/agsm/MAC3/MAC6 and ms../TS.. WAV-tag entries such as FLAC and ADPCM; duration from mdhd), FLV, RealMedia, raw DV and raw MPEG-4 (.m4v) video containers (video probes report width, height, pix_fmt and r_frame_rate). Raw MPEG audio with a leading ID3v2 tag or frame sync at byte 0 is probed as `format_name: "mp3"` (with `mp1`/`mp2` reported as `codec_name` when detected) and its ID3v2 text/TXXX/COMM frames are exposed in `format.tags`; when the ID3v2 tag is absent or has no entries, the trailing ID3v1 tag (`title`/`artist`/`album`/`date`/`comment`/`track`/`genre`) is exposed instead. MXF OP1a files are probed as `format_name: "mxf"` with the streams recovered from the KLV header metadata (video codec/width/height/r_frame_rate or audio codec/sample_rate/channels/bits_per_sample and the container duration); the same structural metadata is available from `mxfMetadata`. Container-level Matroska `Tags` (untargeted `SimpleTag` name/value pairs, with FFmpeg's `LEAD_PERFORMER`/`PART_NUMBER` mapping) are exposed in `format.tags`; track-targeted Tags are skipped. WavPack APEv2 tags are exposed in `format.tags`, and WSD `playback_time` plus text metadata fields are exposed in `format.tags`. Magic-less raw byte streams (GSM/SBC/G.723.1) are intentionally not probed to avoid false positives.
- **`decode(input)`** returns `{ info, data }` for PNG/APNG (default image), QOI, PNM (PBM/PGM/PPM/PAM), BMP, PCX, GIF (first frame), JPEG/MJPEG (one JPEG image), JPEG-LS, DPX, SGI, Sun Raster, TIFF, DDS, Radiance HDR and JPEG 2000 Part 1. It also extracts raw, interleaved PCM from integer WAV. Read `info.pixel_format` before using the raw pixels. Indexed PNG places RGBA palette entries after the index plane. Other indexed formats retain their native palette layout. HDR uses planar green, blue and red float32 little-endian samples. JPEG 2000 may return packed or concatenated planar samples in its native `info.pixel_format` (`rgb24`, `rgba`, `rgb48le`, `rgba64le`, `gray`, `gray16le`, `ya8`, `yuv420p`/`yuv422p`/`yuv444p`/`yuv411p`/`yuv410p`/`yuv440p` and 10/16-bit YUV variants). DDS decodes DXT1–5, ATI1/2 and BC1–5 (including DX10 variants), DX10 uncompressed surfaces (`bgra64le`, `bgra`, `rgba`, `rgb565le`), `uyvy422`/`yuyv422`, 8-bit paletted surfaces (`pal8`: indices followed by the 1024-byte reordered palette), 4-bit paletted surfaces (`pal8`: nibble-expanded indices, the 16-entry 64-byte palette reordered and zero-padded to 1024 bytes), `G1  ` monochrome bitmaps (`monob`: MSB-first packed rows), and the AEXP, raw YCoCg, DXT5 YCoCg (`RXGB` swap / YCG1 / YCG2), normal-map and vendor swizzle post-processing tags. JPEG and JPEG-LS return concatenated planar samples in the native `info.pixel_format`: `yuvj420p`, `yuvj422p`, `yuvj444p`, `gray`, `gray16le`, `rgb24` or the palette layout. `info.format` is `jpeg` or `jpegls`; JPEG-LS covers 2- to 16-bit sample depths, with samples wider than 8 bits stored little-endian.
- **`decodeImageAs(input, { format })`** decodes an image with an explicitly named format and returns the same `{ info, data }` shape. `format: "tga"` selects the TGA decoder because TGA has no mandatory leading signature; any other supported image format name first decodes normally and rejects the input if its detected `info.format` differs. Use it for `.tga` files and when a container signature is ambiguous.
- **`encodeImage(pixels, { format, pixelFormat, width, height, quality, compression, dpi, software })`** needs the native layout accepted by the selected encoder. Dimensions are positive integers. The optional `quality` must be an integer from 1 to 100 (default 85); it selects the JPEG quantization tables for `format: "jpeg"`/`"mjpeg"` and is range-checked for every format (out-of-range values raise `RangeError`). For TIFF, `compression` selects `"packbits"` (default when omitted or empty), `"raw"`, `"lzw"` or `"deflate"`; `dpi` (positive integer, default 72) writes the resolution tags; and `software` (string, default empty) writes the Software tag. Non-string `compression`/`software` raise `TypeError`, non-positive/non-integer `dpi` raises `RangeError`, and an unknown TIFF compression raises `ENCODE_ERROR`. For TGA, SGI and SunRaster, `rle` (boolean, default true) selects run-length coding; a non-boolean `rle` raises `TypeError`. For BMP, TGA, SunRaster and TIFF, `palette` supplies the 1024-byte BGRA palette required by `pal8` input (`Uint8Array` or `ArrayBuffer`; a non-binary value raises `TypeError`, and a missing or short palette raises `ENCODE_ERROR`). The table gives an example of a compatible layout for each output. Each array row must already have that layout. Convert RGB to BGR by exchanging the first and third component of each pixel if necessary.

| `format` | Example `pixelFormat` | Example byte layout |
| --- | --- | --- |
| `png` | `rgba` | R, G, B, A per pixel |
| `qoi` | `rgb24` | R, G, B per pixel. Also supports `rgba`. |
| `bmp`, `tga`, `sunrast` | `bgr24` | B, G, R per pixel |
| `pcx`, `dpx`, `sgi`, `tiff`, `pnm` | `rgb24` | R, G, B per pixel |
| `bmp`, `tga`, `sunrast`, `tiff` | `pal8` | 8-bit indices; pass the 1024-byte BGRA palette through the `palette` option (PCX instead expects indices + a 1024-byte palette appended to the pixel buffer) |
| `hdr` | `gbrpf32le` | Three tightly packed float32 little-endian planes in G, B, R order |
| `jpeg`, `mjpeg` | `rgb24` | R, G, B per pixel; also accepts `gray`, `yuvj420p`, `yuvj422p` and `yuvj444p` |

JPEG encoding writes a baseline sequential JPEG (default quality 85; pass `quality` from 1 to 100 to change it). `rgb24` and `gray` are interleaved rows; `yuvj420p`, `yuvj422p` and `yuvj444p` are planar Y, Cb, Cr with full-range JPEG levels and visible (non-padded) chroma planes (`yuvj420p` uses 2×2 chroma subsampling, `yuvj422p` horizontal 2×1, and odd edges are extended to complete MCUs). The output can be read by FFmpeg.

## Animation operations

- **`decodeAnimation(input)`** decodes a GIF (`GIF87a`/`GIF89a`), an APNG (PNG with an `acTL` chunk), or a static PNG and returns `{ info, frames }`. `frames` is an array of full-canvas composited images: BGRA (`pixel_format: "bgra"`) for GIF and RGBA (`pixel_format: "rgba"`) for APNG and static PNG. `info` has `format` (`gif`, `apng` or `png`), `width`, `height`, `pixel_format`, `loop_count`, `frame_count`, `total_duration_seconds` and a `frames` metadata array. Each metadata entry has `width`, `height`, `x_offset`, `y_offset`, `delay_num`, `delay_den`, `delay_ms`, `pts_ms`, `dispose_op` and `blend_op`. GIF delays use hundredths of a second (`delay_den: 100`, `pts_ms` in milliseconds); APNG and static PNG delays keep the `fcTL` `delay_num`/`delay_den` values (a zero denominator means 100) with millisecond `delay_ms`/`pts_ms`. For GIF, `loop_count` is `0` for a NETSCAPE infinite loop (`-1`) and otherwise the stream's repeat count; for APNG it is `num_plays` (0 means infinite). GIF frames are composited by the decoder according to disposal and transparency (a transparent pixel keeps the previous canvas colour; disposal 2 restores the background), and APNG frames apply blend and dispose rules. Damaged files and non-animation inputs raise `DECODE_ERROR`. Complex samples with non-zero frame offsets, APNG blend/dispose modes, GIF local palettes, interlaced frames and disposal 0–3 match FFmpeg N-78313 byte-for-byte.
- **`encodeApng(frames, { width, height, pixelFormat = "rgba", delays, loopCount = 0 })`** writes an APNG whose first frame is also the default PNG image. `frames` is an array of full-canvas pixel buffers in `pixelFormat` (`rgba`, `rgb24`, `gray`, `gray16be`, `rgb48be`, `ya8`, `ya16be` or `rgba64be`); `delays` has one `[delay_num, delay_den]` pair per frame in seconds (a zero denominator means 100, numerator and denominator are 0..65535); `loopCount` is `0` for infinite or a positive play count written to `num_plays`. Up to 10000 frames and 64 MB of raw pixels are accepted. Every frame is written as a full-canvas replace (`dispose_op=0`, `blend_op=0`), so decoded frames are byte-identical to the supplied pixels.
- **`encodeGif(frames, { width, height, delays, loopCount = 0 })`** writes a GIF89a animation from full-canvas RGBA frames. `delays` is an array of frame durations in hundredths of a second (0..65535); `loopCount` is `0` for infinite or the NETSCAPE repeat count to write. Pixels are quantised to a fixed midpoint 3-3-2 RGB palette (8 red levels, 8 green levels, 4 blue levels; index 255 is reserved transparent, index 254 covers the merged top blue buckets). Encoding is lossy: the worst measured per-channel error is up to 64 on the blue channel of pure white and at most about 32 elsewhere. Pixels with alpha exactly zero become transparent; any other alpha is treated as opaque. Every frame is written as a full opaque/transparent canvas (`offsetting=false`, `transdiff=false`), so the decoded canvas reflects the quantised frames directly rather than delta cropping.

```js
const gif = await readFile("animation.gif");
const { info, frames } = ffmpeg.decodeAnimation(gif);
console.log(info.frame_count, info.loop_count, info.frames.map(f => f.delay_ms));

// decodeAnimation returns GIF frames as BGRA; APNG and encodeGif expect RGBA.
const rgbaFrames = frames.map(frame => {
  const rgba = new Uint8Array(frame.length);
  for (let i = 0; i < frame.length; i += 4) {
    rgba[i] = frame[i + 2]; rgba[i + 1] = frame[i + 1];
    rgba[i + 2] = frame[i]; rgba[i + 3] = frame[i + 3];
  }
  return rgba;
});
const apng = ffmpeg.encodeApng(rgbaFrames, {
  width: info.width, height: info.height, pixelFormat: "rgba",
  delays: info.frames.map(f => [f.delay_ms, 1000]), loopCount: info.loop_count,
});
const smallGif = ffmpeg.encodeGif(rgbaFrames, {
  width: info.width, height: info.height,
  delays: info.frames.map(f => Math.round(f.delay_ms / 10)), loopCount: 0,
});
```

## Video frame decoding

**`decodeVideoFrame(input, { index })`** decodes one zero-based frame from an Ogg Theora stream. The decoder processes packets from the start through the requested frame. The returned `{ info, data }` contains tightly packed planar Y, Cb, Cr bytes, the visible dimensions, pixel format (`yuv420p`, `yuv422p` or `yuv444p`), frame index, frame-rate numerator and denominator, and keyframe flag. Invalid headers, damaged packets and an out-of-range index raise `DECODE_ERROR`.

```js
const video = await readFile("video.ogv");
const { info, data } = ffmpeg.decodeVideoFrame(video, { index: 3 });
console.log(info.width, info.height, info.pixel_format);
await writeFile("frame.yuv", data);
const remuxed = ffmpeg.oggTheoraRemux(video, { tags: { TITLE: "Clip", ARTIST: "Band" } });
await writeFile("remuxed.ogv", remuxed);
```

To extract the same frame with the CLI, run `moonrun "$cli" -- decode-video-frame video.ogv 3 frame.yuv`. Its JSON output describes the pixel layout.

**`decodeVideoFrames(input)`** decodes all frames of an Ogg Theora stream in one pass and returns `{ info, frames }`: `frames` is an array of packed planar Y/Cb/Cr byte arrays, and `info` reports `format`, `width`, `height`, `pixel_format`, `fps_num`, `fps_den` and `frame_count`. The CLI command `decode-video-frames video.ogv frame` writes `frame.0.raw`, `frame.1.raw`, ... and prints the same summary JSON.

**`oggTheoraRemux(input, { tags } = {})`** rewrites an Ogg/Theora logical stream through the restricted Theora muxer (identification, rebuilt comment and setup headers on fresh pages, then every video packet with its frame number, granule and keyframe flag). Pass `tags` (an object of Vorbis comment `KEY: value` strings) to replace the comment header, omit `tags` to keep the input stream's tags, or pass `{}` to clear them. Audio logical streams in the input are dropped. There is no Theora encoder in this package, so the input must already contain Theora video. Invalid Ogg/Theora input raises `ENCODE_ERROR`.

## H.263 and H.261 frame decoding

**`decodeH263Frame(input, { index })`** decodes one zero-based frame from a raw H.263 elementary stream (FFmpeg `-c:v h263` output, 22-bit `00 00 80` picture start codes). **`decodeH261Frame(input, { index })`** decodes a raw H.261 stream (FFmpeg `-c:v h261`, 20-bit `00 01 0X` picture start codes; group headers stay in their picture). Both split the stream per picture the way FFmpeg's parsers do, feed the stateful decoders one picture at a time, and return tightly packed planar Y, Cb, Cr bytes. `info` reports `width`, `height`, `pixel_format` (`yuv420p`), `picture_type` (`"I"`/`"P"`), `keyframe`, `droppable` (H.263 only), the requested `frame_index` and the total `frame_count`. Damaged bitstreams and out-of-range indices raise `DECODE_ERROR`. The decoders match FFmpeg's reference output byte-for-byte on encoded test streams.

**`decodeH263Frames(input)`** and **`decodeH261Frames(input)`** decode every frame of the raw elementary stream in one pass and return `{ info, frames }`, where `info` contains `format`, `width`, `height`, `pixel_format` and `frame_count`. The corresponding CLI commands are `h263-decode-frames INPUT PREFIX` and `h261-decode-frames INPUT PREFIX`, which write `PREFIX.N.raw` and print the summary JSON.

```js
const h263 = await readFile("clip.h263");
const { info, data } = ffmpeg.decodeH263Frame(h263, { index: 10 });
await writeFile("frame10.yuv", data);
const all = ffmpeg.decodeH263Frames(h263);
await writeFile("frame0.yuv", all.frames[0]);
```

CLI: `moonrun "$cli" -- h263-decode clip.h263 10 frame10.yuv` and `moonrun "$cli" -- h261-decode clip.h261 10 frame10.yuv`.

## ASF WMV1/WMV2 and MSMPEG4 video decoding

**`decodeWmvFrames(input)`** decodes every WMV1/WMV2 or MSMPEG4 v2/v3 video frame in an ASF container in one pass and returns `{ info, frames }`: `frames` is an array of packed planar yuv420p byte arrays, and `info` reports `format: "asf"`, `codec` (`"wmv1"`, `"wmv2"`, `"msmpeg4v2"` or `"msmpeg4v3"`), `width`, `height`, `pixel_format` and `frame_count`. The minimal ASF demuxer reads video Stream Properties (BITMAPINFOHEADER width/height, WMV1/WMV2/MP42/DIV2/MP43/DIV3–DIV6 fourcc and the 4-byte WMV2 extradata) and reuses the Data Object packet assembler; audio streams in the same file are ignored. Missing/unsupported video tracks, invalid WMV2 extradata and malformed files raise `DECODE_ERROR`. Decoded WMV1 and MSMPEG4 v2/v3 frames match FFmpeg byte-for-byte; regular WMV2 frames differ by at most 1 LSB per sample on the short reference clips, and WMV2 IntraX8 (`j_type`) intra pictures (three in `wmv8_x8intra.wmv`, frames 229/252/253) match FFmpeg byte-for-byte. ASF multi-payload packets mixed with fragmented payloads in the same packet are reassembled for the matched stream.

The corresponding CLI command is `wmv-decode-frames INPUT.asf PREFIX`, which writes `PREFIX.N.raw` and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeWmvFrames(await readFile("clip.asf"));
await writeFile("frame0.yuv", frames[0]);
```

CLI: `moonrun "$cli" -- wmv-decode-frames clip.asf frame`.

## QuickTime/MOV video decoding

**`decodeMovFrames(input)`** decodes every video frame of the first supported video track in a QuickTime/MOV (or MP4) file in one pass and returns `{ info, frames }`: `frames` is an array of packed frame byte arrays (`rgb24` for legacy codecs, planar `yuvj420p`/`yuvj422p`/`yuvj444p`/`gray` for MJPEG, planar `yuv420p` for MPEG-4 Part 2, planar DV formats for DV), and `info` reports `format: "mov"`, `codec` (`"qtrle"`, `"cinepak"`, `"msvideo1"`, `"rpza"`, `"smc"`, `"8bps"`, `"mjpeg"`, `"mpeg4"` or `"dvvideo"`), `width`, `height`, `pixel_format` and `frame_count`. The minimal ISO BMFF demuxer resolves `moov/trak/mdia/minf/stbl` (`stsd`, `stsc`, `stsz`, `stco`/`co64`), reads VisualSampleEntry dimensions, depth and QuickTime palette (default Macintosh palettes, greyscale ramps or inline colour tables), and for `mp4v` entries parses the `esds` MPEG-4 Systems descriptors (ES/DecoderConfig/DecoderSpecificInfo) to extract the VOL extradata. It feeds each sample packet to the restricted decoders: QuickTime Animation (`rle `, 1/2/4/8/16/24/32-bit), Cinepak (`cvid`), Microsoft Video 1 (`MSVC`, 8/16-bit), QuickTime Video (`rpza`), QuickTime Graphics (`smc `, palette-expanded), QuickTime Planar RGB (`8BPS`, 8/24/32-bit), Motion JPEG (`jpeg`/`mjpa`/`mjpg`, via `MjpegDecoder`, planar yuvj420p/yuvj422p/yuvj444p/gray) and MPEG-4 Part 2 (`mp4v`, I/P/B with delayed-frame `flush`) and DV (`dvc `/`dvcp`/`dvpp`/`dv25`/`dv50` etc., via `DvDecoder`). Audio-only or unsupported tracks, invalid dimensions, malformed sample tables, missing/invalid `esds` descriptors, MPEG-4 streams using GMC/studio profile and corrupt/mismatched DV payloads raise `DECODE_ERROR`. Decoded frames match FFmpeg N-78313 byte-for-byte (`-cpuflags 0 -vsync 0` reference) on FFmpeg-generated QTRLE/Cinepak/MSVideo1 files, single-frame RPZA/SMC/8BPS MOV fixtures, and generated MPEG-4 samples (64x48 5-frame MOV, 128x96 8-frame B-frame MP4, 64x48 4-frame MOV with MP3 audio, 32x32 2-frame MOV, quarter-pel 64x48 3-frame `-flags +qpel` and 96x64 12-frame `-flags +qpel+mv4 -bf 2` multi-GOP MOV, and FFmpeg-generated DV MOV samples 720x480 3-frame yuv411p `dvc ` / 720x576 2-frame yuv420p `dvcp`) and generated MJPEG MOV samples (32x24 two-frame yuvj420p/yuvj422p/yuvj444p and 16x16 two-frame yuvj420p, byte-identical rawvideo frames); CLI and JS outputs match (`cmp_mov_mpeg4.mjs`, `cmp_avi_mov_dv.mjs`, `cmp_mov_mjpeg.mjs`).

The corresponding CLI command is `mov-decode-frames INPUT.mov PREFIX`, which writes `PREFIX.N.raw` (packed RGB24 frames, packed planar yuvj420p/yuvj422p/yuvj444p frames for MJPEG, or packed planar yuv420p frames for MPEG-4 Part 2) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeMovFrames(await readFile("clip.mov"));
await writeFile("frame0.rgb", frames[0]);
```

CLI: `moonrun "$cli" -- mov-decode-frames clip.mov frame`.

## AVI video decoding

**`decodeAviFrames(input)`** decodes every video frame of the first supported video stream in a RIFF AVI file in one pass and returns `{ info, frames }`: `frames` is an array of packed frames (`rgb24` for MSRLE/TSCC, planar `yuvj420p`/`yuvj422p`/`yuvj444p`/`gray` for MJPEG, planar `yuv420p` for VP3/MSMPEG4 v1/MPEG-4 Part 2, planar DV formats for DV, and planar `yuv420p`/`yuv422p`/`yuv444p`/`gbrp`/`gbrap` or 10-bit `yuv420p10le`/`yuv422p10le`/`gbrp10le`/`gbrap10le` for Ut Video, plus HuffYUV/FFVH planar and packed formats: `yuv420p`/`yuv422p`/`yuv444p`/`yuv411p`/`yuv440p`/`yuv410p` (8-bit and 9/10/12/14/16-bit `*le`), `gray`/`gray16le`, `gbrp`/`gbrp9le`/`gbrp10le`/`gbrp12le`/`gbrp14le`/`gbrp16le`, `gbrap`, `yuva420p`/`yuva422p`/`yuva444p` with corresponding `*le` depths, and classic `bgr0`/`bgra`), and `info` reports `format: "avi"`, `codec` (`"msrle"`, `"tscc"`, `"mjpeg"`, `"vp3"`, `"msmpeg4v1"`, `"mpeg4"`, `"dvvideo"`, `"utvideo"` or `"huffyuv"`), `width`, `height`, `pixel_format` and `frame_count`. The minimal RIFF `AVI`/`AVIX` demuxer walks `hdrl/strl` (`strh` + `strf` BITMAPINFOHEADER dimensions, bit depth, compression tag and palette, skipping a trailing `BottomUp\0` marker) and scans the `movi` lists (including nested `LIST rec`) for the selected stream's `##dc`/`##db` chunks, so non-zero stream indices and audio streams in the same file are handled. Video streams decode with the restricted decoders: Microsoft RLE (`BI_RLE8`/`BI_RLE4` or the `mrle` fourcc, 4/8-bit palette runs with persistent canvas), TechSmith Screen Capture (`tscc`, 8/16/24/32-bit zlib-compressed RLE deltas), Motion JPEG (`MJPG`/`mjpg`/`JPEG`/`jpeg`, via `MjpegDecoder`, planar yuvj420p/yuvj422p/yuvj444p/gray), VP3 (`VP31`/`VP30`/lowercase, via `TheoraDecoder::new_vp3`), MSMPEG4 v1 (`MPG4`/`MP41`/lowercase, via `WmvDecoder::new_msmpeg4v1`) MPEG-4 Part 2 (`FMP4`/`XVID`/`DIVX`/`DX50`/lowercase `xvid`, via `Mpeg4Decoder`) DV (`dvsd`/`DVSD`/`dv25`/`dv50`/`dvsl`/`dvhd` and related fourccs, via `DvDecoder`) and Ut Video (`ULRG`/`ULRA`/`ULY0`/`ULY2`/`ULY4`/`ULH0`/`ULH2`/`ULH4`/`UQY0`/`UQY2`/`UQRG`/`UQRA`/`UMY2`/`UMH2`/`UMY4`/`UMH4`/`UMRG`/`UMRA`, via `UtVideoDecoder`, passing the AVI fourcc and `BITMAPINFOHEADER` extradata; classic/pro/pack flavours with none/left/gradient/median prediction and progressive/interlaced reconstruction) and HuffYUV (`HFYU`/`FFVH`, via `HuffyuvDecoder`, passing the AVI `BITMAPINFOHEADER` bit depth and extradata; v0–v3 classic and planar streams with LEFT/PLANE/MEDIAN prediction, progressive/interlaced reconstruction, high-bit-depth/alpha/RGB planes and per-frame context Huffman tables). Decoded frames match FFmpeg N-78313 byte-for-byte on eight generated MSRLE/TSCC AVI fixtures (MSRLE 4/8-bit, `mrle`, a stream-1 `LIST rec` file, and TSCC 8/16/24/32-bit including palette, RGB555 and multi-frame deltas), on FFmpeg FATE samples `fate_vp31.avi` (640x272 VP3, 114 frames) and `fate_mpg4.avi` (352x240 MSMPEG4 v1, 50 frames), on generated AVI MPEG-4 samples (64x48 5-frame, 128x96 8-frame B-frame, 64x48 4-frame with MP3 audio, quarter-pel 64x48 3-frame `-flags +qpel` and 96x64 12-frame `-flags +qpel+mv4 -bf 2` multi-GOP; `XVID`/`xvid`/`DIVX`/`DX50` tags also decode identically), on FFmpeg-generated DV AVI samples (720x480 3-frame yuv411p `dvsd`, 720x576 2-frame yuv420p) and Ut Video (an FFmpeg-encoded 32x24 3-frame `ULY0` left AVI whose per-frame `yuv420p` MD5s equal FFmpeg's rawvideo decode, plus synthetic classic `ULY0` gradient and interlaced-median AVI fixtures) and HuffYUV/FFVH (FFmpeg-encoded 32x24 HFYU yuv422p and FFVH yuv420p AVIs, plus classic v0/v1 HFYU yuv422p AVIs, all three-frame per-frame MD5s matching FFmpeg's rawvideo decode) with `-cpuflags 0 -vsync 0` references and generated MJPEG AVI samples (32x24 two-frame yuvj420p/yuvj422p/yuvj444p and 16x16 two-frame yuvj420p, byte-identical rawvideo frames); CLI and JS outputs match (`cmp_avi.mjs`, `cmp_avi_fate.mjs`, `cmp_avi_mpeg4.mjs`, `cmp_avi_mov_dv.mjs`, `cmp_avi_mjpeg.mjs`). Unsupported codecs or depths, missing video streams, truncated chunks, corrupt payloads (including malformed VP3 zero runs, MPEG-4 GMC/studio or damaged headers, corrupt/mismatched DV frames, invalid Ut Video extradata and invalid/truncated HuffYUV extradata or packets), corrupt TSCC zlib data and non-AVI input raise `DECODE_ERROR`.

The corresponding CLI command is `avi-decode-frames INPUT.avi PREFIX`, which writes `PREFIX.N.raw` (packed RGB24 frames for MSRLE/TSCC, packed planar yuvj420p/yuvj422p/yuvj444p frames for MJPEG, packed planar yuv420p frames for VP3/MSMPEG4 v1/MPEG-4 Part 2, packed planar DV frames for DV, packed planar 8-bit/10-bit Ut Video frames, and packed HuffYUV/FFVH frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeAviFrames(await readFile("clip.avi"));
await writeFile("frame0.rgb", frames[0]);
```

CLI: `moonrun "$cli" -- avi-decode-frames clip.avi frame`.

## RealMedia / RealVideo decoding

**`decodeRmFrames(input)`** decodes every video frame of the first supported RealVideo stream in a RealMedia (`RIFF`-style `.RMF`) file in one pass and returns `{ info, frames }`: `frames` is an array of packed planar yuv420p byte arrays, and `info` reports `format: "rm"`, `codec` (`"rv10"`, `"rv20"`, `"rv30"` or `"rv40"`), `width`, `height`, `pixel_format: "yuv420p"` and `frame_count`. The minimal RealMedia demuxer reads `PROP`, `MDPR` (`VIDO` stream: width, height, fourcc and codec extradata) and `DATA`, assembles video frames with FFmpeg's `rm_assemble_video_frame` slice table layout (including the `remaining_len` continuation for multiple frames inside one record and multi-slice buffers), and decodes them with the restricted RV10/RV20 and RV34 decoders. Decoded frames match FFmpeg N-78313 byte-for-byte on four generated RV10/RV20 `.rm` fixtures; the FATE reference fixtures decode 16 frames (RV20, 320x240) and 22 frames (RV10 with interleaved SIPR audio, 160x112), matching the restricted facade reference tests, while RV30/RV40 decode 28/45 frames at 352x240/576x320. Recoverable per-packet decoder errors on truncated reference samples do not abort output (matching the restricted facade); junk, empty, non-RealMedia, truncated header, audio-only and unknown-codec inputs raise `DECODE_ERROR`.

The corresponding CLI command is `rm-decode-frames INPUT.rm PREFIX`, which writes `PREFIX.N.raw` (packed yuv420p frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeRmFrames(await readFile("clip.rm"));
await writeFile("frame0.yuv", frames[0]);
```

CLI: `moonrun "$cli" -- rm-decode-frames clip.rm frame`.

## Raw DV video decoding

**`decodeDvFrames(input)`** decodes every complete frame of a raw DV (`.dv`) elementary stream in one pass and returns `{ info, frames }`: `frames` is an array of packed planar 8-bit byte arrays (`yuv411p` for DV25 NTSC, `yuv420p` for DV25 PAL, `yuv422p` for DV50/DV100), and `info` reports `format: "dv"`, `codec: "dvvideo"`, `width`, `height`, `pixel_format` and `frame_count`. The raw splitter reads the frame header (`DSF`, video `stype`, PAL flag and `APT`) to choose the 120000/144000/240000/288000/480000/576000-byte frame size and feeds each complete frame to the restricted DV/DVCPRO decoder (all nine FFmpeg `dv_profiles`; malformed segments are rejected instead of concealed). Only raw linear DIF `.dv` streams (as written by `ffmpeg -f dv` or `-f rawvideo -c:v dvvideo`) are accepted here; DV inside AVI and MOV containers is decoded through `decodeAviFrames` and `decodeMovFrames`, not through this raw DV entry. Decoded frames match FFmpeg N-78313 byte-for-byte with `-cpuflags 0` (portable C IDCT) on 6-frame 720x480 yuv411p NTSC and 5-frame 720x576 yuv420p PAL samples, and on a 2-frame `-f dv` testsrc2 sample; the default x86 SIMD build differs at only 4--6 chroma pixels by 1 LSB. Truncated headers/frames, unsupported profiles, mixed-profile streams, corrupt AC/EOB, all-zero AC bodies and junk or empty input raise `DECODE_ERROR`.

The corresponding CLI command is `dv-decode-frames INPUT.dv PREFIX`, which writes `PREFIX.N.raw` (packed planar frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeDvFrames(await readFile("clip.dv"));
await writeFile("frame0.yuv", frames[0]);
```

CLI: `moonrun "$cli" -- dv-decode-frames clip.dv frame`.

## FLV video decoding (FLV1 and Flash Screen Video)

**`decodeFlvFrames(input)`** decodes every video frame of the first video stream in an FLV file in one pass and returns `{ info, frames }`: `frames` is an array of packed frame byte arrays (planar yuv420p for FLV1, packed bgr24 for Flash Screen Video), and `info` reports `format: "flv"`, `codec` (`"flv1"`, `"flashsv"` or `"flashsv2"`), `width`, `height`, `pixel_format` and `frame_count`. The minimal FLV demuxer parses the FLV v1 header and tag stream, validates each `PreviousTagSize`, skips audio and script/metadata tags, and feeds video tags carrying Sorenson H.263 (codec ID 2) to the restricted H.263 decoder in FLV1 mode or Flash Screen Video v1/v2 (codec IDs 3/6) to the restricted ScreenVideoDecoder (block/zlib decode, v2 keyframe/diff blocks and `zlibprime_prev` history priming; custom palettes and `zlibprime_curr` are rejected); video command tags (frame type 5) are skipped and other FLV video codecs (VP6, AVC/HEVC) are rejected. Decoded frames match FFmpeg N-78313 byte-for-byte (`-cpuflags 0 -vsync 0` reference) on generated FLV1 samples (5 frames 128x96, 2 frames 128x96, 2 frames 64x48 and 4 frames 176x144 with an interleaved MP3 audio track that is skipped) and Flash Screen Video samples (v1/v2 64x48 4/8/4 frames, 128x96 5/8 frames, 100x70 partial-block 4/6 frames with diff/priming and a 64x48 4-frame v2 with MP3 audio); CLI and JS outputs match (`cmp_flv.mjs`, `cmp_flv_screen.mjs`). Junk, empty, bad signature, truncated headers/tags, invalid previous-tag sizes, unsupported codecs, audio/script-only files, command-only streams, corrupt FLV1 or Screen Video zlib payloads, unsupported v2 custom palettes and mid-stream dimension changes raise `DECODE_ERROR`.

The corresponding CLI command is `flv-decode-frames INPUT.flv PREFIX`, which writes `PREFIX.N.raw` (packed yuv420p frames for FLV1, packed bgr24 frames for Flash Screen Video) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeFlvFrames(await readFile("clip.flv"));
await writeFile("frame0.yuv", frames[0]);
```

CLI: `moonrun "$cli" -- flv-decode-frames clip.flv frame`.

## MPEG-4 Part 2 video decoding (.m4v)

**`decodeMpeg4Frames(input)`** decodes every frame of a raw MPEG-4 Part 2 (`.m4v`) elementary stream in one pass and returns `{ info, frames }`: `frames` is an array of packed planar yuv420p byte arrays, and `info` reports `format: "m4v"`, `codec: "mpeg4"`, `width`, `height`, `pixel_format` and `frame_count`. Packets are split like FFmpeg's MPEG-4 video parser: each frame starts at the first `00 00 01` start code after the previous VOP, so repeated VOS/VOL/user-data/GOP headers stay attached to the following VOP; GOP (`0xB3`) time codes update the decoder's `time_base`. Each packet goes to the restricted MPEG-4 decoder (Simple/Advanced Simple 8-bit 4:2:0, I/P/B frames with delayed-frame `flush`, half- and quarter-pel 16x16 and 8x8 motion compensation with B-frame averaging and no_rounding), and per-packet decoder errors and dimension changes are checked. GMC, studio profile and other unported MPEG-4 features still raise `DECODE_ERROR`. Decoded frames match FFmpeg N-78313 byte-for-byte (`-cpuflags 0 -vsync 0` reference) on generated 64x48 4-frame, 64x48 10-frame `-bf 2 -g 12`, 128x96 8-frame `-bf 1 -g 8`, 32x32 2-frame testsrc streams, and quarter-pel streams (64x48 6-frame `-g 3`, 64x48 10-frame `-flags +qpel -bf 2`, 64x48 10-frame `-flags +qpel+mv4 -bf 2`, 160x112 10-frame qpel, 128x96 10-frame qpel pan and 96x64 12-frame multi-GOP qpel, covering all 16 phases for both block sizes plus averaging and no_rounding); CLI and JS outputs match (`cmp_mpeg4.mjs`, `cmp_qpel.mjs`). Junk, empty, no-VOP, missing-VOL, truncated and all-zero streams raise `DECODE_ERROR`.

The corresponding CLI command is `mpeg4-decode-frames INPUT.m4v PREFIX`, which writes `PREFIX.N.raw` (packed planar yuv420p frames) and prints the summary JSON.

**`mpeg4ToMkv(input)`** wraps a raw MPEG-4 Part 2 elementary stream (`.m4v`) in a Matroska document with one `V_MPEG4/ISO/ASP` video track by stream copy. The VOS/VOL/user-data headers before the first VOP become the track CodecPrivate; VOP packets are kept in decode order with timestamps computed from the VOP headers (including B-frame reordering and GOP time codes), dimensions come from the VOL, and DefaultDuration records the frame period. The produced file is recognized by FFmpeg as `matroska,webm`/`mpeg4` and decodes byte-identically to the source `.m4v` on I/P/B, GOP and quarter-pel streams; CLI and JS outputs match. A SeekHead (Info/Tracks/Cues) and Cues points for the video keyframes are written, with cluster-relative positions. Our `probe` recognizes the Matroska MPEG-4 video track (`codec_name: "mpeg4"`, `pix_fmt: "yuv420p"`, `r_frame_rate`, duration). Empty, junk, header-only and malformed streams raise `ENCODE_ERROR`.

**`mpegToMkv(input)`** wraps an MPEG-1 or MPEG-2 video elementary stream in a Matroska document with one `V_MPEG1` or `V_MPEG2` video track by stream copy. Sequence headers and the MPEG-2 sequence extension give the dimensions, pixel format (`yuv420p`/`yuv422p`) and frame rate (25 or 30000/1001 fps); each picture becomes one block in decode order, presentation timestamps come from the picture header `temporal_reference` within each GOP (GOP/sequence headers split groups, B-frame reordering preserved), I pictures are keyframes, and DefaultDuration/Duration follow the frame rate. FFmpeg N-78313 decodes the produced Matroska byte-identically to the source MPEG-1/MPEG-2 stream on 25 fps, 30000/1001 fps, 4:2:2 and `-bf 2` multi-GOP streams, and restricted `probe` reports `matroska,webm` with the matching codec, dimensions, pixel format and frame rate. Empty, junk, 24 fps, MPEG-2 4:4:4 and header-only streams raise `ENCODE_ERROR`. CLI: `moonrun "$cli" -- mpeg-to-mkv clip.m2v clip.mkv`.

### FFV1 lossless video

Use `ffv1Y4mToMkv(input, { version = 3, coder = 0, gopSize = 12, twoPass = false } = {})` to encode planar integer Y4M frames to a single-track Matroska file. It returns a `Uint8Array` and keeps the input dimensions, pixel format and frame cadence. Pick version 1 for inline headers, version 3 for a global header and slice CRCs, or version 4 for the experimental bitstream. Coder 0 selects Rice, 1 selects default-table range coding and 2 selects custom-table range coding. High-bit-depth input uses range coding. A GOP size of 0 or 1 makes every frame a keyframe. Two-pass encoding takes version 3 or 4 and coder 1 or 2.

Use `decodeFfv1Frames(input)` to decode the first native Matroska `V_FFV1` track. It returns `{ info, frames }`, with dimensions, `pixel_format`, `bit_depth` and `frame_count` in `info`. Each frame is a `Uint8Array` in the decoder's native layout, with little-endian samples above 8 bits.

`ffv1RawToMkv(input, { pixelFormat, width, height, frameRateNum = 25, frameRateDen = 1, coder = 0, gopSize = 12, twoPass = false })` encodes concatenated, tightly packed raw frames as FFV1 v4 in Matroska. It accepts `grayf16le`, `yaf16le`, `gbrpf16le`, `gbrapf16le`, `gbrpf32le`, `gbrapf32le` and `bayer_rggb16le`. Samples are little-endian. YA half-float alternates luma and alpha per pixel. Planar formats store each complete G, B, R and optional alpha plane in that order. Bayer uses one RGGB mosaic plane and requires even width and height. Select coder 1 or 2 to enable two-pass encoding.

```js
const mkv = ffmpeg.ffv1Y4mToMkv(inputY4m, { gopSize: 1 });
const { info, frames } = ffmpeg.decodeFfv1Frames(mkv);
```

```sh
moonrun restricted.wasm -- ffv1-y4m-to-mkv input.y4m output.mkv
moonrun restricted.wasm -- ffv1-y4m-to-mkv input.y4m output.mkv 1 0 12
moonrun restricted.wasm -- ffv1-y4m-to-mkv input.y4m output.mkv 4 2 12 --two-pass
moonrun restricted.wasm -- ffv1-raw-to-mkv gbrpf32le 1920 1080 25 1 input.raw output.mkv
moonrun restricted.wasm -- ffv1-decode-frames output.mkv frame
```

The decode command prints the summary JSON and writes `frame.N.raw`. The Y4M command accepts version, coder and GOP size together, followed by the optional `--two-pass` flag. For raw encoding, append coder and GOP size, then `--two-pass` if needed.

**`decodeMkvFrames(input)`** decodes every frame of the first MPEG-4 Part 2 (`V_MPEG4/ISO/*`), MJPEG (`V_MJPEG`) or PNG still (`V_MS/VFW/FOURCC` with MPNG) video track of a Matroska/WebM file in one pass and returns `{ info, frames }` like `decodeMpeg4Frames`: `info` reports `format: "matroska,webm"`, `codec: "mpeg4"`, `"mjpeg"` or `"png"`, `width`, `height`, `pixel_format` (`"yuv420p"` for MPEG-4; native MJPEG planes `yuvj420p`/`yuvj422p`/`yuvj444p`/`gray`; the PNG decoder layout for PNG) and `frame_count`. MPEG-4 blocks are fed in decode order (including delayed B-frame flushing), so frames match `decodeMpeg4Frames` on the source `.m4v` and FFmpeg's yuv420p decode of the same Matroska file byte-for-byte. Each MJPEG block is a complete JPEG picture decoded through the restricted MJPEG decoder and matches FFmpeg's reference planes and decode of the same Matroska file byte-for-byte. Each PNG block is a complete PNG image decoded with the same path as `decode` and matches FFmpeg's rgb24 decode of the Matroska file byte-for-byte. Files without a supported video track, junk/truncated input and decode errors raise `DECODE_ERROR`. CLI: `mkv-decode-frames INPUT.mkv PREFIX` writes `PREFIX.N.raw` and prints the summary JSON.

**`mkvToM4v(input)`** extracts the first MPEG-4 Part 2 (`V_MPEG4/ISO/*`) Matroska/WebM video track as a raw `.m4v` elementary stream by concatenating blocks in decode order; a VOP/GOP-only first block gets the track CodecPrivate (VOS/VOL headers) prepended. On every `.m4v` wrapped by `mpeg4ToMkv` and on FFmpeg-generated Matroska files it reproduces the original `.m4v` byte-for-byte and decodes identically. Files without an MPEG-4 track or with malformed blocks raise `ENCODE_ERROR`. CLI: `mkv-to-m4v INPUT.mkv OUTPUT.m4v`.

**`mkvToMjpeg(input)`** extracts the first MJPEG (`V_MJPEG`) Matroska/WebM video track as a concatenated JPEG stream; every block must be a complete JPEG picture starting with `FF D8`. On `imagesToMkv` MJPEG tracks it reproduces the source `.mjpeg` stream byte-for-byte, and FFmpeg decodes the extracted stream identically to `decodeMkvFrames`. Files without an MJPEG track raise `ENCODE_ERROR`. CLI: `mkv-to-mjpeg INPUT.mkv OUTPUT.mjpeg`.

**`mjpegToMkv(input, { frameDurationMs = 40 } = {})`** splits a concatenated JPEG/MJPEG stream with the same boundaries as `decodeMjpegFrames`, derives width and height from the first JPEG SOF, and wraps the pictures in a Matroska file with one `V_MJPEG` video track spaced `frameDurationMs` milliseconds apart (DefaultDuration is written from the interval). On the `mjpg420`/`mjpg422`/`mjpg444` fixtures FFmpeg identifies the result as `matroska,webm`/`mjpeg` with matching pix_fmt, dimensions and 25 fps and decodes it byte-identically to the reference frames; `mkvToMjpeg` reproduces the input stream byte-for-byte and `decodeMkvFrames` matches `decodeMjpegFrames`. The writer emits a SeekHead and Cues points for the keyframe pictures. Non-integer, non-positive or out-of-range durations throw `RangeError`; junk/empty input raises `ENCODE_ERROR`. CLI: `mjpeg-to-mkv FRAME_MS INPUT.mjpeg OUTPUT.mkv`.

**`mkvToPng(input)`** extracts the first PNG still-image (`V_MS/VFW/FOURCC` MPNG) Matroska/WebM video track as a concatenated PNG stream; every block must start with the PNG signature. On FFmpeg-generated and `imagesToMkv` PNG tracks `image2Split` separates the extracted pictures and each matches `decodeMkvFrames` when decoded; FFmpeg decodes the extracted stream identically to the Matroska file. Files without a PNG track raise `ENCODE_ERROR`. CLI: `mkv-to-png INPUT.mkv OUTPUT.png`.

**`pngToMkv(input, { frameDurationMs = 40 } = {})`** splits a concatenated PNG stream like `image2Split`, reads width and height from the first PNG and writes a Matroska MPNG still-video track spaced `frameDurationMs` milliseconds apart. FFmpeg identifies the result as `matroska,webm`/`png` with matching dimensions and decodes it byte-identically to decoding the source PNG stream; `mkvToPng` reproduces the input stream byte-for-byte. Non-integer, non-positive or out-of-range durations throw `RangeError`; junk/empty input raises `ENCODE_ERROR`. CLI: `png-to-mkv FRAME_MS INPUT.png OUTPUT.mkv`.

```js
const { info, frames } = ffmpeg.decodeMpeg4Frames(await readFile("clip.m4v"));
await writeFile("frame0.yuv", frames[0]);
const mkv = ffmpeg.mpeg4ToMkv(await readFile("clip.m4v"));
await writeFile("clip.mkv", mkv);
const mpegMkv = ffmpeg.mpegToMkv(await readFile("clip.m2v"));
await writeFile("clip-mpeg.mkv", mpegMkv);
const mkvDecoded = ffmpeg.decodeMkvFrames(mkv);
const extracted = ffmpeg.mkvToM4v(mkv);
const jpegStream = ffmpeg.mkvToMjpeg(await readFile("clip-mjpeg.mkv"));
const mjpegMkv = ffmpeg.mjpegToMkv(await readFile("clip.mjpeg"), { frameDurationMs: 40 });
const pngMkv = ffmpeg.pngToMkv(await readFile("clip.pngstream"), { frameDurationMs: 40 });
const pngStream = ffmpeg.mkvToPng(pngMkv);
```

CLI: `moonrun "$cli" -- mpeg4-decode-frames clip.m4v frame`; to wrap the stream in Matroska use `moonrun "$cli" -- mpeg4-to-mkv clip.m4v clip.mkv`; to decode that Matroska track back to frames use `moonrun "$cli" -- mkv-decode-frames clip.mkv frame`; to extract elementary video streams use `moonrun "$cli" -- mkv-to-m4v clip.mkv clip.m4v` or `moonrun "$cli" -- mkv-to-mjpeg clip-mjpeg.mkv clip.mjpeg`; to wrap an MJPEG stream in Matroska use `moonrun "$cli" -- mjpeg-to-mkv 40 clip.mjpeg clip-mjpeg.mkv`; for PNG streams use `moonrun "$cli" -- png-to-mkv 40 clip.pngstream clip.png.mkv` or `moonrun "$cli" -- mkv-to-png clip.png.mkv clip.pngstream`.

## Beam Software SIFF VBV1 video decoding

**`decodeSiffFrames(input)`** decodes every video frame of a Beam Software SIFF (`VBV1`) container in one pass and returns `{ info, frames }`: `frames` is an array of packed RGB24 byte arrays and `info` reports `format: "siff"`, `codec: "vb"`, `width`, `height`, `pixel_format: "rgb24"` and `frame_count`. The restricted SIFF demuxer parses the 60-byte `SIFF`/`VBV1`/`VBHD`/`BODY` header and the frame records (packet size, flags, optional GMC motion vector, optional audio payload and video/audio chunk layout), skips the interleaved unsigned 8-bit audio packets and feeds each video packet to the restricted Beam Software VB decoder (`libavcodec/vb.c` port: skip/motion/raw/fill/pattern blocks, 4×4 block prediction from the previous frame, GMC offset, and the 256-entry palette updated by palette chunks; PAL8 pictures are expanded to RGB24). Sound-only SIFF files, unsupported video codecs, truncated headers or records, out-of-range GMC offsets, missing video data and mid-stream dimension changes raise `DECODE_ERROR`. There is no SIFF muxer in this package, so the input must already be a SIFF file.

Decoded frames match FFmpeg N-78313 byte-for-byte (`-vsync 0 -f rawvideo -pix_fmt rgb24` reference): the FATE sample `SIFF/INTRO_B.VB` (1,722,766 bytes, 320x240, 12 fps, 100 video frames with 11 interleaved 22.05 kHz audio chunks) decodes to 100 frames of 230,400 bytes (0 differences, frame 0 md5 `6f318ce9c37dd63fbff97785bf051826`, frame 99 md5 `34f524cff2bec96cda77ee669a3db7a7`), and a synthetic 16x8 4-frame fixture exercising palette updates, fill, raw, pattern-type-0/1, skip, GMC and motion blocks matches FFmpeg byte-for-byte (frame md5s `6a55b640de18d026896a40e13bbfc521`, `63cc641bc4dcc9894a32ef8648d58a82`, `027fdc5dad3cf706b997e33a21af5939`, `b2eed256d651fefbd5ed48c7ca6d41d6`). CLI and JS outputs are byte-identical on both fixtures and agree on rejection cases (`cmp_siff.mjs`).

The corresponding CLI command is `siff-decode-frames INPUT.vb PREFIX`, which writes `PREFIX.N.raw` (packed RGB24 frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeSiffFrames(await readFile("intro.vb"));
await writeFile("frame0.rgb", frames[0]);
```

CLI: `moonrun "$cli" -- siff-decode-frames intro.vb frame`.

## LXF video decoding (DV and MJPEG)

For raw ARGB8888 pictures, `argbToLxf(input, { width, height, wav })` wraps consecutive, tightly packed frames at 25 fps in LXF using tag 7. The optional `wav` is 48 kHz, 16-, 24- or 32-bit PCM with 2, 4, 8 or 16 channels. The writer interleaves one 1920-sample audio block per frame and keeps the final partial audio block. `decodeLxfArgbFrames(input, { width, height })` returns `{ info, frames }` with each frame's A, R, G and B bytes preserved. Supply the original dimensions for extraction. The writer and reader check for whole frames of exactly `width * height * 4` bytes. CLI commands are `argb-to-lxf WIDTH HEIGHT INPUT.argb OUTPUT.lxf [AUDIO.wav]` and `lxf-decode-argb-frames WIDTH HEIGHT INPUT.lxf PREFIX`.

**`decodeLxfFrames(input)`** decodes every video frame of a Leitch/Harris LXF (`LEITCH\0` VR native stream) container whose video track is DV (`dvvideo`, header video tags 4/5/6) or MJPEG (tag 0) in one pass and returns `{ info, frames }`: `frames` is an array of packed planar byte arrays (`yuv411p`, `yuv420p` or `yuv422p` for DV, or the MJPEG decoder's native planes `yuvj420p`/`yuvj422p`/`yuvj444p`/`yuvj440p`/`gray`), and `info` reports `format: "lxf"`, `codec` (`"dvvideo"` or `"mjpeg"`), `width`, `height`, `pixel_format` and `frame_count`. The minimal LXF demuxer finds the `LEITCH\0` sync, reads the 60/72-byte packet headers and the 120-byte metadata header (video codec tag and audio channel count), skips VBI/metadata padding, and collects video packets (stream index 0); audio packets are ignored. Each DV packet is fed to the restricted DV/DVCPRO decoder (the same profile selection and decoding as `decodeDvFrames`); each MJPEG packet is fed to the stateful restricted MjpegDecoder (DQT/DHT tables persist between packets) and the returned planes are concatenated into one frame. Other LXF video codecs (MPEG-1, MPEG-2, rawvideo; `probe` reads MPEG-1/2 sequence headers but `decodeLxfFrames` has no restricted MPEG decoder), files without video packets, truncated packets, mid-stream profile/dimension/pixel-format changes and corrupt DV/MJPEG payloads raise `DECODE_ERROR`.

Decoded frames match FFmpeg N-78313 byte-for-byte (`-cpuflags 0 -vsync 0` reference) on synthetic LXF files built from the repository's 720x480 NTSC yuv411p and 720x576 PAL yuv420p DV fixtures (3 frames 720x480 and 2 frames 720x576; frame 0 md5 `ee2b66fc1338c3c6a4e7373a0af5ca62` / `5a60d97a9f0004c5784f384a1f362d94`), and FFmpeg's LXF demuxer returns the same DV frames as the raw `.dv` streams. CLI and JS outputs are byte-identical and agree on rejection cases (`cmp_lxf_dv.mjs`). For MJPEG, a 64x48 baseline JPEG frame (quality 3, 2028 bytes) wrapped as three LXF video packets decodes to 64x48 yuvj420p frames byte-identical to FFmpeg N-78313 (`-cpuflags 0 -vsync 0 -pix_fmt yuvj420p` reference; frame md5 `e30559f7ceb81d8161327738aa051437`), and CLI/JS match (`cmp_lxf_mjpeg.mjs`).

The corresponding CLI command is `lxf-decode-frames INPUT.lxf PREFIX`, which writes `PREFIX.N.raw` (packed planar frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeLxfFrames(await readFile("tape.lxf"));
await writeFile("frame0.yuv", frames[0]);
const lxf = ffmpeg.mjpegToLxf(await readFile("clip.mjpeg"));
await writeFile("clip.lxf", lxf);
const lxfDv = ffmpeg.dvToLxf(await readFile("clip.dv"));
await writeFile("clip-dv.lxf", lxfDv);
const lxfMpeg = ffmpeg.mpegToLxf(await readFile("clip.m2v"));
await writeFile("clip-mpeg.lxf", lxfMpeg);
const lxfAv = ffmpeg.wavVideoToLxf(await readFile("audio.wav"), await readFile("clip.mjpeg"));
await writeFile("clip-av.lxf", lxfAv);
```

CLI: `moonrun "$cli" -- lxf-decode-frames tape.lxf frame`; write an MJPEG video-only LXF with `moonrun "$cli" -- mjpeg-to-lxf clip.mjpeg clip.lxf` a raw DV video-only LXF with `moonrun "$cli" -- dv-to-lxf clip.dv clip.lxf`, or an MPEG-1/2 video-only LXF with `moonrun "$cli" -- mpeg-to-lxf clip.m2v clip.lxf`; mux a 48 kHz WAV soundtrack with MJPEG/DV/MPEG video as `moonrun "$cli" -- wav-video-to-lxf audio.wav clip.mjpeg clip-av.lxf`.

**`mjpegToLxf(input)`** wraps a concatenated JPEG/MJPEG stream in a video-only Leitch/Harris LXF (`LEITCH\0`) file with one MJPEG video track (header video tag 0). Pictures are split with the same boundaries as `decodeMjpegFrames`, each JPEG header is validated, and each picture becomes one LXF video packet with a 60-byte checksummed packet header; the 120-byte metadata header carries the frame count and the LXF 25 fps video time base. On the 4-frame 64x48 `mjpg420`/`mjpg422`/`mjpg444` fixtures and the 2-frame `tiny.mjpeg` fixture, FFmpeg N-78313's LXF demuxer (`-an`) decodes every frame byte-identically to decoding the source MJPEG stream, and `decodeLxfFrames`/`probe` report `lxf`/`mjpeg` with the matching pixel format, 25/1 frame rate and duration. Empty input, junk and invalid JPEG headers raise `ENCODE_ERROR`. CLI: `moonrun "$cli" -- mjpeg-to-lxf clip.mjpeg clip.lxf`.

**`dvToLxf(input)`** wraps a raw DV stream in a video-only Leitch/Harris LXF (`LEITCH\0`) file with one DV video track. Whole DV frames are split using the DV frame header (`dv_header_info`); the frame size selects header video tag 4 (DV25, bit rate field 25 Mb/s) or tag 6 (DVCPRO50/100, 50/100 Mb/s), and mixed profiles, truncated frames, junk and empty input raise `ENCODE_ERROR`. The 120-byte metadata header and 60-byte checksummed packet headers follow the same LXF layout as `wavToLxf`/`mjpegToLxf`. On the repository's 6-frame 720x480 NTSC yuv411p and 5-frame 720x576 PAL yuv420p raw DV fixtures, FFmpeg N-78313's LXF demuxer (`-an -vsync 0`) decodes every frame byte-identically to decoding the source `.dv` streams; `probe` and `decodeLxfFrames` report `lxf`/`dvvideo` with the matching dimensions, pixel format and 30000/1001 or 25/1 frame rate. CLI: `moonrun "$cli" -- dv-to-lxf clip.dv clip.lxf`.

**`mpegToLxf(input)`** wraps an MPEG-1 or MPEG-2 video elementary stream in a video-only Leitch/Harris LXF (`LEITCH\0`) file by stream copy. Sequence headers (horizontal/vertical size and frame-rate code) and the following MPEG-2 sequence extension (chroma format) are parsed; the stream is split into one packet per picture with leading sequence/GOP headers kept with the picture that follows them. Header video tag 1 is used for MPEG-1, tag 2 for MPEG-2 4:2:0 and tag 3 for MPEG-2 4:2:2; the frame rate must be 25 or 30000/1001 fps (the LXF PAL/NTSC time bases), and other rates, MPEG-2 4:4:4, streams without pictures and malformed headers raise `ENCODE_ERROR`. On FFmpeg N-78313-generated 4-frame 64x48 MPEG-1, 5-frame 80x60 MPEG-2 4:2:0 and 4-frame 64x48 MPEG-2 4:2:2 streams, FFmpeg's LXF demuxer decodes every frame byte-identically to the source elementary stream, and restricted `probe` reports `lxf` with the matching codec, dimensions, pixel format (`yuv420p`/`yuv422p`) and frame rate. The synchronized A/V writer accepts the same MPEG streams and uses 8008-sample audio packets per five video frames for 30000/1001 fps streams. CLI: `moonrun "$cli" -- mpeg-to-lxf clip.m2v clip.lxf`.

**`wavVideoToLxf(wav, video)`** writes a synchronized A/V LXF file from a 48 kHz 2/4/8/16-channel 16/24/32-bit integer PCM WAV and a raw MJPEG, DV or MPEG-1/2 elementary stream. Video is detected and split as in `mjpegToLxf`/`dvToLxf`/`mpegToLxf` (JPEG SOF, DV frame header or MPEG-1/2 sequence/picture headers, with MJPEG tag 0, DV tag 4/6 and MPEG tags 1/2/3); audio is stored in 1920-sample packets at 25 fps, except DV NTSC and NTSC MPEG-1/2 (30000/1001 fps), which use 8008-sample packets per five video frames to match FFmpeg's LXF demuxer rule. Audio and video lengths may differ: remaining video frames or audio packets are still written and the metadata duration covers the longer track. On `base48s.wav` combined with `tiny.mjpeg`, PAL DV and NTSC DV fixtures, FFmpeg N-78313 decodes both streams byte-identically to the source WAV PCM and MJPEG/DV frames (MPEG-1/2 streams are covered by `mpegToLxf`; the full A/V LXF also decodes with `-f null -`), while `lxfAudioToWav`/`decodeLxfFrames` round-trip both tracks. Non-48 kHz or unsupported channel/bit layouts and bad inputs raise `ENCODE_ERROR`. CLI: `moonrun "$cli" -- wav-video-to-lxf audio.wav clip.mjpeg clip-av.lxf`.

## AVI video muxing (MJPEG, MPEG-1/2, MPEG-4 and DV)

**`mjpegToAvi(input, { frameDurationMs = 40 } = {})`** wraps a concatenated JPEG/MJPEG stream as a video-only AVI file with one `MJPG` video stream. Pictures are split with the same boundaries as `decodeMjpegFrames`; every frame must carry a valid JPEG SOF header and the same width and height as the first frame. `frameDurationMs` is a positive 32-bit integer (default 40, 25 fps) reduced into the `strh` frame period; each picture is stored as one `00dc` chunk and indexed in `idx1` (keyframe flag `0x10`). Invalid, empty or inconsistent input raises `ENCODE_ERROR`; a non-positive, fractional or out-of-range `frameDurationMs` raises `RangeError`. CLI: `mjpeg-to-avi FRAME_MS INPUT.mjpeg OUTPUT.avi`.

**`mpeg4ToAvi(input)`** wraps a raw MPEG-4 Part 2 elementary stream (`.m4v`) as a video-only AVI file with one `FMP4` video stream by stream copy. Packets keep the same parser boundaries as `mpeg4ToMkv` (the VOS/VOL/user-data headers before the first VOP stay in the first packet), the VOL supplies width, height and frame rate, and VOP picture types set the `idx1` keyframe flags (I-frames `0x10`, predicted frames `0`). Malformed streams, missing headers or streams without a frame rate raise `ENCODE_ERROR`. CLI: `mpeg4-to-avi INPUT.m4v OUTPUT.avi`.

**`mpegToAvi(input)`** wraps a raw MPEG-1 or MPEG-2 video elementary stream (`.m1v`/`.m2v`) as a video-only AVI file with one `mpg1` or `mpg2` video stream by stream copy. Pictures keep their parser packet boundaries (sequence/GOP headers stay with the next picture), dimensions and frame rate come from the sequence header (MPEG-1/2 frame-rate codes including 24000/1001, 24, 25, 30000/1001, 30, 50, 60000/1001 and 60 fps), and I pictures set the `idx1` keyframe flag. Malformed streams or streams without pictures raise `ENCODE_ERROR`. CLI: `mpeg-to-avi INPUT.m1v|m2v OUTPUT.avi`.

**`dvToAvi(input)`** wraps a raw DV stream as a video-only AVI file with one `dvsd` video stream. Whole DV frames are split with `dv_header_info`; PAL streams use 25 fps and NTSC streams use 30000/1001 fps, and each DV frame is stored unchanged as one `00dc` chunk. Mixed profiles, truncated frames and malformed input raise `ENCODE_ERROR`. CLI: `dv-to-avi INPUT.dv OUTPUT.avi`.

**`wavVideoToAvi(wav, video, { tags } = {})`** muxes an integer PCM (8/16/24/32-bit) or IEEE float32/float64 WAV and an MJPEG, DV, MPEG-1/2 or MPEG-4 Part 2 video elementary stream into an AVI file with a video stream (stream 0, `00dc` chunks) and a PCM audio stream (stream 1, `01wb` chunks). MJPEG video uses a fixed 25 fps rate, while DV, MPEG-1/2 and MPEG-4 use the rate carried by their headers; audio chunks carry up to 1024 frames and are interleaved with the video frames by stream timing, with any audio remaining after the last video frame appended as further `01wb` chunks. `tags` writes a RIFF `LIST INFO` chunk with the same generic-key and four-character `I*` mapping as `wavToAvi`; omitting `tags` or passing `{}` writes no INFO chunk. Tag validation raises `TypeError` as in `encodeApeTags`; malformed WAV/video input raises `ENCODE_ERROR`. CLI: `wav-video-to-avi INPUT.wav INPUT_VIDEO OUTPUT.avi [KEY=VALUE ...]`.

```js
const avi = ffmpeg.mjpegToAvi(await readFile("clip.mjpeg"), { frameDurationMs: 40 });
await writeFile("clip.avi", avi);
await writeFile("clip-m4v.avi", ffmpeg.mpeg4ToAvi(await readFile("clip.m4v")));
await writeFile("clip-m1v.avi", ffmpeg.mpegToAvi(await readFile("clip.m1v")));
await writeFile("clip-dv.avi", ffmpeg.dvToAvi(await readFile("clip.dv")));
await writeFile("clip-av.avi", ffmpeg.wavVideoToAvi(
  await readFile("audio.wav"),
  await readFile("clip.mjpeg"),
  { tags: { title: "Clip", artist: "Band" } },
));
```

CLI: `moonrun "$cli" -- mjpeg-to-avi 40 clip.mjpeg clip.avi`, `moonrun "$cli" -- mpeg4-to-avi clip.m4v clip-m4v.avi`, `moonrun "$cli" -- mpeg-to-avi clip.m2v clip-m2v.avi`, `moonrun "$cli" -- dv-to-avi clip.dv clip-dv.avi`, and `moonrun "$cli" -- wav-video-to-avi audio.wav clip.mjpeg clip-av.avi title="Clip" artist="Band"`. FFmpeg reads each output as an AVI file with the matching `mjpeg`/`MPEG-4`/`dvvideo` and `pcm_*` streams and decodes the copied frames and samples unchanged; the interleaved WAV+video files keep all audio even when the audio outlasts the video.

## Westwood Studios VQA video decoding

**`decodeWsvqaFrames(input)`** decodes every video frame of a Westwood Studios VQA (`FORM`/`WVQA`) file whose video stream is paletted VQA v1/v2 or 15-bit hicolor (`colors == 0`, typical VQA3) in one pass and returns `{ info, frames }`: `frames` is an array of packed RGB24 byte arrays and `info` reports `format: "vqa"`, `codec: "ws_vqa"`, `width`, `height`, `pixel_format: "rgb24"` and `frame_count`. The restricted `av_wsvqa_open` demuxer reads the 42-byte `VQHD` header (version, dimensions, 4x2/4x4 vector size, partial-codebook frame count, palette flag), skips `FINF` and audio chunks, and combines each `VQFR` payload (and any preceding `VQFL` codebook chunk) into the video packet. The restricted VqaDecoder ports FFmpeg's `vqavideo.c` pal8 path: it scans `CBF0`/`CBFZ` full codebook, `CBP0`/`CBPZ` partial codebook accumulation, `CPL0` palette and `VPTZ` vector-map chunks, decodes format80 literal/back-reference/run-length opcodes with VQA1/VQA2 index mapping, renders the pal8 canvas and expands it to RGB24 with FFmpeg's 6-bit palette scaling. When `colors == 0`, the decoder uses FFmpeg master's hicolor path: `CBF0`/`CBFZ` 15-bit codebooks and `VPTR`/`VPRZ` block streams are decoded with the vector-run/skip control words and RGB555LE vectors are expanded to RGB24. VQA3 with a palette, invalid vector dimensions, missing `VPTZ`/`VPTR`/`VPRZ`, malformed format80 maps and truncated frames raise `DECODE_ERROR`.

Decoded frames match FFmpeg N-78313 byte-for-byte (`-cpuflags 0 -vsync 0 -f rawvideo -pix_fmt rgb24` reference) on FATE samples `cc-demo1-partial.vqa` (262144 bytes, 320x200, 38 frames, VQA2 with CBF0/CBP0/CPL0/VPTZ; frame 0 md5 `fe384f668da282694c29a84ebd33481d`) and `ws_snd.vqa` (100000 bytes, 240x150, 10 frames, VQA1 with CBFZ/CBPZ/CPL0/VPTZ; frame 0 md5 `af44c6dff90ed16dcdcb38dad4af660e`); the trailing truncated chunk in each partial FATE file is ignored after the complete frames. CLI and JS outputs are byte-identical (`cmp_vqa.mjs`) and reject junk, empty, truncated, VQA3-with-palette and malformed streams. FFmpeg N-78313 (n3.0) has no hicolor path (VQA3 is reported as not implemented and `colors == 0` still uses the pal8 decoder), so the hicolor port follows the master `vqavideo.c` routine; synthetic VQA3 fixtures with `VPTR` and `VPRZ` frames round-trip through CLI and JS and match the expected RGB555LE expansion (`cmp_vqa_hicolor.mjs`).

The corresponding CLI command is `wsvqa-decode-frames INPUT.vqa PREFIX`, which writes `PREFIX.N.raw` (packed RGB24 frames) and prints the summary JSON.

```js
const { info, frames } = ffmpeg.decodeWsvqaFrames(await readFile("clip.vqa"));
await writeFile("frame0.rgb", frames[0]);
```

CLI: `moonrun "$cli" -- wsvqa-decode-frames clip.vqa frame`.

## Release coverage

The npm API exposes the operations documented on this page: still-image decode/encode including JPEG/JPEG-LS, JPEG quality/4:2:2 selection (1–100), TIFF compression/DPI/software, RLE and indexed-palette encoder options, DDS (DXT/BC, DX10 uncompressed, UYVY/YUY2, 8/4-bit PAL8, G1 monochrome and post-processing) and JPEG 2000 (5/3 and 9/7 layouts); GIF/APNG/static-PNG animation decode and APNG/GIF encode; WAV, Wave64, AIFF/AIFF-C, AU (including float32/float64 and G.722/G.726LE), VOC, PVF, EPAF, Amiga 8SVX/16SV, Wideband WSD, MIDI SDS, Ogg FLAC, Ogg Vorbis and Ogg Speex audio paths (including native FLAC to Ogg FLAC stream-copy remuxing and Ogg FLAC/Matroska FLAC extraction to native FLAC, Matroska FLAC track extraction to Ogg FLAC (`mkvFlacToOggFlac`), Ogg FLAC extraction to Matroska (`oggFlacToMkv`), MP4/M4A/MOV FLAC extraction to Matroska (`movFlacToMkv`), MP4/M4A/MOV FLAC extraction to Ogg FLAC (`movFlacToOggFlac`), Matroska Vorbis track extraction to Ogg Vorbis (`mkvVorbisToOgg`), Matroska WavPack track extraction to native WavPack (`mkvWavpackToWavpack`), Matroska TTA track extraction to native TTA (`mkvTtaToTta`), Matroska MPEG audio track extraction to a raw MP1/MP2/MP3 stream (`mkvMpegAudioToRaw`), Matroska Speex track extraction to Ogg Speex (`mkvSpeexToOgg`), Matroska PCM track extraction to CAF (`mkvPcmToCaf`), Matroska PCM track extraction to MOV (`mkvPcmToMov`), Matroska PCM track extraction to AIFF/AIFC (`mkvPcmToAiff`), Matroska ALAC track extraction to CAF (`mkvAlacToCaf`), Matroska ALAC track extraction to M4A (`mkvAlacToM4a`), MP4/M4A/MOV ALAC track extraction to CAF (`mp4AlacToCaf`), MOV/MP4 IMA4 track extraction to CAF/AIFF-C (`movIma4ToCaf`/`movIma4ToAiff`), MOV/MP4 PCM extraction to CAF (`movPcmToCaf`), MOV/MP4 PCM extraction to AIFF/AIFC (`movPcmToAiff`), MOV/MP4 FLAC extraction to native FLAC (`movFlacToFlac`), MOV/MP4 MP3 extraction to raw MP3 (`movMp3ToRaw`), MOV/MP4 GSM extraction to raw GSM (`movGsmToRaw`)), ATRAC1 (AEA) audio; AIFC MACE3/MACE6, IMA4, SDX2/CBD2, ADP4, GSM, G.722 and G.726 decoding; MSN Siren (WAVE_FORMAT_MSNSIREN) decoding; RealAudio 14.4/28.8 raw decoding; ATRAC3 WAV, OMA/AA3 (ATRAC3, MP3, LPCM and ATRAC3AL base layer via `omaToWav`) and RealMedia genr decoding; Sierra SOL decoding; CRYO APC decoding; Amiga MAUD decoding; Xilam DERF / Marble WADY decoding; CAF, MP4/M4A, MOV and Matroska ALAC decoding, Matroska FLAC/Vorbis/MP1/MP2/MP3/Speex/TTA/WavPack/PCM track decoding (`mkvFlacToWav`/`mkvVorbisToWav`/`mkvMp3ToWav`/`mkvMpegAudioToWav`/`mkvPcmToWav`/`mkvSpeexToWav`/`mkvTtaToWav`/`mkvWavpackToWav`), M4A ALAC encoding (`wavToM4aAlac`), WAV IMA4-in-MOV encoding (`wavToMovIma4`), WAV PCM-in-MOV encoding (`wavToMovPcm`), WAV FLAC-in-MOV encoding (`wavToMovFlac`), WAV ALAC-in-MOV encoding (`wavToMovAlac`), native FLAC to MOV (`flacToMov`), Ogg FLAC extraction to MOV (`oggFlacToMov`), Matroska FLAC extraction to MOV (`mkvFlacToMov`), MP4/M4A/MOV ALAC track extraction to M4A (`mp4AlacToM4a`), MP4/M4A/MOV ALAC track extraction to Matroska (`mp4AlacToMkv`), CAF ALAC extraction to M4A (`cafAlacToM4a`), CAF ALAC track extraction to Matroska (`cafAlacToMkv`), CAF IMA4 extraction to MOV/AIFF-C (`cafIma4ToMov`/`cafIma4ToAiff`), CAF LPCM extraction to MOV (`cafPcmToMov`), CAF LPCM extraction to AIFF/AIFC (`cafPcmToAiff`), CAF LPCM to Matroska PCM (`cafPcmToMkv`), AIFF-C IMA4 extraction to CAF/MOV (`aiffIma4ToCaf`/`aiffIma4ToMov`), AIFF/AIFC PCM extraction to CAF (`aiffPcmToCaf`), AIFF/AIFC PCM extraction to MOV (`aiffPcmToMov`), AIFF/AIFC PCM to Matroska PCM (`aiffPcmToMkv`), CAF ALAC/LPCM/IMA4 encoding, AIFF-C IMA4/ADP4/G.722/G.726LE/G.711/GSM encoding (`wavToAiff` codec ima4/adp4/g722/g726/alaw/mulaw/gsm); CAF LPCM/IMA4, MOV IMA4 and MP4/M4A/MOV PCM (`sowt`/`twos`/`raw `/`in24`/`in32`/`fl32`/`fl64`/`alaw`/`ulaw`) and MP3 (`.mp3`/`mp3 `) and FLAC (`glbl`/`dfLa` STREAMINFO) and GSM (`agsm`) audio-track decoding; audio-only Matroska FLAC/Vorbis/MP3/MP2/ALAC/Speex/TTA/WavPack/PCM muxing; audio-only AVI muxing from integer PCM or float32/64 WAV (`wavToAvi`/`wav-to-avi`, PCM `pcm_u8`/`pcm_s16le`/`pcm_s24le`/`pcm_s32le`/`pcm_f32le`/`pcm_f64le`, 1024-frame `movi` chunks with `idx1` and optional `LIST INFO` tags); SWF and FLV audio muxing (MP3 and 4-bit Flash ADPCM; FLV audio decoding supports MP3 and 4-bit Flash ADPCM); additional PCM containers and track extractors (IRCAM, SoX, NIST SPHERE, AVR, Psion WVE, Yamaha SMAF MMF; SIFF, LXF (16/24/32-bit planar and 20-bit `pcm_lxf`) and VQA audio tracks); WMA v1/v2 encoding to xWMA and xWMA decoding; ASF WMA v1/v2, WMA Pro, WMA Lossless and WMA Voice decoding; native FLAC; MP1/MP2/MP3 decode (with LAME Xing/Info gapless delay/padding trimming); lossless and archival audio decode for WavPack, TTA, Shorten, QOA, APE, Musepack SV7/SV8, MLP/TrueHD, DSD (DSF/DFF, including DST-compressed DSDIFF) and G.723.1; PCM/telephony encode and decode for G.711 A-law/mu-law, G.722, G.726, GSM 06.10 and DFPWM; block/packet codecs for SBC/mSBC, classic aptX, SMPTE 302M, Blu-ray LPCM (16/20/24-bit), D-Cinema DAUD, DVD LPCM and planar s16le/s16be; audio encoding for TTA, WavPack, QOA, RoQ DPCM, ADPCM WAV (IMA/MS/Yamaha/OKI/CT/DK4/DK3 encoding and decoding, and Xan DPCM WAV decoding) and VOC Sound Blaster Pro ADPCM decoding, MP2, MP3 (CBR with optional Info frame and ID3v2 tags, and quality 0–9 VBR with optional Xing frame and ID3v2.4 tags) and Ogg Vorbis; Ogg FLAC encoding; RealAudio 14.4 encoding and RealMedia audio decoding (`wavToRm`/`wav-to-rm`, `realmediaRa144ToWav`/`realmedia-ra144-to-wav`); Y4M and IVF raw video containers, image2pipe splitting (PNG/MJPEG/DPX), MJPEG stream frame decoding (`decodeMjpegFrames`), TIFF multi-page decoding (`decodeTiffPages`); Ogg Theora, H.263, H.261, ASF WMV1/WMV2/MSMPEG4 v2/v3, MOV QTRLE/Cinepak/MSVideo1/RPZA/SMC/8BPS/MPEG-4 Part 2/DV/MJPEG, AVI MSRLE/TSCC/MJPEG/VP3/MSMPEG4 v1/MPEG-4 Part 2/DV, RealMedia RV10/RV20/RV30/RV40, raw DV, FLV1, Flash Screen Video v1/v2, MPEG-4 Part 2 (.m4v, including quarter-pel), Beam Software SIFF VBV1, LXF DV/MJPEG and Westwood VQA v1/v2 (pal8) and VQA3/15-bit hicolor frame and batch frame decoding; Ogg/Theora and Ogg Vorbis stream remuxing, Ogg Speex stream-copy remuxing (`oggSpeexRemux`), MPEG-4 Part 2 `.m4v` to Matroska video-track stream copy (`mpeg4ToMkv`), MPEG-1/2 elementary streams to Matroska (`mpegToMkv`), MJPEG stream, raw DV and MPEG-1/2 elementary streams to video-only LXF (`mjpegToLxf`/`dvToLxf`/`mpegToLxf`), synchronized WAV + MJPEG/DV/MPEG-1/2 LXF (`wavVideoToLxf`), video-only AVI from MJPEG, raw DV, MPEG-1/2 and MPEG-4 Part 2 elementary streams (`mjpegToAvi`/`mjpeg-to-avi`, `dvToAvi`/`dv-to-avi`, `mpegToAvi`/`mpeg-to-avi`, `mpeg4ToAvi`/`mpeg4-to-avi`) and synchronized WAV + MJPEG/DV/MPEG-1/2/MPEG-4 Part 2 AVI (`wavVideoToAvi`/`wav-video-to-avi`, optional `LIST INFO` tags), IVF VP8/VP9 to WebM stream copy (`ivfToWebm`), WebM VP8/VP9 track extraction to IVF (`webmToIvf`), stream-copy routing through `remux` (58 routes covering IVF/WebM, Ogg, LXF, Matroska, FLAC, ALAC, IMA4, PCM and raw audio track extraction) and packet inspection through `dumpPackets` (`ivf`, `webm`, `ogg`, `mxf`/`mxf:N` and `mkv`/`mkv:N` with per-stream and per-track reports), Matroska MPEG-4/MJPEG/PNG video-track frame decoding (`decodeMkvFrames`), Matroska MPEG-4 track extraction to `.m4v` (`mkvToM4v`), Matroska MJPEG track extraction to a JPEG stream (`mkvToMjpeg`), MJPEG stream to Matroska (`mjpegToMkv`), Matroska PNG track extraction to a PNG stream (`mkvToPng`) and PNG stream to Matroska (`pngToMkv`); subtitles (SRT ↔ WebVTT, and muxing to MP4 tx3g / Matroska text tracks), MP4/Matroska still-image tracks (PNG/MJPEG), RIFF/WAVE LIST/INFO, Broadcast Wave `bext` (`wavReadBext`/`wavSetBext`), Wave64 summarylist, FLAC VORBIS_COMMENT, MP3 ID3v2/ID3v1, WavPack APEv2 and Matroska container `Tags` metadata reading/writing (`w64ReadTags`/`w64SetTags`, `mp3ReadTags`/`mp3SetTags` with optional `writeId3v1`, `mp3ReadId3v1`/`mp3SetId3v1`, `wavpackReadTags`/`wavpackSetTags` with optional `wavToWavpack` `tags`, `mkvReadTags`/`mkvAddTags`/`mkvSetTags`), plus raw MP3/MP2 probe with ID3v2 or ID3v1 tags, zlib and MP4 Fast Start. It also exposes integer PCM WAV to 16-bit conversion (`toWav16`, CLI `to-wav16`), the MXF primer tag table (`mxfPrimerTags`, CLI `mxf-primer-tags`), and restricted MXF OP1a structural metadata (`mxfMetadata`, CLI `mxf-metadata`) with PCM audio extraction (`mxfToWav`, CLI `mxf-to-wav`). The source inventory also contains library-only implementations and full-tree features that are not callable through these packaged entries: the `libavfilter` package and full-tree CLIs (`cmd/decode-audio --af`, `cmd/extract-frame --vf`) are not part of the restricted snapshot (the packaged `wavFilter`/`y4mFilter`/`filterVideoFrame` entries above use restricted kernels, including the 96 video filters `crop`, `hflip`, `vflip`, `transpose`, `negate`, `limiter`, `lumakey`, `hue`, `vignette`, `colorbalance`, `colorchannelmixer`, `colorkey`, `drawbox`, `drawgrid`, `edgedetect`, `unsharp`, `swapuv`, `colorlevels`, `chromakey`, `convolution`, `pad`, `rotate`, `median`, `fade`, `gblur`, `lut`, `lutrgb`, `lutyuv`, `curves`, `colorcontrast`, `vibrance`, `colorize`, `huesaturation`, `colortemperature`, `selectivecolor`, `colorcorrect`, `gradfun`, `deband`, `chromashift`, `rgbashift`, `monochrome`, `pixelize`, `exposure`, `geq`, `avgblur`, `cas`, `dblur`, `scroll`, `removegrain`, `noise`, `bilateral`, `fillborders`, `lenscorrection`, `swaprect`, `shuffleplanes`, `guided`, `despill`, `yaepblur`, `hsvkey`, `hsvhold`, `chromanr`, `grayworld`, `il`, `shear`, `maskfun`, `epx`, `backgroundkey`, `lagfun`, `erosion`, `dilation`, `deflate`, `inflate`, `shufflepixels`, `floodfill`, `deblock`, `tonemap`, `normalize`, `nlmeans`, `xbr`, `premultiply`, `unpremultiply`, `premultiply_dynamic`, `prewitt`, `sobel`, `roberts`, `kirsch`, `scharr`, `hqx`, `field`, `tmix`, `greyedge`, `copy`, `null`, `dctdnoiz`, `pseudocolor` and `fftfilt`); MXF OP1a structural metadata reading (`mxfMetadata`/`mxf-metadata`, `probe`) and PCM audio extraction (`mxfToWav`/`mxf-to-wav`) are available in this package, and this package can write OP1a files from DV or MPEG-2 with optional PCM; the primer tag table is also exposed; OMA ATRAC3+/ATRAC3PAL/AAC, MPEG-4 Part 2 GMC/studio profiles, FLV video codecs other than FLV1 and Flash Screen Video v1/v2, LXF video codecs other than DV/MJPEG for decoding (MPEG-1/2 sequence headers are probed and MPEG-1/2 stream-copy writing is supported), LXF video muxing for rawvideo, Ogg Speex encoding remains out of scope, and every existing container-to-container conversion is also reachable through the documented `remux` routes; advanced audio encoder parameters stay fixed or at defaults (Vorbis encoding is stereo with quality 1–10 and default 8, aptX/SMPTE 302M/Blu-ray LPCM/D-Cinema DAUD parameters are fixed or at defaults, and 32-bit DAUD is absent); all restricted library modules are wired to file-level CLI/JS entries; `adpcm_duck` and `matroska_index_mux` remain internal helpers used by the ADPCM WAV and Matroska writers. The [checklist](../../doc/NPM_FEATURE_CHECKLIST.md) records the status of each row, the [integration audit](../../doc/NPM_CLI_INTEGRATION_AUDIT.md) records entry points and package verification, and the [MoonBit library guide](../USAGE.md) lists the directional library APIs.

For a TGA file, call `decodeImageAs(input, { format: "tga" })`. TGA has no mandatory leading signature, so this explicit format selects its decoder. CLI usage is `decode-image-as tga input.tga pixels.raw`. JPEG encoding uses `encodeImage` with `format: "jpeg"` and `pixelFormat: "rgb24"`, `"gray"`, `"yuvj420p"` or `"yuvj444p"`. The optional `quality` (1–100, default 85) changes the JPEG quantization tables; CLI usage is `encode-image jpeg rgb24 WIDTH HEIGHT INPUT.rgb OUTPUT.jpg [QUALITY]`. FFmpeg N-78313 decodes the quality 20, 85 and 95 outputs and their file sizes grow with quality (655/775/866 bytes for a 16x16 RGB test).

## Audio operations

- **`mpegAudioToWav(input)`** decodes an MP1, MP2 or MP3 elementary stream into signed 16-bit WAV using its stream sample rate and channel count. The input may start with ID3v2. The decoder skips an informational Xing/Info/VBRI frame. When a Xing/Info frame carries a LAME-style encoder string (`LAME`, `Lavf` or `Lavc`), FFmpeg's gapless rule is applied: the first `start_pad + 529` samples (encoder delay plus the 529-sample decoder delay) and the tail derived from `end_pad` and the Xing frame count (`first_discard_sample`/`last_discard_sample`) are trimmed. Non-LAME Info tags, tags without a frame count, `end_pad < 529`, and frame counts larger than the actual stream keep FFmpeg's protection semantics and are not end-trimmed; verified byte-for-byte against FFmpeg N-78313 on LAME-tagged files and patched tag variants.
- **`oggVorbisToWav(input)`** decodes a single Ogg Vorbis logical stream into interleaved signed 16-bit WAV, using the final Ogg granule to trim the presentation length. One to eight channels (mono through 7.1) decode to the matching WAV channel layout. Supply a single-stream Ogg file.
- **`oggVorbisRemux(input, { tags } = {})`** rewrites a single-stream Ogg Vorbis file through the restricted Ogg Vorbis muxer, copying the identification, comment and setup headers plus every audio packet and rebuilding granules from packet durations with the original presentation length. Omit `tags` to preserve the original comment header bytes verbatim, pass an object of Vorbis comment `KEY: value` strings to rebuild the comment header, or pass `{}` to clear the comments. Invalid Ogg Vorbis input raises `ENCODE_ERROR`.
- **`encodeWav(samples, { channels, sampleRate, bitsPerSample })`** wraps interleaved raw PCM samples. Use unsigned samples for 8 bit and signed little-endian samples for 16, 24, or 32 bit. Provide the channel count and sample rate in Hz. Each sample frame must contain one sample per channel.
- **`toWav16(input)`** converts integer PCM WAV to signed 16-bit PCM WAV at the source rate. It returns `{ data, channels, sampleRate, duration }`. Duration is in seconds. The conversion rounds to nearest even and clips to the signed 16-bit range.
- **`wavToFlac(input)`** losslessly encodes an integer PCM WAV as native FLAC. Use 8-, 16-, 24-, or 32-bit PCM with one to eight channels. The encoded stream preserves the sample rate and PCM data.
- **`flacToWav(input)`** decodes native FLAC into an integer PCM WAV. It retains the source sample rate and channels. Sample depths other than 8, 16, 24 or 32 are left aligned in the next wider WAV sample width. Input file metadata is outside these sample conversion operations.
- **`mp3ReadTags(input)`** reads the leading ID3v2.3/v2.4 tag of an MP3/MPEG audio file and returns it as an object keyed by FFmpeg's generic names (`title`, `artist`, `album`, `album_artist`, `date`, `genre`, `track`, `composer`, `encoder`, `copyright`, `disc`, `comment`), with custom `TXXX` descriptions kept verbatim. When the ID3v2 tag is absent or has no entries, the trailing ID3v1 tag is returned instead (generic `title`/`artist`/`album`/`date`/`comment`/`track`/`genre`, matching FFmpeg's fallback to `ff_id3v1_read`). Files with neither tag return `{}`; malformed/truncated ID3v2 tags or unsupported ID3v2 versions raise `DECODE_ERROR`.
- **`mp3SetTags(input, tags = {}, { writeId3v1 = false } = {})`** replaces the leading ID3v2 tag of a valid MP3/MPEG audio file with an ID3v2.4 tag written from the given object of `key: value` entries. Generic keys become native text frames (`title`→`TIT2`, `artist`→`TPE1`, `album`→`TALB`, `album_artist`→`TPE2`, `date`→`TDRC`, `genre`→`TCON`, `track`→`TRCK`, `composer`→`TCOM`, `encoder`→`TSSE`, `copyright`→`TCOP`, `disc`→`TPOS`); other keys become `TXXX` frames. Empty values are skipped and an empty object strips the tag, while audio frames and any trailing ID3v1 tag are preserved. With `writeId3v1: true` the trailing ID3v1 tag is also written (or replaced) from the same tags, matching FFmpeg's `-write_id3v1 1`; an empty object with `writeId3v1: true` strips both tags. Empty keys, keys containing `=` or NUL, and values containing NUL raise `TypeError`; non-boolean `writeId3v1` raises `TypeError`; non-MPEG audio or malformed existing tags raise `ENCODE_ERROR`. ID3v2.2 is not written. CLI: `mp3-set-tags INPUT.mp3 OUTPUT.mp3 [--id3v1] [KEY=VALUE ...]`.
- **`mp3ReadId3v1(input)`** reads the trailing 128-byte ID3v1 tag regardless of any leading ID3v2 tag and returns `title`/`artist`/`album`/`date`/`comment`/`track` (when byte 125 is zero and byte 126 is non-zero) and `genre` (when the genre byte is 0–191). Fields are NUL-terminated ISO-8859-1 with trailing spaces trimmed, the date is four bytes and the genre uses the 192-entry ID3v1 table. Files shorter than 129 bytes or without a `TAG` trailer return `{}`. CLI: `mp3-read-id3v1 INPUT.mp3`.
- **`mp3SetId3v1(input, tags = {})`** replaces (or removes) the trailing ID3v1 tag of a valid MP3/MPEG audio file, preserving the leading ID3v2 tag and audio frames. Only `title`, `artist`, `album`, `date`, `comment`, `track` and `genre` (generic keys or native ids `TIT2`/`TPE1`/`TALB`/`TYER`/`TDRC`/`TDAT`/`COMM`/`TRCK`/`TCON`) are written; fields are truncated to 30 bytes (date 4 bytes, track low byte, unknown genre 0xFF) and an empty object or only unrepresentable keys remove the trailer. Empty keys, keys containing `=` or NUL, and values containing NUL raise `TypeError`; non-MPEG audio or malformed existing ID3v2 tags raise `ENCODE_ERROR`. CLI: `mp3-set-id3v1 INPUT.mp3 OUTPUT.mp3 [KEY=VALUE ...]`.
- **`flacReadTags(input)`** reads the `VORBIS_COMMENT` entries of a native FLAC file and returns them as an object keyed by FFmpeg's generic comment names (`TRACKNUMBER` becomes `track`, `DESCRIPTION` becomes `comment`, `ALBUMARTIST` becomes `album_artist`; other field names are kept). Malformed FLAC input raises `DECODE_ERROR`.
- **`flacSetTags(input, tags = {})`** replaces the `VORBIS_COMMENT` metadata block of a native FLAC file with the given object of `KEY: value` entries and returns the rebuilt FLAC. Keys are Vorbis comment field names written verbatim (conventionally uppercase: `TITLE`, `ARTIST`, `ALBUM`, `DATE`, `GENRE`, `TRACKNUMBER`, `DESCRIPTION`, `ALBUMARTIST`, or any custom field). An empty object removes the comment block. Audio frames and all other metadata blocks (STREAMINFO, SEEKTABLE, PADDING, etc.) are preserved. Keys containing `=` or NUL and values containing NUL raise `TypeError`; invalid FLAC input raises `ENCODE_ERROR`. FFmpeg reads `TRACKNUMBER`/`DESCRIPTION`/`ALBUMARTIST` back as `track`/`comment`/`album_artist` and keeps other field names.
- **`oggFlacToWav(input)`** decodes a single Ogg FLAC logical stream (RFC 5334 mapping, as produced by `wavToOggFlac` or FFmpeg's `-c:a flac -f ogg`) into an integer PCM WAV. It reassembles the native FLAC stream from the mapping headers and decodes it with the native FLAC decoder, preserving the sample rate, channels, bit depth and samples. Chained or multiplexed streams are not supported.
- **`oggFlacToFlac(input)`** extracts a single-stream Ogg FLAC file as a native `fLaC` file without re-encoding: the mapping header, metadata blocks (including Vorbis comments) and every FLAC frame are preserved verbatim. Invalid Ogg FLAC input raises `ENCODE_ERROR`.
- **`oggFlacToMkv(input)`** extracts a single-stream Ogg FLAC file as an audio-only Matroska document (`A_FLAC`) without re-encoding: the native FLAC stream is wrapped into Matroska with `fLaC` + STREAMINFO as CodecPrivate and one FLAC frame per block. Wrong-codec Ogg (for example Vorbis), non-Ogg input and malformed input raise `ENCODE_ERROR`.
- **`oggFlacToMov(input)`** extracts a single-stream Ogg FLAC file as a complete QuickTime MOV file with one FLAC audio track (FFmpeg's `ms` WAV-tag sample entry with a `glbl` STREAMINFO box and one FLAC frame per sample) without re-encoding. Wrong-codec Ogg (for example Vorbis), non-Ogg input and malformed input raise `ENCODE_ERROR`.
- **`wavToOggFlac(input)`** encodes an integer PCM WAV (8-, 16-, 24- or 32-bit, one to eight channels) as Ogg FLAC. The PCM samples are encoded losslessly with the native FLAC encoder and framed with the Ogg FLAC mapping plus a Vorbis-comment metadata packet. The output is readable by FFmpeg and round-trips byte-identically through `oggFlacToWav`. **`flacToOggFlac(input)`** stream-copies a native FLAC file into Ogg FLAC without re-encoding: STREAMINFO, all metadata blocks (Vorbis comments ordered first with the last-block flag rewritten) and every audio frame are preserved; a FLAC file with no metadata blocks gets an empty VORBIS_COMMENT block so FFmpeg accepts the stream.
- **`oggSpeexToWav(input)`** decodes a single Ogg Speex stream into signed 16-bit PCM WAV at the header's sample rate (mono or stereo). It passes the first Speex header packet as extradata and decodes each Ogg packet in order. All decoded samples are kept, including libspeex encoder lookahead, so the sample count matches FFmpeg's decoder rather than the smaller final granule. Chained/multiplexed streams and invalid packets raise `DECODE_ERROR`.
- **`oggSpeexRemux(input, { tags } = {})`** rewrites a single-stream Ogg Speex file through the restricted Ogg page writer, preserving the Speex header and every audio packet with their timing (including the encoder lookahead offset carried in the granules). Omit `tags` to keep the original Vorbis comment packet verbatim, pass an object of `KEY: value` strings to rebuild it, or pass `{}` to clear the comments. Tag keys containing `=` or NUL and values containing NUL raise `TypeError`; invalid Ogg Speex input raises `ENCODE_ERROR`.
- **`wavToOggVorbis(input, { quality } = {})`** encodes a stereo 8-, 16-, 24- or 32-bit integer PCM WAV as Ogg Vorbis using the restricted Vorbis encoder (stereo only). `quality` is an integer from 1 to 10 (default 8) mapped to the encoder's FFmpeg quality scale; other numbers raise `RangeError` and the CLI rejects them too. Samples are normalised to [-1, 1), processed in 1024-sample blocks and zero-padded to a complete block. The final Ogg granule includes the 1024-sample pre-skip block, so `oggVorbisToWav` returns the original frame count (the signal is lossy; a 440 Hz tone round-trips with a mean error of about 8 S16 units at quality 8; higher quality produces larger bitstreams). Other channel counts or sample rates the encoder rejects raise `ENCODE_ERROR`.
- **`wavToOggSpeex(input, { quality } = {})`** encodes a mono or stereo 8- or 16-bit integer PCM WAV at 8, 16 or 32 kHz (narrowband, wideband or ultra-wideband) as Ogg Speex using the native CBR Speex encoder. `quality` is an integer from 0 to 10 (default 8); other numbers raise `RangeError`. One Speex frame is written per Ogg audio packet, the Vorbis-comment vendor is `moonbit`, and Ogg granules follow `speexenc` (`(id + 1) * frame_size - lookahead`, clamped to the input length). Audio packets match `speexenc` from libspeex 1.2.1 (portable scalar build; x86 SSE builds differ at rare rounding ties) byte for byte on the verified tones and qualities, and the comment packet differs only in vendor text. `oggSpeexToWav` decodes the stream back to 16-bit WAV at all decoded packet samples (including encoder lookahead). Unsupported rates, 24/32-bit or non-integer PCM, other channel counts and empty audio raise `ENCODE_ERROR`.
- **`w64ToWav(input)`** decodes a Wave64 file containing 8/16/24/32-bit little-endian integer PCM, IEEE float32/float64, A-law or mu-law into WAV. Integer PCM keeps its bit depth (8-bit becomes unsigned WAV); G.711 is expanded to signed 16-bit; float32 and float64 are written as IEEE-float WAVs (float64 uses WAVE_FORMAT_EXTENSIBLE).
- **`wavToW64(input)`** encodes a 1- to 64-channel 8/16/24/32-bit integer PCM or IEEE float32/float64 WAV as Wave64, preserving sample rate, channel count and samples. More than two channels and 64-bit float use WAVE_FORMAT_EXTENSIBLE in the fmt chunk; malformed or unsupported input raises `ENCODE_ERROR`.
- **`w64ReadTags(input)`** reads the Wave64 `summarylist` tags and returns them as an object keyed by FFmpeg's generic names (`title`, `artist`, `album`, `comment`, `date`, `genre`, `copyright`, `language`, `track`, `encoder`, `encoded_by`, `timecode`). Malformed Wave64 input raises `DECODE_ERROR`.
- **`w64SetTags(input, { title, artist, album, comment, date, genre, copyright, language, track, encoder, encodedBy, timecode } = {})`** replaces the Wave64 `summarylist` chunk and returns the rebuilt file. Existing tags are replaced; empty fields are skipped and an empty options object removes the summarylist. Audio data and all other chunks are preserved, and the 64-bit Wave64 size is rewritten. Keys use the same generic names or native four-character INFO ids (`INAM`, `IART`, ...) as `wavSetTags`; unknown keys raise `ENCODE_ERROR`.
- **`wavReadTags(input)`** reads the RIFF `LIST`/`INFO` tags of a WAV/RF64 file and returns them as an object keyed by FFmpeg's generic names (`title`, `artist`, `album`, `comment`, `date`, `genre`, `copyright`, `language`, `track`, `encoder`, `encoded_by`, `timecode`). Malformed WAV input raises `DECODE_ERROR`.
- **`wavSetTags(input, { title, artist, album, comment, date, genre, copyright, language, track, encoder, encodedBy, timecode } = {})`** replaces the RIFF `LIST`/`INFO` metadata chunk of a RIFF/WAVE or RF64 file and returns the rebuilt file. Existing tags are replaced; empty fields are skipped and an empty options object removes the INFO chunk. Audio data and all other chunks are preserved, and the RIFF/RF64 size is rewritten. The 12 option names map to FFmpeg's generic RIFF INFO keys, and FFmpeg reads all of them back as file metadata.
- **`wavReadBext(input)`** reads the Broadcast Wave `bext` chunk of a RIFF/WAVE or RF64 file and returns `{ description, originator, originatorReference, originationDate, originationTime, timeReference, umid, codingHistory }`, or `null` when the file has no `bext` chunk. `timeReference` is a decimal string (the full 64-bit value) and `umid` is `0x` plus uppercase hex (64 digits for a basic UMID, 128 for an extended UMID). Malformed WAV or bext input raises `DECODE_ERROR`.
- **`wavSetBext(input, { description, originator, originatorReference, originationDate, originationTime, timeReference, umid, codingHistory } = {})`** inserts or replaces the RIFF/RF64 `bext` chunk and returns the rebuilt file. Existing `bext` chunks are replaced, a new chunk is written right after `fmt ` (version 1, 64-byte UMID, NUL-terminated coding history), and an empty options object (or `null`) removes the chunk; removing a missing chunk returns the input unchanged. `timeReference` accepts a non-negative safe integer, bigint or decimal string up to `18446744073709551615`; `umid` accepts `0x`-prefixed or bare hex (1–64 bytes, zero-padded to 64 bytes) or a `Uint8Array`/`ArrayBuffer` of at most 64 bytes. Audio data, INFO tags and all other chunks are preserved and the RIFF/RF64 size is rewritten. Invalid WAV input, time reference or UMID raises `ENCODE_ERROR`. CLI: `wav-set-bext INPUT.wav OUTPUT.wav [KEY=VALUE ...]` (keys `description`, `originator`, `originator_reference`, `origination_date`, `origination_time`, `time_reference`, `umid`, `coding_history`; no pairs removes the chunk); read with `wav-read-bext INPUT.wav`.
- **`wavpackReadTags(input)`** reads the trailing APEv2 tag of a WavPack `.wv` file and returns its key/value pairs as an object (keys keep the case stored in the tag; values are decoded as UTF-8). Files without an APEv2 tag return `{}`; non-WavPack or malformed input raises `DECODE_ERROR`.
- **`wavpackSetTags(input, tags = {})`** replaces the trailing APEv2 tag of a WavPack `.wv` file and returns the rebuilt file. Keys must be 1–255 printable ASCII characters (`0x20`–`0x7E`) without `=`; values cannot contain NUL; empty values are skipped and an empty object removes the tag. Audio blocks and any trailing ID3v1 tag are preserved; invalid keys/values throw `TypeError` and non-WavPack input raises `ENCODE_ERROR`. CLI: `wavpack-set-tags INPUT.wv OUTPUT.wv [KEY=VALUE ...]`; read with `wavpack-read-tags INPUT.wv`.
- **`mkvReadTags(input)`** reads the container-level `Tags` SimpleTag pairs of a Matroska/WebM file and returns them as an object keyed by tag name (with FFmpeg's `LEAD_PERFORMER` → `performer` and `PART_NUMBER` → `track` mapping). Track/chapter/attachment-targeted Tags are skipped, nested SimpleTags are supported, and malformed/non-EBML input raises `DECODE_ERROR`.
- **`mkvAddTags(input, tags = {})`** appends a Matroska/WebM container-level `Tags` element carrying the given object entries before the first Cluster. Keys are uppercased and spaces become underscores on UTF-8 bytes (matching FFmpeg's `mkv_write_tags`), existing Tags are preserved, and appended duplicate keys win in last-value readers. Insertion updates SeekHead and Cues positions that refer to the shifted Clusters. Non-Matroska input, unknown-size Segments and malformed structures raise `ENCODE_ERROR`; an empty object returns the input unchanged. CLI: `mkv-add-tags INPUT.mkv OUTPUT.mkv [KEY=VALUE ...]`; read with `mkv-read-tags INPUT.mkv`.
- **`mkvSetTags(input, tags = {})`** replaces all Matroska/WebM `Tags` elements before the first Cluster with one container-level `Tags` element carrying the given object entries (same key uppercasing and space-to-underscore mangling as `mkvAddTags`). Track/chapter/attachment-targeted Tags in the replaced elements and any additional container Tags are removed, so only the new entries remain; `mkvReadTags` then returns just those entries. An empty object replaces existing Tags with an empty `Tags` element (or leaves a file without Tags unchanged). SeekHead and Cues positions that refer to shifted Clusters are updated; Tags placed after the first Cluster, unknown-size Segments, non-Matroska input and malformed structures raise `ENCODE_ERROR`. CLI: `mkv-set-tags INPUT.mkv OUTPUT.mkv [KEY=VALUE ...]`.
- **`aiffToWav(input)`** decodes AIFF or AIFF-C with signed/unsigned integer PCM (8/16/24/32-bit big-endian, and AIFC `sowt` 16-bit little-endian), G.711 A-law/mu-law, big-endian float32/float64, AIFC MACE3/MACE6 (`MAC3`/`MAC6`), AIFC IMA4 (`ima4`), SDX2/CBD2 DPCM, ADP4 (Westwood IMA), AIFC GSM, G.722 and G.726LE, decoded to 16-bit WAV where applicable. Sample counts are trimmed using the `COMM` frame count. AIFC `fl32` becomes a 32-bit float WAV and `fl64` becomes a WAVE_FORMAT_EXTENSIBLE 64-bit float WAV.
- **`wavToAiff(input)`** encodes an 8/16/24/32-bit integer PCM WAV as AIFF (big-endian samples, `FORM`/`COMM`/`SSND`, 80-bit extended sample rate). 8-bit WAV samples are converted from unsigned to signed AIFF. IEEE float32/float64 WAV input is written as AIFF-C with `fl32`/`fl64` compression and big-endian float samples. The sample rate, channel count and samples are preserved. With `{ codec: "ima4" }` a mono or stereo integer PCM WAV is encoded as AIFF-C `ima4`: 64-sample blocks become 34-byte Apple IMA4 packets per channel (the output is byte-identical to FFmpeg's `adpcm_ima_qt` AIFF muxer for mono and stereo samples). With `{ codec: "adp4" }` a mono or stereo integer PCM WAV is encoded as AIFF-C `ADP4` using Westwood IMA (two samples per byte, low nibble first; COMM packet count uses the 1024-sample alignment and the final byte pads the missing high nibble with zero). The output is byte-identical to the FFmpeg reference file for mono and stereo (md5 `a0ed733742c9f790ba504ecfd7428ffc` / `bdf11ceed70e98b675ddd8b2000cb9b3`). `aiffToWav` decodes the bytes low-nibble-first, matching FFmpeg 5.0 and later; FFmpeg N-78313 (before the 5.0 fix) decoded IMA WS high-nibble-first and therefore produces different PCM from the same file. With `{ codec: "g722" }` a 16000 Hz mono WAV becomes AIFF-C `G722` (4-bit COMM, block alignment 1); `{ codec: "g726" }` encodes an 8000 Hz mono WAV as 5-bit little-endian `G726` (block alignment 5); `{ codec: "gsm" }` encodes an 8000 Hz mono WAV as native 33-byte `GSM ` frames (160 samples per frame, final frame silence padded, odd payload padded with an IFF zero byte); `{ codec: "alaw" }` and `{ codec: "mulaw" }` encode mono or stereo integer PCM as AIFF-C 8-bit G.711 with COMM block alignment equal to the channel count. The G.722, G.726 and G.711 outputs are byte-identical to the FFmpeg reference files used by the integration tests. Other codec names throw `RangeError`.
- **`auToWav(input)`** decodes a Sun/NeXT AU file into WAV. It supports G.711 mu-law/A-law, signed 8/16/24/32-bit big-endian PCM, big-endian IEEE float32/float64 (written as 32-bit float WAV / WAVE_FORMAT_EXTENSIBLE 64-bit float WAV), G.722 (tag 24, mono) and G.726LE (tags 23/25/26/0x37323632, 2–5-bit codewords, mono) decoded to 16-bit WAV. The header annotation field is skipped; other encodings raise `DECODE_ERROR`.
- **`wavToAu(input)`** encodes an 8/16/24/32-bit integer PCM WAV as Sun AU (signed big-endian PCM, 24-byte header). IEEE float32/float64 WAV input uses AU encoding tags 6/7 with big-endian float samples. The sample rate, channel count and samples are preserved.

```js
const wav = await readFile("recording.wav");
const flac = ffmpeg.wavToFlac(wav);
await writeFile("recording.flac", flac);
await writeFile("roundtrip.wav", ffmpeg.flacToWav(flac));
await writeFile("tagged.flac", ffmpeg.flacSetTags(flac, { TITLE: "Song", ARTIST: "Band", TRACKNUMBER: "3" }));
await writeFile("16bit.wav", ffmpeg.toWav16(wav).data);

const oggFlac = ffmpeg.wavToOggFlac(wav);
await writeFile("recording.oga", oggFlac);
await writeFile("remux.oga", ffmpeg.flacToOggFlac(await readFile("recording.flac")));
await writeFile("restored.oga.wav", ffmpeg.oggFlacToWav(oggFlac));
await writeFile("extracted.flac", ffmpeg.oggFlacToFlac(await readFile("remux.oga")));
await writeFile("track.mkv", ffmpeg.oggFlacToMkv(await readFile("remux.oga")));
await writeFile("track.mov", ffmpeg.oggFlacToMov(await readFile("remux.oga")));
await writeFile("recording.w64", ffmpeg.wavToW64(wav));
await writeFile("tagged.w64", ffmpeg.w64SetTags(await readFile("recording.w64"), { title: "Song", artist: "Band", album: "Demo", track: "3" }));
console.log(ffmpeg.w64ReadTags(await readFile("tagged.w64")));
await writeFile("tagged.wav", ffmpeg.wavSetTags(wav, { title: "Song", artist: "Band", album: "Demo", track: "3" }));
console.log(ffmpeg.wavReadTags(await readFile("tagged.wav")));
await writeFile("tagged.mp3", ffmpeg.mp3SetTags(await readFile("input.mp3"), { title: "Song", artist: "Band", album: "Demo", composer: "Composer" }));
console.log(ffmpeg.mp3ReadTags(await readFile("tagged.mp3")));
await writeFile("tagged.mkv", ffmpeg.mkvAddTags(await readFile("clip.mkv"), { title: "Clip", artist: "Band" }));
console.log(ffmpeg.mkvReadTags(await readFile("tagged.mkv")));
await writeFile("retagged.mkv", ffmpeg.mkvSetTags(await readFile("tagged.mkv"), { title: "Final", artist: "Band" }));
console.log(ffmpeg.mkvReadTags(await readFile("retagged.mkv")));
await writeFile("tagged.wv", ffmpeg.wavToWavpack(wav, { tags: { Title: "Song", Artist: "Band" } }));
await writeFile("retagged.wv", ffmpeg.wavpackSetTags(await readFile("tagged.wv"), { Title: "Final" }));
console.log(ffmpeg.wavpackReadTags(await readFile("retagged.wv")));
await writeFile("recording.aiff", ffmpeg.wavToAiff(wav));
await writeFile("recording-ima4.aiff", ffmpeg.wavToAiff(wav, { codec: "ima4" }));
await writeFile("recording-adp4.aiff", ffmpeg.wavToAiff(wav, { codec: "adp4" }));
await writeFile("recording-g722.aiff", ffmpeg.wavToAiff(await readFile("speech-16k.wav"), { codec: "g722" }));
await writeFile("recording-g726.aiff", ffmpeg.wavToAiff(await readFile("speech-8k.wav"), { codec: "g726" }));
await writeFile("recording-alaw.aiff", ffmpeg.wavToAiff(wav, { codec: "alaw" }));
await writeFile("recording-mulaw.aiff", ffmpeg.wavToAiff(wav, { codec: "mulaw" }));
await writeFile("recording-gsm.aiff", ffmpeg.wavToAiff(await readFile("speech-8k.wav"), { codec: "gsm" }));
await writeFile("recording.au", ffmpeg.wavToAu(wav));
await writeFile("from-speex.wav", ffmpeg.oggSpeexToWav(await readFile("speech.spx")));
await writeFile("recording.ogg", ffmpeg.wavToOggVorbis(wav));
await writeFile("recording-q6.ogg", ffmpeg.wavToOggVorbis(wav, { quality: 6 }));
await writeFile("recording.spx", ffmpeg.wavToOggSpeex(await readFile("speech-16k.wav")));
await writeFile("recording-q4.spx", ffmpeg.wavToOggSpeex(await readFile("speech-16k.wav"), { quality: 4 }));
await writeFile("remuxed.ogg", ffmpeg.oggVorbisRemux(await readFile("vorbis.ogg"), { tags: { TITLE: "Clip", ARTIST: "Band" } }));
await writeFile("remuxed.spx", ffmpeg.oggSpeexRemux(await readFile("speech.spx"), { tags: { TITLE: "Clip", ARTIST: "Band" } }));
```

## Lossless and archival audio decoding

Each method takes the complete encoded file as a `Uint8Array`/`ArrayBuffer` and returns a RIFF/WAVE file (`Uint8Array`). Sample rate, channel count and sample depth come from the stream itself; no parameters are needed. Errors raise `DECODE_ERROR`.

- **`wavpackToWav(input)`** decodes a WavPack (`.wv`) file. 8/16-bit streams produce 16-bit WAV; 24/32-bit streams are stored as left-aligned 32-bit samples and produce 32-bit WAV (matching FFmpeg's `s32` output for >16-bit WavPack). Lossless and bit-exact against FFmpeg on 16-, 24- and 32-bit fixtures.
- **`ttaToWav(input)`** decodes a True Audio (`.tta`) file. 8-bit produces 8-bit WAV, 16-bit produces 16-bit WAV, and 24/32-bit produce 32-bit WAV (left-aligned). Verified bit-exact against FFmpeg for 8-, 16- and 24-bit stereo and 16-bit mono.
- **`shortenToWav(input)`** decodes a Shorten (`.shn`) file at its native 8/16/24/32-bit depth. Like FFmpeg, complete blocks of a truncated stream are decoded without raising. Verified bit-exact against FFmpeg on the truncated FATE sample.
- **`qoaToWav(input)`** decodes a QOA ("Quite OK Audio") file to 16-bit WAV. Frame chain length is validated against the file header's sample count. Deterministic across the reference fixtures.
- **`apeToWav(input)`** decodes a Monkey's Audio (`.ape`) file at its native 8/16/24/32-bit depth, trimming to the header's total sample count. Verified bit-exact against FFmpeg on full and short APE fixtures (the decoder is re-fed each packet until the whole frame is consumed).
- **`mpc7ToWav(input)`** decodes a Musepack SV7 (`.mpc`) file to 16-bit stereo WAV (SV7 is always stereo). Output length matches FFmpeg; sample values agree to within ±1 S16 (FFmpeg's float synthesis versus this fixed-point port).
- **`mpc8ToWav(input)`** decodes a Musepack SV8 (`.mpc`) file to 16-bit WAV at the stream's channel count, trimmed to the header sample count. Output agrees with FFmpeg to within ±1 S16; FFmpeg additionally emits its padded final frame (1035 extra stereo frames on the 11.7 s fixture).

```js
const wv = await readFile("track.wv");
await writeFile("track.wav", ffmpeg.wavpackToWav(wv));
await writeFile("lossless.tta.wav", ffmpeg.ttaToWav(await readFile("lossless.tta")));
await writeFile("clip.shn.wav", ffmpeg.shortenToWav(await readFile("clip.shn")));
await writeFile("tone.qoa.wav", ffmpeg.qoaToWav(await readFile("tone.qoa")));
await writeFile("archive.ape.wav", ffmpeg.apeToWav(await readFile("archive.ape")));
await writeFile("sv7.wav", ffmpeg.mpc7ToWav(await readFile("sv7.mpc")));
await writeFile("sv8.wav", ffmpeg.mpc8ToWav(await readFile("sv8.mpc")));
```
## Audio encoding

Each method takes an integer PCM WAV and returns the complete encoded file or elementary stream as a `Uint8Array`. Samples deeper than the codec's native depth are reduced as noted. Errors raise `ENCODE_ERROR`.

- **`wavToTta(input)`** encodes an 8-, 16- or 24-bit mono/stereo (up to 16-channel) integer PCM WAV as a complete native TTA1 file with header, seek table and range-coded frames. Output of 8/16-bit input round-trips byte-exactly through `ttaToWav`; 24-bit input decodes to 32-bit WAV with the 24-bit samples left aligned. FFmpeg and this library decode the produced files byte-identically for 8-, 16- and 24-bit stereo inputs. 32-bit input is rejected.
- **`wavToWavpack(input, { tags } = {})`** encodes a mono or stereo 16-, 24- or 32-bit integer PCM WAV as a complete WavPack `.wv` file. Encoding is lossless: 16- and 32-bit inputs round-trip byte-exactly through `wavpackToWav`, and 24-bit input decodes to 32-bit WAV with the same samples left aligned. When `tags` is provided, the output carries a trailing APEv2 tag with the same key/value rules as `wavpackSetTags`; FFmpeg reads the tags back and decodes the audio unchanged. FFmpeg and this library decode the produced 16/24/32-bit files byte-identically.
- **`wavToAvi(input, { tags } = {})`** wraps an integer PCM WAV (8/16/24/32-bit) or IEEE float32/float64 WAV as an audio-only AVI file with RIFF `hdrl`/`movi`/`idx1` structure. Integer samples stay `pcm_u8`/`pcm_s16le`/`pcm_s24le`/`pcm_s32le`; float32/float64 become `pcm_f32le`/`pcm_f64le`. Samples are written in 1024-frame `00wb` chunks and indexed in `idx1`. When `tags` is provided, an object of key/value pairs is written as a RIFF `LIST`/`INFO` chunk: generic keys map to `INAM` (title), `IART` (artist), `IPRD` (album), `ICMT` (comment), `IGNR` (genre), `ICRD` (date), `ISFT` (encoder), `ICOP` (copyright), `IPRT` (track), `ISBJ` (subject) and `ILNG` (language), other four-character keys starting with `I` are written verbatim and other keys are ignored. Omitting `tags` or passing `{}` writes no INFO chunk. Tag keys must be 1–255 printable ASCII characters without `=` and values cannot contain NUL (otherwise `TypeError`); malformed or unsupported WAV input raises `ENCODE_ERROR`. CLI: `wav-to-avi INPUT.wav OUTPUT.avi [KEY=VALUE ...]`.
- **`wavToQoa(input)`** encodes a mono-to-8-channel integer PCM WAV as a complete `qoaf` QOA file (samples reduced to signed 16-bit). QOA is lossy: on the verification tones a round trip measured 52.74 dB SNR at 8 kHz mono, 68.15 dB at 48 kHz mono and 68.31 dB at 44.1 kHz stereo, with the original frame count preserved.
- **`wavToRoqDpcm(input)`** encodes a mono or stereo integer PCM WAV as raw RoQ DPCM audio chunks (samples reduced to signed 16-bit, final 735-frame chunk zero-padded). **`roqDpcmToWav(input, { channels = 2, sampleRate = 48000 } = {})`** decodes the chunk stream back to signed 16-bit WAV; `channels` is 1 or 2 and `sampleRate` is explicit. Aligned round-trip SNR measured 50.33 dB for 44.1 kHz stereo and 43.29 dB for 8 kHz mono. Decoding returns whole 735-frame chunks including padding.
- **`wavToAdpcmWav(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {})`** encodes a mono or stereo integer PCM WAV as a complete ADPCM RIFF/WAVE file. `codec` is `adpcm_ima_wav`, `adpcm_ms`, `adpcm_yamaha`, `adpcm_ima_oki`, `adpcm_ct`, `adpcm_ima_dk4` or `adpcm_ima_dk3` (stereo only); `blockSize` is a power of two from 32 to 8192. The final block is zero-padded and the `fact` chunk records the original frame count. **`adpcmWavToWav(input)`** decodes ADPCM RIFF/WAVE files (plain or extensible tags) to signed 16-bit PCM WAV, trimming zero padding with the `fact` count. Besides IMA WAV (0x0011), MS (0x0002) and Yamaha (0x0020), it decodes Dialogic OKI ADPCM (0x0010/0x0017), Creative ADPCM (0x0200) and Duck IMA DK4/DK3 (0x0061/0x0062, DK3 stereo-only); these four extra variants match FFmpeg byte-for-byte on synthetic WAV fixtures. Xan DPCM WAV (0x594A, mono or stereo) is also decoded: each packet carries independent 2-byte predictor seeds per channel and packets are split with the same rate-derived WAV packet size as FFmpeg (2048 bytes per channel at 22.05 kHz). On the 4,106-frame fixtures the stereo output matches FFmpeg N-78313 byte-for-byte and both mono and stereo outputs match the FFmpeg 9.0.3 reference md5s; N-78313's older WAV demuxer splits mono at 4096 bytes and therefore returns 4,108 frames. On 44.1 kHz stereo tones, encoded round trips measured about 42-45 dB SNR; MS and Yamaha decodes are bit-identical between FFmpeg and this library, while the IMA WAV decoder differs from FFmpeg by up to a few tens of LSB (about 46 dB SNR between the two decoders; both are close to the encoded signal). The OKI, CT, DK4 and DK3 encoders write the matching WAV tags (0x0010/0x0200/0x0061/0x0062) with block-local state; FFmpeg decodes their output identically to this library's decoder after fact trimming. Unknown codecs and invalid block sizes are rejected.
- **`wavToMp3(input, { bitRate = 128000, xing = false, title = "", artist = "", album = "" } = {})`** encodes a mono or stereo integer PCM WAV (samples reduced to signed 16-bit) as an MPEG-1/2 Layer III elementary stream at `bitRate` bits/s, using 576/1152-sample frames and zero-padding the final partial frame. With default options it writes raw MP3 frames (no ID3 or Xing header). With `xing: true` a leading CBR Info metadata frame (frame/byte counts, 100-entry TOC, quality) is prepended; non-empty `title`/`artist`/`album` are written as an ID3v2.4 tag before the audio. Neither wrapper changes decoded PCM; FFmpeg recognizes the Info frame and displays the ID3 metadata. This is the shine-derived fixed-point encoder; on a 440 Hz stereo tone the encoded stream decodes to about 15.3 dB SNR relative to the source after alignment (libmp3lame's reference MP3 measures about 16.0 dB on the same tone, so this reflects MP3 coding of a pure tone rather than a wiring issue). Variable-bitrate encoding is provided by `wavToMp3Vbr` (below). FFmpeg confirms the streams decode cleanly; at 192 kbit/s this library and FFmpeg decode identically, and at 128 kbit/s they differ by at most 2 S16 on about 2% of samples.
- **`wavToMp3Vbr(input, { quality = 5, xing = false, title = "", artist = "", album = "" } = {})`** encodes a mono or stereo integer PCM WAV as a variable-bitrate MPEG-1/2 Layer III elementary stream. `quality` is an integer from 0 to 9 (out-of-range values throw `RangeError`); higher quality selects higher bitrates, chosen frame by frame from the available rates for the source sample rate based on each frame's peak level with no psychoacoustic model. With `xing: true` a leading Xing metadata frame (frame/byte counts, 100-entry TOC, quality) is prepended when it fits; non-empty `title`/`artist`/`album` are written as an ID3v2.4 tag. CLI usage is `wav-to-mp3-vbr QUALITY INPUT.wav OUTPUT.mp3` and `wav-to-mp3-vbr-tagged QUALITY XING TITLE ARTIST ALBUM INPUT.wav OUTPUT.mp3`; CLI and JS outputs are byte-identical. Every produced frame parses as a valid MPEG audio frame and FFmpeg decodes the streams cleanly.
- **`wavToMp2(input, { bitRate = 192000 } = {})`** encodes a mono or stereo integer PCM WAV as a raw MPEG-1/2 Layer II elementary stream in 1152-sample frames per channel, zero-padding the final partial frame. On the 440 Hz stereo tone, aligned round-trip SNR is 42.41 dB at 192 kbit/s and 30.73 dB at 128 kbit/s; this library and FFmpeg decode the produced streams identically at both bitrates.

```js
const wav = await readFile("recording.wav");
await writeFile("track.tta", ffmpeg.wavToTta(wav));
await writeFile("track.wv", ffmpeg.wavToWavpack(wav));
await writeFile("recording.avi", ffmpeg.wavToAvi(wav, { tags: { title: "Song", artist: "Band" } }));
await writeFile("tone.qoa", ffmpeg.wavToQoa(wav));
const roq = ffmpeg.wavToRoqDpcm(wav);
await writeFile("tone.roq", roq);
await writeFile("tone.roq.wav", ffmpeg.roqDpcmToWav(roq, { channels: 2, sampleRate: 44100 }));
const adpcm = ffmpeg.wavToAdpcmWav(wav, { codec: "adpcm_ms", blockSize: 1024 });
await writeFile("adpcm.wav", adpcm);
await writeFile("adpcm.pcm.wav", ffmpeg.adpcmWavToWav(adpcm));
const mp3 = ffmpeg.wavToMp3(wav, { bitRate: 128000 });
const mp2 = ffmpeg.wavToMp2(wav, { bitRate: 192000 });
const mp3Pcm = ffmpeg.mpegAudioToWav(mp3);
const vbr = ffmpeg.wavToMp3Vbr(wav, { quality: 4, xing: true, title: "Tone" });
await writeFile("tone.vbr.mp3", vbr);
```
## PCM, telephony and bit-packed audio codecs

These raw codecs carry no stream parameters, so rate, channel count, codeword width or endianness are explicit options. Decoding methods return WAV; encoding methods return the raw coded bytes. Input WAVs use integer PCM (8/16/24/32-bit); samples deeper than 16 bits are reduced to 16-bit before encoding.

- **`alawToWav(input, { channels = 1, sampleRate = 8000 } = {})`** and **`mulawToWav(input, { channels = 1, sampleRate = 8000 } = {})`** expand raw G.711 A-law / mu-law bytes to interleaved signed 16-bit WAV. `channels` and `sampleRate` only describe the raw stream for the WAV header (any positive values are accepted). **`wavToAlaw(input)`** / **`wavToMulaw(input)`** encode an integer PCM WAV to raw G.711 bytes, one byte per sample. Encoded bytes and decoded samples are bit-identical to FFmpeg for 8 kHz mono.
- **`g722ToWav(input)`** decodes raw G.722 (64 kbit/s, 8 kHz codewords) to mono signed 16-bit WAV at 16000 Hz; each input byte produces two output samples. **`wavToG722(input)`** encodes a mono integer PCM WAV (expected 16000 Hz) to raw G.722; two input samples form one codeword, so an odd trailing sample is paired with itself. Stereo input raises `ENCODE_ERROR`. Encoding is byte-identical to FFmpeg and decoding is sample-identical for a 0.5 s tone.
- **`g726ToWav(input, { bits = 4, sampleRate = 8000, littleEndian = false } = {})`** decodes raw G.726 to mono signed 16-bit WAV. `bits` is the codeword width 2, 3, 4 or 5; `littleEndian` selects little-endian bit packing (otherwise big-endian). **`wavToG726(input, { bits = 4, littleEndian = false } = {})`** encodes a mono integer PCM WAV to raw G.726. For all four codeword widths the encoded bytes and the decoded samples are bit-identical to FFmpeg (at 32 kbit/s etc.); the little-endian variant round-trips through the same pair.
- **`gsmToWav(input, { sampleRate = 8000, wav49 = false } = {})`** decodes raw GSM 06.10 to mono signed 16-bit WAV. The native format uses 33-byte frames (160 samples each, 0xD magic nibble); `wav49: true` uses 65-byte WAV49 blocks (320 samples each). Decoder state carries across frames, and malformed or truncated frame lengths raise `DECODE_ERROR`. **`wavToGsm(input, { wav49 = false } = {})`** encodes a mono WAV to raw GSM frames; a final incomplete 160- or 320-sample block is zero-padded. Decoding the FFmpeg GSM fixture is sample-identical to FFmpeg, and FFmpeg's raw GSM demuxer decodes our encoded output identically to this library. GSM is a lossy speech codec, so round-trip error on synthetic tones is expected.
- **`dfpwmToWav(input, { sampleRate = 48000 } = {})`** decodes raw DFPWM1a (1 bit per sample, LSB first) to mono 8-bit unsigned PCM WAV; each input byte yields eight samples. **`wavToDfpwm(input)`** encodes a mono 8-bit or 16-bit integer PCM WAV to raw DFPWM1a bytes (16-bit input uses its high byte; eight samples pack into one byte, low bit first). DFPWM is designed for high sample rates: a 48 kHz sine round-trips with about 19.7 dB SNR once the decoder's fixed group delay is accounted for; do not judge it at 8 kHz.

```js
const wav = await readFile("base8k.wav");
await writeFile("alaw.wav", ffmpeg.alawToWav(await readFile("voice.alaw"), { channels: 1, sampleRate: 8000 }));
await writeFile("voice.alaw", ffmpeg.wavToAlaw(wav));
await writeFile("voice.mulaw", ffmpeg.wavToMulaw(wav));
await writeFile("g722.wav", ffmpeg.g722ToWav(await readFile("g722.raw")));
await writeFile("out.g722", ffmpeg.wavToG722(await readFile("base16k.wav")));
const g726 = ffmpeg.wavToG726(wav, { bits: 4 });
await writeFile("out.g726", g726);
await writeFile("g726.wav", ffmpeg.g726ToWav(g726, { bits: 4, sampleRate: 8000 }));
const gsm = ffmpeg.wavToGsm(wav);
await writeFile("out.gsm", gsm);
await writeFile("gsm.wav", ffmpeg.gsmToWav(gsm));
const dfpwm = ffmpeg.wavToDfpwm(await readFile("base8k.wav"));
await writeFile("out.dfpwm", dfpwm);
await writeFile("dfpwm.wav", ffmpeg.dfpwmToWav(dfpwm, { sampleRate: 8000 }));
```
## Lossless speech and DSD decoders

- **`mlpToWav(input)`** decodes a raw MLP (Meridian Lossless Packing) stream to WAV: 16-bit streams produce 16-bit WAV, 20/24-bit streams produce 24-bit WAV. The samples are identical to FFmpeg's `mlp` decoder output. **`truehdToWav(input)`** decodes a raw Dolby TrueHD stream to 24-bit WAV (stereo and 5.1 verified). Both are lossless at the coded depth.
- **`g7231ToWav(input)`** decodes a raw G.723.1 bitstream (24-byte 6.3 kbit/s frames, 20-byte 5.3 kbit/s frames and 4-byte SID frames, self-framed by the low bits of each first byte) to mono signed 16-bit WAV at 8000 Hz; every frame yields 240 samples and decoder state carries across frames. The output is identical to FFmpeg's `g723_1` decoder. There is no encoder for G.723.1 in this package.
- **`dsfToWav(input)`** decodes a DSD Stream File (DSF) and **`dffToWav(input)`** a DSDIFF (DFF), including DST-compressed files (`DST ` compression with `DSTF` frames), to an IEEE float32 WAV. DSD is bit-based: the decoder emits one float sample per DSD byte, so the WAV rate is one eighth of the DSD clock (2.8 MHz DSD becomes a 352800 Hz WAV). The bit order and plane layout come from the file header (`dsd_msbf_planar`/`dsd_lsbf_planar` for DSF, big-endian interleaved for DFF); DSF final-block channel padding is handled. DST-compressed DFF decodes each 1/75-second DST frame through the DST filter bank and the same DSD synthesis filter, yielding the identical float32 WAV layout and rate. There is no DSD encoder.

```js
await writeFile("mlp.wav", ffmpeg.mlpToWav(await readFile("disc.mlp")));
await writeFile("thd.wav", ffmpeg.truehdToWav(await readFile("disc.thd")));
await writeFile("speech.wav", ffmpeg.g7231ToWav(await readFile("voice.g723")));
await writeFile("dsd.wav", ffmpeg.dsfToWav(await readFile("album.dsf")));
await writeFile("dff.wav", ffmpeg.dffToWav(await readFile("album-dst.dff")));
```
## Still image tracks and subtitle muxing

- **`imagesToMp4(frames, { codec, width, height, frameDurationMs })`** muxes PNG or MJPEG frames into a still-video MP4 track (one image per entry, `frameDurationMs` per frame). **`imagesToMkv(...)`** writes the same into a Matroska still-video track. FFmpeg reads both containers (png/mpng codec ids); the Matroska MJPEG and PNG tracks can be read back with `probe` and `decodeMkvFrames`.
- **`subtitlesToMp4(input, { from, language })`** parses an SRT or WebVTT file and muxes it as a `tx3g` text track (timescale 1000, ms cues; the muxer validates ordering/overlap/empty text). **`subtitlesToMkv(...)`** writes a Matroska subtitle track. FFmpeg extracts the cues back to SRT identically (title text and timings preserved).

```js
const png = await readFile("still.png");
await writeFile("still.mp4", ffmpeg.imagesToMp4([png, png], { codec: "png", width: 64, height: 48, frameDurationMs: 500 }));
await writeFile("still.mkv", ffmpeg.imagesToMkv([png, png], { codec: "png", width: 64, height: 48, frameDurationMs: 500 }));
const srt = await readFile("subs.srt");
await writeFile("subs.mp4", ffmpeg.subtitlesToMp4(srt, { from: "srt", language: "eng" }));
await writeFile("subs.mkv", ffmpeg.subtitlesToMkv(srt, { from: "srt", language: "eng" }));
```

CLI: `moonrun "$cli" -- subtitles-to-mp4 srt subs.srt subs.mp4`, `moonrun "$cli" -- subtitles-to-mkv srt subs.srt subs.mkv`, `moonrun "$cli" -- images-to-mp4 png 64 48 500 FRAMES_PACKED still.mp4` (frames packed as `[u32 LE length][image]` sequences), `moonrun "$cli" -- images-to-mkv png 64 48 500 FRAMES_PACKED still.mkv`.
## xWMA decoding

- **`xwmaToWav(input)`** decodes WMA v1/v2 audio from a Microsoft xWMA (RIFF/XWMA) container to a 16-bit WAV. The container's block_align, bit_rate and codec extradata select the decoder parameters; WMA Pro/Lossless/Voice raise `DECODE_ERROR`. Only coded packet frames are kept (the final flush frame is trimmed, matching FFmpeg's duration). Verified against FFmpeg on an xWMA produced by `wavToWma`: 45056 samples with all differences <= 1 LSB (f32/f64 rounding), aligned SNR 68.85 dB — no sample differs by more than one.

```js
await writeFile("decoded.wav", ffmpeg.xwmaToWav(await readFile("track.xwma")));
```

CLI: `moonrun "$cli" -- xwma-to-wav track.xwma decoded.wav`.

- **`wmaToWav(input)`** decodes WMA v1/v2 audio from an ASF file to a 16-bit WAV. The minimal ASF demuxer reads File Properties (packet size), WAVEFORMATEX audio Stream Properties (format tags `0x160`/`0x161`) and Data Object packets including error-correction headers, payload fragments, replicated data and multi-payload packets. Decoding uses the pinned WMA v1/v2 decoder with the FFmpeg 9.0.3 reference two-frame delay and EOF flush convention; the reference mono/stereo fixtures match within 1 s16 LSB, and FFmpeg-written `wmav1`/`wmav2` ASF files match FFmpeg within 1 LSB after accounting for version-specific leading delay frames. Unsupported ASF streams/codecs or malformed files raise `DECODE_ERROR`.
- **`wmavoiceToWav(input)`** decodes the WMA Voice stream (ASF audio format tag `0x000A`, mono) of an ASF file to 16-bit WAV at the stream sample rate. The ASF demuxer supplies the 46-byte codec extradata, block alignment and packets; each packet is fed to the restricted WMA Voice decoder until consumed, each completed 480-sample superframe is converted with FFmpeg's lrintf rounding, and one empty packet drains the cached superframe at EOF. The FATE 7K ASF fixture (13 kB, 8 kHz mono, 46-byte extradata, 150-byte frames) decodes to 132007 samples and matches the FFmpeg 9.0.3 default SIMD reference bit-exactly (0 differences; the pure-C reference differs by 1 LSB on 87 samples, the upstream C/SIMD divergence). Wrong-codec (e.g. WMA v1/v2) and malformed inputs raise `DECODE_ERROR`.
- **`wmaproToWav(input)`** decodes a WMA Pro stream stored in ASF or RIFF/WAVE (format tag `0x0162`) to 16-bit WAV at the stream sample rate and decoded channel count (the WAVEFORMATEX channel mask resolves 2 or 6 channels). The ASF demuxer or minimal RIFF/WAVE fmt/data parser supplies the 18-byte WAVEFORMATEX extension, channel count, block alignment and packets; each packet is stepped through the restricted WMA Pro decoder until consumed, decoded planar float frames are interleaved and rounded to s16, and a short final stub packet is dropped like FFmpeg (WMA Pro has no end-of-stream flush frame). FATE Beethovens (48 kHz stereo, 24 valid bits, 100000 bytes) decodes 44×2048 samples per channel; FATE latin (48 kHz 5.1, 30000 bytes) decodes 102×2048 samples per channel; the FATE latin WAV-container fixture (24640 bytes, 6ch 48 kHz, three 8192-byte packets) decodes the same PCM byte-for-byte; sampled reference values match with 0 LSB difference and per-frame |x| sums differ by at most 2 (tolerance 2048). Wrong-codec (e.g. WMA v1/v2 or WMA Voice) and malformed inputs raise `DECODE_ERROR`.
- **`wmalosslessToWav(input)`** decodes a WMA Lossless stream stored in ASF or RIFF/WAVE (format tag `0x0163`) to WAV preserving the coded sample rate, channel count and bit depth: 16-bit streams become 16-bit WAV, and 24-bit streams become 24-bit WAV from the decoder's left-aligned 32-bit samples (`sample >> 8`). The ASF demuxer or minimal RIFF/WAVE fmt/data parser supplies the 18-byte WAVEFORMATEX extension, block alignment and packets; packets are stepped through the restricted WMA Lossless decoder until consumed, and the decoder's flush drains buffered final frames. Four FATE ASF fixtures (16-bit 44.1 kHz stereo partial stream, and three 24-bit streams at 44.1/48 kHz stereo) match the FFmpeg 9.0.3 PCM md5 and 1024-byte prefixes byte-for-byte; the partial stream includes the decoder's extra 2048 flushed samples per channel exactly as in the reference. The FATE WAV-container fixture `master_audio_2.0_24bit-wav` decodes 92160 samples per channel with PCM md5 `9ade91f506bc025854f6ffea0d635bc6`, identical to its ASF twin. Wrong-codec (e.g. WMA Pro) and malformed inputs raise `DECODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.wmaToWav(await readFile("track.asf")));
await writeFile("voice.wav", ffmpeg.wmavoiceToWav(await readFile("voice.asf")));
await writeFile("pro.wav", ffmpeg.wmaproToWav(await readFile("pro.asf")));
await writeFile("lossless.wav", ffmpeg.wmalosslessToWav(await readFile("lossless.asf")));
```

CLI: `moonrun "$cli" -- wma-to-wav track.asf decoded.wav`, `moonrun "$cli" -- wmavoice-to-wav voice.asf voice.wav`, `moonrun "$cli" -- wmapro-to-wav pro.asf pro.wav` and `moonrun "$cli" -- wmalossless-to-wav lossless.asf lossless.wav`.
## WMA encoding

- **`wavToWma(input, { version = 2, bitRate = 128000 } = {})`** encodes a mono/stereo integer PCM WAV as WMA v1 or v2 in a complete `RIFF/XWMA` container (WAVEFORMATEX + cumulative dpds table + coded packets). `version` is 1 or 2, `bitRate` >= 24000, sample rate <= 48 kHz. The encoder is the FFmpeg-9-compatible pinned port; the generated packets are byte-identical to FFmpeg 9.0.3's `wmav2` output on the pinned vectors. FFmpeg 2016 can demux/decode the container (duration/bitrate metadata correct); its older decoder shows ~12.7 dB aligned SNR on the test tone, a decoder-version limitation to be documented as such.

```js
await writeFile("track.xwma", ffmpeg.wavToWma(await readFile("recording.wav"), { version: 2, bitRate: 128000 }));
```

CLI: `moonrun "$cli" -- wav-to-wma 2 128000 recording.wav track.xwma`.
## ATRAC1 audio

- **`aeaToWav(input)`** decodes an MD STUDIO AEA file to an IEEE float32 WAV at 44100 Hz. Each 212-byte sound unit per channel decodes to 512 float samples; the AEA title header is ignored and damaged sound units raise `DECODE_ERROR`. Verified byte-exact against FFmpeg's ATRAC1 decoder on the `test_tones_small.aea` fixture (236544 float samples, 0 differences).

```js
await writeFile("aea.wav", ffmpeg.aeaToWav(await readFile("tone.aea")));
```

CLI: `moonrun "$cli" -- aea-to-wav tone.aea aea.wav`.
## CAF / ALAC audio

- **`cafAlacToWav(input)`** decodes an Apple Lossless (ALAC) track stored in a Core Audio Format (`caff`) container to a WAV at the coded sample rate, channels and depth. The `kuki` magic cookie is accepted in both the old `frmaalac` + 36-byte atom form and the 24-byte new form; `pakt` entries are parsed as MP4 descriptor-style variable-length packet sizes (a constant `bytesPerPacket` is also supported). Packets are decoded with the restricted ALAC decoder, 16-bit streams produce 16-bit WAV, and 20/24/32-bit streams produce 32-bit WAV with FFmpeg's left-justified samples. Priming/remainder frames follow each packet's own sample count; malformed/truncated/non-CAF/non-ALAC inputs raise `DECODE_ERROR`. Verified byte-exact against FFmpeg on mono/stereo 16-bit and 24-bit CAF samples (including a file with non-zero remainder).
- **`cafIma4ToWav(input)`** decodes an Apple IMA4 (`ima4`) track from a Core Audio Format (`caff`) container to a 16-bit WAV. Each packet is 34 bytes per channel and decodes to 64 samples per channel with the Apple IMA QuickTime decoder; `pakt` valid frames trim the final packet. FFmpeg N-78313-written CAF IMA4 decodes to PCM byte-identically to FFmpeg's `-f s16le` output, and `probe` reports `caf`/`adpcm_ima_qt`. Wrong-codec CAF inputs raise `DECODE_ERROR`.
- **`cafPcmToWav(input)`** decodes a linear PCM (`lpcm`) track from a Core Audio Format (`caff`) container to WAV. Format flags select IEEE float vs integer and little- vs big-endian byte order; integer PCM supports 8/16/24/32-bit samples (converted to little-endian WAV) and float supports 32/64-bit samples (IEEE-float WAV). FFmpeg N-78313-written CAF LPCM files decode byte-identically to FFmpeg's raw output, and `probe` reports the matching `pcm_sXXbe/le` or `pcm_fXXbe/le` codec. Wrong-codec or truncated CAF inputs raise `DECODE_ERROR`.
- **`wavToCafPcm(input)`** encodes an 8/16/24/32-bit integer PCM WAV or a 32/64-bit IEEE-float WAV as a CAF LPCM (`lpcm`) track stored little-endian (format flags bit 1, plus bit 0 for float; one frame per packet). FFmpeg identifies and decodes the result to the exact source samples; `cafPcmToWav` round-trips it and `probe` reports the matching `pcm_sXXle`/`pcm_fXXle` codec. Non-WAV or unsupported-depth input raises `ENCODE_ERROR`.
- **`wavToCafIma4(input)`** encodes a mono or stereo 8/16/24/32-bit integer PCM WAV as a CAF v1 file with one Apple IMA4 (`ima4`) track: 64-sample blocks become 34-byte packets per channel, `desc` holds bytesPerPacket 34*channels, framesPerPacket 64 and 4 bits per channel, and a `chan` chunk records the mono/stereo layout. The `desc`, `chan` and `data` chunks are byte-identical to FFmpeg's `adpcm_ima_qt` CAF muxer on mono and stereo samples; FFmpeg decodes the file identically to `cafIma4ToWav`. Non-WAV, more than two channels and unsupported depths raise `ENCODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.cafAlacToWav(await readFile("track.caf")));
await writeFile("ima4.wav", ffmpeg.cafIma4ToWav(await readFile("track-ima4.caf")));
await writeFile("pcm.wav", ffmpeg.cafPcmToWav(await readFile("track-pcm.caf")));
await writeFile("track-pcm-out.caf", ffmpeg.wavToCafPcm(await readFile("recording.wav")));
await writeFile("track-ima4-out.caf", ffmpeg.wavToCafIma4(await readFile("recording.wav")));
```

- **`wavToCafAlac(input)`** encodes a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete CAF v1 file (`desc`, `kuki` with the 36-byte ALAC atom behind the `frmaalac` preamble, `data`, and `pakt` with variable-length packet sizes). The codec is lossless: 16-bit input round-trips to byte-identical PCM, and 24/32-bit input decodes losslessly with FFmpeg (left-aligned 32-bit PCM). Unsupported depths, more than two channels or non-WAV input raise `ENCODE_ERROR`.

```js
await writeFile("track.caf", ffmpeg.wavToCafAlac(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- caf-alac-to-wav track.caf decoded.wav`, `moonrun "$cli" -- caf-ima4-to-wav track-ima4.caf ima4.wav`, `moonrun "$cli" -- caf-pcm-to-wav track-pcm.caf pcm.wav`, `moonrun "$cli" -- wav-to-caf-pcm recording.wav track-pcm.caf`, `moonrun "$cli" -- wav-to-caf-ima4 recording.wav track-ima4-out.caf` and `moonrun "$cli" -- wav-to-caf-alac recording.wav track.caf`.

- **`wavToM4aAlac(input)`** encodes a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete MP4/M4A file: ftyp/mdat/moov with a single `alac` audio track whose sample entry carries the 36-byte magic cookie, sample tables (`stsd`, `stts`, `stsc`, `stsz`, `stco`) and constant-source durations (last frame shorter). Decodable by FFmpeg and by `mp4AlacToWav`; the M4A packets and cookie are identical to `wavToCafAlac` so `mp4AlacToCaf` reproduces the same CAF. Wrong input raises `ENCODE_ERROR`.

```js
await writeFile("recording.m4a", ffmpeg.wavToM4aAlac(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- wav-to-m4a-alac recording.wav recording.m4a`.

- **`cafAlacToM4a(input)`** extracts the ALAC track of a CAF file as a complete MP4/M4A file without re-encoding: the CAF magic cookie and packet-table payloads are copied into the `alac` sample entry and `mdat`, with exact valid frames summed from the ALAC packet headers. Wrong-codec CAF (for example IMA4) and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.m4a", ffmpeg.cafAlacToM4a(await readFile("track.caf")));
```

CLI: `moonrun "$cli" -- caf-alac-to-m4a track.caf track.m4a`.

- **`cafAlacToMkv(input)`** extracts the ALAC track of a CAF file as an audio-only Matroska document (`A_ALAC`) without re-encoding: the 24-byte ALACSpecificConfig from the CAF cookie becomes CodecPrivate and every CAF packet is copied verbatim with its sample count read from the ALAC element header. Wrong-codec CAF (for example IMA4 or LPCM) and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.mka", ffmpeg.cafAlacToMkv(await readFile("track.caf")));
```

CLI: `moonrun "$cli" -- caf-alac-to-mkv track.caf track.mka`.

- **`cafIma4ToMov(input)`** extracts the Apple IMA4 (`ima4`) track of a CAF file as a complete QuickTime MOV file without re-encoding: each 34-bytes-per-channel packet is copied verbatim into the `ima4` sample track's `mdat`, the `qt  ` `ftyp` marks a QuickTime movie, and the `pakt` valid frame count (or packet count × 64) sets the track duration. Wrong-codec CAF (for example ALAC), invalid parameters and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.cafIma4ToMov(await readFile("track-ima4.caf")));
```

CLI: `moonrun "$cli" -- caf-ima4-to-mov track-ima4.caf clip.mov`.

- **`cafIma4ToAiff(input)`** extracts the Apple IMA4 (`ima4`) track of a CAF file as an AIFF-C `ima4` file without re-encoding: each 34-bytes-per-channel CAF packet is copied into `SSND` and the COMM frame count is the packet count, matching the AIFF-C IMA4 convention. Wrong-codec CAF (for example ALAC/LPCM), malformed packet tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track-ima4.aiff", ffmpeg.cafIma4ToAiff(await readFile("track-ima4.caf")));
```

CLI: `moonrun "$cli" -- caf-ima4-to-aiff track-ima4.caf track-ima4.aiff`.

- **`cafPcmToMov(input)`** extracts the linear PCM (`lpcm`) track of a CAF file as a complete QuickTime MOV file without re-encoding: integer 8/16/24/32-bit and IEEE-float 32/64-bit CAF LPCM payloads keep their samples while the byte order is normalized to the MOV PCM sample entry (`raw `, `sowt`/`twos`, `in24`/`in32`, `fl32`/`fl64`). Wrong-codec CAF (for example ALAC/IMA4), more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.cafPcmToMov(await readFile("track-pcm.caf")));
```

CLI: `moonrun "$cli" -- caf-pcm-to-mov track-pcm.caf clip.mov`.

- **`cafPcmToAiff(input)`** extracts the linear PCM (`lpcm`) track of a CAF file as an AIFF file (8/16/24/32-bit signed big-endian PCM) or AIFF-C `fl32`/`fl64` for IEEE-float tracks: signed CAF integer and float sample values are preserved while the byte order is normalized to big-endian. Wrong-codec CAF (for example ALAC or IMA4) and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("extracted.aiff", ffmpeg.cafPcmToAiff(await readFile("track-pcm.caf")));
```

CLI: `moonrun "$cli" -- caf-pcm-to-aiff track-pcm.caf extracted.aiff`.

- **`cafPcmToMkv(input)`** encodes the linear PCM (`lpcm`) track of a CAF file as an audio-only Matroska PCM document (`A_PCM/INT/LIT` for integer tracks, `A_PCM/FLOAT/IEEE` for float tracks), preserving sample values. Wrong-codec CAF (for example ALAC or IMA4) and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.mka", ffmpeg.cafPcmToMkv(await readFile("track-pcm.caf")));
```

CLI: `moonrun "$cli" -- caf-pcm-to-mkv track-pcm.caf track.mka`.

- **`aiffIma4ToMov(input)`** extracts the Apple IMA4 (`ima4`) track of an AIFF-C file as a complete QuickTime MOV file without re-encoding: each 34-bytes-per-channel AIFF-C IMA4 block becomes one `ima4` sample and the AIFF-C block count sets the track duration. Wrong-codec AIFF (for example PCM or ADP4), more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.aiffIma4ToMov(await readFile("track-ima4.aif")));
```

CLI: `moonrun "$cli" -- aiff-ima4-to-mov track-ima4.aif clip.mov`.

- **`aiffIma4ToCaf(input)`** extracts the Apple IMA4 (`ima4`) track of an AIFF-C file as a Core Audio Format file without re-encoding: each 34-bytes-per-channel AIFF-C IMA4 block is copied verbatim into the CAF `data` chunk with `desc`/`chan` describing mono/stereo 64-sample packets. Wrong-codec AIFF (for example PCM or ADP4), more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track-ima4.caf", ffmpeg.aiffIma4ToCaf(await readFile("track-ima4.aif")));
```

CLI: `moonrun "$cli" -- aiff-ima4-to-caf track-ima4.aif track-ima4.caf`.

- **`aiffPcmToCaf(input)`** extracts the PCM track of an AIFF or AIFF-C file as a Core Audio Format LPCM file: AIFF/AIFC integer PCM (8/16/24/32-bit, including AIFC `sowt`) becomes signed little-endian CAF LPCM and AIFC `fl32`/`fl64` stay IEEE float, preserving sample values while normalizing the byte order. Compressed AIFC codecs (IMA4, ADP4 and others), G.711 and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.caf", ffmpeg.aiffPcmToCaf(await readFile("track.aif")));
```

CLI: `moonrun "$cli" -- aiff-pcm-to-caf track.aif track.caf`.

- **`aiffPcmToMov(input)`** extracts the PCM track of an AIFF or AIFF-C file as a complete QuickTime MOV file: AIFF/AIFC integer PCM (8/16/24/32-bit, including AIFC `sowt`) becomes the matching MOV PCM sample entry (`raw `, `sowt`, `in24`/`in32`) and AIFC `fl32`/`fl64` stay IEEE float, preserving sample values while normalizing the byte order. Compressed AIFC codecs (IMA4, ADP4 and others), G.711, more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.aiffPcmToMov(await readFile("track.aif")));
```

CLI: `moonrun "$cli" -- aiff-pcm-to-mov track.aif clip.mov`.

- **`aiffPcmToMkv(input)`** encodes the PCM track of an AIFF or AIFF-C file as an audio-only Matroska PCM document (`A_PCM/INT/LIT` for integer tracks, `A_PCM/FLOAT/IEEE` for float tracks), preserving sample values. Compressed AIFC codecs (IMA4, ADP4 and others), G.711 and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.mka", ffmpeg.aiffPcmToMkv(await readFile("track.aif")));
```

CLI: `moonrun "$cli" -- aiff-pcm-to-mkv track.aif track.mka`.

- **`wavToMovIma4(input)`** encodes a mono or stereo 8/16/24/32-bit integer PCM WAV as Apple IMA4 (`ima4`) in a complete QuickTime MOV file: 64-sample blocks become 34-byte packets per channel in an `ima4` audio track with a `qt  ` `ftyp` and the source PCM frame count as the track duration, matching the packets produced by `wavToCafIma4`. Non-WAV, non-integer PCM, more than two channels and unsupported depths raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.wavToMovIma4(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- wav-to-mov-ima4 recording.wav recording.mov`.

- **`wavToMovPcm(input)`** encodes a mono or stereo 8/16/24/32-bit integer PCM WAV or a 32/64-bit IEEE-float WAV as a PCM track in a complete QuickTime MOV file: 8-bit integer becomes `raw ` (8-bit unsigned), 16-bit integer becomes `sowt` (little-endian), 24/32-bit integer becomes big-endian `in24`/`in32`, and float WAV becomes big-endian `fl32`/`fl64`. The MOV carries the native sample depth and its PCM sample entry uses the same version/wave/frma/enda/chan layout as FFmpeg's MOV muxer. Decodable by FFmpeg and `movPcmToWav`; non-WAV, non-integer/float PCM, more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.wavToMovPcm(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- wav-to-mov-pcm recording.wav recording.mov`.

- **`wavToMovFlac(input)`** encodes a mono or stereo integer PCM WAV as FLAC and wraps it in a complete QuickTime MOV file with one FLAC audio track: FFmpeg's MOV FLAC layout (`ms` sound sample entry tagged with WAV format 0xF1AC, a `glbl` STREAMINFO box and one FLAC frame per sample). Non-WAV input and unsupported WAV depths raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.wavToMovFlac(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- wav-to-mov-flac recording.wav recording.mov`.

- **`wavToMovAlac(input)`** encodes a mono or stereo 16/24/32-bit integer PCM WAV as ALAC in a complete QuickTime MOV file (`qt  ` ftyp with an `alac` sample entry carrying the 36-byte magic cookie). Non-WAV, 8-bit and other unsupported depths, more than two channels and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.wavToMovAlac(await readFile("recording.wav")));
```

CLI: `moonrun "$cli" -- wav-to-mov-alac recording.wav recording.mov`.

- **`mp4AlacToWav(input)`** decodes the ALAC audio track of an MP4/M4A or MOV file to a WAV at the coded rate, channels and depth (16-bit streams become 16-bit WAV, wider streams keep FFmpeg's left-justified 32-bit output). The minimal ISO BMFF demuxer resolves `moov/trak/mdia/minf/stbl` (`stsd`, `stsc`, `stsz`, `stco`/`co64`), reads the nested `alac` magic-cookie atom (directly in the sample entry or inside MOV's `wave` box) and rejects containers without an ALAC track or with malformed sample tables.
- **`mp4AlacToCaf(input)`** extracts the ALAC audio track of an MP4/M4A or MOV file as a Core Audio Format file without re-encoding. The `alac` magic cookie (directly in the sample entry or wrapped in MOV's `wave` box) and the sample table payloads are written into CAF desc/kuki/data/pakt, with pakt valid frames parsed from each packet's ALAC header. Wrong-codec tracks and invalid input raise `ENCODE_ERROR`.
- **`mp4AlacToM4a(input)`** extracts the ALAC audio track of an MP4/M4A or MOV file as a standalone MP4/M4A file without re-encoding: the `alac` magic cookie and sample table payloads are copied into a fresh M4A, with exact valid frames summed from the ALAC packet headers. It can strip any video or extra tracks from a MOV/MP4 and leaves an extract from this package's own `wavToM4aAlac` output byte-identical. Wrong-codec tracks, missing cookies and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.m4a", ffmpeg.mp4AlacToM4a(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mp4-alac-to-m4a clip.mov track.m4a`.

- **`mp4AlacToMkv(input)`** extracts the ALAC audio track of an MP4/M4A or MOV file as an audio-only Matroska document (`A_ALAC`) without re-encoding: the 24-byte ALACSpecificConfig from the `alac` magic cookie becomes CodecPrivate and every sample-table payload is copied verbatim with its sample count read from the ALAC element header. Wrong-codec tracks (for example IMA4 or PCM MOV), missing cookies and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.mka", ffmpeg.mp4AlacToMkv(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mp4-alac-to-mkv clip.mov track.mka`.

- **`movIma4ToWav(input)`** decodes the Apple IMA4 (`ima4`) audio track of a QuickTime/MOV (or MP4) file to a 16-bit WAV. Each sample-table entry is one 34-byte-per-channel block of 64 samples, decoded statefully in chunk order. Wrong-codec tracks, truncated boxes and malformed sample tables raise `DECODE_ERROR`. Both decoders match FFmpeg byte-for-byte on FFmpeg-written files and the reference fixtures.

```js
await writeFile("decoded.wav", ffmpeg.mp4AlacToWav(await readFile("track.m4a")));
await writeFile("extracted.caf", ffmpeg.mp4AlacToCaf(await readFile("track.m4a")));
await writeFile("ima4.wav", ffmpeg.movIma4ToWav(await readFile("clip.mov")));
await writeFile("ima4.caf", ffmpeg.movIma4ToCaf(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mp4-alac-to-wav track.m4a track.wav`, `moonrun "$cli" -- mp4-alac-to-caf track.m4a track.caf` , `moonrun "$cli" -- mov-ima4-to-wav clip.mov ima4.wav` and `moonrun "$cli" -- mov-ima4-to-caf clip.mov ima4.caf`.

- **`movIma4ToCaf(input)`** extracts the Apple IMA4 (`ima4`) audio track of a QuickTime/MOV (or MP4) file as a Core Audio Format file without re-encoding: each sample-table entry (34 bytes per channel) is written verbatim into the CAF `data` chunk with `desc`/`chan` describing mono/stereo 64-sample packets. Wrong-codec tracks and invalid input raise `ENCODE_ERROR`.
- **`movIma4ToAiff(input)`** extracts the Apple IMA4 (`ima4`) audio track of a QuickTime/MOV (or MP4) file as an AIFF-C `ima4` file without re-encoding: each 34-bytes-per-channel sample-table entry is copied into `SSND` and the COMM frame count is the packet count. Wrong-codec tracks, malformed sample tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("ima4.aiff", ffmpeg.movIma4ToAiff(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-ima4-to-aiff clip.mov ima4.aiff`.

- **`movPcmToWav(input)`** decodes the PCM audio track of an MP4/M4A/MOV file to WAV: QuickTime PCM sample entries `sowt`/`twos` (8/16-bit signed), `raw ` (8-bit unsigned), `in24`/`in32` (24/32-bit signed big-endian), `fl32`/`fl64` (32/64-bit big-endian IEEE float) and G.711 `alaw`/`ulaw`. The WAV keeps the native integer depth (big-endian 24/32-bit input becomes little-endian WAV) or float layout (32/64-bit IEEE float WAV); G.711 decodes to 16-bit WAV. Wrong-codec tracks (ALAC, IMA4 and others), malformed tables and invalid input raise `DECODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.movPcmToWav(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-pcm-to-wav clip.mov decoded.wav`.

- **`movPcmToCaf(input)`** extracts the PCM audio track of an MP4/M4A/MOV file as a Core Audio Format LPCM file without re-encoding: `raw ` becomes signed 8-bit LPCM, `sowt`/`twos` 16-bit little/big-endian LPCM, `in24`/`in32` big-endian integer LPCM and `fl32`/`fl64` big-endian IEEE-float LPCM. Wrong-codec tracks, malformed sample tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("extracted.caf", ffmpeg.movPcmToCaf(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-pcm-to-caf clip.mov extracted.caf`.

- **`movPcmToAiff(input)`** extracts the PCM audio track of an MP4/M4A/MOV file as an AIFF file (8/16/24/32-bit signed big-endian PCM) or AIFF-C `fl32`/`fl64` for IEEE-float tracks: `raw ` unsigned 8-bit becomes signed 8-bit, `sowt` is byte-swapped, and `twos`/`in24`/`in32`/`fl32`/`fl64` keep their samples; G.711 `alaw`/`ulaw` tracks decode to 16-bit signed PCM. Wrong-codec tracks, malformed sample tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("extracted.aiff", ffmpeg.movPcmToAiff(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-pcm-to-aiff clip.mov extracted.aiff`.

- **`movPcmToMkv(input)`** writes the PCM audio track of an MP4/M4A/MOV file to audio-only Matroska. It preserves 8/16/24/32-bit integer and 32/64-bit floating-point samples. G.711 A-law and mu-law decode to signed 16-bit PCM. Unsupported codecs and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("extracted.mka", ffmpeg.movPcmToMkv(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-pcm-to-mkv clip.mov extracted.mka`.

- **`movMp3ToWav(input)`** decodes the MP3 audio track (`.mp3` or `mp3 ` sample entry) of an MP4/M4A or MOV file to signed 16-bit WAV: sample table payloads are concatenated into one MPEG audio stream and decoded with the raw MPEG audio decoder (applying Xing/LAME gapless metadata when present). Wrong-codec tracks, malformed tables and invalid input raise `DECODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.movMp3ToWav(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-mp3-to-wav clip.mov decoded.wav`.

- **`movMp3ToRaw(input)`** extracts the MP3 audio track (`.mp3` or `mp3 ` sample entry) of an MP4/M4A or MOV file as a raw MPEG audio elementary stream without re-encoding by concatenating the sample-table payloads. Wrong-codec tracks, malformed tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.mp3", ffmpeg.movMp3ToRaw(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-mp3-to-raw clip.mov track.mp3`.

- **`movFlacToWav(input)`** decodes the FLAC audio track of an MP4/M4A or MOV file to WAV: the `glbl` atom (or MP4 `dfLa` STREAMINFO metadata block) is wrapped into a native `fLaC` header followed by the sample-table frames and decoded through the native FLAC decoder. Wrong-codec tracks, missing/invalid STREAMINFO and malformed input raise `DECODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.movFlacToWav(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-flac-to-wav clip.mov decoded.wav`.

- **`movFlacToFlac(input)`** extracts the FLAC audio track of an MP4/M4A or MOV file as a native `fLaC` file without re-encoding: the STREAMINFO header (`glbl`/`dfLa`) is wrapped into a native FLAC header followed by every sample-table frame verbatim. Wrong-codec tracks, missing/invalid STREAMINFO and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.flac", ffmpeg.movFlacToFlac(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-flac-to-flac clip.mov track.flac`.

- **`movFlacToMkv(input)`** extracts the FLAC audio track of an MP4/M4A or MOV file as an audio-only Matroska document (`A_FLAC`) without re-encoding: the native FLAC stream rebuilt from the STREAMINFO (`glbl`/`dfLa`) and sample-table frames is wrapped into Matroska with `fLaC` + STREAMINFO as CodecPrivate and one FLAC frame per block. Wrong-codec tracks and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.mka", ffmpeg.movFlacToMkv(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-flac-to-mkv clip.mov track.mka`.

- **`movFlacToOggFlac(input)`** extracts the FLAC audio track of an MP4/M4A or MOV file as an Ogg FLAC stream without re-encoding: the native FLAC stream rebuilt from the STREAMINFO (`glbl`/`dfLa`) and sample-table frames is wrapped into Ogg FLAC pages. Wrong-codec tracks and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("track.oga", ffmpeg.movFlacToOggFlac(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-flac-to-ogg-flac clip.mov track.oga`.

- **`movGsmToWav(input)`** decodes the GSM 06.10 (`agsm`) audio track of an MP4/M4A or MOV file to mono signed 16-bit WAV: sample table payloads are concatenated into one native 33-byte-frame GSM stream and decoded with the GSM 06.10 decoder. Non-mono tracks, wrong-codec tracks, malformed tables and invalid input raise `DECODE_ERROR`.

```js
await writeFile("decoded.wav", ffmpeg.movGsmToWav(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-gsm-to-wav clip.mov decoded.wav`.

- **`movGsmToRaw(input)`** extracts the GSM 06.10 (`agsm`) audio track of an MP4/M4A or MOV file as a raw native 33-byte-frame GSM stream without re-encoding by concatenating the sample-table payloads. Wrong-codec tracks, malformed tables and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.gsm", ffmpeg.movGsmToRaw(await readFile("clip.mov")));
```

CLI: `moonrun "$cli" -- mov-gsm-to-raw clip.mov track.gsm`.

- **`mkvAlacToWav(input)`** decodes the ALAC track (`A_ALAC`) of a Matroska/WebM file to a WAV at the coded rate, channels and depth (16-bit streams become 16-bit WAV, wider streams keep FFmpeg's left-justified 32-bit output). The minimal EBML reader handles known or unknown-size Segment/Cluster elements, `SimpleBlock` and `BlockGroup` frames with no, Xiph, fixed-size or EBML lacing, and normalizes either 24-byte `ALACSpecificConfig` or 36-byte `alac`-atom `CodecPrivate`.

```js
await writeFile("decoded.wav", ffmpeg.mkvAlacToWav(await readFile("track.mka")));
```

CLI: `moonrun "$cli" -- mkv-alac-to-wav track.mka track.wav`.

- **`mkvAlacToCaf(input)`** extracts the ALAC track (`A_ALAC`) of a Matroska/WebM file as a Core Audio Format file without re-encoding: `desc`/`kuki` carry the track's 36-byte ALAC cookie, `data` holds every block payload verbatim, and `pakt` lists the packet sizes and the exact valid frame count parsed from each packet's ALAC header. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.caf", ffmpeg.mkvAlacToCaf(await readFile("track.mka")));
```

CLI: `moonrun "$cli" -- mkv-alac-to-caf track.mka track.caf`.

- **`mkvAlacToM4a(input)`** extracts the ALAC track (`A_ALAC`) of a Matroska/WebM file as a standalone MP4/M4A file without re-encoding: the track's 36-byte ALAC cookie and every block payload are written into a fresh M4A with exact valid frames summed from each packet's ALAC header. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.

```js
await writeFile("track.m4a", ffmpeg.mkvAlacToM4a(await readFile("track.mka")));
```

CLI: `moonrun "$cli" -- mkv-alac-to-m4a track.mka track.m4a`.

- **`mkvFlacToWav(input)`** decodes the FLAC track (`A_FLAC`) of a Matroska/WebM file to WAV at the stream's sample rate, channels and depth. The track's CodecPrivate (`fLaC` + metadata, or a bare 34-byte STREAMINFO) is prepended to the block frames and decoded through the native FLAC path; FFmpeg-muxed MKV input decodes byte-identically to FFmpeg's `-f s16le` output.
- **`mkvFlacToFlac(input)`** extracts the FLAC track (`A_FLAC`) of a Matroska/WebM file as a native `fLaC` file without re-encoding: the track CodecPrivate header (`fLaC` + metadata, or a bare 34-byte STREAMINFO) is followed by every track frame verbatim. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvFlacToOggFlac(input)`** extracts the FLAC track (`A_FLAC`) of a Matroska/WebM file as an Ogg FLAC stream without re-encoding: the native FLAC stream rebuilt from the track CodecPrivate header and block frames is wrapped into Ogg FLAC pages. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvFlacToMov(input)`** extracts the FLAC track (`A_FLAC`) of a Matroska/WebM file as a complete QuickTime MOV file with one FLAC audio track (FFmpeg's `ms` WAV-tag sample entry with a `glbl` STREAMINFO box and one FLAC frame per sample) without re-encoding. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvVorbisToWav(input)`** decodes the Vorbis track (`A_VORBIS`) to signed 16-bit WAV. The Xiph-laced CodecPrivate yields the identification and setup headers; all block payloads go through the stateful Vorbis decoder. Matroska has no Ogg granule, so the final packet is not end-trimmed (matching FFmpeg's Matroska Vorbis decode; compared with FFmpeg the PCM matches within 1 LSB on two samples, the same floating-point rounding deviation as the Ogg Vorbis path).
- **`mkvVorbisToOgg(input)`** extracts the Vorbis track (`A_VORBIS`) of a Matroska/WebM file as an Ogg Vorbis stream without re-encoding: the Xiph-laced CodecPrivate identification, comment and setup headers are written verbatim and every block becomes an Ogg packet with its duration parsed from the Vorbis mode table. Matroska carries no Ogg granule, so the final granule is the sum of the raw packet durations (the decoded audio matches `mkvVorbisToWav`); FFmpeg decodes the extracted stream to the same PCM as the source MKV. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvMp3ToWav(input)`** decodes the MP3 track (`A_MPEG/L3`) to signed 16-bit WAV by concatenating the block frames into an MPEG audio stream and using the raw MP3 decoder (Xing/Info frames are skipped); FFmpeg-muxed MKV input matches FFmpeg byte-for-byte. Each entry accepts only its own codec id and raises `DECODE_ERROR` for cross-codec, junk or empty input.
- **`mkvMpegAudioToWav(input)`** decodes an MPEG audio track (`A_MPEG/L1` MP1, `A_MPEG/L2` MP2 or `A_MPEG/L3` MP3) to signed 16-bit WAV by concatenating the block frames into an MPEG audio stream and using the raw MPEG audio decoder. FFmpeg-muxed MP2 MKV input matches FFmpeg byte-for-byte; non-MPEG tracks raise `DECODE_ERROR`.
- **`mkvMpegAudioToRaw(input)`** extracts the MPEG audio track (`A_MPEG/L1` MP1, `A_MPEG/L2` MP2 or `A_MPEG/L3` MP3) of a Matroska/WebM file as a raw MPEG audio elementary stream without re-encoding by concatenating the block payloads in order. Non-MPEG tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvSpeexToWav(input)`** decodes a Speex track (`A_MS/ACM`) to signed 16-bit WAV. The CodecPrivate is a WAVEFORMATEX with format tag `0xA109`, channel count, sample rate, `cbSize` >= 80 and the 80-byte Speex header; each block decodes with the restricted Speex decoder. The output matches our `oggSpeexToWav` output byte-for-byte for the same Speex stream, and an FFmpeg-muxed `-c copy` MKV decodes identically. FFmpeg recognizes and decodes the package's MKV to the same PCM as the FFmpeg-muxed MKV; the documented differences between the restricted Speex decoder and libspeex remain. Other codec ids raise `DECODE_ERROR`.
- **`mkvSpeexToOgg(input)`** extracts the Speex track (`A_MS/ACM`) of a Matroska/WebM file as an Ogg Speex stream without re-encoding: the 80-byte Speex header from CodecPrivate becomes the BOS identification packet, an empty Vorbis comment packet is synthesized (Matroska stores no comment header), and every block becomes an Ogg packet with granules advancing by the header's frame size and frames-per-packet (the final granule uses the container duration when available, bounded by the packet total). Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvTtaToWav(input)`** decodes a TTA track (`A_TTA1`) to WAV. Matroska carries one TTA frame per block and no CodecPrivate, so the TTA1 header is synthesized from the track parameters and the container duration (as FFmpeg's Matroska demuxer does); the duration must match the block frame count. 8/16-bit streams become 8/16-bit WAV and 24-bit streams become left-justified 32-bit WAV. Both an FFmpeg-muxed `-c copy` TTA MKV and the package's `ttaToMkv` output decode byte-identically to the source WAV, and FFmpeg decodes the package's MKV to the same PCM. Other codec ids raise `DECODE_ERROR`.
- **`mkvTtaToTta(input)`** extracts the TTA track (`A_TTA1`) of a Matroska/WebM file as a complete native TTA1 file without re-encoding: the TTA1 header is synthesized from the track parameters and container duration (with CRC), the seek table lists every frame size (with CRC), and each block is written as a stored TTA frame verbatim. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvWavpackToWav(input)`** decodes a WavPack track (`A_WAVPACK4`) to WAV. Matroska stores each block stripped as sample count, flags, CRC and payload; the full 32-byte `wvpk` headers are rebuilt using the 16-bit WavPack version from CodecPrivate (default 0x410 when absent), exactly like FFmpeg's Matroska demuxer, and decoded through the native WavPack path. 16-bit streams become 16-bit WAV and 24/32-bit streams become left-justified 32-bit WAV. Both an FFmpeg-muxed `-c copy` WavPack MKV and the package's `wavpackToMkv` output decode byte-identically to the source WAV, and FFmpeg decodes the package's MKV to the same PCM. Other codec ids raise `DECODE_ERROR`.
- **`mkvWavpackToWavpack(input)`** extracts the WavPack track (`A_WAVPACK4`) of a Matroska/WebM file as a native `.wv` stream without re-encoding: each stripped block is restored with its full 32-byte `wvpk` header (16-bit version from CodecPrivate, total samples, block index, flags and CRC) and written in order. Missing/wrong tracks and invalid input raise `ENCODE_ERROR`.
- **`mkvPcmToWav(input)`** decodes a PCM track (`A_PCM/INT/LIT` or `A_PCM/INT/BIG` 8/16/24/32-bit, or `A_PCM/FLOAT/IEEE` 32/64-bit) to WAV at the track's channel count, sample rate and bit depth. 8-bit little-endian integer samples are unsigned as in FFmpeg; big-endian 16/24/32-bit integer samples are converted to little-endian WAV; little-endian float32/float64 samples produce an IEEE-float WAV. FFmpeg-muxed MKV input decodes byte-identically to FFmpeg's raw output.
- **`mkvPcmToCaf(input)`** extracts the PCM track (`A_PCM/INT/LIT`, `A_PCM/INT/BIG` 8/16/24/32-bit or `A_PCM/FLOAT/IEEE` 32/64-bit) of a Matroska/WebM file as a Core Audio Format LPCM file without re-encoding: integer samples keep their values with matching CAF endianness (unsigned 8-bit little samples become signed 8-bit CAF samples) and IEEE float32/float64 stays little-endian float LPCM. Missing/wrong tracks and malformed input raise `ENCODE_ERROR`.
- **`mkvPcmToMov(input)`** extracts the PCM track (`A_PCM/INT/LIT`, `A_PCM/INT/BIG` 8/16/24/32-bit or `A_PCM/FLOAT/IEEE` 32/64-bit) of a Matroska/WebM file as a complete QuickTime MOV file without re-encoding: integer samples map to the matching MOV PCM sample entry (`raw `, `sowt`/`twos`, `in24`/`in32`) and IEEE float32/float64 stays float (`fl32`/`fl64`), normalizing the byte order. More than two channels, missing/wrong tracks and malformed input raise `ENCODE_ERROR`.
- **`mkvPcmToAiff(input)`** extracts the PCM track (`A_PCM/INT/LIT`, `A_PCM/INT/BIG` 8/16/24/32-bit or `A_PCM/FLOAT/IEEE` 32/64-bit) of a Matroska/WebM file as an AIFF file (8/16/24/32-bit signed big-endian PCM) or AIFF-C `fl32`/`fl64` for IEEE-float tracks, preserving sample values. Missing/wrong tracks and malformed input raise `ENCODE_ERROR`.

```js
await writeFile("flac.wav", ffmpeg.mkvFlacToWav(await readFile("track.mka")));
await writeFile("track.flac", ffmpeg.mkvFlacToFlac(await readFile("track.mka")));
await writeFile("track.oga", ffmpeg.mkvFlacToOggFlac(await readFile("track.mka")));
await writeFile("track.mov", ffmpeg.mkvFlacToMov(await readFile("track.mka")));
await writeFile("vorbis.wav", ffmpeg.mkvVorbisToWav(await readFile("track.mka")));
await writeFile("vorbis.ogg", ffmpeg.mkvVorbisToOgg(await readFile("track.mka")));
await writeFile("mp3.wav", ffmpeg.mkvMp3ToWav(await readFile("track.mka")));
await writeFile("mpeg.wav", ffmpeg.mkvMpegAudioToWav(await readFile("track.mka")));
await writeFile("track.mp3", ffmpeg.mkvMpegAudioToRaw(await readFile("track.mka")));
await writeFile("pcm.wav", ffmpeg.mkvPcmToWav(await readFile("track.mka")));
await writeFile("pcm.caf", ffmpeg.mkvPcmToCaf(await readFile("track.mka")));
await writeFile("pcm.mov", ffmpeg.mkvPcmToMov(await readFile("track.mka")));
await writeFile("pcm.aiff", ffmpeg.mkvPcmToAiff(await readFile("track.mka")));
await writeFile("speex.wav", ffmpeg.mkvSpeexToWav(await readFile("track.mka")));
await writeFile("speex.ogg", ffmpeg.mkvSpeexToOgg(await readFile("track.mka")));
await writeFile("tta.wav", ffmpeg.mkvTtaToWav(await readFile("track.mka")));
await writeFile("track.tta", ffmpeg.mkvTtaToTta(await readFile("track.mka")));
await writeFile("wavpack.wav", ffmpeg.mkvWavpackToWav(await readFile("track.mka")));
await writeFile("track.wv", ffmpeg.mkvWavpackToWavpack(await readFile("track.mka")));
```

CLI: `moonrun "$cli" -- mkv-flac-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-flac-to-flac track.mka track.flac`, `moonrun "$cli" -- mkv-flac-to-ogg-flac track.mka track.oga`, `moonrun "$cli" -- mkv-flac-to-mov track.mka track.mov`, `mkv-vorbis-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-vorbis-to-ogg track.mka track.ogg`, `mkv-mp3-to-wav track.mka track.wav`, `mkv-mpeg-audio-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-mpeg-audio-to-raw track.mka track.mp3`, `mkv-pcm-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-pcm-to-caf track.mka track.caf`, `moonrun "$cli" -- mkv-pcm-to-mov track.mka track.mov`, `moonrun "$cli" -- mkv-pcm-to-aiff track.mka track.aiff`, `mkv-speex-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-speex-to-ogg track.mka track.ogg`, `mkv-tta-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-tta-to-tta track.mka track.tta`, `mkv-wavpack-to-wav track.mka track.wav`, `moonrun "$cli" -- mkv-wavpack-to-wavpack track.mka track.wv`.
## SWF audio muxing

- **`wavToSwf(input, { bitRate = 128000, avm2 = false, codec = "mp3" } = {})`** encodes a mono or stereo integer PCM WAV at 11025, 22050 or 44100 Hz into an audio-only uncompressed Flash SWF (`FWS`) file; `avm2: true` writes Flash 9 (`FWS` version 9 with `FileAttributes`). With `codec: "mp3"` (the default) the `SoundStreamBlock` tags carry MP3 frames and `bitRate` selects the MP3 bitrate. With `codec: "adpcm"` the stream uses 4-bit Shockwave ADPCM (`SoundStreamHead2` format 1) in fixed 4096-sample blocks encoded by the package's `encode_swf_adpcm`; the last block is zero-padded to 4096 samples and `bitRate` is ignored. FFmpeg identifies the output as `swf`/MP3 or `swf`/`adpcm_swf` and decodes it; the package's `swfAudioToWav` decodes the same PCM byte-for-byte. Other sample rates, non-WAV input, invalid bitrates or an unknown `codec` are rejected (`ENCODE_ERROR` / `RangeError`).

```js
await writeFile("clip.swf", ffmpeg.wavToSwf(await readFile("speech.wav")));
await writeFile("clip-adpcm.swf", ffmpeg.wavToSwf(await readFile("speech.wav"), { codec: "adpcm" }));
```

CLI: `moonrun "$cli" -- wav-to-swf 128000 speech.wav clip.swf` (add `avm2` before the paths for Flash 9 output), or `moonrun "$cli" -- wav-to-swf adpcm speech.wav clip-adpcm.swf` (again optional `avm2`).

- **`wavToFlv(input, { codec = "mp3", bitRate = 128000 } = {})`** encodes a mono or stereo integer PCM WAV as an audio-only FLV. With `codec: "mp3"` (the default), sample rates 11025, 22050, 44100 and 48000 Hz are accepted (48 kHz is stored with the 44.1 kHz identifier, as FFmpeg does), `bitRate` selects the MP3 bitrate, and each MP3 frame is written in its own FLV audio tag with a millisecond timestamp. With `codec: "adpcm"`, the stream is 4-bit Flash ADPCM at 5512, 11025, 22050 or 44100 Hz in 4096-sample blocks (`bitRate` is ignored), written with the same tag framing. Unknown codecs and invalid bitrates raise `RangeError`; other sample rates or non-WAV input raise `ENCODE_ERROR`. FFmpeg identifies both outputs (`flv`/`mp3` and `flv`/`adpcm_swf`) and decodes them; ADPCM PCM matches FFmpeg byte-for-byte.

```js
await writeFile("clip.flv", ffmpeg.wavToFlv(await readFile("speech.wav")));
await writeFile("clip-adpcm.flv", ffmpeg.wavToFlv(await readFile("speech.wav"), { codec: "adpcm" }));
```

CLI: `moonrun "$cli" -- wav-to-flv 128000 speech.wav clip.flv` or `moonrun "$cli" -- wav-to-flv adpcm speech.wav clip-adpcm.flv`; decode with `moonrun "$cli" -- flv-audio-to-wav clip.flv speech.wav`.

moonrun "$cli" -- ircam-to-wav take.ircam take.wav`, `sox-to-wav`, `sphere-to-wav`, `avr-to-wav`, `wve-to-wav`, `mmf-to-wav ringtone.mmf ringtone.wav`, `msnsiren-to-wav siren.wav out.wav`, `wav-to-rm in.wav out.rm`, `realmedia-ra144-to-wav clip.rm clip.wav`, `ra144-to-wav 8000 ra144.raw ra144.wav`, `ra288-to-wav 8000 ra288.raw ra288.wav`, `atrac3-to-wav atrac3.wav out.wav`, `oma-atrac3-to-wav clip.oma oma.wav`, `oma-to-wav clip.oma oma.wav`, `realmedia-atrac3-to-wav clip.rm rm.wav`, `sol-to-wav sierra.sol sol.wav`, `apc-to-wav cryo.apc cryo.wav`, `maud-to-wav amiga.maud amiga.wav`, `derf-to-wav clip.derf clip.wav`, `wady-to-wav clip.wady clip.wav`, `flac-to-mkv lossless.flac lossless.mkv`, `wav-to-mkv-flac recording.wav track.mkv`, `vorbis-to-mkv clip.ogg clip.mkv`, `wav-to-mkv-vorbis recording.wav track.mkv`, `mp3-to-mkv clip.mp3 clip.mkv`, `wav-to-mkv-mp3 128000 recording.wav track.mkv`, `mp2-to-mkv clip.mp2 clip.mkv`, `wav-to-mkv-mp2 192000 recording.wav track.mkv`, `speex-to-mkv clip.spx clip.mkv`, `tta-to-mkv clip.tta clip.mkv`, `wav-to-mkv-tta recording.wav track.mkv`, `wavpack-to-mkv clip.wv clip.mkv`, `wav-to-mkv-wavpack recording.wav track.mkv`, `wav-to-mkv-alac recording.wav track.mkv`, `wav-to-mkv-pcm recording.wav track.mkv`, `wav-to-ircam pcm_s16le in.wav out.ircam`, `wav-to-sox le in.wav out.sox`, `wav-to-sphere pcm_s16le in.wav out.sph`, `wav-to-wve in.wav out.wve`.
## Checksums

- **`md5(input)`** returns the RFC 1321 MD5 digest as `{ ok, md5 }` with 32 lowercase hex digits. The pure-MoonBit implementation is validated against all seven RFC test vectors.
- **`crc32(input)`** returns the IEEE CRC-32 as `{ ok, crc32 }` with eight lowercase hex digits (the zlib/PNG polynomial). Validated against the standard check value and Node's `zlib.crc32`.

```js
const { md5 } = ffmpeg.md5(await readFile("clip.wav"));
console.log(md5); // "aa18a84d..."
const { crc32 } = ffmpeg.crc32(await readFile("clip.wav"));
console.log(crc32);
```

CLI: `moonrun "$cli" -- md5 clip.wav` and `moonrun "$cli" -- crc32 clip.wav`.
## More audio containers

- **`vocToWav(input)`** decodes a Creative VOC file to 16-bit WAV. Supported block codecs: `pcm_u8` (the FFmpeg muxer's default), `pcm_s16le`, `pcm_alaw`, `pcm_mulaw` and Creative Sound Blaster Pro ADPCM (`adpcm_sbpro_4` 4-bit, `adpcm_sbpro_3` 2.6-bit mono and `adpcm_sbpro_2` 2-bit, with predictor state carried across continuation blocks). The three SBPro fixtures (33/25/9 frames at 8 kHz, including a continuation block after a text block) match FFmpeg N-78313 byte-for-byte. Creative Technology ADPCM and unsupported blocks raise `DECODE_ERROR`.
- **`pvfToWav(input)`** decodes a Portable Voice Format file (big-endian signed PCM at 8/16/32 bits per sample) to a 16- or 32-bit WAV.
- **`epafToWav(input)`** decodes an Ensoniq EPAF file (little- or big-endian signed 16-bit or signed 8-bit PCM) to WAV.
- **`svxToWav(input)`** decodes Amiga 8SVX/16SV files: planar signed 8-bit, Fibonacci/exponential delta or planar big-endian 16-bit, to a 16-bit WAV. Note the IFF 8SVX sample semantics: uncompressed samples are decoded as **signed** per the IFF spec, while FFmpeg's decoder treats them as unsigned, so the two outputs differ wherever a byte has its high bit set (the 16SV path matches FFmpeg byte-for-byte).
- **`wsdToWav(input)`** decodes a Wideband Single-bit Data file to an IEEE float32 WAV at one eighth of the DSD rate (like `dffToWav`).
- **`sdsToWav(input)`** decodes a MIDI Sample Dump Standard file to a 24- or 32-bit WAV; the demuxer expands the MIDI packets to PCM and the coded bit depth selects the output width.
- **`swfAudioToWav(input)`** extracts the audio track of a Shockwave Flash file to a 16-bit WAV. MP3 streams (including SWF written by `wavToSwf`) are decoded per frame and the container's `skip_samples` encoder delay is trimmed, matching FFmpeg byte-for-byte; uncompressed PCM (`pcm_u8`, `pcm_s16le`) and Shockwave ADPCM streams are also supported.
- **`flvAudioToWav(input)`** decodes the audio track of an FLV file carrying MP3 (sound format 2) or 4-bit Flash ADPCM (format 1) to a 16-bit WAV at the tag's sample rate and channel count. Every audio tag's PreviousTagSize and payload bounds are validated; unsupported codecs, changing format/channels and files with no audio tags raise `DECODE_ERROR`. MP3 tags are joined and decoded through the same MPEG audio path as `mpegAudioToWav`; ADPCM tags use the Shockwave ADPCM decoder. Files written by `wavToFlv` and FFmpeg-generated FLV files decode through this entry; ADPCM output matches FFmpeg PCM byte-for-byte.
- **`siffAudioToWav(input)`** decodes the audio of a Beam Software SIFF file to a 16-bit WAV. Both the sound-only form and the VBV1 video+audio form carry unsigned 8-bit mono PCM; VBV1 video packets are skipped. Verified byte-exact against FFmpeg for both forms.
- **`spdifToWav(input)`** decodes a raw IEC 61937 S/PDIF stream carrying MPEG audio (MP1/MP2/MP3 burst types 0x04–0x0a) or a TrueHD Dolby MAT stream (type 0x16) into a WAV. Leading bytes before the preamble are skipped; both little-endian and big-endian carrier word orders are recognised. MPEG bursts are collected in decoder byte order and decoded through the same MPEG audio path as `mpegAudioToWav` (16-bit WAV); TrueHD MAT bursts are unwrapped and decoded through the restricted MLP decoder (24-bit WAV). Unsupported IEC 61937 burst types, invalid/truncated bursts, changing stream formats and inputs with no complete burst raise `DECODE_ERROR`. FFmpeg-generated MP3 S/PDIF decodes with the expected frame/sample count; the TrueHD MAT path matches the decoded raw TrueHD PCM prefix (the FFmpeg N-78313 S/PDIF demuxer itself does not implement type 0x16, so the MAT container is checked by unwrapping the same stream and comparing against raw TrueHD decoding). CLI: `moonrun "$cli" -- spdif-to-wav input.spdif output.wav`.
- **`lxfAudioToWav(input)`** decodes the audio track of a VR native stream (Lexicon LXF) file to a 16-, 24- or 32-bit WAV. Audio packets carry per-channel planar little-endian PCM (`pcm_s16le_planar`, `pcm_s24le_planar`, `pcm_s32le_planar`). The 20-bit `pcm_lxf` codec packs two samples into each 5-byte (40-bit) block per channel; it is decoded to a 32-bit WAV with FFmpeg's `pcm_lxf` bit expansion and matches FFmpeg N-78313 byte-for-byte on a synthetic two-channel fixture (64 bytes of PCM, md5 `251d45161461fbd39acfb0bcf20f6439`). Packets whose per-channel plane is not a multiple of the 5-byte block raise `DECODE_ERROR`.
- **`wavToLxf(input)`** writes an audio-only Leitch/Harris LXF (`LEITCH\0`) file from a 48 kHz integer PCM WAV. Supported layouts are 2, 4, 8 or 16 channels at 16, 24 or 32 bits per sample; the writer stores little-endian planar PCM in 1920-sample packets, writes the 60-byte packet headers with checksums and the 120-byte metadata header, and sets the audio channel code so the LXF decoder and FFmpeg report the same channel count, rate and codec. The CLI command is `moonrun "$cli" -- wav-to-lxf input.wav output.lxf`. Other sample rates, channel counts, bit depths and empty inputs raise `ENCODE_ERROR`.
- **`wsvqaAudioToWav(input)`** decodes the audio track of a Westwood Studios VQA file to a 16-bit WAV. `SND0` chunks carry PCM and match FFmpeg byte-for-byte; `SND2` chunks carry Westwood-flavour IMA ADPCM (same sample count as FFmpeg, decoded values differ — documented deviation); `SND1` Westwood DPCM uses this package's own decoder (the synthetic FFmpeg-written reference did not decode, so no external comparison).
- **`ircamToWav(input)`**, **`soxToWav(input)`**, **`sphereToWav(input)`**, **`avrToWav(input)`**, **`wveToWav(input)`**, **`mmfToWav(input)`** and **`msnsirenToWav(input)`** decode Berkeley/IRCAM, native SoX, NIST SPHERE, Audio Visual Research, Psion 3 WVE, Yamaha SMAF (MMF, Yamaha ADPCM `Awa` chunks) and WAVE_FORMAT_MSNSIREN WAV (Microsoft Siren, mono) files to WAV. IRCAM/SPHERE cover signed 8/16/24/32-bit PCM, G.711 and (IRCAM) 32-bit float; AVR covers unsigned/signed 8-bit and big-endian 16-bit PCM; WVE is mono 8 kHz A-law; MMF decodes 4–44.1 kHz mono/stereo Yamaha ADPCM and matches FFmpeg byte-for-byte on an FFmpeg-written MMF; MSN Siren matches FFmpeg's FATE reference within 1 LSB.
- **`atrac3ToWav(input)`** decodes an ATRAC3 stream stored in a WAV container (format tag `0x0270`, 14-byte codec data in the `fmt ` extension, 2-channel 44.1 kHz, 192-byte packets) to 16-bit WAV. Each packet decodes to 1024 samples per channel; the FFmpeg FATE WAV 066 fixture matches the reference sampled output exactly (0 differences).
- **`omaAtrac3ToWav(input)`** decodes an unencrypted Sony OpenMG Audio (`.oma`/`.aa3`) file carrying an ATRAC3 stream (`codec_tag == 0`) to signed 16-bit stereo WAV at the rate/index in the header. The demuxer skips an optional `ea3` ID3v2 prefix, validates the 96-byte `EA3` header (encryption id `0xFFFF`/`0xFF80`, codec tag, sample-rate index, 8-byte-unit frame size and joint-stereo flag), synthesizes the 14-byte ATRAC3 extradata exactly as FFmpeg's `omadec.c` does, and decodes complete `block_align` packets through the restricted ATRAC3 decoder. The FFmpeg FATE WAV 066 payload wrapped as OMA (with and without the `ea3` prefix, and a 3-frame fixture) decodes identically to the WAV container path and matches the FATE reference sampled output exactly (0 differences); FFmpeg N-78313 identifies the written containers as `oma`/`atrac3` and decodes the full-length containers to the same PCM as the original WAV (the 3-frame fixture decodes its prefix). Encrypted headers, non-ATRAC3 codec tags, truncated headers, incomplete packets and junk input raise `DECODE_ERROR`.
- **`omaToWav(input)`** decodes an unencrypted Sony OpenMG Audio (`.oma`/`.aa3`) file, choosing the path from the EA3 codec tag: `0` ATRAC3 (same as `omaAtrac3ToWav`), `3` MP3 frames (decoded through the same MPEG audio frame parser and decoder as `mpegAudioToWav`, matching it byte-for-byte), `4` LPCM (44.1 kHz stereo signed 16-bit big-endian, converted to a 16-bit WAV) and `34` ATRAC3 Advanced Lossless (24-byte `BLK` chunk headers with a big-endian packet size, up to 4096-byte base-layer packets decoded through the restricted ATRAC3 decoder in `advanced_lossless` mode, 1024 samples per channel per block; a zero tag terminates the chunk list and a truncated trailing block after complete blocks stops decoding like the reviewed facade demuxer). ATRAC3+ (`1`), AAC (`2`) and ATRAC3PAL (`33`) raise `DECODE_ERROR` because the restricted snapshot has no decoder for them, as do encrypted or truncated headers, incomplete LPCM sample frames, invalid block markers, empty blocks and junk input. FFmpeg N-78313 identifies OMA tag 3/4 and its `-f s16le` reference equals the output PCM byte-for-byte for FFmpeg-encoded MP3 and synthetic LPCM; tag 34 has no demuxer in N-78313 (`Unsupported codec 34!`), so ATRAC3AL is checked with a synthetic two-channel `BLK` fixture and CLI/JS equality (local wiring only, no external comparison).
- **`realmediaRa144ToWav(input)`** decodes a RealMedia `.rm`/`.RMF` file carrying a RealAudio 14.4 (`lpcJ`) audio stream (version-4 `.ra` header, 8000 Hz mono, 20-byte packets) to signed 16-bit WAV. The minimal demuxer walks `PROP`/`CONT`/`MDPR`/`DATA`, validates the `Int0` interleaver and codec tag, collects the stream's packets and decodes them through the restricted RA144 decoder. A RealMedia file written by FFmpeg N-78313 (`real_144`, 11 packets) decodes to the reference PCM md5 `d0a3a6603bc35a4009778d32db4fb10c`; files written by `wavToRm` decode through this entry and FFmpeg, and `realmediaAtrac3ToWav` remains the ATRAC3 `genr` path. Unsupported versions/codecs/interleavers, truncated chunks and junk input raise `DECODE_ERROR`. CLI: `moonrun "$cli" -- realmedia-ra144-to-wav clip.rm clip.wav`.
- **`wavToRm(input)`** encodes an 8000 Hz mono integer PCM WAV as a RealMedia `.rm` file with a RealAudio 14.4 (`lpcJ`, 8 kb/s) audio stream using the restricted RA144 encoder (160-sample frames, 20-byte packets, `.ra4` codec header). On a 440 Hz 8 kHz tone the encoded file decodes through FFmpeg N-78313 and `realmediaRa144ToWav` to the same samples, reaching 12.7 dB best-aligned SNR versus 10.7 dB for FFmpeg's own `real_144` encoding of the same tone (and `realmediaRa144ToWav` matches FFmpeg's decode). Other sample rates or channel counts and empty input raise `ENCODE_ERROR`. CLI: `moonrun "$cli" -- wav-to-rm input.wav output.rm`.
- **`realmediaAtrac3ToWav(input)`** decodes a RealMedia (`.rm`) file whose ATRAC3 (`atrc`) audio stream uses the `genr` interleaver to signed 16-bit WAV. The minimal demuxer walks the `.RMF` `PROP`/`CONT`/`MDPR`/`DATA` chunks, reads the version-5 `.ra` stream header (codec, sample rate, channels, `sub_packet_h`, `sub_packet_size`, `audio_framesize`, 10-byte codec extradata), reassembles the interleaved `sub_packet_h` groups from the RealMedia packet headers and decodes them through the restricted ATRAC3 RealMedia path with `block_align = sub_packet_size`. The FFmpeg FATE `at3_rm` fixture (32768 bytes, 2-channel 44.1 kHz, 61440 samples per channel) matches the reference sampled output exactly (968 samples at stride 127, 0 differences). Unknown interleavers, non-ATRAC3 streams, truncated headers and junk input raise `DECODE_ERROR`.
- **`solToWav(input)`** decodes Sierra SOL files to 16-bit WAV: uncompressed `pcm_u8`/`pcm_s16le` and the three stateful SOL DPCM modes (`sol_dpcm` modes 1–3). All five FFmpeg FATE synthetic cases match the reference decodes and md5 hashes byte-for-byte.
- **`apcToWav(input)`** decodes a CRYO APC file (ADPCM IMA APC, mono or stereo) to 16-bit WAV, using the 8-byte header predictor pair at offset 20 to seed the stateful decoder. Mono/stereo synthetic cases match FFmpeg byte-for-byte and the reference md5 hashes.
- **`maudToWav(input)`** decodes Amiga IFF MAUD files (`pcm_s16be`, `pcm_u8`, A-law, mu-law) to 16-bit WAV; 8-bit samples are promoted to 16-bit. Synthetic mono files in all four codings match FFmpeg byte-for-byte.
- **`derfToWav(input)`** and **`wadyToWav(input)`** decode Xilam DERF and Marble WADY DPCM files to 16-bit WAV; WADY uses the header scale byte at offset 5. Mono/stereo synthetic cases match the FFmpeg reference md5 hashes exactly.
- **`flacToMkv(input)`** wraps a native FLAC file in an audio-only Matroska document (`A_FLAC`, codec private `fLaC` + STREAMINFO, one FLAC frame per block); **`wavToMkvFlac(input)`** first encodes an integer PCM WAV to FLAC and then wraps it. FFmpeg decodes the resulting Matroska back to PCM byte-identically to the source WAV. **`vorbisToMkv(input)`** wraps an Ogg Vorbis file in Matroska (`A_VORBIS`, Xiph-laced three-header CodecPrivate, one block per packet); **`wavToMkvVorbis(input)`** first encodes a stereo WAV as Ogg Vorbis and then wraps it. FFmpeg decodes the Matroska to PCM identical to decoding the source Ogg Vorbis file. **`mp3ToMkv(input)`** wraps a raw MP3 stream (ID3v2/Info frames skipped) in Matroska (`A_MPEG/L3`, no CodecPrivate, one MP3 frame per block); **`wavToMkvMp3(input, { bitRate = 128000 } = {})`** first encodes a WAV as MP3 and then wraps it. FFmpeg decodes the Matroska to PCM identical to decoding the raw MP3. **`mp2ToMkv(input)`** wraps a raw MP2 stream in Matroska (`A_MPEG/L2`, no CodecPrivate, one frame per block); **`wavToMkvMp2(input, { bitRate = 192000 } = {})`** first encodes a WAV as MP2 and then wraps it; FFmpeg decodes the Matroska to PCM byte-identically to our MP2 decoder. **`speexToMkv(input)`** wraps an Ogg Speex file in Matroska (`A_MS/ACM`, WAVEFORMATEX tag `0xA109`, `cbSize` 80 plus the 80-byte Speex header, one block per packet); FFmpeg recognizes and decodes the result, and the package's `mkvSpeexToWav` decodes it identically to `oggSpeexToWav`. **`ttaToMkv(input)`** wraps a native TTA file in Matroska (`A_TTA1`, no CodecPrivate, one block per TTA frame); **`wavToMkvTta(input)`** first encodes a WAV as TTA and wraps it. FFmpeg decodes the Matroska to PCM byte-identically to the source WAV, and the package's `mkvTtaToWav` decodes both FFmpeg-muxed and package-written MKVs identically. **`wavpackToMkv(input)`** wraps a native WavPack `.wv` file in Matroska (`A_WAVPACK4`, CodecPrivate = 16-bit WavPack version little-endian, blocks stored as sample count + flags + CRC + payload); **`wavToMkvWavpack(input)`** first encodes a mono/stereo WAV as WavPack and wraps it. FFmpeg decodes the Matroska to PCM byte-identically to the source WAV, and the package's `mkvWavpackToWav` decodes both FFmpeg-muxed and package-written MKVs identically. **`wavToMkvAlac(input)`** encodes a mono/stereo 16/24/32-bit WAV as ALAC (`A_ALAC`, CodecPrivate = 24-byte ALACSpecificConfig) in Matroska; FFmpeg decodes the result losslessly (16-bit output equals the source WAV byte-for-byte; 24-bit matches the CAF ALAC decode). **`wavToMkvPcm(input)`** wraps an 8/16/24/32-bit integer PCM WAV verbatim in Matroska (`A_PCM/INT/LIT`, BitDepth from the WAV, one block per 1024 frames), or a 32/64-bit IEEE-float WAV (`A_PCM/FLOAT/IEEE`); FFmpeg decodes the result back to the exact source PCM or float samples. **`wavToIrcam(input, { codec = "pcm_s16le" } = {})`**, **`wavToSox(input, { bigEndian = false } = {})`**, **`wavToSphere(input, { codec = "pcm_s16le" } = {})`** and **`wavToWve(input)`** write the corresponding complete files (SoX stores signed 32-bit samples; WVE requires mono 8000 Hz input). Verified byte-exact against FFmpeg in both directions on generated samples.
- **`xwmaToMkv(input)`** wraps a Microsoft xWMA (WMA v1/v2) file in an audio-only Matroska document (`A_MS/ACM`, CodecPrivate = WAVEFORMATEX with the xWMA format tag `0x0160`/`0x0161` and codec extradata, one block per coded packet); **`wavToMkvWma(input, { version = 2, bitRate = 128000 } = {})`** first encodes an integer PCM WAV as WMA v1/v2 and wraps it (version must be 1 or 2 and bitRate >= 24000, otherwise `RangeError`). **`mkvWmaToWav(input)`** decodes a Matroska A_MS/ACM WMA track to signed 16-bit WAV through the restricted WMA decoder, matching `xwmaToWav` byte-for-byte on the same packets. FFmpeg N-78313 decodes the generated Matroska identically to the xWMA file; our decoder matches FFmpeg's PCM within 1 LSB on 44.1 kHz stereo WMA v1/v2 and 22.05 kHz mono v2, and `probe` reports `matroska,webm` with `wmav1`/`wmav2`, sample rate, channels and duration. CLI: `moonrun "$cli" -- xwma-to-mkv clip.xwma clip.mkv`, `wav-to-mkv-wma VERSION BIT_RATE input.wav clip.mkv`, `mkv-wma-to-wav clip.mkv clip.wav`.
- **`wavToMkvAlaw(input)`** and **`wavToMkvMulaw(input)`** encode an integer PCM WAV as G.711 A-law or mu-law (`wavToAlaw`/`wavToMulaw`) and wrap the codewords in an audio-only Matroska document (`A_MS/ACM`, CodecPrivate = 18-byte WAVEFORMATEX with tag `0x0006`/`0x0007`, 8-bit, one block per 1024 sample frames); **`mkvAlawToWav(input)`** and **`mkvMulawToWav(input)`** decode those tracks back to signed 16-bit WAV. **`wavToMkvAdpcmMs(input, { blockSize = 1024 } = {})`** encodes a mono or stereo WAV as MS ADPCM blocks (blockSize must be a power of two from 32 to 8192, otherwise `RangeError`) and wraps them in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX tag `0x0002` with the 32-byte MS ADPCM coefficient table as codec extradata, one block per packet); **`mkvAdpcmMsToWav(input)`** decodes it to signed 16-bit WAV, keeping padding in the final block as FFmpeg does. `probe` reports `matroska,webm` with `pcm_alaw`/`pcm_mulaw`/`adpcm_ms`, sample rate, channels and duration. FFmpeg N-78313 decodes the generated Matroska identically to our decoders on 8 kHz mono, 16 kHz stereo and 22.05 kHz mono fixtures; our decoders also match FFmpeg's PCM exactly on FFmpeg-muxed `A_MS/ACM` Matroska files. CLI: `moonrun "$cli" -- wav-to-mkv-alaw input.wav clip.mkv`, `wav-to-mkv-mulaw input.wav clip.mkv`, `wav-to-mkv-adpcm-ms [BLOCK_SIZE] input.wav clip.mkv`, `mkv-alaw-to-wav clip.mkv clip.wav`, `mkv-mulaw-to-wav clip.mkv clip.wav`, `mkv-adpcm-ms-to-wav clip.mkv clip.wav`.
- **`wavToMkvG722(input)`** encodes a mono 16 kHz integer PCM WAV as G.722 (`wavToG722`) and wraps it in an audio-only Matroska document (`A_MS/ACM`, WAVEFORMATEX tag `0x028F`, 4-bit, one block per 1024 codewords); **`mkvG722ToWav(input)`** decodes it to 16 kHz mono WAV. **`wavToMkvG726(input, { bits = 4 } = {})`** encodes a mono 8 kHz WAV as G.726 codewords (bits 2–5, otherwise `RangeError`; MSB-first) and wraps it (tag `0x0045`, the bit width stored in `nBitsPerSample`); **`mkvG726ToWav(input)`** decodes it using the stored width. **`wavToMkvGsm(input)`** encodes a mono 8 kHz WAV as GSM 06.10 WAV49 blocks and wraps them (tag `0x0031`, BlockAlign 65, 320 samples per block); **`mkvGsmToWav(input)`** decodes WAV49 (65-byte) or native (33-byte) blocks. **`wavToMkvAdpcmIma(input, { blockSize = 1024 } = {})`** encodes a mono or stereo WAV as IMA ADPCM blocks (blockSize must be a power of two from 32 to 8192, otherwise `RangeError`) and wraps them (tag `0x0011` with the 2-byte samples-per-block extradata, one block per packet); **`mkvAdpcmImaToWav(input)`** decodes it to signed 16-bit WAV, keeping padding in the final block as FFmpeg does. `probe` reports `matroska,webm` with `adpcm_g722`, `adpcm_g726`, `gsm_ms` or `adpcm_ima_wav`, sample rate, channels and duration. FFmpeg N-78313 decodes the generated G.722/G.726/GSM Matroska identically to our decoders (0 LSB); IMA ADPCM keeps our documented WAV-decoder LSB difference while FFmpeg decodes the Matroska exactly like the matching ADPCM WAV. Our decoders also match FFmpeg on FFmpeg-muxed `A_MS/ACM` Matroska files. CLI: `moonrun "$cli" -- wav-to-mkv-g722 input.wav clip.mkv`, `mkv-g722-to-wav clip.mkv clip.wav`, `wav-to-mkv-g726 BITS input.wav clip.mkv`, `mkv-g726-to-wav clip.mkv clip.wav`, `wav-to-mkv-gsm input.wav clip.mkv`, `mkv-gsm-to-wav clip.mkv clip.wav`, `wav-to-mkv-adpcm-ima [BLOCK_SIZE] input.wav clip.mkv`, `mkv-adpcm-ima-to-wav clip.mkv clip.wav`.
- **`wavToMkvAdpcm(input, { codec = "adpcm_yamaha", blockSize = 1024 } = {})`** encodes a mono or stereo integer PCM WAV as Matroska A_MS/ACM ADPCM blocks for `adpcm_ms` (`0x0002`), `adpcm_ima_wav` (`0x0011`), `adpcm_yamaha` (`0x0020`), `adpcm_ima_oki` (`0x0010`), `adpcm_ct` (`0x0200`), `adpcm_ima_dk4` (`0x0061`) or stereo-only `adpcm_ima_dk3` (`0x0062`); blockSize must be a power of two from 32 to 8192, otherwise `RangeError`, and the WAVEFORMATEX carries the encoder's tag, extradata and samples-per-block byte rate, one block per packet. **`mkvAdpcmToWav(input)`** decodes any of those A_MS/ACM ADPCM tracks to signed 16-bit WAV. `probe` reports `matroska,webm` with the matching codec name, sample rate, channels and duration. FFmpeg N-78313 decodes all generated Matroska tracks identically to our decoders (0 LSB) and to the matching ADPCM WAV, including FFmpeg stream-copied WAV-to-Matroska fixtures; the `adpcm_ms`/`adpcm_ima_wav` generic outputs match the dedicated `wavToMkvAdpcmMs`/`wavToMkvAdpcmIma` byte-for-byte. CLI: `moonrun "$cli" -- wav-to-mkv-adpcm CODEC [BLOCK_SIZE] input.wav clip.mkv`, `mkv-adpcm-to-wav clip.mkv clip.wav`.
- **`flacToMov(input)`** wraps a native FLAC stream in a complete QuickTime MOV file with one FLAC audio track (FFmpeg's `ms` WAV-tag sample entry with a `glbl` STREAMINFO box and one FLAC frame per sample) without re-encoding. Variable block sizes and non-FLAC input raise `ENCODE_ERROR`.

```js
await writeFile("clip.mov", ffmpeg.flacToMov(await readFile("track.flac")));
```

CLI: `moonrun "$cli" -- flac-to-mov track.flac clip.mov`.

### WAV container and telephony writers

These methods take an integer PCM WAV (`Uint8Array` or `ArrayBuffer`) and return the complete container bytes. Inputs deeper than a codec's native depth are shifted down (or normalised to [-1, 1) for floating-point output). Unsupported codecs, sample rates, channel counts, depths and empty audio raise `ENCODE_ERROR`; invalid JavaScript option values noted below throw `RangeError`. Because the restricted tree has no resampler, the GSM, G.722, G.726, CAF GSM and MOV GSM writers require the input WAV to already be 8 kHz or 16 kHz mono as stated.

- **`wavToVoc(input, { codec = "pcm_s16le" } = {})`** writes a Creative VOC file. `codec` is `pcm_u8`, `pcm_s16le`, `pcm_alaw` or `pcm_mulaw`, with 1–64 channels split into 1024-frame blocks. Rates that fit the legacy divisor use type 1 (or type 8 for stereo) blocks; other parameters use type 9 header blocks and type 2 continuation blocks. CLI: `wav-to-voc CODEC INPUT.wav OUTPUT.voc`.
- **`wavToSvx(input, { bits = 8 } = {})`** writes an Amiga `8SVX` (8-bit) or `16SV` (16-bit) voice with signed planar PCM, a `VHDR` chunk and a `CHAN` chunk for stereo. Mono or stereo at 1–65535 Hz; `bits` other than 8 or 16 throws `RangeError`. CLI: `wav-to-svx BITS INPUT.wav OUTPUT.svx`.
- **`wavToAvr(input, { bits = 16, signed = true } = {})`** writes an AVR (`2BIT`) file with looping disabled, `bits` 8 or 16, mono or stereo and a sample rate up to 24 bits; `signed` selects signed or unsigned samples. `bits` other than 8 or 16 throws `RangeError`. CLI: `wav-to-avr BITS SIGNED INPUT.wav OUTPUT.avr` (`SIGNED` is `0` or `1`).
- **`wavToMaud(input, { codec = "pcm_s16be" } = {})`** writes an Amiga `MAUD` (`FORM`/`MHDR`/`MDAT`) file with `pcm_u8`, `pcm_s16be`, `pcm_alaw` or `pcm_mulaw`, mono or stereo. CLI: `wav-to-maud CODEC INPUT.wav OUTPUT.maud`.
- **`wavToMmf(input)`** writes a Yamaha SMAF `MMMD` file with one mono or stereo Yamaha ADPCM (`Awa`) track at 4000, 8000, 11025, 22050 or 44100 Hz. Blocks are 1024 bytes, the final block is silence-padded, and the gate time must fit the two-byte SMAF field. Other rates or channel counts raise `ENCODE_ERROR`. CLI: `wav-to-mmf INPUT.wav OUTPUT.mmf`.
- **`wavToWavGsm49(input, { wave64 = false } = {})`** encodes mono 8 kHz PCM as WAV49 GSM (65-byte blocks, 320 samples each, WAV tag 0x0031, `fact` chunk) in RIFF/WAVE, or in Wave64 when `wave64: true`. CLI: `wav-to-wav-gsm49 INPUT.wav OUTPUT.wav` and `wav-to-w64-gsm49 INPUT.wav OUTPUT.w64`.
- **`wavToWavG722(input)`** encodes mono 16 kHz PCM as 64 kb/s G.722 in WAV (tag 0x028F, block alignment 1, 4 bits, `fact` chunk). CLI: `wav-to-wav-g722 INPUT.wav OUTPUT.wav`.
- **`wavToWavG726(input, { bits = 4 } = {})`** encodes mono 8 kHz PCM as MSB-first G.726 in WAV (tag 0x0045, `bits` 2–5; other values throw `RangeError`). CLI: `wav-to-wav-g726 BITS INPUT.wav OUTPUT.wav`.
- **`wavToAuG722(input)`** writes mono 16 kHz G.722 as a Sun AU file with encoding tag 24. CLI: `wav-to-au-g722 INPUT.wav OUTPUT.au`.
- **`wavToAuG726le(input, { bits = 4 } = {})`** writes mono 8 kHz little-endian G.726 as Sun AU with the width-specific encoding tag (`bits` 2→0x37323632, 3→25, 4→23, 5→26). CLI: `wav-to-au-g726le BITS INPUT.wav OUTPUT.au`.
- **`wavToCafGsm(input, { wav49 = false } = {})`** encodes mono 8 kHz PCM as CAF GSM: native `agsm` 33-byte/160-sample packets by default, or `ms\0\1` WAV49 65-byte/320-sample packets with `wav49: true`. A `pakt` chunk records the final partial packet. CLI: `wav-to-caf-gsm INPUT.wav OUTPUT.caf` and `wav-to-caf-gsm49 INPUT.wav OUTPUT.caf`.
- **`wavToCafFlac(input, { bits = 24 } = {})`** encodes 1–8 channel integer PCM as 16-, 24- or 32-bit FLAC in CAF (`desc` `flac`, `kuki` with a `dfLa` STREAMINFO box, `pakt` with packet sizes, frame count and durations). `bits` other than 16, 24 or 32 throws `RangeError`. CLI: `wav-to-caf-flac BITS INPUT.wav OUTPUT.caf`.
- **`wavToCafMp2(input)`** encodes mono or stereo PCM as MPEG Layer II in CAF at 64 kb/s per channel using 1152-sample frames; the 481-sample encoder delay is recorded as `pakt` priming and the final packet padding as the remainder. CLI: `wav-to-caf-mp2 INPUT.wav OUTPUT.caf`.
- **`wavToCafMp3(input)`** encodes mono or stereo PCM as MPEG Layer III in CAF (64 kb/s for mono or inputs below 16 kHz, 128 kb/s for stereo at 16 kHz and above) with 1057-sample priming and encoder flush recorded in `pakt`. CLI: `wav-to-caf-mp3 INPUT.wav OUTPUT.caf`.
- **`wavToCafAdpcm(input, { codec = "adpcm_ima_wav" } = {})`** encodes mono or stereo PCM as CAF with `adpcm_ima_wav` (`ms\0\x11`) or `adpcm_ms` (`ms\0\x02`) blocks using the 1024-byte WAV alignment; `pakt` records the frame count and padding. CLI: `wav-to-caf-adpcm CODEC INPUT.wav OUTPUT.caf`.
- **`wavToCafSamples(input, { codec = "pcm_f32le" } = {})`** writes CAF with `pcm_f32le`, `pcm_f32be`, `pcm_f64le` or `pcm_f64be` (integer samples normalised to [-1, 1)) or `pcm_alaw`/`pcm_mulaw`, for 1–32 channels; a `chan` layout chunk is written for mono and stereo. CLI: `wav-to-caf-samples CODEC INPUT.wav OUTPUT.caf`.
- **`wavToMovGsm(input)`** encodes mono 8 kHz PCM as GSM in a complete QuickTime MOV with an `agsm` sample entry (compression id `0xfffe`, 160-sample packets) and an edit list trimming the padded final packet to the exact PCM duration. CLI: `wav-to-mov-gsm INPUT.wav OUTPUT.mov`.
- **`wavToWavFlac(input, { bits = 24, wave64 = false } = {})`** encodes integer PCM as 16-, 24- or 32-bit FLAC in RIFF/WAVE (format tag 0xF1AC, or WAVE_FORMAT_EXTENSIBLE with STREAMINFO and channel mask for more than two channels, rates above 48 kHz or channel masks) or in Wave64 with `wave64: true`. `bits` other than 16, 24 or 32 throws `RangeError`. CLI: `wav-to-wav-flac BITS INPUT.wav OUTPUT.wav` and `wav-to-w64-flac BITS INPUT.wav OUTPUT.w64`.
- **`wavToW64Samples(input, { codec = "pcm_f64le" } = {})`** writes Wave64 with `pcm_f64le` (normalised IEEE float64), `pcm_alaw` or `pcm_mulaw` for 1–64 channels. CLI: `wav-to-w64-samples CODEC INPUT.wav OUTPUT.w64`.
- **`wavToW64Adpcm(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {})`** writes an ADPCM Wave64 with `adpcm_ima_wav`, `adpcm_ms` or `adpcm_yamaha`; `blockSize` is a power of two from 32 to 8192 (other values throw `RangeError`) and a `fact` chunk records the frame count. CLI: `wav-to-w64-adpcm CODEC BLOCK_SIZE INPUT.wav OUTPUT.w64`.
- **`wavToWavDfpwm(input, { wave64 = false } = {})`** encodes mono 8- or 16-bit integer PCM as DFPWM1a in RIFF/WAVE (WAVE_FORMAT_EXTENSIBLE with the DFPWM subformat GUID, 1 channel, 1 bit, `fact` chunk) or Wave64 with `wave64: true`, at the source sample rate. CLI: `wav-to-wav-dfpwm INPUT.wav OUTPUT.wav` and `wav-to-w64-dfpwm INPUT.wav OUTPUT.w64`.

```js
const voice = await readFile("voice8k.wav");
await writeFile("clip.voc", ffmpeg.wavToVoc(voice, { codec: "pcm_s16le" }));
await writeFile("sample.svx", ffmpeg.wavToSvx(voice, { bits: 16 }));
await writeFile("take.avr", ffmpeg.wavToAvr(voice, { bits: 16, signed: true }));
await writeFile("amiga.maud", ffmpeg.wavToMaud(voice, { codec: "pcm_s16be" }));
await writeFile("ringtone.mmf", ffmpeg.wavToMmf(voice));
await writeFile("gsm49.wav", ffmpeg.wavToWavGsm49(voice));
await writeFile("g722.wav", ffmpeg.wavToWavG722(await readFile("speech16k.wav")));
await writeFile("g726.wav", ffmpeg.wavToWavG726(voice, { bits: 4 }));
await writeFile("g722.au", ffmpeg.wavToAuG722(await readFile("speech16k.wav")));
await writeFile("g726le.au", ffmpeg.wavToAuG726le(voice, { bits: 4 }));
await writeFile("gsm.caf", ffmpeg.wavToCafGsm(voice));
await writeFile("flac.caf", ffmpeg.wavToCafFlac(await readFile("recording.wav"), { bits: 24 }));
await writeFile("mp2.caf", ffmpeg.wavToCafMp2(await readFile("recording.wav")));
await writeFile("mp3.caf", ffmpeg.wavToCafMp3(await readFile("recording.wav")));
await writeFile("adpcm.caf", ffmpeg.wavToCafAdpcm(await readFile("recording.wav"), { codec: "adpcm_ima_wav" }));
await writeFile("float.caf", ffmpeg.wavToCafSamples(await readFile("recording.wav"), { codec: "pcm_f32le" }));
await writeFile("gsm.mov", ffmpeg.wavToMovGsm(voice));
await writeFile("flac.wav", ffmpeg.wavToWavFlac(await readFile("recording.wav"), { bits: 24 }));
await writeFile("float.w64", ffmpeg.wavToW64Samples(await readFile("recording.wav"), { codec: "pcm_f64le" }));
await writeFile("adpcm.w64", ffmpeg.wavToW64Adpcm(await readFile("recording.wav"), { codec: "adpcm_ima_wav", blockSize: 1024 }));
await writeFile("dfpwm.wav", ffmpeg.wavToWavDfpwm(await readFile("recording.wav")));
```


```js
await writeFile("swf.wav", ffmpeg.swfAudioToWav(await readFile("clip.swf")));
await writeFile("siff.wav", ffmpeg.siffAudioToWav(await readFile("tape.siff")));
await writeFile("lxf.wav", ffmpeg.lxfAudioToWav(await readFile("tape.lxf")));
await writeFile("vqa.wav", ffmpeg.wsvqaAudioToWav(await readFile("intro.vqa")));
await writeFile("voc.wav", ffmpeg.vocToWav(await readFile("clip.voc")));
await writeFile("pvf.wav", ffmpeg.pvfToWav(await readFile("take.pvf")));
await writeFile("epaf.wav", ffmpeg.epafToWav(await readFile("take.epaf")));
await writeFile("amiga.wav", ffmpeg.svxToWav(await readFile("sample.svx")));
await writeFile("sds.wav", ffmpeg.sdsToWav(await readFile("dump.sds")));
await writeFile("ircam.wav", ffmpeg.ircamToWav(await readFile("take.ircam")));
await writeFile("sox.wav", ffmpeg.soxToWav(await readFile("take.sox")));
await writeFile("sphere.wav", ffmpeg.sphereToWav(await readFile("take.sph")));
await writeFile("out.ircam", ffmpeg.wavToIrcam(await readFile("recording.wav"), { codec: "pcm_s16le" }));
await writeFile("out.sox", ffmpeg.wavToSox(await readFile("recording.wav"), { bigEndian: false }));
await writeFile("out.sph", ffmpeg.wavToSphere(await readFile("recording.wav")));
await writeFile("out.wve", ffmpeg.wavToWve(await readFile("speech8k.wav")));
await writeFile("out.wav", ffmpeg.mmfToWav(await readFile("ringtone.mmf")));
await writeFile("siren.wav", ffmpeg.msnsirenToWav(await readFile("siren.wav")));
await writeFile("atrac3.wav", ffmpeg.atrac3ToWav(await readFile("atrac3.wav")));
await writeFile("oma.wav", ffmpeg.omaAtrac3ToWav(await readFile("clip.oma")));
await writeFile("oma-auto.wav", ffmpeg.omaToWav(await readFile("clip.oma")));
await writeFile("rm.wav", ffmpeg.realmediaAtrac3ToWav(await readFile("clip.rm")));
await writeFile("sol.wav", ffmpeg.solToWav(await readFile("sierra.sol")));
await writeFile("apc.wav", ffmpeg.apcToWav(await readFile("cryo.apc")));
await writeFile("maud.wav", ffmpeg.maudToWav(await readFile("amiga.maud")));
await writeFile("derf.wav", ffmpeg.derfToWav(await readFile("clip.derf")));
await writeFile("wady.wav", ffmpeg.wadyToWav(await readFile("clip.wady")));
await writeFile("track.mkv", ffmpeg.wavToMkvFlac(await readFile("recording.wav")));
await writeFile("track-vorbis.mkv", ffmpeg.wavToMkvVorbis(await readFile("recording.wav")));
await writeFile("track-mp3.mkv", ffmpeg.wavToMkvMp3(await readFile("recording.wav")));
await writeFile("track-alac.mkv", ffmpeg.wavToMkvAlac(await readFile("recording.wav")));
await writeFile("track-pcm.mkv", ffmpeg.wavToMkvPcm(await readFile("recording.wav")));
```
## Block and packet audio codecs

- **`sbcToWav(input)`** decodes a raw SBC or mSBC stream (concatenated frames, each carrying its own header) to signed 16-bit WAV. The sample rate (16/32/44.1/48 kHz) and channel count come from the frame headers and must stay constant. The SBC/mSBC synthesis filter adds algorithmic latency (about 146 samples for SBC, 73 for mSBC); a 48 kHz stereo sine round-trips at about 63.6 dB SNR once aligned, and mSBC at about 62 dB. **`wavToSbc(input, { msbc = false, bitRate = 128000, maxDelay = 13000, bitpool = 0 } = {})`** encodes a mono or stereo integer PCM WAV (16/32/44.1/48 kHz) to raw SBC frames, or a mono 16 kHz WAV to mSBC frames when `msbc` is true. `bitRate` (bits/s), `maxDelay` (microseconds) and `bitpool` (0 derives the pool from the bit rate) configure the SBC encoder; changing them changes the frame size and bitpool header. Only whole frames are emitted (128 samples per SBC frame, 120 per mSBC frame), so an incomplete final frame is dropped. Invalid option values or encoder combinations raise `RangeError`/`ENCODE_ERROR`.
- **`aptxToWav(input, { sampleRate = 44100 } = {})`** decodes a raw classic aptX stream (4-byte stereo blocks, 4 frames per block) to 32-bit stereo WAV. `sampleRate` is explicit because aptX carries no rate. Sample values use the native aptX s32 scale emitted by FFmpeg's aptx decoder; a fixture decode is bit-identical to the 64000-byte reference PCM. **`wavToAptx(input)`** encodes a stereo integer PCM WAV (8/16/24/32-bit) to raw classic aptX. Stereo is required; samples are reduced to the 16-bit internal precision and left aligned, and the final partial 4-sample block is zero-padded. The QMF bank latency is about 180 samples on encode→decode (best-aligned SNR about 45 dB in the round trip).
- **`s302mToWav(input)`** decodes SMPTE 302M packets (4-byte length/format header plus payload; multiple concatenated packets are accepted) to WAV at 48 kHz with 2/4/6/8 channels. 16-bit samples produce 16-bit WAV; 20- or 24-bit samples produce 24-bit WAV with full scale preserved. **`wavToS302m(input, { bits = 24 } = {})`** encodes a 48 kHz integer PCM WAV with 2/4/6/8 channels as SMPTE 302M packets at `bits` 16, 20 or 24. Input of other rates or channel layouts is rejected. 16- and 24-bit inputs round-trip byte-exactly (including 4/6/8-channel layouts); a 20-bit encode of 24-bit input keeps about 76.5 dB SNR. Long input is split into packets of at most 4096 frames.
- **`blurayLpcmToWav(input)`** decodes Blu-ray LPCM packets (4-byte PES audio header plus payload; multiple concatenated packets accepted) at 48/96/192 kHz to 16-bit WAV for 16-bit streams or 24-bit WAV for 20/24-bit streams (20-bit samples occupy 24-bit words with four zero low bits and are kept in that padded 24-bit form). **`wavToBlurayLpcm(input, { bits = 24 } = {})`** encodes a 48, 96 or 192 kHz integer PCM WAV with a supported Blu-ray channel layout as packets at `bits` 16, 20 or 24; input of another depth is rescaled to `bits` (20-bit output drops four low bits of a 24-bit source, and 20-bit samples are left-justified in 24-bit words). 16- and 24-bit stereo inputs and 4/6/8-channel 16-bit inputs round-trip byte-exactly; a 24-bit WAV whose samples are 20-bit values shifted left by 4 round-trips byte-exactly at `bits: 20`. FFmpeg's `pcm-bluray` decoder rejects 20-bit streams, so 20-bit support is verified locally (round trip and CLI/JS equality) without an external reference. Long input is split to fit the 16-bit payload length field.
- **`daudToWav(input, { channels = 6, sampleRate = 96000 } = {})`** decodes a D-Cinema DAUD (`.302`) stream to signed 16-bit WAV. Each packet is a 4-byte big-endian payload size plus the 0x8010 flags word followed by packed 3-byte DAUD words; the defaults match the D-Cinema 5.1 at 96 kHz profile, and other `channels`/`sampleRate` descriptions are accepted for the WAV header. **`wavToDaud(input)`** encodes a 6-channel 96000 Hz integer PCM WAV as DAUD packets of 2000 frames (samples above 16 bits are reduced to signed 16-bit). On the repository DAUD fixture the output is byte-identical to FFmpeg's `-f daud` file (93666 bytes) and decoding the FFmpeg file reproduces its reference PCM exactly.
- **`dvdLpcmToWav(input)`** decodes length-prefixed DVD LPCM packets to WAV. Each packet is a 2-byte big-endian payload size followed by one DVD LPCM PES payload (3-byte header plus packed sample data); the packet header selects 16/20/24-bit depth, 1-8 channels and 32/44.1/48/96 kHz, and multiple concatenated packets must agree while partial blocks are carried across packet boundaries. 16-bit sources produce 16-bit WAV; 20/24-bit sources produce 24-bit WAV (20-bit values are shifted into the 24-bit container with FFmpeg's scaling). This is the bare packet entry because the restricted tree has no MPEG-PS demuxer. FFmpeg FATE `coolitnow-partial.vob` (123 packets, 48 kHz stereo 24-bit) extracted to length-prefixed packets decodes to 246492 bytes of 24-bit PCM byte-identical to FFmpeg N-78313's `-f s24le` output (md5 `d2d950dae44bc1ad690fb8755f60b90d`). Truncated packets, unsupported 28-bit depth, empty input and changing stream parameters raise `DECODE_ERROR`.
- **`planarS16leToWav(input, { channels = 2, sampleRate = 48000 } = {})`** and **`planarS16beToWav(input, { channels = 2, sampleRate = 48000 } = {})`** interleave headerless planar signed 16-bit PCM (all samples of channel 0, then channel 1, ...; little- or big-endian) into a standard WAV. Truncated or non-frame-aligned input raises `DECODE_ERROR`.
- **`ra144ToWav(input, { sampleRate = 8000 } = {})`** and **`ra288ToWav(input, { sampleRate = 8000 } = {})`** decode raw RealAudio 14.4 (`ra_144`, 20-byte frames yielding 160 mono samples each) and RealAudio 28.8 (`ra_288`, 38-byte frames yielding 160 mono samples each) streams to 16-bit WAV. Input is the concatenated coded packet stream without a container header; `sampleRate` is explicit. RA14.4 matches FFmpeg's FATE reference byte-for-byte, RA28.8 within 1 LSB. For a RealMedia `.rm` container carrying a RealAudio 14.4 stream, use `realmediaRa144ToWav(input)` (CLI `realmedia-ra144-to-wav`) instead; `ra144ToWav` expects the concatenated 20-byte packets without a container header.

```js
const sbc = ffmpeg.wavToSbc(await readFile("base48s.wav"));
const sbcHigh = ffmpeg.wavToSbc(await readFile("base48s.wav"), { bitRate: 256000, maxDelay: 13000, bitpool: 40 });
await writeFile("out.sbc", sbc);
await writeFile("sbc.wav", ffmpeg.sbcToWav(sbc));
const aptx = ffmpeg.wavToAptx(await readFile("base.wav"));
await writeFile("out.aptx", aptx);
await writeFile("aptx.wav", ffmpeg.aptxToWav(aptx, { sampleRate: 44100 }));
const s302 = ffmpeg.wavToS302m(await readFile("base48s.wav"), { bits: 16 });
await writeFile("out.s302", s302);
await writeFile("s302.wav", ffmpeg.s302mToWav(s302));
const bd = ffmpeg.wavToBlurayLpcm(await readFile("base48s.wav"), { bits: 16 });
await writeFile("out.lpcm", bd);
await writeFile("bluray.wav", ffmpeg.blurayLpcmToWav(bd));
const daud = ffmpeg.wavToDaud(await readFile("daud-input.wav"));
await writeFile("out.302", daud);
await writeFile("daud.wav", ffmpeg.daudToWav(daud));
await writeFile("dvd.wav", ffmpeg.dvdLpcmToWav(await readFile("dvd.pcm")));
await writeFile("planar.wav", ffmpeg.planarS16leToWav(await readFile("planar.raw"), { channels: 2, sampleRate: 48000 }));
await writeFile("ra144.wav", ffmpeg.ra144ToWav(await readFile("ra144.raw"), { sampleRate: 8000 }));
await writeFile("ra288.wav", ffmpeg.ra288ToWav(await readFile("ra288.raw"), { sampleRate: 8000 }));
```
## Raw video container operations

- **`y4mDecode(input)`** reads a YUV4MPEG2 file and returns `{ info, frames }`. `info` has `format: "y4m"`, `width`, `height`, `pixel_format` (the FFmpeg name, such as `yuv420p`), `frame_rate_num`, `frame_rate_den`, `frame_count` and `duration_seconds`. `frames` holds one raw planar buffer per picture in the order of the `C` colour space. No pixel conversion is performed.
- **`y4mEncode(frames, { width, height, pixelFormat = "yuv420p", frameRateNum = 25, frameRateDen = 1 })`** writes a Y4M file from planar frames. The supported pixel formats are those of the restricted Y4M writer: `gray`, `gray9le`/`10le`/`12le`/`16le`, `yuv411p`, `yuv420p`, `yuv422p`, `yuv444p`, `yuva444p` and the 9/10/12/14/16-bit little-endian `yuv420p`/`yuv422p`/`yuv444p` variants. Each frame must contain exactly the planar size for those dimensions and format. `frameRateNum`/`frameRateDen` are positive integers; the file is progressive with centre chroma location.
- **`y4mFilter(input, filters)`** applies a comma-separated video filter chain to every picture of a Y4M stream and returns `{ info, data }` (`data` is the filtered Y4M bytes). The supported filters are `crop=W:H:X:Y`, `hflip`, `vflip`, `transpose=clock|cclock|clock_flip|cclock_flip`, `negate=components=...:negate_alpha=0|1`, `limiter=min:N:max:N:planes:M`, `lumakey=threshold:F:tolerance:F:softness:F`, `hue=h|H=EXPR:s=EXPR:b=EXPR`, `vignette=angle=EXPR:x0=EXPR:y0=EXPR:mode=forward|backward:eval=init|frame:dither=0|1:aspect=R`, `colorbalance=rs=..:gs=..:bs=..:rm=..:gm=..:bm=..:rh=..:gh=..:bh=..`, `colorchannelmixer=rr=..:rg=..:rb=..:ra=..:gr=..:gg=..:gb=..:ga=..:br=..:bg=..:bb=..:ba=..:ar=..:ag=..:ab=..:aa=..` and `colorkey=color=COLOR:similarity=F:blend=F`, plus `drawbox=x=EXPR:y=EXPR:w=EXPR:h=EXPR:color=COLOR:t=EXPR`, `drawgrid=x=EXPR:y=EXPR:w=EXPR:h=EXPR:color=COLOR:t=EXPR`, `edgedetect=high=F:low=F:mode=wires|colormix`, `unsharp=luma_msize_x=N:luma_msize_y=N:luma_amount=F:chroma_msize_x=N:chroma_msize_y=N:chroma_amount=F`, `swapuv`, `colorlevels=rimin=F:gimin=F:bimin=F:aimin=F:rimax=F:gimax=F:bimax=F:aimax=F:romin=F:gomin=F:bomin=F:aomin=F:romax=F:gomax=F:bomax=F:aomax=F`, `chromakey=color=COLOR:similarity=F:blend=F:yuv=0|1` and `convolution=0m=...:1m=...:2m=...:3m=...:0rdiv=F:1rdiv=F:2rdiv=F:3rdiv=F:0bias=F:1bias=F:2bias=F:3bias=F`, `pad=w|width=EXPR:h|height=EXPR:x=EXPR:y=EXPR:color=COLOR:eval=init|frame`, `rotate=angle|a=EXPR:out_w|ow=EXPR:out_h|oh=EXPR:fillcolor|c=COLOR|none:bilinear=0|1`, `median=radius=N:planes=M:radiusV=N:percentile=F`, `fade=type|t=in|out:start_frame|s=N:nb_frames|n=N:alpha=0|1:start_time|st=DUR:duration|d=DUR:color|c=COLOR`, `gblur=sigma=F:steps=N:planes=M:sigmaV=F`, `lut|lutrgb|lutyuv=c0|y|r=EXPR:c1|u|g=EXPR:c2|v|b=EXPR:c3|a=EXPR`, `curves=preset=NAME:master|m=PTS:red|r=PTS:green|g=PTS:blue|b=PTS:all=PTS:interp=natural|pchip`, `colorcontrast=rc=F:gm=F:by=F:rcw=F:gmw=F:byw=F:pl=F`, `vibrance=intensity=F:rbal=F:gbal=F:bbal=F:rlum=F:glum=F:blum=F:alternate=0|1`, `colorize=hue=F:saturation=F:lightness=F:mix=F`, `huesaturation=hue=F:saturation=F:intensity=F:colors=FLAGS:strength=F:rw=F:gw=F:bw=F:lightness=0|1`, `colortemperature=temperature=N:mix=F:pl=F` and `selectivecolor=correction_method=absolute|relative:reds=CMYK:yellows=CMYK:greens=CMYK:cyans=CMYK:blues=CMYK:magentas=CMYK:whites=CMYK:neutrals=CMYK:blacks=CMYK`, `colorcorrect=rl=F:bl=F:rh=F:bh=F:saturation=F:analyze=manual|average|minmax|median` and `gradfun=strength=F:radius=N`, `deband=1thr=F:2thr=F:3thr=F:4thr=F:range=N:direction=F:blur=0|1:coupling=0|1`, `chromashift=cbh=N:cbv=N:crh=N:crv=N:edge=smear|wrap`, `rgbashift=rh=N:rv=N:gh=N:gv=N:bh=N:bv=N:ah=N:av=N:edge=smear|wrap` and `monochrome=cb=F:cr=F:size=F:high=F`, `pixelize=width|w=N:height|h=N:mode|m=avg|min|max:planes|p=N`, `exposure=exposure=F:black=F` and `geq=lum|cb|cr|a|r|g|b=EXPR:interpolation=nearest|bilinear`, `avgblur=sizeX=N:sizeY=N:planes=N`, `cas=strength=F:planes=N` and `dblur=angle=F:radius=F:planes=N`, `scroll=horizontal|h=F:vertical|v=F:hpos=F:vpos=F`, `removegrain=m0=N:m1=N:m2=N:m3=N` and `noise=all_seed=N:all_strength|alls=N:all_flags|allf=FLAGS:c0|c1|c2|c3_seed|strength|flags=...`, `bilateral=sigmaS=F:sigmaR=F:planes=N`, `fillborders=left=N:right=N:top=N:bottom=N:mode=smear|mirror|fixed|reflect|wrap|fade|margins:color=COLOR` and `lenscorrection=cx=F:cy=F:k1=F:k2=F:i=nearest|bilinear:fc=COLOR`, `swaprect=w=EXPR:h=EXPR:x1=EXPR:y1=EXPR:x2=EXPR:y2=EXPR`, `shuffleplanes=map0=N:map1=N:map2=N:map3=N` and `guided=radius=N:eps=F:mode=basic|fast:sub=N:guidance=off|on:planes=M`, `despill=type=green|blue:mix=F:expand=F:red=F:green=F:blue=F:brightness=F:alpha=0|1`, `yaepblur=radius|r=N:planes|p=N:sigma|s=N` and `hsvkey|hsvhold=hue=F:sat=F:val=F:similarity=F:blend=F`, `chromanr=thres=F:sizew=N:sizeh=N:stepw=N:steph=N:threy=F:threu=F:threv=F:distance=manhattan|euclidean`, `grayworld` and `il=luma_mode|chroma_mode|alpha_mode=none|interleave|deinterleave:luma_swap=0|1:chroma_swap=0|1:alpha_swap=0|1` (aliases `l`/`c`/`a` and `ls`/`cs`/`as`), `shear=shx=F:shy=F:fillcolor|c=COLOR|none:interp=nearest|bilinear`, `maskfun=low=N:high=N:planes=M:fill=N:sum=N` and `epx=n=2|3`, `backgroundkey=threshold=F:similarity=F:blend=F`, `lagfun=decay=F:planes=M`, `erosion|dilation=coordinates=M:threshold0=N:threshold1=N:threshold2=N:threshold3=N` and `deflate|inflate=threshold0=N:threshold1=N:threshold2=N:threshold3=N`, `shufflepixels=direction=forward|inverse:mode=horizontal|vertical|block:width|w=N:height|h=N:seed=N`, `floodfill=x=N:y=N:s0=-1..N:s1=N:s2=N:s3=N:d0=N:d1=N:d2=N:d3=N` and `deblock=filter=weak|strong:block=N:alpha=F:beta=F:gamma=F:delta=F:planes=M`, `tonemap=tonemap=none|linear|gamma|clip|reinhard|hable|mobius:param=F:desat=F:peak=F`, `normalize=blackpt=COLOR:whitept=COLOR:smoothing=N:independence=F:strength=F` and `nlmeans=s=F:p=N:pc=N:r=N:rc=N`, `xbr=n=N`, `premultiply=planes=M:inplace=0|1`, `unpremultiply=planes=M:inplace=0|1` and `premultiply_dynamic=planes=M:inplace=0|1` and `prewitt|sobel|roberts|kirsch|scharr=planes=M:scale=F:delta=F`, `hqx=n=2|3|4`, `field=type=top|bottom`, `tmix=frames=N:weights=W:scale=F:planes=M`, `greyedge=difford=0|1|2:minknorm=N:sigma=F`, `copy`/`null`, `dctdnoiz=sigma=F:overlap=N:expr=EXPR:n=3|4` and `pseudocolor=c0=EXPR:c1=EXPR:c2=EXPR:c3=EXPR:index=N:preset=NAME:opacity=F` and `fftfilt=dc_Y=N:dc_U=N:dc_V=N:weight_Y=EXPR:weight_U=EXPR:weight_V=EXPR:eval=init|frame`. `pad` accepts expression variables `in_w`/`iw`, `in_h`/`ih`, `out_w`/`ow`, `out_h`/`oh`, `x`, `y`, `a`, `sar`, `dar`, `hsub`, `vsub` with FFmpeg's centering fallback and chroma alignment; `rotate` evaluates angle expressions (variables `in_w`, `in_h`, `out_w`, `out_h`, `hsub`, `vsub`, `n`, `t`) with `rotw(EXPR)`/`roth(EXPR)` size helpers, bilinear or nearest sampling and `fillcolor=none`; `median` follows FFmpeg's radius clipping, `radiusV` and percentile histogram for 8–16-bit planar YUV/RGB and packed gray; `fade` evaluates frame-based (`start_frame`/`nb_frames`) and time-based (`start_time`/`duration`, using the Y4M frame rate) fades with optional alpha-only mode and fill color per picture (`filterVideoFrame` is frame 0). `gblur` applies FFmpeg's recursive Gaussian IIR blur with single-precision coefficients (per-plane mask, optional vertical `sigmaV`, `steps` 1–6); `lut`/`lutrgb`/`lutyuv` build per-component lookup tables from FFmpeg expressions (variables `w`, `h`, `val`, `maxval`, `minval`, `negval`, `clipval`; custom functions `gammaval` and `gammaval709`; studio-range limits for non-`yuvj` YUV, full range for `yuvj` and `RGB48LE`/`RGBA64LE`, and `255<<(depth-8)` default for other formats) and look up every component, with `lutrgb` limited to RGB and `lutyuv` limited to YUV; `curves` builds natural cubic spline or PCHIP tables from `x/y` point lists (presets, `all`, `master` composition and `interp`), rejecting the external `psfile`/`plot` options in the restricted build; `colorcontrast` adjusts the RC/GM/BY color-difference axes with configurable weights and optional lightness preservation; `vibrance` boosts saturation using per-channel balance, luma coefficients and `alternate` mode; and `colorize` converts its HSL parameters to a constant YUV color and mixes the target Y into the source Y plane; `huesaturation` builds FP32 rotation/saturation matrices with optional lightness-preserving shear (`colors` accepts flag names like `r+g` or 0–63 and `strength=100` with all colors uses the full-pixel path); `colortemperature` converts Kelvin temperature to RGB gains with `logf`/`powf` and mixes them with optional lightness preservation; and `selectivecolor` applies Photoshop-style CMYK adjustments to red/yellow/green/cyan/blue/magenta/white/neutral/black ranges in absolute or relative mode (rejecting the external `psfile` option); `colorcorrect` adjusts U/V from luma using separate shadow/highlight red-blue offsets, saturation and an optional manual/average/minmax/median analysis pass; and `gradfun` applies FFmpeg's 8-bit gradient debanding with `strength`/`radius`, a 2r×2r box blur and an 8×8 dither table; `deband` averages the four reference samples around each pixel using a pseudorandom direction/range offset and per-plane thresholds with optional blur/coupling mode; `chromashift` shifts the U/V planes (leaving an alpha plane zero as upstream does) and `rgbashift` shifts the planar G/B/R(/A) planes with smear or wrap edges (preserving upstream's alpha-wrap row-index behaviour); and `monochrome` modulates luma by a soft chroma-spot envelope and clears U/V to neutral; `pixelize` fills each block with its average, minimum or maximum and honors the plane mask; `exposure` applies `(value-black)*scale` with `scale=1/|exp2f(-exposure)-black|` (using `1/1024` when zero) on GBRPF32/GBRAPF32 while copying alpha; and `geq` evaluates per-plane expressions with variables `X`/`Y`/`W`/`H`/`N`/`SW`/`SH`/`T` and nearest or bilinear pixel/integration functions (`p`, `lum`, `cb`, `cr`, `g`, `b`, `r`, `alpha`, `psum`, `lumsum`, `cbsum`, `crsum`, `gsum`, `bsum`, `rsum`, `alphasum`), defaulting missing chroma expressions to luma and missing RGB channels to `g(X,Y)`/`b(X,Y)`/`r(X,Y)`; `avgblur` performs an edge-replicated separable box blur with `sizeX`/`sizeY` clamped to chroma plane half-sizes; `cas` applies contrast-adaptive sharpening using the 3×3 neighborhood extrema and strength 0–1; and `dblur` applies the recursive directional IIR blur with `angle`/`radius` (including the float format path); `scroll` rotates each plane by the fractional initial offsets plus per-frame speed (matching FFmpeg's `fmodf`/int truncation); `removegrain` implements all 25 neighborhood modes including the odd/even row-skip modes; and `noise` adds per-component deterministic byte noise from AVLFG with uniform/Gaussian, pattern, averaged and temporal flags, carrying generator and shift state across frames; `bilateral` applies the separable bilateral smoother with the upstream `range_table` and plane mask; `fillborders` fills the left/right/top/bottom borders with smear, mirror, fixed, reflect, wrap, fade or margins modes; and `lenscorrection` remaps pixels with the quadratic distortion table, nearest/bilinear sampling and fill color; `swaprect` evaluates its rectangle expressions per frame (`w`, `h`, `a`, `n`, `t`, `sar`, `dar`) and swaps the two clipped rectangles row by row; `shuffleplanes` reorders or duplicates planes according to `map0`–`map3`; and `guided` runs the basic/fast guided self-filter with the box radius, epsilon, subsampling and plane mask; `despill` removes green/blue spill from packed RGBA pixels with configurable mix/expand/scales/brightness and optional alpha update; `yaepblur` applies the edge-preserving local-statistics blur using summed-area tables with injected radius clamp; and `hsvkey`/`hsvhold` compute the HSV distance to key pixels, writing alpha for `hsvkey` or desaturating chroma for `hsvhold`. `chromanr` averages chroma from a window/step grid whose luma and chroma distances stay below the thresholds (Manhattan or Euclidean, with optional per-component `threy`/`threu`/`threv` limits); `grayworld` converts `gbrpf32le`/`gbrapf32le` pixels to Lab, subtracts the mean a/b chroma and converts back while copying alpha; `il` reorders luma, chroma and alpha rows for field interleave/deinterleave or swaps according to `luma_mode`/`chroma_mode`/`alpha_mode` and swap flags; `shear` applies the horizontal/vertical shear transform with nearest or bilinear sampling and optional background fill (default black, `none` disables filling, `c` aliases `fillcolor`); `maskfun` thresholds selected planes (`low`/`high` to 0/max) or outputs a uniform fill frame when the selected-plane sum reaches `sum`; and `epx` scales 8-bit packed RGBA/BGRA/ARGB/ABGR pixels by 2 or 3 using the EPX neighbor rules; `backgroundkey` compares each pixel against a stored background frame, writes distance-based alpha and updates the background when the frame difference exceeds `threshold`; `lagfun` updates selected planes with `max(src, old*decay)` while carrying float state across frames; `erosion`/`dilation` apply masked 8-neighbor min/max with per-plane thresholds and coordinate bitmasks; and `deflate`/`inflate` clamp the 8-neighbor average to the center within the threshold window; `shufflepixels` permutes pixels/rows/blocks using a seeded AVLFG map (horizontal, vertical or block mode, forward or inverse direction); `floodfill` replaces the connected same-color region at `x`/`y` with `d0`–`d3` (source values `s0`–`s3`, with `-1` picking the seed pixel); and `deblock` applies weak or strong block-boundary deblocking on the selected planes with scaled `alpha`/`beta`/`gamma`/`delta` thresholds; `tonemap` maps linear-light GBRPF32/GBRAPF32 RGB values through the selected algorithm with RGB-coefficient desaturation and a 10.0 default peak; `normalize` stretches per-channel ranges with rolling histories controlled by `smoothing`, `independence` and `strength` and black/white output points for packed RGB 8/16-bit and planar GBR/GBRA formats; and `nlmeans` applies the non-local means denoiser with optional patch/research overrides on 8-bit planar YUV (no alpha), GBRP and packed gray; `xbr` applies the 2×/3×/4× xBR depixelization scaler on `bgr0` pixels (YUV color-distance table, four-direction blend passes and clamped neighbors); `premultiply`/`unpremultiply` multiply or divide selected planes by the frame alpha plane in place (with luma/chroma range handling for `yuva444p` and straight scaling for `gbrap`/`gbrapf32le`, always copying alpha); and `premultiply_dynamic` leaves untagged raw frames unchanged because no alpha-mode metadata is carried; `prewitt`/`sobel`/`roberts`/`kirsch`/`scharr` apply 3x3 mirrored-border edge kernels with per-plane `planes` mask, `scale` (default 1) and `delta`, computing gradient magnitude or Kirsch's maximum directional response and clipping to the format maximum for 8–16-bit planar formats. `hue` and `vignette` expressions use the FFmpeg expression syntax (`hue` sees `n`, `pts`, `r`, `t`, `tb`; `vignette` sees `w`, `h`, `n`, `pts`, `r`, `t`, `tb`; the single-frame path supplies zero time variables, and the Y4M path evaluates per picture and keeps the vignette dither state across pictures). `vignette` supports 8-bit planar YUV, gray8 and rgb24/bgr24; `colorbalance`, `colorchannelmixer` and `colorkey` operate on packed RGB/RGBA layouts and are available through `filterVideoFrame`; `drawbox`, `drawgrid` and `unsharp` accept 8-bit planar YUV (411/410/440/422/420/444), `edgedetect` accepts gray8 and gbrp, `drawbox`/`drawgrid` evaluate FFmpeg geometry expressions (`dar`, `hsub`, `vsub`, `in_h`/`ih`, `in_w`/`iw`, `sar`, `x`, `y`, `h`, `w`, `t`, `max`) with X11/hex/`invert` colors (`drawbox` default thickness 3, `drawgrid` 1), `edgedetect` defaults to `high=50/255` and `low=20/255`, and `unsharp` requires odd 3–63 matrix sizes and amounts in [-2, 5] and rejects `opencl=1`; `swapuv` swaps the U/V planes of planar YUV formats, `colorlevels` applies packed RGB/RGBA 8/16-bit per-component input/output levels (negative input points auto-scale), `chromakey` keys RGB or `yuv=1` colors on yuva420p/yuva422p/yuva444p (similarity 0.01–1, blend 0–1), and `convolution` applies per-plane 3×3/5×5 matrices with rdiv/bias to 8-bit planar YUV, gbrp/gbrap and gray8. Output keeps the source pixel format and frame rate; crop, transpose, hqx and field may change the output dimensions and must produce valid frame dimensions. CLI: `moonrun "$cli" -- y4m-filter INPUT.y4m OUTPUT.y4m FILTERS`.
- **`filterVideoFrame(input, { width, height, pixelFormat = "yuv420p", filters })`** applies the same chain to one tightly packed raw frame and returns `{ info, data }`; `info` reports the output `width`, `height`, `pixel_format`, `filters` and byte count. Supported layouts cover planar YUV/alpha up to 16-bit (`yuv420p`, `yuva420p`, `yuv444p10le`, ...), packed and planar gray, packed RGB/alpha (`rgb24`, `rgba`, `rgb48le`, ...), planar RGB (`gbrp`/`gbrap` 8–16-bit and float variants) and `pal8` for geometry-only chains. `lumakey` needs a planar YUVA format; `hue` needs planar YUV at 8 or 10 bits; `vignette` accepts 8-bit planar YUV (411/410/440/422/420/444), gray8, rgb24 and bgr24; `colorbalance` accepts 8-bit packed RGB/RGBA variants (including RGB0/BGR0/0RGB/0BGR); `colorchannelmixer` accepts packed RGB 8/16-bit (RGB24/BGR24/RGBA/BGRA/ARGB/ABGR/RGB0/BGR0/0RGB/0BGR/RGB48/BGR48/RGBA64/BGRA64); `colorkey` accepts 8-bit ARGB/RGBA/ABGR/BGRA and parses X11 names (except random/bikeshed), `#`/`0x` hex and `@alpha` color suffixes; `drawbox` and `drawgrid` accept 8-bit planar YUV (411/410/440/422/420/444) with expression options and X11/`#`/`0x`/`@alpha`/`invert` colors, `edgedetect` accepts gray8 (`wires`) and gbrp/gray8 (`colormix`) with thresholds in [0, 1], and `unsharp` accepts 8-bit planar YUV with odd 3–63 matrix sizes and amounts in [-2, 5], rejecting `opencl=1`; `swapuv` swaps U/V planes of planar YUV layouts, `colorlevels` accepts packed RGB/RGBA 8/16-bit (`rgb24`, `bgr24`, `rgba`, `bgra`, `argb`, `abgr`, `rgb0`, `bgr0`, `0rgb`, `0bgr`, `rgb48le`, `bgr48le`, `rgba64le`, `bgra64le`), `chromakey` accepts yuva420p/yuva422p/yuva444p, and `convolution` accepts 8-bit planar YUV, gbrp/gbrap and gray8 with per-plane 3×3/5×5 matrices; `pad` accepts non-float planar and packed layouts up to 16-bit; `rotate` accepts 8–16-bit planar YUV/RGB and 8-bit packed RGB/gray; `median` accepts 8–16-bit planar YUV/RGB and packed gray; and `fade` accepts 8–16-bit planar YUV (including alpha), 8-bit planar RGB and 8-bit packed RGB24/BGR24/RGBA/BGRA/ARGB/ABGR; `gblur` accepts 8–16-bit planar YUV/YUVA (8-bit `yuvj` variants included), planar GBR/GBRA and packed gray, while `lut`/`lutrgb`/`lutyuv` accept the FFmpeg LUT format lists (planar YUV/YUVA 8–16-bit, packed and planar RGB with `lutrgb`, gray with `lut`); `curves`, `colorcontrast` and `vibrance` accept the shared RGB set (packed RGB/RGBA/0RGB/RGB0/BGR 8/16-bit and planar GBR/GBRA integer depths), and `colorize` accepts planar YUV/YUVA 8–16-bit (including 8-bit `yuvj`); `huesaturation` and `selectivecolor` accept packed RGB/RGBA/0RGB/RGB0/BGR 8/16-bit only; `colortemperature` accepts the shared RGB set (packed and planar integer GBR/GBRA, float formats excluded); `colorcorrect` accepts the planar YUV/YUVA list from `vf_colorcorrect.c` at 8–16-bit (including 8-bit `yuvj` and `yuva` 420/422/444 up to 16-bit, excluding `yuv410p`); and `gradfun` accepts only 8-bit `yuv410p`/`yuv420p`/`yuv422p`/`yuv444p`/`yuv411p`/`yuv440p`, `gray` and `gbrp`, leaving planes with `min(width, height) <= 2 * radius` unchanged; `deband` accepts 8–16-bit planar YUV/YUVA and GBR/GBRA plus packed gray from `vf_deband.c` (with `coupling=1` restricted to 4:4:4/planar RGB and GBRA only at 8/16-bit); `chromashift` accepts the planar YUV/YUVA list from `vf_chromashift.c`; `rgbashift` accepts planar GBR at 8/9/10/12/14/16-bit and GBRA at 8/10/12/16-bit; and `monochrome` accepts planar YUV/YUVA 8–16-bit (8-bit `yuvj` without alpha); `pixelize` accepts packed gray 8–16-bit, planar YUV/YUVA 8–16-bit (including 8-bit `yuvj` without alpha) and planar GBR/GBRA integer formats from `vf_pixelize.c`; `exposure` accepts only `gbrpf32le` and `gbrapf32le` (rejecting big-endian); and `geq` accepts the wider planar YUV/YUVA, gray (including `grayf32le`), planar GBR/GBRA and `gbrpf32le`/`gbrapf32le` lists from `vf_geq.c`, with YCbCr and RGB expression modes validated separately; `avgblur` and `cas` accept the shared 8–16-bit planar YUV/YUVA, GBR/GBRA and packed gray sets from their upstream tables (excluding float formats and 8-bit `yuvj` alpha/410 combinations); and `dblur` accepts the same integer sets plus `grayf32le`, `gbrpf32le` and `gbrapf32le` (rejecting big-endian variants); `scroll` accepts the same planar YUV/YUVA 8–16-bit, GBR/GBRA and packed gray sets as `avgblur`; `removegrain` accepts only 8-bit packed gray, planar YUV/YUVA and GBR/GBRA; and `noise` accepts only planar multi-plane formats whose component depth is a multiple of 8 (8/16-bit and f32 planar YUV/YUVA/GBR/GBRA, rejecting packed gray and 9/10/12/14-bit formats); and `bilateral`, `fillborders` and `lenscorrection` accept the shared non-float planar YUV/YUVA, GBR/GBRA and packed gray 8–16-bit sets from their upstream tables (rejecting big-endian), with `bilateral` excluding 12-bit alpha; `swaprect` accepts all non-paletted restricted layouts, `shuffleplanes` validates all four map entries against the plane count and chroma layout, and `guided` accepts the same non-float planar YUV/YUVA, GBR/GBRA and packed gray sets as `bilateral` (rejecting `guidance=on` because the limited chain has one input); `despill` accepts only 8-bit packed `rgba`/`bgra`/`argb`/`abgr`; `yaepblur` accepts the same non-float planar YUV/YUVA, GBR/GBRA and packed gray sets as `fillborders`; and `hsvkey` accepts planar YUVA 420/422/444 at 8/9/10/12/16-bit while `hsvhold` accepts planar YUV/YUVA 420/422/444 at 8/9/10/12/14/16-bit (rejecting `yuvj` full-range and big-endian variants); `chromanr` accepts 8–16-bit planar YUV/YUVA layouts from `vf_chromanr.c` (8-bit `yuvj` without alpha; rejecting `410`, float and big-endian variants) while `grayworld` accepts only `gbrpf32le`/`gbrapf32le`; and `il` accepts every non-paletted restricted layout; `shear` accepts the non-float 8–16-bit planar YUV/YUVA, GBR/GBRA and packed-gray set from `vf_shear.c`; `maskfun` accepts the planar YUV/YUVA, GBR/GBRA and packed-gray 8–16-bit set from `vf_maskfun.c` (rejecting 12-bit alpha, float and big-endian formats); and `epx` accepts only 8-bit packed `rgba`/`bgra`/`argb`/`abgr` and may change the output dimensions; `backgroundkey` accepts alpha-capable planar YUV/YUVA and GBR/GBRA 8/9/10/12/16-bit layouts from `vf_backgroundkey.c` (12-bit alpha only 4:2:2/4:4:4; rejecting non-alpha, 14-bit, float and big-endian formats); `lagfun` accepts planar gray/YUV/GBR 8–16-bit formats plus `grayf32le`/`gbrpf32le`/`gbrapf32le` (excluding integer alpha and big-endian floats); and `erosion`/`dilation`/`deflate`/`inflate` share the 8–16-bit planar YUV/YUVA, GBR/GBRA and packed-gray validation set (including 12-bit alpha for 4:2:2/4:4:4; rejecting float and big-endian formats); `shufflepixels` and `floodfill` accept the planar 4:4:4 YUV/YUVA, GBR/GBRA and packed-gray set from their upstream tables (no `yuvj`, excluding 12-bit alpha, 12-bit gray, float and big-endian variants); and `deblock` accepts the non-float 8–16-bit planar YUV/YUVA (including 8-bit `yuvj`), GBR/GBRA and packed-gray set, with 12-bit alpha limited to 4:2:2/4:4:4; `tonemap` accepts only `gbrpf32le` and `gbrapf32le` (rejecting big-endian and non-float formats); `normalize` accepts the packed RGB/RGBA/0RGB/RGB0/BGR 8/16-bit list plus planar GBRP/GBRAP 8/9/10/12/14/16-bit from `vf_normalize.c` (rejecting float and big-endian variants); and `nlmeans` accepts 8-bit planar YUV 4:1:0/4:1:1/4:2:0/4:2:2/4:4:0/4:4:4 (including `yuvj` full range), GBRP and packed gray only; `xbr` accepts only `bgr0` (AV_PIX_FMT_0RGB32 on little-endian) and scales dimensions by 2/3/4; `premultiply`/`unpremultiply` accept the inplace alpha list `yuva444p` 8/9/10/12/16-bit, `gbrap` 8/10/12/16-bit and `gbrapf32le` with `inplace=1` required in the single-input chain (`premultiply_dynamic` accepts the same formats and passes raw untagged frames through unchanged); `prewitt`/`sobel`/`roberts`/`kirsch`/`scharr` accept the `vf_convolution.c` 8–16-bit planar YUV/YUVA, GBR/GBRA and packed-gray lists (rejecting packed RGB, float and big-endian formats; including 8-bit `yuvj` without alpha and the upstream alpha/12-bit depth restrictions); `hqx` scales 8-bit packed BGRA (`rgb32`) frames by 2, 3 or 4 with the hq2x/hq3x/hq4x pattern tables, YUV-difference thresholds and packed 16-bit interpolation; `field` extracts the top or bottom field (output height half the input, every second row copied, rejecting bottom fields whose chroma plane lacks a complete field); `tmix` averages the most recent `frames` frames with optional per-frame `weights`, `scale` and `planes` mask, using the uniform-weight running-sum fast path or lrintf-rounded weighted mixing while carrying the frame window across pictures, and rejects big-endian and indexed formats; `greyedge` estimates scene illumination on `gbrp` with Gaussian derivatives (`difford` 0–2, `minknorm` 0–20 and `sigma`) and applies the normalized diagonal correction; `copy` and `null` leave the frame unchanged and accept all layouts (including indexed frames); `dctdnoiz` applies 8×8 or 16×16 2D DCT denoising on `rgb24`/`bgr24`/`gbrp` with `sigma` thresholding or a `c` coefficient expression, `overlap` (default block-1) and overlapping-block averaging; `pseudocolor` builds per-component lookup tables (expression variables `w`, `h`, `val`, `ymin`/`umin`/`vmin`/`amin`/`ymax`/`umax`/`vmax`/`amax`, or named presets with polynomial/curve/fill ranges and BT.709 RGB/YUV conversion), applies the selected `index` plane to each plane with luma/chroma subsampling mapping and lerps with `opacity`, supporting 8–16-bit planar YUV/YUVA, GBR/GBRA and packed gray. `fftfilt` transforms each plane with a horizontal and vertical RDFT (lengths rounded up to a power of two, `copy_rev` mirror extension), multiplies the spectrum by the evaluated weight expression (variables `X`/`Y`/`W`/`H`/`N`/`WS`/`HS` and `weight_Y`/`weight_U`/`weight_V` callbacks) plus the `dc_*` gain, and supports 8–16-bit packed gray and planar YUV/YUVJ 4:2:0/4:2:2/4:4:4. Invalid chains, unsupported formats, wrong frame sizes and out-of-range options raise `FILTER_ERROR`. CLI: `moonrun "$cli" -- filter-video-frame PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT.raw FILTERS`.
- **`ivfDecode(input)`** reads an IVF file and returns `{ info, frames }`. `info` has `format: "ivf"`, `fourcc` (`VP80`, `VP90`, `AV01`, or the four bytes as text), `codec` (`vp8`, `vp9`, `av1` or empty when the fourcc is unknown), `width`, `height`, `time_base_num`, `time_base_den`, `frame_count`, `pts` (integer presentation timestamps in the stream time base) and `duration_seconds` when the stream exposes it. `frames` contains the raw coded packet bytes; no video codec decoding is performed.
- **`ivfEncode(frames, { codec, width, height, timeBaseNum = 1, timeBaseDen = 30 })`** writes an IVF file. `codec` is `vp8`, `vp9` or `av1` (which selects the fourcc); `frames` is a non-empty array of coded packets, either `Uint8Array`/`ArrayBuffer` values (PTS defaults to the zero-based index) or `{ data, pts }` objects with a safe-integer PTS. Width and height are 1..65535; the time base values are positive 32-bit integers. Packet bytes are written unchanged. This is a container muxer, not an encoder.
- **`ivfToWebm(input)`** stream-copies a VP8 or VP9 IVF file into a WebM document with one video track (`V_VP8`/`V_VP9`). Packets are copied unchanged, timestamps are converted from the IVF time base to milliseconds, keyframe flags come from the VP8 frame tag or the VP9 uncompressed header, DefaultDuration records one IVF time-base tick and the EBML DocType is `webm`. AV1, unknown fourcc, empty and invalid IVF inputs raise `ENCODE_ERROR`. FFmpeg identifies the result as `matroska,webm` with the matching codec/profile/dimensions/fps and decodes it byte-identically to the source IVF (`vp9` Profile 0 yuv420p, `vp8` yuv420p and `vp9` Profile 1 yuv444p samples); `probe` reports codec, dimensions, pix_fmt, r_frame_rate and duration. The writer emits a SeekHead and Cues points for the VP8/VP9 keyframes (cluster-relative positions). CLI: `moonrun "$cli" -- ivf-to-webm coded.ivf coded.webm`.
- **`webmToIvf(input)`** extracts the first VP8/VP9 (`V_VP8`/`V_VP9`) video track of a Matroska/WebM file into an IVF file. Packets are copied in block order; the IVF time base is derived from the track DefaultDuration when every PTS is an exact multiple, otherwise from the segment TimestampScale, and PTS are converted accordingly. On our IVF-to-WebM outputs it reproduces the original IVF file byte-for-byte (VP9 Profile 0, VP8 and VP9 Profile 1 yuv444p fixtures), and an FFmpeg-muxed Matroska VP9 file extracts to an IVF that decodes identically to the source stream. Files without a VP8/VP9 track, junk/truncated input and invalid timestamps raise `ENCODE_ERROR`. CLI: `moonrun "$cli" -- webm-to-ivf coded.webm extracted.ivf`.
- **`decodeMjpegFrames(input)`** decodes every JPEG picture of a concatenated MJPEG stream in one pass and returns `{ info, frames }`; `info` is `{ format: "mjpeg", codec: "mjpeg", width, height, pixel_format, frame_count }` and each frame holds the same concatenated decoder planes (or packed pixels) as `decode` for a single JPEG. Pictures are split at SOI/marker boundaries like the MJPEG parser and decoded through the stateful restricted MJPEG decoder; width, height and pixel format must stay constant. Verified byte-for-byte against FFmpeg N-78313 for 4-frame 64x48 `yuvj420p`, `yuvj422p` and `yuvj444p` streams (CLI concatenated frames equal the FFmpeg `-cpuflags 0 -vsync 0 -f rawvideo` reference). CLI: `mjpeg-decode-frames INPUT.mjpeg PREFIX` writes `PREFIX.N.raw`.
- **`decodeTiffPages(input)`** decodes every page of a multi-page TIFF along its IFD chain and returns `{ info, frames }`; `info` is `{ format: "tiff", page_count, pages: [{ width, height, pixel_format }, ...] }` and `frames[i]` uses the same raw pixel layout as `decode` for a single TIFF (indexed formats append their palette). Pages may differ in dimensions and pixel format; next-IFD offsets must strictly increase, and malformed chains, tiled/DNG/unsupported variants and more than 4096 pages raise `DECODE_ERROR`. FFmpeg N-78313 decodes only the first page of a multi-page TIFF; that page matches FFmpeg byte-for-byte, and each further page matches FFmpeg decoding the page as a standalone single-page TIFF. CLI: `tiff-decode-pages INPUT.tif PREFIX` writes `PREFIX.N.raw`.
- **`image2Split(input, { codec = "auto" } = {})`** splits an image2pipe stream (concatenated PNG, MJPEG or DPX pictures) into `{ info, frames }`, where `info` is `{ format: "image2pipe", codec, frame_count }` and `frames` holds each image's original encoded bytes. `codec` may be `png`, `mjpeg` or `dpx`; the default `auto` sniffs the first picture. No pixel conversion or image encoding is performed. The CLI command `image2-split auto|png|mjpeg|dpx INPUT PREFIX` writes `PREFIX.N.img` and prints the same info JSON.

```js
const { info, frames } = ffmpeg.y4mDecode(await readFile("input.y4m"));
const sameY4m = ffmpeg.y4mEncode(frames, {
  width: info.width, height: info.height, pixelFormat: info.pixel_format,
  frameRateNum: info.frame_rate_num, frameRateDen: info.frame_rate_den,
});
const filteredY4m = ffmpeg.y4mFilter(await readFile("input.y4m"), "crop=320:240:0:0,hflip,hue=h=90:s=1.2");
await writeFile("filtered.y4m", filteredY4m.data);
const filteredFrame = ffmpeg.filterVideoFrame(await readFile("frame.yuv"), {
  width: 32, height: 24, pixelFormat: "yuv420p", filters: "negate,limiter=min=16:max=235",
});
await writeFile("filtered.raw", filteredFrame.data);
const { info: pipeInfo, frames: images } = ffmpeg.image2Split(await readFile("images.pngpipe"));
const mjpeg = ffmpeg.decodeMjpegFrames(await readFile("clip.mjpeg"));
const tiffPages = ffmpeg.decodeTiffPages(await readFile("scan.tif"));
const { info: ivfInfo, frames: packets } = ffmpeg.ivfDecode(await readFile("coded.ivf"));
const rebuilt = ffmpeg.ivfEncode(packets.map((data, i) => ({ data, pts: ivfInfo.pts[i] })), {
  codec: ivfInfo.codec, width: ivfInfo.width, height: ivfInfo.height,
  timeBaseNum: ivfInfo.time_base_num, timeBaseDen: ivfInfo.time_base_den,
});
const webm = ffmpeg.ivfToWebm(await readFile("coded.ivf"));
await writeFile("coded.webm", webm);
const extracted = ffmpeg.webmToIvf(webm);
await writeFile("extracted.ivf", extracted);
```

Use `moonrun "$cli" -- to-wav16 input.wav output.wav` for the same conversion as `toWav16(input)`. The input is 8-, 16-, 24- or 32-bit integer PCM WAV. The output keeps the original sample rate and channel count and stores signed 16-bit little-endian PCM. For example, `await writeFile("output.wav", ffmpeg.toWav16(await readFile("input.wav")).data)`.

Use `wavToSbc(input, { msbc: true })` or `moonrun "$cli" -- wav-to-msbc input.wav output.sbc` for mono 16 kHz mSBC. The mSBC profile uses fixed encoder settings. The `bitRate`, `maxDelay` and `bitpool` options configure regular SBC.

## File tools

- **`convertSubtitles(input, { from, to })`** reads UTF-8 SubRip (`srt`) or WebVTT (`vtt`) and writes UTF-8 in the selected format. It converts text and timing. Format-specific styling, cue settings and metadata may be lost on conversion.
- **`faststart(input)`** places the movie metadata box before media data in a supported MP4/ISO BMFF file and adjusts chunk offsets. It operates on container bytes without re-encoding media. Use a separate output file. Use a non-fragmented file with a single movie metadata box after its media data. An already optimized file raises an error.
- **`extractCover(input)`** extracts embedded cover artwork and returns `{ info, data }`: `info` is `{ format, mime, bytes }`, where `format` is `matroska` (first `Attachments/AttachedFile` whose MIME starts with `image/`), `mp4` (`moov/udta/meta/ilst/covr` data types 13/14 for JPEG/PNG) or `flac` (native FLAC `PICTURE` metadata block), and `data` holds the raw image bytes. Files without artwork, malformed containers and unsupported inputs raise `COVER_ERROR`. CLI: `moonrun "$cli" -- extract-cover INPUT OUTPUT` writes the image bytes and prints the same JSON info.
- **`compressZlib(input)`** writes an RFC 1950 zlib stream from arbitrary bytes.
- **`decompressZlib(input, { maxOutputBytes })`** restores bytes from a zlib stream. Choose a positive byte limit appropriate for the data you expect. Invalid streams and expansions exceeding the limit raise errors.

```js
const captions = await readFile("captions.srt");
await writeFile("captions.vtt", ffmpeg.convertSubtitles(captions, { from: "srt", to: "vtt" }));
await writeFile("progressive.mp4", ffmpeg.faststart(await readFile("input.mp4")));
const cover = ffmpeg.extractCover(await readFile("track.mkv"));
await writeFile("cover.jpg", cover.data);
const compressed = ffmpeg.compressZlib(captions);
const restored = ffmpeg.decompressZlib(compressed, { maxOutputBytes: 1_048_576 });
```

### Audio filter chains

- **`wavFilter(input, filters, { sidechains = [] } = {})`** applies a comma-separated audio filter chain to an 8/16/24/32-bit integer PCM WAV and returns `{ info, data }`; `info` reports `format: "wav"`, `sample_rate`, `channels`, `bits_per_sample`, `frames` and the applied `filters`. The output WAV keeps the input rate and bit depth (channel count may change for `virtualbass`, `pan`, `channelmap`, `dialoguenhance`, `surround` and `aeval`; `atempo` and `firequalizer` may change the output frame count; `asetrate`, `aresample`, `aformat` and dynamic `loudnorm` may change the sample rate, and dynamic `loudnorm` emits 192 kHz). Chains ending in `channelsplit` or `acrossover` produce multiple WAVs and return `{ info, outputs }` instead of `{ info, data }`; `info.outputs` lists the output names and CLI writes `OUTPUT_NAME.wav` next to the requested output path. `arnndn` reads its model text from the sidechain input rather than a `model` option. Supported filters: `volume=EXPR[:precision=fixed|float|double]` (factor or `dB` suffix), `atrim` (`start`/`start_sample`, `end`/`end_sample`/`duration`), `adelay=ms|ms|...[:all=1]` (`S`/`ms`/`s` units), `apad` (`pad_len`/`whole_len`/`pad_dur`/`whole_dur`), `areverse`, `aloop` (`loop`/`size`/`start`), `afade` (`type`/`t`, `start_sample`/`ss`, `nb_samples`/`ns`, `start_time`/`st`, `duration`/`d`, `curve`/`c`, `silence`, `unity`), `aecho` (`in_gain`/`out_gain`/`delays`/`decays`), `dcshift` (`shift`/`limitergain`), `asoftclip` (`type`/`threshold`/`output`/`param`/`oversample`), `tremolo`/`vibrato` (`f`/`d`), `extrastereo` (`m`/`c`, stereo only), `stereowiden` (`delay`/`feedback`/`crossfeed`/`drymix`, stereo only), `lowpass`, `highpass`, `equalizer`, `bass`, `treble`, `lowshelf`, `highshelf`, `tiltshelf`, `bandpass`, `bandreject`, `allpass`, `biquad` (options `f`/`frequency`, `w`/`width`, `width_type`/`t` with `h`/`o`/`q`/`s`/`k`, `g`/`gain` where applicable, `p`/`poles`, `o`/`order` for allpass, `csg` for bandpass, `m`/`mix`, `n`/`normalize`, `a`/`transform` with `di`/`dii`/`tdi`/`tdii`/`latt`/`svf`/`zdf`, `r`/`precision` with `auto`/`s16`/`s32`/`f32`/`f64`, `blocksize`/`b`, and raw `a0`/`a1`/`a2`/`b0`/`b1`/`b2` for `biquad`; auto precision follows the chain input format), `acompressor`/`agate` (`level_in`, `threshold` linear or `dB`, `ratio`, `attack`, `release`, `makeup`, `knee`, `mode`, `detection`, `link`, `level_sc`, `mix`/`range`), `alimiter` (`level_in`, `level_out`, `limit`, `attack`, `release`, `asc`, `asc_level`, `level`, `latency`), `silenceremove` (`start_periods`, `start_duration`, `start_threshold`, `start_silence`, `start_mode`, `stop_periods`, `stop_duration`, `stop_threshold`, `stop_silence`, `stop_mode`, `detection`, `window`, `timestamp`), `compand` (`attacks`, `decays`, `points`, `soft-knee`, `gain`, `volume`, `delay`), `mcompand` (upstream band syntax with `;` in place of argument commas, `|` between bands, or `args=...`), `dynaudnorm` (`framelen`, `gausssize`, `peak`, `maxgain`, `targetrms`, `coupling`, `correctdc`, `altboundary`, `compress`, `threshold`, `overlap`), `speechnorm` (`peak`, `expansion`, `compression`, `threshold`, `raise_amount`, `fall`, `invert`, `link`, `rms`), `crystalizer` (`i`, `c`), `acontrast` (`contrast`), `adenorm` (`level`, `type`), `aderivative`, `aintegral`, `earwax` (stereo), `virtualbass` (`cutoff`, `strength`, stereo to 2.1), `compensationdelay` (`mm`, `cm`, `m`, `dry`, `wet`, `temp`), `acrusher` (`level_in`, `level_out`, `bits`, `mix`, `mode`, `dc`, `aa`, `samples`, `lfo`, `lforange`, `lforate`), `atilt` (`freq`, `slope`, `width`, `order`, `level`), `aemphasis` (`level_in`, `level_out`, `mode`, `type`), `adecorrelate` (`stages`, `seed`), `asupercut`/`asubcut`/`asuperpass`/`asuperstop` (`cutoff`/`centerf`, `order`, `level`, `qfactor`), `apulsator` (`level_in`, `level_out`, `mode`, `amount`, `offset_l`, `offset_r`, `width`, `timing`, `bpm`/`ms`/`hz`, stereo), `asubboost` (`dry`, `wet`, `boost`, `decay`, `feedback`, `cutoff`, `slope`, `delay`, `channels=all`), `aexciter` (`level_in`, `level_out`, `amount`, `drive`, `blend`, `freq`, `ceil`, `listen`), `afreqshift`/`aphaseshift` (`shift`, `level`, `order`), `adynamicsmooth` (`sensitivity`, `basefreq`), `adynamicequalizer` (`threshold`, `dfrequency`, `dqfactor`, `tfrequency`, `tqfactor`, `attack`, `release`, `ratio`, `makeup`, `range`, `mode`, `dftype`, `tftype`, `auto`, `precision`), `chorus` (`in_gain`, `out_gain`, `delays`/`decays`/`speeds`/`depths` lists), `flanger` (`delay`, `depth`, `regen`, `width`, `speed`, `shape`, `phase`, `interp`), `aphaser` (`in_gain`, `out_gain`, `delay`, `decay`, `speed`, `type`), `haas` (stereo only; `level_in`, `level_out`, `side_gain`, `middle_source`, `middle_phase`, `left_*`/`right_*` delay/balance/gain/phase), `stereotools` (stereo only; all 11 modes, `bmode_in`/`bmode_out`, levels, balances, side/middle base, delay, sclevel, phase, softclip, mute and phase flags), `crossfeed` (stereo only; `strength`, `range`, `slope`, `level_in`, `level_out`, `block_size=0`), `deesser` (`i`/`m`/`f`/`s`), `afwtdn` (`sigma`, `levels`, `wavet`, `percent`, `profile`, `adaptive`, `samples`, `softness`), `anlmdn` (`strength`, `patch`, `research`, `output`, `smooth`; `patch`/`research` durations), `anequalizer` (`params=`/bare bands `c<channel> f=<hz> w=<hz> g=<db> [t=<type>]`), `aiir` (`zeros`/`poles`/`gains`, `dry`/`wet`/`mix`, `format`, `process`, `precision`, `normalize`), `hdcd` (`process_stereo`, `cdt_ms`, `force_pe`, `analyze_mode`, `bits_per_sample`; 16/32-bit input), `pan` (output layout followed by `|` channel assignments, `<` normalization), `channelmap` (`map` or `channel_layout`), `adrc` (`transfer`, `attack`, `release`, `channels`), `apsyclip` (`level_in`, `level_out`, `clip`, `diff`, `adaptive`, `iterations`, `level`), `superequalizer` (`1b`–`18b` band gains), `dialoguenhance` (`original`, `enhance`, `voice`; stereo input becomes 3-channel FL/FR/FC), `adeclick`/`adeclip` (`window`, `overlap`, `arorder`, `threshold`, `burst`/`hsize`, `method`), `afftdn` (`noise_reduction`/`nr`, `noise_floor`/`nf`, `noise_type`/`nt`, `band_noise`/`bn`, `residual_floor`/`rf`, `track_noise`/`tn`, `track_residual`/`tr`, `output_mode`/`om`, `adaptivity`/`ad`, `floor_offset`/`fo`, `noise_link`/`nl`, `band_multiplier`/`bm`, `sample_noise`/`sn`, `gain_smooth`/`gs`), `afftfilt` (`real`, `imag`, `win_size`, `win_func`, `overlap`; expressions see `sr`/`b`/`nb`/`ch`/`chs`/`pts`/`re`/`im` and `real()`/`imag()`), `firequalizer` (`gain`, `gain_entry`, `delay`, `accuracy`, `wfunc`, `fixed`, `multi`, `zero_phase`, `scale`, `dumpfile`, `dumpscale`, `fft2`, `min_phase`), `surround` (`chl_out`, `chl_in`, `level_in`, `level_out`, `lfe`, `lfe_low`, `lfe_high`, `lfe_mode`, `smooth`, `angle`, `focus`, per-channel levels `fc_in`…`lfe_out`, spread `allx`/`ally` and per-channel `fcx`…`bcy`, `win_size`, `win_func`, `overlap`), `aeval` (`exprs`, `channel_layout`/`c`; variables `ch`/`n`/`nb_in_channels`/`nb_out_channels`/`t`/`s` and `val(ch)`), `atempo` (`tempo`, 0.5–100), `asetnsamples` (`n`/`nb_samples`/`nb_out_samples`, `p`/`pad`; pads the end to a whole number of frames when `pad` is set), `asetrate` (`sample_rate`/`r`, changes the rate without altering samples), `aresample` (`sample_rate`/`r`, polyphase swresample 8000–192000 Hz), `aformat` (`sample_fmts`/`f`, `sample_rates`/`r`, `channel_layouts`/`cl`, including positional arrays; `s64` is not supported), `loudnorm` (`i`, `lra`, `tp`, `measured_i`, `measured_lra`, `measured_tp`, `measured_thresh`, `offset`, `linear`, `dual_mono`; linear single gain or dynamic 192 kHz processing), the 7 analysis filters `volumedetect`, `drmeter` (`length`), `replaygain`, `ashowinfo`, `astats` (`length`, `measure_perchannel`, `measure_overall`, `metadata=0`, `reset=0`), `aspectralstats` (`win_size`, `win_func`, `overlap`, `measure`), and `silencedetect` (`noise`/`n`, `duration`/`d`, `mono`/`m`), the 8 adaptive/SDR/correlation filters `anlms`/`anlmf` (`order`, `mu`, `eps`, `leakage`, `out_mode`, `precision`; single precision as in the reference), `aap` (`order`, `projection`, `mu`, `delta`, `out_mode`, `precision`), `arls` (`order`, `lambda`, `delta`, `out_mode`, `precision`), `asdr`/`asisdr`/`apsnr` (no options; measurements appended to `info.analysis`) and `axcorrelate` (`size`, `algo` with `slow`/`fast`/`best` or `0`/`1`/`2`), each taking one sidechain WAV, the 2 impulse-response filters `afir` (`dry`, `wet`, `length`, `gtype`, `irnorm`, `irlink`, `irgain`, `irfmt`, `maxir`, `response`, `channel`, `size`, `rate`, `minp`, `maxp`, `nbirs=1`, `ir=0`, `precision`, `irload`) and `headphone` (`map`, `gain`, `lfe`, `type`, `size`, `hrir` with `stereo`/`multich`; always writes stereo), the 3 multi-output/model filters `channelsplit` (`channel_layout`, `channels`), `acrossover` (`split`, `order`, `level`, `gain`, `precision`), and `arnndn` (`mix`; the model text is passed as the single sidechain input and the chain resamples to 48 kHz automatically), the 6 multi-input filters `sidechaincompress`/`sidechaingate` (same options as `acompressor`/`agate` plus `level_sc`), `acrossfade` (`inputs`/`n`, `nb_samples`/`ns`, `duration`/`d`, `overlap`/`o`, `curve1`/`c1`, `curve2`/`c2`), `amultiply`, `amerge` (`inputs`, `layout_mode`) and `join` (`inputs`, `channel_layout`, `map`), and `anull`/`acopy`. Chorus extends the output by its delay-line tail. Options and chains follow the restricted audio filter kernels; malformed chains, out-of-range options, unsupported filters and invalid WAV input raise `AUDIO_FILTER_ERROR`. All 116 audio filter names dispatched by the full-tree decoder are part of this restricted entry. CLI: `moonrun "$cli" -- wav-filter INPUT.wav OUTPUT.wav FILTERS [SIDECHAIN.wav ...]`.

```js
const filtered = ffmpeg.wavFilter(await readFile("input.wav"), "volume=0.8,afade=t=in:st=0:d=0.05,areverse");
await writeFile("filtered.wav", filtered.data);
```

```sh
moonrun "$cli" -- wav-filter input.wav filtered.wav volume=0.8,aecho=in_gain=0.6:out_gain=0.3:delays=20:decays=0.5
```

Analysis filters pass the PCM through unchanged and append one entry to `info.analysis` (the field is omitted when no analysis filter runs): `volumedetect` (`{ filter, n_samples, mean_db, max_db, histogram }`), `drmeter` (`{ filter, length, measurable, channels, overall }`, non-finite values serialize as null), `replaygain` (`{ filter, track_gain_db, track_peak }`), `ashowinfo` (`{ filter, format, planar, channels, chlayout, rate, frames: [{ n, pts, pts_time, nb_samples, checksum, plane_checksums }] }`), `astats` (`{ filter, length, lines: [{ text, value }] }` where a value is null, a number, a count or a four-element bit-depth array), `aspectralstats` (`{ filter, win_size, win_func, overlap, frames: [{ frame, channels: [{ mean, variance, centroid, spread, skewness, kurtosis, entropy, flatness, crest, flux, slope, decrease, rolloff }] }] }`) `silencedetect` (`{ filter, noise, duration_seconds, mono, intervals: [{ channel, start_sample, end_sample, start_seconds, end_seconds, duration_seconds }] }`) and the 3 SDR measurements `asdr`/`asisdr`/`apsnr` (`{ filter, values }`, one dB value per compared channel, non-finite results serialized as null); all analysis filters pass the PCM through unchanged.

Multi-input filters read extra integer PCM WAV inputs from the trailing `wav-filter` arguments or the `sidechains` option array (`Uint8Array`/`ArrayBuffer` entries). `sidechaincompress` and `sidechaingate` take one detector WAV; `amultiply` takes one multiplier WAV; `anlms`/`anlmf`, `aap`, `arls`, `asdr`/`asisdr`/`apsnr` and `axcorrelate` each take one sidechain WAV carrying the desired or comparison signal; `afir` takes one impulse-response WAV; `headphone` takes one HRIR WAV per unique `map` entry in `stereo` mode, or one WAV with `2 * entries` channels in `multich` mode; `acrossfade` takes `inputs - 1` extra WAVs with matching channel count and layout; `amerge` and `join` must be the first filter and take `inputs - 1` extra WAVs. Every extra input resamples to the main sample rate. Single-sidechain filters share one sidechain when several appear in a chain; `acrossfade`, `amerge`/`join` and `headphone` cannot share sidechains with other multi-input filters, and sidechains supplied without a multi-input filter raise `AUDIO_FILTER_ERROR`. `arnndn` takes one non-WAV sidechain containing the rnnoise model text, cannot share sidechains with other multi-input filters, and automatically resamples the chain to 48 kHz. `channelsplit` and `acrossover` are single-input multi-output filters, must be the last filter, write one file per output (named `_FL`, `_0`, ...), and return an `outputs` array from `wavFilter`.

### MXF OP1a metadata and audio

The restricted package contains a read-only MXF OP1a structural demuxer (KLV walking, Preface/ContentStorage/SourcePackage/Track/Sequence/SourceClip resolution, CDCI/MPEG-2 video/WAVE audio descriptors and index tables). It does not write MXF, has no OPAtom/timecode/data-track or encrypted-essence support, and does not classify H.264/HEVC Annex B key frames (those essence packets are reported structurally but not keyed).

- **`mxfMetadata(input)`** returns `{ format_name: "mxf", nb_streams, duration, streams, index_entries, index_rate_num, index_rate_den }`. Each stream reports `index`, `codec_type`, `codec_name`, `duration`, `time_base_num`, `time_base_den`, `track_number`, plus `width`/`height`/`r_frame_rate` for video or `sample_rate`/`channels`/`bits_per_sample` for audio. The codec names come from FFmpeg's MXF universal-label tables; unsupported/undecodable essence is still listed as metadata. Malformed/non-MXF input raises `DECODE_ERROR`. CLI: `mxf-metadata INPUT.mxf` prints the same JSON.
- **`mxfToWav(input)`** extracts the first audio stream of an MXF OP1a file to signed 16-bit WAV, ignoring video essence. Supported audio codecs are `pcm_s16le`, `pcm_s16be`, `pcm_s24le`, `pcm_s24be`, `pcm_s32le`, `pcm_s32be`, `pcm_alaw` and `pcm_mulaw`; other audio codecs, no audio stream or malformed input raise `DECODE_ERROR`. CLI: `mxf-to-wav INPUT.mxf OUTPUT.wav`.
- **`dvToMxf(input, { wav } = {})`** and **`mpeg2ToMxf(input, { wav } = {})`** copy raw DV/DVCPRO or MPEG-2 video into MXF OP1a. The optional WAV supplies 48 kHz, 16- or 24-bit integer PCM with 1–8 channels, sized to the picture track at its edit rate. The writer interleaves PCM by edit unit and indexes MPEG-2 B-picture presentation order. Both methods return a `Uint8Array`. CLI commands are `dv-to-mxf INPUT.dv OUTPUT.mxf [AUDIO.wav]` and `mpeg2-to-mxf INPUT.m2v OUTPUT.mxf [AUDIO.wav]`.

The FFmpeg-generated H.264 + PCM OP1a fixture (160×120, 25 fps, 2-channel 48 kHz, 0.2 s, 5 video/5 audio packets) reports both streams and `index_entries: 5`; its `mxfToWav` output is 9600 frames (38,444-byte WAV) and matches FFmpeg's raw PCM decode byte-for-byte.

### MXF primer tags

Call `ffmpeg.mxfPrimerTags()` or run `moonrun "$cli" -- mxf-primer-tags`. Both take no input and return the built-in primer mapping in its stored order. Each entry has a numeric local `tag` and a 32-character hexadecimal universal label `ul`. Use the mapping to interpret local tags when inspecting MXF metadata.

```js
const tag = ffmpeg.mxfPrimerTags().find(entry => entry.tag === 0x3c0a);
console.log(tag?.ul);
```

## Command-line tools

Install the MoonBit toolchain to use `moonrun`. The examples use a POSIX shell. In PowerShell, assign the path with `$cli = "node_modules/@milkbobo/ffmpeg.wasm/restricted.wasm"` and pass it to the same commands.

```sh
cli=node_modules/@milkbobo/ffmpeg.wasm/restricted.wasm
moonrun "$cli" -- --help
moonrun "$cli" -- probe image.ppm
moonrun "$cli" -- decode image.ppm pixels.raw
moonrun "$cli" -- encode-image png rgb24 640 480 pixels.raw image.png
moonrun "$cli" -- encode-wav 2 48000 16 samples.pcm recording.wav
moonrun "$cli" -- mpeg-audio-to-wav input.mp3 decoded.wav
moonrun "$cli" -- ogg-vorbis-to-wav input.ogg decoded-vorbis.wav
moonrun "$cli" -- wav-to-flac recording.wav recording.flac
moonrun "$cli" -- flac-set-tags recording.flac tagged.flac TITLE="Song" ARTIST="Band"
moonrun "$cli" -- flac-read-tags tagged.flac
moonrun "$cli" -- mkv-add-tags clip.mkv tagged.mkv title="Clip" artist="Band"
moonrun "$cli" -- mkv-set-tags tagged.mkv retagged.mkv title="Final" artist="Band"
moonrun "$cli" -- mkv-read-tags retagged.mkv
moonrun "$cli" -- flac-to-wav recording.flac restored.wav
moonrun "$cli" -- convert-subtitles srt vtt captions.srt captions.vtt
moonrun "$cli" -- faststart input.mp4 progressive.mp4
moonrun "$cli" -- zlib-compress pixels.raw pixels.zlib
moonrun "$cli" -- zlib-decompress 16777216 pixels.zlib restored.raw

moonrun "$cli" -- decode-image-as tga input.tga pixels.raw
moonrun "$cli" -- encode-image jpeg rgb24 640 480 pixels.rgb image.jpg
moonrun "$cli" -- encode-image jpeg rgb24 640 480 pixels.rgb image-q95.jpg 95
moonrun "$cli" -- encode-image tiff rgb24 640 480 pixels.raw image.tif 85 lzw 300 MyApp
moonrun "$cli" -- decode-animation animation.gif frame
moonrun "$cli" -- encode-apng rgba 64 48 0 1/10,2/10,3/10 frames.rgba animation.apng
moonrun "$cli" -- encode-gif 64 48 0 10,10,10 frames.rgba animation.gif
moonrun "$cli" -- ogg-flac-to-wav input.oga restored.wav
moonrun "$cli" -- ogg-flac-to-flac input.oga extracted.flac
moonrun "$cli" -- ogg-flac-to-mkv input.oga track.mkv
moonrun "$cli" -- ogg-flac-to-mov input.oga track.mov
moonrun "$cli" -- wav-to-ogg-flac recording.wav recording.oga
moonrun "$cli" -- flac-to-ogg-flac recording.flac recording.oga
moonrun "$cli" -- ogg-speex-to-wav speech.spx speech.wav
moonrun "$cli" -- wav-to-ogg-vorbis recording.wav recording.ogg
moonrun "$cli" -- wav-to-ogg-vorbis 6 recording.wav recording-q6.ogg
moonrun "$cli" -- wav-to-ogg-speex recording.wav recording.spx
moonrun "$cli" -- wav-to-ogg-speex 4 recording.wav recording-q4.spx
moonrun "$cli" -- ogg-vorbis-remux recording.ogg remuxed.ogg TITLE="Clip" ARTIST="Band"
moonrun "$cli" -- ogg-speex-remux speech.spx remuxed.spx TITLE="Clip" ARTIST="Band"
moonrun "$cli" -- w64-to-wav input.w64 restored.wav
moonrun "$cli" -- wav-to-w64 recording.wav recording.w64
moonrun "$cli" -- wav-set-tags recording.wav tagged.wav title="Song" artist="Band" album="Demo"
moonrun "$cli" -- wav-read-tags tagged.wav
moonrun "$cli" -- mp3-set-tags input.mp3 tagged.mp3 title="Song" artist="Band" album="Demo"
moonrun "$cli" -- mp3-read-tags tagged.mp3
moonrun "$cli" -- w64-set-tags recording.w64 tagged.w64 title="Song" artist="Band" album="Demo"
moonrun "$cli" -- w64-read-tags tagged.w64
moonrun "$cli" -- aiff-to-wav input.aiff restored.wav
moonrun "$cli" -- wav-to-aiff recording.wav recording.aiff
moonrun "$cli" -- wav-to-aiff-ima4 recording.wav recording-ima4.aiff
moonrun "$cli" -- wav-to-aiff-adp4 recording.wav recording-adp4.aiff
moonrun "$cli" -- wav-to-aiff-g722 speech-16k.wav recording-g722.aiff
moonrun "$cli" -- wav-to-aiff-g726 speech-8k.wav recording-g726.aiff
moonrun "$cli" -- wav-to-aiff-alaw recording.wav recording-alaw.aiff
moonrun "$cli" -- wav-to-aiff-mulaw recording.wav recording-mulaw.aiff
moonrun "$cli" -- wav-to-aiff-gsm speech-8k.wav recording-gsm.aiff
moonrun "$cli" -- au-to-wav input.au restored.wav
moonrun "$cli" -- wav-to-au recording.wav recording.au
moonrun "$cli" -- decode-video-frames video.ogv frame
moonrun "$cli" -- h263-decode-frames clip.h263 frame
moonrun "$cli" -- h261-decode-frames clip.h261 frame
moonrun "$cli" -- avi-decode-frames clip.avi frame
moonrun "$cli" -- rm-decode-frames clip.rm frame
moonrun "$cli" -- dv-decode-frames clip.dv frame
moonrun "$cli" -- flv-decode-frames clip.flv frame
moonrun "$cli" -- mpeg4-decode-frames clip.m4v frame
moonrun "$cli" -- siff-decode-frames tape.vb frame
moonrun "$cli" -- lxf-decode-frames tape.lxf frame
moonrun "$cli" -- wsvqa-decode-frames clip.vqa frame
moonrun "$cli" -- image2-split auto images.pngpipe frame
moonrun "$cli" -- mjpeg-decode-frames clip.mjpeg frame
moonrun "$cli" -- tiff-decode-pages scan.tif page
moonrun "$cli" -- decode-y4m input.y4m frame
moonrun "$cli" -- encode-y4m yuv420p 64 48 10 1 frames.yuv video.y4m
moonrun "$cli" -- y4m-filter input.y4m filtered.y4m crop=320:240:0:0,hflip
moonrun "$cli" -- filter-video-frame yuv420p 320 240 frame.yuv filtered.yuv negate,limiter=min=16:max=235
moonrun "$cli" -- extract-cover track.mkv cover.jpg
moonrun "$cli" -- wav-filter input.wav filtered.wav volume=0.8,areverse
moonrun "$cli" -- ogg-theora-remux video.ogv remuxed.ogv TITLE="Clip" ARTIST="Band"
moonrun "$cli" -- decode-ivf input.ivf packet
moonrun "$cli" -- encode-ivf vp9 160 144 1 10 0,1,2 packets.pack rebuilt.ivf
moonrun "$cli" -- wavpack-to-wav track.wv track.wav
moonrun "$cli" -- wavpack-read-tags track.wv
moonrun "$cli" -- wavpack-set-tags track.wv tagged.wv Title=Song Artist=Band
moonrun "$cli" -- tta-to-wav lossless.tta lossless.wav
moonrun "$cli" -- shorten-to-wav clip.shn clip.wav
moonrun "$cli" -- qoa-to-wav tone.qoa tone.wav
moonrun "$cli" -- ape-to-wav archive.ape archive.wav
moonrun "$cli" -- mpc7-to-wav sv7.mpc sv7.wav
moonrun "$cli" -- mpc8-to-wav sv8.mpc sv8.wav
moonrun "$cli" -- alaw-to-wav 1 8000 voice.alaw voice.wav
moonrun "$cli" -- mulaw-to-wav 1 8000 voice.mulaw voice.wav
moonrun "$cli" -- wav-to-alaw base8k.wav voice.alaw
moonrun "$cli" -- wav-to-mulaw base8k.wav voice.mulaw
moonrun "$cli" -- g722-to-wav voice.g722 voice.wav
moonrun "$cli" -- wav-to-g722 base16k.wav out.g722
moonrun "$cli" -- g726-to-wav 4 8000 0 out.g726 voice.wav
moonrun "$cli" -- wav-to-g726 4 0 base8k.wav out.g726
moonrun "$cli" -- gsm-to-wav voice.gsm voice.wav
moonrun "$cli" -- gsm49-to-wav voice.gsm voice.wav
moonrun "$cli" -- wav-to-gsm base8k.wav out.gsm
moonrun "$cli" -- wav-to-gsm49 base8k.wav out49.gsm
moonrun "$cli" -- dfpwm-to-wav 48000 out.dfpwm voice.wav
moonrun "$cli" -- wav-to-dfpwm base8k.wav out.dfpwm
moonrun "$cli" -- wav-to-tta recording.wav track.tta
moonrun "$cli" -- wav-to-wavpack recording.wav track.wv
moonrun "$cli" -- wav-to-wavpack recording.wav tagged.wv Title=Song Artist=Band
moonrun "$cli" -- wav-to-avi recording.wav recording.avi
moonrun "$cli" -- wav-to-avi recording.wav tagged.avi title=Song artist=Band
moonrun "$cli" -- wav-to-qoa recording.wav tone.qoa
moonrun "$cli" -- wav-to-roq-dpcm recording.wav tone.roq
moonrun "$cli" -- roq-dpcm-to-wav 2 44100 tone.roq tone.wav
moonrun "$cli" -- wav-to-adpcm-wav adpcm_ima_wav 1024 recording.wav adpcm.wav
moonrun "$cli" -- adpcm-wav-to-wav adpcm.wav adpcm.pcm.wav
moonrun "$cli" -- wav-to-w64-adpcm adpcm_ima_wav 1024 recording.wav adpcm.w64
moonrun "$cli" -- wav-to-voc pcm_s16le voice8k.wav clip.voc
moonrun "$cli" -- wav-to-svx 16 voice8k.wav sample.svx
moonrun "$cli" -- wav-to-avr 16 1 voice8k.wav take.avr
moonrun "$cli" -- wav-to-maud pcm_s16be voice8k.wav amiga.maud
moonrun "$cli" -- wav-to-mmf voice8k.wav ringtone.mmf
moonrun "$cli" -- wav-to-wav-gsm49 voice8k.wav gsm49.wav
moonrun "$cli" -- wav-to-w64-gsm49 voice8k.wav gsm49.w64
moonrun "$cli" -- wav-to-wav-g722 speech16k.wav g722.wav
moonrun "$cli" -- wav-to-wav-g726 4 voice8k.wav g726.wav
moonrun "$cli" -- wav-to-au-g722 speech16k.wav g722.au
moonrun "$cli" -- wav-to-au-g726le 4 voice8k.wav g726le.au
moonrun "$cli" -- wav-to-caf-gsm voice8k.wav gsm.caf
moonrun "$cli" -- wav-to-caf-gsm49 voice8k.wav gsm49.caf
moonrun "$cli" -- wav-to-caf-flac 24 recording.wav flac.caf
moonrun "$cli" -- wav-to-caf-mp2 recording.wav mp2.caf
moonrun "$cli" -- wav-to-caf-mp3 recording.wav mp3.caf
moonrun "$cli" -- wav-to-caf-adpcm adpcm_ima_wav recording.wav adpcm.caf
moonrun "$cli" -- wav-to-caf-samples pcm_f32le recording.wav float.caf
moonrun "$cli" -- wav-to-mov-gsm voice8k.wav gsm.mov
moonrun "$cli" -- wav-to-wav-flac 24 recording.wav flac.wav
moonrun "$cli" -- wav-to-w64-flac 24 recording.wav flac.w64
moonrun "$cli" -- wav-to-w64-samples pcm_f64le recording.wav float.w64
moonrun "$cli" -- wav-to-wav-dfpwm recording.wav dfpwm.wav
moonrun "$cli" -- wav-to-w64-dfpwm recording.wav dfpwm.w64
moonrun "$cli" -- wav-to-mp3 128000 recording.wav out.mp3
moonrun "$cli" -- wav-to-mp3-tagged 128000 1 "Title" "Artist" "Album" recording.wav out.mp3
moonrun "$cli" -- wav-to-mp3-vbr 4 recording.wav out.vbr.mp3
moonrun "$cli" -- wav-to-mp3-vbr-tagged 4 1 "Title" "Artist" "Album" recording.wav out.vbr.mp3
moonrun "$cli" -- wav-to-mp2 192000 recording.wav out.mp2
moonrun "$cli" -- sbc-to-wav out.sbc sbc.wav
moonrun "$cli" -- wav-to-sbc base48s.wav out.sbc
moonrun "$cli" -- wav-to-sbc 256000 13000 40 base48s.wav out-high.sbc
moonrun "$cli" -- wav-to-msbc base16k.wav out49.sbc
moonrun "$cli" -- aptx-to-wav 44100 out.aptx aptx.wav
moonrun "$cli" -- wav-to-aptx base.wav out.aptx
moonrun "$cli" -- s302m-to-wav out.s302 s302.wav
moonrun "$cli" -- wav-to-s302m 16 base48s.wav out.s302
moonrun "$cli" -- dvd-lpcm-to-wav out.pcm dvd.wav
moonrun "$cli" -- bluray-lpcm-to-wav out.lpcm bluray.wav
moonrun "$cli" -- wav-to-bluray-lpcm 16 base48s.wav out.lpcm
moonrun "$cli" -- daud-to-wav 6 96000 out.302 daud.wav
moonrun "$cli" -- wav-to-daud daud-input.wav out.302
moonrun "$cli" -- planar-s16le-to-wav 2 48000 planar.raw planar.wav
moonrun "$cli" -- planar-s16be-to-wav 2 48000 planar-be.raw planar.wav
moonrun "$cli" -- mlp-to-wav disc.mlp mlp.wav
moonrun "$cli" -- truehd-to-wav disc.thd thd.wav
moonrun "$cli" -- g7231-to-wav voice.g723 speech.wav
moonrun "$cli" -- dsf-to-wav album.dsf dsd.wav
moonrun "$cli" -- dff-to-wav album.dff dsd.wav
moonrun "$cli" -- voc-to-wav clip.voc voc.wav
moonrun "$cli" -- swf-audio-to-wav clip.swf swf.wav
moonrun "$cli" -- siff-audio-to-wav tape.siff siff.wav
moonrun "$cli" -- lxf-audio-to-wav tape.lxf lxf.wav
moonrun "$cli" -- wsvqa-audio-to-wav intro.vqa vqa.wav
moonrun "$cli" -- pvf-to-wav take.pvf pvf.wav
moonrun "$cli" -- epaf-to-wav take.epaf epaf.wav
moonrun "$cli" -- svx-to-wav sample.svx amiga.wav
moonrun "$cli" -- sds-to-wav dump.sds sds.wav
moonrun "$cli" -- wsd-to-wav album.wsd wsd.wav
moonrun "$cli" -- dff-to-wav album.dff dsd.wav
moonrun "$cli" -- pvf-to-wav take.pvf pvf.wav
moonrun "$cli" -- epaf-to-wav take.epaf epaf.wav
moonrun "$cli" -- svx-to-wav sample.svx amiga.wav
moonrun "$cli" -- sds-to-wav dump.sds sds.wav
```

`probe` prints the CLI's JSON metadata for inputs supported by `decode`. `decode` writes native pixels or PCM and prints metadata for interpreting the output. Change width and height in `encode-image` to match the raw input exactly. For TIFF, the optional trailing arguments after the output are `QUALITY COMPRESSION DPI SOFTWARE`; TGA/SGI/SunRaster append `RLE` (`0` disables run-length coding), and indexed `pal8` encoders append a `PALETTE` file path (1024 BGRA bytes). The WAV arguments are channels, sample rate in Hz, and bits per sample. The zlib limit counts uncompressed bytes. `wav-set-tags` takes zero or more `KEY=VALUE` pairs using the generic names (`title`, `artist`, `album`, `comment`, `date`, `genre`, `copyright`, `language`, `track`, `encoder`, `encoded_by`, `timecode`) or native four-character INFO ids such as `INAM`; unknown keys are rejected and passing no pairs removes the INFO chunk. `w64-set-tags` uses the same keys and replaces the Wave64 `summarylist` chunk (an empty list removes it); `w64-read-tags` prints that summarylist as JSON, and `probe` (CLI and JavaScript) exposes WAV INFO and Wave64 summarylist tags under `format.tags`. `mp3-set-tags` takes zero or more `KEY=VALUE` pairs for an ID3v2.4 tag: generic keys (`title`, `artist`, `album`, `album_artist`, `date`, `genre`, `track`, `composer`, `encoder`, `copyright`, `disc`, `comment`) become native frames and other keys become `TXXX`; passing no pairs strips the ID3v2 tag. `mp3-read-tags` prints the leading ID3v2 tag as JSON, and `probe` reports ID3v2 `format.tags` for MP3/MPEG audio. `mxf-metadata INPUT.mxf` prints MXF OP1a stream/index metadata as JSON and `mxf-to-wav INPUT.mxf OUTPUT.wav` extracts the first PCM audio stream; `probe` also reports MXF metadata. `flac-set-tags` takes zero or more `KEY=VALUE` pairs written as Vorbis comment fields (for example `TITLE`, `ARTIST`, `TRACKNUMBER`) and replaces the FLAC comment block; passing no pairs removes it. `mkv-set-tags` takes zero or more `KEY=VALUE` pairs and replaces all Matroska `Tags` elements before the first Cluster with one container-level Tags element (keys uppercased with spaces as underscores; passing no pairs writes an empty Tags element or leaves a Tags-free file unchanged); `mkv-add-tags` appends instead and preserves existing Tags.

`decode-animation INPUT PREFIX` writes composited frames as `PREFIX.0.raw`, `PREFIX.1.raw`, ... and prints the animation metadata JSON (the same `info` object as `decodeAnimation`). `decode-y4m` and `decode-ivf` use the same prefix convention: Y4M frames are written as `PREFIX.N.raw` planar pictures and IVF packets as `PREFIX.N.bin` coded bytes; their metadata JSON goes to standard output.

`encode-apng PIX_FMT WIDTH HEIGHT LOOP_COUNT DELAYS INPUT.raw OUTPUT.apng` reads concatenated full-canvas frames from `INPUT.raw`; `PIX_FMT` is one of the APNG pixel formats above and `DELAYS` is a comma-separated list of `num/den` pairs, one per frame (for example `1/10,2/10`). `encode-gif WIDTH HEIGHT LOOP_COUNT DELAYS INPUT.rgba OUTPUT.gif` reads concatenated RGBA frames and takes `DELAYS` as comma-separated centiseconds. In both commands `LOOP_COUNT` is 0 for infinite or the total number of plays. `encode-y4m PIX_FMT WIDTH HEIGHT FPS_NUM FPS_DEN INPUT.raw OUTPUT.y4m` reads concatenated raw planar frames and writes one Y4M picture per frame. `encode-ivf CODEC WIDTH HEIGHT TB_NUM TB_DEN PTS_CSV INPUT.pack OUTPUT.ivf` reads `INPUT.pack`, a binary file of length-prefixed coded packets: each packet is a 4-byte little-endian byte length followed by that many packet bytes. `PTS_CSV` is a comma-separated integer PTS list, one per packet, in the given time base. All encode commands exit non-zero with an error message when counts, dimensions or buffer sizes do not match.

## Corresponding source and additional library operations

The [lite-9.0.8 source tag](https://github.com/milkbobo/ffmpeg-moonbit/tree/lite-9.0.8) contains the independent `restricted/` source tree. The standalone MoonBit libraries there cover additional image profiles, audio and video codecs, container readers and writers, and shared DSP. The [MoonBit library guide](https://github.com/milkbobo/ffmpeg-moonbit/blob/lite-9.0.8/restricted/USAGE.md) gives package imports, entry points and buffer contracts. Only operations documented above are callable through the packaged Wasm entries.

The repository's master branch contains the full source tree, with additional formats, codecs and a browser demo.

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
moon build --target wasm-gc --release --target-dir _build/restricted-browser restricted/browser
moon doc --serve
```

Built with Moon and moonrun 0.1.20261207 and moonc v1.0.0-rc2+ca74ebe6d. Compiler and environment differences can change the output bytes.

## License

LGPL-2.1-or-later. See the included license texts, LICENSE.md, LEGAL.md and NOTICE. FFmpeg is a trademark of Fabrice Bellard. This independent port is unaffiliated with the FFmpeg project.

## Patent notice

This package does not include H.264, HEVC, AV1, VP9, AAC, Opus, or AC-3 codecs.

Except for rights expressly granted under the applicable license, this notice
grants no additional patent license. It is a statement of fact, does not amend
the license, and is not a condition of use.

H.264, AAC, and similar codec standards may be covered by patent pools
(such as Via LA) in some jurisdictions. If you compile and distribute
binaries, you evaluate patent licensing yourself. The authors have not
obtained a license from any patent pool and cannot pass one to you.

## Repackage coded streams and inspect video packets

`remux(input, route)` takes a `Uint8Array` (including Node.js `Buffer`) or an
`ArrayBuffer` and returns a `Uint8Array`. Pass one of these route strings
explicitly:

| Route(s) | Input | Output and track selection |
| --- | --- | --- |
| `ivf-to-webm` | IVF with VP8 or VP9 packets | WebM with one video track |
| `webm-to-ivf` | WebM/Matroska with VP8 or VP9 | IVF containing the first video track if its codec is VP8 or VP9. Other tracks are omitted. |
| `ogg-vorbis`, `ogg-speex`, `ogg-theora` | Ogg Vorbis, Ogg Speex or Ogg Theora | Ogg with the same codec, packets and existing comments |
| `mpeg-to-lxf`, `mjpeg-to-lxf`, `dv-to-lxf`, `wav-to-lxf` | MPEG-1/2 elementary video (25 or 30000/1001 fps), MJPEG stream, raw DV frames, or PCM WAV | LXF with one video track (`mpeg-to-lxf` supports MPEG-2 4:2:0 and 4:2:2) or the WAV audio track |
| `mpeg-to-mkv`, `mpeg4-to-mkv` | MPEG-1/2 elementary video or MPEG-4 Part 2 `.m4v` | Matroska with one stream-copied video track |
| `mkv-to-m4v`, `mkv-to-mjpeg`, `mkv-to-png` | Matroska with MPEG-4 Part 2, MJPEG or PNG video | Extracted `.m4v`, JPEG or PNG stream from the first matching track; other tracks are omitted |
| `flac-to-ogg-flac`, `flac-to-mov`, `flac-to-mkv` | Native FLAC | Ogg FLAC, MOV or audio-only Matroska copying the FLAC stream |
| `ogg-flac-to-flac`, `ogg-flac-to-mkv`, `ogg-flac-to-mov` | Ogg FLAC | Native FLAC, audio-only Matroska or MOV |
| `mkv-flac-to-flac`, `mkv-flac-to-ogg-flac`, `mkv-flac-to-mov` | Matroska FLAC track | Native FLAC, Ogg FLAC or MOV |
| `mov-flac-to-flac`, `mov-flac-to-mkv`, `mov-flac-to-ogg-flac` | MP4/M4A/MOV FLAC track | Native FLAC, audio-only Matroska or Ogg FLAC |
| `mkv-vorbis-to-ogg`, `mkv-wavpack-to-wavpack`, `mkv-tta-to-tta`, `mkv-mpeg-audio-to-raw`, `mkv-speex-to-ogg` | Matroska Vorbis, WavPack, TTA, MPEG audio or Speex track | Ogg Vorbis, native WavPack, native TTA, raw MP1/MP2/MP3 or Ogg Speex without re-encoding |
| `mkv-alac-to-caf`, `mkv-alac-to-m4a`, `mp4-alac-to-caf`, `mp4-alac-to-m4a`, `mp4-alac-to-mkv`, `caf-alac-to-m4a`, `caf-alac-to-mkv` | Matroska, MP4/M4A/MOV or CAF ALAC track | CAF, M4A or audio-only Matroska ALAC |
| `mov-ima4-to-caf`, `mov-ima4-to-aiff`, `caf-ima4-to-mov`, `caf-ima4-to-aiff`, `aiff-ima4-to-caf`, `aiff-ima4-to-mov` | MOV/MP4, CAF or AIFF-C Apple IMA4 track | CAF, MOV or AIFF-C IMA4 copying the packets |
| `mov-pcm-to-caf`, `mov-pcm-to-aiff`, `mov-pcm-to-mkv`, `mkv-pcm-to-caf`, `mkv-pcm-to-mov`, `mkv-pcm-to-aiff`, `caf-pcm-to-mov`, `caf-pcm-to-aiff`, `caf-pcm-to-mkv`, `aiff-pcm-to-caf`, `aiff-pcm-to-mov`, `aiff-pcm-to-mkv` | MOV/MP4, Matroska, CAF or AIFF/AIFC linear PCM track | CAF, MOV, audio-only Matroska or AIFF/AIFC with the PCM samples preserved |
| `mov-mp3-to-raw`, `mov-gsm-to-raw` | MOV/MP4 MP3 or GSM track | Raw MP3 or raw GSM stream |

Routes copy coded media without re-encoding and match the corresponding
dedicated CLI commands byte for byte. Use the dedicated Ogg remux methods for
tag replacement and `wavVideoToLxf` when the LXF output needs both video and a
PCM audio track. Invalid input or unsupported routes raise `REMUX_ERROR`.

`dumpPackets(input, format)` accepts the same byte types and requires `"ivf"`,
`"webm"`, `"ogg"`, `"mxf"`, `"mxf:N"`, `"mkv"` or `"mkv:N"`. It returns `{ format,
codec, time_base_num, time_base_den, packets }` (or the multi-track layout below).
Each packet is `{ index, pts, size }` in container order: `index` starts at zero,
`size` is the coded payload size in bytes and `pts` is a decimal string in units
of the returned time base. Use `BigInt(pts)` to retain integer precision. Matroska
laced frames whose block has no duration have `pts: null` (FFmpeg `NOPTS`).

- `"ivf"` reports the IVF video packets and `"webm"` applies the same VP8/VP9
  video-track selection and timestamp conversion as `webmToIvf`.
- `"ogg"` opens a single Ogg logical stream and reports the first supported
  codec: Vorbis (`1/sample_rate`), Speex (`1/rate`), Theora (`fps_den/fps_num`
  or `1/1`) or FLAC (`1/sample_rate`).
- `"mxf"` opens an MXF OP1a file, reports the first stream at the top level
  (`stream_index`, `codec_type`, `codec`, `time_base_num`, `time_base_den`,
  `packets`) and every stream in a `streams` array. Each `streams` entry is
  `{ index, codec_type, codec, time_base_num, time_base_den, packets }`, where
  `codec_type` is `"video"` or `"audio"`. `"mxf:N"` selects stream `N` (its
  `index` in the stream table) and returns the same top-level fields without
  the `streams` array.
- `"mkv"` opens a Matroska file, reports the first track at the top level
  (`track_number`, `codec_type`, `codec`, `time_base_num`, `time_base_den`,
  `packets`) and every track in a `tracks` array. Each `tracks` entry carries the
  same fields without `format`. `codec` is the Matroska `CodecID` (for example
  `V_MPEG4/ISO/ASP`, `V_MPEG2`, `V_MJPEG`, `A_PCM/INT/LIT`, `A_FLAC`, `A_VORBIS`,
  `A_MPEG/L3`); `codec_type` is `"video"`, `"audio"`, `"subtitle"`,
  `"complex"`, `"logo"`, `"buttons"`, `"control"`, `"metadata"` or `"other"`;
  and the time base is `TimestampScale/1e9` reduced (default `1/1000`). Laced
  frames are reported individually with `BlockDuration`/`DefaultDuration` timing.
  `"mkv:N"` selects Matroska track number `N` and omits the `tracks` array. The
  existing `"webm"` format keeps its VP8/VP9 IVF-compatible single-track output.

The tool reads the input into memory and returns metadata without packet
payloads. Invalid files, nonexistent MXF stream indexes or Matroska track
numbers, or unsupported formats raise `PACKETS_ERROR`.

```js
import { readFile, writeFile } from "node:fs/promises";
import { createFFmpeg } from "@milkbobo/ffmpeg.wasm";
const ffmpeg = await createFFmpeg();
const ivf = await readFile("clip.ivf");
await writeFile("clip.webm", ffmpeg.remux(ivf, "ivf-to-webm"));
const { packets } = ffmpeg.dumpPackets(ivf, "ivf");
console.log(packets[0]);
const mxf = ffmpeg.dumpPackets(await readFile("clip.mxf"), "mxf");
console.log(mxf.streams.map(s => [s.index, s.codec_type, s.codec]));
const mkv = ffmpeg.dumpPackets(await readFile("clip.mkv"), "mkv");
console.log(mkv.tracks.map(t => [t.track_number, t.codec_type, t.codec]));
```

From a clean npm installation, point `moonrun` at the packaged CLI Wasm:

```sh
cli=node_modules/@milkbobo/ffmpeg.wasm/restricted.wasm
moonrun "$cli" -- remux ivf-to-webm clip.ivf clip.webm
moonrun "$cli" -- remux webm-to-ivf clip.webm clip.ivf
moonrun "$cli" -- remux ogg-vorbis input.ogg output.ogg
moonrun "$cli" -- remux ogg-speex input.spx output.spx
moonrun "$cli" -- remux ogg-theora input.ogv output.ogv
moonrun "$cli" -- remux mpeg-to-lxf input.m2v output.lxf
moonrun "$cli" -- remux mjpeg-to-lxf input.mjpeg output.lxf
moonrun "$cli" -- remux flac-to-ogg-flac input.flac output.oga
moonrun "$cli" -- remux mov-pcm-to-caf input.mov output.caf
moonrun "$cli" -- dump-packets ivf clip.ivf
moonrun "$cli" -- dump-packets webm clip.webm > packets.json
moonrun "$cli" -- dump-packets ogg input.ogg > packets.json
moonrun "$cli" -- dump-packets mxf input.mxf > packets.json
moonrun "$cli" -- dump-packets mxf:1 input.mxf > audio-packets.json
moonrun "$cli" -- dump-packets mkv input.mkv > tracks.json
moonrun "$cli" -- dump-packets mkv:2 input.mkv > track2.json
```

The CLI writes remuxed bytes to the output path and prints packet metadata as
JSON on stdout for `dump-packets`.
