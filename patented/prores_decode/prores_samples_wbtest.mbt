///|
/// ProRes fixture tests. MOV files were produced with FFmpeg prores_ks
/// (testsrc 32x24, 2 frames, or yuva444p10le gradient alpha) and decoded
/// with FFmpeg for rawvideo MD5 references. `_12` cases decode the 4444
/// packets with the 12-bit precision that FFmpeg 9 selects for `ap4h`.

///|
fn pr_test_b64(data : Bytes) -> Bytes {
  let s = String::from_array(data.to_array().map(b => b.to_char()))
  @base64.decode(s) catch {
    _ => Bytes::make(0, b'\x00')
  }
}

///|
fn pr_test_rb32(data : Bytes, off : Int32) -> Int32 {
  (data[off.to_int()].to_int() << 24) |
  (data[(off + 1).to_int()].to_int() << 16) |
  (data[(off + 2).to_int()].to_int() << 8) |
  data[(off + 3).to_int()].to_int()
}

///|
fn pr_test_packets(blob : Bytes) -> Array[Bytes] {
  let out : Array[Bytes] = []
  let mut p = 0
  while p < blob.length() {
    let size = pr_test_rb32(blob, p)
    if size <= 8 || p + size > blob.length() {
      break
    }
    out.push(blob[p:p + size].to_owned())
    p += size
  }
  out
}

///|
let pr_fix_proxy : Bytes = b"AAABSmljcGYAlAAAYXBsMAAgABiAAAICAkAAAwQHCQsNDg8/BwcLDA4PPz8JCw0ODz8/PwsLDQ4/Pz8/Cw0OPz8/Pz8NDj8/Pz8/" +
  b"Pw0/Pz8/Pz8/Pz8/Pz8/Pz8EBwkLDQ4PPwcHCwwODz8/CQsNDg8/Pz8LCw0OPz8/PwsNDj8/Pz8/DQ4/Pz8/Pz8NPz8/Pz8/Pz8/" +
  b"Pz8/Pz8/QAAAAK4AAjAAUQBRMFQAJwALRZCMpFNVU9hWlO0rpmlJ1jMaBIo1xCGd+8ThmGItohGFCXEQW0ZWQkBXyEa8rX9gkeCp" +
  b"eBviazyElRSVSSGWSXqSrFgQuHvFD3M4MHIAIgAShsJlSryVCN6eRKpiT6BivHzau/caEaOKSLCjx8fC3BGUjoyBkgiZP40PpX2Y" +
  b"OM3tWAZOwICJ9yIyNezuRqrMwplOmkCNZgXJ8GWwAAABSmljcGYAlAAAYXBsMAAgABiAAAICAkAAAwQHCQsNDg8/BwcLDA4PPz8J" +
  b"Cw0ODz8/PwsLDQ4/Pz8/Cw0OPz8/Pz8NDj8/Pz8/Pw0/Pz8/Pz8/Pz8/Pz8/Pz8EBwkLDQ4PPwcHCwwODz8/CQsNDg8/Pz8LCw0O" +
  b"Pz8/PwsNDj8/Pz8/DQ4/Pz8/Pz8NPz8/Pz8/Pz8/Pz8/Pz8/QAAAAK4AAjAAUQBRMFQAJwALRZCMpFNVU9hWlO0rpmlJ1jMaBIo1" +
  b"xCGd+8ThmGItohGFCXEQW0ZWQkBXyEa8rX9gkeCpeBviazyElRSVSSGWSXqSrFgQuHvFD3M4MHMAIgAShsJlSjSVCN6eRKpiT6Bi" +
  b"vHzau/caEaEySRYUbHwc4IykcIyBkgiZPY8PpX2YOM3tTAMnYICJ9yIyNezuRqrMwplOmkCNZgXJ8GWw"

///|
test "prores proxy" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_proxy))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "0f874412a76cb9a716e335ebf7019408", "e4c2a799c3ea2766ff6934bb57fd3d44",
  ])
}

///|
let pr_fix_lt : Bytes = b"AAACGGljcGYAlAAAYXBsMAAgABiAAAICAkAAAwQFBgcJCw0PBQUHCAsNDxEGBwkLDQ8PEQcHCQsNDxETBwkLDQ4QExcJCw0OEBMX" +
  b"HQkLDQ8RFRwjCw0QERUcIykEBQYHCQsNDwUFBwgLDQ8RBgcJCw0PDxEHBwkLDQ8REwcJCw0OEBMXCQsNDhATFx0JCw0PERUcIwsN" +
  b"EBEVHCMpQAAAAXwAAjAAtwC5MCIAXAAef7BVF8MkrKwkYE+ZRjmUyivMohycZo2hMcgtKCEChbkXbkXE/hi7kQnCbIQIdEhYtlCH" +
  b"OkhE5CxsnUR1KjtHODDYUpqsbvegZIxN4KRO0JuDImUJhuGEtKA81wB2aDNSgQ4hxJiHTVKrRD0nrxCqRJ2Bl4GNP7NWowDoxkIJ" +
  b"4Q1YjkiRrCsmVZEERJZESyrJtbF5yw3kJswQ9I2dsyHLMIUoRF1atSVTCxcttxTuBSEeMC4ATgAqn8ZisXHRXcgxrRHJpZIZNObg" +
  b"yN+JMbhWRueIk1nk+LGSEJQMyslFwzFHxpQIK8I1yFnliIXEGvNp4NHiIR+bnceCPGeiZRiuoGZGTNDwpEQxEqCGf1Y50tmQhJSN" +
  b"uRyzWW6C5N1FMgjcgZf03BnpgGI2uAhKgReAhEoQTqCL0L9R65WkqwWpJS2OojKUIVJy9PrjandErJIjOzCoiqe5zlu0R40yXZ1g" +
  b"i8WcCvYCAiuBzuAAAAIZaWNwZgCUAABhcGwwACAAGIAAAgICQAADBAUGBwkLDQ8FBQcICw0PEQYHCQsNDw8RBwcJCw0PERMHCQsN" +
  b"DhATFwkLDQ4QExcdCQsNDxEVHCMLDRARFRwjKQQFBgcJCw0PBQUHCAsNDxEGBwkLDQ8PEQcHCQsNDxETBwkLDQ4QExcJCw0OEBMX" +
  b"HQkLDQ8RFRwjCw0QERUcIylAAAABfQACMAC3ALowIgBcAB5/sFUXwySsrCRgT5lGOZTKK8yiHJxmjaExyC0oIQKFuRduRcT+GLuR" +
  b"CcJshAh0SFi2UIc6SETkLGydRHUqO0c4MNhSmqxu96BkjE3gpE7Qm4MiZQmG4YS0oDzXAHZoM1KBDiHEmIdNUqtEPSevEKpEnYGX" +
  b"gY0/s1ajAOjGQgnhDViOSJGsKyZVkQRElkRLKsm1sXnLDeQmzBD0jZ2zIcswhShEXVq1JVMLFy23FO4FIR4wLgBPACqVEZisWmxX" +
  b"cgvrRHJpVIZNObgyN+JMbhKkXniJNZ5PixkhCUDcrJVcMxRsIlAgrwjXIWeWIhcQa82ng0eIhH/bnceCPGeiZRi3wMyMmaHgpEQx" +
  b"EqCOf0450tmQhJSNuRyzWW6C5N30ZBG5Ay/puDPTAMRtcBCUgReAjEw/PIIvQv1HrlaSrBaklLY6iMpQhUiC9PrjandErJIjOzCo" +
  b"iqe5zlu0R40yXZ1gi8WcCvYCAiqBzuA="

///|
test "prores lt" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_lt))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "9be859092c02e14fb7097c8aa123f5a3", "2438f6cc99f0c5ae08560cf619b4a6c0",
  ])
}

///|
let pr_fix_standard : Bytes = b"AAACvGljcGYAlAAAYXBsMAAgABiAAAICAkAAAwQEBQUGBwcJBAQFBgcHCQkFBQYHBwkJCgUFBgcHCQkKBQYHBwgJCgwGBwcICQoM" +
  b"DwYHBwkKCw4RBwcJCgsOERUEBAUFBgcHCQQEBQYHBwkJBQUGBwcJCQoFBQYHBwkJCgUGBwcICQoMBgcHCAkKDA8GBwcJCgsOEQcH" +
  b"CQoLDhEVQAAAAiAAAjABCgEKMB0AiAAvI/RtG0OkxMQqYHWJEI+I0Ro+xGi/NxiUyTAhRRB+VkLViv0I2dQjEOkMUuxDOEbECFnI" +
  b"ieOEyLCHqCExBCnkExRJMSKekJEc2MjITeINKVKQ4uFd2uTBoiZxCWo+TcITx4iaEbIGSYk0I3j52cgyJhWyEI4hIExe24TESh8k" +
  b"8Q2xEIjwakYuOiGcDvUgY4vxpi/bVFaSnK0r5LjFaUseoGLYphYv+Y6xNa1KkqTqFuwSePFvAK2A+OZCiLjG7NZkmKRLySribRsi" +
  b"NGySpAlqTsI0WSi3WimolRTCGrE/N5XN9pEloUVEsrqqRHRC1QkyJFLFqRL3UlTcNvHTzg+W/CYXrCwwJQB2ADilEfDMciUayCBN" +
  b"kE5nEQpfOIpyoZm1RMx/E1EI6uMka58jsJjJBCaF89J1KDccUwXKAhF8fmSwgXLmWIYRojujWTlqkhdAYR5iBCnRGnfq2vWNkisY" +
  b"MkxNmP2fAnEZeRMVKFmiGoSSG6zRBxEPphoP2hMXk4cgtFY7FyDWLt2Lfl1KQteu1ehbEJdZNaBERPV0UsOEF7mM4s0u/FqTOKPn" +
  b"ojSbOBSNhmvAQqiARtiEWhPEiDapCXyC6wqr1MBDTS1uFqEoopZWTCujdLn1lrR65ckFC0ihKOtScjibqRL0kEOwZwqKpRElJCfq" +
  b"WJmjhbwk2oJ8CB21ga9wZbSgi8HdSgVLHgAAAr1pY3BmAJQAAGFwbDAAIAAYgAACAgJAAAMEBAUFBgcHCQQEBQYHBwkJBQUGBwcJ" +
  b"CQoFBQYHBwkJCgUGBwcICQoMBgcHCAkKDA8GBwcJCgsOEQcHCQoLDhEVBAQFBQYHBwkEBAUGBwcJCQUFBgcHCQkKBQUGBwcJCQoF" +
  b"BgcHCAkKDAYHBwgJCgwPBgcHCQoLDhEHBwkKCw4RFUAAAAIhAAIwAQoBCzAdAIgALyP0bRtDpMTEKmB1iRCPiNEaPsRovzcYlMkw" +
  b"IUUQflZC1Yr9CNnUIxDpDFLsQzhGxAhZyInjhMiwh6ghMQQp5BMUSTEinpCRHNjIyE3iDSlSkOLhXdrkwaImcQlqPk3CE8eImhGy" +
  b"BkmJNCN4+dnIMiYVshCOISBMXtuExEofJPENsRCI8GpGLjohnA71IGOL8aYv21RWkpytK+S4xWlLHqBi2KYWL/mOsTWtSpKk6hbs" +
  b"EnjxbwCtgPjmQoi4xuzWZJikS8kq4m0bIjRskqQJak7CNFkot1opqJUUwhqxPzeVzfaRJaFFRLK6qkR0QtUJMiRSxakS91JU3Dbx" +
  b"084PlvwmF6wsMCUAdgA4nTHwzG4hGsggS5BOZxECXziKcqGZtUTMI6JqIR1cZI1z5HYTGSCE0MZ6TyUHYcbhkoCEXwhosIEkuZYh" +
  b"hGiO6NZOW0oXQGEeYgQp0Rp36tr1jZIrGDJMRso+/AnEZeRMZKFmiGoSSG6xCCoiH1hoEUjF5OHJeKxUPRag3i7bi35dSkLXrtXo" +
  b"WxCXWTWgRET1VFbDhBe5jOLNLvxakzij56I0mzgUjYZrwEKooEbYjFwTRKg2qQk8gusKq9TAQ00tbhahKKKWVk0spylz6y1oRUly" +
  b"QULSKEo61JyOJupEvSQQ7BnCoqlESUkJ+pYmaOFvCTNQT4EDtrA17gy2lBF4O6lAqWPA"

///|
test "prores standard" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_standard))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "a7e243cce062b547d95cc517254cee20", "c363921e44f560d0b307aae4858f15be",
  ])
}

///|
let pr_fix_hq : Bytes = b"AAADwWljcGYAlAAAYXBsMAAgABiAAAICAkAAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAAyUAAjABjQGMMBQAyQBNMHwmQmwU8QxDDxgKmM0M2MkZIWcZIQ8TcCAxEZYEOLaBzJEhTSiS+hDJ+QdjvewICOSe" +
  b"CChZhCSFMCBIW4QglwUE9AgRHBgjLMIIEawINEghYLZN3JxcuahSKFHBBAiWCEk+ECMrQWmECHQlYp2bOYTveDEEOZnAgqSYnZRB" +
  b"2wQs1R1EEG4Qi2BEYgnEEZAhb+EyLgougkQwMQmIIeJsxBhDlBA83hNeOZAloEFEFJgkYkQhuIHtUQoIQO5UdkYiQwR74kyETxBA" +
  b"LQmBWWoCPhEwlYRMjWlNenFVKfnVxxXTC8+kCxZjFbohR0xSa6uutFsRa9IpBdNWL30wSUVZTogTrUpImInDYuJgnpsg2L1QvmwS" +
  b"HsBME+Q4hOJcniXEZENLkqT9MEXoX0eoX09ThFtE1pC4kF4utEpx9GXkhZSGVxE2EDGOEDTSSUUUdJUnSYpBSialEyWry44gi4jJ" +
  b"ES05FaqtSiumWxJ1umEsU5KyKY7Agl1o1aLIkUcFTitSyOocHdhbADAaALIAVr0wrhFCgMQlSqBtlkT4nRciDE6Os6GI7ZE5j9Ak" +
  b"KkI+RYxfqzd/sHRnQghQqxnIxRCPx4pxmWhH2iP45NnjEeVxErEEHRBLOPWhnEREZKqREIprDzCh3yFBHnogSiN9MKkaYk+iEjJu" +
  b"RBaREEmhBTSIEsyOjJJxDibMfJNCTEiFM9LiW2w2pjxxhCLVNOhY+IUIq6KiTxCPE3CMRKkaREELEZCR0jMnSEITLmCcRlxNwk7M" +
  b"dhRH6BLhByeP9JWskgUTCXyH0KtQQUVCFrUEAhDpKia0tmQykTyi2TWmTbaYMqpyVkQouPogp6Mamsiu4RctQkmUFgiDengEEqeB" +
  b"CW9gKvcNBWJ/wIR8G0ZIFC1G2hFKRLqyqwQOIFKVdgTWJQspklCWJKjGigrrla6BCkCTJYqLUkkBKhFf1BPKdI9ShSdU0hG1mJvq" +
  b"whMLK8vpKKUarTEqyhFiEHpGElhExKpmWp3CAmyNp2ZEKpVqWpS0yIpdkRrUnFivakqEJBqgjyKSLSs7MAAAA79pY3BmAJQAAGFw" +
  b"bDAAIAAYgAACAgJAAAMEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQEBAQF" +
  b"BgcHBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUFBgcEBAQEBQYHB0AAAAMjAAIw" +
  b"AY0BijAUAMkATTB8JkJsFPEMQw8YCpjNDNjJGSFnGSEPE3AgMRGWBDi2gcyRIU0okvoQyfkHY73sCAjknggoWYQkhTAgSFuEIJcF" +
  b"BPQIERwYIyzCCBGsCDRIIWC2TdycXLmoUihRwQQIlghJPhAjK0FphAh0JWKdmzmE73gxBDmZwIKkmJ2UQdsELNUdRBBuEItgRGIJ" +
  b"xBGQIW/hMi4KLoJEMDEJiCHibMQYQ5QQPN4TXjmQJaBBRBSYJGJEIbiB7VEKCEDuVHZGIkMEe+JMhE8QQC0JgVlqAj4RMJWETI1p" +
  b"TXpxVSn51ccV0wvPpAsWYxW6IUdMUmurrrRbEWvSKQXTVi99MElFWU6IE61KSJiJw2LiYJ6bINi9UL5sEh7ATBPkOITiXJ4lxGRD" +
  b"S5Kk/TBF6F9HqF9PU4RbRNaQuJBeLrRKcfRl5IWUhlcRNhAxjhA00klFFHSVJ0mKQUompRMlq8uOIIuIyREtORWqrUorplsSdbph" +
  b"LFOSsimOwIJdaNWiyJFHBU4rUsjqHB3YWwAwGgCxAFWtcK4RQnC0JUqga5VE+J0WJ/E6Os6GI7ZE5hH4iFiJfSYxfrzd/sHRnQgh" +
  b"QsxnIzRCKMRH4YloR9oj2Ek+eEqS4iViCDoglnHrQziIiMlVIiEU1h5hQ75Cgjz0QJRG+mFSPzT6ISMm9MWkRBJoQU1iGsyP85Fs" +
  b"cTZj5JoSYkQpiCXEtthtTHjjCEWqadCx8QoRV4lFKiEeJuEYiVI0iIIWIyEjpGZOkIQmXME4jLibhJzEdBRH6BPhByOP9JWskgUT" +
  b"CXyH0KtQQUVCFrUPyEOkaKLS2ZDKROJLZNaZNtpgyqnJVJlFx9EFPRjU1kV3CLnUJJlBYIg1p4BBCiAEJb2Aq9w0FYn/lCAGsZoE" +
  b"61GuhFKRLqypwQKLEq7AosShZTJKEwSlGFE5XXK10CNIkmSxUWpJICVCK/qCeU6R6lCE6ppCNrMTfVhCYWV5IUlFKNVpiVZQixCD" +
  b"0jCSwiYtUzLU7hATZG07MiFUq1LUpaZEUqyI1qTixXtSVCEg1QR5FJFpWdmA"

