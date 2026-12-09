// HLS VOD resource and playlist assembly moved from libavformat on 2026-12-09.
// Based on FFmpeg n9.0.3 libavformat/hlsenc.c.
// Copyright (c) 2012 Luca Barbato and (c) 2017 Akamai Technologies, Inc.
// LGPL-2.1-or-later. Distributed WITHOUT ANY WARRANTY.

///|
/// Collects muxed media segments and writes the corresponding VOD playlist.
pub struct HlsVodWriter {
  priv fmp4 : Bool
  priv key : Bytes?
  priv key_uri : String
  priv iv : Bytes?
  priv media_sequence : Int64
  priv files : Array[(String, Bytes)]
  priv specs : Array[HlsMediaSegmentSpec]
}

///|
/// Validate the optional AES-128 settings before writing a VOD package.
pub fn hls_vod_writer_new(
  fmp4~ : Bool,
  key~ : Bytes?,
  key_uri~ : String,
  iv~ : Bytes?,
  media_sequence~ : Int64,
) -> Result[HlsVodWriter, String] {
  if media_sequence < 0L {
    return Err("hls: media sequence must be nonnegative")
  }
  if key is Some(material) {
    if material.length() != 16 {
      return Err("hls: AES-128 key must be 16 bytes")
    }
    if key_uri == "" ||
      key_uri.contains("/") ||
      key_uri.contains("\\") ||
      key_uri.contains("\"") ||
      key_uri.contains("\r") ||
      key_uri.contains("\n") {
      return Err("hls: key URI must be a safe file name")
    }
    if iv is Some(value) && value.length() != 16 {
      return Err("hls: IV must be 16 bytes")
    }
  }
  Ok({ fmp4, key, key_uri, iv, media_sequence, files: [], specs: [], })
}

///|
/// Append a muxed segment, encrypting it when the package has an AES-128 key.
pub fn HlsVodWriter::write_segment(
  self : HlsVodWriter,
  duration : Double,
  data : Bytes,
) -> Result[Unit, String] {
  let i = self.specs.length()
  guard self.media_sequence <= 0x7fffffffffffffffL - i.to_int64() else {
    return Err("hls: media sequence exceeds the supported range")
  }
  let uri = if self.fmp4 { "segment-\{i}.m4s" } else { "segment-\{i}.ts" }
  let (segment, segment_iv) = match self.key {
    Some(material) => {
      let actual_iv = match self.iv {
        Some(value) => value
        None => {
          let sequence = if self.fmp4 {
            self.media_sequence
          } else {
            self.media_sequence + i.to_int64()
          }
          @patented_format_shared.hls_iv_from_sequence(sequence)
        }
      }
      match
        @patented_format_shared.hls_encrypt_aes128(material, actual_iv, data) {
        Ok(value) => (value, Some(actual_iv))
        Err(error) => return Err(error)
      }
    }
    None => (data, None)
  }
  self.files.push((uri, segment))
  self.specs.push(
    HlsMediaSegmentSpec::new(
      uri,
      duration,
      key_uri=self.key.map(_ => self.key_uri),
      key_iv=segment_iv,
    ),
  )
  Ok(())
}

///|
/// Append the key, fMP4 initialization section, and playlist in output order.
pub fn HlsVodWriter::finish(
  self : HlsVodWriter,
  playlist_uri : String,
  init : Bytes?,
) -> Result[Array[(String, Bytes)], String] {
  guard self.fmp4 == (init is Some(_)) else {
    return Err("hls: an initialization section is required only for fMP4")
  }
  let files = self.files.copy()
  if self.key is Some(material) {
    files.push((self.key_uri, material))
  }
  let playlist = match init {
    Some(data) => {
      let (init_data, map_iv) = match self.key {
        Some(material) => {
          let actual_iv = self.iv.unwrap_or(
            @patented_format_shared.hls_iv_from_sequence(self.media_sequence),
          )
          match
            @patented_format_shared.hls_encrypt_aes128(
              material, actual_iv, data,
            ) {
            Ok(value) => (value, Some(actual_iv))
            Err(error) => return Err(error)
          }
        }
        None => (data, None)
      }
      files.push(("init.mp4", init_data))
      hls_write_media_playlist_specs(
        self.specs,
        media_sequence=self.media_sequence,
        version=7,
        playlist_type="VOD",
        map_uri=Some("init.mp4"),
        key_uri=self.key.map(_ => self.key_uri),
        key_iv=map_iv,
      )
    }
    None =>
      hls_write_media_playlist_specs(
        self.specs,
        media_sequence=self.media_sequence,
        version=3,
        playlist_type="VOD",
      )
  }
  files.push((playlist_uri, @utf8.encode(playlist)))
  Ok(files)
}
