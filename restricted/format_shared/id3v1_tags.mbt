// New for the audit.18 restricted package: ID3v1 tag reader and writer
// following FFmpeg 9.0.3 `id3v1.c` (`get_string`/`parse_tag`) and
// `mp3enc.c` (`id3v1_create_tag`).
// Copyright (c) 2003 Fabrice Bellard
//
// Original FFmpeg code is LGPL-2.1-or-later; this port keeps the same license.

///|
/// FFmpeg `ff_id3v1_genre_str` (192 standard ID3v1 genres).
let id3v1_genre_str : Array[String] = [
  "Blues", "Classic Rock", "Country", "Dance", "Disco", "Funk", "Grunge",
  "Hip-Hop", "Jazz", "Metal", "New Age", "Oldies", "Other", "Pop", "R&B", "Rap",
  "Reggae", "Rock", "Techno", "Industrial", "Alternative", "Ska", "Death Metal",
  "Pranks", "Soundtrack", "Euro-Techno", "Ambient", "Trip-Hop", "Vocal",
  "Jazz+Funk", "Fusion", "Trance", "Classical", "Instrumental", "Acid", "House",
  "Game", "Sound Clip", "Gospel", "Noise", "AlternRock", "Bass", "Soul", "Punk",
  "Space", "Meditative", "Instrumental Pop", "Instrumental Rock", "Ethnic",
  "Gothic", "Darkwave", "Techno-Industrial", "Electronic", "Pop-Folk",
  "Eurodance", "Dream", "Southern Rock", "Comedy", "Cult", "Gangsta", "Top 40",
  "Christian Rap", "Pop/Funk", "Jungle", "Native American", "Cabaret",
  "New Wave", "Psychedelic", "Rave", "Showtunes", "Trailer", "Lo-Fi", "Tribal",
  "Acid Punk", "Acid Jazz", "Polka", "Retro", "Musical", "Rock & Roll",
  "Hard Rock", "Folk", "Folk-Rock", "National Folk", "Swing", "Fast Fusion",
  "Bebop", "Latin", "Revival", "Celtic", "Bluegrass", "Avantgarde",
  "Gothic Rock", "Progressive Rock", "Psychedelic Rock", "Symphonic Rock",
  "Slow Rock", "Big Band", "Chorus", "Easy Listening", "Acoustic", "Humour",
  "Speech", "Chanson", "Opera", "Chamber Music", "Sonata", "Symphony",
  "Booty Bass", "Primus", "Porn Groove", "Satire", "Slow Jam", "Club", "Tango",
  "Samba", "Folklore", "Ballad", "Power Ballad", "Rhythmic Soul", "Freestyle",
  "Duet", "Punk Rock", "Drum Solo", "A Cappella", "Euro-House", "Dance Hall",
  "Goa", "Drum & Bass", "Club-House", "Hardcore Techno", "Terror", "Indie",
  "BritPop", "Negerpunk", "Polsk Punk", "Beat", "Christian Gangsta Rap",
  "Heavy Metal", "Black Metal", "Crossover", "Contemporary Christian",
  "Christian Rock", "Merengue", "Salsa", "Thrash Metal", "Anime", "Jpop",
  "Synthpop", "Abstract", "Art Rock", "Baroque", "Bhangra", "Big Beat",
  "Breakbeat", "Chillout", "Downtempo", "Dub", "EBM", "Eclectic", "Electro",
  "Electroclash", "Emo", "Experimental", "Garage", "Global", "IDM", "Illbient",
  "Industro-Goth", "Jam Band", "Krautrock", "Leftfield", "Lounge", "Math Rock",
  "New Romantic", "Nu-Breakz", "Post-Punk", "Post-Rock", "Psytrance",
  "Shoegaze", "Space Rock", "Trop Rock", "World Music", "Neoclassical",
  "Audiobook", "Audio Theatre", "Neue Deutsche Welle", "Podcast", "Indie Rock",
  "G-Funk", "Dubstep", "Garage Rock", "Psybient",
]

///|
fn id3v1_find(tags : Array[(String, String)], key : String) -> String? {
  let lower = key.to_lower()
  for pair in tags {
    if pair.0.to_lower() == lower {
      return Some(pair.1)
    }
  }
  None
}

///|
fn id3v1_find_alias(
  tags : Array[(String, String)],
  generic : String,
  native : String,
) -> String? {
  match id3v1_find(tags, generic) {
    Some(value) => Some(value)
    None => id3v1_find(tags, native)
  }
}

///|
/// `id3v1.c::get_string`: NUL-terminated ISO-8859-1 bytes with trailing
/// spaces removed (the first space of a trailing run cuts the string).
fn id3v1_field(tag : Bytes, off : Int32, len : Int32) -> String {
  let chars : Array[Char] = []
  let mut first_space = -1
  let mut i = 0
  while i < len {
    let c = tag[off + i].to_int()
    if c == 0 {
      break
    }
    if c == 32 {
      if first_space < 0 {
        first_space = chars.length()
      }
    } else {
      first_space = -1
    }
    chars.push(c.unsafe_to_char())
    i = i + 1
  }
  let end = if first_space >= 0 { first_space } else { chars.length() }
  String::from_array(chars[:end])
}