///|
test "prores hq" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_hq))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "689a9dcdcded5deae5e19df370a6796a", "2216f6fe86440176a8093169c9cf8a0f",
  ])
}

///|
let pr_fix_p4444a16 : Bytes = b"AAAFTGljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABLAAAjACUwJRQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5B2O97AgI" +
  b"5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5mcCCpJid" +
  b"lEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJDBHviTIRP" +
  b"EECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBctEw0i0Nla" +
  b"d96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLxR4q8UeZO" +
  b"4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKWlMQzS9XE" +
  b"O1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5EHlVom6xI" +
  b"8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIedNKDFKF7Q" +
  b"iDi54R+QCESAAAD/gEASAMcAowDa1ZD4F8OYRw1zqAn59G+N0IKLcboUsUBjKyMRBjGoS1RGtC+JpXdlcr/DEYpCC1DvCTIRkXij" +
  b"FxZiWSIQrao6YLJWYGIVKc2UxDTsQWyx9dAj1ETd6lITU9vDxg4e2Q4IVNEQqm7P4pb/Ml6EqN91FFlRMEzMIINohVk46s0tsPEb" +
  b"OJNiJkETFiEmKogE9kob04k0OECNtKVOQeKYhJwRt0SQs8QQ+I3CGIkpikxMEJuiCGec5Ej5GI0QgxOXEglWxaaaxrMInCpFAJoE" +
  b"CBZwTwGZL4IohRniHE+Ic2qRQEIcnCM6y5em5j2CPIIUpbcHfQgZlAj2EYh2IJGi+l6TKCE1WCPyIReSlrAjtCOG3BBGQJVw/mOr" +
  b"n0wtf4ReJLWELwUJ6dEI6KS+QQ8qwy2DjJZpICIm2EWgi2GB3jKj4lwIt7QYhTwSU3oImwlwb0tkWE+wj4I9BLS3ZQR5Qj8JnI7P" +
  b"8EXCnYGRP4BqCEBIQ4QSdsFKBJYFiF3CGhdVoLahFsdwgrYyBDzZVBGIRFyIl2IsviLWgtrAQ3z8IKOLqGgsI6ogpshOIoJuEKsy" +
  b"CEXqFiGRla2kzYQXtCH9MIyDJSi21MLEwSioEJ6QgZkAhj0JwNMQRV4lsynMH3A1hJaecIP3BP4RYZCNtdJghvwgncEfkwhHcE+C" +
  b"5Ft1BxkJYQCJwsJMLhGOkJoipqqBF5ITwo4IF0iCJbgjtYQQyYReekFSSmhHZQIluCbQQI9BBXQhZhAvWumjKQmcToEEaAj9TKcI" +
  b"9IAAAP+AAAAFS2ljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUE" +
  b"BAQEBAUFBgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQE" +
  b"BQUGBwQEBAQFBgcHQAAABK8AAjACUwJQQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5" +
  b"B2O97AgI5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5" +
  b"mcCCpJidlEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJD" +
  b"BHviTIRPEECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBct" +
  b"Ew0i0Nlad96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLx" +
  b"R4q8UeZO4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKW" +
  b"lMQzS9XEO1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5E" +
  b"HlVom6xI8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIed" +
  b"NKDFKF7QiDi54R+QCESAAAD/gEASAMcAoQDbxdD4F8OA/DVOoCbnkb43R+izG6FLFAYysjEQYzqExURrQviaV35XK/wxGKQgtQ+w" +
  b"kSEhFwqxgVYSSRCFbVHsNJmXGIVKM2UxDTsQWy2CIugR4ipu9SkJqe3h4wcPbIcEKn4gii9mjLW/zJehKjfeRiyomCZmEEG0Qqyc" +
  b"dOWS7DxGziTYiZBExYhJi6fE/kob04k0OECNtKVNQRFMQk4I26Jp54gh8RuEMRJTFJiYITdEEM85yJHyMRohBiUuJBKti001jWYR" +
  b"OCtFQKAPwFjBQAZMph6IUaYhxLiHOKkUBCHJwjOwoL03MfxXkEKUtuDvoQMygR7COQ6EEnRZS1KHkE1WCPyIReSlrgjtCOG3BBGQ" +
  b"JVw/mOrn0wtf4ReJLWEKID9PoropL5De0qwy2DjJZkkCIm2EWgi2GB3jGj4lgIt7QYhTwSVWoJGwlwIW2RYT7CPgj0EtLdlBHlCP" +
  b"wmcjs/wRcKdgZeE/ZAigSUOUEfTBTgSmBYhdwgoXVaC2qRbHcIK2MgQ82VRiGIRFyIl2IsviLWgtrAQ3z8IKOK6GopIdUQU4QnET" +
  b"k3CFWZBCL1CRDAytbSZsIL2hD+mwQqGSlFtqYWJglFQIT+4gkqBDHoTgaYgirxLZlOYPuBrCS084QfuCfwlhsI210mCG/CCdwR+T" +
  b"CEdwT4LEW20EDISwgEThYSYXCMdITRFTNUCLyQnhRoQZSIIluCO1hBDJhF56QVJa8I7KBEtwTaCBHoIK6ELMIF6100ZSEzidAgjQ" +
  b"EfsynCPQgAAA/4A="

///|
test "prores p4444a16" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_p4444a16))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "e431205977e5a32bacde5984b14e26f8", "90fd8153aac4898a7c40571975dbef20",
  ])
}

///|
let pr_fix_p4444a8 : Bytes = b"AAAFSmljcGYAlAAAYXBsMAAgABjAAAICAkEAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABK4AAjACUgJQQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5B2O97AgI" +
  b"5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5mcCCpJid" +
  b"lEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJDBHviTIRP" +
  b"EECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBctEw0i0Nla" +
  b"d96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLxR4q8UeZO" +
  b"4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKWlMQzS9XE" +
  b"O1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5EHlVom6xI" +
  b"8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIedNKDFKF7Q" +
  b"iDi54R+QCESAAP+AQBIAxwCjANrVkPgXw5hHDXOoCfn0b43QgotxuhSxQGMrIxEGMahLVEa0L4mld2Vyv8MRikILUO8JMhGReKMX" +
  b"FmJZIhCtqjpgslZgYhUpzZTENOxBbLH10CPURN3qUhNT28PGDh7ZDghU0RCqbs/ilv8yXoSo33UUWVEwTMwgg2iFWTjqzS2w8Rs4" +
  b"k2ImQRMWISYqiAT2ShvTiTQ4QI20pU5B4piEnBG3RJCzxBD4jcIYiSmKTEwQm6IIZ5zkSPkYjRCDE5cSCVbFpprGswicKkUAmgQI" +
  b"FnBPAZkvgiiFGeIcT4hzapFAQhycIzrLl6bmPYI8ghSltwd9CBmUCPYRiHYgkaL6XpMoITVYI/IhF5KWsCO0I4bcEEZAlXD+Y6uf" +
  b"TC1/hF4ktYQvBQnp0QjopL5BDyrDLYOMlmkgIibYRaCLYYHeMqPiXAi3tBiFPBJTegibCXBvS2RYT7CPgj0EtLdlBHlCPwmcjs/w" +
  b"RcKdgZE/gGoIQEhDhBJ2wUoElgWIXcIaF1WgtqEWx3CCtjIEPNlUEYhEXIiXYiy+ItaC2sBDfPwgo4uoaCwjqiCmyE4igm4QqzII" +
  b"ReoWIZGVraTNhBe0If0wjIMlKLbUwsTBKKgQnpCBmQCGPQnA0xBFXiWzKcwfcDWElp5wg/cE/hFhkI210mCG/CCdwR+TCEdwT4Lk" +
  b"W3UHGQlhAInCwkwuEY6QmiKmqoEXkhPCjggXSIIluCO1hBDJhF56QVJKaEdlAiW4JtBAj0EFdCFmEC9a6aMpCZxOgQRoCP1Mpwj0" +
  b"gAD/gAAABUlpY3BmAJQAAGFwbDAAIAAYwAACAgJBAAMEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQE" +
  b"BAQFBQYEBAQEBQUGBwQEBAQFBgcHBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUF" +
  b"BgcEBAQEBQYHB0AAAAStAAIwAlICT0AUAMkAowDaMHwmQmwU8QxDDxgKmM0M2MkZIWcZIQ8TcCAxEZYEOLaBzJEhTSiS+hDJ+Qdj" +
  b"vewICOSeCChZhCSFMCBIW4QglwUE9AgRHBgjLMIIEawINEghYLZN3JxcuahSKFHBBAiWCEk+ECMrQWmECHQlYp2bOYTveDEEOZnA" +
  b"gqSYnZRB2wQs1R1EEG4Qi2BEYgnEEZAhb+EyLgougkQwMQmIIeJsxBhDlBA83hNeOZAloEFEFJgkYkQhuIHtUQoIQO5UdkYiQwR7" +
  b"4kyETxBAmPg7kAJbgAipbFxzEeez2eyGezdREKkwVRCJWViEVspQlLFjsO0ixPS6mI26iiEEgvEUaThjWhD1MSEZaKolLEQXLRMN" +
  b"ItDZWnfev5EirIkToiSIo+K4RVKssWHilzE06SGdmbFP4hbnDMXKYvixQ2cywniQjYomMUyGTCew2fOyvKKTTESIqEWxGdYS8UeK" +
  b"vFHmTuLH9uEPxIEZK4JntBFsItQowSdIPeAF2PEE0KiE1CohUQqIrQqISymIPqEKsiGVN1MQySafxLn8/n9aO6aTEJkRFUQSlpTE" +
  b"M0vVxDtVWiqkaIuniuIykqqJSMKohelamIQn4pcKJJLJZLEsorxMVpoiy+oiELKxSMiOUyeTyfUPnTkKPiMTSiLLTiFD0UFORB5V" +
  b"aJusSPMzFFK3iStKI0VUWkji6E1MRdpEiPqKsUkmLPOZwxlDNYiUWfELpG6Jo9SIGXFhD+I2cIEfiKbMJuLERTiEJjRaEGiHnTSg" +
  b"xShe0Ig4ueEfkAhEgAD/gEASAMcAoQDbxdD4F8OA/DVOoCbnkb43R+izG6FLFAYysjEQYzqExURrQviaV35XK/wxGKQgtQ+wkSEh" +
  b"FwqxgVYSSRCFbVHsNJmXGIVKM2UxDTsQWy2CIugR4ipu9SkJqe3h4wcPbIcEKn4gii9mjLW/zJehKjfeRiyomCZmEEG0QqycdOWS" +
  b"7DxGziTYiZBExYhJi6fE/kob04k0OECNtKVNQRFMQk4I26Jp54gh8RuEMRJTFJiYITdEEM85yJHyMRohBiUuJBKti001jWYROCtF" +
  b"QKAPwFjBQAZMph6IUaYhxLiHOKkUBCHJwjOwoL03MfxXkEKUtuDvoQMygR7COQ6EEnRZS1KHkE1WCPyIReSlrgjtCOG3BBGQJVw/" +
  b"mOrn0wtf4ReJLWEKID9PoropL5De0qwy2DjJZkkCIm2EWgi2GB3jGj4lgIt7QYhTwSVWoJGwlwIW2RYT7CPgj0EtLdlBHlCPwmcj" +
  b"s/wRcKdgZeE/ZAigSUOUEfTBTgSmBYhdwgoXVaC2qRbHcIK2MgQ82VRiGIRFyIl2IsviLWgtrAQ3z8IKOK6GopIdUQU4QnETk3CF" +
  b"WZBCL1CRDAytbSZsIL2hD+mwQqGSlFtqYWJglFQIT+4gkqBDHoTgaYgirxLZlOYPuBrCS084QfuCfwlhsI210mCG/CCdwR+TCEdw" +
  b"T4LEW20EDISwgEThYSYXCMdITRFTNUCLyQnhRoQZSIIluCO1hBDJhF56QVJa8I7KBEtwTaCBHoIK6ELMIF6100ZSEzidAgjQEfsy" +
  b"nCPQgAD/gA=="

///|
test "prores p4444a8" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_p4444a8))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "e431205977e5a32bacde5984b14e26f8", "90fd8153aac4898a7c40571975dbef20",
  ])
}

///|
let pr_fix_alpha16 : Bytes = b"AAAMGGljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAC3wAAjAFxQWrQIAANwB8AItFcWcVbWdu7u7uMrkyZMmTJhAGTC/Ji1vHkFqC6jPN64fLj4Xa88FxK46PhfWQXayn" +
  b"gTxOWjs83Om+ITtlCfxMzERJn2yMSPx6qpIbZUcuQaaS1NU5o2QuiEFCCNKqeYuTcm06izy5TMXhJFMo5TD1A6ZkhGetjiYV5sYT" +
  b"NG7cLiNN7wkrYU4T4IyTykUNNjkdsZuFz9D2nCLKOWFrCLwhX7CZ439BO+OXhwrJ7GbISEYXgJ8EnaG10Iuq0erRvQrexCtRM2no" +
  b"riErKkKOPO+s5WCCojkdIpJJ1bxSn89ci2Ruo9XTROTPnEp9coraqF/OC6gvQaofnHEnO45W47cPCbhbjsG39jNs4q9Ppv2MJGqY" +
  b"QqjaSQqXYVVpgRE1ud+OR9Q/6+LCnIToyZnOWvpqPY4XeYaLrbMoUNKDM7AAwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCweCxQFwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfCwfBwfCwfCwfCwfCwfCwfCwfCwfCweCxQFwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfBwfCwfCwfCwfCwfCwfCweCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfBwfCwfCwfCwfCwfCweCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfBwfCwfCwfCweCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fBwfCwfCweCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"BweCwfCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfB" +
  b"wfCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfBw" +
  b"fCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfBwf" +
  b"CxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfCwfBxQF" +
  b"wfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfCwfCwfCECAAFsA" +
  b"UQB3+gefoLc7cV8FlT7uecTnxCpMCSgoG8ssMHoQEU8SFi2zEiUQJRIk4YI1HpgUmiLCiqBs8SFx2kJODMyZtjxMRHECmZsgZJib" +
  b"x46I3hiRiQQ9ibYfryYTyEkC8N0EHkCArEKSLJkyZMyvI9IpxaCJ+DZ0V+GGFfsCP4Gijjq1DM7KxMI648XEx/4SHy4+Jz34TPCc" +
  b"llP4S8Ij4X1kEZL4IZ7gyPD9MJnuCI7PALpEHEyjyJAm5Cbb8goopxbEqoZCbsEcs8KP4YmybBLhC1DI9Yk2IpiYklRWda2YJeyI" +
  b"ZMJaaENZ4R2wjt2FHHHCCTEZWiooFz3FBMI/Rx54T8ziTOBSsIUxJ1s7ilu4MibwlmEuZwVKnCXsGJ5xsJ3hNwbcPNjwoglg+Dg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Dg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Dg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Dg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Dg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+" +
  b"Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+EAAAMQWljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE" +
  b"BAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQE" +
  b"BAUFBAQEBAQFBQYEBAQEBQUGBwQEBAQFBgcHQAAAC6UAAjAF+QWgQIAAZgCBAIqVpZCBxU9d3NWMkPnkybRY1JviE1mkNIQK9gsT" +
  b"kbhsVjR4R4qRCsljxDzhG+h6gObagsfPWPcNiMkvj1cCfegrsLUBMsII6LDaJQbNnj9Dk5Rygc4wxTxovoJiYnoFyQ3Ie0Jr4Fap" +
  b"cjN0WnTWeVVeEVyU+IvTZirI+kgjiEim34TYMdayRmCFBeRxWiNW5FKc5Sdo0pXWiSpeCCInWYrUPUFzfBo1WDa3BOkdglXOH+xN" +
  b"LMZw/w5Qmq9Mwkb4JUEFSthtUjk9Q8TH/HmsyiTXrKH+pZZQmo4hdZm7mHgjTC6gxpCWBGC4hsWZoTZ0XRo2q0JS9rML3OQTs4jJ" +
  b"dSl2drOdzFXSUUwx+R16yRWZF2L+Ub/f6N1G82iymM3ezp5aol21MfY3HGj14xTuE+M5uOL7iynHFhf4ph/cJOw/Y3fX3seoE1fD" +
  b"LRXIjn1cpel1BsIT9DivsfhZJ8vMnl0CP+xZNgmSNkzst2LZslxIrBeaZ2D4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WKAuD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4OD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4OD4WD4WD4WDwWD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4OD4WDwWD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4ODwWD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WDwWD4OD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"DwWD4WD4WD4OD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD" +
  b"4WD4WD4WD4OD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4" +
  b"WD4WD4WD4OD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4W" +
  b"D4WD4WD4OD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4OD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4OKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WKAuD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WK" +
  b"AuD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4ODwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4" +
  b"WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4RAgABIAGMA" +
  b"bYi9JvnLEYx93d3BJkiZJ4oMg8ZxgyG4goJ3BegtILRBagoqgXEQ+NYr1x4IasRGKgrC+szs8P1x46sNnzFYXH8w2fH68zOh8IyD" +
  b"DCc4XYnk3hFlaTPXoibFpoQKwrhQx2BLNIW4TzRBSEVgROhaIWFqUKHsQwsfgjgUYaeEz4gSoRcESw88PlxVwTG/qFKYCWvxYSbc" +
  b"UE4zXCFsW6w2W2Gyxz8J+GwrLx6XgIH0yaRLlJptMJRdyEziupQUYSQ1UKcNwVNqUsULaRa5MuIQkWspbpJoS1TpsziFOEmZmBow" +
  b"SrY3heCzwRvs7i3FD/gifaWIimE2DR05mZFKRM2y2ZnBUseyncSSrBUaS63FjzhUX8NBfrCE2Du8b+D4WD4WD4WD4OD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4OD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4OD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4" +
  b"WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4W" +
  b"DwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WDwWD" +
  b"4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD" +
  b"4WD4WD4WD4Q="

