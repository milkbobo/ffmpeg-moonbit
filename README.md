# @milkbobo/ffmpeg.wasm

A MoonBit port of selected FFmpeg 9.0.3 image and PCM WAV tools, compiled to WebAssembly.

## Install

```sh
npm install @milkbobo/ffmpeg.wasm
```

The JavaScript API uses ES modules and runs in Node.js 24 or a browser that supports WebAssembly GC and JavaScript String Builtins. A browser bundler needs to serve the bundled `browser.wasm` asset. For a browser without a bundler, serve `index.mjs`, `client.mjs` and `browser.wasm` together over HTTP, then import `index.mjs` by URL. The JavaScript API runs without `moonrun`.

## JavaScript API

```js
import { createFFmpeg } from "@milkbobo/ffmpeg.wasm";

const ffmpeg = await createFFmpeg();
const input = new Uint8Array(await (await fetch("/example.ppm")).arrayBuffer());
const { info, data: pixels } = ffmpeg.decode(input);
const png = ffmpeg.encodeImage(pixels, {
  format: "png",
  pixelFormat: info.pixel_format,
  width: info.width,
  height: info.height,
});
```

In Node.js, use `await readFile(path)` from `node:fs/promises` for local input. All methods accept `Uint8Array` (including Node buffers) or `ArrayBuffer`. Output byte arrays are `Uint8Array`. Pass an explicit Wasm URL or the compiled Wasm bytes to `createFFmpeg(source)` if the asset is hosted separately.

| Method | Supported operations |
| --- | --- |
| `probe(input)` | Return format and stream metadata for PNG, QOI, PNM, integer PCM WAV and Wave64. Wave64 probing supports integer PCM, IEEE float and G.711. |
| `decode(input)` | Return `{ info, data }` with raw pixels from PNG, QOI or PNM (PBM, PGM, PPM and PAM), or raw samples from integer PCM WAV. Indexed PNG returns pixel indices followed by the RGBA palette. APNG input yields its default image. |
| `encodeImage(pixels, { format, pixelFormat, width, height })` | Encode raw pixels as PNG or QOI. QOI accepts `rgb24` or `rgba`. |
| `encodeWav(samples, { channels, sampleRate, bitsPerSample })` | Wrap raw integer PCM samples in WAV at 8, 16, 24 or 32 bits per sample. |
| `toWav16(input)` | Convert integer PCM WAV to 16-bit WAV at the original sample rate. Return `{ data, channels, sampleRate, duration }`. |

## CLI

```sh
moonrun node_modules/@milkbobo/ffmpeg.wasm/restricted.wasm -- --help
```

The `moonrun` CLI provides `probe` and `decode` for PNG, QOI, PNM and integer PCM WAV, `encode-image` for PNG and QOI, and `encode-wav` for integer PCM WAV.

## Corresponding source

The npm package homepage points to the GitHub tag containing the restricted source snapshot and build configuration for that version.

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
moon build --target wasm-gc --release --target-dir _build/restricted-browser restricted/browser
```

The release toolchain is `moon` and `moonrun` 0.1.20261126 with `moonc` v1.0.0-rc1+3c0520448. Compiler and environment differences can change the output bytes.

## License

LGPL-2.1-or-later. See the included license texts, `LICENSE.md`, `LEGAL.md` and `NOTICE`. FFmpeg is a trademark of Fabrice Bellard. This independent port is unaffiliated with the FFmpeg project.
