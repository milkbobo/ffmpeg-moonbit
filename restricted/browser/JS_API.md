# JavaScript API guide

Install `npm install @milkbobo/ffmpeg.wasm@9.0.8`. Use Node.js 24 or a browser with WebAssembly GC and JavaScript string builtins. Initialize once with `await createFFmpeg()`. Pass a Wasm URL to `createFFmpeg(url)` when your browser build serves the binary at a custom path.

Calls are synchronous after initialization. File inputs accept `Uint8Array`, Node.js `Buffer` or `ArrayBuffer`. A method returning `Uint8Array` can be passed directly to Node.js `writeFile` or used to create a browser `Blob`. Methods returning `info` alongside media bytes provide format metadata that you can use in a subsequent call. Wasm operation failures throw with a `code` and message. JavaScript argument validation can throw `TypeError` or `RangeError`.

## Node.js examples

```js
import { readFile, writeFile } from "node:fs/promises";
import { createFFmpeg } from "@milkbobo/ffmpeg.wasm";

const ffmpeg = await createFFmpeg();

const image = ffmpeg.decode(await readFile("input.png"));
await writeFile("copy.png", ffmpeg.encodeImage(image.data, {
  format: "png",
  pixelFormat: image.info.pixel_format,
  width: image.info.width,
  height: image.info.height,
}));

const wav = await readFile("speech.wav");
const filtered = ffmpeg.wavFilter(wav, "volume=0.5");
await writeFile("quiet.wav", filtered.data);

const ivf = await readFile("clip.ivf");
await writeFile("clip.webm", ffmpeg.remux(ivf, "ivf-to-webm"));
const { packets, time_base_num, time_base_den } = ffmpeg.dumpPackets(ivf, "ivf");
console.log(packets[0], time_base_num, time_base_den);
```

## Browser example

```js
import { createFFmpeg } from "@milkbobo/ffmpeg.wasm";

const ffmpeg = await createFFmpeg();
const response = await fetch("/media/example.png");
if (!response.ok) throw new Error(`HTTP ${response.status}`);
console.log(ffmpeg.probe(await response.arrayBuffer()));
```

For native browser modules, serve the package's `index.mjs`, `client.mjs`, and `browser.wasm` together over HTTP and import from the URL of `index.mjs`.

## Method reference

Each row shows the JavaScript signature. The linked format contract explains parameters, inputs and outputs, supported directions and formats, and includes usage examples. Frame arrays and packet arrays are ordered according to the linked method's contract.

### Install and run

