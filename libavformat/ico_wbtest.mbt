///|
/// FFmpeg 9.0.2's PNG- and BMP-encoded testsrc frames. The 9.0.3 reference
/// build in the same image has no PNG encoder.
fn ico_reference_inputs() -> Array[Bytes] {
  [
    b"iVBORw0KGgoAAAANSUhEUgAAAQAAAAANCAYAAABGm7AMAAAACXBIWXMAAAABAAAAAQBPJcTWAAAA1UlEQVR4nO3aQQvCMAyG4WQWEX+1nr35a0V0dXQtzIs61y5K3gc+5mnpgmQ7REUkiiGr4hrHylGNDlDOYVteonEDzJ9/coDyn1i1/uoVnwXj+gAMMQAAxxgAgGMMAMAxBgDgGAMAcIwBADjGAAAcC2kRYfsf6TciV6mTk2i6HmK9e04T02z9gaa9iUqjBjRId6/fgePk91nr3VflZt+wD8IXAOBYSJuQZSAYmLMK2Q3Z5SzFKvAorQKX15aBOc/fD7nk1NJuFTjk7F/Xr1jxG3wBAI49AFofnlw8fg1FAAAAAElFTkSuQmCC",
    b"Qk3aBQAAAAAAADYAAAAoAAAAGQAAABMAAAABABgAAAAAAKQFAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAD/AAD///8A/wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8AAAD///8A//8A////////////AAAAAAAAAAAAAAAAAAAA////AP//AP8A//8A//8A//8AAP8AAP8AAAD//wD//wD//wD/AAD/AAD/AAAA/wAA////AP///////////wAAAP8APf8Aev8At/8A9P8A/84A/5EA/1QA/xcl/wBi/wCf/wDc/wD/5gD/qQD/bAD/LwD/AA3/AEr/AIf/AMT+AP/BAP+EAP9HAP8AAAD/AD3/AHr/ALf/APT/AP/OAP+RAP9UAP8XJf8AYv8An/8A3P8A/+YA/6kA/2wA/y8A/wAN/wBK/wCH/wDE/gD/wQD/hAD/RwD/AAAA/wA9/wB6/wC3/wD0/wD/zgD/kQD/VAD/FyX/AGL/AJ//ANz/AP/mAP+pAP9sAP8vAP8ADf8ASv8Ah/8AxP4A/8EA/4QA/0cA/wAAAAAAAAAAAAD//////wD//wD//wD/AP//AP//AP//AAD/AAD/AAAA//8A//8A//8A/wAA/wAA/wAAAP8AAP8AAP8AAAD///////8AAAAAAAAA//////////8A//8A//8A/wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8AAAD/AAD/AAD/AAAAAAAA////AAAAAAAAAP//////////AP//AP//AP8A//8A//8A//8AAP8AAP8AAAD//wD//wD//wD/AAD/AAD/AAAA/wAA/wAA/wAAAAAAAP///wAAAAAAAAD//////////wD//wD//wD/AP//AP//AP//AAD/AAD/AAAA//8A//8A//8A/wAA/wAA/wAAAP8AAP8AAP8AAAAAAAD///8AAAAAAAAA//////////8A//8A//8A/wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8AAAD/AAD/AAD/AAAAAAAA////AAAAAAAAAP//////////AP//AP//AP8A//8A//8A//8AAP8AAP8AAAD//wD//wD//wD/AAD/AAD/AAAA/wAA/wAA/wAAAAAAAP///wAAAAAAAAD//////////wD//wD//wD/AP//AP//AP//AAD/AAD/AAAA//8A//8A//8A/wAA/wAA/wAAAP8AAP8AAP8AAAAAAAD///8AAAAAAAAAAAAA//////8A//8A//8A/wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8AAAD/AAD/AAD/AAAA////////AAAAAAAAAAAAAP//////AP//AP//AP8A//8A//8A//8AAP8AAP8AAAD//wD//wD//wD/AAD/AAD/AAAA/wAA/wAA/wAAAP///////wAAAAAAAAAAAAD//////wD//wD//wD/AP//AP//AP//AAD/AAD/AAAA//8A//8A//8A/wAA/wAA/wAAAP8AAP8AAP8AAAD///////8AAAAAAAAAAAAAAAAA//8A//8A//8A/wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8AAAD/AAD/AAD/////////////AAAAAAAAAAAAAAAAAAAA////AP//AP8A//8A//8A//8AAP8AAP8AAAD//wD//wD//wD/AAD/AAD/AAAA/wAA////AP///////////wAAAAAAAAAAAAAAAAAAAP8AAP///wD/AP//AP//AP//AAD/AAD/AAAA//8A//8A//8A/wAA/wAA/wAAAP///wD//wD///////////8AAAAAAAAAAAAAAAAAAAD/AAD/AAD//wD//wD//wD//wAA/wAA/wAAAP//AP//AP//AP8AAP8AAP8A//8A//8A//8A////////////AA==",
    b"Qk2iBQAAAAAAADYEAAAoAAAAGQAAAA0AAAABAAgAAAAAAGwBAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAJAAAAEgAAABsAAAAkAAAALQAAADYAAAA/AAAJAAAACQkAAAkSAAAJGwAACSQAAAktAAAJNgAACT8AABIAAAASCQAAEhIAABIbAAASJAAAEi0AABI2AAASPwAAGwAAABsJAAAbEgAAGxsAABskAAAbLQAAGzYAABs/AAAkAAAAJAkAACQSAAAkGwAAJCQAACQtAAAkNgAAJD8AAC0AAAAtCQAALRIAAC0bAAAtJAAALS0AAC02AAAtPwAANgAAADYJAAA2EgAANhsAADYkAAA2LQAANjYAADY/AAA/AAAAPwkAAD8SAAA/GwAAPyQAAD8tAAA/NgAAPz8AFUAAABVACQAVQBIAFUAbABVAJAAVQC0AFUA2ABVAPwAVSQAAFUkJABVJEgAVSRsAFUkkABVJLQAVSTYAFUk/ABVSAAAVUgkAFVISABVSGwAVUiQAFVItABVSNgAVUj8AFVsAABVbCQAVWxIAFVsbABVbJAAVWy0AFVs2ABVbPwAVZAAAFWQJABVkEgAVZBsAFWQkABVkLQAVZDYAFWQ/ABVtAAAVbQkAFW0SABVtGwAVbSQAFW0tABVtNgAVbT8AFXYAABV2CQAVdhIAFXYbABV2JAAVdi0AFXY2ABV2PwAVfwAAFX8JABV/EgAVfxsAFX8kABV/LQAVfzYAFX8/ACqAAAAqgAkAKoASACqAGwAqgCQAKoAtACqANgAqgD8AKokAACqJCQAqiRIAKokbACqJJAAqiS0AKok2ACqJPwAqkgAAKpIJACqSEgAqkhsAKpIkACqSLQAqkjYAKpI/ACqbAAAqmwkAKpsSACqbGwAqmyQAKpstACqbNgAqmz8AKqQAACqkCQAqpBIAKqQbACqkJAAqpC0AKqQ2ACqkPwAqrQAAKq0JACqtEgAqrRsAKq0kACqtLQAqrTYAKq0/ACq2AAAqtgkAKrYSACq2GwAqtiQAKrYtACq2NgAqtj8AKr8AACq/CQAqvxIAKr8bACq/JAAqvy0AKr82ACq/PwA/wAAAP8AJAD/AEgA/wBsAP8AkAD/ALQA/wDYAP8A/AD/JAAA/yQkAP8kSAD/JGwA/ySQAP8ktAD/JNgA/yT8AP9IAAD/SCQA/0hIAP9IbAD/SJAA/0i0AP9I2AD/SPwA/2wAAP9sJAD/bEgA/2xsAP9skAD/bLQA/2zYAP9s/AD/kAAA/5AkAP+QSAD/kGwA/5CQAP+QtAD/kNgA/5D8AP+0AAD/tCQA/7RIAP+0bAD/tJAA/7S0AP+02AD/tPwA/9gAAP/YJAD/2EgA/9hsAP/YkAD/2LQA/9jYAP/Y/AD//AAA//wkAP/8SAD//GwA//yQAP/8tAD//NgA//z8AAAAAAAHB/jHx8fAwMA/Pz84ODgH+Pj///8AAAAAAAAAB/j4x8fHwMDAPz8/ODg4Bwf4////AAAABxcfLz8+PDo5OLi4+Pjg2MjBwsTGx4eHBwAAAAcPJy8/Pjw6OTh4uPj46NjQwMLExsfHR0cAAAAAAAAA+Pj4x8fHwMDAPz8/ODg4BwcH////AAAAAAAAAPj4+MfHx8DAwD8/Pzg4OAcHB////wAAAAAAAAD4+PjHx8fAwMA/Pz84ODgHBwf///8AAAAAAAAA+Pj4x8fHwMDAPz8/ODg4BwcH////AAAAAAAAAPj4+MfHx8DAwD8/Pzg4OAcHB////wAAAAAAAAAH+PjHx8fAwMA/Pz84ODgHB/j///8AAAAAAAAAB/j4x8fHwMDAPz8/ODg4Bwf4////AAAAAAAAAAcH+MfHx8DAwD8/Pzg4OAf4+P///wAAAAAAAAAHBwfHx8fAwMA/Pz84ODj4+Pj///8AAAA=",
  ].map(encoded => @libavutil.av_base64_decode(encoded, 4096).unwrap())
}