///|
test "prores alpha16" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_alpha16))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "c5edac4893df83abec9212d4af0a44f6", "40ba570d7abba1a4230cdaecd680257f",
  ])
}

///|
let pr_fix_alpha8 : Bytes = b"AAAGKWljcGYAlAAAYXBsMAAgABjAAAICAkEAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABY0AAjACzgKzQIAANwB8AItFcWcVbWdu7u7uMrkyZMmTJhAGTC/Ji1vHkFqC6jPN64fLj4Xa88FxK46PhfWQXayn" +
  b"gTxOWjs83Om+ITtlCfxMzERJn2yMSPx6qpIbZUcuQaaS1NU5o2QuiEFCCNKqeYuTcm06izy5TMXhJFMo5TD1A6ZkhGetjiYV5sYT" +
  b"NG7cLiNN7wkrYU4T4IyTykUNNjkdsZuFz9D2nCLKOWFrCLwhX7CZ439BO+OXhwrJ7GbISEYXgJ8EnaG10Iuq0erRvQrexCtRM2no" +
  b"riErKkKOPO+s5WCCojkdIpJJ1bxSn89ci2Ruo9XTROTPnEp9coraqF/OC6gvQaofnHEnO45W47cPCbhbjsG39jNs4q9Ppv2MJGqY" +
  b"QqjaSQqXYVVpgRE1ud+OR9Q/6+LCnIToyZnOWvpqPY4XeYaLrbMoUNKDM7AFl111l111l111l111l111l111l111l12KXWXXXWXX" +
  b"XWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l112KWXXXWXXXWX" +
  b"XXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXYpZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWYpdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXXXWXXXWXXXWXX" +
  b"XWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l11wECAAFsAUQB3+gefoLc7" +
  b"cV8FlT7uecTnxCpMCSgoG8ssMHoQEU8SFi2zEiUQJRIk4YI1HpgUmiLCiqBs8SFx2kJODMyZtjxMRHECmZsgZJibx46I3hiRiQQ9" +
  b"ibYfryYTyEkC8N0EHkCArEKSLJkyZMyvI9IpxaCJ+DZ0V+GGFfsCP4Gijjq1DM7KxMI648XEx/4SHy4+Jz34TPCcllP4S8Ij4X1k" +
  b"EZL4IZ7gyPD9MJnuCI7PALpEHEyjyJAm5Cbb8goopxbEqoZCbsEcs8KP4YmybBLhC1DI9Yk2IpiYklRWda2YJeyIZMJaaENZ4R2w" +
  b"jt2FHHHCCTEZWiooFz3FBMI/Rx54T8ziTOBSsIUxJ1s7ilu4MibwlmEuZwVKnCXsGJ5xsJ3hNwbcPNjwotl111l111l111l111l1" +
  b"11l111l111l12KXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l" +
  b"111l111l112KWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111" +
  b"l111l111mKXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l" +
  b"111l112H3XXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l11" +
  b"1l112H3XXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l111l" +
  b"11wAAAZRaWNwZgCUAABhcGwwACAAGMAAAgICQQADBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQE" +
  b"BQUGBAQEBAUFBgcEBAQEBQYHBwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYH" +
  b"BAQEBAUGBwdAAAAFtQACMAMBAqhAgABmAIEAipWlkIHFT13c1YyQ+eTJtFjUm+ITWaQ0hAr2CxORuGxWNHhHipEKyWPEPOEb6HqA" +
  b"5tqCx89Y9w2IyS+PVwJ96CuwtQEywgjosNolBs2eP0OTlHKBzjDFPGi+gmJiegXJDch7QmvgVqlyM3RadNZ5VV4RXJT4i9NmKsj6" +
  b"SCOISKbfhNgx1rJGYIUF5HFaI1bkUpzlJ2jSldaJKl4IIidZitQ9QXN8GjVYNrcE6R2CVc4f7E0sxnD/DlCar0zCRvglQQVK2G1S" +
  b"OT1DxMf8eazKJNesof6lllCajiF1mbuYeCNMLqDGkJYEYLiGxZmhNnRdGjarQlL2swvc5BOziMl1KXZ2s53MVdJRTDH5HXrJFZkX" +
  b"Yv5Rv9/o3UbzaLKYzd7OnlqiXbUx9jccaPXjFO4T4zm44vuLKccWF/imH9wk7D9jd9fex6gTV8MtFciOfVyl6XUGwhP0OK+x+Fkn" +
  b"y8yeXQI/7Fk2CZI2TOy3YtmyXEisF5rdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXX" +
  b"XWXXXWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l112KWXXXWX" +
  b"XXWXXXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXYpZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWXXXWYpdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXXXWXXXWXX" +
  b"XWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddYQIAASABjAG2IvSb5yxGMfd3dwSZImSeKDIPGcYMhuIKCdwXo" +
  b"LSC0QWoKKoFxEPjWK9ceCGrERioKwvrM7PD9ceOrDZ8xWFx/MNnx+vMzofCMgwwnOF2J5N4RZWkz16ImxaaECsK4UMdgSzSFuE80" +
  b"QUhFYEToWiFhalCh7EMLH4I4FGGnhM+IEqEXBEsPPD5cVcExv6hSmAlr8WEm3FBOM1whbFusNlthssc/CfhsKy8el4CB9MmkS5Sa" +
  b"bTCUXchM4rqUFGEkNVCnDcFTalLFC2kWuTLiEJFrKW6SaEtU6bM4hThJmZgaMEq2N4Xgs8Eb7O4txQ/4In2liIphNg0dOZmRSkTN" +
  b"stmZwVLHsp3EkqwVGkutxY84VF/DQX6whNg7vN111l111l111l111l111l111l111l112KWXXXWXXXWXXXWXXXWXXXWXXXWXXXWX" +
  b"XYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXY" +
  b"pZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhd" +
  b"dZdddZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhddZ" +
  b"dddZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhddZdd" +
  b"dZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111g="

///|
test "prores alpha8" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_alpha8))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 10)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "28864b1f1b8d97346a98d0346c6a5c6a", "1e3c30ada30c139e308dec411f939ecd",
  ])
}

///|
let pr_fix_alpha16_12 : Bytes = b"AAAMGGljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAC3wAAjAFxQWrQIAANwB8AItFcWcVbWdu7u7uMrkyZMmTJhAGTC/Ji1vHkFqC6jPN64fLj4Xa88FxK46PhfWQXayn" +
  b"gTxOWjs83Om+ITtlCfxMzERJn2yMSPx6qpIbZUcuQaaS1NU5o2QuiEFCCNKqeYuTcm06izy5TMXhJFMo5TD1A6ZkhGetjiYV5sYT" +
  b"NG7cLiNN7wkrYU4T4IyTykUNNjkdsZuFz9D2nCLKOWFrCLwhX7CZ439BO+OXhwrJ7GbISEYXgJ8EnaG10Iuq0erRvQrexCtRM2no" +
  b"riErKkKOPO+s5WCCojkdIpJJ1bxSn89ci2Ruo9XTROTPnEp9coraqF/OC6gvQaofnHEnO45W47cPCbhbjsG39jNs4q9Ppv2MJGqY" +
  b"QqjaSQqXYVVpgRE1ud+OR9Q/6+LCnIToyZnOWvpqPY4XeYaLrbMoUNKDM7AAwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCxPFwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCweCxQFwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfCwfBwfCwfCwfCwfCwfCwfCwfCwfCweCxQFwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fCwfBwfCwfCwfCwfCwfCwfCweCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"CwfBwfCwfCwfCwfCwfCweCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfC" +
  b"wfBwfCwfCwfCweCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCw" +
  b"fBwfCwfCweCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwf" +
  b"BweCwfCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfB" +
  b"wfCwfCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfBw" +
  b"fCwfCxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfBwf" +
  b"CxQFwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfCwfBxQF" +
  b"wfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfCwfBwfCwfCwfCwfCwfCwfCwfCwfCweCwfCwfCwfCwfCwfCwfCECAAFsA" +
  b"UQB3+gefoLc7cV8FlT7uecTnxCpMCSgoG8ssMHoQEU8SFi2zEiUQJRIk4YI1HpgUmiLCiqBs8SFx2kJODMyZtjxMRHECmZsgZJib" +
  b"x46I3hiRiQQ9ibYfryYTyEkC8N0EHkCArEKSLJkyZMyvI9IpxaCJ+DZ0V+GGFfsCP4Gijjq1DM7KxMI648XEx/4SHy4+Jz34TPCc" +
  b"llP4S8Ij4X1kEZL4IZ7gyPD9MJnuCI7PALpEHEyjyJAm5Cbb8goopxbEqoZCbsEcs8KP4YmybBLhC1DI9Yk2IpiYklRWda2YJeyI" +
  b"ZMJaaENZ4R2wjt2FHHHCCTEZWiooFz3FBMI/Rx54T8ziTOBSsIUxJ1s7ilu4MibwlmEuZwVKnCXsGJ5xsJ3hNwbcPNjwoglg+Dg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Dg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Dg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Dg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Dg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FigLg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+" +
  b"Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+EAAAMQWljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE" +
  b"BAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQE" +
  b"BAUFBAQEBAQFBQYEBAQEBQUGBwQEBAQFBgcHQAAAC6UAAjAF+QWgQIAAZgCBAIqVpZCBxU9d3NWMkPnkybRY1JviE1mkNIQK9gsT" +
  b"kbhsVjR4R4qRCsljxDzhG+h6gObagsfPWPcNiMkvj1cCfegrsLUBMsII6LDaJQbNnj9Dk5Rygc4wxTxovoJiYnoFyQ3Ie0Jr4Fap" +
  b"cjN0WnTWeVVeEVyU+IvTZirI+kgjiEim34TYMdayRmCFBeRxWiNW5FKc5Sdo0pXWiSpeCCInWYrUPUFzfBo1WDa3BOkdglXOH+xN" +
  b"LMZw/w5Qmq9Mwkb4JUEFSthtUjk9Q8TH/HmsyiTXrKH+pZZQmo4hdZm7mHgjTC6gxpCWBGC4hsWZoTZ0XRo2q0JS9rML3OQTs4jJ" +
  b"dSl2drOdzFXSUUwx+R16yRWZF2L+Ub/f6N1G82iymM3ezp5aol21MfY3HGj14xTuE+M5uOL7iynHFhf4ph/cJOw/Y3fX3seoE1fD" +
  b"LRXIjn1cpel1BsIT9DivsfhZJ8vMnl0CP+xZNgmSNkzst2LZslxIrBeaZ2D4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WKAuD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4OD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4OD4WD4WD4WDwWD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4OD4WDwWD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4ODwWD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WDwWD4OD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"DwWD4WD4WD4OD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD" +
  b"4WD4WD4WD4OD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4" +
  b"WD4WD4WD4OD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4W" +
  b"D4WD4WD4OD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4OD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4OKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WKAuD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WK" +
  b"AuD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4ODwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4" +
  b"WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4RAgABIAGMA" +
  b"bYi9JvnLEYx93d3BJkiZJ4oMg8ZxgyG4goJ3BegtILRBagoqgXEQ+NYr1x4IasRGKgrC+szs8P1x46sNnzFYXH8w2fH68zOh8IyD" +
  b"DCc4XYnk3hFlaTPXoibFpoQKwrhQx2BLNIW4TzRBSEVgROhaIWFqUKHsQwsfgjgUYaeEz4gSoRcESw88PlxVwTG/qFKYCWvxYSbc" +
  b"UE4zXCFsW6w2W2Gyxz8J+GwrLx6XgIH0yaRLlJptMJRdyEziupQUYSQ1UKcNwVNqUsULaRa5MuIQkWspbpJoS1TpsziFOEmZmBow" +
  b"SrY3heCzwRvs7i3FD/gifaWIimE2DR05mZFKRM2y2ZnBUseyncSSrBUaS63FjzhUX8NBfrCE2Du8b+D4WD4WD4WD4OD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4OD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4OD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4WDwWD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4" +
  b"WD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4W" +
  b"DwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WDwWD" +
  b"4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WD4WKAuD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4WD4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD" +
  b"4WD4WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4" +
  b"WD4WD4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4W" +
  b"D4OD4WD4WD4WD4WH4mD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD4WD4WDwWD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4WD4OD" +
  b"4WD4WD4WD4Q="

///|
test "prores alpha16_12" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_alpha16_12))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 12)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "c148bf3f456326e48dad00e65dd2637d", "28108977bf62ecd7c5c04c50af217a0c",
  ])
}

///|
let pr_fix_alpha8_12 : Bytes = b"AAAGKWljcGYAlAAAYXBsMAAgABjAAAICAkEAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABY0AAjACzgKzQIAANwB8AItFcWcVbWdu7u7uMrkyZMmTJhAGTC/Ji1vHkFqC6jPN64fLj4Xa88FxK46PhfWQXayn" +
  b"gTxOWjs83Om+ITtlCfxMzERJn2yMSPx6qpIbZUcuQaaS1NU5o2QuiEFCCNKqeYuTcm06izy5TMXhJFMo5TD1A6ZkhGetjiYV5sYT" +
  b"NG7cLiNN7wkrYU4T4IyTykUNNjkdsZuFz9D2nCLKOWFrCLwhX7CZ439BO+OXhwrJ7GbISEYXgJ8EnaG10Iuq0erRvQrexCtRM2no" +
  b"riErKkKOPO+s5WCCojkdIpJJ1bxSn89ci2Ruo9XTROTPnEp9coraqF/OC6gvQaofnHEnO45W47cPCbhbjsG39jNs4q9Ppv2MJGqY" +
  b"QqjaSQqXYVVpgRE1ud+OR9Q/6+LCnIToyZnOWvpqPY4XeYaLrbMoUNKDM7AFl111l111l111l111l111l111l111l12KXWXXXWXX" +
  b"XWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l112KWXXXWXXXWX" +
  b"XXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXYpZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWYpdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXXXWXXXWXXXWXX" +
  b"XWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l11wECAAFsAUQB3+gefoLc7" +
  b"cV8FlT7uecTnxCpMCSgoG8ssMHoQEU8SFi2zEiUQJRIk4YI1HpgUmiLCiqBs8SFx2kJODMyZtjxMRHECmZsgZJibx46I3hiRiQQ9" +
  b"ibYfryYTyEkC8N0EHkCArEKSLJkyZMyvI9IpxaCJ+DZ0V+GGFfsCP4Gijjq1DM7KxMI648XEx/4SHy4+Jz34TPCcllP4S8Ij4X1k" +
  b"EZL4IZ7gyPD9MJnuCI7PALpEHEyjyJAm5Cbb8goopxbEqoZCbsEcs8KP4YmybBLhC1DI9Yk2IpiYklRWda2YJeyIZMJaaENZ4R2w" +
  b"jt2FHHHCCTEZWiooFz3FBMI/Rx54T8ziTOBSsIUxJ1s7ilu4MibwlmEuZwVKnCXsGJ5xsJ3hNwbcPNjwotl111l111l111l111l1" +
  b"11l111l111l12KXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l" +
  b"111l111l112KWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111" +
  b"l111l111mKXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l" +
  b"111l112H3XXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l11" +
  b"1l112H3XXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l111l" +
  b"11wAAAZRaWNwZgCUAABhcGwwACAAGMAAAgICQQADBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQE" +
  b"BQUGBAQEBAUFBgcEBAQEBQYHBwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYH" +
  b"BAQEBAUGBwdAAAAFtQACMAMBAqhAgABmAIEAipWlkIHFT13c1YyQ+eTJtFjUm+ITWaQ0hAr2CxORuGxWNHhHipEKyWPEPOEb6HqA" +
  b"5tqCx89Y9w2IyS+PVwJ96CuwtQEywgjosNolBs2eP0OTlHKBzjDFPGi+gmJiegXJDch7QmvgVqlyM3RadNZ5VV4RXJT4i9NmKsj6" +
  b"SCOISKbfhNgx1rJGYIUF5HFaI1bkUpzlJ2jSldaJKl4IIidZitQ9QXN8GjVYNrcE6R2CVc4f7E0sxnD/DlCar0zCRvglQQVK2G1S" +
  b"OT1DxMf8eazKJNesof6lllCajiF1mbuYeCNMLqDGkJYEYLiGxZmhNnRdGjarQlL2swvc5BOziMl1KXZ2s53MVdJRTDH5HXrJFZkX" +
  b"Yv5Rv9/o3UbzaLKYzd7OnlqiXbUx9jccaPXjFO4T4zm44vuLKccWF/imH9wk7D9jd9fex6gTV8MtFciOfVyl6XUGwhP0OK+x+Fkn" +
  b"y8yeXQI/7Fk2CZI2TOy3YtmyXEisF5rdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXX" +
  b"XWXXXWXXXWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddZil111l111l111l111l111l111l111l112KWXXXWX" +
  b"XXWXXXWXXXWXXXWXXXWXXXWXXYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXYpZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWXXXWYpdddZdddZdddZdddZdddZdddZdddZdddill111l111l111l111l111l111l111l12KXWXXXWXXXWXX" +
  b"XWXXXWXXXWXXXWXXXWXYpddZdddZdddZdddZdddZdddZdddZdddYQIAASABjAG2IvSb5yxGMfd3dwSZImSeKDIPGcYMhuIKCdwXo" +
  b"LSC0QWoKKoFxEPjWK9ceCGrERioKwvrM7PD9ceOrDZ8xWFx/MNnx+vMzofCMgwwnOF2J5N4RZWkz16ImxaaECsK4UMdgSzSFuE80" +
  b"QUhFYEToWiFhalCh7EMLH4I4FGGnhM+IEqEXBEsPPD5cVcExv6hSmAlr8WEm3FBOM1whbFusNlthssc/CfhsKy8el4CB9MmkS5Sa" +
  b"bTCUXchM4rqUFGEkNVCnDcFTalLFC2kWuTLiEJFrKW6SaEtU6bM4hThJmZgaMEq2N4Xgs8Eb7O4txQ/4In2liIphNg0dOZmRSkTN" +
  b"stmZwVLHsp3EkqwVGkutxY84VF/DQX6whNg7vN111l111l111l111l111l111l111l112KWXXXWXXXWXXXWXXXWXXXWXXXWXXXWX" +
  b"XYpdZdddZdddZdddZdddZdddZdddZdddZdil11l111l111l111l111l111l111l111mKXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXY" +
  b"pZdddZdddZdddZdddZdddZdddZdddZddil1l111l111l111l111l111l111l111l2KXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhd" +
  b"dZdddZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhddZ" +
  b"dddZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhddZdd" +
  b"dZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111g="

