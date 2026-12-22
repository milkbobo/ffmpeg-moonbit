// Moved to the restricted image_encode package on 2026-12-08.
///|
/// White-box tests for the Vorbis encoder: header round-trip through the
/// bit-exact decoder, an encode -> self-decode round trip with a quality
/// gate, bit-exact parity with FFmpeg's native encoder for the first audio
/// packet, and bisection probes (X1/X3) kept from the bring-up.

///|
test "Vorbis encoder: extradata builds and decoder accepts it" {
  let enc = match vorbis_encoder_new(44100, 2) {
    Ok(e) => e
    Err(e) => fail("encoder construction failed: \{e}")
  }
  let data = match enc.extradata {
    Some(d) => d
    None => fail("no extradata")
  }
  inspect(data[0].to_int(), content="2")
  // xiph lacing: one value per of the first two headers (short headers fit
  // one byte); the setup header spans the remainder.
  inspect(data[1].to_int(), content="30")
  inspect(data[2].to_int(), content="16")
  inspect(data[3].to_int(), content="1") // id magic
  inspect(data[4].to_int(), content="118") // 'v'
  let (h0, _h1, h2) = vorbis_e2e_split_extradata(data)
  match @audio_decode.vorbis_decoder_new(h0, h2) {
    Err(e) => fail("decoder rejected our headers: \{e}")
    Ok(_) => inspect("ok", content="ok")
  }
}

///|
test "Vorbis encoder: encode produces packets and decodes" {
  let enc = match vorbis_encoder_new(44100, 2) {
    Ok(e) => e
    Err(e) => fail("encoder construction failed: \{e}")
  }
  // 9.0.3 semantics: one packet per queued frame, `frame_size` is the MDCT
  // block size.
  let nframes = 34
  let queue : Array[Array[Double]] = []
  for f = 0; f < nframes; f = f + 1 {
    queue.push(vorbis_e2e_tone(enc.frame_size, 2, f * enc.frame_size))
  }
  let packets : Array[Bytes] = []
  for k = 0; k < nframes; k = k + 1 {
    let pkt = match enc.encode(queue, k, 1, false) {
      Ok(p) => p
      Err(e) => fail("encode error at \{k}: \{e}")
    }
    inspect(pkt.length() > 0, content="true")
    packets.push(pkt)
  }
  let tail = match enc.encode(queue, nframes, 0, true) {
    Ok(p) => p
    Err(e) => fail("flush error: \{e}")
  }
  if tail.length() > 0 {
    packets.push(tail)
  }
  let (h0, _h1, h2) = vorbis_e2e_split_extradata(enc.extradata.unwrap())
  let dec = match @audio_decode.vorbis_decoder_new(h0, h2) {
    Err(e) => fail("decoder rejected our headers: \{e}")
    Ok(d) => d
  }
  let chs = match dec.decode_stream(packets) {
    Err(e) => fail("decode error: \{e}")
    Ok(v) => v
  }
  // Round-trip quality gate: after dropping the first (pre-skip) block the
  // decoded stream aligns with the input from sample 0 (verified sample-exact
  // against docker ffmpeg's decode of the same Ogg stream).
  let mut sig = 0.0
  let mut noise = 0.0
  let in_samples = nframes * enc.frame_size
  let cmp = if in_samples < chs[0].length() {
    in_samples
  } else {
    chs[0].length()
  }
  for i = 0; i < cmp; i = i + 1 {
    for c = 0; c < 2; c = c + 1 {
      let o = queue[i / enc.frame_size][i % enc.frame_size * 2 + c] * 32768.0
      let d = chs[c][i] * 32768.0
      sig = sig + o * o
      noise = noise + (o - d) * (o - d)
    }
  }
  let snr = 10.0 * @math.log10(sig / noise)
  if snr <= 20.0 {
    fail("round-trip SNR = \{snr} dB")
  }
  inspect(snr > 20.0, content="true")
}