///|
test "ico: mixed PNG, BGR24 and PAL8 match FFmpeg" {
  let inputs = ico_reference_inputs()
  let icon = av_ico_mux(inputs).unwrap()
  assert_eq(img2_md5(icon), "ba7852d1c33fac3529241ef8c1592821")
  assert_eq(icon[6], 0)
  assert_eq(av_ico_probe(icon), 51)
  let media = MediaFile::open(icon)
  assert_eq(media.format_name, "ico")
  assert_true(media.duration_seconds() is None)
  assert_eq(media.streams.length(), 3)
  let expected = [
    ("png", "rgba", 256, 13, "06beaa81875adbaed1dc7e9812856ffb"),
    ("bmp", "bgr24", 25, 19, "cd76ac510c0745e62c17a3806a74bbcc"),
    ("bmp", "pal8", 25, 13, "a63adf186d0c2fbe65f9270b9e1d8805"),
  ]
  for index, entry in expected {
    let (codec, format, width, height, md5) = entry
    let stream = media.streams[index]
    assert_eq(stream.index, index)
    assert_eq(stream.codec_id, codec)
    assert_eq(stream.width, width)
    assert_eq(stream.height, height)
    let packet = media.next_packet().unwrap()
    assert_eq(packet.stream_index, index)
    assert_true(packet.keyframe)
    if index == 0 {
      assert_eq(packet.data, inputs[0])
    }
    let decoder = VideoDecoder::open(stream)
    let frames = decoder.decode(packet)
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].image_pixel_format(), Some(format))
    assert_eq(img2_md5(frames[0].pixel_bytes()), md5, msg=format)
  }
  assert_true(media.next_packet() is None)
  assert_true(media.next_packet() is None)
}