///|
test "prores alpha8_12" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_alpha8_12))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 12)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "03176715f5c7953c5af720956a801da7", "4912d92e1a90b97ec4a0e6e669da6a29",
  ])
}

///|
let pr_fix_p4444a16_12 : Bytes = b"AAAFTGljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABLAAAjACUwJRQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5B2O97AgI" +
  b"5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5mcCCpJid" +
  b"lEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJDBHviTIRP" +
  b"EECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBctEw0i0Nla" +
  b"d96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLxR4q8UeZO" +
  b"4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKWlMQzS9XE" +
  b"O1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5EHlVom6xI" +
  b"8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIedNKDFKF7Q" +
  b"iDi54R+QCESAAAD/gEASAMcAowDa1ZD4F8OYRw1zqAn59G+N0IKLcboUsUBjKyMRBjGoS1RGtC+JpXdlcr/DEYpCC1DvCTIRkXij" +
  b"FxZiWSIQrao6YLJWYGIVKc2UxDTsQWyx9dAj1ETd6lITU9vDxg4e2Q4IVNEQqm7P4pb/Ml6EqN91FFlRMEzMIINohVk46s0tsPEb" +
  b"OJNiJkETFiEmKogE9kob04k0OECNtKVOQeKYhJwRt0SQs8QQ+I3CGIkpikxMEJuiCGec5Ej5GI0QgxOXEglWxaaaxrMInCpFAJoE" +
  b"CBZwTwGZL4IohRniHE+Ic2qRQEIcnCM6y5em5j2CPIIUpbcHfQgZlAj2EYh2IJGi+l6TKCE1WCPyIReSlrAjtCOG3BBGQJVw/mOr" +
  b"n0wtf4ReJLWELwUJ6dEI6KS+QQ8qwy2DjJZpICIm2EWgi2GB3jKj4lwIt7QYhTwSU3oImwlwb0tkWE+wj4I9BLS3ZQR5Qj8JnI7P" +
  b"8EXCnYGRP4BqCEBIQ4QSdsFKBJYFiF3CGhdVoLahFsdwgrYyBDzZVBGIRFyIl2IsviLWgtrAQ3z8IKOLqGgsI6ogpshOIoJuEKsy" +
  b"CEXqFiGRla2kzYQXtCH9MIyDJSi21MLEwSioEJ6QgZkAhj0JwNMQRV4lsynMH3A1hJaecIP3BP4RYZCNtdJghvwgncEfkwhHcE+C" +
  b"5Ft1BxkJYQCJwsJMLhGOkJoipqqBF5ITwo4IF0iCJbgjtYQQyYReekFSSmhHZQIluCbQQI9BBXQhZhAvWumjKQmcToEEaAj9TKcI" +
  b"9IAAAP+AAAAFS2ljcGYAlAAAYXBsMAAgABjAAAICAkIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUE" +
  b"BAQEBAUFBgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQE" +
  b"BQUGBwQEBAQFBgcHQAAABK8AAjACUwJQQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5" +
  b"B2O97AgI5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5" +
  b"mcCCpJidlEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJD" +
  b"BHviTIRPEECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBct" +
  b"Ew0i0Nlad96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLx" +
  b"R4q8UeZO4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKW" +
  b"lMQzS9XEO1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5E" +
  b"HlVom6xI8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIed" +
  b"NKDFKF7QiDi54R+QCESAAAD/gEASAMcAoQDbxdD4F8OA/DVOoCbnkb43R+izG6FLFAYysjEQYzqExURrQviaV35XK/wxGKQgtQ+w" +
  b"kSEhFwqxgVYSSRCFbVHsNJmXGIVKM2UxDTsQWy2CIugR4ipu9SkJqe3h4wcPbIcEKn4gii9mjLW/zJehKjfeRiyomCZmEEG0Qqyc" +
  b"dOWS7DxGziTYiZBExYhJi6fE/kob04k0OECNtKVNQRFMQk4I26Jp54gh8RuEMRJTFJiYITdEEM85yJHyMRohBiUuJBKti001jWYR" +
  b"OCtFQKAPwFjBQAZMph6IUaYhxLiHOKkUBCHJwjOwoL03MfxXkEKUtuDvoQMygR7COQ6EEnRZS1KHkE1WCPyIReSlrgjtCOG3BBGQ" +
  b"JVw/mOrn0wtf4ReJLWEKID9PoropL5De0qwy2DjJZkkCIm2EWgi2GB3jGj4lgIt7QYhTwSVWoJGwlwIW2RYT7CPgj0EtLdlBHlCP" +
  b"wmcjs/wRcKdgZeE/ZAigSUOUEfTBTgSmBYhdwgoXVaC2qRbHcIK2MgQ82VRiGIRFyIl2IsviLWgtrAQ3z8IKOK6GopIdUQU4QnET" +
  b"k3CFWZBCL1CRDAytbSZsIL2hD+mwQqGSlFtqYWJglFQIT+4gkqBDHoTgaYgirxLZlOYPuBrCS084QfuCfwlhsI210mCG/CCdwR+T" +
  b"CEdwT4LEW20EDISwgEThYSYXCMdITRFTNUCLyQnhRoQZSIIluCO1hBDJhF56QVJa8I7KBEtwTaCBHoIK6ELMIF6100ZSEzidAgjQ" +
  b"EfsynCPQgAAA/4A="

///|
test "prores p4444a16_12" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_p4444a16_12))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 12)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "41ff3ec732d4e2cfcc414b1941b6f29e", "2a8e31f8ba795b7936b16781a44db779",
  ])
}

///|
let pr_fix_p4444a8_12 : Bytes = b"AAAFSmljcGYAlAAAYXBsMAAgABjAAAICAkEAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAABK4AAjACUgJQQBQAyQCjANowfCZCbBTxDEMPGAqYzQzYyRkhZxkhDxNwIDERlgQ4toHMkSFNKJL6EMn5B2O97AgI" +
  b"5J4IKFmEJIUwIEhbhCCXBQT0CBEcGCMswggRrAg0SCFgtk3cnFy5qFIoUcEECJYIST4QIytBaYQIdCVinZs5hO94MQQ5mcCCpJid" +
  b"lEHbBCzVHUQQbhCLYERiCcQRkCFv4TIuCi6CRDAxCYgh4mzEGEOUEDzeE145kCWgQUQUmCRiRCG4ge1RCghA7lR2RiJDBHviTIRP" +
  b"EECY+DuQAluACKlsXHMR57PZ7IZ7N1EQqTBVEIlZWIRWylCUsWOw7SLE9LqYjbqKIQSC8RRpOGNaEPUxIRloqiUsRBctEw0i0Nla" +
  b"d96/kSKsiROiJIij4rhFUqyxYeKXMTTpIZ2ZsU/iFucMxcpi+LFDZzLCeJCNiiYxTIZMJ7DZ87K8opNMRIioRbEZ1hLxR4q8UeZO" +
  b"4sf24Q/EgRkrgme0EWwi1CjBJ0g94AXY8QTQqITUKiFRCoitCohLKYg+oQqyIZU3UxDJJp/Eufz+f1o7ppMQmREVRBKWlMQzS9XE" +
  b"O1VaKqRoi6eK4jKSqolIwqiF6VqYhCfilwokkslksSyivExWmiLL6iIQsrFIyI5TJ5PJ9Q+dOQo+IxNKIstOIUPRQU5EHlVom6xI" +
  b"8zMUUreJK0ojRVRaSOLoTUxF2kSI+oqxSSYs85nDGUM1iJRZ8Qukbomj1IgZcWEP4jZwgR+Ipswm4sRFOIQmNFoQaIedNKDFKF7Q" +
  b"iDi54R+QCESAAP+AQBIAxwCjANrVkPgXw5hHDXOoCfn0b43QgotxuhSxQGMrIxEGMahLVEa0L4mld2Vyv8MRikILUO8JMhGReKMX" +
  b"FmJZIhCtqjpgslZgYhUpzZTENOxBbLH10CPURN3qUhNT28PGDh7ZDghU0RCqbs/ilv8yXoSo33UUWVEwTMwgg2iFWTjqzS2w8Rs4" +
  b"k2ImQRMWISYqiAT2ShvTiTQ4QI20pU5B4piEnBG3RJCzxBD4jcIYiSmKTEwQm6IIZ5zkSPkYjRCDE5cSCVbFpprGswicKkUAmgQI" +
  b"FnBPAZkvgiiFGeIcT4hzapFAQhycIzrLl6bmPYI8ghSltwd9CBmUCPYRiHYgkaL6XpMoITVYI/IhF5KWsCO0I4bcEEZAlXD+Y6uf" +
  b"TC1/hF4ktYQvBQnp0QjopL5BDyrDLYOMlmkgIibYRaCLYYHeMqPiXAi3tBiFPBJTegibCXBvS2RYT7CPgj0EtLdlBHlCPwmcjs/w" +
  b"RcKdgZE/gGoIQEhDhBJ2wUoElgWIXcIaF1WgtqEWx3CCtjIEPNlUEYhEXIiXYiy+ItaC2sBDfPwgo4uoaCwjqiCmyE4igm4QqzII" +
  b"ReoWIZGVraTNhBe0If0wjIMlKLbUwsTBKKgQnpCBmQCGPQnA0xBFXiWzKcwfcDWElp5wg/cE/hFhkI210mCG/CCdwR+TCEdwT4Lk" +
  b"W3UHGQlhAInCwkwuEY6QmiKmqoEXkhPCjggXSIIluCO1hBDJhF56QVJKaEdlAiW4JtBAj0EFdCFmEC9a6aMpCZxOgQRoCP1Mpwj0" +
  b"gAD/gAAABUlpY3BmAJQAAGFwbDAAIAAYwAACAgJBAAMEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQE" +
  b"BAQFBQYEBAQEBQUGBwQEBAQFBgcHBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUF" +
  b"BgcEBAQEBQYHB0AAAAStAAIwAlICT0AUAMkAowDaMHwmQmwU8QxDDxgKmM0M2MkZIWcZIQ8TcCAxEZYEOLaBzJEhTSiS+hDJ+Qdj" +
  b"vewICOSeCChZhCSFMCBIW4QglwUE9AgRHBgjLMIIEawINEghYLZN3JxcuahSKFHBBAiWCEk+ECMrQWmECHQlYp2bOYTveDEEOZnA" +
  b"gqSYnZRB2wQs1R1EEG4Qi2BEYgnEEZAhb+EyLgougkQwMQmIIeJsxBhDlBA83hNeOZAloEFEFJgkYkQhuIHtUQoIQO5UdkYiQwR7" +
  b"4kyETxBAmPg7kAJbgAipbFxzEeez2eyGezdREKkwVRCJWViEVspQlLFjsO0ixPS6mI26iiEEgvEUaThjWhD1MSEZaKolLEQXLRMN" +
  b"ItDZWnfev5EirIkToiSIo+K4RVKssWHilzE06SGdmbFP4hbnDMXKYvixQ2cywniQjYomMUyGTCew2fOyvKKTTESIqEWxGdYS8UeK" +
  b"vFHmTuLH9uEPxIEZK4JntBFsItQowSdIPeAF2PEE0KiE1CohUQqIrQqISymIPqEKsiGVN1MQySafxLn8/n9aO6aTEJkRFUQSlpTE" +
  b"M0vVxDtVWiqkaIuniuIykqqJSMKohelamIQn4pcKJJLJZLEsorxMVpoiy+oiELKxSMiOUyeTyfUPnTkKPiMTSiLLTiFD0UFORB5V" +
  b"aJusSPMzFFK3iStKI0VUWkji6E1MRdpEiPqKsUkmLPOZwxlDNYiUWfELpG6Jo9SIGXFhD+I2cIEfiKbMJuLERTiEJjRaEGiHnTSg" +
  b"xShe0Ig4ueEfkAhEgAD/gEASAMcAoQDbxdD4F8OA/DVOoCbnkb43R+izG6FLFAYysjEQYzqExURrQviaV35XK/wxGKQgtQ+wkSEh" +
  b"FwqxgVYSSRCFbVHsNJmXGIVKM2UxDTsQWy2CIugR4ipu9SkJqe3h4wcPbIcEKn4gii9mjLW/zJehKjfeRiyomCZmEEG0QqycdOWS" +
  b"7DxGziTYiZBExYhJi6fE/kob04k0OECNtKVNQRFMQk4I26Jp54gh8RuEMRJTFJiYITdEEM85yJHyMRohBiUuJBKti001jWYROCtF" +
  b"QKAPwFjBQAZMph6IUaYhxLiHOKkUBCHJwjOwoL03MfxXkEKUtuDvoQMygR7COQ6EEnRZS1KHkE1WCPyIReSlrgjtCOG3BBGQJVw/" +
  b"mOrn0wtf4ReJLWEKID9PoropL5De0qwy2DjJZkkCIm2EWgi2GB3jGj4lgIt7QYhTwSVWoJGwlwIW2RYT7CPgj0EtLdlBHlCPwmcj" +
  b"s/wRcKdgZeE/ZAigSUOUEfTBTgSmBYhdwgoXVaC2qRbHcIK2MgQ82VRiGIRFyIl2IsviLWgtrAQ3z8IKOK6GopIdUQU4QnETk3CF" +
  b"WZBCL1CRDAytbSZsIL2hD+mwQqGSlFtqYWJglFQIT+4gkqBDHoTgaYgirxLZlOYPuBrCS084QfuCfwlhsI210mCG/CCdwR+TCEdw" +
  b"T4LEW20EDISwgEThYSYXCMdITRFTNUCLyQnhRoQZSIIluCO1hBDJhF56QVJa8I7KBEtwTaCBHoIK6ELMIF6100ZSEzidAgjQEfsy" +
  b"nCPQgAD/gA=="

///|
test "prores p4444a8_12" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_p4444a8_12))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    assert_eq(frames[0].bit_depth, 12)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "41ff3ec732d4e2cfcc414b1941b6f29e", "2a8e31f8ba795b7936b16781a44db779",
  ])
}

///|
let pr_fix_il_tff : Bytes = b"AAADx2ljcGYAlAAATGF2YwAgABiEAAICAgAAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAAZYAATABjDA3ALQATEMhbwF43fRh1LLyXXZfEmUTuQSieyqb+ea9CVFYSCRL5csekOSaTyRti5MxD2ImLK+IdxCF" +
  b"UtXNka65shbESSSJTLW9LxFQpbOiVSEb5cqaiZrIzjyV43zojyPQikhC5Ki5w8SRY5dyHSc4iEVuOw0sOO2GkNHkIk0mmUabES0a" +
  b"s1HuMSIiRhE9UypFK5dK5auacpG3lroaUSLI1Fi3bW5blki3BmRWC0kJiJTlthsXNiMVslovFYtnjeoanM1m8pzFbCndTw5iHTJG" +
  b"hdEM2Nq1y6IWlOVyfql8t65iBAk6wsuofiaS04RdBHoGWgYs4pZ56I+4TL/WuTRDmK53AjCJZfo6ZryUjLV5ulIVRmhTCe1T1kuS" +
  b"9Cuoy2X9ImylK2MKkbXL/IfiJtG33No+qfRONXKVVl+dDKw7VI1U7LZzfZEeKUJbCls7bGXPSEOyqNiOrFMjoS343UVW+1ior5ky" +
  b"RtkqIRVGnaj6LllKLaLvdFtE0nb++nM3y16yz+Fs9ddYoIln8EAAAAGVAAEwAYswNgC4AEr0pVUGgQyuYZTK8k12axLlExkEonss" +
  b"lvEW6ejJFcSyv6Ll3IIesmEL5K8TF38gmxcJKOIbxHUQmqTNmf3z5CWJxFyGrtfr8QEbPnWshO+XqxXPbGUUTLeLrO3limTKEKxK" +
  b"FznFflJBaJ9463OSUGllNQXkOYUYLTzXHVNI8okQonCWkepjqOjdjPUOaKLUTrU5EEbSuXXoQVlynH5i2pQaTKKKPJrpYT8od+DD" +
  b"TEbxo/MaCFsMidQmXjUVjG4XxDU5m85leYrYU3t/DmIdyM0F5CmYR5+jFlEWku/2mlX3zEECTrCy+ibqS0SE+gj0wKtA5pP/vS9K" +
  b"D9H2uaRIznZwGcCAifajohozFeas2/TKIM0ra5Ei07kurqE9RlcI+QQpz3onOuQNqkrSvoj2UTi3qo2y2qTIvG6I+dT9C+IS3E5J" +
  b"C1SrJqd/e3iKzLJKdlqfUrYtU1VSwI8wU16p1MEfSaO3GIvVxFtc6pImdqntctSTqWjUJS6eXzcJfu9ChNs2VYsL1wAAA8hpY3Bm" +
  b"AJQAAExhdmMAIAAYhAACAgIAAAMEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUG" +
  b"BwQEBAQFBgcHBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUFBgcEBAQEBQYHB0AA" +
  b"AAGWAAEwAYwwNwC1AEtDIXaBgN3/h1LryXX5fEmUTuQSieyqb+JKuhKisJBIl8uWvSHJNJciNsXJmIexExZZwh3EIVS1c2Rt/NkL" +
  b"YiSSRKZaNHiKhS2dEqkI3y9U1EzWRnFzKeP86I8j0IpIQuRFC5w8S8scu5DpOcRCK3HYaWHHbDSGjyESbRJlGmxEtGrNR7jEiIkY" +
  b"RPVMqRSuXSuWrmnKRVnLXQ0okWRqLFua3LcskW4MyKwWkhMRKctsNi5sRitkWi0WC2eN6hqczWbynMVsKd1PDWIdMk0bRDNjatd6" +
  b"IWlOVyfql8t65iBAk6wsuofiaTosJ9BHoHIis4pZ56I+4TL/WuTRDmK53AjAiWX6Oma8lIy1ebpSFUZoUwntU9ZLkvQrqMtl/WhM" +
  b"pStjCpG1y/yH4ibRt9zaPqn0TjVylVZfnQusO1SNVOy2c32RHilCWwpbO2xlz0hDsqjYjqxTI6Et+N1FVvtYqK+ZMkbZKiEVRp2o" +
  b"+i5ZSi2i73RbRNJ2/vpzN8tess/hbPXXWKCJZ4BAAAABlgABMAGMMDYAuABK9KVVBoEMpiGU0vJNfmsS5RMZBKJ7KpbxFkr6MkVx" +
  b"LK/o2Xcgh6yYQvkrxcy/kE2LhJRxDeI6iE1SZszRpz5CWJxFyGrtcvxARs+dayE75erFc1sZRTxC3jazt5Z6ZMoQrEoXOcVkXkLR" +
  b"PvHW5ySg0spqC8hzCjBaea46ppHlEiFEWa0j1MdR0au9Q5ootROtTkQRtK5dehBWXzOPzFtSg0mUUNprpYT8od+DDTEbxo/MaCFs" +
  b"MidQmF41FYxuF8Q1OZvOZXmK2Ft7fw5iHcjaG5CmYR5+jFlEWku/2mlX3zEECTrCy6h7qTosJ9BHpgVaBzSfX3pemD9H2uaRIznZ" +
  b"wGcAgIn2o6IaM1XmrNv0yiC9K2uRItOcrq6hPUZXCPkEKc96JzrkDapK0r6I9lE4t6qNstqkyLxuiPnU9oVxCW4nIhPVKsmp397e" +
  b"IrMskp2Wp9Sti1TVVLAjzBTXqnUwR9Jo7cYi9XEW1zqkiZ2qe1y1JOpaNQlLp5fNwl+70KE2zZViwvXA"

