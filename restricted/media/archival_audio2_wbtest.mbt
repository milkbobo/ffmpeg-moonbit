///|
/// Tests for the archival/speech decoders wired from restricted/media/archival_audio2.mbt.

///|
fn aenc_dsf(channels : Int32, dsd : Bytes) -> Bytes {
  let stride = 4
  let bytes = dsd.length() / channels
  let blocks = (bytes + stride - 1) / stride
  let data_size = blocks * stride * channels
  let file_size = 28 + 52 + 12 + data_size
  let out : Array[Byte] = []
  fn le32(v : Int32) -> Unit {
    out.push((v & 0xff).to_byte())
    out.push(((v >> 8) & 0xff).to_byte())
    out.push(((v >> 16) & 0xff).to_byte())
    out.push(((v >> 24) & 0xff).to_byte())
  }
  fn le64(v : Int64) -> Unit {
    for i in 0..<8 {
      out.push(((v >> (8 * i)).to_int() & 0xff).to_byte())
    }
  }
  fn tag(s : String) -> Unit {
    for c in s {
      out.push(c.to_int().to_byte())
    }
  }
  tag("DSD ")
  le64(28L)
  le64(file_size.to_int64())
  for i in 0..<8 {
    out.push(b'\x00')
  }
  tag("fmt ")
  le64(52L)
  le32(1)
  le32(0)
  le32(channels)
  le32(channels)
  le32(2822400)
  le32(8)
  le64(bytes.to_int64() * 8L)
  le32(stride)
  for i in 0..<4 {
    out.push(b'\x00')
  }
  tag("data")
  le64((12 + data_size).to_int64())
  let per = data_size / channels
  for i in 0..<data_size {
    let ch = i / per
    let off = i % per
    out.push(if off < bytes { dsd[ch * bytes + off] } else { b'\x80' })
  }
  Bytes::from_array(out)
}

///|
fn aenc_wav_data(wav : Bytes) -> (Int32, Int32, Int32, Int32, Bytes) {
  // (channels, rate, bits, float_format, payload)
  let ch = wav[22].to_int() | (wav[23].to_int() << 8)
  let rate = wav[24].to_int() | (wav[25].to_int() << 8) |
    (wav[26].to_int() << 16) | (wav[27].to_int() << 24)
  let bits = wav[34].to_int() | (wav[35].to_int() << 8)
  let fmt = wav[20].to_int() | (wav[21].to_int() << 8)
  let mut pos = 12
  let mut payload = b""
  while pos + 8 <= wav.length() {
    let id = wav[pos:pos + 4]
    let size = wav[pos + 4].to_int() | (wav[pos + 5].to_int() << 8) |
      (wav[pos + 6].to_int() << 16) | (wav[pos + 7].to_int() << 24)
    if id == b"data"[:] {
      payload = wav[pos + 8:pos + 8 + size].to_owned()
    }
    pos += 8 + size + (size & 1)
  }
  (ch, rate, bits, fmt, payload)
}

///|
test "archival2: MLP, TrueHD and G.723.1 reject malformed streams" {
  try mlp_to_wav(b"not an mlp access unit stream") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed MLP input to be rejected")
  }
  try truehd_to_wav(b"junk") catch {
    _ => ()
  } noraise {
    _ => fail("expected malformed TrueHD input to be rejected")
  }
  try g7231_to_wav(b"") catch {
    _ => ()
  } noraise {
    _ => fail("expected empty G.723.1 input to be rejected")
  }
  try dsf_to_wav(b"DSD ") catch {
    _ => ()
  } noraise {
    _ => fail("expected truncated DSF input to be rejected")
  }
}

///|
test "archival2: G.723.1 SID frames decode to 240-sample blocks" {
  // Two 4-byte type-2 (SID) frames: first byte low bits select the mode.
  let raw = Bytes::from_array([
    b'\x02', b'\x00', b'\x00', b'\x00',
    b'\x02', b'\x00', b'\x00', b'\x00',
  ])
  let wav = g7231_to_wav(raw)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 8000)
  assert_eq(bits, 16)
  assert_eq(fmt, 1)
  // SID comfort noise fills 240 samples per frame.
  assert_eq(payload.length(), 2 * 240 * 2)
}