///|
test "ico: aligned bitmap mask and partial alpha" {
  let bgra = Bytes::makei(17 * 3 * 4, i => (i * 29 + 1).to_byte())
  let bmp = @libavcodec.av_bmp_encode(bgra, 17, 3, "bgra").unwrap()
  let icon = av_ico_mux([bmp]).unwrap()
  let end = 22 + bmp.length() - 14
  assert_eq(icon[end:], Bytes::make(12, 0))
  let demux = av_ico_open(icon).unwrap()
  assert_true(demux.packet(-1) is None)
  assert_true(demux.packet(1) is None)
  let packet = demux.packet(0).unwrap()
  assert_eq(packet.data.length(), bmp.length() + 12)
  let image = @libavcodec.av_bmp_decode(packet.data).unwrap()
  assert_eq(image.width(), 17)
  assert_eq(image.height(), 3)
  assert_eq(image.pix_fmt(), "bgra")
  assert_eq(image.pixels(), bgra)
}

///|
test "ico: default monochrome palette and doubled DIB height" {
  let bmp = @libavcodec.av_bmp_encode(b"\xaa\x80\x55\x00", 9, 2, "monob").unwrap()
  let icon = av_ico_mux([bmp]).unwrap()
  assert_eq(icon[8], 2)
  assert_eq(icon.unsafe_read_uint32_le(30), 4)
  let demux = av_ico_open(icon).unwrap()
  let packet = demux.packet(0).unwrap()
  let decoded = @libavcodec.av_bmp_decode(packet.data).unwrap()
  assert_eq(decoded.width(), 9)
  assert_eq(decoded.height(), 2)
  assert_eq(@libavcodec.av_bmp_decode(bmp).unwrap().pixels(), decoded.pixels())
}

///|
test "ico: reject inconsistent ranges and unsupported images" {
  let icon = av_ico_mux(ico_reference_inputs()).unwrap()
  for length in [5, 21, 53, icon.length() - 1] {
    assert_true(av_ico_open(icon[:length].to_owned()) is Err(_))
  }
  for range in [b"\xff\xff\xff\xff", b"\x00\x00\x00\x00"] {
    let bad = icon[:18].to_owned() + range + icon[22:].to_owned()
    assert_true(av_ico_open(bad) is Err(_))
  }
  let second_dib_offset = icon.unsafe_read_uint32_le(34).reinterpret_as_int()
  let odd_height = Bytes::makei(icon.length(), i => {
    if i == second_dib_offset + 8 {
      37
    } else {
      icon[i]
    }
  })
  assert_true(av_ico_open(odd_height) is Err(_))
  assert_true(av_ico_mux([]) is Err(_))
  assert_true(av_ico_mux([b"invalid"]) is Err(_))
  let bmp = @libavcodec.av_bmp_encode(Bytes::make(257 * 3, 0), 257, 1, "bgr24").unwrap()
  assert_true(av_ico_mux([bmp]) is Err(_))
  let rgb = @libavcodec.av_png_encode(1, 1, b"\x00\x00\x00", format="rgb24").unwrap()
  assert_true(av_ico_mux([rgb]) is Err(_))
}