///|
test "prores il_tff" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il_tff))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "edf3e3693b97a1b3c1cad1984d29cfa8", "5ae5d757f8ff58cf1a20223f85d07c4b",
  ])
}

///|
let pr_fix_il_bff : Bytes = b"AAADx2ljcGYAlAAATGF2YwAgABiIAAICAgAAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAAZUAATABizA2ALgASvSlVQaBDK5hlMryTXZrEuUTGQSieyyW8Rbp6MkVxLK/ouXcgh6yYQvkrxMXfyCbFwko4hvE" +
  b"dRCapM2Z/fPkJYnEXIau1+vxARs+dayE75erFc9sZRRMt4us7eWKZMoQrEoXOcV+UkFon3jrc5JQaWU1BeQ5hRgtPNcdU0jyiRCi" +
  b"cJaR6mOo6N2M9Q5ootROtTkQRtK5dehBWXKcfmLalBpMooo8mulhPyh34MNMRvGj8xoIWwyJ1CZeNRWMbhfENTmbzmV5ithTe38O" +
  b"Yh3IzQXkKZhHn6MWURaS7/aaVffMQQJOsLL6JupLRIT6CPTAq0Dmk/+9L0oP0fa5pEjOdnAZwICJ9qOiGjMV5qzb9MogzStrkSLT" +
  b"uS6uoT1GVwj5BCnPeic65A2qStK+iPZROLeqjbLapMi8boj51P0L4hLcTkkLVKsmp397eIrMskp2Wp9Sti1TVVLAjzBTXqnUwR9J" +
  b"o7cYi9XEW1zqkiZ2qe1y1JOpaNQlLp5fNwl+70KE2zZViwvXQAAAAZYAATABjDA3ALQATEMhbwF43fRh1LLyXXZfEmUTuQSieyqb" +
  b"+ea9CVFYSCRL5csekOSaTyRti5MxD2ImLK+IdxCFUtXNka65shbESSSJTLW9LxFQpbOiVSEb5cqaiZrIzjyV43zojyPQikhC5Ki5" +
  b"w8SRY5dyHSc4iEVuOw0sOO2GkNHkIk0mmUabES0as1HuMSIiRhE9UypFK5dK5auacpG3lroaUSLI1Fi3bW5blki3BmRWC0kJiJTl" +
  b"thsXNiMVslovFYtnjeoanM1m8pzFbCndTw5iHTJGhdEM2Nq1y6IWlOVyfql8t65iBAk6wsuofiaS04RdBHoGWgYs4pZ56I+4TL/W" +
  b"uTRDmK53AjCJZfo6ZryUjLV5ulIVRmhTCe1T1kuS9Cuoy2X9ImylK2MKkbXL/IfiJtG33No+qfRONXKVVl+dDKw7VI1U7LZzfZEe" +
  b"KUJbCls7bGXPSEOyqNiOrFMjoS343UVW+1ior5kyRtkqIRVGnaj6LllKLaLvdFtE0nb++nM3y16yz+Fs9ddYoIln8AAAA8hpY3Bm" +
  b"AJQAAExhdmMAIAAYiAACAgIAAAMEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUG" +
  b"BwQEBAQFBgcHBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUFBgcEBAQEBQYHB0AA" +
  b"AAGWAAEwAYwwNgC4AEr0pVUGgQymIZTS8k1+axLlExkEonsqlvEWSvoyRXEsr+jZdyCHrJhC+SvFzL+QTYuElHEN4jqITVJmzNGn" +
  b"PkJYnEXIau1y/EBGz51rITvl6sVzWxlFPELeNrO3lnpkyhCsShc5xWReQtE+8dbnJKDSymoLyHMKMFp5rjqmkeUSIURZrSPUx1HR" +
  b"q71Dmii1E61ORBG0rl16EFZfM4/MW1KDSZRQ2mulhPyh34MNMRvGj8xoIWwyJ1CYXjUVjG4XxDU5m85leYrYW3t/DmIdyNobkKZh" +
  b"Hn6MWURaS7/aaVffMQQJOsLLqHupOiwn0EemBVoHNJ9fel6YP0fa5pEjOdnAZwCAifajohozVeas2/TKIL0ra5Ei05yurqE9RlcI" +
  b"+QQpz3onOuQNqkrSvoj2UTi3qo2y2qTIvG6I+dT2hXEJbiciE9Uqyanf3t4isyySnZan1K2LVNVUsCPMFNeqdTBH0mjtxiL1cRbX" +
  b"OqSJnap7XLUk6lo1CUunl83CX7vQoTbNlWLC9cBAAAABlgABMAGMMDcAtQBLQyF2gYDd/4dS68l1+XxJlE7kEonsqm/iSroSorCQ" +
  b"SJfLlr0hyTSXIjbFyZiHsRMWWcIdxCFUtXNkbfzZC2IkkkSmWjR4ioUtnRKpCN8vVNRM1kZxcynj/OiPI9CKSELkRQucPEvLHLuQ" +
  b"6TnEQitx2Glhx2w0ho8hEm0SZRpsRLRqzUe4xIiJGET1TKkUrl0rlq5pykVZy10NKJFkaixbmty3LJFuDMisFpITESnLbDYubEYr" +
  b"ZFotFgtnjeoanM1m8pzFbCndTw1iHTJNG0QzY2rXeiFpTlcn6pfLeuYgQJOsLLqH4mk6LCfQR6ByIrOKWeeiPuEy/1rk0Q5iudwI" +
  b"wIll+jpmvJSMtXm6UhVGaFMJ7VPWS5L0K6jLZf1oTKUrYwqRtcv8h+Im0bfc2j6p9E41cpVWX50LrDtUjVTstnN9kR4pQlsKWzts" +
  b"Zc9IQ7Ko2I6sUyOhLfjdRVb7WKivmTJG2SohFUadqPouWUotou90W0TSdv76czfLXrLP4Wz111igiWeA"

///|
test "prores il_bff" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il_bff))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuv422p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "edf3e3693b97a1b3c1cad1984d29cfa8", "5ae5d757f8ff58cf1a20223f85d07c4b",
  ])
}

