import { decodeMediaBytes, encodeMediaBytes, loadMediaWasm } from "./client.mjs";

function bytes(input) {
  if (input instanceof Uint8Array) return input;
  if (input instanceof ArrayBuffer) return new Uint8Array(input);
  throw new TypeError("Expected a Uint8Array or ArrayBuffer");
}

function checkLxfArgbDimensions(width, height) {
  if (!Number.isInteger(width) || !Number.isInteger(height) ||
      width <= 0 || height <= 0 || width * height > 0x1fffffff) {
    throw new RangeError("LXF ARGB dimensions must describe a positive 32-bit frame size");
  }
}

function concatFrames(frames) {
  if (!Array.isArray(frames) || frames.length === 0) {
    throw new TypeError("Expected a non-empty array of frames");
  }
  const parts = frames.map(frame => bytes(frame));
  const total = parts.reduce((sum, part) => sum + part.length, 0);
  const output = new Uint8Array(total);
  let offset = 0;
  for (const part of parts) {
    output.set(part, offset);
    offset += part.length;
  }
  return output;
}

function packFrames(frames) {
  if (!Array.isArray(frames) || frames.length === 0) {
    throw new TypeError("Expected a non-empty array of frames");
  }
  const parts = frames.map(frame => bytes(frame));
  const total = parts.reduce((acc, part) => acc + 4 + part.length, 0);
  const packed = new Uint8Array(total);
  let pos = 0;
  for (const part of parts) {
    packed[pos] = part.length & 0xff;
    packed[pos+1] = (part.length >>> 8) & 0xff;
    packed[pos+2] = (part.length >>> 16) & 0xff;
    packed[pos+3] = (part.length >>> 24) & 0xff;
    packed.set(part, pos + 4);
    pos += 4 + part.length;
  }
  return packed;
}
function positiveDimensions(width, height) {
  if (![width, height].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
    throw new RangeError("Image dimensions must be positive 32-bit integers");
  }
}

function checkFfv1CodingOptions(coder, gopSize, twoPass) {
  if (coder !== 0 && coder !== 1 && coder !== 2) {
    throw new RangeError("coder must be 0, 1, or 2");
  }
  if (!Number.isInteger(gopSize) || gopSize < 0 || gopSize > 0x7fffffff) {
    throw new RangeError("gopSize must be a nonnegative 32-bit integer");
  }
  if (typeof twoPass !== "boolean") {
    throw new TypeError("twoPass must be a boolean");
  }
}

function checkDelays(delays, count) {
  if (!Array.isArray(delays) || delays.length !== count) {
    throw new RangeError("Expected one delay per frame");
  }
}

function encodeApeTags(tags) {
  if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
    throw new TypeError("tags must be an object of key/value pairs");
  }
  const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
  for (const [key, value] of entries) {
    if (key.length < 1 || key.length > 255) {
      throw new TypeError("APEv2 tag keys must be 1-255 printable ASCII characters without '='");
    }
    for (let i = 0; i < key.length; i += 1) {
      const c = key.charCodeAt(i);
      if (c < 0x20 || c > 0x7e || c === 0x3d) {
        throw new TypeError("APEv2 tag keys must be 1-255 printable ASCII characters without '='");
      }
    }
    if (value.includes("\0")) {
      throw new TypeError("APEv2 tag values cannot contain NUL");
    }
  }
  return entries.map(([key, value]) => `${key}=${value}`).join("\0");
}