[Parameters, formats, return values and examples](README.md#install-and-run)

| Method | Result |
| --- | --- |
| `decode(input)` | See format contract |
| `encodeImage(input, { format = "png", pixelFormat = "rgba", width, height, quality = 85, compression = "", dpi = 72, software = "", rle = true, palette = undefined })` | `Uint8Array` |
| `probe(input)` | See format contract |

### Image operations

[Parameters, formats, return values and examples](README.md#image-operations)

| Method | Result |
| --- | --- |
| `decodeImageAs(input, { format })` | See format contract |

### Animation operations

[Parameters, formats, return values and examples](README.md#animation-operations)

| Method | Result |
| --- | --- |
| `decodeAnimation(input)` | See format contract |
| `encodeApng(frames, { width, height, pixelFormat = "rgba", delays, loopCount = 0 })` | `Uint8Array` |
| `encodeGif(frames, { width, height, delays, loopCount = 0 })` | `Uint8Array` |

### Video frame decoding

[Parameters, formats, return values and examples](README.md#video-frame-decoding)

| Method | Result |
| --- | --- |
| `decodeVideoFrame(input, { index = 0 } = {})` | See format contract |
| `decodeVideoFrames(input)` | See format contract |
| `oggTheoraRemux(input, { tags } = {})` | `Uint8Array` |

### H.263 and H.261 frame decoding

[Parameters, formats, return values and examples](README.md#h263-and-h261-frame-decoding)

| Method | Result |
| --- | --- |
| `decodeH261Frame(input, { index = 0 } = {})` | See format contract |
| `decodeH261Frames(input)` | See format contract |
| `decodeH263Frame(input, { index = 0 } = {})` | See format contract |
| `decodeH263Frames(input)` | See format contract |

### ASF WMV1/WMV2 and MSMPEG4 video decoding

[Parameters, formats, return values and examples](README.md#asf-wmv1wmv2-and-msmpeg4-video-decoding)

| Method | Result |
| --- | --- |
| `decodeWmvFrames(input)` | See format contract |

### QuickTime/MOV video decoding

[Parameters, formats, return values and examples](README.md#quicktimemov-video-decoding)

| Method | Result |
| --- | --- |
| `decodeMovFrames(input)` | See format contract |

### AVI video decoding

[Parameters, formats, return values and examples](README.md#avi-video-decoding)

| Method | Result |
| --- | --- |
| `decodeAviFrames(input)` | See format contract |

### RealMedia / RealVideo decoding

[Parameters, formats, return values and examples](README.md#realmedia--realvideo-decoding)

| Method | Result |
| --- | --- |
| `decodeRmFrames(input)` | See format contract |

### Raw DV video decoding

[Parameters, formats, return values and examples](README.md#raw-dv-video-decoding)

| Method | Result |
| --- | --- |
| `decodeDvFrames(input)` | See format contract |

### FLV video decoding (FLV1 and Flash Screen Video)

[Parameters, formats, return values and examples](README.md#flv-video-decoding-flv1-and-flash-screen-video)

| Method | Result |
| --- | --- |
| `decodeFlvFrames(input)` | See format contract |

### MPEG-4 Part 2 video decoding (.m4v)

[Parameters, formats, return values and examples](README.md#mpeg-4-part-2-video-decoding-m4v)

| Method | Result |
| --- | --- |
| `decodeMkvFrames(input)` | See format contract |
| `decodeFfv1Frames(input)` | Decode the first Matroska FFV1 track into native frames and metadata |
| `ffv1Y4mToMkv(input, { version, coder, gopSize, twoPass }?)` | Encode planar Y4M to FFV1 in Matroska |
| `ffv1RawToMkv(input, { pixelFormat, width, height, frameRateNum, frameRateDen, coder, gopSize, twoPass })` | Encode little-endian float or RGGB Bayer frames to FFV1 v4 in Matroska |
| `decodeMpeg4Frames(input)` | See format contract |
| `mjpegToMkv(input, { frameDurationMs = 40 } = {})` | `Uint8Array` |
| `mkvToM4v(input)` | `Uint8Array` |
| `mkvToMjpeg(input)` | `Uint8Array` |
| `mkvToPng(input)` | `Uint8Array` |
| `mpeg4ToMkv(input)` | `Uint8Array` |
| `mpegToMkv(input)` | `Uint8Array` |
| `pngToMkv(input, { frameDurationMs = 40 } = {})` | `Uint8Array` |

### Beam Software SIFF VBV1 video decoding

[Parameters, formats, return values and examples](README.md#beam-software-siff-vbv1-video-decoding)

| Method | Result |
| --- | --- |
| `decodeSiffFrames(input)` | See format contract |

### LXF video decoding (DV and MJPEG)

[Parameters, formats, return values and examples](README.md#lxf-video-decoding-dv-and-mjpeg)

| Method | Result |
| --- | --- |
| `decodeLxfFrames(input)` | See format contract |
| `argbToLxf(input, { width, height, wav })` | LXF tag 7 with tightly packed ARGB8888 pictures and optional PCM |
| `decodeLxfArgbFrames(input, { width, height })` | `{ info, frames }` with intact ARGB bytes |
| `dvToLxf(input)` | `Uint8Array` |
| `mjpegToLxf(input)` | `Uint8Array` |
| `mpegToLxf(input)` | `Uint8Array` |
| `wavVideoToLxf(wav, video)` | `Uint8Array` |

### AVI video muxing (MJPEG, MPEG-1/2, MPEG-4 and DV)

[Parameters, formats, return values and examples](README.md#avi-video-muxing-mjpeg-mpeg-12-mpeg-4-and-dv)

| Method | Result |
| --- | --- |
| `dvToAvi(input)` | `Uint8Array` |
| `mjpegToAvi(input, { frameDurationMs = 40 } = {})` | `Uint8Array` |
| `mpeg4ToAvi(input)` | `Uint8Array` |
| `mpegToAvi(input)` | `Uint8Array` |
| `wavVideoToAvi(wav, video, { tags } = {})` | `Uint8Array` |

### Westwood Studios VQA video decoding

[Parameters, formats, return values and examples](README.md#westwood-studios-vqa-video-decoding)

| Method | Result |
| --- | --- |
| `decodeWsvqaFrames(input)` | See format contract |

### Audio operations

[Parameters, formats, return values and examples](README.md#audio-operations)

| Method | Result |
| --- | --- |
| `aiffToWav(input)` | `Uint8Array` |
| `auToWav(input)` | `Uint8Array` |
| `encodeWav(input, { channels, sampleRate, bitsPerSample })` | `Uint8Array` |
| `flacReadTags(input)` | See format contract |
| `flacSetTags(input, tags = {})` | `Uint8Array` |
| `flacToOggFlac(input)` | `Uint8Array` |
| `flacToWav(input)` | `Uint8Array` |
| `mkvAddTags(input, tags = {})` | `Uint8Array` |
| `mkvReadTags(input)` | See format contract |
| `mkvSetTags(input, tags = {})` | `Uint8Array` |
| `mp3ReadId3v1(input)` | See format contract |
| `mp3ReadTags(input)` | See format contract |
| `mp3SetId3v1(input, tags = {})` | `Uint8Array` |
| `mp3SetTags(input, tags = {}, { writeId3v1 = false } = {})` | See format contract |
| `mpegAudioToWav(input)` | `Uint8Array` |
| `oggFlacToFlac(input)` | `Uint8Array` |
| `oggFlacToMkv(input)` | `Uint8Array` |
| `oggFlacToMov(input)` | `Uint8Array` |
| `oggFlacToWav(input)` | `Uint8Array` |
| `oggSpeexRemux(input, { tags } = {})` | `Uint8Array` |
| `oggSpeexToWav(input)` | `Uint8Array` |
| `oggVorbisRemux(input, { tags } = {})` | `Uint8Array` |
| `oggVorbisToWav(input)` | `Uint8Array` |
| `toWav16(input)` | See format contract |
| `w64ReadTags(input)` | See format contract |
| `w64SetTags(input, { title = "", artist = "", album = "", comment = "", date = "", genre = "", copyright = "", language = "", track = "", encoder = "", encodedBy = "", timecode = "", } = {})` | `Uint8Array` |
| `w64ToWav(input)` | `Uint8Array` |
| `wavReadBext(input)` | See format contract |
| `wavReadTags(input)` | See format contract |
| `wavSetBext(input, options = {})` | `Uint8Array` |
| `wavSetTags(input, { title = "", artist = "", album = "", comment = "", date = "", genre = "", copyright = "", language = "", track = "", encoder = "", encodedBy = "", timecode = "", } = {})` | `Uint8Array` |
| `wavToAiff(input, { codec = "pcm" } = {})` | `Uint8Array` |
| `wavToAu(input)` | `Uint8Array` |
| `wavToFlac(input)` | `Uint8Array` |
| `wavToOggFlac(input)` | `Uint8Array` |
| `wavToOggSpeex(input, { quality = 8 } = {})` | `Uint8Array` |
| `wavToOggVorbis(input, { quality = 8 } = {})` | `Uint8Array` |
| `wavToW64(input)` | `Uint8Array` |
| `wavToWavpack(input, { tags } = {})` | `Uint8Array` |
| `wavpackReadTags(input)` | See format contract |
| `wavpackSetTags(input, tags = {})` | `Uint8Array` |

### Lossless and archival audio decoding

[Parameters, formats, return values and examples](README.md#lossless-and-archival-audio-decoding)

| Method | Result |
| --- | --- |
| `apeToWav(input)` | `Uint8Array` |
| `mpc7ToWav(input)` | `Uint8Array` |
| `mpc8ToWav(input)` | `Uint8Array` |
| `qoaToWav(input)` | `Uint8Array` |
| `shortenToWav(input)` | `Uint8Array` |
| `ttaToWav(input)` | `Uint8Array` |
| `wavpackToWav(input)` | `Uint8Array` |

### Audio encoding

[Parameters, formats, return values and examples](README.md#audio-encoding)

| Method | Result |
| --- | --- |
| `adpcmWavToWav(input)` | `Uint8Array` |
| `roqDpcmToWav(input, { channels = 2, sampleRate = 48000 } = {})` | `Uint8Array` |
| `wavToAdpcmWav(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {})` | `Uint8Array` |
| `wavToAvi(input, { tags } = {})` | `Uint8Array` |
| `wavToMp2(input, { bitRate = 192000 } = {})` | `Uint8Array` |
| `wavToMp3(input, { bitRate = 128000, xing = false, title = "", artist = "", album = "" } = {})` | `Uint8Array` |
| `wavToMp3Vbr(input, { quality = 5, xing = false, title = "", artist = "", album = "" } = {})` | `Uint8Array` |
| `wavToQoa(input)` | `Uint8Array` |
| `wavToRoqDpcm(input)` | `Uint8Array` |
| `wavToTta(input)` | `Uint8Array` |

### PCM, telephony and bit-packed audio codecs

[Parameters, formats, return values and examples](README.md#pcm-telephony-and-bit-packed-audio-codecs)

| Method | Result |
| --- | --- |
| `alawToWav(input, { channels = 1, sampleRate = 8000 } = {})` | `Uint8Array` |
| `dfpwmToWav(input, { sampleRate = 48000 } = {})` | `Uint8Array` |
| `g722ToWav(input)` | `Uint8Array` |
| `g726ToWav(input, { bits = 4, sampleRate = 8000, littleEndian = false } = {})` | `Uint8Array` |
| `gsmToWav(input, { sampleRate = 8000, wav49 = false } = {})` | `Uint8Array` |
| `mulawToWav(input, { channels = 1, sampleRate = 8000 } = {})` | `Uint8Array` |
| `wavToAlaw(input)` | `Uint8Array` |
| `wavToDfpwm(input)` | `Uint8Array` |
| `wavToG722(input)` | `Uint8Array` |
| `wavToG726(input, { bits = 4, littleEndian = false } = {})` | `Uint8Array` |
| `wavToGsm(input, { wav49 = false } = {})` | `Uint8Array` |
| `wavToMulaw(input)` | `Uint8Array` |

### Lossless speech and DSD decoders

[Parameters, formats, return values and examples](README.md#lossless-speech-and-dsd-decoders)

| Method | Result |
| --- | --- |
| `dffToWav(input)` | `Uint8Array` |
| `dsfToWav(input)` | `Uint8Array` |
| `g7231ToWav(input)` | `Uint8Array` |
| `mlpToWav(input)` | `Uint8Array` |
| `truehdToWav(input)` | `Uint8Array` |

### Still image tracks and subtitle muxing

[Parameters, formats, return values and examples](README.md#still-image-tracks-and-subtitle-muxing)

| Method | Result |
| --- | --- |
| `imagesToMkv(frames, { codec = "png", width, height, frameDurationMs = 1000 } = {})` | `Uint8Array` |
| `imagesToMp4(frames, { codec = "png", width, height, frameDurationMs = 1000 } = {})` | `Uint8Array` |
| `subtitlesToMkv(input, { from = "srt", language = "und" } = {})` | `Uint8Array` |
| `subtitlesToMp4(input, { from = "srt", language = "eng" } = {})` | `Uint8Array` |

### xWMA decoding

[Parameters, formats, return values and examples](README.md#xwma-decoding)

| Method | Result |
| --- | --- |
| `wmaToWav(input)` | `Uint8Array` |
| `wmalosslessToWav(input)` | `Uint8Array` |
| `wmaproToWav(input)` | `Uint8Array` |
| `wmavoiceToWav(input)` | `Uint8Array` |
| `xwmaToWav(input)` | `Uint8Array` |

### WMA encoding

[Parameters, formats, return values and examples](README.md#wma-encoding)

| Method | Result |
| --- | --- |
| `wavToWma(input, { version = 2, bitRate = 128000 } = {})` | `Uint8Array` |

### ATRAC1 audio

[Parameters, formats, return values and examples](README.md#atrac1-audio)

| Method | Result |
| --- | --- |
| `aeaToWav(input)` | `Uint8Array` |

### CAF / ALAC audio

[Parameters, formats, return values and examples](README.md#caf--alac-audio)

| Method | Result |
| --- | --- |
| `aiffIma4ToCaf(input)` | `Uint8Array` |
| `aiffIma4ToMov(input)` | `Uint8Array` |
| `aiffPcmToCaf(input)` | `Uint8Array` |
| `aiffPcmToMkv(input)` | `Uint8Array` |
| `aiffPcmToMov(input)` | `Uint8Array` |
| `cafAlacToM4a(input)` | `Uint8Array` |
| `cafAlacToMkv(input)` | `Uint8Array` |
| `cafAlacToWav(input)` | `Uint8Array` |
| `cafIma4ToAiff(input)` | `Uint8Array` |
| `cafIma4ToMov(input)` | `Uint8Array` |
| `cafIma4ToWav(input)` | `Uint8Array` |
| `cafPcmToAiff(input)` | `Uint8Array` |
| `cafPcmToMkv(input)` | `Uint8Array` |
| `cafPcmToMov(input)` | `Uint8Array` |
| `cafPcmToWav(input)` | `Uint8Array` |
| `mkvAlacToCaf(input)` | `Uint8Array` |
| `mkvAlacToM4a(input)` | `Uint8Array` |
| `mkvAlacToWav(input)` | `Uint8Array` |
| `mkvFlacToFlac(input)` | `Uint8Array` |
| `mkvFlacToMov(input)` | `Uint8Array` |
| `mkvFlacToOggFlac(input)` | `Uint8Array` |
| `mkvFlacToWav(input)` | `Uint8Array` |
| `mkvMp3ToWav(input)` | `Uint8Array` |
| `mkvMpegAudioToRaw(input)` | `Uint8Array` |
| `mkvMpegAudioToWav(input)` | `Uint8Array` |
| `mkvPcmToAiff(input)` | `Uint8Array` |
| `mkvPcmToCaf(input)` | `Uint8Array` |
| `mkvPcmToMov(input)` | `Uint8Array` |
| `mkvPcmToWav(input)` | `Uint8Array` |
| `mkvSpeexToOgg(input)` | `Uint8Array` |
| `mkvSpeexToWav(input)` | `Uint8Array` |
| `mkvTtaToTta(input)` | `Uint8Array` |
| `mkvTtaToWav(input)` | `Uint8Array` |
| `mkvVorbisToOgg(input)` | `Uint8Array` |
| `mkvVorbisToWav(input)` | `Uint8Array` |
| `mkvWavpackToWav(input)` | `Uint8Array` |
| `mkvWavpackToWavpack(input)` | `Uint8Array` |
| `movFlacToFlac(input)` | `Uint8Array` |
| `movFlacToMkv(input)` | `Uint8Array` |
| `movFlacToOggFlac(input)` | `Uint8Array` |
| `movFlacToWav(input)` | `Uint8Array` |
| `movGsmToRaw(input)` | `Uint8Array` |
| `movGsmToWav(input)` | `Uint8Array` |
| `movIma4ToAiff(input)` | `Uint8Array` |
| `movIma4ToCaf(input)` | `Uint8Array` |
| `movIma4ToWav(input)` | `Uint8Array` |
| `movMp3ToRaw(input)` | `Uint8Array` |
| `movMp3ToWav(input)` | `Uint8Array` |
| `movPcmToAiff(input)` | `Uint8Array` |
| `movPcmToCaf(input)` | `Uint8Array` |
| `movPcmToMkv(input)` | `Uint8Array` |
| `movPcmToWav(input)` | `Uint8Array` |
| `mp4AlacToCaf(input)` | `Uint8Array` |
| `mp4AlacToM4a(input)` | `Uint8Array` |
| `mp4AlacToMkv(input)` | `Uint8Array` |
| `mp4AlacToWav(input)` | `Uint8Array` |
| `wavToCafAlac(input)` | `Uint8Array` |
| `wavToCafIma4(input)` | `Uint8Array` |
| `wavToCafPcm(input)` | `Uint8Array` |
| `wavToM4aAlac(input)` | `Uint8Array` |
| `wavToMovAlac(input)` | `Uint8Array` |
| `wavToMovFlac(input)` | `Uint8Array` |
| `wavToMovIma4(input)` | `Uint8Array` |
| `wavToMovPcm(input)` | `Uint8Array` |

### SWF audio muxing

[Parameters, formats, return values and examples](README.md#swf-audio-muxing)

| Method | Result |
| --- | --- |
| `wavToFlv(input, { codec = "mp3", bitRate = 128000 } = {})` | `Uint8Array` |
| `wavToSwf(input, { bitRate = 128000, avm2 = false, codec = "mp3" } = {})` | `Uint8Array` |

### Checksums

[Parameters, formats, return values and examples](README.md#checksums)

| Method | Result |
| --- | --- |
| `crc32(input)` | See format contract |
| `md5(input)` | See format contract |

### More audio containers

[Parameters, formats, return values and examples](README.md#more-audio-containers)

| Method | Result |
| --- | --- |
| `apcToWav(input)` | `Uint8Array` |
| `atrac3ToWav(input)` | `Uint8Array` |
| `avrToWav(input)` | `Uint8Array` |
| `derfToWav(input)` | `Uint8Array` |
| `epafToWav(input)` | `Uint8Array` |
| `flacToMkv(input)` | `Uint8Array` |
| `flacToMov(input)` | `Uint8Array` |
| `flvAudioToWav(input)` | `Uint8Array` |
| `ircamToWav(input)` | `Uint8Array` |
| `lxfAudioToWav(input)` | `Uint8Array` |
| `maudToWav(input)` | `Uint8Array` |
| `mkvAdpcmImaToWav(input)` | `Uint8Array` |
| `mkvAdpcmMsToWav(input)` | `Uint8Array` |
| `mkvAdpcmToWav(input)` | `Uint8Array` |
| `mkvAlawToWav(input)` | `Uint8Array` |
| `mkvG722ToWav(input)` | `Uint8Array` |
| `mkvG726ToWav(input)` | `Uint8Array` |
| `mkvGsmToWav(input)` | `Uint8Array` |
| `mkvMulawToWav(input)` | `Uint8Array` |
| `mkvWmaToWav(input)` | `Uint8Array` |
| `mmfToWav(input)` | `Uint8Array` |
| `mp2ToMkv(input)` | `Uint8Array` |
| `mp3ToMkv(input)` | `Uint8Array` |
| `msnsirenToWav(input)` | `Uint8Array` |
| `omaAtrac3ToWav(input)` | `Uint8Array` |
| `omaToWav(input)` | `Uint8Array` |
| `pvfToWav(input)` | `Uint8Array` |
| `realmediaAtrac3ToWav(input)` | `Uint8Array` |
| `realmediaRa144ToWav(input)` | `Uint8Array` |
| `sdsToWav(input)` | `Uint8Array` |
| `siffAudioToWav(input)` | `Uint8Array` |
| `solToWav(input)` | `Uint8Array` |
| `soxToWav(input)` | `Uint8Array` |
| `spdifToWav(input)` | `Uint8Array` |
| `speexToMkv(input)` | `Uint8Array` |
| `sphereToWav(input)` | `Uint8Array` |
| `svxToWav(input)` | `Uint8Array` |
| `swfAudioToWav(input)` | `Uint8Array` |
| `ttaToMkv(input)` | `Uint8Array` |
| `vocToWav(input)` | `Uint8Array` |
| `vorbisToMkv(input)` | `Uint8Array` |
| `wadyToWav(input)` | `Uint8Array` |
| `wavToIrcam(input, { codec = "pcm_s16le" } = {})` | `Uint8Array` |
| `wavToLxf(input)` | `Uint8Array` |
| `wavToMkvAdpcm(input, { codec = "adpcm_yamaha", blockSize = 1024 } = {})` | `Uint8Array` |
| `wavToMkvAdpcmIma(input, { blockSize = 1024 } = {})` | `Uint8Array` |
| `wavToMkvAdpcmMs(input, { blockSize = 1024 } = {})` | `Uint8Array` |
| `wavToMkvAlac(input)` | `Uint8Array` |
| `wavToMkvAlaw(input)` | `Uint8Array` |
| `wavToMkvFlac(input)` | `Uint8Array` |
| `wavToMkvG722(input)` | `Uint8Array` |
| `wavToMkvG726(input, { bits = 4 } = {})` | `Uint8Array` |
| `wavToMkvGsm(input)` | `Uint8Array` |
| `wavToMkvMp2(input, { bitRate = 192000 } = {})` | `Uint8Array` |
| `wavToMkvMp3(input, { bitRate = 128000 } = {})` | `Uint8Array` |
| `wavToMkvMulaw(input)` | `Uint8Array` |
| `wavToMkvPcm(input)` | `Uint8Array` |
| `wavToMkvTta(input)` | `Uint8Array` |
| `wavToMkvVorbis(input)` | `Uint8Array` |
| `wavToMkvWavpack(input)` | `Uint8Array` |
| `wavToMkvWma(input, { version = 2, bitRate = 128000 } = {})` | `Uint8Array` |
| `wavToRm(input)` | `Uint8Array` |
| `wavToSox(input, { bigEndian = false } = {})` | `Uint8Array` |
| `wavToSphere(input, { codec = "pcm_s16le" } = {})` | `Uint8Array` |
| `wavToWve(input)` | `Uint8Array` |
| `wavpackToMkv(input)` | `Uint8Array` |
| `wsdToWav(input)` | `Uint8Array` |
| `wsvqaAudioToWav(input)` | `Uint8Array` |
| `wveToWav(input)` | `Uint8Array` |
| `xwmaToMkv(input)` | `Uint8Array` |

### WAV container and telephony writers

[Parameters, formats, return values and examples](README.md#wav-container-and-telephony-writers)

| Method | Result |
| --- | --- |
| `wavToAuG722(input)` | `Uint8Array` |
| `wavToAuG726le(input, { bits = 4 } = {})` | `Uint8Array` |
| `wavToAvr(input, { bits = 16, signed = true } = {})` | `Uint8Array` |
| `wavToCafAdpcm(input, { codec = "adpcm_ima_wav" } = {})` | `Uint8Array` |
| `wavToCafFlac(input, { bits = 24 } = {})` | `Uint8Array` |
| `wavToCafGsm(input, { wav49 = false } = {})` | `Uint8Array` |
| `wavToCafMp2(input)` | `Uint8Array` |
| `wavToCafMp3(input)` | `Uint8Array` |
| `wavToCafSamples(input, { codec = "pcm_f32le" } = {})` | `Uint8Array` |
| `wavToMaud(input, { codec = "pcm_s16be" } = {})` | `Uint8Array` |
| `wavToMmf(input)` | `Uint8Array` |
| `wavToMovGsm(input)` | `Uint8Array` |
| `wavToSvx(input, { bits = 8 } = {})` | `Uint8Array` |
| `wavToVoc(input, { codec = "pcm_s16le" } = {})` | `Uint8Array` |
| `wavToW64Adpcm(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {})` | `Uint8Array` |
| `wavToW64Samples(input, { codec = "pcm_f64le" } = {})` | `Uint8Array` |
| `wavToWavDfpwm(input, { wave64 = false } = {})` | `Uint8Array` |
| `wavToWavFlac(input, { bits = 24, wave64 = false } = {})` | `Uint8Array` |
| `wavToWavG722(input)` | `Uint8Array` |
| `wavToWavG726(input, { bits = 4 } = {})` | `Uint8Array` |
| `wavToWavGsm49(input, { wave64 = false } = {})` | `Uint8Array` |

### Block and packet audio codecs

[Parameters, formats, return values and examples](README.md#block-and-packet-audio-codecs)

| Method | Result |
| --- | --- |
| `aptxToWav(input, { sampleRate = 44100 } = {})` | `Uint8Array` |
| `blurayLpcmToWav(input)` | `Uint8Array` |
| `daudToWav(input, { channels = 6, sampleRate = 96000 } = {})` | `Uint8Array` |
| `dvdLpcmToWav(input)` | `Uint8Array` |
| `planarS16beToWav(input, { channels = 2, sampleRate = 48000 } = {})` | `Uint8Array` |
| `planarS16leToWav(input, { channels = 2, sampleRate = 48000 } = {})` | `Uint8Array` |
| `ra144ToWav(input, { sampleRate = 8000 } = {})` | `Uint8Array` |
| `ra288ToWav(input, { sampleRate = 8000 } = {})` | `Uint8Array` |
| `s302mToWav(input)` | `Uint8Array` |
| `sbcToWav(input)` | `Uint8Array` |
| `wavToAptx(input)` | `Uint8Array` |
| `wavToBlurayLpcm(input, { bits = 24 } = {})` | `Uint8Array` |
| `wavToDaud(input)` | `Uint8Array` |
| `wavToS302m(input, { bits = 24 } = {})` | `Uint8Array` |
| `wavToSbc(input, { msbc = false, bitRate = 128000, maxDelay = 13000, bitpool = 0 } = {})` | `Uint8Array` |

### Raw video container operations

[Parameters, formats, return values and examples](README.md#raw-video-container-operations)

| Method | Result |
| --- | --- |
| `decodeMjpegFrames(input)` | See format contract |
| `decodeTiffPages(input)` | See format contract |
| `filterVideoFrame(input, { width, height, pixelFormat = "yuv420p", filters } = {})` | See format contract |
| `image2Split(input, { codec = "auto" } = {})` | See format contract |
| `ivfDecode(input)` | See format contract |
| `ivfEncode(frames, { codec, width, height, timeBaseNum = 1, timeBaseDen = 30 })` | See format contract |
| `ivfToWebm(input)` | `Uint8Array` |
| `webmToIvf(input)` | `Uint8Array` |
| `y4mDecode(input)` | See format contract |
| `y4mEncode(frames, { width, height, pixelFormat = "yuv420p", frameRateNum = 25, frameRateDen = 1 })` | `Uint8Array` |
| `y4mFilter(input, filters)` | See format contract |

### File tools

[Parameters, formats, return values and examples](README.md#file-tools)

| Method | Result |
| --- | --- |
| `compressZlib(input)` | `Uint8Array` |
| `convertSubtitles(input, { from, to })` | `Uint8Array` |
| `decompressZlib(input, { maxOutputBytes })` | `Uint8Array` |
| `extractCover(input)` | See format contract |
| `faststart(input)` | `Uint8Array` |

### Audio filter chains

[Parameters, formats, return values and examples](README.md#audio-filter-chains)

| Method | Result |
| --- | --- |
| `wavFilter(input, filters, { sidechains = [] } = {})` | See format contract |

### MXF OP1a metadata and audio

[Parameters, formats, return values and examples](README.md#mxf-op1a-metadata-and-audio)

| Method | Result |
| --- | --- |
| `mxfMetadata(input)` | See format contract |
| `mxfToWav(input)` | `Uint8Array` |
| `dvToMxf(input, { wav }?)` | MXF OP1a with a DV picture track and optional 48 kHz PCM |
| `mpeg2ToMxf(input, { wav }?)` | MXF OP1a with an MPEG-2 picture track and optional 48 kHz PCM |

### MXF primer tags

[Parameters, formats, return values and examples](README.md#mxf-primer-tags)

| Method | Result |
| --- | --- |
| `mxfPrimerTags()` | See format contract |

### Repackage coded streams and inspect video packets

[Parameters, formats, return values and examples](README.md#repackage-coded-streams-and-inspect-video-packets)

| Method | Result |
| --- | --- |
| `dumpPackets(input, format)` | See format contract |
| `remux(input, route)` | `Uint8Array` |