///|
let pr_fix_il4444a16 : Bytes = b"AAAYP2ljcGYAlAABYXBsMAAgABjEAAICAgIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAAC5cAATALjUABAb8CNQMSAw3AKiABMQASHAQQBhwBn/CHgAn1gE/sBAWAwpAJ/YPRAJRICAsDA4GBwMDgG40DA4F5" +
  b"QcSBgYgCz1AeFgLxCAneDAIBL7AIWoE7wRGCIw5YEtwRGAppAaOhyiARnQFLoHSDBpkBDsLoYDR6CQCAIzYIbE1FeK8V4FixXkEZ" +
  b"oriBpkLOCKDBukDdQQcYVKAo+D1jCoQd0FMGIaBN4MUMDB0Bg8BAZFWKtiHbFWIkFwsCA15DPg/owVVAZZAqMYI4gKmgcqIzgvCF" +
  b"lFWZ27cQ4ORbhmwr4hiB10DA4HTjHNAaTAt0YQaBaINcMvQLTBnhhdICuoE4jAkFA+UCRRhyIGPgtIxIQJJBShiwgp4XQwFBkCDQ" +
  b"IHGBr6BM4FLr9+/Bv78ELjJfEBXaCqhARzBPIXQwVVBIQd8YQSEyHaMckH7DeGDrIG4kbs5wA0rsHoeHRABG6zBMBhdIFRjiMvQU" +
  b"kEIGCDIEHCCxgtEKAYsoTYJEMSUGNDPGHKhVhfDEhBTSIY6o1hxjbVQGwMdUCIwohhHoKaNwypNQtBlaJYe4wjkHvFcZUg6I/jOE" +
  b"cQsRlSVhSGdIli2M7QVsbxiOhmiOJ8AvHANxwLHDHAPSABFHEeAD/GLkHWgM0wC/iAzTB1oBa9ASVj1NICSsJiAkrNIBdEgNXQFD" +
  b"RAKGQF+UHigGUsD7UD7YBlJAWUg2MDDoCf0FrgEXcFrgJ/S1AWCgiiA1ygikBS9A+aBbwgLfgbWgqgQB/TBjoRKCFoRMBz2EDCZn" +
  b"kIGCsQgZ5A5BGmMIhggbahdQXAQLjBu0Y4LygXYgvMCvEENh2oEwodsO9B2YMIIGFgkSBg0CBxAQNAweELB5ocskg0EkhywKvQJC" +
  b"gJhoCkyAmHDPQVUIBlmHlARIEAiTByEJqHZE1E2HXD5k9WCtjPF+M8LG4lkCl0CzUCl4GBIOvAjJARfQIyiEgTzC3QdJC3gtCBU8" +
  b"EHECDS5Bu4G4iA3CBXa7BBhAg8CQEENgUsgKTIFLQLLQI/gRkh/oEZQSVBTYOWIHKgmaCDQIHEBA0EGQTKD+CB/IZ0rgwkWJXBX5" +
  b"XFiBv6EgEARlwIgiGIQoOQhIBAkcTYNeIGvgtKDHQoUGYQoYfiFRPUck9gRR+D3Du/AQ/8Dog+KFnBBxAg0CQEUITggnYKghnQQY" +
  b"QIPLkEHgQMICB4IOgtMEjECRxMVoeUE7R9ialsKFBO0KGMyGjPEFaTyKiGHHoQ9w90dQhri7CPEEdEFBEQgIhhTxWEK0PZHuCXIR" +
  b"SCXW0J+F8guyF9FdDThjoa6GPD3QqYSwgl8IHmHuIPacojwzxBnYQfwoEE9QoLKOcUUVkUYViIciERwqgA9cAtgAbfAIsACi8Crw" +
  b"LgAJX4AouBSMBJSAVBQEg4D78JqGpCFgM3QWuCmwfqAoXAs+AUuQFq4BE3CkgKGQZCD5QLfgFnsAwZgYfA/CA39AdqgIuwDKWDgw" +
  b"TSBgcAixgX5AIRIbsMmBv8c4GvwGk0Agsg60H9gIzwFYIKJByYCJMDVYNNAUMg00JCAShwVRAqOCqIDR8ErgMbRjhfoOsgIzRJge" +
  b"1DLgk0FHhDQfeBkMLOBhcLODlQ1INNBBoNNBuoE4QbuBA8DcYN0g3UFTh2wQyBCaDHIVMMaCZyZPIMdC2hURzjtB8oMLAlSC0Qcu" +
  b"IcEGgQPAwcgg0BAaBg8Hzj/OoKrBnIfkBHOGnAXvgUtAUIgKTwSKC0QOnga9CRg78FUQKjgqiCqwKmhtQKmgW/AaXgjkEHgjkb4W" +
  b"kGkgqcDF5VDsgn0NyGdBAoXMJeJcdoLxBDILTAr1AjOGNATCg68C8oUMGPgYwghiOccYdl+DpwfyCZQUyEHBaIoQLngg8DGIeUYJ" +
  b"fAQlgg0LuAm1BcYXSF1B84N3AyGCDQNpjRARJgSDAwKCgQdaB0yMSHJB14QdJAQVCog18SIKZCfgbVGCC9RYgwkWIIMggxBBkBQa" +
  b"GeiagWbBaEDX4JPAzuC7QW2CRQnIVkHZgqsD2oSCCNwkECu4fkCCNQCWwKQgjkLGCOQkUFVIKogqsFoQzkCYYJkhBS2GdAilBFoI" +
  b"ZH2OUFYgUvLYpIYyDrSCBT8IWCMzCfQy4GmWIN1E2CDwWmNEJaBIMlgg8LuG1BcYXSF1ClijTgQKCMQ8oJpL4IOggxBBkEGiagma" +
  b"DMwzkWIeUKGDUQTqNcM6G/FmH7GSOUOBCoRJhUwsITSG5GKNUOWFNOYU0LKdxIhpxIgiEKKOiHHHRHWE/L6kEVEWEJN7cEQR1I6I" +
  b"6w90EiR3nyEfFCJELtC3i5DolUMGcQiYIWi4lcnjfGGGtBWp9CYhHQn5HDPjNHyVSiVTiJs5grca5wnFWEarFcQ5VCxlWoEmOUOF" +
  b"aTqHNLpQhtWoR87hZzaGhI4kUIfojgDB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8L" +
  b"B8LB8LB8LB8LB8LB8LB8LB8LGAbB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB" +
  b"8LB8LB8LB8LB8LB8LB8LGAbB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8" +
  b"LB8LB8LB8LB8LB4LGEbB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8L" +
  b"B8LB8LB4LB8LGEbB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB" +
  b"4LB8LB8LGEbB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB4LB8LB8" +
  b"LB8LGEbB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8L" +
  b"GEbB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8LB8LB8LB8HGEfB" +
  b"8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB4LB8LB8LB8LB8LB8LB8LGEbB8LB8" +
  b"LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB8LB8LB8LB4LB8LB8LB8LB8LB8LB8LB8LGEbB8LB8LB8L" +
  b"B8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8HB8LB4LB8LB8LB8LB8LB8LB8LB8LB8LGEbB8LB8LB8LB8LB" +
  b"8LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LD8TB8LB8LB8LB8LB8LB8" +
  b"LB8HB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LD8TB8LB8LB8LB8LB8LB8LB8H" +
  b"B8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LD8TB8LB8LB8LB8LB8LB8LB8HB8LB" +
  b"8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8LD8TB8LB8LB8LB8LB8LB8LB8HB8LB8LB8" +
  b"LB8LB8LB8LB8LB8LB8LB8LB8LB8LB8LB4LB8LB8HB8LB8LB8LB8LB8LB8LB8LB8KQAAADAwAATAMAkABAcYCrwMFAoHAKiABMQAE" +
  b"IcB/8ChwBkAA4eACfWAT+wEBYBZpAJ/YDUkBVCAgLAwOBgcDA4AgrQMDgQZAvKBgYgCTlAVhgPXCAneApkgGDMBTKBO8ERgiMOWE" +
  b"bBEYC80BHqHKIBclBPIC5AwfNAXlA0AYCWiBVYSAwF20CGRiRXivFeDvxXjfIIriAlxCYjQMLtBdQuxgZwgdeBCYyxArMtGDBoFM" +
  b"hsjAwdAYPAwZFWKtiBEMVYXUFAsCDOQFCYZwwMsQKpAy0YOkgEqoeYjO2jfbmdu3EOGJbl0c4hiBjkC84MeN1DFA50YLSnoLSNxA" +
  b"Q7BpxgZKgbuBkowzkCeQR0YGIoGOg64wXZAZxBdxgtCAmmG6MBQdAg8EGGBryDOgtC/fvwJZvwZCCF3xAb8hIwVUYUiBpYJeMFUQ" +
  b"SEFUGEGgWmCZDDGXQMEYJ6hyg1rs5wAsjsB1lHRABTqFNFgYJKhQgkowskCsT0YIOgQaCDDFlCZDOGJiBqYmDDTQY8cxhPoJGE8M" +
  b"NhFUMIZqh0mgz1BlR8GOiBEY6DCOQe0+GEGl4fhioiSEQMPZDBD2GkgXMNgY/If4/DFlGMRhiohiiQMJ1BiQnBhPoImLQBIAC8cA" +
  b"zHEgCRwBJHAFUcB8iADSmBH8BJaAzTALsoDNMCu4AgNQIFgncFggJKx6gJKzSPUDlYCVUBatCkQF4oCQECo9QAYIwPtgfhA+2AVl" +
  b"QCDKFpAiiD5QWuA/jBa4C4UJCBr0BGaOaA0mgdNBPYGEwP2gKwIOShdQFb4O/BVISCCqEFVgUtB1oJWjGibBj45Q/a8PsJmEDPIT" +
  b"MFFhZws0LNBFI0QJxg3UG6QbtBB4XcCMoMdBU0EMQeuMUEyhUwxkmQUyCsQRWEzHNB8kGKgu0CB4GDQQZAwdAQGgYPBGIFAQbuSR" +
  b"ykkNyBHMCloGvQF70BQhB/YChMHfgqkJFBVECo4KpAgmBU0CpkCpkDlYecEbgr0b4mwaSJsplEco8Q6ozwRCM8JOCHQWiDrQQxAr" +
  b"1A6eBeUF4ghkC8kGPQLdg60OyEHHFfQa69C7jTBaEC50GegQDBB4XUBCVC7QJxg3ULuHlB80DIUCRYGZQiIxQMCQdZBaYIZCCiTB" +
  b"11JAo0DOYiymCmIG1IXUCcUEHggyCDIEDwQdBaYZ6JqBS8Ezhix9gi8rgwkrixBhIZUJCCqoSBCRhtR5h+NICygziCqwkUFVQd+E" +
  b"igmcFoQzkO2JkM+OctQIpQ3vwERhjQVhLUjhUwkYU0k/B7/A6IQMLqHlYRNQTCIsEGhdSVC7RxijC6jTClU0CCQWtBB4IOggxBBk" +
  b"M+JqCZoUEFohQxZh5INQgkUGph2wqIfqOSGfLIWMOSFShNIX0JCEBCmhTIUyRQwoUUdIIgjohxx0jNO4T6og3IWqOsEQR1QooIgn" +
  b"8PdBIkboU0SZXFBC7QtK0PsXIYKESh7wno3wjpOjCivGCJUXoT6Gej/GmJk4nCcoWMfpFVkUihSiNJbWkDUi3ESXzqHMlCN8MW1I" +
  b"IWaGgiPChA8cAtgAXfAJsACC8DYAF3wJfgGihqQMCgKZQFsYBKHArqA19BsYBS5CFgtcBESAzfBTYBd9AwmAWewL2gMaQWhAr+AU" +
  b"SwCsuDgwHooC2EJCAtXAI84LlAvWBv8BeuApJAIioEEwFIYGKwOngIzwFyYHmQCuhATDgKTwFwoNNAY1hTRZQFloooDR8JGCqwkC" +
  b"AqBCxgIzQR2Dr2kPeArbqAMZiTDLjpCzgk0H1qQNFCYlEWUPuBSkEGg3ULuDdxQQXCCDwzoVMGOgx8D90EigTxBTYVEshvS1BsUR" +
  b"Ihw5YOFYQfqDywEBoGDwMHgYNBB0BAaAgPAv+GnF+TQMAmUGNg38H9ga9DOgSHAsQg/kCo4KrAyyCqwkUDuYFRQKVgjkBKqB+8Gn" +
  b"QO/gv0ogn1yDuwVWNsKmCCRAgvEFjg5M+hJ6gGYgdNB14MdAQDgx6D+IJlHOCGQQ2Azmg11aBrIQcFpgTxAxMg18FFl8WYFbRoQV" +
  b"WYQJwhdQMlhdwu0DcIE4wIJgSDBp4E+w80JCE/A1+HJAQDjHAzlATDgTfBTYkQXaBKUDQ0LaDpQI6ixBwoKxPE2g3UCB4Cg0EHgg" +
  b"8EHIDA8EWga/E2C0wP4IFLRIg7MEngu0LGcwW2CIoFdwVSEjBVSBGFCBGIS8CHINOhUQbqDvQVWCqQVWEiQd6BGcIKGdBM4EMEOy" +
  b"G/HKGNBgoY6CRImwdaGNDHg5aNUCQ4dUDTJBCFgiVOBFYHKQn4Egz2PsPNCQgQTHCF1BJYXcLtCdjjMJfBHIW0aEFVgoqCDQQeCD" +
  b"wQYQLxFiCZwz5oQoYJFFmJleDXIJHFiJMGDhUwT1H2CEQv4csJ/sAZhD2ghcO6JEqjhMkOmnBvx1msdYIggn0OKFjbjvHmDIIXFy" +
  b"FHHWOkdYIgQo5jCPgkU/m5G+FrKoQcJOP6MsPyNErhZRdjqhJ6gT4R0PaGlBRiK0XZVHKGpDAQhJxCwnEfpzBKEPeFjBAJVMYpww" +
  b"FuGRDRnVy3XQJBCXjdO4TsKSE4n6IMR4csZIwKsmgiFg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjANg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjANg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Dg+Fg+Fg+Fg+Fg+Fg8Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"+Fg+Dg+Fg+Fg8Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg8Fg+Dg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+F" +
  b"g+Fg+Fg+Dg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+FjCNg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+FjCNg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+F" +
  b"jCNg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjCNg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+FAAAaJWljcGYAlAABYXBsMAAg" +
  b"ABjEAAICAgIAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYHBAQEBAUGBwcE" +
  b"BAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQEBAQFBgcHQAAADLsAATAMsUAB" +
  b"AlsClQM5BDgAiIAF/8BogAX/wCYcBgAAqHgAn1gObwBKAgnsAyGgCA1AQFgICwMDjnAgyOcCDIF5QMDgYGgcrASAgcpASBgXsICo" +
  b"4BNRMoBgzAeigTvAneCIwVSCKQYCHRASLhyw5UDXoJ7A16CewFyRAYTAVvgYRAVugMaiB34KrB3oKpCREBS0GPgUtBj4I6RXhORv" +
  b"hORvkEV4roKLGiCiRphMCAnGF3AnCF1C7EBGUYoEZRigxwgTKCsQTKCsSwQIrBdoIpBd4cYgIHgYPAgaBg0DByKsFIgSLBrIFT1p" +
  b"SwgUtAUJgUtAUJhnCB34KpB3oKrAywQEEw84EEQ8oCVQgRuIUO6N9yZzO3H6CZRWgrUFJiHENBaIF5QWiBeUGOEC8QdaC8QdaCGC" +
  b"DsvQ7L0FpEF3AgGF1AgCLIgQeDdQQaDdwMlEF3AzKF1AzODTiCIghkIiCGQEAxBBQM5hBQM5guwhFgTjESBOEHCGCDoEGgg4wTNA" +
  b"mcTS/C5gyELmDIQQu/fQyoSMMuEhBVBBtQZyG3BnYS4wkUEhBVBiYhMhnCDP/AyfwMAQIvCpgi8KmGMdgELH+EfH+UdmgFhEWF3E" +
  b"SeiBBoowQeKEElEF1Ba4XcFqgjgwQZAg8EHGC0IFogmYgoYNTChg1MTBB2yyHbLIMGILGEhCxhIQnxBAQwoQMMOVCCijpCjjrNRD" +
  b"NC1jPC0juMEQQIjHQYUyCmgkQhJrQi1ofxBAwnoQMJ6FkIb4wRvjBD2EJUaYlxojkITI/RNj/H4RFEaRxHmIiWIkliJcEXwxZfDF" +
  b"hOiahQ24UEOUCIAxwUgARRwBRHAsgBscAzHgDxIDNMAv4gM0wY+Ab3QDpWBH8JiAkrNICSseoDA0DMYJ3AUNQkEBjSDpwfOAlVAM" +
  b"pYH2wKigfbALVIDt0FV1AGmQWuARdwWuAr5DGhCwIoIDG6B5kDzYOtARmgIkIMihTQEYYNPA/YYKrAaOgqsFUhfoX6DrwEZ4OtB1" +
  b"oKxCBnkIGEzAQmhcQ/YOWj2lEBPeDTws4EDCBu4N3Bu4N1AhNAhJBj4VEGOgxxDtQ3ob8GOhUwYRBVEHCgS5BaYTJAgdAwaBg8EH" +
  b"gYNAgGSQaCSQkYGkxOgUBAUnQEwkCQ4EhwWiBrwwVWCqQVWCqQLeQJUQP3gvEEdgVNDsibBGomwXeDewkYK9E+M8X4zwV2OMsjwQ" +
  b"KXQEA4CAUMaDrQMYQMZQQ2OUEMghkHTQtkCeIE8QTKEHBBkH7QK29A7Y0wE2xBdwu4XcLqCDoFfoE+wNcjTDygdMgdMjHDljFGIj" +
  b"KgSlAlOFREmMKBKiCsQJNizKSBAyCDwFBoIPBBxgtMDX4LRBaYK/K4sSuDCQEqIVUfRhIwK6hIwkIJoiqgQ5B/YI7HkgVGgqsFVg" +
  b"qsFVGCZwgoJlBMyFCgwUGDghkc4pIpoY8HXhjQxoIr+B0fg9wpIhQpoIMkCPsGDjTDyhtiC7hdwu4XUEHQ5ELaGnDzjSQIGQQeCD" +
  b"QQeCDjDPixDOhnwTpHxXk4MqLMOBDeQqYkQqIVBBQXZQFiHJCzRFRwh3RJhTDHWOkdY6Qj0ERR5jVCFnZDjR1jrHWOoz+EfPp+Tl" +
  b"CThJRclcELQQtF2VRci5DWQxkNKGlPoR0Z0VENSzK4vQVoRzOZzOJcghiKcVpXVg3UOBbndq0RRQpIUtqdSJFVGSE7RnAOACK8As" +
  b"vA68HgAMXwCN8AiwgBNKAWlQJXgM+wWeBSMBBCARGQbGELB+oHvwbGAzdBa4NjCQgLVQuoHKQESYBE3AhyAoZAqKAzpAILoGHwDK" +
  b"WBh8BcqA39AJeYM1AIDouQ7IGBwCBeAlNAY3jnAWcga9BFYGvwFg4IpBkYCsMBuOBhEBQyCiQEy4FvoSKDvIBKHBVUL+CVwLcgUt" +
  b"CJgMbQQ2ETqBBgo8QNQB6UMvUDnCykEFEgg8DC4TEYEG7gTjAnCC4QJwhdQXGBCUFTibAjKC8w7YOtBeYdsMaD+wTKHZBM4IZDtg" +
  b"qkcoXcEUjDHaFPBhYEDwQdAgaBA0CB4GDwIGgs0ENgVZBxoGrx/gkE5gJhQF74NfApaAmHApaBIUBMNCQgVHB3kHfgqiBKkCp4Dp" +
  b"sCCIINDagJVQESYI1iATeFpDshaQ4IKnG2P0OhSgyoMzBHYFLwQyCRwWiBS0FplsCl4GMwLygtEF4gRlChjHAjKFtHGNcOyFvDsg" +
  b"TzC3g/cFpgT9C6g5UUIJnBBkBCSCDQQaBuMEGg3cDcIFfwfKBFcLqBb8G7gbXBB4HTQMCg9UIiBS0FAgx8CloywdeBekIKBGcIOB" +
  b"H0CMoEqQU2BRURIMJCfgZZByoEDQQeBAyBAyCDwIGQz4UKD+oZ8H8iRBJ4JFDTiRAzuC7RIQVRDLQPahIoqw/YELQ24WMCCIcEQo" +
  b"FRwkIZQgkCBaIFLoNcgtEGvhQy2NcM+FBDOgx8KGKcFYgmUEXnsCl45z2HVIJhCVh1QKfhCw6pBZgysLuG/ButQH8kkEHgg8JyCD" +
  b"xQhOw5IUkPeF3EOKMHJgg8CBoIMQIHQQaBA6JsIlBIkTYJHHyHlB/YUMfYUNaHmG9D9kcO2FDGSGNChgoMKmLULGewsIaE8iLCnh" +
  b"mwgYaU5lUe0ERhxwo0KKOiCIwnoS8Z4e0vh/QjoccERgwAgREg94XyK6HvFacxQncSYJfEiPUEughcMGPUIGF9OJLC+hjSeHRG+G" +
  b"PG+GnDHipCejJEuUSOETCXTmJkTYe8TY/w9oIZUjyRwsIlTGGdDg1A4SWFBFGMcKCKMOaHxL4oS6OUUYqwso2W4szaGNI5pnYPhY" +
  b"PhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPBYPhYPhYPhYPhYwjYPhYPhYP" +
  b"hYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPBYPhYPhYPhYPhYPhYwjYPhYPhYPhYPh" +
  b"YPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PBYPhYPhYPhYPhYPhYPhYwjYPhYPhYPhYPhYPhY" +
  b"PhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPBYPhYPhYPg4PhYPhYPhYPhYPhYwjYPhYPhYPhYPhYPhYPhYP" +
  b"hYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPBYPhYPhYPhYPhYPhYPg4PhYPhYPhYwjYPhYPhYPhYPhYPhYPhYPhYPh" +
  b"YPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPBYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYwjYPhYPhYPhYPhYPhYPhYPhYPhYPhY" +
  b"PhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPBYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYwjYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYP" +
  b"hYPhYPhYPhYPhYPhYPhYPg4PBYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYwjYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPh" +
  b"YPhYPhYPhYPhYPhYPBYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYPhYPhYwjYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhY" +
  b"PhYPhYPhYPBYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYPhYPhYwjYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYP" +
  b"hYPBYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYPhYPhYwjYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPBYPh" +
  b"YPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYfiYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPBYPhYPhY" +
  b"PhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYfiYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPBYPhYPhYPhYP" +
  b"hYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYfiYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPBYPhYPhYPhYPhYPh" +
  b"YPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPhYfiYPhYPhYPhYPhYPhYPhYPhYPhYPhYPg4PhYPhYPhYPhYPBYPhYPhYPhYPhYPhYPhY" +
  b"PhYPhYPhYPhYPg4PhYPhYPhYPhYPhUAAAAzOAAEwDMRAAQJmAvQC4gZoAWIAGP8DiABT/AIhwMAAKh4AJ9YGhwDpSBUMA8KgHYkB" +
  b"AWAgLAwOBBkC8oNDAvKDiQMDgYGgNXwF+IPlA12BhAgFy4BNRBKYBL7AKyoE7wJ3giMDaICNEVIEvwZeHLDlQFgo5QdaApfA6UQH" +
  b"zwEgYNNAaugLhiBVYSEFUhIjBjrcHWhFwsSK8b5BDikEZorxXRolEGmlFUQLeDdwbqDdQQcQxwI7gx0YoZwgQ2GPBjod8FNEDsQS" +
  b"OC0eh+IDB4INBBoGDQEByKsF43AbUFpgUvYsIEhQF74LRDPg/ogVSEjBVIGWwKiEHnA/eCOQP3gUoIOGIUZIWUpmcztxCjVQgQ+L" +
  b"kQ4hpZBDYY0DAoHTCB14EsQQyDrQTIQE8xvgmUFog1wgKmh5Q8oecFEEDdQEJIXUCuoE4icjRGiNMCCBAhsDOIxQEH4GviAj+DrQ" +
  b"qIJLBSxApkF2ixB2IEdiBB4INBBoIPAgYQJlBMoLRDOgixfgyEELhbQQuMl++hIwVWEhBVBgRDDhgjkcqIgRsJCCqQkIO+ITYmwT" +
  b"KC0wIzEDHSyCGQ/Ib4gqIKHDGhUxNOwHWURGlEPDs0AqI0RojTCeEKMkhdQVGOIgz4eUPKHnMRAg0EHgg0EGGC0wWmGdEyC8CWg7" +
  b"oZ0TYJEItgnkKiCwRYEGjCojFFSF+IMKOESI4Q7xDpBEI6TSHEIXIgQhIVELAQIhBEY6QRGFEIKeFPPoe0xEPcUYuW4Wogn46Rch" +
  b"uxoEGnJ59D3iuIKiF3KomRcEP05nE4hYiEaKcqinBARCLEu1ESGiIc4c9qFZG4QhQq6EG7EAKABEgBkcARRwBNHAfIANxwDMeAH+" +
  b"IDNMAoggYfAavgGrkAvPgKDx6gJKwWCBM0FghMQTuBmMDQUC9oCVcB66AoZASrg+UAtVgfbAeigU/AeigEXkD8YFPw04LXAUrg88" +
  b"DroHOQeKewPNQFyYOvAXIQEZoOtAYkQGNYWUDQICJMD94NNBVUJGA0fCQQVWCqRiQR2AjNGKF/B1oOtCZhA14BWivAqkP2FxCyQm" +
  b"IH7xog5ULKDTQbpC7g3ULuBA8G7g3UENQY6FTAhOBCcGOgx0N9LIMfLUKmDHQ3UOWExDZgwsJiC0QMGQMHgg8DBkDB4INAw2SSec" +
  b"wroLHB4od0CQ0M6C0QzoCk8DXoLRBVUDLIKrAy1BVYKpAqdASqjxDzgW/AqeCOQXaJtyJFyCZwaWJEOmM8FVidFeEfC4kMBAJBjo" +
  b"Y8GPQdaGNBjkEMjnA52BjEEMghkCeEFpgmUFpg6cIOCZQQ9FmNEGngg8aIeULpAyWF1AyWAm1C7hdQJdQaeHnBHYINDzjRB10BAO" +
  b"HJB14HTRijFAlNBdoVMF3RJhUQMmQcKGfDdjBKIsQQdBB4Cg8EGQQaCDRMRNga9BaEFpgtEGElcEXgedBF4K/H2FVCRQVSBXcFVQ" +
  b"kYSEOlCXgVPBL4JrHiCOQVRBVIKpBVEFUgqkM9DOhBwTJBM4JlBg0MaCGwx0c4IZLEMaDrQa2KUMaGNCB/HoK9JIIrCmiFCCT2Hn" +
  b"FiCDw840QukElhdQSWG1C7hdQdJBHI0T2CDRoh5QQdBB4IPBBkEGgg0EyQTOLMM5DPhnV0JEM6JkE6izDOjmgwcSY5w4IVEKjiAS" +
  b"sY4TyHJGKFOlUghhQsoU8SI6prHWaI6x0h5o7zqPkI6dQhI6I6R0jojpHSCRoJFCOnyfz6EkhBxdhBJXFyEQhZSuERBC4uRchpIe" +
  b"0+h7Q1oR0+to5VINSM0X5VOEfpxH6CtzmcVEWxfiNL6kTRzXJ1EiHDatQpUJ23CcTq1C6Q5ZDFqRyGgAFIAIrwCC8FgATfAdfB3w" +
  b"CbCAPCgOvQFsYBKHB8oCF0CuoCA0GxgtcDwIDN8IWAXeQU2DYwIIgKwXUDXYBhTAr6AvFAcYgM6QMsgLVwCX2OMAjygKSQHTYCd0" +
  b"AiKgQTA72B/cBSGArVAUngnkAo+QFL4CYcBMOB00BJWBecGZQGroORAWXhdIKpBVUJEQWMEMglSEWh7xN1AYcEOhZxJgOHwSbUBk" +
  b"QmYFbJRARIh9QRSCDwu4ESoN0guMEHhnQdeBiKMSCRQetBWYVCHfBroNjBTIKLBT4FTPQJ+D9wYqAgPAwaCDIGDQEB4CA8BAazBN" +
  b"oGATKDpwSWDGwYqD+QFCYEhIZ8DpkH9gVFBVYE0oGWoHcQKjgIsQEq4E+oH7wTKB30DlYLZiDmNsLKDkQqIR83irPoScEtgRJqA9" +
  b"0C84OugYFB/YP5A6eCZRigLsoOsg10C3YNfegTygtEFLQbCIsCHIEOIeccYKpBnoE4wbqDdoFdIG4wJxgYTBPYJ6jTAnGEjAkWBr" +
  b"8GOgYGgIPoCYcFpg6UDOIF4oJLC2hbQUyBCkCaIayDsQ3pvC6gQPBBoIOgg5AgeCLwzoJkhnECl4kQXaIU5gk8BBSC2xIQkISKCq" +
  b"CCMg0kDq0coFvwqYXUHehIwkUJAg78CMoLTE1BaSHa9BsQ/IJHBIob0TY5Q0kKlGqRw6oQsGLpzkDrYIzDqjZCnhTo0wJwhIwTCO" +
  b"MUYoIKihORxhtwVmCsoeccIKpBCEEHggyCDCBeYmQWlEwhQQSODU1kJMOBBIosQx4fiCwI+wz4IXCRg4aKkPaHtC+hfyuMiOET4d" +
  b"EihxR1g1yaIJ/DjlMMuFMhUT6FzDghRwRCCIIIiQophD2hToexG6H5Xl1uMsZYWkaJJDAQ3UJOHvFaMENND3hMorwmIXkNxEyXwh" +
  b"Y/wsY/QXBOEPaFjDwmEekU4z2orQ0YxT5ERBJItoYk7QrJ9P43xdhERoQ4YmVIQwnIfg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Dg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+F" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+" +
  b"Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+DjCPg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+F" +
  b"g8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Dg+Fg" +
  b"+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Dg+" +
  b"Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+D" +
  b"g+Fg+Fg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg" +
  b"+Dg+Fg+Fg+Fg+Fg+Fg+FjCNg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+" +
  b"Fg+Dg+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+D" +
  b"g+Fg+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg" +
  b"+Fg+Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+" +
  b"Fg+Fh+Jg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg8Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Fg+Dg+Fg+Fg+Fg+F"