///|
/// Read the 128-byte ID3v1 trailer of a file into generic tag pairs
/// (`title`, `artist`, `album`, `date`, `comment`, `track`, `genre`).
/// Files shorter than 129 bytes or without a `TAG` trailer return an empty
/// list, matching `ff_id3v1_read`'s `filesize > 128` guard.
pub fn id3v1_read_tags(file : Bytes) -> Result[Array[(String, String)], String] {
  let out : Array[(String, String)] = []
  if file.length() <= 128 {
    return Ok(out)
  }
  let base = file.length() - 128
  if file[base] != b'T' || file[base + 1] != b'A' || file[base + 2] != b'G' {
    return Ok(out)
  }
  let tag = file[base:base + 128].to_owned()
  let title = id3v1_field(tag, 3, 30)
  if title != "" {
    out.push(("title", title))
  }
  let artist = id3v1_field(tag, 33, 30)
  if artist != "" {
    out.push(("artist", artist))
  }
  let album = id3v1_field(tag, 63, 30)
  if album != "" {
    out.push(("album", album))
  }
  let date = id3v1_field(tag, 93, 4)
  if date != "" {
    out.push(("date", date))
  }
  let comment = id3v1_field(tag, 97, 30)
  if comment != "" {
    out.push(("comment", comment))
  }
  if tag[125] == b'\x00' && tag[126] != b'\x00' {
    let track = tag[126].to_int()
    out.push(("track", "\{track}"))
  }
  let genre = tag[127].to_int()
  if genre <= 191 {
    out.push(("genre", id3v1_genre_str[genre]))
  }
  Ok(out)
}

///|
fn id3v1_set(
  tags : Array[(String, String)],
  generic : String,
  native : String,
  buf : FixedArray[Byte],
  offset : Int32,
  max_len : Int32,
) -> Int32 {
  match id3v1_find_alias(tags, generic, native) {
    Some(value) => {
      let bytes = utf8_from_string(value)
      for i in 0..<bytes.length().min(max_len) {
        buf[offset + i] = bytes[i]
      }
      1
    }
    None => 0
  }
}

///|
/// Build the 128-byte ID3v1 tag (`TAG` + title/artist/album/date/comment/
/// track/genre), matching `mp3enc.c::id3v1_create_tag`. Generic keys and
/// native ID3v2 frame ids are accepted; the first non-empty bucket wins for
/// `date`/`track`/`genre` as in FFmpeg. Returns an empty byte string when no
/// field is set.
pub fn id3v1_create_tag(tags : Array[(String, String)]) -> Bytes {
  let buf = FixedArray::makei(128, _ => b'\x00')
  buf[0] = b'T'
  buf[1] = b'A'
  buf[2] = b'G'
  let mut count = id3v1_set(tags, "title", "TIT2", buf, 3, 30)
  count += id3v1_set(tags, "artist", "TPE1", buf, 33, 30)
  count += id3v1_set(tags, "album", "TALB", buf, 63, 30)
  for key in ["date", "TYER", "TDRC", "TDAT"] {
    if id3v1_find(tags, key) is Some(value) {
      let bytes = utf8_from_string(value)
      for i in 0..<bytes.length().min(4) {
        buf[93 + i] = bytes[i]
      }
      count += 1
      break
    }
  }
  count += id3v1_set(tags, "comment", "COMM", buf, 97, 30)
  match id3v1_find_alias(tags, "track", "TRCK") {
    Some(value) => {
      let mut track = 0
      for c in value {
        if c >= '0' && c <= '9' {
          track = track * 10 + (c.to_int() - '0'.to_int())
        } else {
          break
        }
      }
      buf[125] = b'\x00'
      buf[126] = (track & 0xFF).to_byte()
      count += 1
    }
    None => ()
  }
  buf[127] = 0xFF // unknown genre
  match id3v1_find_alias(tags, "genre", "TCON") {
    Some(value) => {
      let lower = value.to_lower()
      let mut i = 0
      while i < id3v1_genre_str.length() {
        if lower == id3v1_genre_str[i].to_lower() {
          buf[127] = i.to_byte()
          count += 1
          break
        }
        i = i + 1
      }
    }
    None => ()
  }
  if count == 0 {
    return Bytes::from_array([])
  }
  Bytes::from_array(Array::makei(128, i => buf[i]))
}

///|
/// Replace (or remove) the trailing ID3v1 tag of a file. The audio bytes
/// before the old trailer are preserved; an empty or unrepresentable tag
/// list removes the trailer.
pub fn id3v1_add_tags(
  file : Bytes,
  tags : Array[(String, String)],
) -> Result[Bytes, String] {
  let mut end = file.length()
  if end > 128 {
    let base = end - 128
    if file[base] == b'T' && file[base + 1] == b'A' && file[base + 2] == b'G' {
      end = base
    }
  }
  let tag = id3v1_create_tag(tags)
  if tag.length() == 0 && end == file.length() {
    return Ok(file)
  }
  let out : Array[Byte] = []
  for i = 0; i < end; i = i + 1 {
    out.push(file[i])
  }
  for b in tag {
    out.push(b)
  }
  Ok(Bytes::from_array(out))
}
