///|
///
/// Copyright (c) 2026 the ffmpeg/moonbit contributors
/// Licensed under LGPL-2.1-or-later. See LICENSE.md.
pub fn mpegvideo_is_codec(codec : String) -> Bool {
  codec == "mpeg1video" || codec == "mpeg2video"
}

///|
/// Index each picture under the container packet containing its first byte,
/// so playback can retain the packet's position relative to other tracks.
pub fn mpegvideo_reframe_tracks(
  tracks : Map[Int32, Array[(Int32, Bytes)]],
) -> Map[Int32, Array[(Bytes, Bool)]] {
  let frames : Map[Int32, Array[(Bytes, Bool)]] = Map([])
  for _, chunks in tracks {
    let offsets = []
    let es = []
    for chunk in chunks {
      offsets.push(es.length().to_int64())
      for byte in chunk.1 {
        es.push(byte)
      }
    }
    let mut i = 0
    for picture in @mpeg12_decode.split_pictures(Bytes::from_array(es)) {
      let (pos, data, keyframe) = picture
      while i + 1 < offsets.length() && offsets[i + 1] <= pos {
        i += 1
      }
      let packet = chunks[i].0
      match frames.get(packet) {
        Some(list) => list.push((data, keyframe))
        None => frames[packet] = [(data, keyframe)]
      }
    }
  }
  frames
}