///|
test "prores il4444 alpha16 12bit" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il4444a16))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].log2_chroma_w, 0)
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "29f51ccc137812c21a286f1071dd96b4", "ffaa9ef520327bf32f0f401220abceac",
  ])
}

///|
let pr_fix_il4444a8 : Bytes = b"AAASUGljcGYAlAABYXBsMAAgABjEAAICAgEAAwQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUF" +
  b"BgQEBAQFBQYHBAQEBAUGBwcEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBQQEBAQEBAUFBAQEBAQFBQYEBAQEBQUGBwQE" +
  b"BAQFBgcHQAAACKAAATAIlkABAb8CNQMSAw3AKiABMQASHAQQBhwBn/CHgAn1gE/sBAWAwpAJ/YPRAJRICAsDA4GBwMDgG40DA4F5" +
  b"QcSBgYgCz1AeFgLxCAneDAIBL7AIWoE7wRGCIw5YEtwRGAppAaOhyiARnQFLoHSDBpkBDsLoYDR6CQCAIzYIbE1FeK8V4FixXkEZ" +
  b"oriBpkLOCKDBukDdQQcYVKAo+D1jCoQd0FMGIaBN4MUMDB0Bg8BAZFWKtiHbFWIkFwsCA15DPg/owVVAZZAqMYI4gKmgcqIzgvCF" +
  b"lFWZ27cQ4ORbhmwr4hiB10DA4HTjHNAaTAt0YQaBaINcMvQLTBnhhdICuoE4jAkFA+UCRRhyIGPgtIxIQJJBShiwgp4XQwFBkCDQ" +
  b"IHGBr6BM4FLr9+/Bv78ELjJfEBXaCqhARzBPIXQwVVBIQd8YQSEyHaMckH7DeGDrIG4kbs5wA0rsHoeHRABG6zBMBhdIFRjiMvQU" +
  b"kEIGCDIEHCCxgtEKAYsoTYJEMSUGNDPGHKhVhfDEhBTSIY6o1hxjbVQGwMdUCIwohhHoKaNwypNQtBlaJYe4wjkHvFcZUg6I/jOE" +
  b"cQsRlSVhSGdIli2M7QVsbxiOhmiOJ8AvHANxwLHDHAPSABFHEeAD/GLkHWgM0wC/iAzTB1oBa9ASVj1NICSsJiAkrNIBdEgNXQFD" +
  b"RAKGQF+UHigGUsD7UD7YBlJAWUg2MDDoCf0FrgEXcFrgJ/S1AWCgiiA1ygikBS9A+aBbwgLfgbWgqgQB/TBjoRKCFoRMBz2EDCZn" +
  b"kIGCsQgZ5A5BGmMIhggbahdQXAQLjBu0Y4LygXYgvMCvEENh2oEwodsO9B2YMIIGFgkSBg0CBxAQNAweELB5ocskg0EkhywKvQJC" +
  b"gJhoCkyAmHDPQVUIBlmHlARIEAiTByEJqHZE1E2HXD5k9WCtjPF+M8LG4lkCl0CzUCl4GBIOvAjJARfQIyiEgTzC3QdJC3gtCBU8" +
  b"EHECDS5Bu4G4iA3CBXa7BBhAg8CQEENgUsgKTIFLQLLQI/gRkh/oEZQSVBTYOWIHKgmaCDQIHEBA0EGQTKD+CB/IZ0rgwkWJXBX5" +
  b"XFiBv6EgEARlwIgiGIQoOQhIBAkcTYNeIGvgtKDHQoUGYQoYfiFRPUck9gRR+D3Du/AQ/8Dog+KFnBBxAg0CQEUITggnYKghnQQY" +
  b"QIPLkEHgQMICB4IOgtMEjECRxMVoeUE7R9ialsKFBO0KGMyGjPEFaTyKiGHHoQ9w90dQhri7CPEEdEFBEQgIhhTxWEK0PZHuCXIR" +
  b"SCXW0J+F8guyF9FdDThjoa6GPD3QqYSwgl8IHmHuIPacojwzxBnYQfwoEE9QoLKOcUUVkUYViIciERwqgA9cAtgAbfAIsACi8Crw" +
  b"LgAJX4AouBSMBJSAVBQEg4D78JqGpCFgM3QWuCmwfqAoXAs+AUuQFq4BE3CkgKGQZCD5QLfgFnsAwZgYfA/CA39AdqgIuwDKWDgw" +
  b"TSBgcAixgX5AIRIbsMmBv8c4GvwGk0Agsg60H9gIzwFYIKJByYCJMDVYNNAUMg00JCAShwVRAqOCqIDR8ErgMbRjhfoOsgIzRJge" +
  b"1DLgk0FHhDQfeBkMLOBhcLODlQ1INNBBoNNBuoE4QbuBA8DcYN0g3UFTh2wQyBCaDHIVMMaCZyZPIMdC2hURzjtB8oMLAlSC0Qcu" +
  b"IcEGgQPAwcgg0BAaBg8Hzj/OoKrBnIfkBHOGnAXvgUtAUIgKTwSKC0QOnga9CRg78FUQKjgqiCqwKmhtQKmgW/AaXgjkEHgjkb4W" +
  b"kGkgqcDF5VDsgn0NyGdBAoXMJeJcdoLxBDILTAr1AjOGNATCg68C8oUMGPgYwghiOccYdl+DpwfyCZQUyEHBaIoQLngg8DGIeUYJ" +
  b"fAQlgg0LuAm1BcYXSF1B84N3AyGCDQNpjRARJgSDAwKCgQdaB0yMSHJB14QdJAQVCog18SIKZCfgbVGCC9RYgwkWIIMggxBBkBQa" +
  b"GeiagWbBaEDX4JPAzuC7QW2CRQnIVkHZgqsD2oSCCNwkECu4fkCCNQCWwKQgjkLGCOQkUFVIKogqsFoQzkCYYJkhBS2GdAilBFoI" +
  b"ZH2OUFYgUvLYpIYyDrSCBT8IWCMzCfQy4GmWIN1E2CDwWmNEJaBIMlgg8LuG1BcYXSF1ClijTgQKCMQ8oJpL4IOggxBBkEGiagma" +
  b"DMwzkWIeUKGDUQTqNcM6G/FmH7GSOUOBCoRJhUwsITSG5GKNUOWFNOYU0LKdxIhpxIgiEKKOiHHHRHWE/L6kEVEWEJN7cEQR1I6I" +
  b"6w90EiR3nyEfFCJELtC3i5DolUMGcQiYIWi4lcnjfGGGtBWp9CYhHQn5HDPjNHyVSiVTiJs5grca5wnFWEarFcQ5VCxlWoEmOUOF" +
  b"aTqHNLpQhtWoR87hZzaGhI4kUIfojgWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXXYxddZdddZdddZdddZdddZdddZdddZdddZjNl111" +
  b"l111l111l111l111l111l111l12MXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYzZdddZdddZdddZdddZdddZdddZdddZddjF11l111" +
  b"l111l111l111l111l111l111mM2XXXWXXXWXXXWXXXWXXXWXXXWXXXWXXYxddZdddZdddZdddZdddZdddZdddZdddZjNl111l111" +
  b"l111l111l111l111l111l12MXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYzZdddZdddZdddZdddZdddZdddZdddZddjF11l111l111" +
  b"l111l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWYhddZdddZdddZdddZdddZdddZdddZdddZiF11l111l111l1" +
  b"11l111l111l111l111mIXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWQQAAACRQAATAJCkABAcYCrwMFAoHAKiABMQAEIcB/8ChwBkAA" +
  b"4eACfWAT+wEBYBZpAJ/YDUkBVCAgLAwOBgcDA4AgrQMDgQZAvKBgYgCTlAVhgPXCAneApkgGDMBTKBO8ERgiMOWEbBEYC80BHqHK" +
  b"IBclBPIC5AwfNAXlA0AYCWiBVYSAwF20CGRiRXivFeDvxXjfIIriAlxCYjQMLtBdQuxgZwgdeBCYyxArMtGDBoFMhsjAwdAYPAwZ" +
  b"FWKtiBEMVYXUFAsCDOQFCYZwwMsQKpAy0YOkgEqoeYjO2jfbmdu3EOGJbl0c4hiBjkC84MeN1DFA50YLSnoLSNxAQ7BpxgZKgbuB" +
  b"kowzkCeQR0YGIoGOg64wXZAZxBdxgtCAmmG6MBQdAg8EGGBryDOgtC/fvwJZvwZCCF3xAb8hIwVUYUiBpYJeMFUQSEFUGEGgWmCZ" +
  b"DDGXQMEYJ6hyg1rs5wAsjsB1lHRABTqFNFgYJKhQgkowskCsT0YIOgQaCDDFlCZDOGJiBqYmDDTQY8cxhPoJGE8MNhFUMIZqh0mg" +
  b"z1BlR8GOiBEY6DCOQe0+GEGl4fhioiSEQMPZDBD2GkgXMNgY/If4/DFlGMRhiohiiQMJ1BiQnBhPoImLQBIAC8cAzHEgCRwBJHAF" +
  b"UcB8iADSmBH8BJaAzTALsoDNMCu4AgNQIFgncFggJKx6gJKzSPUDlYCVUBatCkQF4oCQECo9QAYIwPtgfhA+2AVlQCDKFpAiiD5Q" +
  b"WuA/jBa4C4UJCBr0BGaOaA0mgdNBPYGEwP2gKwIOShdQFb4O/BVISCCqEFVgUtB1oJWjGibBj45Q/a8PsJmEDPITMFFhZws0LNBF" +
  b"I0QJxg3UG6QbtBB4XcCMoMdBU0EMQeuMUEyhUwxkmQUyCsQRWEzHNB8kGKgu0CB4GDQQZAwdAQGgYPBGIFAQbuSRykkNyBHMCloG" +
  b"vQF70BQhB/YChMHfgqkJFBVECo4KpAgmBU0CpkCpkDlYecEbgr0b4mwaSJsplEco8Q6ozwRCM8JOCHQWiDrQQxAr1A6eBeUF4ghk" +
  b"C8kGPQLdg60OyEHHFfQa69C7jTBaEC50GegQDBB4XUBCVC7QJxg3ULuHlB80DIUCRYGZQiIxQMCQdZBaYIZCCiTB11JAo0DOYiym" +
  b"CmIG1IXUCcUEHggyCDIEDwQdBaYZ6JqBS8Ezhix9gi8rgwkrixBhIZUJCCqoSBCRhtR5h+NICygziCqwkUFVQd+EigmcFoQzkO2J" +
  b"kM+OctQIpQ3vwERhjQVhLUjhUwkYU0k/B7/A6IQMLqHlYRNQTCIsEGhdSVC7RxijC6jTClU0CCQWtBB4IOggxBBkM+JqCZoUEFoh" +
  b"QxZh5INQgkUGph2wqIfqOSGfLIWMOSFShNIX0JCEBCmhTIUyRQwoUUdIIgjohxx0jNO4T6og3IWqOsEQR1QooIgn8PdBIkboU0SZ" +
  b"XFBC7QtK0PsXIYKESh7wno3wjpOjCivGCJUXoT6Gej/GmJk4nCcoWMfpFVkUihSiNJbWkDUi3ESXzqHMlCN8MW1IIWaGgiPChA8c" +
  b"AtgAXfAJsACC8DYAF3wJfgGihqQMCgKZQFsYBKHArqA19BsYBS5CFgtcBESAzfBTYBd9AwmAWewL2gMaQWhAr+AUSwCsuDgwHooC" +
  b"2EJCAtXAI84LlAvWBv8BeuApJAIioEEwFIYGKwOngIzwFyYHmQCuhATDgKTwFwoNNAY1hTRZQFloooDR8JGCqwkCAqBCxgIzQR2D" +
  b"r2kPeArbqAMZiTDLjpCzgk0H1qQNFCYlEWUPuBSkEGg3ULuDdxQQXCCDwzoVMGOgx8D90EigTxBTYVEshvS1BsURIhw5YOFYQfqD" +
  b"ywEBoGDwMHgYNBB0BAaAgPAv+GnF+TQMAmUGNg38H9ga9DOgSHAsQg/kCo4KrAyyCqwkUDuYFRQKVgjkBKqB+8GnQO/gv0ogn1yD" +
  b"uwVWNsKmCCRAgvEFjg5M+hJ6gGYgdNB14MdAQDgx6D+IJlHOCGQQ2Azmg11aBrIQcFpgTxAxMg18FFl8WYFbRoQVWYQJwhdQMlhd" +
  b"wu0DcIE4wIJgSDBp4E+w80JCE/A1+HJAQDjHAzlATDgTfBTYkQXaBKUDQ0LaDpQI6ixBwoKxPE2g3UCB4Cg0EHgg8EHIDA8EWga/" +
  b"E2C0wP4IFLRIg7MEngu0LGcwW2CIoFdwVSEjBVSBGFCBGIS8CHINOhUQbqDvQVWCqQVWEiQd6BGcIKGdBM4EMEOyG/HKGNBgoY6C" +
  b"RImwdaGNDHg5aNUCQ4dUDTJBCFgiVOBFYHKQn4Egz2PsPNCQgQTHCF1BJYXcLtCdjjMJfBHIW0aEFVgoqCDQQeCDwQYQLxFiCZwz" +
  b"5oQoYJFFmJleDXIJHFiJMGDhUwT1H2CEQv4csJ/sAZhD2ghcO6JEqjhMkOmnBvx1msdYIggn0OKFjbjvHmDIIXFyFHHWOkdYIgQo" +
  b"5jCPgkU/m5G+FrKoQcJOP6MsPyNErhZRdjqhJ6gT4R0PaGlBRiK0XZVHKGpDAQhJxCwnEfpzBKEPeFjBAJVMYpwwFuGRDRnVy3XQ" +
  b"JBCXjdO4TsKSE4n6IMR4csZIwKsmRdZdddZdddZdddZdddZdddZdddZdddZdjF111l111l111l111l111l111l111l112MXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXWXYxdddZdddZdddZdddZdddZdddZdddZdddjF1l111l111l111l111l111l111l111l2MXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXYxdZdddZdddZdddZdddZdddZdddZdddZdjF111l111l111l111l111l111l111l112MXWXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXYxdddZdddZdddZdddZdddZdddZdddZdddjF1l111l111l111l111l111l111l111l2MXXXWXXXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddh9111l111l111l111l111l111l111l112H3XXWXXXWXXXWXX" +
  b"XWXXXWXXXWXXXWXXXYfdddZdddZdddZdddZdddZdddZdddZdddAAABQ1aWNwZgCUAAFhcGwwACAAGMQAAgICAQADBAQEBAQEBAQE" +
  b"BAQEBAQEBAQEBAQEBAQEBAQEBAQEBAUEBAQEBAQFBQQEBAQEBQUGBAQEBAUFBgcEBAQEBQYHBwQEBAQEBAQEBAQEBAQEBAQEBAQE" +
  b"BAQEBAQEBAQEBAQFBAQEBAQEBQUEBAQEBAUFBgQEBAQFBQYHBAQEBAUGBwdAAAAJwwABMAm5QAECWwKVAzkEOACIgAX/wGiABf/A" +
  b"JhwGAACoeACfWA5vAEoCCewDIaAIDUBAWAgLAwOOcCDI5wIMgXlAwOBgaBysBICBykBIGBewgKjgE1EygGDMB6KBO8Cd4IjBVIIp" +
  b"BgIdEBIuHLDlQNegnsDXoJ7AXJEBhMBW+BhEBW6AxqIHfgqsHegqkJEQFLQY+BS0GPgjpFeE5G+E5G+QRXiugosaIKJGmEwICcYX" +
  b"cCcIXULsQEZRigRlGKDHCBMoKxBMoKxLBAisF2gikF3hxiAgeBg8CBoGDQMHIqwUiBIsGsgVPWlLCBS0BQmBS0BQmGcIHfgqkHeg" +
  b"qsDLBAQTDzgQRDygJVCBG4hQ7o33JnM7cfoJlFaCtQUmIcQ0FogXlBaIF5QY4QLxB1oLxB1oIYIOy9DsvQWkQXcCAYXUCAIsiBB4" +
  b"N1BBoN3AyUQXcDMoXUDM4NOIIiCGQiIIZAQDEEFAzmEFAzmC7CEWBOMRIE4QcIYIOgQaCDjBM0CZxNL8LmDIQuYMhBC799DKhIwy" +
  b"4SEFUEG1BnIbcGdhLjCRQSEFUGJiEyGcIM/8DJ/AwBAi8KmCLwqYYx2AQsf4R8f5R2aAWERYXcRJ6IEGijBB4oQSUQXUFrhdwWqC" +
  b"ODBBkCDwQcYLQgWiCZiChg1MKGDUxMEHbLIdssgwYgsYSELGEhCfEEBDChAww5UIKKOkKOOs1EM0LWM8LSO4wRBAiMdBhTIKaCRC" +
  b"EmtCLWh/EEDCehAwnoWQhvjBG+MEPYQlRpiXGiOQhMj9E2P8fhEURpHEeYiJYiSWIlwRfDFl8MWE6JqFDbhQQ5QIgDHBSABFHAFE" +
  b"cCyAGxwDMeAPEgM0wC/iAzTBj4BvdAOlYEfwmICSs0gJKx6gMDQMxgncBQ1CQQGNIOnB84CVUAylgfbAqKB9sAtUgO3QVXUAaZBa" +
  b"4BF3Ba4CvkMaELAiggMboHmQPNg60BGaAiQgyKFNARhg08D9hgqsBo6CqwVSF+hfoOvARng60HWgrEIGeQgYTMBCaFxD9g5aPaUQ" +
  b"E94NPCzgQMIG7g3cG7g3UCE0CEkGPhUQY6DHEO1DehvwY6FTBhEFUQcKBLkFphMkCB0DBoGDwQeBg0CAZJBoJJCRgaTE6BQEBSdA" +
  b"TCQJDgSHBaIGvDBVYKpBVYKpAt5AlRA/eC8QR2BU0OyJsEaibBd4N7CRgr0T4zxfjPBXY4yyPBApdAQDgIBQxoOtAxhAxlBDY5QQ" +
  b"yCGQdNC2QJ4gTxBMoQcEGQftArb0DtjTATbEF3C7hdwuoIOgV+gT7A1yNMPKB0yB0yMcOWMUYiMqBKUCU4VESYwoEqIKxAk2LMpI" +
  b"EDIIPAUGgg8EHGC0wNfgtEFpgr8rixK4MJASohVR9GEjArqEjCQgmiKqBDkH9gjseSBUaCqwVWCqwVUYJnCCgmUEzIUKDBQYOCGR" +
  b"zikimhjwdeGNDGgiv4HR+D3CkiFCmggyQI+wYONMPKG2ILuF3C7hdQQdDkQtoacPONJAgZBB4INBB4IOMM+LEM6GfBOkfFeTgyos" +
  b"w4EN5CpiRCohUEFBdlAWIckLNEVHCHdEmFMMdY6R1jpCPQRFHmNUIWdkONHWOsdY6jP4R8+n5OUJOElFyVwQtBC0XZVFyLkNZDGQ" +
  b"0oaU+hHRnRUQ1LMri9BWhHM5nM4lyCGIpxWldWDdQ4Fud2rRFFCkhS2p1IkVUZITtGcA4AIrwCy8DrweAAxfAI3wCLCAE0oBaVAl" +
  b"eAz7BZ4FIwEEIBEZBsYQsH6ge/BsYDN0Frg2MJCAtVC6gcpARJgETcCHIChkCooDOkAgugYfAMpYGHwFyoDf0Al5gzUAgOi5DsgY" +
  b"HAIF4CU0BjeOcBZyBr0EVga/AWDgikGRgKwwG44GEQFDIKJATLgW+hIoO8gEocFVQv4JXAtyBS0ImAxtBDYROoEGCjxA1AHpQy9Q" +
  b"OcLKQQUSCDwMLhMRgQbuBOMCcILhAnCF1BcYEJQVOJsCMoLzDtg60F5h2wxoP7BModkEzghkO2CqRyhdwRSMMdoU8GFgQPBB0CBo" +
  b"EDQIHgYPAgaCzQQ2BVkHGgavH+CQTmAmFAXvg18CloCYcCloEhQEw0JCBUcHeQd+CqIEqQKngOmwIIgg0NqAlVARJgjWIBN4WkOy" +
  b"FpDggqcbY/Q6FKDKgzMEdgUvBDIJHBaIFLQWmWwKXgYzAvKC0QXiBGUKGMcCMoW0cY1w7IW8OyBPMLeD9wWmBP0LqDlRQgmcEGQE" +
  b"JIINBBoG4wQaDdwNwgV/B8oEVwuoFvwbuBtcEHgdNAwKD1QiIFLQUCDHwKWjLB14F6QgoEZwg4EfQIygSpBTYFFREgwkJ+BlkHKg" +
  b"QNBB4EDIEDIIPAgZDPhQoP6hnwfyJEEngkUNOJEDO4LtEhBVEMtA9qEiirD9gQtDbhYwIIhwRCgVHCQhlCCQIFogUug1yC0Qa+FD" +
  b"LY1wz4UEM6DHwoYpwViCZQReewKXjnPYdUgmEJWHVAp+ELDqkFmDKwu4b8G61AfySQQeCDwnIIPFCE7DkhSQ94XcQ4owcmCDwIGg" +
  b"gxAgdBBoEDomwiUEiRNgkcfIeUH9hQx9hQ1oeYb0P2Rw7YUMZIY0KGCgwqYtQsZ7CwhoTyIsKeGbCBhpTmVR7QRGHHCjQoo6IIjC" +
  b"ehLxnh7S+H9COhxwRGDACBESD3hfIroe8VpzFCdxJgl8SI9QS6CFwwY9QgYX04ksL6GNJ4dEb4Y8b4acMeKkJ6MkS5RI4RMJdOYm" +
  b"RNh7xNj/D2ghlSPJHCwiVMYZ0ODUDhJYUEUYxwoIow5ofEvihLo5RRirCyjZbizNoY0jmt111l111l111l111l111l111l111l11" +
  b"2MXWXXXWXXXWXXXWXXXWXXXWXXXWXXXWXYxdddZdddZdddZdddZdddZdddZdddZdddjF1l111l111l111l111l111l111l111l2M" +
  b"XXXWXXXWXXXWXXXWXXXWXXXWXXXWXXXYxdZdddZdddZdddZdddZdddZdddZdddZdjF111l111l111l111l111l111l111l112MXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXWXXXWXYxdddZdddZdddZdddZdddZdddZdddZdddjF1l111l111l111l111l111l111l111l2MXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXWXXXYxdZdddZdddZdddZdddZdddZdddZdddZdiF1l111l111l111l111l111l111l111l2IXWXXXW" +
  b"XXXWXXXWXXXWXXXWXXXWXXXWXYhdZdddZdddZdddZdddZdddZdddZdddZdiF1l111l111l111l111l111l111l111l1AAAAJ1gAB" +
  b"MAnMQAECZgL0AuIGaAFiABj/A4gAU/wCIcDAACoeACfWBocA6UgVDAPCoB2JAQFgICwMDgQZAvKDQwLyg4kDA4GBoDV8BfiD5QNd" +
  b"gYQIBcuATUQSmAS+wCsqBO8Cd4IjA2iAjRFSBL8GXhyw5UBYKOUHWgKXwOlEB88BIGDTQGroC4YgVWEhBVISIwY63B1oRcLEivG+" +
  b"QQ4pBGaK8V0aJRBppRVEC3g3cG6g3UEHEMcCO4MdGKGcIENhjwY6HfBTRA7EEjgtHofiAweCDQQaBg0BAcirBeNwG1BaYFL2LCBI" +
  b"UBe+C0Qz4P6IFUhIwVSBlsCohB5wP3gjkD94FKCDhiFGSFlKZnM7cQo1UIEPi5EOIaWQQ2GNAwKB0wgdeBLEEMg60EyEBPMb4JlB" +
  b"aINcICpoeUPKHnBRBA3UBCSF1ArqBOInI0RojTAggQIbAziMUBB+Br4gI/g60KiCSwUsQKZBdosQdiBHYgQeCDQQaCDwIGECZQTK" +
  b"C0QzoIsX4MhBC4W0ELjJfvoSMFVhIQVQYEQw4YI5HKiIEbCQgqkJCDviE2JsEygtMCMxAx0sghkPyG+IKiChwxoVMTTsB1lERpRD" +
  b"w7NAKiNEaI0wnhCjJIXUFRjiIM+HlDyh5zEQINBB4INBBhgtMFphnRMgvAloO6GdE2CRCLYJ5CogsEWBBowqIxRUhfiDCjhEiOEO" +
  b"8Q6QRCOk0hxCFyIEISFRCwECIQRGOkERhRCCnhTz6HtMRD3FGLluFqIJ+OkXIbsaBBpyefQ94riCohdyqJkXBD9OZxOIWIhGinKo" +
  b"pwQEQixLtREhoiHOHPahWRuEIUKuhBuxACgARIAZHAEUcATRwHyADccAzHgB/iAzTAKIIGHwGr4Bq5ALz4Cg8eoCSsFggTNBYITE" +
  b"E7gZjA0FAvaAlXAeugKGQEq4PlALVYH2wHooFPwHooBF5A/GBT8NOC1wFK4PPA66BzkHinsDzUBcmDrwFyEBGaDrQGJEBjWFlA0C" +
  b"AiTA/eDTQVVCRgNHwkEFVgqkYkEdgIzRihfwdaDrQmYQNeAVorwKpD9hcQskJiB+8aIOVCyg00G6Qu4N1C7gQPBu4N1BDUGOhUwI" +
  b"TgQnBjoMdDfSyDHy1Cpgx0N1DlhMQ2YMLCYgtEDBkDB4IPAwZAweCDQMNkknnMK6CxweKHdAkNDOgtEM6ApPA16C0QVVAyyCqwMt" +
  b"QVWCqQKnQEqo8Q84FvwKngjkF2ibciRcgmcGliRDpjPBVYnRXhHwuJDAQCQY6GPBj0HWhjQY5BDI5wOdgYxBDIIZAnhBaYJlBaYO" +
  b"nCDgmUEPRZjRBp4IPGiHlC6QMlhdQMlgJtQu4XUCXUGnh5wR2CDQ840QddAQDhyQdeB00YoxQJTQXaFTBd0SYVEDJkHChnw3YwSi" +
  b"LEEHQQeAoPBBkEGgg0TETYGvQWhBaYLRBhJXBF4HnQReCvx9hVQkUFUgV3BVUJGEhDpQl4FTwS+Cax4gjkFUQVSCqQVRBVIKpDPQ" +
  b"zoQcEyQTOCZQYNDGghsMdHOCGSxDGg60GtilDGhjQgfx6CvSSCKwpohQgk9h5xYgg8PONELpBJYXUElhtQu4XUHSQRyNE9gg0aIe" +
  b"UEHQQeCDwQZBBoINBMkEzizDOQz4Z1dCRDOiZBOoswzo5oMHEmOcOCFRCo4gErGOE8hyRihTpVIIYULKFPEiOqax1miOsdIeaO86" +
  b"j5COnUISOiOkdI6I6R0gkaCRQjp8n8+hJIQcXYQSVxchEIWUrhEQQuLkXIaSHtPoe0NaEdPraOVSDUjNF+VThH6cR+grc5nFRFsX" +
  b"4jS+pE0c1ydRIhw2rUKVCdtwnE6tQukOWQxakchoABSACK8AgvBYAE3wHXwd8AmwgDwoDr0BbGAShwfKAhdArqAgNBsYLXA8CAzf" +
  b"CFgF3kFNg2MCCICsF1A12AYUwK+gLxQHGIDOkDLIC1cAl9jjAI8oCkkB02AndAIioEEwO9gf3AUhgK1QFJ4J5AKPkBS+AmHATDgd" +
  b"NASVgXnBmUBq6DkQFl4XSCqQVVCREFjBDIJUhFoe8TdQGHBDoWcSYDh8Em1AZEJmBWyUQESIfUEUgg8LuBEqDdILjBB4Z0HXgYij" +
  b"EgkUHrQVmFQh3wa6DYwUyCiwU+BUz0Cfg/cGKgIDwMGggyBg0BAeAgPAQGswTaBgEyg6cElgxsGKg/kBQmBISGfA6ZB/YFRQVWBN" +
  b"KBlqB3ECo4CLEBKuBPqB+8Eygd9A5WC2Yg5jbCyg5EKiEfN4qz6EnBLYESagPdAvODroGBQf2D+QOngmUYoC7KDrINdAt2DX3oE8" +
  b"oLRBS0GwiLAhyBDiHnHGCqQZ6BOMG6g3aBXSBuMCcYGEwT2Ceo0wJxhIwJFga/BjoGBoCD6AmHBaYOlAziBeKCSwtoW0FMgQpAmi" +
  b"Gsg7EN6bwuoEDwQaCDoIOQIHgi8M6CZIZxApeJEF2iFOYJPAQUgtsSEJCEigqggjINJA6tHKBb8KmF1B3oSMJFCQIO/AjKC0xNQW" +
  b"kh2vQbEPyCRwSKG9E2OUNJCpRqkcOqELBi6c5A62CMw6o2Qp4U6NMCcISMEwjjFGKCCooTkcYbcFZgrKHnHCCqQQhBB4IMggwgXm" +
  b"JkFpRMIUEEjg1NZCTDgQSKLEMeH4gsCPsM+CFwkYOGipD2h7QvoX8rjIjhE+HRIocUdYNcmiCfw45TDLhTIVE+hcw4IUcEQgiCCI" +
  b"kKKYQ9oU6HsRuh+V5dbjLGWFpGiSQwEN1CTh7xWjBDTQ94TKK8JiF5DcRMl8IWP8LGP0FwThD2hYw8JhHpFOM9qK0NGMU+REQSSL" +
  b"aGJO0KyfT+N8XYREaEOGJlSEMJ1ZdddZdddZdddZdddZdddZdddZdddZddjF11l111l111l111l111l111l111l111mM2XXXWXXX" +
  b"WXXXWXXXWXXXWXXXWXXXWXXYxddZdddZdddZdddZdddZdddZdddZdddZjNl111l111l111l111l111l111l111l12MXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWXXXWYzZdddZdddZdddZdddZdddZdddZdddZddjF11l111l111l111l111l111l111l111mM2XXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWXXYxddZdddZdddZdddZdddZdddZdddZdddZjNl111l111l111l111l111l111l111l12MXXWXXXWXXXWXXX" +
  b"WXXXWXXXWXXXWXXXWYhddZdddZdddZdddZdddZdddZdddZdddZiF11l111l111l111l111l111l111l111mIXXWXXXWXXXWXXXWX" +
  b"XXWXXXWXXXWXXXWYhddZdddZdddZdddZdddZdddZdddZdddZ"

