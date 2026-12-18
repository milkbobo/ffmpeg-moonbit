import { decodeMediaBytes, loadMediaWasm } from "./client.mjs";

function bytes(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  throw new TypeError("Expected a Uint8Array or ArrayBuffer");
}

export async function createFFmpeg(source = new URL("./browser.wasm", import.meta.url)) {
  const media = await loadMediaWasm(source);
  return Object.freeze({
    decodeVideoFrame(input, { index = 0 } = {}) {
      if (!Number.isInteger(index) || index < 0 || index > 0x7fffffff) {
        throw new RangeError("index must be a nonnegative 32-bit integer");
      }
      const { info, data } = media.call("decode_video_frame", bytes(input), index);
      return { info, data: decodeMediaBytes(data) };
    },
    probe(input) {
      return media.call("probe", bytes(input)).probe;
    },
    decode(input) {
      const { info, data } = media.call("decode", bytes(input));
      return { info, data: decodeMediaBytes(data) };
    },
    encodeImage(input, { format = "png", pixelFormat = "rgba", width, height }) {
      if (![width, height].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("Image dimensions must be positive 32-bit integers");
      }
      const { data } = media.call("encode_image", bytes(input), format, pixelFormat, width, height);
      return decodeMediaBytes(data);
    },
    encodeWav(input, { channels, sampleRate, bitsPerSample }) {
      if (![channels, sampleRate, bitsPerSample].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("WAV settings must be positive 32-bit integers");
      }
      const { data } = media.call("encode_wav", bytes(input), channels, sampleRate, bitsPerSample);
      return decodeMediaBytes(data);
    },
    convertSubtitles(input, { from, to }) {
      return decodeMediaBytes(media.call("convert_subtitles", bytes(input), from, to).data);
    },
    wavToFlac(input) {
      return decodeMediaBytes(media.call("wav_to_flac", bytes(input)).data);
    },
    flacToWav(input) {
      return decodeMediaBytes(media.call("flac_to_wav", bytes(input)).data);
    },
    faststart(input) {
      return decodeMediaBytes(media.call("faststart", bytes(input)).data);
    },
    compressZlib(input) {
      return decodeMediaBytes(media.call("zlib_compress", bytes(input)).data);
    },
    decompressZlib(input, { maxOutputBytes }) {
      if (!Number.isInteger(maxOutputBytes) || maxOutputBytes <= 0 || maxOutputBytes > 0x7fffffff) {
        throw new RangeError("maxOutputBytes must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("zlib_decompress", bytes(input), maxOutputBytes).data);
    },
    toWav16(input) {
      const { wav, channels, sample_rate, duration_seconds } = media.call("decode_audio", bytes(input), 0);
      return {
        data: decodeMediaBytes(wav),
        channels,
        sampleRate: sample_rate,
        duration: duration_seconds,
      };
    },
  });
}
