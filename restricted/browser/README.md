# @milkbobo/ffmpeg.wasm

A WebAssembly build of the reviewed MoonFFmpeg image, audio, Ogg Theora video and file tools. This package does not include H.264, HEVC, AV1, VP9, AAC, Opus, or AC-3 codecs.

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

- **`probe(input)`** returns `{ format, streams }`. Image streams report dimensions and native pixel format. WAV and Wave64 report codec, channels, sample rate, and duration in seconds. The Wave64 probe accepts integer PCM, float PCM and G.711.
- **`decode(input)`** returns `{ info, data }` for PNG/APNG (default image), QOI, PNM (PBM/PGM/PPM/PAM), BMP, PCX, GIF (first frame), DPX, SGI, Sun Raster, TIFF, DDS, Radiance HDR and JPEG 2000 Part 1. It also extracts raw, interleaved PCM from integer WAV. Read `info.pixel_format` before using the raw pixels. Indexed PNG places RGBA palette entries after the index plane. Other indexed formats retain their native palette layout. HDR uses planar green, blue and red float32 little-endian samples. JPEG 2000 may return packed or concatenated planar samples.
- **`encodeImage(pixels, { format, pixelFormat, width, height })`** needs the native layout accepted by the selected encoder. Dimensions are positive integers. The table gives an example of a compatible layout for each output. Each array row must already have that layout. Convert RGB to BGR by exchanging the first and third component of each pixel if necessary.

| `format` | Example `pixelFormat` | Example byte layout |
| --- | --- | --- |
| `png` | `rgba` | R, G, B, A per pixel |
| `qoi` | `rgb24` | R, G, B per pixel. Also supports `rgba`. |
| `bmp`, `tga`, `sunrast` | `bgr24` | B, G, R per pixel |
| `pcx`, `dpx`, `sgi`, `tiff`, `pnm` | `rgb24` | R, G, B per pixel |
| `hdr` | `gbrpf32le` | Three tightly packed float32 little-endian planes in G, B, R order |

## Video frame decoding

**`decodeVideoFrame(input, { index })`** decodes one zero-based frame from an Ogg Theora stream. The decoder processes packets from the start through the requested frame. The returned `{ info, data }` contains tightly packed planar Y, Cb, Cr bytes, the visible dimensions, pixel format (`yuv420p`, `yuv422p` or `yuv444p`), frame index, frame-rate numerator and denominator, and keyframe flag. Invalid headers, damaged packets and an out-of-range index raise `DECODE_ERROR`.

```js
const video = await readFile("video.ogv");
const { info, data } = ffmpeg.decodeVideoFrame(video, { index: 3 });
console.log(info.width, info.height, info.pixel_format);
await writeFile("frame.yuv", data);
```

To extract the same frame with the CLI, run `moonrun "$cli" -- decode-video-frame video.ogv 3 frame.yuv`. Its JSON output describes the pixel layout.

## Release coverage

The npm API exposes the operations documented on this page. The source inventory contains additional codecs and container operations that still need JavaScript or CLI integration and validation, including MP1/MP2/MP3, Vorbis and telephony audio, most audio encoders, JPEG and JPEG-LS, animation encoding, and container read/write workflows. The source guide lists the libraries and their directional coverage.

## Audio operations

- **`encodeWav(samples, { channels, sampleRate, bitsPerSample })`** wraps interleaved raw PCM samples. Use unsigned samples for 8 bit and signed little-endian samples for 16, 24, or 32 bit. Provide the channel count and sample rate in Hz. Each sample frame must contain one sample per channel.
- **`toWav16(input)`** converts integer PCM WAV to signed 16-bit PCM WAV at the source rate. It returns `{ data, channels, sampleRate, duration }`. Duration is in seconds. The conversion rounds to nearest even and clips to the signed 16-bit range.
- **`wavToFlac(input)`** losslessly encodes an integer PCM WAV as native FLAC. Use 8-, 16-, 24-, or 32-bit PCM with one to eight channels. The encoded stream preserves the sample rate and PCM data.
- **`flacToWav(input)`** decodes native FLAC into an integer PCM WAV. It retains the source sample rate and channels. Sample depths other than 8, 16, 24 or 32 are left aligned in the next wider WAV sample width. Input file metadata is outside these sample conversion operations.

```js
const wav = await readFile("recording.wav");
const flac = ffmpeg.wavToFlac(wav);
await writeFile("recording.flac", flac);
await writeFile("roundtrip.wav", ffmpeg.flacToWav(flac));
await writeFile("16bit.wav", ffmpeg.toWav16(wav).data);
```

## File tools

- **`convertSubtitles(input, { from, to })`** reads UTF-8 SubRip (`srt`) or WebVTT (`vtt`) and writes UTF-8 in the selected format. It converts text and timing. Format-specific styling, cue settings and metadata may be lost on conversion.
- **`faststart(input)`** places the movie metadata box before media data in a supported MP4/ISO BMFF file and adjusts chunk offsets. It operates on container bytes without re-encoding media. Use a separate output file. Use a non-fragmented file with a single movie metadata box after its media data. An already optimized file raises an error.
- **`compressZlib(input)`** writes an RFC 1950 zlib stream from arbitrary bytes.
- **`decompressZlib(input, { maxOutputBytes })`** restores bytes from a zlib stream. Choose a positive byte limit appropriate for the data you expect. Invalid streams and expansions exceeding the limit raise errors.

```js
const captions = await readFile("captions.srt");
await writeFile("captions.vtt", ffmpeg.convertSubtitles(captions, { from: "srt", to: "vtt" }));
await writeFile("progressive.mp4", ffmpeg.faststart(await readFile("input.mp4")));
const compressed = ffmpeg.compressZlib(captions);
const restored = ffmpeg.decompressZlib(compressed, { maxOutputBytes: 1_048_576 });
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
moonrun "$cli" -- wav-to-flac recording.wav recording.flac
moonrun "$cli" -- flac-to-wav recording.flac restored.wav
moonrun "$cli" -- convert-subtitles srt vtt captions.srt captions.vtt
moonrun "$cli" -- faststart input.mp4 progressive.mp4
moonrun "$cli" -- zlib-compress pixels.raw pixels.zlib
moonrun "$cli" -- zlib-decompress 16777216 pixels.zlib restored.raw
```

`probe` prints the CLI's JSON metadata for inputs supported by `decode`. `decode` writes native pixels or PCM and prints metadata for interpreting the output. Change width and height in `encode-image` to match the raw input exactly. The WAV arguments are channels, sample rate in Hz, and bits per sample. The zlib limit counts uncompressed bytes.

## Corresponding source and additional library operations

The [lite-9.0.7 source tag](https://github.com/milkbobo/ffmpeg-moonbit/tree/lite-9.0.7) contains the independent `restricted/` source tree. The standalone MoonBit libraries there cover additional image profiles, audio and video codecs, container readers and writers, and shared DSP. The [MoonBit library guide](https://github.com/milkbobo/ffmpeg-moonbit/blob/lite-9.0.7/restricted/USAGE.md) gives package imports, entry points and buffer contracts. Only operations documented above are callable through the packaged Wasm entries.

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
