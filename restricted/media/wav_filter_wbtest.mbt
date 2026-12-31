///|
fn awf_test_s16(raw : Array[Int]) -> Bytes {
  let out : Array[Byte] = []
  for value in raw {
    out.push((value & 0xFF).to_byte())
    out.push(((value >> 8) & 0xFF).to_byte())
  }
  Bytes::from_array(out)
}

///|
fn awf_test_samples(data : Bytes) -> Array[Int] raise {
  let wave = require(@wav.pcm_wav_read(data))
  let samples = wave.samples
  let values : Array[Int] = []
  let mut i = 0
  while i + 1 < samples.length() {
    let v = (samples[i].to_int() & 0xFF) |
      ((samples[i + 1].to_int() & 0xFF) << 8)
    values.push((v << 16) >> 16)
    i += 2
  }
  values
}

///|
fn awf_test_int(info : Json, key : String) -> Int raise {
  guard info is Object(fields) else { fail("expected info object") }
  match fields.get(key) {
    Some(Number(value, ..)) => value.to_int()
    _ => fail("missing \{key}")
  }
}

///|
test "filter_wav applies level, trim, reverse, loop, delay and pad" {
  let raw = awf_test_s16([1000, -2000, 3000, -4000])
  let wav = encode_wav(1, 8000, 16, raw) catch {
    error => fail(error.to_string())
  }
  let (info, out) = filter_wav(wav, "volume=0.5") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(out), [500, -1000, 1500, -2000])
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "bits_per_sample"), 16)
  let (_, trimmed) = filter_wav(wav, "atrim=start_sample=1:end_sample=3") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(trimmed), [-2000, 3000])
  let (_, reversed) = filter_wav(wav, "areverse") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(reversed), [-4000, 3000, -2000, 1000])
  let (_, looped) = filter_wav(wav, "aloop=loop=1:size=2:start=1") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(looped), [1000, -2000, 3000, -2000, 3000, -4000])
  let (_, delayed) = filter_wav(wav, "adelay=1S|0:all=0") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(delayed), [0, 1000, -2000, 3000, -4000])
  let (_, padded) = filter_wav(wav, "apad=pad_len=2") catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(padded), [1000, -2000, 3000, -4000, 0, 0])
}

///|
test "filter_wav applies fade, soft clip, modulation and echo chains" {
  let raw = awf_test_s16([10000, 10000, 10000, 10000, 10000, 10000, 10000, 10000])
  let wav = encode_wav(2, 8000, 16, raw) catch {
    error => fail(error.to_string())
  }
  let (_, faded) = filter_wav(wav, "afade=t=in:st=0:ns=4:curve=tri") catch {
    error => fail(error.to_string())
  }
  match awf_test_samples(faded)[:] {
    [a0, a1, a2, a3, a4, a5, a6, a7] => {
      assert_eq(a0, 0)
      assert_eq(a1, 0)
      assert_eq(a2, 2500)
      assert_eq(a3, 2500)
      assert_eq(a4, 5000)
      assert_eq(a5, 5000)
      assert_eq(a6, 7500)
      assert_eq(a7, 7500)
    }
    _ => fail("unexpected fade length")
  }
  let (_, clipped) = filter_wav(
    wav, "asoftclip=type=tanh:threshold=0.5:output=1:param=1",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(clipped).length(), 8)
  let (_, modulated) = filter_wav(
    wav, "tremolo=f=10:d=0.5,vibrato=f=5:d=0.1",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(modulated).length(), 8)
  let (_, echoed) = filter_wav(
    wav, "aecho=in_gain=0.5:out_gain=0.5:delays=1|2:decays=0.5|0.25",
  ) catch {
    error => fail(error.to_string())
  }
  assert_true(awf_test_samples(echoed).length() > 8)
  let (_, widened) = filter_wav(
    wav, "extrastereo=m=1.5,stereowiden=delay=1:feedback=0.2:crossfeed=0.2:drymix=0.8",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(widened).length(), 8)
}