export async function createFFmpeg(source = new URL("./browser.wasm", import.meta.url)) {
  const media = await loadMediaWasm(source);
  return Object.freeze({
    wsvqaAudioToWav(input) {
      return decodeMediaBytes(media.call("wsvqa_audio_to_wav", bytes(input)).data);
    },
    lxfAudioToWav(input) {
      return decodeMediaBytes(media.call("lxf_audio_to_wav", bytes(input)).data);
    },
    wavToLxf(input) {
      return decodeMediaBytes(media.call("wav_to_lxf", bytes(input)).data);
    },
    wavVideoToLxf(wav, video) {
      return decodeMediaBytes(media.call("wav_video_to_lxf", bytes(wav), bytes(video)).data);
    },
    wavVideoToAvi(wav, video, { tags } = {}) {
      if (tags !== undefined) {
        return decodeMediaBytes(media.call("wav_video_to_avi", bytes(wav), bytes(video), encodeApeTags(tags)).data);
      }
      return decodeMediaBytes(media.call("wav_video_to_avi", bytes(wav), bytes(video), "").data);
    },
    wavToRm(input) {
      return decodeMediaBytes(media.call("wav_to_rm", bytes(input)).data);
    },
    flvAudioToWav(input) {
      return decodeMediaBytes(media.call("flv_audio_to_wav", bytes(input)).data);
    },
    spdifToWav(input) {
      return decodeMediaBytes(media.call("spdif_to_wav", bytes(input)).data);
    },
    siffAudioToWav(input) {
      return decodeMediaBytes(media.call("siff_audio_to_wav", bytes(input)).data);
    },
    swfAudioToWav(input) {
      return decodeMediaBytes(media.call("swf_audio_to_wav", bytes(input)).data);
    },
    md5(input) {
      return media.call("md5", bytes(input)).md5;
    },
    mxfPrimerTags() {
      return media.call("mxf_primer_tags").tags;
    },
    mxfMetadata(input) {
      return media.call("mxf_metadata", bytes(input)).metadata;
    },
    mxfToWav(input) {
      return decodeMediaBytes(media.call("mxf_to_wav", bytes(input)).data);
    },
    dvToMxf(input, { wav } = {}) {
      return decodeMediaBytes(media.call("dv_to_mxf", bytes(input), wav === undefined ? "" : bytes(wav)).data);
    },
    mpeg2ToMxf(input, { wav } = {}) {
      return decodeMediaBytes(media.call("mpeg2_to_mxf", bytes(input), wav === undefined ? "" : bytes(wav)).data);
    },
    crc32(input) {
      return media.call("crc32", bytes(input)).crc32;
    },

    imagesToMp4(frames, { codec = "png", width, height, frameDurationMs = 1000 } = {}) {
      positiveDimensions(width, height);
      if (!Array.isArray(frames) || frames.length === 0) {
        throw new RangeError("frames must be a nonempty array");
      }
      if (!Number.isInteger(frameDurationMs) || frameDurationMs <= 0 || frameDurationMs > 0x7fffffff) {
        throw new RangeError("frameDurationMs must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("images_to_mp4", packFrames(frames), codec, width, height, frameDurationMs).data);
    },
    imagesToMkv(frames, { codec = "png", width, height, frameDurationMs = 1000 } = {}) {
      positiveDimensions(width, height);
      if (!Array.isArray(frames) || frames.length === 0) {
        throw new RangeError("frames must be a nonempty array");
      }
      if (!Number.isInteger(frameDurationMs) || frameDurationMs <= 0 || frameDurationMs > 0x7fffffff) {
        throw new RangeError("frameDurationMs must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("images_to_mkv", packFrames(frames), codec, width, height, frameDurationMs).data);
    },
    subtitlesToMp4(input, { from = "srt", language = "eng" } = {}) {
      return decodeMediaBytes(media.call("subtitles_to_mp4", bytes(input), from, language).data);
    },
    subtitlesToMkv(input, { from = "srt", language = "und" } = {}) {
      return decodeMediaBytes(media.call("subtitles_to_mkv", bytes(input), from, language).data);
    },
    cafAlacToM4a(input) {
      return decodeMediaBytes(media.call("caf_alac_to_m4a", bytes(input)).data);
    },
    cafAlacToMkv(input) {
      return decodeMediaBytes(media.call("caf_alac_to_mkv", bytes(input)).data);
    },
    cafIma4ToMov(input) {
      return decodeMediaBytes(media.call("caf_ima4_to_mov", bytes(input)).data);
    },
    cafIma4ToAiff(input) {
      return decodeMediaBytes(media.call("caf_ima4_to_aiff", bytes(input)).data);
    },
    cafPcmToMov(input) {
      return decodeMediaBytes(media.call("caf_pcm_to_mov", bytes(input)).data);
    },
    cafPcmToAiff(input) {
      return decodeMediaBytes(media.call("caf_pcm_to_aiff", bytes(input)).data);
    },
    cafPcmToMkv(input) {
      return decodeMediaBytes(media.call("caf_pcm_to_mkv", bytes(input)).data);
    },
    aiffIma4ToMov(input) {
      return decodeMediaBytes(media.call("aiff_ima4_to_mov", bytes(input)).data);
    },
    aiffIma4ToCaf(input) {
      return decodeMediaBytes(media.call("aiff_ima4_to_caf", bytes(input)).data);
    },
    aiffPcmToCaf(input) {
      return decodeMediaBytes(media.call("aiff_pcm_to_caf", bytes(input)).data);
    },
    aiffPcmToMov(input) {
      return decodeMediaBytes(media.call("aiff_pcm_to_mov", bytes(input)).data);
    },
    aiffPcmToMkv(input) {
      return decodeMediaBytes(media.call("aiff_pcm_to_mkv", bytes(input)).data);
    },
    cafAlacToWav(input) {
      return decodeMediaBytes(media.call("caf_alac_to_wav", bytes(input)).data);
    },
    cafIma4ToWav(input) {
      return decodeMediaBytes(media.call("caf_ima4_to_wav", bytes(input)).data);
    },
    cafPcmToWav(input) {
      return decodeMediaBytes(media.call("caf_pcm_to_wav", bytes(input)).data);
    },
    wavToCafPcm(input) {
      return decodeMediaBytes(media.call("wav_to_caf_pcm", bytes(input)).data);
    },
    wavToCafIma4(input) {
      return decodeMediaBytes(media.call("wav_to_caf_ima4", bytes(input)).data);
    },
    wavToM4aAlac(input) {
      return decodeMediaBytes(media.call("wav_to_m4a_alac", bytes(input)).data);
    },
    wavToMovIma4(input) {
      return decodeMediaBytes(media.call("wav_to_mov_ima4", bytes(input)).data);
    },
    wavToMovPcm(input) {
      return decodeMediaBytes(media.call("wav_to_mov_pcm", bytes(input)).data);
    },
    wavToMovFlac(input) {
      return decodeMediaBytes(media.call("wav_to_mov_flac", bytes(input)).data);
    },
    wavToMovAlac(input) {
      return decodeMediaBytes(media.call("wav_to_mov_alac", bytes(input)).data);
    },
    wavToCafAlac(input) {
      return decodeMediaBytes(media.call("wav_to_caf_alac", bytes(input)).data);
    },
    mp4AlacToCaf(input) {
      return decodeMediaBytes(media.call("mp4_alac_to_caf", bytes(input)).data);
    },
    mp4AlacToWav(input) {
      return decodeMediaBytes(media.call("mp4_alac_to_wav", bytes(input)).data);
    },
    mp4AlacToM4a(input) {
      return decodeMediaBytes(media.call("mp4_alac_to_m4a", bytes(input)).data);
    },
    mp4AlacToMkv(input) {
      return decodeMediaBytes(media.call("mp4_alac_to_mkv", bytes(input)).data);
    },
    movIma4ToCaf(input) {
      return decodeMediaBytes(media.call("mov_ima4_to_caf", bytes(input)).data);
    },
    movIma4ToAiff(input) {
      return decodeMediaBytes(media.call("mov_ima4_to_aiff", bytes(input)).data);
    },
    movIma4ToWav(input) {
      return decodeMediaBytes(media.call("mov_ima4_to_wav", bytes(input)).data);
    },
    movPcmToWav(input) {
      return decodeMediaBytes(media.call("mov_pcm_to_wav", bytes(input)).data);
    },
    movPcmToCaf(input) {
      return decodeMediaBytes(media.call("mov_pcm_to_caf", bytes(input)).data);
    },
    movPcmToAiff(input) {
      return decodeMediaBytes(media.call("mov_pcm_to_aiff", bytes(input)).data);
    },
    movPcmToMkv(input) {
      return decodeMediaBytes(media.call("mov_pcm_to_mkv", bytes(input)).data);
    },
    movMp3ToWav(input) {
      return decodeMediaBytes(media.call("mov_mp3_to_wav", bytes(input)).data);
    },
    movMp3ToRaw(input) {
      return decodeMediaBytes(media.call("mov_mp3_to_raw", bytes(input)).data);
    },
    movFlacToWav(input) {
      return decodeMediaBytes(media.call("mov_flac_to_wav", bytes(input)).data);
    },
    movFlacToFlac(input) {
      return decodeMediaBytes(media.call("mov_flac_to_flac", bytes(input)).data);
    },
    movFlacToMkv(input) {
      return decodeMediaBytes(media.call("mov_flac_to_mkv", bytes(input)).data);
    },
    movFlacToOggFlac(input) {
      return decodeMediaBytes(media.call("mov_flac_to_ogg_flac", bytes(input)).data);
    },
    movGsmToWav(input) {
      return decodeMediaBytes(media.call("mov_gsm_to_wav", bytes(input)).data);
    },
    movGsmToRaw(input) {
      return decodeMediaBytes(media.call("mov_gsm_to_raw", bytes(input)).data);
    },
    mkvAlacToCaf(input) {
      return decodeMediaBytes(media.call("mkv_alac_to_caf", bytes(input)).data);
    },
    mkvAlacToM4a(input) {
      return decodeMediaBytes(media.call("mkv_alac_to_m4a", bytes(input)).data);
    },
    mkvAlacToWav(input) {
      return decodeMediaBytes(media.call("mkv_alac_to_wav", bytes(input)).data);
    },
    mkvFlacToWav(input) {
      return decodeMediaBytes(media.call("mkv_flac_to_wav", bytes(input)).data);
    },
    mkvFlacToFlac(input) {
      return decodeMediaBytes(media.call("mkv_flac_to_flac", bytes(input)).data);
    },
    mkvFlacToOggFlac(input) {
      return decodeMediaBytes(media.call("mkv_flac_to_ogg_flac", bytes(input)).data);
    },
    mkvFlacToMov(input) {
      return decodeMediaBytes(media.call("mkv_flac_to_mov", bytes(input)).data);
    },
    mkvVorbisToWav(input) {
      return decodeMediaBytes(media.call("mkv_vorbis_to_wav", bytes(input)).data);
    },
    mkvVorbisToOgg(input) {
      return decodeMediaBytes(media.call("mkv_vorbis_to_ogg", bytes(input)).data);
    },
    mkvMp3ToWav(input) {
      return decodeMediaBytes(media.call("mkv_mp3_to_wav", bytes(input)).data);
    },
    mkvMpegAudioToRaw(input) {
      return decodeMediaBytes(media.call("mkv_mpeg_audio_to_raw", bytes(input)).data);
    },
    mkvMpegAudioToWav(input) {
      return decodeMediaBytes(media.call("mkv_mpeg_audio_to_wav", bytes(input)).data);
    },
    mkvSpeexToOgg(input) {
      return decodeMediaBytes(media.call("mkv_speex_to_ogg", bytes(input)).data);
    },
    mkvSpeexToWav(input) {
      return decodeMediaBytes(media.call("mkv_speex_to_wav", bytes(input)).data);
    },
    mkvTtaToTta(input) {
      return decodeMediaBytes(media.call("mkv_tta_to_tta", bytes(input)).data);
    },
    mkvTtaToWav(input) {
      return decodeMediaBytes(media.call("mkv_tta_to_wav", bytes(input)).data);
    },
    mkvWavpackToWavpack(input) {
      return decodeMediaBytes(media.call("mkv_wavpack_to_wavpack", bytes(input)).data);
    },
    mkvWavpackToWav(input) {
      return decodeMediaBytes(media.call("mkv_wavpack_to_wav", bytes(input)).data);
    },
    mkvPcmToWav(input) {
      return decodeMediaBytes(media.call("mkv_pcm_to_wav", bytes(input)).data);
    },
    mkvPcmToCaf(input) {
      return decodeMediaBytes(media.call("mkv_pcm_to_caf", bytes(input)).data);
    },
    mkvPcmToMov(input) {
      return decodeMediaBytes(media.call("mkv_pcm_to_mov", bytes(input)).data);
    },
    mkvPcmToAiff(input) {
      return decodeMediaBytes(media.call("mkv_pcm_to_aiff", bytes(input)).data);
    },
    wmaToWav(input) {
      return decodeMediaBytes(media.call("wma_to_wav", bytes(input)).data);
    },
    wmavoiceToWav(input) {
      return decodeMediaBytes(media.call("wmavoice_to_wav", bytes(input)).data);
    },
    wmaproToWav(input) {
      return decodeMediaBytes(media.call("wmapro_to_wav", bytes(input)).data);
    },
    wmalosslessToWav(input) {
      return decodeMediaBytes(media.call("wmalossless_to_wav", bytes(input)).data);
    },
    wavToSwf(input, { bitRate = 128000, avm2 = false, codec = "mp3" } = {}) {
      if (codec === "adpcm") {
        return decodeMediaBytes(media.call("wav_to_swf_adpcm", bytes(input), avm2 ? 1 : 0).data);
      }
      if (codec !== "mp3") {
        throw new RangeError('codec must be "mp3" or "adpcm"');
      }
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_swf", bytes(input), bitRate, avm2 ? 1 : 0).data);
    },
    wavToFlv(input, { codec = "mp3", bitRate = 128000 } = {}) {
      if (codec === "adpcm") {
        return decodeMediaBytes(media.call("wav_to_flv_adpcm", bytes(input)).data);
      }
      if (codec !== "mp3") {
        throw new RangeError('codec must be "mp3" or "adpcm"');
      }
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_flv", bytes(input), bitRate).data);
    },
    ircamToWav(input) {
      return decodeMediaBytes(media.call("ircam_to_wav", bytes(input)).data);
    },
    soxToWav(input) {
      return decodeMediaBytes(media.call("sox_to_wav", bytes(input)).data);
    },
    sphereToWav(input) {
      return decodeMediaBytes(media.call("sphere_to_wav", bytes(input)).data);
    },
    avrToWav(input) {
      return decodeMediaBytes(media.call("avr_to_wav", bytes(input)).data);
    },
    wveToWav(input) {
      return decodeMediaBytes(media.call("wve_to_wav", bytes(input)).data);
    },
    mmfToWav(input) {
      return decodeMediaBytes(media.call("mmf_to_wav", bytes(input)).data);
    },
    msnsirenToWav(input) {
      return decodeMediaBytes(media.call("msnsiren_to_wav", bytes(input)).data);
    },
    ra144ToWav(input, { sampleRate = 8000 } = {}) {
      if (!Number.isInteger(sampleRate) || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("sampleRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("ra144_to_wav", bytes(input), sampleRate).data);
    },
    ra288ToWav(input, { sampleRate = 8000 } = {}) {
      if (!Number.isInteger(sampleRate) || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("sampleRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("ra288_to_wav", bytes(input), sampleRate).data);
    },
    atrac3ToWav(input) {
      return decodeMediaBytes(media.call("atrac3_to_wav", bytes(input)).data);
    },
    omaAtrac3ToWav(input) {
      return decodeMediaBytes(media.call("oma_atrac3_to_wav", bytes(input)).data);
    },
    omaToWav(input) {
      return decodeMediaBytes(media.call("oma_to_wav", bytes(input)).data);
    },
    realmediaAtrac3ToWav(input) {
      return decodeMediaBytes(media.call("realmedia_atrac3_to_wav", bytes(input)).data);
    },
    realmediaRa144ToWav(input) {
      return decodeMediaBytes(media.call("realmedia_ra144_to_wav", bytes(input)).data);
    },
    solToWav(input) {
      return decodeMediaBytes(media.call("sol_to_wav", bytes(input)).data);
    },
    apcToWav(input) {
      return decodeMediaBytes(media.call("apc_to_wav", bytes(input)).data);
    },
    maudToWav(input) {
      return decodeMediaBytes(media.call("maud_to_wav", bytes(input)).data);
    },
    derfToWav(input) {
      return decodeMediaBytes(media.call("derf_to_wav", bytes(input)).data);
    },
    wadyToWav(input) {
      return decodeMediaBytes(media.call("wady_to_wav", bytes(input)).data);
    },
    flacToMkv(input) {
      return decodeMediaBytes(media.call("flac_to_mkv", bytes(input)).data);
    },
    flacToMov(input) {
      return decodeMediaBytes(media.call("flac_to_mov", bytes(input)).data);
    },
    mpeg4ToMkv(input) {
      return decodeMediaBytes(media.call("mpeg4_to_mkv", bytes(input)).data);
    },
    mpeg4ToAvi(input) {
      return decodeMediaBytes(media.call("mpeg4_to_avi", bytes(input)).data);
    },
    mkvToM4v(input) {
      return decodeMediaBytes(media.call("mkv_to_m4v", bytes(input)).data);
    },
    mkvToMjpeg(input) {
      return decodeMediaBytes(media.call("mkv_to_mjpeg", bytes(input)).data);
    },
    mjpegToMkv(input, { frameDurationMs = 40 } = {}) {
      if (!Number.isInteger(frameDurationMs) || frameDurationMs <= 0 || frameDurationMs > 0x7fffffff) {
        throw new RangeError("frameDurationMs must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("mjpeg_to_mkv", bytes(input), frameDurationMs).data);
    },
    mjpegToAvi(input, { frameDurationMs = 40 } = {}) {
      if (!Number.isInteger(frameDurationMs) || frameDurationMs <= 0 || frameDurationMs > 0x7fffffff) {
        throw new RangeError("frameDurationMs must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("mjpeg_to_avi", bytes(input), frameDurationMs).data);
    },
    mjpegToLxf(input) {
      return decodeMediaBytes(media.call("mjpeg_to_lxf", bytes(input)).data);
    },
    argbToLxf(input, { width, height, wav }) {
      checkLxfArgbDimensions(width, height);
      return decodeMediaBytes(media.call("argb_to_lxf", bytes(input), width, height, wav === undefined ? "" : bytes(wav)).data);
    },
    decodeLxfArgbFrames(input, { width, height }) {
      checkLxfArgbDimensions(width, height);
      const { info, frames } = media.call("lxf_decode_argb_frames", bytes(input), width, height);
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    dvToLxf(input) {
      return decodeMediaBytes(media.call("dv_to_lxf", bytes(input)).data);
    },
    dvToAvi(input) {
      return decodeMediaBytes(media.call("dv_to_avi", bytes(input)).data);
    },
    mpegToLxf(input) {
      return decodeMediaBytes(media.call("mpeg_to_lxf", bytes(input)).data);
    },
    mpegToMkv(input) {
      return decodeMediaBytes(media.call("mpeg_to_mkv", bytes(input)).data);
    },
    mpegToAvi(input) {
      return decodeMediaBytes(media.call("mpeg_to_avi", bytes(input)).data);
    },
    mkvToPng(input) {
      return decodeMediaBytes(media.call("mkv_to_png", bytes(input)).data);
    },
    pngToMkv(input, { frameDurationMs = 40 } = {}) {
      if (!Number.isInteger(frameDurationMs) || frameDurationMs <= 0 || frameDurationMs > 0x7fffffff) {
        throw new RangeError("frameDurationMs must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("png_to_mkv", bytes(input), frameDurationMs).data);
    },
    wavToMkvFlac(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_flac", bytes(input)).data);
    },
    vorbisToMkv(input) {
      return decodeMediaBytes(media.call("vorbis_to_mkv", bytes(input)).data);
    },
    wavToMkvVorbis(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_vorbis", bytes(input)).data);
    },
    mp3ToMkv(input) {
      return decodeMediaBytes(media.call("mp3_to_mkv", bytes(input)).data);
    },
    mp2ToMkv(input) {
      return decodeMediaBytes(media.call("mp2_to_mkv", bytes(input)).data);
    },
    wavToMkvMp3(input, { bitRate = 128000 } = {}) {
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_mp3", bytes(input), bitRate).data);
    },
    wavToMkvMp2(input, { bitRate = 192000 } = {}) {
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_mp2", bytes(input), bitRate).data);
    },
    wavToMkvAlac(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_alac", bytes(input)).data);
    },
    wavToMkvPcm(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_pcm", bytes(input)).data);
    },
    speexToMkv(input) {
      return decodeMediaBytes(media.call("speex_to_mkv", bytes(input)).data);
    },
    ttaToMkv(input) {
      return decodeMediaBytes(media.call("tta_to_mkv", bytes(input)).data);
    },
    wavToMkvTta(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_tta", bytes(input)).data);
    },
    wavpackToMkv(input) {
      return decodeMediaBytes(media.call("wavpack_to_mkv", bytes(input)).data);
    },
    wavToMkvWavpack(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_wavpack", bytes(input)).data);
    },
    wavToIrcam(input, { codec = "pcm_s16le" } = {}) {
      return decodeMediaBytes(media.call("wav_to_ircam", bytes(input), codec).data);
    },
    wavToSox(input, { bigEndian = false } = {}) {
      return decodeMediaBytes(media.call("wav_to_sox", bytes(input), bigEndian ? 1 : 0).data);
    },
    wavToSphere(input, { codec = "pcm_s16le" } = {}) {
      return decodeMediaBytes(media.call("wav_to_sphere", bytes(input), codec).data);
    },
    wavToWve(input) {
      return decodeMediaBytes(media.call("wav_to_wve", bytes(input)).data);
    },
    xwmaToWav(input) {
      return decodeMediaBytes(media.call("xwma_to_wav", bytes(input)).data);
    },
    xwmaToMkv(input) {
      return decodeMediaBytes(media.call("xwma_to_mkv", bytes(input)).data);
    },
    wavToWma(input, { version = 2, bitRate = 128000 } = {}) {
      if (![1, 2].includes(version) || !Number.isInteger(bitRate) || bitRate < 24000 || bitRate > 0x7fffffff) {
        throw new RangeError("version must be 1 or 2 and bitRate must be >= 24000");
      }
      return decodeMediaBytes(media.call("wav_to_wma", bytes(input), version, bitRate).data);
    },
    wavToMkvWma(input, { version = 2, bitRate = 128000 } = {}) {
      if (![1, 2].includes(version) || !Number.isInteger(bitRate) || bitRate < 24000 || bitRate > 0x7fffffff) {
        throw new RangeError("version must be 1 or 2 and bitRate must be >= 24000");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_wma", bytes(input), version, bitRate).data);
    },
    mkvWmaToWav(input) {
      return decodeMediaBytes(media.call("mkv_wma_to_wav", bytes(input)).data);
    },
    wavToMkvAlaw(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_alaw", bytes(input)).data);
    },
    wavToMkvMulaw(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_mulaw", bytes(input)).data);
    },
    mkvAlawToWav(input) {
      return decodeMediaBytes(media.call("mkv_alaw_to_wav", bytes(input)).data);
    },
    mkvMulawToWav(input) {
      return decodeMediaBytes(media.call("mkv_mulaw_to_wav", bytes(input)).data);
    },
    wavToMkvAdpcmMs(input, { blockSize = 1024 } = {}) {
      if (!Number.isInteger(blockSize) || blockSize < 32 || blockSize > 8192 || (blockSize & (blockSize - 1)) !== 0) {
        throw new RangeError("blockSize must be a power of two from 32 to 8192");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_adpcm_ms", bytes(input), blockSize).data);
    },
    mkvAdpcmMsToWav(input) {
      return decodeMediaBytes(media.call("mkv_adpcm_ms_to_wav", bytes(input)).data);
    },
    wavToMkvG722(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_g722", bytes(input)).data);
    },
    mkvG722ToWav(input) {
      return decodeMediaBytes(media.call("mkv_g722_to_wav", bytes(input)).data);
    },
    wavToMkvG726(input, { bits = 4 } = {}) {
      if (!Number.isInteger(bits) || bits < 2 || bits > 5) {
        throw new RangeError("bits must be an integer from 2 to 5");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_g726", bytes(input), bits).data);
    },
    mkvG726ToWav(input) {
      return decodeMediaBytes(media.call("mkv_g726_to_wav", bytes(input)).data);
    },
    wavToMkvGsm(input) {
      return decodeMediaBytes(media.call("wav_to_mkv_gsm", bytes(input)).data);
    },
    mkvGsmToWav(input) {
      return decodeMediaBytes(media.call("mkv_gsm_to_wav", bytes(input)).data);
    },
    wavToMkvAdpcmIma(input, { blockSize = 1024 } = {}) {
      if (!Number.isInteger(blockSize) || blockSize < 32 || blockSize > 8192 || (blockSize & (blockSize - 1)) !== 0) {
        throw new RangeError("blockSize must be a power of two from 32 to 8192");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_adpcm_ima", bytes(input), blockSize).data);
    },
    mkvAdpcmImaToWav(input) {
      return decodeMediaBytes(media.call("mkv_adpcm_ima_to_wav", bytes(input)).data);
    },
    wavToMkvAdpcm(input, { codec = "adpcm_yamaha", blockSize = 1024 } = {}) {
      if (!Number.isInteger(blockSize) || blockSize < 32 || blockSize > 8192 || (blockSize & (blockSize - 1)) !== 0) {
        throw new RangeError("blockSize must be a power of two from 32 to 8192");
      }
      return decodeMediaBytes(media.call("wav_to_mkv_adpcm", bytes(input), codec, blockSize).data);
    },
    mkvAdpcmToWav(input) {
      return decodeMediaBytes(media.call("mkv_adpcm_to_wav", bytes(input)).data);
    },
    aeaToWav(input) {
      return decodeMediaBytes(media.call("aea_to_wav", bytes(input)).data);
    },
    vocToWav(input) {
      return decodeMediaBytes(media.call("voc_to_wav", bytes(input)).data);
    },
    pvfToWav(input) {
      return decodeMediaBytes(media.call("pvf_to_wav", bytes(input)).data);
    },
    epafToWav(input) {
      return decodeMediaBytes(media.call("epaf_to_wav", bytes(input)).data);
    },
    svxToWav(input) {
      return decodeMediaBytes(media.call("svx_to_wav", bytes(input)).data);
    },
    wsdToWav(input) {
      return decodeMediaBytes(media.call("wsd_to_wav", bytes(input)).data);
    },
    sdsToWav(input) {
      return decodeMediaBytes(media.call("sds_to_wav", bytes(input)).data);
    },
    decodeVideoFrame(input, { index = 0 } = {}) {
      if (!Number.isInteger(index) || index < 0 || index > 0x7fffffff) {
        throw new RangeError("index must be a nonnegative 32-bit integer");
      }
      const { info, data } = media.call("decode_video_frame", bytes(input), index);
      return { info, data: decodeMediaBytes(data) };
    },
    decodeVideoFrames(input) {
      const { info, frames } = media.call("decode_video_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    image2Split(input, { codec = "auto" } = {}) {
      const { info, frames } = media.call("image2_split", bytes(input), String(codec));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeH263Frame(input, { index = 0 } = {}) {
      if (!Number.isInteger(index) || index < 0 || index > 0x7fffffff) {
        throw new RangeError("index must be a nonnegative 32-bit integer");
      }
      const { info, data } = media.call("h263_decode_frame", bytes(input), index);
      return { info, data: decodeMediaBytes(data) };
    },
    decodeH263Frames(input) {
      const { info, frames } = media.call("h263_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeWmvFrames(input) {
      const { info, frames } = media.call("wmv_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeMovFrames(input) {
      const { info, frames } = media.call("mov_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeAviFrames(input) {
      const { info, frames } = media.call("avi_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeRmFrames(input) {
      const { info, frames } = media.call("rm_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeDvFrames(input) {
      const { info, frames } = media.call("dv_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeFlvFrames(input) {
      const { info, frames } = media.call("flv_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeMpeg4Frames(input) {
      const { info, frames } = media.call("mpeg4_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeFfv1Frames(input) {
      const { info, frames } = media.call("ffv1_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    ffv1Y4mToMkv(input, { version = 3, coder = 0, gopSize = 12, twoPass = false } = {}) {
      if (version !== 1 && version !== 3 && version !== 4) {
        throw new RangeError("version must be 1, 3, or 4");
      }
      checkFfv1CodingOptions(coder, gopSize, twoPass);
      return decodeMediaBytes(media.call("ffv1_y4m_to_mkv", bytes(input), version, coder, gopSize, Number(twoPass)).data);
    },
    ffv1RawToMkv(input, {
      width, height, pixelFormat, frameRateNum = 25, frameRateDen = 1,
      coder = 0, gopSize = 12, twoPass = false,
    }) {
      positiveDimensions(width, height);
      if (typeof pixelFormat !== "string") {
        throw new TypeError("pixelFormat must be a string");
      }
      if (![frameRateNum, frameRateDen].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("Frame rate must be a ratio of positive 32-bit integers");
      }
      checkFfv1CodingOptions(coder, gopSize, twoPass);
      return decodeMediaBytes(media.call(
        "ffv1_raw_to_mkv", bytes(input), pixelFormat, width, height, frameRateNum, frameRateDen,
        coder, gopSize, Number(twoPass),
      ).data);
    },
    decodeMkvFrames(input) {
      const { info, frames } = media.call("mkv_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeSiffFrames(input) {
      const { info, frames } = media.call("siff_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeLxfFrames(input) {
      const { info, frames } = media.call("lxf_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeWsvqaFrames(input) {
      const { info, frames } = media.call("wsvqa_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeMjpegFrames(input) {
      const { info, frames } = media.call("mjpeg_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeTiffPages(input) {
      const { info, frames } = media.call("tiff_decode_pages", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    decodeH261Frame(input, { index = 0 } = {}) {
      if (!Number.isInteger(index) || index < 0 || index > 0x7fffffff) {
        throw new RangeError("index must be a nonnegative 32-bit integer");
      }
      const { info, data } = media.call("h261_decode_frame", bytes(input), index);
      return { info, data: decodeMediaBytes(data) };
    },
    decodeH261Frames(input) {
      const { info, frames } = media.call("h261_decode_frames", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    probe(input) {
      return media.call("probe", bytes(input)).probe;
    },
    decode(input) {
      const { info, data } = media.call("decode", bytes(input));
      return { info, data: decodeMediaBytes(data) };
    },
    decodeImageAs(input, { format }) {
      const { info, data } = media.call("decode_image_as", bytes(input), format);
      return { info, data: decodeMediaBytes(data) };
    },
    decodeAnimation(input) {
      const { info, frames } = media.call("decode_animation", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    encodeApng(frames, { width, height, pixelFormat = "rgba", delays, loopCount = 0 }) {
      positiveDimensions(width, height);
      checkDelays(delays, frames.length);
      if (!Number.isInteger(loopCount) || loopCount < 0 || loopCount > 0x7fffffff) {
        throw new RangeError("loopCount must be a nonnegative 32-bit integer");
      }
      const delayText = delays.map(([num, den]) => {
        if (![num, den].every(value => Number.isInteger(value) && value >= 0 && value <= 65535)) {
          throw new RangeError("APNG delays must be [num, den] pairs of 0..65535");
        }
        return `${num}/${den}`;
      }).join(",");
      const { data } = media.call(
        "encode_apng", concatFrames(frames), pixelFormat, width, height, loopCount, delayText,
      );
      return decodeMediaBytes(data);
    },
    encodeGif(frames, { width, height, delays, loopCount = 0 }) {
      positiveDimensions(width, height);
      checkDelays(delays, frames.length);
      if (!Number.isInteger(loopCount) || loopCount < 0 || loopCount > 0x7fffffff) {
        throw new RangeError("loopCount must be a nonnegative 32-bit integer");
      }
      if (!delays.every(value => Number.isInteger(value) && value >= 0 && value <= 0x7fffffff)) {
        throw new RangeError("GIF delays must be nonnegative integers in centiseconds");
      }
      const { data } = media.call(
        "encode_gif", concatFrames(frames), width, height, loopCount, delays.join(","),
      );
      return decodeMediaBytes(data);
    },
    encodeImage(input, { format = "png", pixelFormat = "rgba", width, height, quality = 85, compression = "", dpi = 72, software = "", rle = true, palette = undefined }) {
      if (![width, height].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("Image dimensions must be positive 32-bit integers");
      }
      if (!Number.isInteger(quality) || quality < 1 || quality > 100) {
        throw new RangeError("JPEG quality must be an integer between 1 and 100");
      }
      if (typeof compression !== "string") {
        throw new TypeError("compression must be a string");
      }
      if (!Number.isInteger(dpi) || dpi <= 0 || dpi > 0x7fffffff) {
        throw new RangeError("dpi must be a positive 32-bit integer");
      }
      if (typeof software !== "string") {
        throw new TypeError("software must be a string");
      }
      if (typeof rle !== "boolean") {
        throw new TypeError("rle must be a boolean");
      }
      const paletteBytes = palette === undefined ? new Uint8Array(0) : bytes(palette);
      const { data } = media.call("encode_image", bytes(input), format, pixelFormat, width, height, quality, compression, dpi, software, rle ? 1 : 0, paletteBytes);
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
    oggVorbisToWav(input) {
      return decodeMediaBytes(media.call("ogg_vorbis_to_wav", bytes(input)).data);
    },
    oggVorbisRemux(input, { tags } = {}) {
      let encoded = "";
      let replace = 0;
      if (tags !== undefined) {
        if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
          throw new TypeError("tags must be an object of key/value pairs");
        }
        const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
        if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
          throw new TypeError("tag keys cannot contain '=' or NUL and values cannot contain NUL");
        }
        encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
        replace = 1;
      }
      return decodeMediaBytes(media.call("ogg_vorbis_remux", bytes(input), encoded, replace).data);
    },
    oggSpeexRemux(input, { tags } = {}) {
      let encoded = "";
      let replace = 0;
      if (tags !== undefined) {
        if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
          throw new TypeError("tags must be an object of key/value pairs");
        }
        const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
        if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
          throw new TypeError("tag keys cannot contain '=' or NUL and values cannot contain NUL");
        }
        encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
        replace = 1;
      }
      return decodeMediaBytes(media.call("ogg_speex_remux", bytes(input), encoded, replace).data);
    },
    oggFlacToWav(input) {
      return decodeMediaBytes(media.call("ogg_flac_to_wav", bytes(input)).data);
    },
    oggFlacToFlac(input) {
      return decodeMediaBytes(media.call("ogg_flac_to_flac", bytes(input)).data);
    },
    oggFlacToMkv(input) {
      return decodeMediaBytes(media.call("ogg_flac_to_mkv", bytes(input)).data);
    },
    oggFlacToMov(input) {
      return decodeMediaBytes(media.call("ogg_flac_to_mov", bytes(input)).data);
    },
    wavToOggFlac(input) {
      return decodeMediaBytes(media.call("wav_to_ogg_flac", bytes(input)).data);
    },
    flacToOggFlac(input) {
      return decodeMediaBytes(media.call("flac_to_ogg_flac", bytes(input)).data);
    },
    oggSpeexToWav(input) {
      return decodeMediaBytes(media.call("ogg_speex_to_wav", bytes(input)).data);
    },
    wavToOggVorbis(input, { quality = 8 } = {}) {
      if (!Number.isInteger(quality) || quality < 1 || quality > 10) {
        throw new RangeError("quality must be an integer from 1 to 10");
      }
      return decodeMediaBytes(media.call("wav_to_ogg_vorbis_opts", bytes(input), quality).data);
    },
    wavToOggSpeex(input, { quality = 8 } = {}) {
      if (!Number.isInteger(quality) || quality < 0 || quality > 10) {
        throw new RangeError("quality must be an integer from 0 to 10");
      }
      return decodeMediaBytes(media.call("wav_to_ogg_speex_opts", bytes(input), quality).data);
    },
    w64ToWav(input) {
      return decodeMediaBytes(media.call("w64_to_wav", bytes(input)).data);
    },
    wavToW64(input) {
      return decodeMediaBytes(media.call("wav_to_w64", bytes(input)).data);
    },
    w64ReadTags(input) {
      return media.call("w64_read_tags", bytes(input)).tags;
    },
    w64SetTags(input, {
      title = "", artist = "", album = "", comment = "", date = "", genre = "",
      copyright = "", language = "", track = "", encoder = "", encodedBy = "", timecode = "",
    } = {}) {
      return decodeMediaBytes(media.call(
        "w64_set_tags", bytes(input),
        String(title), String(artist), String(album), String(comment), String(date), String(genre),
        String(copyright), String(language), String(track), String(encoder), String(encodedBy), String(timecode),
      ).data);
    },
    wavReadTags(input) {
      return media.call("wav_read_tags", bytes(input)).tags;
    },
    wavSetTags(input, {
      title = "", artist = "", album = "", comment = "", date = "", genre = "",
      copyright = "", language = "", track = "", encoder = "", encodedBy = "", timecode = "",
    } = {}) {
      return decodeMediaBytes(media.call(
        "wav_set_tags", bytes(input),
        String(title), String(artist), String(album), String(comment), String(date), String(genre),
        String(copyright), String(language), String(track), String(encoder), String(encodedBy), String(timecode),
      ).data);
    },
    wavReadBext(input) {
      const bext = media.call("wav_read_bext", bytes(input)).bext;
      if (bext === null) return null;
      return {
        description: bext.description,
        originator: bext.originator,
        originatorReference: bext.originator_reference,
        originationDate: bext.origination_date,
        originationTime: bext.origination_time,
        timeReference: bext.time_reference,
        umid: bext.umid,
        codingHistory: bext.coding_history,
      };
    },
    wavSetBext(input, options = {}) {
      if (options === null) options = {};
      if (typeof options !== "object" || Array.isArray(options)) {
        throw new TypeError("wavSetBext options must be an object");
      }
      const {
        description = "", originator = "", originatorReference = "", originationDate = "",
        originationTime = "", timeReference = 0, umid = "", codingHistory = "",
      } = options;
      let timeText;
      if (typeof timeReference === "bigint") {
        if (timeReference < 0n || timeReference > 18446744073709551615n) {
          throw new RangeError("timeReference must be a 64-bit unsigned integer");
        }
        timeText = timeReference.toString();
      } else if (typeof timeReference === "number") {
        if (!Number.isInteger(timeReference) || timeReference < 0 || timeReference > Number.MAX_SAFE_INTEGER) {
          throw new RangeError("timeReference must be a non-negative safe integer, bigint, or decimal string");
        }
        timeText = String(timeReference);
      } else if (typeof timeReference === "string") {
        timeText = timeReference.trim();
        if (!/^[0-9]+$/.test(timeText)) {
          throw new RangeError("timeReference must be a non-negative integer, bigint, or decimal string");
        }
        if (BigInt(timeText) > 18446744073709551615n) {
          throw new RangeError("timeReference must fit in a 64-bit unsigned integer");
        }
      } else {
        throw new RangeError("timeReference must be a non-negative integer, bigint, or decimal string");
      }
      let umidText;
      if (umid instanceof Uint8Array || umid instanceof ArrayBuffer) {
        const raw = bytes(umid);
        umidText = raw.length === 0
          ? ""
          : "0x" + Array.from(raw, b => b.toString(16).padStart(2, "0")).join("").toUpperCase();
        if (raw.length > 64) throw new RangeError("UMID must be at most 64 bytes");
      } else {
        umidText = String(umid);
      }
      const textFields = [description, originator, originatorReference, originationDate, originationTime, codingHistory]
        .map(value => String(value));
      const remove = textFields.every(value => value === "") && timeText === "0" && umidText === "";
      return decodeMediaBytes(media.call(
        "wav_set_bext", bytes(input),
        textFields[0], textFields[1], textFields[2], textFields[3], textFields[4],
        timeText, umidText, textFields[5], remove ? 1 : 0,
      ).data);
    },
    aiffToWav(input) {
      return decodeMediaBytes(media.call("aiff_to_wav", bytes(input)).data);
    },
    wavToAiff(input, { codec = "pcm" } = {}) {
      if (codec === "ima4") {
        return decodeMediaBytes(media.call("wav_to_aiff_ima4", bytes(input)).data);
      }
      if (codec === "adp4") {
        return decodeMediaBytes(media.call("wav_to_aiff_adp4", bytes(input)).data);
      }
      if (codec === "gsm") {
        return decodeMediaBytes(media.call("wav_to_aiff_gsm", bytes(input)).data);
      }
      if (codec === "g722") {
        return decodeMediaBytes(media.call("wav_to_aiff_g722", bytes(input)).data);
      }
      if (codec === "g726") {
        return decodeMediaBytes(media.call("wav_to_aiff_g726le", bytes(input)).data);
      }
      if (codec === "alaw" || codec === "mulaw") {
        return decodeMediaBytes(media.call("wav_to_aiff_g711", bytes(input), codec === "mulaw" ? 1 : 0).data);
      }
      if (codec !== "pcm") {
        throw new RangeError('wavToAiff codec must be "pcm", "ima4", "adp4", "gsm", "g722", "g726", "alaw" or "mulaw"');
      }
      return decodeMediaBytes(media.call("wav_to_aiff", bytes(input)).data);
    },
    auToWav(input) {
      return decodeMediaBytes(media.call("au_to_wav", bytes(input)).data);
    },
    wavpackToWav(input) {
      return decodeMediaBytes(media.call("wavpack_to_wav", bytes(input)).data);
    },
    wavpackReadTags(input) {
      return media.call("wavpack_read_tags", bytes(input)).tags;
    },
    wavpackSetTags(input, tags = {}) {
      const encoded = encodeApeTags(tags);
      return decodeMediaBytes(media.call("wavpack_set_tags", bytes(input), encoded).data);
    },
    ttaToWav(input) {
      return decodeMediaBytes(media.call("tta_to_wav", bytes(input)).data);
    },
    shortenToWav(input) {
      return decodeMediaBytes(media.call("shorten_to_wav", bytes(input)).data);
    },
    qoaToWav(input) {
      return decodeMediaBytes(media.call("qoa_to_wav", bytes(input)).data);
    },
    apeToWav(input) {
      return decodeMediaBytes(media.call("ape_to_wav", bytes(input)).data);
    },
    mpc7ToWav(input) {
      return decodeMediaBytes(media.call("mpc7_to_wav", bytes(input)).data);
    },
    mpc8ToWav(input) {
      return decodeMediaBytes(media.call("mpc8_to_wav", bytes(input)).data);
    },
    alawToWav(input, { channels = 1, sampleRate = 8000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("channels and sampleRate must be positive 32-bit integers");
      }
      return decodeMediaBytes(media.call("alaw_to_wav", bytes(input), channels, sampleRate).data);
    },
    mulawToWav(input, { channels = 1, sampleRate = 8000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("channels and sampleRate must be positive 32-bit integers");
      }
      return decodeMediaBytes(media.call("mulaw_to_wav", bytes(input), channels, sampleRate).data);
    },
    wavToAlaw(input) {
      return decodeMediaBytes(media.call("wav_to_alaw", bytes(input)).data);
    },
    wavToMulaw(input) {
      return decodeMediaBytes(media.call("wav_to_mulaw", bytes(input)).data);
    },
    g722ToWav(input) {
      return decodeMediaBytes(media.call("g722_to_wav", bytes(input)).data);
    },
    wavToG722(input) {
      return decodeMediaBytes(media.call("wav_to_g722", bytes(input)).data);
    },
    g726ToWav(input, { bits = 4, sampleRate = 8000, littleEndian = false } = {}) {
      if (![bits, sampleRate].every(value => Number.isInteger(value)) || bits < 2 || bits > 5 || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("bits must be 2..5 and sampleRate a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("g726_to_wav", bytes(input), bits, sampleRate, littleEndian ? 1 : 0).data);
    },
    wavToG726(input, { bits = 4, littleEndian = false } = {}) {
      if (!Number.isInteger(bits) || bits < 2 || bits > 5) {
        throw new RangeError("bits must be 2..5");
      }
      return decodeMediaBytes(media.call("wav_to_g726", bytes(input), bits, littleEndian ? 1 : 0).data);
    },
    gsmToWav(input, { sampleRate = 8000, wav49 = false } = {}) {
      if (!Number.isInteger(sampleRate) || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("sampleRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("gsm_to_wav", bytes(input), sampleRate, wav49 ? 1 : 0).data);
    },
    wavToGsm(input, { wav49 = false } = {}) {
      return decodeMediaBytes(media.call("wav_to_gsm", bytes(input), wav49 ? 1 : 0).data);
    },
    dfpwmToWav(input, { sampleRate = 48000 } = {}) {
      if (!Number.isInteger(sampleRate) || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("sampleRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("dfpwm_to_wav", bytes(input), sampleRate).data);
    },
    wavToDfpwm(input) {
      return decodeMediaBytes(media.call("wav_to_dfpwm", bytes(input)).data);
    },
    sbcToWav(input) {
      return decodeMediaBytes(media.call("sbc_to_wav", bytes(input)).data);
    },
    wavToSbc(input, { msbc = false, bitRate = 128000, maxDelay = 13000, bitpool = 0 } = {}) {
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff ||
          !Number.isInteger(maxDelay) || maxDelay < 0 || maxDelay > 0x7fffffff ||
          !Number.isInteger(bitpool) || bitpool < 0 || bitpool > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer; maxDelay and bitpool must be nonnegative 32-bit integers");
      }
      return decodeMediaBytes(media.call("wav_to_sbc_opts", bytes(input), msbc ? 1 : 0, bitRate, maxDelay, bitpool).data);
    },
    aptxToWav(input, { sampleRate = 44100 } = {}) {
      if (!Number.isInteger(sampleRate) || sampleRate <= 0 || sampleRate > 0x7fffffff) {
        throw new RangeError("sampleRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("aptx_to_wav", bytes(input), sampleRate).data);
    },
    wavToAptx(input) {
      return decodeMediaBytes(media.call("wav_to_aptx", bytes(input)).data);
    },
    s302mToWav(input) {
      return decodeMediaBytes(media.call("s302m_to_wav", bytes(input)).data);
    },
    wavToS302m(input, { bits = 24 } = {}) {
      if (!Number.isInteger(bits) || ![16, 20, 24].includes(bits)) {
        throw new RangeError("S302M bits must be 16, 20 or 24");
      }
      return decodeMediaBytes(media.call("wav_to_s302m", bytes(input), bits).data);
    },
    dvdLpcmToWav(input) {
      return decodeMediaBytes(media.call("dvd_lpcm_to_wav", bytes(input)).data);
    },
    blurayLpcmToWav(input) {
      return decodeMediaBytes(media.call("bluray_lpcm_to_wav", bytes(input)).data);
    },
    wavToBlurayLpcm(input, { bits = 24 } = {}) {
      if (!Number.isInteger(bits) || ![16, 20, 24].includes(bits)) {
        throw new RangeError("Blu-ray LPCM bits must be 16, 20 or 24");
      }
      return decodeMediaBytes(media.call("wav_to_bluray_lpcm", bytes(input), bits).data);
    },
    daudToWav(input, { channels = 6, sampleRate = 96000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("channels and sampleRate must be positive 32-bit integers");
      }
      return decodeMediaBytes(media.call("daud_to_wav", bytes(input), channels, sampleRate).data);
    },
    wavToDaud(input) {
      return decodeMediaBytes(media.call("wav_to_daud", bytes(input)).data);
    },
    planarS16leToWav(input, { channels = 2, sampleRate = 48000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("channels and sampleRate must be positive 32-bit integers");
      }
      return decodeMediaBytes(media.call("planar_s16le_to_wav", bytes(input), channels, sampleRate).data);
    },
    planarS16beToWav(input, { channels = 2, sampleRate = 48000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("channels and sampleRate must be positive 32-bit integers");
      }
      return decodeMediaBytes(media.call("planar_s16be_to_wav", bytes(input), channels, sampleRate).data);
    },
    wavToTta(input) {
      return decodeMediaBytes(media.call("wav_to_tta", bytes(input)).data);
    },
    wavToWavpack(input, { tags } = {}) {
      if (tags !== undefined) {
        return decodeMediaBytes(media.call("wav_to_wavpack_tagged", bytes(input), encodeApeTags(tags)).data);
      }
      return decodeMediaBytes(media.call("wav_to_wavpack", bytes(input)).data);
    },
    wavToAvi(input, { tags } = {}) {
      if (tags !== undefined) {
        return decodeMediaBytes(media.call("wav_to_avi_tagged", bytes(input), encodeApeTags(tags)).data);
      }
      return decodeMediaBytes(media.call("wav_to_avi", bytes(input)).data);
    },
    wavToQoa(input) {
      return decodeMediaBytes(media.call("wav_to_qoa", bytes(input)).data);
    },
    roqDpcmToWav(input, { channels = 2, sampleRate = 48000 } = {}) {
      if (![channels, sampleRate].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff) || channels < 1 || channels > 2) {
        throw new RangeError("channels must be 1 or 2 and sampleRate a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("roq_dpcm_to_wav", bytes(input), channels, sampleRate).data);
    },
    wavToRoqDpcm(input) {
      return decodeMediaBytes(media.call("wav_to_roq_dpcm", bytes(input)).data);
    },
    wavToAdpcmWav(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {}) {
      if (!Number.isInteger(blockSize) || blockSize < 32 || blockSize > 8192 || (blockSize & (blockSize - 1)) !== 0) {
        throw new RangeError("blockSize must be a power of two from 32 to 8192");
      }
      return decodeMediaBytes(media.call("wav_to_adpcm_wav", bytes(input), codec, blockSize).data);
    },
    adpcmWavToWav(input) {
      return decodeMediaBytes(media.call("adpcm_wav_to_wav", bytes(input)).data);
    },
    wavToMp3(input, { bitRate = 128000, xing = false, title = "", artist = "", album = "" } = {}) {
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_mp3_tagged", bytes(input), bitRate, xing ? 1 : 0, String(title), String(artist), String(album)).data);
    },
    wavToMp3Vbr(input, { quality = 5, xing = false, title = "", artist = "", album = "" } = {}) {
      if (!Number.isInteger(quality) || quality < 0 || quality > 9) {
        throw new RangeError("quality must be an integer from 0 to 9");
      }
      return decodeMediaBytes(media.call("wav_to_mp3_vbr_tagged", bytes(input), quality, xing ? 1 : 0, String(title), String(artist), String(album)).data);
    },
    wavToMp2(input, { bitRate = 192000 } = {}) {
      if (!Number.isInteger(bitRate) || bitRate <= 0 || bitRate > 0x7fffffff) {
        throw new RangeError("bitRate must be a positive 32-bit integer");
      }
      return decodeMediaBytes(media.call("wav_to_mp2", bytes(input), bitRate).data);
    },
    mlpToWav(input) {
      return decodeMediaBytes(media.call("mlp_to_wav", bytes(input)).data);
    },
    truehdToWav(input) {
      return decodeMediaBytes(media.call("truehd_to_wav", bytes(input)).data);
    },
    g7231ToWav(input) {
      return decodeMediaBytes(media.call("g7231_to_wav", bytes(input)).data);
    },
    dsfToWav(input) {
      return decodeMediaBytes(media.call("dsf_to_wav", bytes(input)).data);
    },
    dffToWav(input) {
      return decodeMediaBytes(media.call("dff_to_wav", bytes(input)).data);
    },
    wavToAu(input) {
      return decodeMediaBytes(media.call("wav_to_au", bytes(input)).data);
    },
    y4mDecode(input) {
      const { info, frames } = media.call("y4m_decode", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    y4mEncode(frames, { width, height, pixelFormat = "yuv420p", frameRateNum = 25, frameRateDen = 1 }) {
      positiveDimensions(width, height);
      if (![frameRateNum, frameRateDen].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("Y4M frame rate must be positive 32-bit integers");
      }
      const { data } = media.call(
        "y4m_encode", concatFrames(frames), pixelFormat, width, height, frameRateNum, frameRateDen,
      );
      return decodeMediaBytes(data);
    },
    y4mFilter(input, filters) {
      if (typeof filters !== "string") {
        throw new TypeError("filters must be a string");
      }
      const { info, data } = media.call("filter_y4m", bytes(input), filters);
      return { info, data: decodeMediaBytes(data) };
    },
    wavFilter(input, filters, { sidechains = [] } = {}) {
      if (typeof filters !== "string") {
        throw new TypeError("filters must be a string");
      }
      if (!Array.isArray(sidechains)) {
        throw new TypeError("sidechains must be an array");
      }
      const source = bytes(input);
      const result = sidechains.length === 0
        ? media.call("wav_filter", source, filters)
        : media.call(
          "wav_filter_sidechains",
          source,
          filters,
          sidechains.map(extra => encodeMediaBytes(bytes(extra))).join("\n"),
        );
      if (result.outputs !== undefined) {
        return { info: result.info, outputs: result.outputs.map(decodeMediaBytes) };
      }
      return { info: result.info, data: decodeMediaBytes(result.data) };
    },
    remux(input, route) {
      if (typeof route !== "string") throw new TypeError("route must be a string");
      return decodeMediaBytes(media.call("remux", bytes(input), route).data);
    },
    dumpPackets(input, format) {
      if (typeof format !== "string") throw new TypeError("format must be a string");
      return media.call("dump_packets", bytes(input), format).info;
    },
    extractCover(input) {
      const { info, data } = media.call("extract_cover", bytes(input));
      return { info, data: decodeMediaBytes(data) };
    },
    filterVideoFrame(input, { width, height, pixelFormat = "yuv420p", filters } = {}) {
      positiveDimensions(width, height);
      if (typeof pixelFormat !== "string" || pixelFormat === "") {
        throw new TypeError("pixelFormat must be a non-empty string");
      }
      if (typeof filters !== "string") {
        throw new TypeError("filters must be a string");
      }
      const { info, data } = media.call(
        "filter_video_frame", bytes(input), width, height, pixelFormat, filters,
      );
      return { info, data: decodeMediaBytes(data) };
    },
    oggTheoraRemux(input, { tags } = {}) {
      let encoded = "";
      let replace = 0;
      if (tags !== undefined) {
        if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
          throw new TypeError("tags must be an object of key/value pairs");
        }
        const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
        if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
          throw new TypeError("tag keys cannot contain '=' or NUL and values cannot contain NUL");
        }
        encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
        replace = 1;
      }
      return decodeMediaBytes(media.call("ogg_theora_remux", bytes(input), encoded, replace).data);
    },
    ivfDecode(input) {
      const { info, frames } = media.call("ivf_decode", bytes(input));
      return { info, frames: frames.map(decodeMediaBytes) };
    },
    ivfToWebm(input) {
      return decodeMediaBytes(media.call("ivf_to_webm", bytes(input)).data);
    },
    webmToIvf(input) {
      return decodeMediaBytes(media.call("webm_to_ivf", bytes(input)).data);
    },
    ivfEncode(frames, { codec, width, height, timeBaseNum = 1, timeBaseDen = 30 }) {
      positiveDimensions(width, height);
      if (!Array.isArray(frames) || frames.length === 0) {
        throw new TypeError("Expected a non-empty array of IVF packets");
      }
      if (![timeBaseNum, timeBaseDen].every(value => Number.isInteger(value) && value > 0 && value <= 0x7fffffff)) {
        throw new RangeError("IVF time base must be positive 32-bit integers");
      }
      const entries = frames.map((frame, index) => {
        const packet = frame instanceof Uint8Array || frame instanceof ArrayBuffer
          ? bytes(frame) : bytes(frame.data);
        const pts = frame instanceof Uint8Array || frame instanceof ArrayBuffer ? index : (frame.pts ?? index);
        if (!Number.isSafeInteger(pts)) throw new RangeError("IVF pts must be a safe integer");
        return { packet, pts };
      });
      const total = entries.reduce((sum, entry) => sum + 4 + entry.packet.length, 0);
      const packed = new Uint8Array(total);
      const view = new DataView(packed.buffer);
      let offset = 0;
      for (const entry of entries) {
        view.setUint32(offset, entry.packet.length, true);
        packed.set(entry.packet, offset + 4);
        offset += 4 + entry.packet.length;
      }
      const { data } = media.call(
        "ivf_encode", codec, width, height, timeBaseNum, timeBaseDen,
        entries.map(entry => String(entry.pts)).join(","), packed,
      );
      return decodeMediaBytes(data);
    },
    mpegAudioToWav(input) {
      return decodeMediaBytes(media.call("mpeg_audio_to_wav", bytes(input)).data);
    },
    wavToFlac(input) {
      return decodeMediaBytes(media.call("wav_to_flac", bytes(input)).data);
    },
    flacToWav(input) {
      return decodeMediaBytes(media.call("flac_to_wav", bytes(input)).data);
    },
    mp3ReadTags(input) {
      return media.call("mp3_read_tags", bytes(input)).tags;
    },
    mp3SetTags(input, tags = {}, { writeId3v1 = false } = {}) {
      if (typeof writeId3v1 !== "boolean") {
        throw new TypeError("writeId3v1 must be a boolean");
      }
      if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
        throw new TypeError("tags must be an object of key/value pairs");
      }
      const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
      if (entries.some(([key, value]) => key === "" || key.includes("=") || key.includes("\0") || value.includes("\0"))) {
        throw new TypeError("ID3v2 tag keys cannot be empty or contain '=' or NUL and values cannot contain NUL");
      }
      const encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
      let result = decodeMediaBytes(media.call("mp3_set_tags", bytes(input), encoded).data);
      if (writeId3v1) {
        result = decodeMediaBytes(media.call("mp3_set_id3v1", result, encoded).data);
      }
      return result;
    },
    mp3ReadId3v1(input) {
      return media.call("mp3_read_id3v1", bytes(input)).tags;
    },
    mp3SetId3v1(input, tags = {}) {
      if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
        throw new TypeError("tags must be an object of key/value pairs");
      }
      const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
      if (entries.some(([key, value]) => key === "" || key.includes("=") || key.includes("\0") || value.includes("\0"))) {
        throw new TypeError("ID3v1 tag keys cannot be empty or contain '=' or NUL and values cannot contain NUL");
      }
      const encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
      return decodeMediaBytes(media.call("mp3_set_id3v1", bytes(input), encoded).data);
    },
    flacReadTags(input) {
      return media.call("flac_read_tags", bytes(input)).tags;
    },
    flacSetTags(input, tags = {}) {
      if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
        throw new TypeError("tags must be an object of key/value pairs");
      }
      const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
      if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
        throw new TypeError("FLAC tag keys cannot contain '=' or NUL and values cannot contain NUL");
      }
      const encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
      return decodeMediaBytes(media.call("flac_set_tags", bytes(input), encoded).data);
    },
    mkvReadTags(input) {
      return media.call("mkv_read_tags", bytes(input)).tags;
    },
    mkvAddTags(input, tags = {}) {
      if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
        throw new TypeError("tags must be an object of key/value pairs");
      }
      const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
      if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
        throw new TypeError("Matroska tag keys cannot contain '=' or NUL and values cannot contain NUL");
      }
      const encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
      return decodeMediaBytes(media.call("mkv_add_tags", bytes(input), encoded).data);
    },
    mkvSetTags(input, tags = {}) {
      if (tags === null || typeof tags !== "object" || Array.isArray(tags)) {
        throw new TypeError("tags must be an object of key/value pairs");
      }
      const entries = Object.entries(tags).map(([key, value]) => [String(key), String(value)]);
      if (entries.some(([key, value]) => key.includes("=") || key.includes("\0") || value.includes("\0"))) {
        throw new TypeError("Matroska tag keys cannot contain '=' or NUL and values cannot contain NUL");
      }
      const encoded = entries.map(([key, value]) => `${key}=${value}`).join("\0");
      return decodeMediaBytes(media.call("mkv_set_tags", bytes(input), encoded).data);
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
    wavToVoc(input, { codec = "pcm_s16le" } = {}) {
      return decodeMediaBytes(media.call("wav_to_voc", bytes(input), codec).data);
    },
    wavToSvx(input, { bits = 8 } = {}) {
      if (bits !== 8 && bits !== 16) {
        throw new RangeError("bits must be 8 or 16");
      }
      return decodeMediaBytes(media.call("wav_to_svx", bytes(input), bits).data);
    },
    wavToAvr(input, { bits = 16, signed = true } = {}) {
      if (bits !== 8 && bits !== 16) {
        throw new RangeError("bits must be 8 or 16");
      }
      return decodeMediaBytes(media.call("wav_to_avr", bytes(input), bits, signed ? 1 : 0).data);
    },
    wavToMaud(input, { codec = "pcm_s16be" } = {}) {
      return decodeMediaBytes(media.call("wav_to_maud", bytes(input), codec).data);
    },
    wavToMmf(input) {
      return decodeMediaBytes(media.call("wav_to_mmf", bytes(input)).data);
    },
    wavToWavGsm49(input, { wave64 = false } = {}) {
      return decodeMediaBytes(media.call("wav_to_wav_gsm49", bytes(input), wave64 ? 1 : 0).data);
    },
    wavToWavG722(input) {
      return decodeMediaBytes(media.call("wav_to_wav_g722", bytes(input)).data);
    },
    wavToWavG726(input, { bits = 4 } = {}) {
      if (!Number.isInteger(bits) || bits < 2 || bits > 5) {
        throw new RangeError("bits must be 2..5");
      }
      return decodeMediaBytes(media.call("wav_to_wav_g726", bytes(input), bits).data);
    },
    wavToAuG722(input) {
      return decodeMediaBytes(media.call("wav_to_au_g722", bytes(input)).data);
    },
    wavToAuG726le(input, { bits = 4 } = {}) {
      if (!Number.isInteger(bits) || bits < 2 || bits > 5) {
        throw new RangeError("bits must be 2..5");
      }
      return decodeMediaBytes(media.call("wav_to_au_g726le", bytes(input), bits).data);
    },
    wavToCafGsm(input, { wav49 = false } = {}) {
      return decodeMediaBytes(media.call("wav_to_caf_gsm", bytes(input), wav49 ? 1 : 0).data);
    },
    wavToCafFlac(input, { bits = 24 } = {}) {
      if (![16, 24, 32].includes(bits)) {
        throw new RangeError("bits must be 16, 24 or 32");
      }
      return decodeMediaBytes(media.call("wav_to_caf_flac", bytes(input), bits).data);
    },
    wavToCafMp2(input) {
      return decodeMediaBytes(media.call("wav_to_caf_mp2", bytes(input)).data);
    },
    wavToCafMp3(input) {
      return decodeMediaBytes(media.call("wav_to_caf_mp3", bytes(input)).data);
    },
    wavToCafAdpcm(input, { codec = "adpcm_ima_wav" } = {}) {
      return decodeMediaBytes(media.call("wav_to_caf_adpcm", bytes(input), codec).data);
    },
    wavToCafSamples(input, { codec = "pcm_f32le" } = {}) {
      return decodeMediaBytes(media.call("wav_to_caf_samples", bytes(input), codec).data);
    },
    wavToMovGsm(input) {
      return decodeMediaBytes(media.call("wav_to_mov_gsm", bytes(input)).data);
    },
    wavToWavFlac(input, { bits = 24, wave64 = false } = {}) {
      if (![16, 24, 32].includes(bits)) {
        throw new RangeError("bits must be 16, 24 or 32");
      }
      return decodeMediaBytes(media.call("wav_to_wav_flac", bytes(input), bits, wave64 ? 1 : 0).data);
    },
    wavToW64Samples(input, { codec = "pcm_f64le" } = {}) {
      return decodeMediaBytes(media.call("wav_to_w64_samples", bytes(input), codec).data);
    },
    wavToW64Adpcm(input, { codec = "adpcm_ima_wav", blockSize = 1024 } = {}) {
      if (!Number.isInteger(blockSize) || blockSize < 32 || blockSize > 8192 || (blockSize & (blockSize - 1)) !== 0) {
        throw new RangeError("blockSize must be a power of two from 32 to 8192");
      }
      return decodeMediaBytes(media.call("wav_to_w64_adpcm", bytes(input), codec, blockSize).data);
    },
    wavToWavDfpwm(input, { wave64 = false } = {}) {
      return decodeMediaBytes(media.call("wav_to_wav_dfpwm", bytes(input), wave64 ? 1 : 0).data);
    },
  });
}
