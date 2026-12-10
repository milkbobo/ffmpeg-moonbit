# ffmpeg-wasm

A MoonBit port of selected FFmpeg 9.0.3 image and PCM WAV tools, compiled to WebAssembly.

## Commands

| Command | Supported operations |
| --- | --- |
| `probe INPUT` | Report image dimensions and pixel format, or WAV sample rate, channels, bit depth and sample count. |
| `decode INPUT OUTPUT.raw` | Extract raw pixels from PNG, QOI or PNM (PBM, PGM, PPM and PAM), or raw samples from integer PCM WAV. |
| `encode-image png\|qoi PIX_FMT WIDTH HEIGHT INPUT.raw OUTPUT` | Encode raw pixels as PNG or QOI. |
| `encode-wav CHANNELS RATE BITS INPUT.pcm OUTPUT.wav` | Wrap raw integer PCM samples in a WAV file. Supported bit depths are 8, 16, 24 and 32. |

PNG input can read the default image of an APNG file. Indexed PNG decoding emits pixel indices followed by the RGBA palette.

## Run

Install the [MoonBit toolchain](https://www.moonbitlang.com/) for `moonrun`, then run the packaged module from your project directory.

```sh
npm install ffmpeg-wasm@9.0.3
moonrun node_modules/ffmpeg-wasm/restricted.wasm -- --help
moonrun node_modules/ffmpeg-wasm/restricted.wasm probe input.png
```

## Corresponding source

The [lite-9.0.3 GitHub tag](https://github.com/milkbobo/ffmpeg-moonbit/tree/lite-9.0.3) contains the restricted source snapshot and build configuration for this package.

From the root of the tagged snapshot, use `moon` and `moonrun` 0.1.20261126 with `moonc` v1.0.0-rc1+3c0520448.

```sh
moon build --target wasm --release --target-dir _build/restricted restricted/cmd/restricted
moonrun _build/restricted/wasm/release/build/restricted/cmd/restricted/restricted.wasm -- --help
```

Compiler and environment differences can change the output bytes.

## License

LGPL-2.1-or-later. See the included license texts, `LICENSE.md`, `LEGAL.md` and `NOTICE`. FFmpeg is a trademark of Fabrice Bellard. This independent port is unaffiliated with the FFmpeg project.