///|
test "archival2: DSF decodes to float WAV at sample_rate" {
  let dsd = Bytes::from_array([
    b'\x01', b'\x03', b'\x80', b'\xff',
    b'\x7f', b'\x55', b'\xaa', b'\x2a',
  ])
  let mono = aenc_dsf(1, dsd)
  let wav = dsf_to_wav(mono)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 1)
  assert_eq(rate, 352800)
  assert_eq(bits, 32)
  assert_eq(fmt, 3)
  assert_eq(payload.length(), 8 * 4)
  // DSD 0x80 sits at the midpoint of the float range.
  let mid = payload[8].to_int() | (payload[9].to_int() << 8) |
    (payload[10].to_int() << 16) | (payload[11].to_int() << 24)
  let v = Float::reinterpret_from_int(mid)
  assert_true(v > -0.6 && v < 0.6)
  // Stereo: interleaved float pairs from two channel planes.
  let stereo_dsd = Bytes::from_array([
    b'\x01', b'\x03', b'\x80', b'\xff',
    b'\x7f', b'\x55', b'\xaa', b'\x2a',
    b'\x10', b'\x30', b'\x80', b'\x0f',
    b'\xf7', b'\x5a', b'\xa5', b'\xa2',
  ])
  let stereo = aenc_dsf(2, stereo_dsd)
  let (sch, _, _, sfmt, spayload) = aenc_wav_data(dsf_to_wav(stereo))
  assert_eq(sch, 2)
  assert_eq(sfmt, 3)
  assert_eq(spayload.length(), 8 * 2 * 4)
}


///|
fn bcat(parts : Array[Bytes]) -> Bytes {
  let out : Array[Byte] = []
  for i = 0; i < parts.length(); i = i + 1 {
    for j = 0; j < parts[i].length(); j = j + 1 {
      out.push(parts[i][j])
    }
  }
  Bytes::from_array(out[:])
}