///|
/// Bit-exact parity with FFmpeg's native vorbis encoder: the first audio
/// packet for the same 1024 input samples and quality (8^2) must be
/// byte-identical (reference packet produced by docker linuxserver/ffmpeg
/// 9.0.2, `ffmpeg -strict -2 -c:a vorbis`, hex-encoded).
test "Vorbis encoder: first packet is byte-identical to FFmpeg's" {
  let ff_pkt0 = hex_bytes(
    "3ed9eb218968d7052d50d2090ea860454cf25c40d175a1b4a494748ca3112a82d1f4a328cba228cba228cba2288f150080d3738c5f00808c042cabaa08000000000058d36c9772b273f971ad1399cd692a9119520010596651291487bab5d1d268da0d8b69352ce6c8cc1f968b59bc557e4d8571bdc6f61ed5fbba3dbd7a8a6b233e7df295934e9f7c79d2c589cbe317272e8f5f9cb81c79b6ec7ce4d9b21f2f7c7ff1c7d3f7e71f4fdf9f7f3c7d7ffe5fbffbbdfa9eabef99bbafb93b9ab8a3893b9ab8a3893b9ab8a3893b9ab897a7772f4fef5e9edebd3cbd7b797af7f2f4eee5e9ddcbd3bb97a7772f4fef5e9ededd39ed6eaadd9deaa653dd74da6ea38b19e32649e99393d22c24a9d1883a53fdd00ffdd00ffdd00ffdd00ffdd00ffdd00ffdd00ffdd08fc78f1f3f7efcf8f1e3c78f1f3f7efcf8f1e3c78f1f3f7efcf8f1e3c78f1f3f7efcf8f1e3c78f1f3f7efcf8f1e3c78f1f3f7efcf8f1e3c78f1f3f06",
  )
  let enc = match vorbis_encoder_new(44100, 2) {
    Ok(e) => e
    Err(e) => fail("encoder construction failed: \{e}")
  }
  let queue : Array[Array[Double]] = []
  queue.push(vorbis_e2e_tone(enc.frame_size, 2, 0))
  let pkt = match enc.encode(queue, 0, 1, false) {
    Ok(p) => p
    Err(e) => fail("encode error: \{e}")
  }
  if pkt.length() != ff_pkt0.length() {
    fail("packet size \{pkt.length()} != FFmpeg's \{ff_pkt0.length()}")
  }
  if pkt != ff_pkt0 {
    let n = pkt.length()
    let mut d = -1
    for i = 0; i < n; i = i + 1 {
      if pkt[i] != ff_pkt0[i] {
        d = i
        break
      }
    }
    fail("first differing byte at \{d}")
  }
  inspect("byte-identical", content="byte-identical")
}

///|
/// Decode a hex string into bytes.
fn hex_bytes(s : String) -> Bytes {
  let digits : Bytes = b"0123456789abcdef"
  let chars = s.to_array()
  let out : Array[Byte] = []
  let mut i = 0
  while i + 1 < chars.length() {
    let mut hi = 0
    let mut lo = 0
    for d = 0; d < 16; d = d + 1 {
      if chars[i] == digits[d].to_char() {
        hi = d
      }
      if chars[i + 1] == digits[d].to_char() {
        lo = d
      }
    }
    out.push((hi * 16 + lo).to_byte())
    i = i + 2
  }
  Bytes::from_array(out[:])
}

///|
test "X1 len2vlc on codebook 0" {
  let lens : Array[Int32] = []
  for i in 0..<16 {
    lens.push(vorbis_enc_codebooks[i])
  }
  let codes : Array[Int64] = Array::make(16, 0L)
  match @shared.vorbis_len2vlc(lens, codes, 16) {
    Err(e) => fail("book0 len2vlc err: \{e}")
    Ok(_) => inspect(codes[1], content="2")
  }
}

///|
test "X3 full ready_codebooks loop" {
  let mut clens_pos = 0
  let mut quant_pos = 0
  for book = 0; book < vorbis_enc_cvectors.length(); book = book + 1 {
    let cv = vorbis_enc_cvectors[book]
    let lens : Array[Int32] = []
    for i = 0; i < cv.real_len; i = i + 1 {
      lens.push(0)
    }
    for i = 0; i < cv.len; i = i + 1 {
      lens[i] = vorbis_enc_codebooks[clens_pos + i]
    }
    clens_pos = clens_pos + cv.len
    let mut quantlist : Array[Int32]? = None
    if cv.lookup != 0 {
      let vals = vorbis_enc_cb_lookup_vals(cv.lookup, cv.dim, cv.real_len)
      let q : Array[Int32] = []
      for i = 0; i < vals; i = i + 1 {
        q.push(vorbis_enc_quant_tables[quant_pos + i])
      }
      quant_pos = quant_pos + vals
      quantlist = Some(q)
    }
    let cb : VorbisEncCodebook = {
      nentries: cv.real_len,
      lens,
      codewords: Array::make(cv.real_len, 0),
      ndimensions: cv.dim,
      min: cv.min,
      delta: cv.delta,
      seq_p: 0,
      lookup: cv.lookup,
      quantlist,
      dimensions: None,
      pow2: None,
    }
    match vorbis_enc_ready_codebook(cb) {
      Err(e) => fail("book \{book} err: \{e}")
      Ok(_) => ()
    }
  }
  inspect(clens_pos, content="4788")
}

