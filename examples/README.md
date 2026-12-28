# MoonFFmpeg examples

## minimal

`minimal/` is a self-contained executable package that uses the public
`milkbobo/ffmpeg-moonbit/libavformat` facade. It reads a media file, prints
the ffprobe-style JSON report from `MediaFile::probe_json`, and can optionally
remux the input with `av_remux_to`.

Run it from the repository root:

```sh
moon run --target wasm examples/minimal -- demo/sample.mp4
moon run --target wasm examples/minimal -- demo/sample.mp4 --remux matroska /tmp/sample.mkv
```

The first command prints JSON describing the bundled 4-second H.264 + AAC
sample (`demo/sample.mp4`). The second writes a Matroska copy of the same
streams. Use `--help` to see all accepted arguments.

The example is checked by `moon check --target wasm` and executed by the
GitHub Actions workflow on every push and pull request.