///|
/// First DSTF packet of the FFmpeg FATE dst/dst-64fs44-2ch.dff sample.
/// FORM and DST sizes and the FRTE packet count match the trimmed file.
let dst_fate_frame_b64 : Bytes = bcat([
  b"RlJNOAAAAAAAABLYRFNEIEZWRVIAAAAAAAAABAEEAABQUk9QAAAAAAAAAEpTTkQgRlMgIAAAAAAAAAAEACsRAENITkwAAAAA",
  b"AAAACgACU0xGVFNSR1RDTVBSAAAAAAAAABREU1QgDkRTVCBFbmNvZGVkICAgAERTVCAAAAAAAAASYkZSVEUAAAAAAAAABgAA",
  b"AAEAS0RTVEYAAAAAAAASRPv/QGJReNSKRyiXS6cUCi1Kr2O5XvH5/WcHm975AALCsclEwHJCJJRLJeMxpt10u96vt8v19vh7",
  b"vF2ulutdmsNcqxQpdFHw2mArEcdi4QhQD/r4+bvdbmcbgbfaa7V6nTaXSaPS6LSaPQ6TS6jWa3Y7jc77fcLj8jk87o9ftdzw",
  b"+Tzej0+z3e/4fP6ff8f3/f0Af0BiUXjUikcol0unFAotSq9juV7x+f1nB5ve+QACwrHJRMByQiSUSyXjMabddLver7fL9fb4",
  b"e7xdrpbrXZrDXKsUKXRR8NpgKxHHYuEIUA/6+Pm73W5nG4G32mu1ep02l0mj0ui0mj0Ok0uo1mt2O43O+33C4/I5PO6PX7Xc",
  b"8Pk83o9Ps93v+Hz+n3/H9/39AH7x036tV+rRlQYDRcsSnSxIuQEiwwQKCBgAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
  b"AAAAAP3jpv1ar9WjKgwGi5YlOliRcgJFhggUEDAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAmQkAkAkJmZCZmZ",
  b"kLQkJCZCQkAJCZCQAAACZACQCZAJC8m0gAWAEIWjBYPiGevgI0BxnU7iGRHI1Reyeu4En8AL41oGZaGfkDTez5mwUYwlU2lR",
  b"zSyD8BoBYvzwYqCGAH6yH51uj3N1RxmAmrmr3pl9XYlR778nZ7oOvjnBO/q74Ze2RxZJ6fogzKa7aJDBWX9HdlONrkR3SY0Y",
  b"4uUkFPxQtWKVE+tu9BWKEgrr1Auigm9csUBPpV2BjxKbZX/QepOTvSMkLhVs8oP5/+p7BjClZhLnYmZqJ6Jm/rEqdeHiRjAe",
  b"tOQJjHpCiI8dXXSzw9wfMCgQHZWINrQNKmhWlUBsgLdkRRJmugklsrwg13qsncFG9aW86rqukjdC9TM78lVXlJyS0YKo1dbY",
  b"7l/hzcq2ZybNawigB9nMMl2gOOvRpo1yzxMkcUNsXRsCr11S6ow5Pvm21xueE+o3PIXz4IZ+1ExO8TOnnN8bpmkQtabWh/mF",
  b"YvZGyY7nOCjRT/fslxkcEqYJom4kZJ7tP+G4/yVDGGaR44f0yAJ7N1jJkwyyEA3JDP3TksV1nUP8EWApLEdhP+5pZL/eWn3S",
  b"jZR1R8FFyQZDKMRox0VdbUe9UPFoC9MD6/zhj8y7f0grlR5ygzQVwXpGUXZEswq5mIbOuwGVPZIEvIr9iqmAjHia+fnveQjt",
  b"eY60cslpkjCG17EfRJMLtd97x/DygQu9bk58gNuD6dbSjQM8CuN7HnufQcIfgQYjZjfL4NNmdomKtdHrT8Cx1BqJ+LUtROdq",
  b"PqAtoJjQKJk/OS1FPOjqrE/jMw8Ix3Wk6IbDuWNoblJc3H9U+uXndzi8ck4p4ZiIpz0CKZHzvM/vECceyF/iulH5jTKL8OKT",
  b"2bDd1gAUBF3Ana6EKPjSCinSbV29p7IlibSsAAJMuLwD+ZVD4Z+BasVyaxBDSOJlRpLY+1IV7CQKpYEAsjFh/tEP/o3AI1EW",
  b"ADpikFxFeEoa7rSnWwCXhhUdYbINCxNLDEUgSTUeK69DBWTVS7Sk7JuO+xzBPvnQWs/JaMjdu7jPx3BojwJCFYe8wt342XMA",
  b"d4c9p8Rvm+bEEdewoLPmGSDNfUrbx8sifMoopIG7Dr5CMn+E0VLtX92wysCfI+gimv/J2K0yJYEOUzo9t/A1+YbW1uQXhTyo",
  b"WZ8mi8zEdeBl4oM9oNIWpgG6SWO5RSIqPfZoDdjbzMycO5YJTLbuyw7tGnSiCwQfICNHwxK1XT2n5iEnqgeQYwGeTT6r5wEz",
  b"DsYPYYQcPZxPFWu79Cjp/W85QC/FpAi557QMKK+mAjVO5h4cCBlCeFZcBoZCV/F2t3RdHDUbEJbpku5FiKtFeaysHfsUlVL2",
  b"OU99OAyWiEf4PTYGbo4oZgQmwB8IgOkvxpWjdNH8CWNtD/S3Dfu30cAgY8q8Gn/z+pqMCCGDjTMG3GAam1Z6fcGrk0mnoSjr",
  b"IKadsZtyhoc0aZHc5iYkGFCxxR0hzQI26fNXjKSbOfMBjD7fNG/Kah9BUYVllgPJ/cQh60McIQDLE70a1uN8IwVQ+P8rSZJE",
  b"ruhOxmxPYhW1PWTVGrUuQsjO706MVTHO068cVebNzg4GL32xUuq7PKfVwBoL31zWmtJ+22Ie8Zcz7inpmu7s0x006EG1dQUc",
  b"57WM7wNuhO6wuxLPib8rGI4s9IBQe48lStN1IUXLi/XZi7YqpkijmJ/bqQCq1RGe+ZF+gw2uXPnf3o6ej3CWp0XdXNrXXrIx",
  b"u/LlZmg1o4ipnjPawOw3+YaLH0QtV8nQNIbGct3unkrx0jLGPIArkbgDk4RE3CQQRfPb8Lu298Z6YrQU1FVJVSMvQbnltN/9",
  b"1gXTJvQeZEEOZNuja7VWzMjk1Yzg33UM3k9lSnNM3UNt4mgV6lwVoYhJ8Q+i7pWbBW6KatyFg9fVDS1rRynTDL1MvSodH3JI",
  b"ruI1++wyvQPqrsKJP4qxlstVtaStoz+gVIur2qHa7HBDpVfmLTRZetqx8h/G30pbnUpRVlCKu/CTObwM5qsuC9a2yHKtZMn4",
  b"rVxYwW3/BfV/IktXe38S0Jatd+tvx8mpfWDWLg2t7WPkoFyD1egtfTzBmREPwF4dEz1YAAPmklbQa753buFeZuISoUftltuO",
  b"+2NfuVFU5skiTBZV+/NQkUsyh3Vh2JxXgXIfCxSkOiekaSHcB/MWU9Ch/GyJ4IX+tWak+YARZx01ulrABaPPXhCY5/2RKZqx",
  b"ls1q0l1287/zy4HX3aZb73vXq6PQq1FD4ERn/Yho1prnyeo4cv75hj6Lv8nkwQLDOSAxluMNN87chL35veg3nSVBZILhIwRT",
  b"aEShwLKVNBUK9fJ2vDbrHAb2Y8bx4Cs0mN10Pb7mANMG8rY0pCkhotQenVwhCnXRNj/ELhgf0xELR5LHoxEUFUVYkyNMyOtq",
  b"/nD6dp9SiI+3giVUuWeEV33iCghgeDxeIPjkRwaJXkincNP0UVTrFoaJ7Zyq5Ay0qrLYM2Mq+qoCaWimWHTxfHBK7Jpyzzik",
  b"QH5oguu+9cnvoNEKy3gp33FmQH3morO8RMpi6isIY4EVvTAz6zjvw0nc7BqFco5GLfYmBJ9ftGBz3dsRBkDN70fojEdBH61N",
  b"zDocb0Tx+axuydiwmnqAIWgMgyMVeNm3s8xbAXb8Tlvf9vHpsOiTiJiTfU8La6fLW0/hTto8rVdmRPYrY/e99xt1Cz7aIFTu",
  b"CgfKrE8E2UdZbupPeHCLJKhd2C5cfhtxgPUZngmmh4TWJ67z1OSR6KOQcfNF09W1PC0Z9gbhnMT2T7Lnzw0tBbGCmpNcx9Tp",
  b"WF6sxx+JQMMKRYdGuSUpazz+wvZ6PBc9Lpah2UPU/PtSom9GauGFuHicAGoGx/a086Y/8ASQYBu7MN4SHaXIPkB5jm7nKosA",
  b"yKFxaKtvAJKa5RL43N2/D5eUsq8+yF//C/aj2ra+9hidxOUkRoXAzYZSfzRaSxvzyV/cnpmjcer6B7GEGWhwR4Pg/6mwliWY",
  b"+2Y5IZcSynN1Xzc7FzKgaDQwwSY+G6FzbMETTJ5TONPBX23hLC0ZO5wN1UWNMdyMgoGsHbDF84sFLFK08XebYZONOeo848es",
  b"12aY8VfMOfsit7DOO6XrSsqhi9tcwXAld2GhaVzVAONqVwQfBhVAO3LjFfi7P2mVRgLBzsONTCvuvz6UKPPSgxtCv7vphrse",
  b"HaubiTF6edj3v4Sk5P/oxcXbWff3armVz8dV/8CgvnWFw6Mbt2PlO4pVQN5smLI18DrLaiOhV7P2sbSgnU9q2lSRNV5MiK0S",
  b"uUPOlTu9pRiy/ud22MxfQQ1n10bhkuuMhgaGTpBDKX7xRtDLbZI+Jp6wh3G7Pnyyy4fCJx5NUEvUMFOX2EONKN0FhhqowSBV",
  b"J/DmlzAx5MpEebSFKfxphdYkYpb3U9Y5Yx6S1+9ZAnQv8QWqY3MaF2RldRQTjCL3n+u57eK1/hJrewi0TkYbE+ajFN3HZnFv",
  b"TGo7EYTzvGf2NWOmBOEGezPDIF5tjobFfTCZQqnFSAx1K6Y0VQCtJEIsTGk+VkAwOIr12hyBBymgWvoi20rcA/jDYxyuOZ07",
  b"xKmPnM4hNcEqDdiVv84wtkPauKQF2t/of39gw1hRN+zCnOT2UIn0fMlyna4TpTbSi2v6/6LxuDtLVIHsrsiHxtv4T/IWBzhR",
  b"9UZEbU74aCkJOuQRvqB/NQ6U514WamiyOxym3aawXz9zAFvW1IUPaiwQsQLLRiRYtYKvVbKRTKfPF3tCALosb4/T1f+X6jRa",
  b"Hcy8pLx0jigmoKUMX7+Z1zf5tENBGPZjb27lUKo2sz4bf2ObvayqY5NNvVNZoFDeyQLlHbADbve96KYKzjpslIk6C5i9Gi3W",
  b"nPw5S7lb60M6wTTWxBZvKXUuiJXKngRKf0StpzX1jOG3Kfaur3pPUxtGSqTQby5+j8KG5rArcIHPWGxCXowiDZALWvHSn/wW",
  b"XOnEvkXSl1ZaPOJzbzryaXDBYc+/kWWVXkZ71tUaIDwFNXL0nrOcg5n+LYaxHdZIWI/GPwHNQCOU1oSUEHiXv8kbx+yo4/cQ",
  b"PrZURX/+ghpy1KzHFMW9fB8IRcuwnKlmStlRFUyBTLWoTgWeS6nVtcn3EZMsAF0feaoYMcVXLGVrPkqUCns8NQPvHsxcjXp5",
  b"zAiQfTVeTcH6l0fHd1R323sNnM0hQCd8Qyo8eB7kCdsWD0GFijF1RaBHKv4NqiibaYwqtBR7XmstVhd+QApvJp/d+jVWzjNJ",
  b"6DQUQE4MOHdZyMbCU6fH/wv2HikSS5YOvCM6w9jD0yPMcWBKk+2+ClNS5SeDGTvk1TcwDzx/4NypdmQM+9Lhr3Bubuq5NtIU",
  b"TIHqCG4v/TFIi1rxzZad97vcRxcRoakrxNkWUT+gkkOl89cLlHOjFU75m+dpOF5+aA8xDNo3ibQ3YF77UtH/yQD9m/bg3Q3I",
  b"quHwjAWZW2rWsCiGmYrq8whrn+WlLH1M83d+0Ob0ACcBHysUKkgYh2pz/vqgzaFXafy5FHBS9VDRgv+TYbmDyq8euY2LDL1/",
  b"b+OJ6n2R9vevk1OxH7AA/4WL14cdq+mdZ/AOUb/+aEh/bWxCRWnh+JWV7SipK6BM2K6qjBBO/SCiCXysN7qJuMRvxy++7zF/",
  b"B2u52k4iW3FkSyMGhBC9LZU2+/W3UITaZBQe+8y+wy2zJL6Oww8cxDwkJNFwQ+soyAS+zIZhO+8EK6Oeko4ZeFckBmy8f6ix",
  b"IsQSgMQDNZKQK4QTMvAsju8vee54IgQDJUKyBgAfyw4FDJO1xY2iBRoNK2AJP9DVIpBRGbUvjXuK68B1HrwXcsn/I9BOq+ep",
  b"58FRgXr/mJ9Aenzk3eT/DyP7e5MpbF2myoO5lmflyFyF6Q8gvCgEdOsI+a9zAfAgqxuONNlTOdBtGW+Cmj4x5flQjW21ZUGB",
  b"RYfGPt8tlrwpMNQQ2VnpYne7zgCb/9mAABwJ/SVeRsPRajef9EMwrEEzf2uWB9zsk7bL6uyuCJOMdmgOMRXc9gOZ8kPDOP7W",
  b"kgqbrC//5A9SqnPEijlCbGjn1tG9a3NRQHj4eZR2Nzi9KyLaVdGrnMtIwDKdKXN3ZYxsQp9om4EdS6wqKDv9yF2uajTt75i1",
  b"OTD+KPjo5GMTNakj50PhpnJInhoTftCcN2K60xwdpVdgS5wrCh27hh16zxC39nVqw9A9e9oEu57GUDrSIbByIeeZYETgxGGV",
  b"1i8M+qeEA+q2gim69d2WVSrvJI1A7WRvfK1lQXO5JiuqutJbBvw+1m2hw00f21NfR6J12jdcx6t3KhhgqOd5NDCECaqjbg1s",
  b"8NcdIpIia7nwuAC+ADgNSVU0THLaJQf5ZJQ6r3XmYkz/etdc5m5IFnGvFpj2I0b6XBowYkjhy5Y0m/dGVBfrJycEhkC2VMhi",
  b"zf4Q6e0zAEnXBUU1OdlJMc4dmBrcL4lpDaYxp4Llfba+3uq8VlOuRVSZqOt7KRcgKSl5PPwGJUFN8CskcCn122xEIqbtjZkH",
  b"fR7ivCIFLZdsjjX7uvyH7Bwnn0izKrsDxCZiE7qPVKBcDfAP0zvgs3OUu/qgQYv8xBMs5+3U2F3JUShPHg1USWMUajrq5oJX",
  b"drHiNv09/lk8yADTG9z5hinO8MbD9PDKE6cs1JUhDZK1drPUNGNhLeTWjT0HhW8lzpUWCOspZJICgJaXI5LjZwOfYHVb6aIv",
  b"RkxI0regyJQnxnvQ",
])


///|
test "archival2: DFF DST decodes to FFmpeg float WAV" {
  let b64 = String::from_array(
    dst_fate_frame_b64.to_array().map(b => b.to_char()),
  )
  let file = @base64.decode(b64) catch { _ => fail("invalid base64 fixture") }
  let wav = dff_to_wav(file)
  let (ch, rate, bits, fmt, payload) = aenc_wav_data(wav)
  assert_eq(ch, 2)
  assert_eq(rate, 352800)
  assert_eq(bits, 32)
  assert_eq(fmt, 3)
  assert_eq(payload.length(), 4704 * 2 * 4)
  // Docker FFmpeg 9.0.3: -c:a pcm_f32le -f md5.
  assert_eq(md5_hex(payload), "c8f5f98c983ef30f8b4a8c6f17c3e4b3")
  let bad = file.to_array()
  bad[145] = 2
  try dff_to_wav(Bytes::from_array(bad)) catch {
    _ => ()
  } noraise {
    _ => fail("expected DST frame count mismatch to be rejected")
  }
}