///|
/// Full-stream parity with FFmpeg 9.0.3's native encoder (commit
/// 27b46f0fbc: frame_size = MDCT block size, no subframe queueing, no EOF
/// zero padding). Input is 0.25 s of PCM16 square waves (L: 1 kHz, R: the
/// same wave half a period late), exact on all three sides, fed as eleven
/// full 1024-sample frames plus a final 736-sample frame and then flushed -
/// thirteen audio packets. The first twelve are also byte-identical to the
/// 9.0.2 encoder; only the flush packet differs, because 9.0.3 re-encodes
/// the saved overlap instead of padding zeros into the block tail.
test "Vorbis encoder: square-wave stream matches FFmpeg 9.0.3 packets" {
  let enc = match vorbis_encoder_new(48000, 2) {
    Ok(e) => e
    Err(e) => fail("encoder construction failed: \{e}")
  }
  let frames : Array[Array[Double]] = []
  for f = 0; f < 11; f = f + 1 {
    frames.push(vorbis_sq_frame(f * 1024, 1024))
  }
  // the CLI pads the 736-sample remainder up to frame_size with zeros
  frames.push(vorbis_sq_frame_padded(11 * 1024, 736))
  let expected : Array[Bytes] = [
    hex_bytes(
      "9ed9d424824d2ec530ad210fddc1380a8929b3a949049b5c8a615a431eba83711412d3f7c37df80fffe13edc87fff01feec37df80fffe13edc87fff01feec37df80fffe13edc87fff01feec37df84f1f3ffefcf34f7f003c7cf88787c7c78787c7c78787c7c78787c785c20300bc2c00007505004044ff040080c5140600f032000030a0f00000b018062f0b0000980098cfe7f3f5f8b70fffd287fbebc39ecfe7730040e1010060310cf6397b9f14633a7ba7b5774a3ba614a36dfd9e73ed73f63e67dfbfed1ffef8d5652fa70a00c70973ae3501966559f6c34ff9b6b7fe14f7cbb22c00966579eb3fee9fbc3fcbb200b02ccb7ef8d33f7ddbb22c005896f3f170ff6e2f0b00b0dfbddb0b00c0b2bcede3a072beaefbbee649a6bb26454bb371affbbaeebb2a63bff57e01903e5d3acbf4e9c634bb63cf67574d96b5ecf9e73ffde9c7f7b7b7f7f7070fcecfcfce36d33d40f7ccf3fbff7fbffffff7fbff7fbffffff7fbff7f2ddfd59e4b5ef219cffee4e3bd5b976d61c5d94ff7dc33d172ee998f3f7df6e997dcb36797bb5cc8fff7fbff7fbfffff79deb77b0e2f0b0087d7e175781dda66b33e3b3f3f3b3b7ff8f6f6e39fffeb9ed95bcfd9ea9215359dbbd5073fbdd42577b9abffeff7ffff9ef7ed9ee99ec3eb00000087d7a167ba67fa79ffbfdfffffdbe5ae2e75c99f7c7876567aac58c8bdc76ef5e19f7f787b7f7876767e7eb6de6cd6ad1f5e87d7c1c0ebf03abc0eaf439f7df5d5dff285ec6af7259ff1d37b665d5d31d9b6f2c6ec4f3fb9e49e5db5bce503037df659f1e175781d5e0700eee175e899ee997edef7f7fbff7fbb9f71a997bf0fb5b8f71997dce54206fafbacf8f03abc0eaf83e1f03abc0eaf434515f7d5dff285ecb9e407012ba45bb1fb920bf9ff7eefdb3dd33dd33d00f7f03a1c5e0703d033dd33dd33fdbcff5fcb77b5abf41f9ff77876cf2efb07faaaa8a28a0fafc3eb6000eee175781d00",
    ),
    hex_bytes(
      "fe9444f68080c5ff67382a7d1d3f426d08ffa33e8f7d8bed0742c1e82989ec01018bffcf7054fa3a7e84da10fe477d1efb16db0f8482110c5e06c01703004b004069e5c50000009650320000560e60c500c01200505af90000004b000000560e0000600900b0720000004b00000000961ffff59fba2c0080735ec80bef7b00c062ddfdc7df2f0000cb3ffc330d5b0000e734343df60600f0df775f0300f0f1b63f09006059fe997fdc650100f0a76f7d07e0aebbeebacbca8aadacc8ca8aa1e707f7b67db2b0325a77dd75170000586965d8ffe245baf42f3f5c48c5a1950000586965cf9f54fcbbe55b8195000060259c5d67c0f4cfceb2d24a0000b032ec3f78f0c54fc6aeee2bb2120000e052fd575f4ebc24000000c0ae0e5afe64e09200000058197efa74dab11f3f4656020000b0a7cf8a7b34db250000",
    ),
    hex_bytes(
      "1ea544f68080f5ff331c0de95bf123d443f81ff559d837d97e20148ca394c81e10b0fe7f86a3217d2b7e847a08ffa33e0bfb26db0f8482310c5e0680b20100960080d2ca8b0100002c41d9010060e500940d00b00400bcf20100009660000058390003004b0080950300005882010000e0adf7573fe53d00c039ebee02f60600385fffaa87070080fbfb7ff8ea060038677a5ee0de0000cbfd972f070060597ee0c30200b02cffcc3feeb200002cf73fbe2c00c61a6bacb115595931155959315bb57c975bb72da44facb1c6020000586965d87ffd3adcb83110596925000054dcffabeda7565c0a2b010000aca4bfadfc07d7062a020000ac0cfb6cdaf4ce59e9d3f7155909000058199e9db8aa423a0000008000735af6c13d919500000056869f3e9d76ecc78f91950000005686f77e68c5dc800000",
    ),
    hex_bytes(
      "5ea544565ec0e2ff331c0de55bf123d486d03fea73d837197e04a32a25b2f20216ff9fe16828df8a1fa13684fe519fc3bec9f02318c160e5009406004b004069e5c50000009670310000583900a501c01200f0ca0700005882010060e50000009600002b070000b004000000e0e1679ff2e56701009cb3ee2e606f00c0b27fe0a7fe720f00f0f053acfb3f7e0000ce999e17b83700809fe2ef1f160080e5febf5f0500c09ffe4900007cfd8ffbb00000afc3ebf08a2a0aa3280c997cb9908363eeadd84a0000acb432ecbf7e1d6edc1888acb41200002b2bfa20fdd39d83ebc24a0000002bb983c5ec755afc34020000ac0cfb6cdaf4ce59e9d3f7155909000058d9f29fcc6af9b37300000000b6ae684c5fcf2ec44a0000002bc39ffeb4a52dfbc94f222b010000acec7fba153dac3c030000",
    ),
    hex_bytes(
      "fe9444f68080c5ff67382a7d1d3f426d08ffa33e8f7d8bed0742c1e82989ec01018bffcf7054fa3a7e84da10fe477d1efb16db0f8482110c5e06c01703004b004069e5c50000009650320000560e60c500c01200505af90000004b000000560e0000600900b0720000004b00000000961ffff59fba2c0080735ec80bef7b00c062ddfdc7df2f0000cb3ffc330d5b0000e734343df60600f0df775f0300f0f1b63f09006059fe997fdc650100f0a76f7d07e0aebbeebacbca8aadacc8ca8aa1e707f7b67db2b0325a77dd75170000586965d8ffe245baf42f3f5c48c5a1950000586965cf9f54fcbbe55b8195000060259c5d67c0f4cfceb2d24a0000b032ec3f78f0c54fc6aeee2bb2120000e052fd575f4ebc24000000c0ae0e5afe64e09200000058197efa74dab11f3f4656020000b0a7cf8a7b34db250000",
    ),
    hex_bytes(
      "1ea544f68080f5ff331c0de95bf123d443f81ff559d837d97e20148ca394c81e10b0fe7f86a3217d2b7e847a08ffa33e0bfb26db0f8482310c5e0680b20100960080d2ca8b0100002c41d9010060e500940d00b00400bcf20100009660000058390003004b0080950300005882010000e0adf7573fe53d00c039ebee02f60600385fffaa87070080fbfb7ff8ea060038677a5ee0de0000cbfd972f070060597ee0c30200b02cffcc3feeb200002cf73fbe2c00c61a6bacb115595931155959315bb57c975bb72da44facb1c6020000586965d87ffd3adcb83110596925000054dcffabeda7565c0a2b010000aca4bfadfc07d7062a020000ac0cfb6cdaf4ce59e9d3f7155909000058199e9db8aa423a0000008000735af6c13d919500000056869f3e9d76ecc78f91950000005686f77e68c5dc800000",
    ),
    hex_bytes(
      "5ea544565ec0e2ff331c0de55bf123d486d03fea73d837197e04a32a25b2f20216ff9fe16828df8a1fa13684fe519fc3bec9f02318c160e5009406004b004069e5c50000009670310000583900a501c01200f0ca0700005882010060e50000009600002b070000b004000000e0e1679ff2e56701009cb3ee2e606f00c0b27fe0a7fe720f00f0f053acfb3f7e0000ce999e17b83700809fe2ef1f160080e5febf5f0500c09ffe4900007cfd8ffbb00000afc3ebf08a2a0aa3280c997cb9908363eeadd84a0000acb432ecbf7e1d6edc1888acb41200002b2bfa20fdd39d83ebc24a0000002bb983c5ec755afc34020000ac0cfb6cdaf4ce59e9d3f7155909000058d9f29fcc6af9b37300000000b6ae684c5fcf2ec44a0000002bc39ffeb4a52dfbc94f222b010000acec7fba153dac3c030000",
    ),
    hex_bytes(
      "fe9444f68080c5ff67382a7d1d3f426d08ffa33e8f7d8bed0742c1e82989ec01018bffcf7054fa3a7e84da10fe477d1efb16db0f8482110c5e06c01703004b004069e5c50000009650320000560e60c500c01200505af90000004b000000560e0000600900b0720000004b00000000961ffff59fba2c0080735ec80bef7b00c062ddfdc7df2f0000cb3ffc330d5b0000e734343df60600f0df775f0300f0f1b63f09006059fe997fdc650100f0a76f7d07e0aebbeebacbca8aadacc8ca8aa1e707f7b67db2b0325a77dd75170000586965d8ffe245baf42f3f5c48c5a1950000586965cf9f54fcbbe55b8195000060259c5d67c0f4cfceb2d24a0000b032ec3f78f0c54fc6aeee2bb2120000e052fd575f4ebc24000000c0ae0e5afe64e09200000058197efa74dab11f3f4656020000b0a7cf8a7b34db250000",
    ),
    hex_bytes(
      "1ea544f68080f5ff331c0de95bf123d443f81ff559d837d97e20148ca394c81e10b0fe7f86a3217d2b7e847a08ffa33e0bfb26db0f8482310c5e0680b20100960080d2ca8b0100002c41d9010060e500940d00b00400bcf20100009660000058390003004b0080950300005882010000e0adf7573fe53d00c039ebee02f60600385fffaa87070080fbfb7ff8ea060038677a5ee0de0000cbfd972f070060597ee0c30200b02cffcc3feeb200002cf73fbe2c00c61a6bacb115595931155959315bb57c975bb72da44facb1c6020000586965d87ffd3adcb83110596925000054dcffabeda7565c0a2b010000aca4bfadfc07d7062a020000ac0cfb6cdaf4ce59e9d3f7155909000058199e9db8aa423a0000008000735af6c13d919500000056869f3e9d76ecc78f91950000005686f77e68c5dc800000",
    ),
    hex_bytes(
      "5ea544565ec0e2ff331c0de55bf123d486d03fea73d837197e04a32a25b2f20216ff9fe16828df8a1fa13684fe519fc3bec9f02318c160e5009406004b004069e5c50000009670310000583900a501c01200f0ca0700005882010060e50000009600002b070000b004000000e0e1679ff2e56701009cb3ee2e606f00c0b27fe0a7fe720f00f0f053acfb3f7e0000ce999e17b83700809fe2ef1f160080e5febf5f0500c09ffe4900007cfd8ffbb00000afc3ebf08a2a0aa3280c997cb9908363eeadd84a0000acb432ecbf7e1d6edc1888acb41200002b2bfa20fdd39d83ebc24a0000002bb983c5ec755afc34020000ac0cfb6cdaf4ce59e9d3f7155909000058d9f29fcc6af9b37300000000b6ae684c5fcf2ec44a0000002bc39ffeb4a52dfbc94f222b010000acec7fba153dac3c030000",
    ),
    hex_bytes(
      "fe9444f68080c5ff67382a7d1d3f426d08ffa33e8f7d8bed0742c1e82989ec01018bffcf7054fa3a7e84da10fe477d1efb16db0f8482110c5e06c01703004b004069e5c50000009650320000560e60c500c01200505af90000004b000000560e0000600900b0720000004b00000000961ffff59fba2c0080735ec80bef7b00c062ddfdc7df2f0000cb3ffc330d5b0000e734343df60600f0df775f0300f0f1b63f09006059fe997fdc650100f0a76f7d07e0aebbeebacbca8aadacc8ca8aa1e707f7b67db2b0325a77dd75170000586965d8ffe245baf42f3f5c48c5a1950000586965cf9f54fcbbe55b8195000060259c5d67c0f4cfceb2d24a0000b032ec3f78f0c54fc6aeee2bb2120000e052fd575f4ebc24000000c0ae0e5afe64e09200000058197efa74dab11f3f4656020000b0a7cf8a7b34db250000",
    ),
    hex_bytes(
      "beb8d4248fbcb64128b757a87184e8a772fc2807a3c5a52679e4b50d42b9bd428d23443f95e34739187d1fb7878787f97e7c7cf4f0e11ee6fbf1c33f7af8700f6bfef8e11f3d7cfc05a06c80c375b8c5c32d3e170a0300fc320300a8141e940080c5307859008a01584c6100805f660000a0303000b018062f03c000c0120060e5000080c2c000c06218dcef5ae54c93efe912af68eee309f1b2f6b6405f581696b7deffea9f725bf07d79bef8626b892f9d7cb57ebef8622f01c079b8d377eafe1e00589cafffccc30300c0fdfd57fc580000cef9d22fd91b00c0fd8f2f070060597eed0100c0b2fcf2b3650100b0ff615900ca3ffd5273b7ded3ff41592b7f32fb10c73effd31be7efef9b76f6e0acf5f3f34e7737c0cc3b3cbffdfbbdf6e66dadaca8a2908a072aa6a2dd97ecf32777f8c9efbb77fb7ac69ebee8b3e57d52715f7d456b7fdf766fee1b000060cf1de86ee67da77fbf1f7b3eb4b2796ecc3a9f7db6e28a5adef2d0ca8adf6bcfdb2e73eddaf3b6fb8aac8c061652714597ecf3c37b5e04b0f227bbe4ff7fa7bb9b9981360000c09eb7b5320cada4e28a2ba6a296efb2a23107b7de6ae5d88a77b5908aa9a8a28ab0328aac5c0600c0f0666f2a5e083f9db87e6ed381c8ca8a2ab292e88d010080cbb2122b2baed84a2bfbb4d8ea830f9ed3f28aee9b3d00565a095646566265451585f79eb66af53df74415576c2556865682955602f0666f2a1ee0d99f466703f665a59515855662a50500008005",
    ),
    hex_bytes(
      "7eb93488408c4988797884dc41846e23bc92a2cba54104624c42ccc323e40e22741be195147df74f3f7ff4e1ffb29f1fd6a79f3ecd1f7efee971fed3df7eda8f7ffdef3ff9f9bffdede10f00e0af8ff38f3f7fb8f9e3c74f0f1e3fdce3fc7e3eea79b80e971500003f0100e81fe67b6ebef6dce3c3a3879f010066947f00001f6e5b8fcb7ccde7e6f3392a85070078590000184c7cd83edccf7fd95ffed3877f989befb988fa369fcfcd1f3fdca79f7efee9d17a84c5140600f03200003098b8e61e3efdf4f3877b7c989bcfe7a8d4b7ee9ed3ccd8eb6afbbaaffb2c53efee7e158e6139f7c77e78f7d5afbffaf583fd70dfa93b314d6b4211eff899a3e3252f87d676467df9ea262717bf09605916fb6d3fc59ffec9afbef558960520471349ffc56bbaceb5e65edcbfedddc75b1ff66259162c2ce7fee1ad6fbb3f9613dbfd67bf97b59315570158581ede7df5eb8ffb850580d3eee9c6152c966862ae6412d1d90f77e5cb4e0070ee1fee1f3600b8ed4d0bd3dc2bb1d3cef7bc98b8a2a2d57b2cd7eff219563efb7c6cf6bcd101daf99af3b7f7757b7f7bc8d9fbdb797f7b7fd0cfdf2ed56fe59e9f3cdbe72ecff638cbd89e1fdce1eeb3739a726ccf33bbeaeb273fbda4950bb9e4fb593b7f3b6fedfc6cc3fa7cdd0f876b8035cdf4d0ef6f78febf39d473cfc40a879adfc3b5b356deb3f5c781f33ffdf901e76f0f5b3b3fdbd036af75e005002f0ef6b5eeaccfcf7a3f7b78c6f90fef677dfef4d89f5a79cf980d157fdcfa922f5a7ec6e2f55a075e06005896e9a1a787e7ff30bf855464e5422eb9a7a2fe9fdef353ca567c6da0cfeb61397e72ef4f062adebda7dfca8afbffcd3c434f0f3d0dbc38d897a16d1afdecbcb5f3b787edeccff3fb37f34c333d30060b00008b6bd6e1becce1f0c3793f3b3feb7dbd69f4d6b92f0e00180ebccca1e2908afbeccbca8a16b27b21fca4f9c4befa9c4cff535abea7e5155bd9675f15115574b82f0e5c000ebc0cad37fa7ad3d89c9db7b3f7c3e1be38d86b000000e09a75e0650e07",
    ),
  ]
  let got : Array[Bytes] = []
  for k = 0; k < 12; k = k + 1 {
    match enc.encode(frames, k, 1, false) {
      Ok(p) => got.push(p)
      Err(e) => fail("encode error at \{k}: \{e}")
    }
  }
  match enc.encode(frames, 12, 0, true) {
    Ok(p) => got.push(p)
    Err(e) => fail("flush error: \{e}")
  }
  assert_eq(got.length(), expected.length())
  for k = 0; k < got.length(); k = k + 1 {
    if got[k] != expected[k] {
      fail(
        "packet \{k} (\{got[k].length()} bytes) differs from the reference (\{expected[k].length()} bytes)",
      )
    }
  }
  inspect("stream identical", content="stream identical")
}