///|
test "filter_wav handles other depths and rejects bad input" {
  for bits in [8, 24, 32] {
    let width = bits / 8
    let raw = Bytes::make(2 * width, b'\x00')
    let wav = encode_wav(1, 8000, bits, raw) catch {
      error => fail(error.to_string())
    }
    let (info, out) = filter_wav(wav, "volume=1.0") catch {
      error => fail(error.to_string())
    }
    assert_eq(out.length(), wav.length())
    assert_eq(awf_test_int(info, "bits_per_sample"), bits)
  }
  let wav = encode_wav(1, 8000, 16, awf_test_s16([100, 200])) catch {
    error => fail(error.to_string())
  }
  for spec in ["bogus", "volume=", "afade=t=x", "asoftclip=type=x", "volume=0.5,x"] {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  let mut rejected = false
  ignore(filter_wav(b"not a wav", "volume=0.5")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}
///|
test "filter_wav applies biquad filters and options" {
  let original = [100, 200, 300, 400]
  let wav = encode_wav(1, 8000, 16, awf_test_s16(original)) catch {
    error => fail(error.to_string())
  }
  let (_, delayed) = filter_wav(
    wav, "biquad=a0=1:a1=0:a2=0:b0=1:b1=1:b2=0",
  ) catch {
    error => fail(error.to_string())
  }
  assert_eq(awf_test_samples(delayed), [100, 300, 500, 700])
  let specs = [
    "lowpass=f=1000",
    "highpass=f=1000",
    "equalizer=f=1000:g=3",
    "bass=f=200:g=3",
    "treble=f=3000:g=3",
    "lowshelf=f=500:g=3",
    "highshelf=f=3000:g=-3",
    "tiltshelf=f=1000:g=2",
    "bandpass=f=1000",
    "allpass=f=1000:o=1",
    "bandreject=f=1000",
    "lowpass=f=1000:width_type=h:w=500:poles=1:transform=tdi:precision=f32:blocksize=4:mix=0.5:normalize=1",
    "lowpass=f=1000:width_type=k:w=0.2",
    "biquad=a0=1:a1=0:a2=0:b0=1:b1=0:b2=0:transform=zdf:precision=f64",
  ]
  for spec in specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(awf_test_int(info, "frames") == 4, msg=spec)
    assert_true(out.length() == wav.length(), msg=spec)
  }
  let rejects = [
    "lowpass=width_type=x",
    "lowpass=poles=3",
    "allpass=order=3",
    "lowpass=precision=x",
    "lowpass=transform=x",
    "lowpass=blocksize=40000",
    "bandpass=csg=x",
    "lowpass=bogus=1",
    "lowpass=channels=1",
    "allpass=blocksize=4",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies dynamics, normalizer and silence filters" {
  let wav = encode_wav(
    1, 48000, 16, awf_test_s16([1000, 1000, 1000, 1000, 1000, 1000, 1000, 1000]),
  ) catch {
    error => fail(error.to_string())
  }
  let specs = [
    "acompressor=threshold=-12dB:ratio=2:attack=20:release=250:level_in=1:makeup=1:knee=2.8:mix=1:mode=downward:detection=rms:link=average:level_sc=1",
    "agate=threshold=-30dB:ratio=2:attack=20:release=250:level_in=1:makeup=1:knee=2.8:range=0.06125:mode=downward:detection=rms:link=average:level_sc=1",
    "alimiter=limit=0.5:attack=5:release=50:level=1:latency=1:asc=1:asc_level=0.5:level_in=1:level_out=1",
    "silenceremove=start_periods=1:start_duration=0.001:start_threshold=-50dB:start_silence=0:start_mode=any:stop_periods=0:stop_duration=0.001:stop_threshold=-50dB:stop_silence=0:stop_mode=all:detection=rms:window=0.02:timestamp=write",
    "compand=attacks=0:decays=0.8:points=-70/-70|-60/-20|1/0:soft-knee=0.01:gain=0:volume=0:delay=0",
    "mcompand",
    "dynaudnorm=framelen=500:gausssize=31:peak=0.95:maxgain=10:targetrms=0:coupling=1:correctdc=0:altboundary=0:compress=0:threshold=0:overlap=0",
    "speechnorm=peak=0.95:expansion=2:compression=2:threshold=0:raise_amount=0.001:fall=0.001:invert=0:link=0:rms=0",
  ]
  for spec in specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_true(awf_test_int(info, "bits_per_sample") == 16, msg=spec)
  }
  let rejects = [
    "acompressor=mode=x",
    "acompressor=mix=2",
    "agate=mode=upward:threshold=0",
    "alimiter=attack=0",
    "alimiter=asc=x",
    "silenceremove=detection=x",
    "silenceremove=start_mode=x",
    "silenceremove=timestamp=read",
    "compand=points=bad",
    "compand=delay=21",
    "mcompand=too-few",
    "dynaudnorm=framelen=5",
    "dynaudnorm=channels=1",
    "dynaudnorm=curve=1",
    "speechnorm=channels=1",
    "speechnorm=peak=2",
    "sidechaincompress=threshold=0.1",
    "sidechaingate=threshold=0.1",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies small FX and tone filters" {
  let mono_raw = Array::makei(64, i => (i * 137 % 2000) - 1000)
  let wav = encode_wav(1, 48000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let specs = [
    "crystalizer=i=0.5:c=0",
    "acontrast=contrast=50",
    "adenorm=level=-90:type=pulse",
    "aderivative",
    "aintegral",
    "compensationdelay=mm=5:cm=34:m=1:dry=0.5:wet=0.8:temp=25",
    "acrusher=level_in=1:level_out=1:bits=8:mix=0.5:mode=log:dc=1:aa=0.5:samples=2:lfo=1:lforange=20:lforate=0.3",
    "atilt=freq=1000:slope=0.5:width=500:order=5:level=1",
    "aemphasis=level_in=1:level_out=1:mode=production:type=riaa",
    "adecorrelate=stages=6:seed=42",
    "asupercut=cutoff=20000:order=10:level=0.5:qfactor=1",
    "asubcut=cutoff=20:order=10:level=1",
    "asuperpass=cutoff=1000:order=4:level=1:qfactor=1",
    "asuperstop=cutoff=1000:order=4:level=1:qfactor=1",
    "asubboost=dry=1:wet=1:boost=2:decay=0.2:feedback=0.5:cutoff=100:slope=0.5:delay=20:channels=all",
    "aexciter=level_in=1:level_out=1:amount=1:drive=8.5:blend=0:freq=3000:ceil=9999:listen=0",
    "afreqshift=shift=1000:level=1:order=8",
    "aphaseshift=shift=0.5:level=1:order=8",
    "adynamicsmooth=sensitivity=2:basefreq=1000",
    "adynamicequalizer=threshold=0.05:dfrequency=1000:dqfactor=1:tfrequency=1000:tqfactor=1:attack=20:release=200:ratio=2:makeup=1:range=50:mode=cutbelow:dftype=bandpass:tftype=bell:auto=adaptive:precision=double",
  ]
  for spec in specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_true(awf_test_int(info, "bits_per_sample") == 16, msg=spec)
  }
  let stereo_raw = Array::makei(128, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 48000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let (vb_info, vb_out) = filter_wav(stereo, "virtualbass=cutoff=250:strength=3") catch {
    error => fail(error.to_string())
  }
  assert_true(vb_out.length() > 44)
  assert_eq(awf_test_int(vb_info, "channels"), 3)
  let stereo_specs = [
    "virtualbass=cutoff=250:strength=3",
    "earwax",
    "apulsator",
    "apulsator=level_in=1:level_out=1:mode=sawdown:amount=0.5:offset_l=0.25:offset_r=0.75:width=1:timing=hz:hz=2",
    "asubboost",
    "aexciter",
  ]
  for spec in stereo_specs {
    ignore(filter_wav(stereo, spec)) catch {
      error => fail("\{spec}: \{error}")
    }
  }
  let rejects = [
    "crystalizer=i=11",
    "acontrast=contrast=101",
    "adenorm=type=x",
    "aderivative=1",
    "aintegral=1",
    "earwax=1",
    "virtualbass=cutoff=50",
    "compensationdelay=mm=11",
    "acrusher=mode=x",
    "atilt=order=1",
    "aemphasis=type=x",
    "adecorrelate=stages=17",
    "asupercut=order=2",
    "asupercut=centerf=1000",
    "apulsator=mode=x",
    "asubboost=channels=stereo",
    "aexciter=freq=1000",
    "afreqshift=order=17",
    "aphaseshift=shift=2",
    "adynamicsmooth=sensitivity=-1",
    "adynamicequalizer=mode=x",
    "adynamicequalizer=precision=x",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies delay stereo and deesser filters" {
  let mono_raw = Array::makei(128, i => (i * 137 % 2000) - 1000)
  let wav = encode_wav(1, 48000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let mono_specs = [
    "chorus=in_gain=0.4:out_gain=0.4:delays=55|60:decays=0.4|0.32:speeds=0.5|0.6:depths=2|1.5",
    "flanger=delay=1:depth=2:regen=50:width=71:speed=0.5:shape=triangular:phase=25:interp=quadratic",
    "aphaser=in_gain=0.4:out_gain=0.74:delay=3:decay=0.4:speed=0.5:type=triangular",
    "deesser=i=0.5:m=0.5:f=0.5:s=o",
    "deesser=s=2",
  ]
  for spec in mono_specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_true(awf_test_int(info, "bits_per_sample") == 16, msg=spec)
  }
  let stereo_raw = Array::makei(256, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 48000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let stereo_specs = [
    "haas=level_in=1:level_out=1:side_gain=1:middle_source=mid:middle_phase=0:left_delay=2:left_balance=-0.5:left_gain=1:left_phase=0:right_delay=2.2:right_balance=0.5:right_gain=1:right_phase=1",
    "stereotools=level_in=1:level_out=1:balance_in=-0.2:balance_out=0.2:softclip=1:mutel=0:muter=0:phasel=0:phaser=0:mode=lr>lr:slev=1:sbal=0:mlev=1:mpan=0:base=0:delay=0:sclevel=1:phase=0:bmode_in=balance:bmode_out=power",
    "crossfeed=strength=0.5:range=0.5:slope=0.5:level_in=0.9:level_out=1:block_size=0",
  ]
  for spec in stereo_specs {
    let (info, out) = filter_wav(stereo, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "channels"), 2, msg=spec)
  }
  let rejects = [
    "haas",
    "stereotools",
    "crossfeed",
    "chorus=in_gain=0.5",
    "chorus=delays=55|60:decays=0.4:speeds=0.5|0.6:depths=2|1.5",
    "chorus=delays=55:decays=0.4:speeds=0:depths=2",
    "flanger=speed=0.05",
    "flanger=shape=x",
    "flanger=interp=x",
    "aphaser=decay=1",
    "aphaser=type=x",
    "haas=middle_source=x",
    "haas=middle_phase=2",
    "stereotools=mode=x",
    "stereotools=bmode_in=x",
    "crossfeed=slope=0",
    "crossfeed=block_size=32",
    "deesser=s=x",
    "deesser=i=2",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies denoise equalizer iir hdcd and channel filters" {
  let mono_raw = Array::makei(1200, i => (i * 137 % 2000) - 1000)
  let wav = encode_wav(1, 16000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let mono_specs = [
    "afwtdn",
    "afwtdn=sigma=0.01:levels=6:wavet=sym4:percent=85:profile=0:adaptive=0:samples=1024:softness=1",
    "anlmdn",
    "anlmdn=strength=0.001:patch=2ms:research=6ms:output=o:smooth=11",
    "anequalizer",
    "anequalizer=c0 f=1000 w=100 g=6 t=0",
    "aiir=format=zp:zeros=1+0i 0.5+0i:poles=0.3+0i 0.2+0i:gains=1:precision=dbl:normalize=1:mix=1",
    "hdcd",
    "hdcd=process_stereo=0:cdt_ms=1000:force_pe=1:analyze_mode=lle:bits_per_sample=16:disable_autoconvert=1",
    "afwtdn=sigma=0.01:levels=4,anlmdn=strength=0.001:patch=2ms:research=4ms",
  ]
  for spec in mono_specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), 1, msg=spec)
  }
  let stereo_raw = Array::makei(2400, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 16000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let stereo_cases : Array[(String, Int)] = [
    ("pan=stereo|FL<FL+FR|FR<FR", 2),
    ("pan=stereo|FL=FR|FR=FL", 2),
    ("pan=mono|c0=0.5*FL+0.5*FR", 1),
    ("channelmap=map=FR|FL", 2),
    ("channelmap=map=0|0", 2),
    ("channelmap=channel_layout=mono", 1),
    ("aiir=format=zp:zeros=1+0i 0.5+0i:poles=0.3+0i 0.2+0i:gains=1|1:precision=i16", 2),
    ("anequalizer=c0 f=500 w=100 g=-6 t=1|c1 f=1500 w=150 g=3 t=2", 2),
    ("hdcd", 2),
    ("afwtdn=sigma=0.01:levels=4,anlmdn=strength=0.001:patch=2ms:research=4ms", 2),
    ("pan=stereo|FL<FL+FR|FR<FR,channelmap=map=FR|FL", 2),
  ]
  for pair in stereo_cases {
    let (spec, channels) = pair
    let (info, out) = filter_wav(stereo, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), channels, msg=spec)
  }
  let rejects = [
    "afwtdn=levels=13",
    "afwtdn=wavet=x",
    "afwtdn=samples=100",
    "anlmdn=strength=0",
    "anlmdn=patch=500us",
    "anlmdn=research=400ms",
    "anlmdn=output=x",
    "anequalizer=curves=1",
    "anequalizer=c0 f=abc w=100 g=6",
    "aiir=format=x",
    "aiir=precision=x",
    "aiir=dry=2",
    "hdcd=cdt_ms=50",
    "hdcd=analyze_mode=x",
    "hdcd=bits_per_sample=32",
    "pan",
    "pan=stereo|FL",
    "pan=stereo|FL=FL+FL",
    "pan=stereo|XX=FL",
    "pan=stereo|FL=FL|FL=FR",
    "pan=stereo|FL=c0+FL",
    "channelmap",
    "channelmap=map=0-2",
    "channelmap=channel_layout=5.1",
    "channelmap=map=FR",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies FFT denoise clip and declick filters" {
  let mono_raw = Array::makei(1200, i => (i * 137 % 2000) - 1000)
  let wav = encode_wav(1, 16000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let mono_specs = [
    "adrc",
    "adrc=transfer=p-10:attack=100:release=200:channels=all",
    "apsyclip",
    "apsyclip=level_in=1:level_out=1:clip=0.9:diff=0:adaptive=0.5:iterations=8:level=0",
    "superequalizer",
    "superequalizer=1b=6:2b=3:18b=1",
    "adeclick",
    "adeclick=window=40:overlap=60:arorder=4:threshold=5:burst=1:method=save",
    "adeclip",
    "adeclip=window=50:overlap=70:arorder=12:threshold=20:hsize=500:method=add",
    "superequalizer=1b=3,apsyclip=clip=0.9",
    "adrc,adeclick",
  ]
  for spec in mono_specs {
    let (info, out) = filter_wav(wav, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), 1, msg=spec)
  }
  let stereo_raw = Array::makei(2400, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 16000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let stereo_specs = [
    "adrc=channels=FL+FR",
    "apsyclip=level_in=1:level_out=1:clip=0.9:iterations=4",
    "superequalizer=1b=6:10b=2",
    "adeclick=method=save",
    "adeclip=method=add",
    "hdcd,dialoguenhance",
  ]
  for spec in stereo_specs {
    let (info, out) = filter_wav(stereo, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(
      awf_test_int(info, "channels"),
      if spec == "hdcd,dialoguenhance" { 3 } else { 2 },
      msg=spec,
    )
  }
  let dialogue_specs = [
    "dialoguenhance",
    "dialoguenhance=original=0.5:enhance=2:voice=4",
  ]
  for spec in dialogue_specs {
    let (info, out) = filter_wav(stereo, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), 3, msg=spec)
  }
  let rejects = [
    "adrc=attack=0",
    "adrc=release=3000",
    "adrc=channels=x",
    "adrc=transfer=x",
    "apsyclip=level_in=0.001",
    "apsyclip=clip=2",
    "apsyclip=iterations=0",
    "apsyclip=iterations=21",
    "apsyclip=diff=2",
    "superequalizer=19b=1",
    "superequalizer=1b=21",
    "dialoguenhance",
    "dialoguenhance=enhance=4",
    "dialoguenhance=voice=1",
    "adeclick=window=5",
    "adeclick=overlap=40",
    "adeclick=method=x",
    "adeclick=arorder=30",
    "adeclick=hsize=500",
    "adeclip=burst=1",
    "adeclip=hsize=50",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(wav, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies afftdn afftfilt firequalizer surround aeval and atempo" {
  let mono_raw = Array::makei(1200, i => (i * 137 % 2000) - 1000)
  let mono = encode_wav(1, 16000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let mono_specs = [
    "afftdn",
    "afftdn=nr=12:nf=-50:nt=white:tn=1:om=o:ad=0.5:fo=1:nl=min:bm=1.25:sn=none:gs=5",
    "afftfilt",
    "afftfilt=real=re:imag=im:win_size=1024:win_func=hann:overlap=0.5",
    "afftfilt=real=re*0.5:imag=im*0.5",
    "firequalizer",
    "firequalizer=gain=1:wfunc=hann:scale=linlog:delay=0.01:accuracy=5:multi=0",
    "firequalizer=gain=1-f/16000:wfunc=blackman:scale=loglog:fft2=1:min_phase=1",
    "aeval=exprs=val(0)",
    "aeval=exprs=val(0)*0.5",
    "atempo=2",
    "atempo=0.5",
    "atempo=tempo=1.5",
    "afftfilt=win_size=1024,firequalizer=gain=1,atempo=1.5",
  ]
  for spec in mono_specs {
    let (info, out) = filter_wav(mono, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), 1, msg=spec)
  }
  let (tempo_info, _) = filter_wav(mono, "atempo=2") catch {
    error => fail("atempo=2: \{error}")
  }
  let tempo_frames = awf_test_int(tempo_info, "frames")
  assert_true(tempo_frames > 0 && tempo_frames < 1200, msg="atempo=2 frames")
  let stereo_raw = Array::makei(2400, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 16000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let stereo_cases : Array[(String, Int)] = [
    ("surround", 6),
    (
      "surround=chl_out=stereo:lfe=0:smooth=0.1:angle=90:focus=0:lfe_mode=sub:level_in=1:level_out=1",
      2,
    ),
    (
      "surround=chl_out=5.1:win_size=1024:win_func=blackman:overlap=0.5:allx=0.5:ally=0.5",
      6,
    ),
    ("aeval=exprs=val(0)|val(1)", 2),
    (
      "aeval=exprs=val(0)|val(1)|val(0)|val(1)|val(0)|val(1):channel_layout=5.1",
      6,
    ),
    ("aeval=exprs=val(0):channel_layout=mono", 1),
    ("atempo=2", 2),
    ("aeval=exprs=val(0)|val(1),atempo=2", 2),
  ]
  for pair in stereo_cases {
    let (spec, channels) = pair
    let (info, out) = filter_wav(stereo, spec) catch {
      error => fail("\{spec}: \{error}")
    }
    assert_true(out.length() >= 44, msg=spec)
    assert_eq(awf_test_int(info, "bits_per_sample"), 16, msg=spec)
    assert_eq(awf_test_int(info, "channels"), channels, msg=spec)
  }
  let mono_rejects = [
    "afftdn=nr=0",
    "afftdn=nf=-90",
    "afftdn=gs=100",
    "afftdn=nt=x",
    "afftfilt=win_size=8",
    "afftfilt=win_func=x",
    "afftfilt=overlap=2",
    "afftfilt=real=1+",
    "firequalizer=scale=x",
    "firequalizer=delay=1e11",
    "firequalizer=wfunc=x",
    "firequalizer=gain=1+",
    "surround",
    "aeval",
    "aeval=exprs=",
    "aeval=exprs=1+",
    "aeval=exprs=nosuchvar",
    "aeval=exprs=val(0)|val(0):channel_layout=mono",
    "atempo",
    "atempo=0.4",
    "atempo=200",
    "atempo=abc",
  ]
  for spec in mono_rejects {
    let mut rejected = false
    ignore(filter_wav(mono, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  let stereo_rejects = [
    "surround=chl_out=FL+FL",
    "surround=chl_out=unknown",
    "surround=overlap=2",
    "surround=lfe_low=300",
    "surround=lfe_mode=x",
    "surround=angle=400",
    "surround=win_size=1000",
    "surround=win_size=2000",
  ]
  for spec in stereo_rejects {
    let mut rejected = false
    ignore(filter_wav(stereo, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav applies asetnsamples asetrate aresample aformat and loudnorm" {
  let mono_raw = Array::makei(1200, i => (i * 137 % 2000) - 1000)
  let mono = encode_wav(1, 16000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let (info, out) = filter_wav(mono, "asetnsamples=n=512:p=1") catch {
    error => fail("asetnsamples pad: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1536)
  assert_eq(awf_test_int(info, "sample_rate"), 16000)
  let padded = awf_test_samples(out)
  assert_eq(padded[:1200], mono_raw)
  assert_true(padded[1200:].all(v => v == 0))
  let (info, out) = filter_wav(mono, "asetnsamples=n=512:p=0") catch {
    error => fail("asetnsamples no pad: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1200)
  assert_eq(awf_test_samples(out), mono_raw)
  let (info, _) = filter_wav(mono, "asetnsamples=nb_out_samples=500") catch {
    error => fail("asetnsamples nb_out_samples: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1500)
  let (info, out) = filter_wav(mono, "asetrate=32000") catch {
    error => fail("asetrate: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 32000)
  assert_eq(awf_test_int(info, "frames"), 1200)
  assert_eq(awf_test_samples(out), mono_raw)
  let (info, _) = filter_wav(mono, "asetrate=r=8000") catch {
    error => fail("asetrate r: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  let (info, out) = filter_wav(mono, "aresample=8000") catch {
    error => fail("aresample: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  let down_frames = awf_test_int(info, "frames")
  assert_true(down_frames > 0 && down_frames < 1200)
  assert_true(awf_test_samples(out).length() == down_frames)
  let (info, out) = filter_wav(mono, "aresample=sample_rate=32000") catch {
    error => fail("aresample up: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 32000)
  assert_true(awf_test_int(info, "frames") > 1200)
  assert_true(awf_test_samples(out).length() == awf_test_int(info, "frames"))
  let (info, out) = filter_wav(mono, "aresample") catch {
    error => fail("aresample bare: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 16000)
  assert_eq(awf_test_samples(out), mono_raw)
  let (info, out) = filter_wav(mono, "asetrate=32000,aresample=16000") catch {
    error => fail("asetrate resample chain: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 16000)
  assert_true(awf_test_int(info, "frames") < 1200)
  assert_true(awf_test_samples(out).length() == awf_test_int(info, "frames"))
  let (info, _) = filter_wav(mono, "aformat=sample_rates=8000") catch {
    error => fail("aformat rate: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  assert_true(awf_test_int(info, "frames") < 1200)
  let (info, out) = filter_wav(mono, "aformat=sample_fmts=s16|flt") catch {
    error => fail("aformat fmt: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1200)
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "bits_per_sample"), 16)
  let (info, _) = filter_wav(mono, "aformat=sample_fmts=u8") catch {
    error => fail("aformat u8: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1200)
  let (info, _) = filter_wav(mono, "aformat=sample_fmts=dbl") catch {
    error => fail("aformat dbl: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 1200)
  let (info, _) = filter_wav(mono, "aformat=sample_fmts=s32,aresample=8000") catch {
    error => fail("aformat chain: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  let stereo_raw = Array::makei(2400, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 16000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let (info, _) = filter_wav(stereo, "aformat=channel_layouts=mono") catch {
    error => fail("aformat layout: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 1200)
  let (info, _) = filter_wav(mono, "loudnorm") catch {
    error => fail("loudnorm dynamic: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 192000)
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_true(awf_test_int(info, "frames") > 1200)
  let (info, out) = filter_wav(
    mono,
    "loudnorm=linear=1:measured_i=-30:measured_lra=4:measured_tp=-12:measured_thresh=-32:i=-24:tp=-2",
  ) catch {
    error => fail("loudnorm linear: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 16000)
  assert_eq(awf_test_int(info, "frames"), 1200)
  assert_true(awf_test_samples(out) != mono_raw)
  let (info, _) = filter_wav(mono, "loudnorm=linear=0:dual_mono=1") catch {
    error => fail("loudnorm dual mono: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 192000)
  let rejects = [
    "asetnsamples=n=0",
    "asetnsamples=n=abc",
    "asetnsamples=x=1",
    "asetrate",
    "asetrate=0",
    "asetrate=abc",
    "asetrate=foo=16000",
    "aresample=x=1",
    "aresample=sample_rate=abc",
    "aresample=0",
    "aresample=7000",
    "aresample=200000",
    "aformat",
    "aformat=sample_fmts=x",
    "aformat=sample_fmts=s64",
    "aformat=sample_fmts=",
    "aformat=sample_rates=0",
    "aformat=sample_rates=abc",
    "aformat=channel_layouts=bogus",
    "aformat=channel_layouts=",
    "loudnorm=i=-80",
    "loudnorm=i=0",
    "loudnorm=lra=0",
    "loudnorm=tp=1",
    "loudnorm=measured_i=1",
    "loudnorm=measured_lra=100",
    "loudnorm=measured_tp=100",
    "loudnorm=measured_thresh=1",
    "loudnorm=offset=100",
    "loudnorm=linear=x",
    "loudnorm=dual_mono=x",
    "loudnorm=measured_i=-30",
    "loudnorm=x=1",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(mono, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
fn awf_test_field(value : Json, key : String) -> Json raise {
  match value {
    Object(fields) =>
      match fields.get(key) {
        Some(v) => v
        None => fail("missing field \{key}")
      }
    _ => fail("expected JSON object for \{key}")
  }
}

///|
fn awf_test_array(value : Json) -> Array[Json] raise {
  match value {
    Array(items) => items
    _ => fail("expected JSON array")
  }
}

///|
fn awf_test_json_string(value : Json) -> String raise {
  match value {
    String(text) => text
    _ => fail("expected JSON string")
  }
}

///|
fn awf_test_json_number(value : Json) -> Double raise {
  match value {
    Number(number, ..) => number
    _ => fail("expected JSON number")
  }
}

///|
test "filter_wav analysis filters report structured stats and pass PCM through" {
  let mono_raw = Array::makei(1200, i => (i * 137 % 2000) - 1000)
  let mono = encode_wav(1, 16000, 16, awf_test_s16(mono_raw)) catch {
    error => fail(error.to_string())
  }
  let stereo_raw = Array::makei(2400, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 16000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  // volumedetect
  let (info, out) = filter_wav(mono, "volumedetect") catch {
    error => fail("volumedetect: \{error}")
  }
  assert_eq(awf_test_samples(out), mono_raw)
  let analysis = awf_test_array(awf_test_field(info, "analysis"))
  assert_eq(analysis.length(), 1)
  let entry = analysis[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), "volumedetect")
  assert_eq(awf_test_json_number(awf_test_field(entry, "n_samples")), 1200.0)
  assert_true(awf_test_json_number(awf_test_field(entry, "mean_db")) < 0.0)
  assert_true(awf_test_json_number(awf_test_field(entry, "max_db")) <= 0.0)
  assert_true(awf_test_array(awf_test_field(entry, "histogram")).length() > 0)
  // drmeter
  let (info, out) = filter_wav(mono, "drmeter=length=0.01") catch {
    error => fail("drmeter: \{error}")
  }
  assert_eq(awf_test_samples(out), mono_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), "drmeter")
  assert_eq(awf_test_field(entry, "measurable"), true)
  assert_eq(awf_test_array(awf_test_field(entry, "channels")).length(), 1)
  assert_true(awf_test_json_number(awf_test_field(entry, "overall")).is_finite())
  // replaygain
  let (info, out) = filter_wav(stereo, "replaygain") catch {
    error => fail("replaygain: \{error}")
  }
  assert_eq(awf_test_samples(out), stereo_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), "replaygain")
  assert_true(awf_test_json_number(awf_test_field(entry, "track_gain_db")).is_finite())
  assert_true(awf_test_json_number(awf_test_field(entry, "track_peak")) > 0.0)
  let (info, _) = filter_wav(mono, "replaygain") catch {
    error => fail("replaygain mono: \{error}")
  }
  assert_eq(
    awf_test_json_string(awf_test_field(awf_test_array(awf_test_field(info, "analysis"))[0], "filter")),
    "replaygain",
  )
  // ashowinfo
  let (info, out) = filter_wav(mono, "ashowinfo") catch {
    error => fail("ashowinfo: \{error}")
  }
  assert_eq(awf_test_samples(out), mono_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), "ashowinfo")
  assert_eq(awf_test_json_string(awf_test_field(entry, "format")), "s16")
  assert_eq(awf_test_field(entry, "planar"), false)
  let frames = awf_test_array(awf_test_field(entry, "frames"))
  assert_eq(frames.length(), 2)
  assert_eq(awf_test_json_number(awf_test_field(frames[0], "nb_samples")), 1024.0)
  assert_eq(awf_test_json_number(awf_test_field(frames[1], "nb_samples")), 176.0)
  assert_eq(
    awf_test_json_string(awf_test_field(frames[0], "checksum")).length(),
    8,
  )
  let (info, _) = filter_wav(mono, "volume=0.5,ashowinfo") catch {
    error => fail("ashowinfo float: \{error}")
  }
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "format")), "flt")
  // astats
  let (info, out) = filter_wav(
    mono,
    "astats=length=0.05:measure_perchannel=Min_level+Peak_level:measure_overall=Number_of_samples",
  ) catch {
    error => fail("astats: \{error}")
  }
  assert_eq(awf_test_samples(out), mono_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), "astats")
  let lines = awf_test_array(awf_test_field(entry, "lines"))
  assert_true(lines.length() >= 4)
  assert_true(
    awf_test_json_string(awf_test_field(lines[0], "text")) == "Channel: 1",
  )
  // aspectralstats
  let (info, out) = filter_wav(
    mono,
    "aspectralstats=win_size=256:overlap=0.5:measure=mean+centroid",
  ) catch {
    error => fail("aspectralstats: \{error}")
  }
  assert_eq(awf_test_samples(out), mono_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(
    awf_test_json_string(awf_test_field(entry, "filter")),
    "aspectralstats",
  )
  assert_eq(awf_test_json_number(awf_test_field(entry, "win_size")), 256.0)
  assert_eq(awf_test_json_string(awf_test_field(entry, "win_func")), "hann")
  let frames = awf_test_array(awf_test_field(entry, "frames"))
  assert_true(frames.length() > 0)
  let channels = awf_test_array(awf_test_field(frames[0], "channels"))
  assert_eq(channels.length(), 1)
  assert_true(awf_test_json_number(awf_test_field(channels[0], "mean")).is_finite())
  // silencedetect
  let quiet = Array::make(800, 0.0)
  for i in 0..<600 {
    quiet[100 + i] = if i % 2 == 0 { 1000.0 / 32768.0 } else { -1000.0 / 32768.0 }
  }
  let quiet_raw = quiet.map(v => (v * 32768.0).round().to_int())
  let quiet_wav = encode_wav(1, 8000, 16, awf_test_s16(quiet_raw)) catch {
    error => fail(error.to_string())
  }
  let (info, out) = filter_wav(
    quiet_wav,
    "silencedetect=noise=0.01:duration=0.01:mono=0",
  ) catch {
    error => fail("silencedetect: \{error}")
  }
  assert_eq(awf_test_samples(out), quiet_raw)
  let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
  assert_eq(
    awf_test_json_string(awf_test_field(entry, "filter")),
    "silencedetect",
  )
  let intervals = awf_test_array(awf_test_field(entry, "intervals"))
  assert_eq(intervals.length(), 2)
  assert_eq(awf_test_json_number(awf_test_field(intervals[0], "start_sample")), 0.0)
  assert_eq(awf_test_json_number(awf_test_field(intervals[0], "end_sample")), 100.0)
  assert_eq(awf_test_json_number(awf_test_field(intervals[1], "start_sample")), 700.0)
  assert_eq(awf_test_json_number(awf_test_field(intervals[1], "end_sample")), 800.0)
  // rejections
  let rejects = [
    "volumedetect=1",
    "replaygain=1",
    "ashowinfo=1",
    "drmeter=length=0",
    "drmeter=length=11",
    "drmeter=length=abc",
    "drmeter=win=1",
    "astats=foo",
    "astats=metadata=1",
    "astats=reset=2",
    "astats=length=11",
    "astats=measure_perchannel=Nonsense",
    "astats=measure_overall=Min_level+",
    "astats=measure_perchannel=1",
    "aspectralstats=win_size=16",
    "aspectralstats=win_size=1000",
    "aspectralstats=win_func=x",
    "aspectralstats=overlap=2",
    "aspectralstats=measure=y",
    "aspectralstats=measure=mean+",
    "silencedetect=noise=-1",
    "silencedetect=duration=-1",
    "silencedetect=duration=100000",
    "silencedetect=mono=x",
    "silencedetect=foo=1",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(mono, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "filter_wav multi-input filters use sidechain WAVs" {
  let mono_raw = awf_test_s16([8192, 8192, 8192, 8192, 8192, 8192, 8192, 8192])
  let mono = encode_wav(1, 8000, 16, mono_raw) catch {
    error => fail(error.to_string())
  }
  let neg_raw = awf_test_s16([-8192, -8192, -8192, -8192, -8192, -8192, -8192, -8192])
  let neg = encode_wav(1, 8000, 16, neg_raw) catch {
    error => fail(error.to_string())
  }
  // acrossfade joins the main and sidechain inputs with the upstream curves.
  let (info, faded) = filter_wav_with_sidechains(
    mono, "acrossfade=nb_samples=2", [neg],
  ) catch {
    error => fail("acrossfade: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 14)
  assert_eq(awf_test_samples(faded), [
    8192, 8192, 8192, 8192, 8192, 8192, 4096, -4096, -8192, -8192, -8192,
    -8192, -8192, -8192,
  ])
  let (_, by_duration) = filter_wav_with_sidechains(
    mono, "acrossfade=duration=250us", [neg],
  ) catch {
    error => fail("acrossfade duration: \{error}")
  }
  assert_eq(awf_test_samples(by_duration), awf_test_samples(faded))
  // amultiply multiplies the main and sidechain planes sample by sample.
  let half = encode_wav(1, 8000, 16, awf_test_s16([16384, -16384, 16384, 0])) catch {
    error => fail(error.to_string())
  }
  let half_side = encode_wav(1, 8000, 16, awf_test_s16([16384, 16384, -16384, 0])) catch {
    error => fail(error.to_string())
  }
  let (_, multiplied) = filter_wav_with_sidechains(
    half, "amultiply", [half_side],
  ) catch {
    error => fail("amultiply: \{error}")
  }
  assert_eq(awf_test_samples(multiplied), [8192, -8192, -8192, 0])
  // sidechaincompress and sidechaingate take their detector from the sidechain.
  let (info, compressed) = filter_wav_with_sidechains(
    half,
    "sidechaincompress=threshold=0.25:ratio=2:attack=0.01:release=0.01:detection=peak:knee=1:level_sc=2",
    [half_side],
  ) catch {
    error => fail("sidechaincompress: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_true(awf_test_samples(compressed) != awf_test_samples(half))
  let (_, gated) = filter_wav_with_sidechains(
    half, "sidechaingate=range=0.0625:threshold=0.5:attack=0.01:release=0.01:detection=peak:knee=1",
    [half_side],
  ) catch {
    error => fail("sidechaingate: \{error}")
  }
  assert_eq(awf_test_samples(gated).length(), 4)
  // amerge and join combine the main file and the sidechain files.
  let stereo = encode_wav(2, 8000, 16, awf_test_s16([1000, -1000, 2000, -2000])) catch {
    error => fail(error.to_string())
  }
  let mono4 = encode_wav(1, 8000, 16, awf_test_s16([3000, 4000])) catch {
    error => fail(error.to_string())
  }
  let (info, merged) = filter_wav_with_sidechains(
    stereo, "amerge=inputs=2", [mono4],
  ) catch {
    error => fail("amerge: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 3)
  assert_eq(awf_test_int(info, "frames"), 2)
  assert_eq(awf_test_samples(merged), [1000, -1000, 3000, 2000, -2000, 4000])
  let mono2 = encode_wav(1, 8000, 16, awf_test_s16([1000, 2000])) catch {
    error => fail(error.to_string())
  }
  let mono2b = encode_wav(1, 8000, 16, awf_test_s16([3000, 4000])) catch {
    error => fail(error.to_string())
  }
  let (info, joined) = filter_wav_with_sidechains(
    mono2, "join=inputs=2:channel_layout=stereo:map=0.0-FL|1.0-FR", [mono2b],
  ) catch {
    error => fail("join: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 2)
  assert_eq(awf_test_samples(joined), [1000, 3000, 2000, 4000])
  // sidechain WAVs resample to the main rate.
  let high_rate = encode_wav(1, 16000, 16, awf_test_s16(Array::make(160, 16384))) catch {
    error => fail(error.to_string())
  }
  let (info, resampled) = filter_wav_with_sidechains(
    half, "sidechaincompress=detection=peak:attack=0.01:threshold=0.25:knee=1",
    [high_rate],
  ) catch {
    error => fail("sidechain resample: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  assert_true(awf_test_int(info, "frames") > 0)
  assert_true(awf_test_samples(resampled).length() > 0)
  // Rejections: missing and surplus sidechains, placement and layout errors.
  let rejects : Array[(String, Array[Bytes])] = [
    ("sidechaincompress", []),
    ("sidechaingate", []),
    ("amultiply", []),
    ("acrossfade", []),
    ("acrossfade=inputs=3", [neg]),
    ("amerge", []),
    ("join", []),
    ("amultiply", [neg, neg]),
    ("volume=0.5", [neg]),
    ("volume=0.5,amerge=inputs=2", [neg]),
    ("acrossfade=inputs=2,sidechaincompress", [neg]),
    ("acrossfade=inputs=2", [stereo]),
    ("amultiply", [stereo]),
    ("amerge=inputs=3", [neg]),
    ("amerge=layout_mode=bogus", [neg]),
    ("join=channel_layout=bogus", [neg]),
    ("join=map=1.0", [neg]),
    ("amultiply=1", [neg]),
    ("acrossfade=overlap=maybe", [neg]),
    ("sidechaincompress=range=0.5", [neg]),
    ("sidechaingate=mix=0.5", [neg]),
  ]
  for item in rejects {
    let (chain, sides) = item
    let mut rejected = false
    ignore(filter_wav_with_sidechains(mono, chain, sides)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=chain)
  }
}
///|
test "filter_wav adaptive, sdr and correlation filters use sidechains" {
  let main_samples : Array[Int] = [
    1000, -2000, 3000, -4000, 5000, -6000, 7000, -8000,
  ]
  let main = encode_wav(1, 8000, 16, awf_test_s16(main_samples)) catch {
    error => fail(error.to_string())
  }
  let side_samples : Array[Int] = [
    2000, -1000, 4000, -3000, 6000, -5000, 8000, -7000,
  ]
  let side = encode_wav(1, 8000, 16, awf_test_s16(side_samples)) catch {
    error => fail(error.to_string())
  }
  // With mu=0 the adaptive filters learn nothing, so Output is the desired
  // sidechain signal. anlms and anlmf also accept positional options.
  let (info, out) = filter_wav_with_sidechains(
    main,
    "anlms=order=4:mu=0:out_mode=o:precision=double",
    [side],
  ) catch {
    error => fail("anlms: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 8)
  assert_eq(awf_test_samples(out), side_samples)
  let (_, positional) = filter_wav_with_sidechains(
    main,
    "anlmf=4:0:0:0:o",
    [side],
  ) catch {
    error => fail("anlmf positional: \{error}")
  }
  assert_eq(awf_test_samples(positional), side_samples)
  let (_, aap_out) = filter_wav_with_sidechains(
    main,
    "aap=4:2:0:0.001:o:precision=double",
    [side],
  ) catch {
    error => fail("aap positional: \{error}")
  }
  assert_eq(awf_test_samples(aap_out), side_samples)
  let (_, arls_input) = filter_wav_with_sidechains(
    main,
    "arls=4:1:2:i:precision=double",
    [side],
  ) catch {
    error => fail("arls positional: \{error}")
  }
  assert_eq(awf_test_samples(arls_input), main_samples)
  let (info, arls_out) = filter_wav_with_sidechains(
    main,
    "arls=order=4",
    [side],
  ) catch {
    error => fail("arls: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 8)
  assert_true(awf_test_samples(arls_out) != main_samples)
  // SDR measurements pass the PCM through unchanged and report one value
  // per compared channel as an analysis entry.
  for filter in ["asdr", "asisdr", "apsnr"] {
    let (info, measured) = filter_wav_with_sidechains(main, filter, [side]) catch {
      error => fail("\{filter}: \{error}")
    }
    assert_eq(awf_test_samples(measured), main_samples)
    let entry = awf_test_array(awf_test_field(info, "analysis"))[0]
    assert_eq(awf_test_json_string(awf_test_field(entry, "filter")), filter)
    let values = awf_test_array(awf_test_field(entry, "values"))
    assert_eq(values.length(), 1)
    assert_true(awf_test_json_number(values[0]).is_finite(), msg=filter)
  }
  // A sidechain at another rate is resampled to the main rate first.
  let high_rate = encode_wav(
    1,
    16000,
    16,
    awf_test_s16(Array::make(16, 4096)),
  ) catch {
    error => fail(error.to_string())
  }
  let (info, measured) = filter_wav_with_sidechains(
    main,
    "asdr",
    [high_rate],
  ) catch {
    error => fail("asdr resample: \{error}")
  }
  assert_eq(awf_test_samples(measured), main_samples)
  assert_eq(
    awf_test_json_string(
      awf_test_field(
        awf_test_array(awf_test_field(info, "analysis"))[0],
        "filter",
      ),
    ),
    "asdr",
  )
  // axcorrelate on two identical ramps produces a correlation near one.
  let ramp_raw = awf_test_s16([0, 1000, 2000, 3000, 4000, 5000, 6000, 7000])
  let ramp = encode_wav(1, 8000, 16, ramp_raw) catch {
    error => fail(error.to_string())
  }
  let (info, correlated) = filter_wav_with_sidechains(
    ramp,
    "axcorrelate=size=4:algo=best",
    [ramp],
  ) catch {
    error => fail("axcorrelate: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 8)
  let samples = awf_test_samples(correlated)
  assert_eq(samples.length(), 8)
  for value in samples {
    assert_true(value > 30000)
  }
  let (info, _) = filter_wav_with_sidechains(
    ramp,
    "axcorrelate=4:1",
    [ramp],
  ) catch {
    error => fail("axcorrelate positional: \{error}")
  }
  assert_eq(awf_test_int(info, "frames"), 8)
  let short = encode_wav(
    1,
    8000,
    16,
    awf_test_s16([1000, -1000, 2000, -2000]),
  ) catch {
    error => fail(error.to_string())
  }
  let bad_specs = [
    "anlms=order=0", "anlms=mu=2.5", "anlms=eps=-1", "anlms=leakage=1.5",
    "anlms=out_mode=x", "anlms=precision=triple", "anlms=orders=4",
    "anlmf=mu=abc", "aap=order=0", "aap=order=40000", "aap=projection=0",
    "aap=projection=257", "aap=mu=1.5", "aap=delta=-0.1", "aap=out_mode=x",
    "aap=precision=triple", "aap=orders=4", "aap=delta=abc", "arls=order=0",
    "arls=order=40000", "arls=lambda=1.5", "arls=delta=-1",
    "arls=delta=40000", "arls=out_mode=x", "arls=precision=triple",
    "arls=orders=4", "arls=lambda=abc", "asdr=1", "asisdr=foo",
    "apsnr=win=1", "axcorrelate=size=1", "axcorrelate=size=131073",
    "axcorrelate=algo=hasty", "axcorrelate=window=4",
    "axcorrelate=algo=3",
  ]
  for spec in bad_specs {
    let mut rejected = false
    ignore(filter_wav_with_sidechains(main, spec, [side])) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  let bad_inputs : Array[(String, Array[Bytes])] = [
    ("anlms", []),
    ("anlmf", []),
    ("aap", []),
    ("arls", []),
    ("asdr", []),
    ("asisdr", []),
    ("apsnr", []),
    ("axcorrelate", []),
    ("anlms", [side, side]),
    ("aap", [side, side]),
    ("asdr", [side, side]),
    ("axcorrelate", [side, side]),
    ("volume=0.5", [side]),
    ("anlms", [short]),
    ("aap", [short]),
    ("arls", [short]),
    ("axcorrelate", [short]),
    ("acrossfade=inputs=2,anlms", [side]),
  ]
  for item in bad_inputs {
    let (chain, sides) = item
    let mut rejected = false
    ignore(filter_wav_with_sidechains(main, chain, sides)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=chain)
  }
}
///|
test "filter_wav afir and headphone use impulse sidechains" {
  let mono_samples : Array[Int] = [
    1000, -2000, 3000, -4000, 5000, -6000, 7000, -8000,
  ]
  let mono = encode_wav(1, 8000, 16, awf_test_s16(mono_samples)) catch {
    error => fail(error.to_string())
  }
  let ir_mono = encode_wav(
    1,
    8000,
    16,
    awf_test_s16([16384, 0, 0, 0]),
  ) catch {
    error => fail(error.to_string())
  }
  // afir with a normalized one-tap impulse and dry=0 passes the input.
  let (info, afir_out) = filter_wav_with_sidechains(
    mono,
    "afir=dry=1:wet=1:irfmt=mono:precision=float",
    [ir_mono],
  ) catch {
    error => fail("afir: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 8)
  let afir_samples = awf_test_samples(afir_out)
  assert_eq(afir_samples.length(), 8)
  for i in 0..<8 {
    let diff = afir_samples[i] - mono_samples[i]
    assert_true(diff >= -1 && diff <= 1, msg="afir impulse")
  }
  let (_, afir_double) = filter_wav_with_sidechains(
    mono,
    "afir=dry=1:wet=1:irfmt=mono:precision=double",
    [ir_mono],
  ) catch {
    error => fail("afir double: \{error}")
  }
  assert_eq(awf_test_samples(afir_double).length(), 8)
  // A mono impulse response spreads over a stereo main input by default.
  let stereo_samples : Array[Int] = [
    1000, 2000, -2000, -4000, 3000, 6000, -4000, -8000,
  ]
  let stereo = encode_wav(2, 8000, 16, awf_test_s16(stereo_samples)) catch {
    error => fail(error.to_string())
  }
  let (info, spread) = filter_wav_with_sidechains(
    stereo,
    "afir=dry=1:wet=1",
    [ir_mono],
  ) catch {
    error => fail("afir spread: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_eq(awf_test_samples(spread).length(), 8)
  let high_ir_samples = Array::make(160, 0)
  high_ir_samples[0] = 16384
  let high_ir = encode_wav(
    1,
    16000,
    16,
    awf_test_s16(high_ir_samples),
  ) catch {
    error => fail(error.to_string())
  }
  let (info, resampled) = filter_wav_with_sidechains(
    mono,
    "afir=dry=1:wet=1:irfmt=mono",
    [high_ir],
  ) catch {
    error => fail("afir resample: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  assert_eq(awf_test_int(info, "frames"), 8)
  assert_eq(awf_test_samples(resampled).length(), 8)
  // headphone: a stereo HRIR stream with a left impulse at half gain.
  let hrir = encode_wav(
    2,
    8000,
    16,
    awf_test_s16([16384, 0, 0, 0, 0, 0, 0, 0]),
  ) catch {
    error => fail(error.to_string())
  }
  let (info, hp) = filter_wav_with_sidechains(
    mono,
    "headphone=map=FC:gain=3:type=time",
    [hrir],
  ) catch {
    error => fail("headphone: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 8)
  let hp_samples = awf_test_samples(hp)
  assert_eq(hp_samples.length(), 16)
  for i in 0..<8 {
    assert_eq(hp_samples[i * 2], mono_samples[i] / 2)
    assert_eq(hp_samples[i * 2 + 1], 0)
  }
  let (_, hp_freq) = filter_wav_with_sidechains(
    mono,
    "headphone=map=FC:gain=3:type=freq",
    [hrir],
  ) catch {
    error => fail("headphone freq: \{error}")
  }
  let freq_samples = awf_test_samples(hp_freq)
  assert_eq(freq_samples.length(), 16)
  for i in 0..<8 {
    let diff = freq_samples[i * 2] - mono_samples[i] / 2
    assert_true(diff >= -1 && diff <= 1, msg="headphone freq")
    assert_eq(freq_samples[i * 2 + 1], 0)
  }
  // Two stereo HRIR streams map FL and FR onto the two output channels.
  let hrir_fl = encode_wav(
    2,
    8000,
    16,
    awf_test_s16([16384, 0, 0, 0, 0, 0, 0, 0]),
  ) catch {
    error => fail(error.to_string())
  }
  let hrir_fr = encode_wav(
    2,
    8000,
    16,
    awf_test_s16([0, 16384, 0, 0, 0, 0, 0, 0]),
  ) catch {
    error => fail(error.to_string())
  }
  let expected : Array[Int] = [
    500, 1000, -1000, -2000, 1500, 3000, -2000, -4000,
  ]
  let (info, hp_stereo) = filter_wav_with_sidechains(
    stereo,
    "headphone=map=FL|FR:gain=6:type=time",
    [hrir_fl, hrir_fr],
  ) catch {
    error => fail("headphone stereo: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_eq(awf_test_samples(hp_stereo), expected)
  // One multichannel HRIR stream packs both stereo pairs in channel order.
  let hrir_multi = encode_wav(
    4,
    8000,
    16,
    awf_test_s16([
      16384, 0, 0, 16384, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
    ]),
  ) catch {
    error => fail(error.to_string())
  }
  let (info, hp_multi) = filter_wav_with_sidechains(
    stereo,
    "headphone=map=FL|FR:gain=6:type=time:hrir=multich",
    [hrir_multi],
  ) catch {
    error => fail("headphone multich: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_eq(awf_test_samples(hp_multi), expected)
  // HRIR streams resample to the main sample rate.
  let hrir_high_samples = Array::make(320, 0)
  hrir_high_samples[0] = 16384
  let hrir_high = encode_wav(
    2,
    16000,
    16,
    awf_test_s16(hrir_high_samples),
  ) catch {
    error => fail(error.to_string())
  }
  let (info, hp_resampled) = filter_wav_with_sidechains(
    mono,
    "headphone=map=FC:gain=3:type=time",
    [hrir_high],
  ) catch {
    error => fail("headphone resample: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 8000)
  assert_eq(awf_test_int(info, "channels"), 2)
  assert_eq(awf_test_int(info, "frames"), 8)
  assert_eq(awf_test_samples(hp_resampled).length(), 16)
  let bad_specs = [
    "afir=length=2", "afir=maxir=0", "afir=minp=0", "afir=maxp=4",
    "afir=precision=triple", "afir=nbirs=2", "afir=ir=1",
    "afir=irload=x", "afir=irfmt=x", "afir=irlink=x", "afir=response=x",
    "afir=size=", "afir=gtype=5", "afir=unknown=1", "headphone",
    "headphone=map=FC:gain=50", "headphone=map=FC:lfe=-30",
    "headphone=map=FC:type=x", "headphone=map=FC:size=1000",
    "headphone=map=FC:hrir=x", "headphone=map=FC:foo=1",
  ]
  for spec in bad_specs {
    let mut rejected = false
    ignore(filter_wav_with_sidechains(mono, spec, [hrir])) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  let bad_inputs : Array[(String, Array[Bytes])] = [
    ("afir", []),
    ("headphone=map=FC", []),
    ("afir", [ir_mono, ir_mono]),
    ("headphone=map=FC", [hrir, hrir]),
    ("headphone=map=FL|FR", [hrir_fl]),
    ("headphone=map=FL|FR", [hrir_fl, hrir_fr, hrir_fl]),
    ("afir=irfmt=mono", [hrir]),
    ("afir,headphone=map=FC", [hrir]),
    ("anlms,headphone=map=FC", [hrir]),
    ("headphone=map=FC,anlms", [hrir]),
    ("headphone=map=FC,acrossfade=inputs=2", [hrir]),
    ("amerge=inputs=2,headphone=map=FC", [hrir]),
    ("headphone=map=FC,amerge=inputs=2", [hrir]),
  ]
  for item in bad_inputs {
    let (chain, sides) = item
    let mut rejected = false
    ignore(filter_wav_with_sidechains(mono, chain, sides)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=chain)
  }
  let mut rejected = false
  ignore(
    filter_wav_with_sidechains(
      stereo,
      "headphone=map=FL|FR:hrir=multich",
      [hrir],
    ),
  ) catch {
    _ => rejected = true
  }
  assert_true(rejected, msg="headphone multich channel count")
}
///|
test "filter_wav channelsplit and acrossover return named outputs" {
  let stereo_samples : Array[Int] = [
    1000, 2000, -3000, -4000, 5000, 6000, -7000, -8000,
  ]
  let stereo = encode_wav(2, 8000, 16, awf_test_s16(stereo_samples)) catch {
    error => fail(error.to_string())
  }
  let (info, outputs) = filter_wav_multi(stereo, "channelsplit", []) catch {
    error => fail("channelsplit: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 4)
  let names = awf_test_array(awf_test_field(info, "outputs"))
  assert_eq(
    names.map(name => awf_test_json_string(name)),
    ["FL", "FR"],
  )
  assert_eq(outputs.length(), 2)
  let (fl_name, fl_bytes) = outputs[0]
  let (fr_name, fr_bytes) = outputs[1]
  assert_eq(fl_name, "FL")
  assert_eq(fr_name, "FR")
  assert_eq(awf_test_samples(fl_bytes), [1000, -3000, 5000, -7000])
  assert_eq(awf_test_samples(fr_bytes), [2000, -4000, 6000, -8000])
  // A requested subset keeps one named output and remaps the layout first.
  let (info, subset) = filter_wav_multi(
    stereo,
    "channelsplit=channel_layout=stereo:channels=FL",
    [],
  ) catch {
    error => fail("channelsplit subset: \{error}")
  }
  assert_eq(awf_test_array(awf_test_field(info, "outputs")).length(), 1)
  assert_eq(subset.length(), 1)
  assert_eq(subset[0].0, "FL")
  assert_eq(awf_test_samples(subset[0].1), [1000, -3000, 5000, -7000])
  let (info, mono_out) = filter_wav_multi(
    stereo,
    "channelsplit=channel_layout=mono:channels=FC",
    [],
  ) catch {
    error => fail("channelsplit mono: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 4)
  assert_eq(
    awf_test_array(awf_test_field(info, "outputs")).length(),
    1,
  )
  assert_eq(mono_out[0].0, "FC")
  assert_eq(awf_test_samples(mono_out[0].1).length(), 4)
  // acrossover returns one stream per band with numbered names.
  let vector_samples : Array[Int] = [
    23574, -31705, -6884, 10902, -24804, 11618, -25137, -9555,
  ]
  let mono = encode_wav(1, 8000, 16, awf_test_s16(vector_samples)) catch {
    error => fail(error.to_string())
  }
  let (info, bands) = filter_wav_multi(
    mono,
    "acrossover=split=500|1200:order=4th:gain=0.5|-6dB:level=0.8:precision=double",
    [],
  ) catch {
    error => fail("acrossover: \{error}")
  }
  assert_eq(awf_test_int(info, "channels"), 1)
  assert_eq(awf_test_int(info, "frames"), 8)
  let band_names = awf_test_array(awf_test_field(info, "outputs"))
  assert_eq(
    band_names.map(name => awf_test_json_string(name)),
    ["0", "1", "2"],
  )
  assert_eq(bands.length(), 3)
  for i in 0..<3 {
    assert_eq(bands[i].0, i.to_string())
    let samples = awf_test_samples(bands[i].1)
    assert_eq(samples.length(), 8)
    if i == 0 {
      assert_eq(samples[0], 2)
    } else if i == 1 {
      assert_eq(samples[0], 93)
    } else {
      assert_eq(samples[0], 2757)
    }
  }
  // A chain may put filters before a multi-output last filter.
  let (_, processed) = filter_wav_multi(
    mono,
    "volume=0.5,acrossover=split=500:order=2nd:precision=float",
    [],
  ) catch {
    error => fail("acrossover after volume: \{error}")
  }
  assert_eq(processed.length(), 2)
  let rejects = [
    ("channelsplit", "channelsplit,volume=0.5"),
    ("channelsplit", "acrossover,volume=0.5"),
    ("channelsplit", "channelsplit=channels=FL+FL"),
    ("channelsplit", "channelsplit=channels=FC"),
    ("channelsplit", "channelsplit=channel_layout=bogus"),
    ("channelsplit", "channelsplit=channels=bogus"),
    ("channelsplit", "channelsplit=foo=1"),
    ("mono", "acrossover=split=1200|500"),
    ("mono", "acrossover=split=0"),
    ("mono", "acrossover=split=x"),
    ("mono", "acrossover=gain=x"),
    ("mono", "acrossover=order=10"),
    ("mono", "acrossover=precision=triple"),
    ("mono", "acrossover=level=2"),
    ("mono", "acrossover=foo=1"),
  ]
  for item in rejects {
    let (kind, chain) = item
    let input = if kind == "channelsplit" { stereo } else { mono }
    let mut rejected = false
    ignore(filter_wav_multi(input, chain, [])) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=chain)
  }
  // The single-output wrapper refuses multi-output chains.
  let mut rejected = false
  ignore(filter_wav(stereo, "channelsplit")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}

///|
test "filter_wav arnndn reads a model sidechain and resamples to 48 kHz" {
  let model = arnndn_test_model_text(false)
  let model_bytes = @utf8.encode(model)
  let source_samples = Array::makei(480, i => {
    (((i * 7 + 3) % 17) - 8) * 1000
  })
  let source = encode_wav(1, 8000, 16, awf_test_s16(source_samples)) catch {
    error => fail(error.to_string())
  }
  let (info, outputs) = filter_wav_multi(
    source,
    "arnndn=mix=0",
    [model_bytes],
  ) catch {
    error => fail("arnndn: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 48000)
  assert_eq(awf_test_int(info, "channels"), 1)
  let frames = awf_test_int(info, "frames")
  assert_true(frames > 480)
  assert_eq(outputs.length(), 1)
  assert_eq(outputs[0].0, "")
  let out = awf_test_samples(outputs[0].1)
  assert_eq(out.length(), frames)
  for i in 0..<480 {
    assert_eq(out[i], 0)
  }
  let mut nonzero = false
  for i in 480..<out.length() {
    if out[i] != 0 {
      nonzero = true
    }
  }
  assert_true(nonzero)
  // At 48 kHz no resampling occurs and mix=0 delays the whole 480-sample input.
  let source48 = encode_wav(1, 48000, 16, awf_test_s16(Array::make(480, 1000))) catch {
    error => fail(error.to_string())
  }
  let (info, outputs) = filter_wav_multi(
    source48,
    "arnndn=mix=0",
    [model_bytes],
  ) catch {
    error => fail("arnndn 48k: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 48000)
  assert_eq(awf_test_int(info, "frames"), 480)
  let delayed = awf_test_samples(outputs[0].1)
  for value in delayed {
    assert_eq(value, 0)
  }
  // A normal filter may follow arnndn.
  let (info, _) = filter_wav_multi(
    source48,
    "arnndn=mix=0,volume=0.5",
    [model_bytes],
  ) catch {
    error => fail("arnndn chain: \{error}")
  }
  assert_eq(awf_test_int(info, "sample_rate"), 48000)
  assert_eq(awf_test_int(info, "frames"), 480)
  // Rejections: sidechain model count, bad model text, options and sharing.
  let bad_specs = [
    "arnndn=model=foo:mix=0", "arnndn=mix=1.5", "arnndn=mix=abc",
    "arnndn=unknown=1",
  ]
  for spec in bad_specs {
    let mut rejected = false
    ignore(filter_wav_multi(source, spec, [model_bytes])) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
  let bad_inputs : Array[(String, Array[Bytes])] = [
    ("arnndn=mix=0", []),
    ("arnndn=mix=0", [model_bytes, model_bytes]),
    ("arnndn=mix=0", [@utf8.encode("bad")]),
    ("arnndn=mix=0,anlms", [model_bytes]),
    ("anlms,arnndn=mix=0", [model_bytes]),
  ]
  for item in bad_inputs {
    let (chain, sides) = item
    let mut rejected = false
    ignore(filter_wav_multi(source, chain, sides)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=chain)
  }
  let mut rejected = false
  ignore(filter_wav(source, "arnndn=mix=0")) catch {
    _ => rejected = true
  }
  assert_true(rejected)
}

///|
test "apulsator filter chain honors timing selection and range checks" {
  let stereo_raw = Array::makei(128, i => (i * 137 % 2000) - 1000)
  let stereo = encode_wav(2, 48000, 16, awf_test_s16(stereo_raw)) catch {
    error => fail(error.to_string())
  }
  let render = fn(spec : String) -> Array[Int] raise {
    let (_, out) = filter_wav(stereo, spec)
    awf_test_samples(out)
  }
  let hz3 = render("apulsator=timing=hz:hz=3")
  let bpm180 = render("apulsator=timing=bpm:bpm=180:hz=10")
  let bpm180_reordered = render("apulsator=hz=10:timing=bpm:bpm=180")
  let ms333 = render("apulsator=timing=ms:ms=333")
  let ms_override = render(
    "apulsator=timing=ms:ms=100:bpm=300:hz=50",
  )
  let hz10 = render("apulsator=timing=hz:hz=10")
  ignore(hz3)
  assert_eq(bpm180, bpm180_reordered)
  assert_eq(ms_override, hz10)
  assert_true(ms333.length() == 128)
  let ms_round = fn(spec_a : String, spec_b : String) -> Bool raise {
    render(spec_a) == render(spec_b)
  }
  assert_true(ms_round("apulsator=timing=ms:ms=500", "apulsator=timing=ms:ms=500.5"))
  assert_true(ms_round("apulsator=timing=ms:ms=501", "apulsator=timing=ms:ms=500.9"))
  assert_true(ms_round("apulsator=timing=ms:ms=10", "apulsator=timing=ms:ms=10.5"))
  assert_true(ms_round(
    "apulsator=mode=2:timing=1:ms=500",
    "apulsator=mode=square:timing=ms:ms=500",
  ))
  assert_true(ms_round(
    "apulsator=mode=4:offset_l=0.25:offset_r=0.75:amount=0.5",
    "apulsator=mode=sawdown:offset_l=0.25:offset_r=0.75:amount=0.5",
  ))
  let rejects = [
    "apulsator=level_in=0.01",
    "apulsator=level_out=65",
    "apulsator=amount=1.1",
    "apulsator=offset_l=-0.1",
    "apulsator=offset_r=1.1",
    "apulsator=width=2.1",
    "apulsator=timing=bpm:bpm=29",
    "apulsator=timing=bpm:bpm=301",
    "apulsator=timing=ms:ms=9",
    "apulsator=timing=ms:ms=2001",
    "apulsator=timing=ms:ms=9.5",
    "apulsator=timing=hz:hz=0.009",
    "apulsator=timing=hz:hz=100.1",
    "apulsator=timing=x",
    "apulsator=mode=5",
    "apulsator=timing=3",
  ]
  for spec in rejects {
    let mut rejected = false
    ignore(filter_wav(stereo, spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
