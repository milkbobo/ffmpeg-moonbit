///|
fn cover_ascii_bytes(text : String) -> Array[Byte] {
  let out : Array[Byte] = []
  for c in text {
    out.push(c.to_int().to_byte())
  }
  out
}

///|
fn cover_make_ebml(id : Int, body : Bytes) -> Bytes {
  let out : Array[Byte] = []
  let id_len = if id > 0xFFFFFF { 4 } else if id > 0xFFFF { 3 } else if id > 0xFF { 2 } else { 1 }
  for shift in 0..<id_len {
    out.push(((id >> (8 * (id_len - 1 - shift))) & 0xFF).to_byte())
  }
  let size = body.length()
  if size < 127 {
    out.push((0x80 | size).to_byte())
  } else {
    out.push((0x40).to_byte())
    out.push(((size >> 8) & 0xFF).to_byte())
    out.push((size & 0xFF).to_byte())
  }
  out.append(body.to_array())
  Bytes::from_array(out)
}

///|
fn cover_make_mkv(mime : String, image : Bytes) -> Bytes {
  let file_body : Array[Byte] = []
  file_body.append(cover_make_ebml(0x466E, b"cover.jpg").to_array())
  file_body.append(
    cover_make_ebml(0x4660, Bytes::from_array(cover_ascii_bytes(mime))).to_array(),
  )
  file_body.append(cover_make_ebml(0x465C, image).to_array())
  let file = cover_make_ebml(0x61A7, Bytes::from_array(file_body))
  let attachments = cover_make_ebml(0x1941A469, file)
  let out : Array[Byte] = []
  out.append(cover_make_ebml(0x1A45DFA3, b"").to_array())
  out.append(cover_make_ebml(0x18538067, attachments).to_array())
  Bytes::from_array(out)
}

///|
fn cover_mp4_box_bytes(name : String, body : Bytes) -> Bytes {
  let out : Array[Byte] = []
  let size = body.length() + 8
  out.push(((size >> 24) & 0xFF).to_byte())
  out.push(((size >> 16) & 0xFF).to_byte())
  out.push(((size >> 8) & 0xFF).to_byte())
  out.push((size & 0xFF).to_byte())
  out.append(cover_ascii_bytes(name))
  out.append(body.to_array())
  Bytes::from_array(out)
}

///|
fn cover_make_mp4(dtype : Int, image : Bytes) -> Bytes {
  let data_body : Array[Byte] = [0, 0, 0, 0, 0, 0, 0, 0]
  data_body[3] = dtype.to_byte()
  data_body.append(image.to_array())
  let covr = cover_mp4_box_bytes(
    "covr",
    cover_mp4_box_bytes("data", Bytes::from_array(data_body)),
  )
  let ilst = cover_mp4_box_bytes("ilst", covr)
  let meta_body : Array[Byte] = [0, 0, 0, 0]
  meta_body.append(ilst.to_array())
  let meta = cover_mp4_box_bytes("meta", Bytes::from_array(meta_body))
  let udta = cover_mp4_box_bytes("udta", meta)
  let moov = cover_mp4_box_bytes("moov", udta)
  let ftyp = cover_mp4_box_bytes("ftyp", b"isom\x00\x00\x02\x00isom")
  let out : Array[Byte] = []
  out.append(ftyp.to_array())
  out.append(moov.to_array())
  Bytes::from_array(out)
}

///|
fn cover_make_flac(mime : String, image : Bytes) -> Bytes {
  let picture : Array[Byte] = [0, 0, 0, 3]
  let mime_bytes = cover_ascii_bytes(mime)
  let mlen = mime_bytes.length()
  picture.push(((mlen >> 24) & 0xFF).to_byte())
  picture.push(((mlen >> 16) & 0xFF).to_byte())
  picture.push(((mlen >> 8) & 0xFF).to_byte())
  picture.push((mlen & 0xFF).to_byte())
  picture.append(mime_bytes)
  picture.append([0, 0, 0, 0])
  picture.append([0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 24, 0, 0, 0, 0])
  let ilen = image.length()
  picture.push(((ilen >> 24) & 0xFF).to_byte())
  picture.push(((ilen >> 16) & 0xFF).to_byte())
  picture.push(((ilen >> 8) & 0xFF).to_byte())
  picture.push((ilen & 0xFF).to_byte())
  picture.append(image.to_array())
  let body = Bytes::from_array(picture)
  let header : Array[Byte] = [
    (0x80 | 6).to_byte(),
    ((body.length() >> 16) & 0xFF).to_byte(),
    ((body.length() >> 8) & 0xFF).to_byte(),
    (body.length() & 0xFF).to_byte(),
  ]
  let out : Array[Byte] = []
  out.append(b"fLaC".to_array())
  out.append(header)
  out.append(body.to_array())
  Bytes::from_array(out)
}

///|
test "extract_cover reads synthetic MKV, MP4 and FLAC artwork" {
  let jpeg : Bytes = b"\xff\xd8\xff\xe0fake-jpeg-data\xff\xd9"
  let mkv = cover_make_mkv("image/jpeg", jpeg)
  let (mkv_info, mkv_image) = extract_cover(mkv) catch {
    error => fail(error.to_string())
  }
  assert_eq(mkv_image, jpeg)
  match mkv_info {
    Object(fields) => {
      assert_eq(fields.get("format"), Some(Json::string("matroska")))
      assert_eq(fields.get("mime"), Some(Json::string("image/jpeg")))
    }
    _ => fail("expected info object")
  }
  let (_, mp4_image) = extract_cover(cover_make_mp4(13, jpeg)) catch {
    error => fail(error.to_string())
  }
  assert_eq(mp4_image, jpeg)
  let png : Bytes = b"\x89PNG\r\n\x1a\nfake-png"
  let (mp4_png_info, mp4_png) = extract_cover(cover_make_mp4(14, png)) catch {
    error => fail(error.to_string())
  }
  assert_eq(mp4_png, png)
  match mp4_png_info {
    Object(fields) =>
      assert_eq(fields.get("mime"), Some(Json::string("image/png")))
    _ => fail("expected info object")
  }
  let (_, flac_image) = extract_cover(cover_make_flac("image/png", png)) catch {
    error => fail(error.to_string())
  }
  assert_eq(flac_image, png)
  let mut rejected = false
  ignore(extract_cover(b"not a media file")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}