///|
test "prores il4444 alpha8 12bit" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il4444a8))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=12)
  let hashes : Array[String] = []
  for pkt in packets {
    let r = dec.decode(pkt)
    assert_true(r is Ok(_))
    let frames = match r {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p12le")
    assert_eq(frames[0].log2_chroma_w, 0)
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "f32029bba6221ed5e80274acacba00a1", "320146a8a7cecec3afc3acecdf5a186d",
  ])
}

///|
test "prores il4444 alpha16 10bit" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il4444a16))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let frames = match dec.decode(pkt) {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "6cc9eeccac1e17ca371a408bddd4ad18", "6205cbcebc57e2a48ecd2f94f21521ec",
  ])
}

///|
test "prores il4444 alpha8 10bit" {
  let packets = pr_test_packets(pr_test_b64(pr_fix_il4444a8))
  assert_eq(packets.length(), 2)
  let dec = ProresDecoder::new(bit_depth=10)
  let hashes : Array[String] = []
  for pkt in packets {
    let frames = match dec.decode(pkt) {
      Ok(v) => v
      Err(_) => []
    }
    assert_eq(frames.length(), 1)
    assert_eq(frames[0].pix_fmt, "yuva444p10le")
    assert_eq(frames[0].width, 32)
    assert_eq(frames[0].height, 24)
    hashes.push(pr_test_md5(frames[0].data))
  }
  assert_eq(hashes, [
    "46f6b086554d8464e8750cba21e8c635", "86cc2c1b9f5b5294acba1dbb20f8818e",
  ])
}

///|
fn pr_test_md5(data : Bytes) -> String {
  let ctx = @shared.av_md5_alloc()
  @shared.av_md5_init(ctx)
  @shared.av_md5_update(ctx, data, data.length())
  let digest = FixedArray::make(16, b'\x00')
  @shared.av_md5_final(ctx, digest)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i in 0..<16 {
    let b = digest[i].to_int() & 0xFF
    match hex.get_char((b >> 4) & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
    match hex.get_char(b & 15) {
      Some(ch) => sb.write_char(ch)
      None => ()
    }
  }
  sb.to_string()
}