///|
/// One frame of the square-wave PCM16 input used by the 9.0.3 parity test,
/// normalized to float exactly like the C's s16 -> fltp conversion.
fn vorbis_sq_frame(t0 : Int32, n : Int32) -> Array[Double] {
  let out : Array[Double] = Array::make(n * 2, 0.0)
  for i = 0; i < n; i = i + 1 {
    let t = t0 + i
    let l = if t % 48 < 24 { 20000.0 } else { -20000.0 }
    let r = if (t + 24) % 48 < 24 { 20000.0 } else { -20000.0 }
    out[i * 2] = l / 32768.0
    out[i * 2 + 1] = r / 32768.0
  }
  out
}

///|
/// The same input padded with zeros up to a full 1024-sample frame, which
/// is how the ffmpeg CLI feeds the final partial block to the encoder.
fn vorbis_sq_frame_padded(t0 : Int32, n : Int32) -> Array[Double] {
  let out : Array[Double] = Array::make(2048, 0.0)
  let full = vorbis_sq_frame(t0, n)
  for i = 0; i < n * 2; i = i + 1 {
    out[i] = full[i]
  }
  out
}

///|
test "Vorbis encoder: quality must be an integer from 1 to 10" {
  match vorbis_encoder_new(44100, 2, quality=0) {
    Ok(_) => fail("quality 0 accepted")
    Err(e) => assert_true(e.contains("quality"))
  }
  match vorbis_encoder_new(44100, 2, quality=11) {
    Ok(_) => fail("quality 11 accepted")
    Err(e) => assert_true(e.contains("quality"))
  }
  assert_true(vorbis_encoder_new(44100, 2, quality=1) is Ok(_))
  assert_true(vorbis_encoder_new(44100, 2, quality=10) is Ok(_))
}
