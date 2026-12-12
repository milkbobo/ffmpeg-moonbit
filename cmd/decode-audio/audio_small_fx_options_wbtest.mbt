// Options adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_crystalizer.c, af_acontrast.c, af_adenorm.c,
// af_aderivative.c, af_earwax.c, af_virtualbass.c,
// af_compensationdelay.c and af_acrusher.c.
// MoonBit CLI adaptation by the project contributors, 2026-12-12.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranties of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "crystalizer parses its options" {
  guard decode_audio_parse_edits("crystalizer=i=-3:c=0")[:]
    is [Crystalizer(mult~, clip~, double_precision~)] else {
    fail("expected crystalizer")
  }
  assert_eq(mult, -3.0)
  assert_false(clip)
  assert_false(double_precision)
}

///|
test "crystalizer keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("crystalizer")[:]
    is [Crystalizer(mult~, clip~, ..)] else {
    fail("expected the default options")
  }
  assert_eq(mult, 2.0)
  assert_true(clip)
}

///|
test "crystalizer parses positional options" {
  guard decode_audio_parse_edits("crystalizer=0.5:1")[:]
    is [Crystalizer(mult~, clip~, ..)] else {
    fail("expected positional crystalizer options")
  }
  assert_eq(mult, 0.5)
  assert_true(clip)
  let out_of_range = try {
    ignore(decode_audio_parse_edits("crystalizer=i=11"))
    false
  } catch {
    _ => true
  }
  assert_true(out_of_range)
}

///|
test "acontrast parses its options" {
  guard decode_audio_parse_edits("acontrast=80")[:]
    is [AContrast(contrast~, double_precision~)] else {
    fail("expected acontrast")
  }
  assert_eq(contrast, 80.0)
  assert_false(double_precision)
}

///|
test "acontrast keeps the FFmpeg default" {
  guard decode_audio_parse_edits("acontrast")[:]
    is [AContrast(contrast~, ..)] else {
    fail("expected the default options")
  }
  assert_eq(contrast, 33.0)
}

///|
test "adenorm parses its options" {
  guard decode_audio_parse_edits("adenorm=level=-100:type=square")[:]
    is [ADenorm(level~, kind~, double_precision~)] else {
    fail("expected adenorm")
  }
  assert_eq(level, -100.0)
  guard kind is Square else {
    fail("expected the square type")
  }
  assert_false(double_precision)
}

///|
test "adenorm keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("adenorm")[:]
    is [ADenorm(level~, kind~, ..)] else {
    fail("expected the default options")
  }
  assert_eq(level, -351.0)
  guard kind is Dc else {
    fail("expected the dc type")
  }
}

///|
test "adenorm parses positional options" {
  guard decode_audio_parse_edits("adenorm=-95:ac")[:]
    is [ADenorm(level~, kind~, ..)] else {
    fail("expected positional adenorm options")
  }
  assert_eq(level, -95.0)
  guard kind is Ac else {
    fail("expected the ac type")
  }
}

///|
test "aderivative and aintegral take no options" {
  guard decode_audio_parse_edits("aderivative")[:] is [ADerivative(None)] else {
    fail("expected aderivative")
  }
  guard decode_audio_parse_edits("aintegral")[:]
    is [AIntegral(double_precision~)] else {
    fail("expected aintegral")
  }
  assert_false(double_precision)
}

///|
test "earwax forces the conversions it negotiates" {
  // The filter negotiates s16 stereo at 44100 Hz only, so the chain
  // resamples and rematrixes ahead of it.
  guard decode_audio_parse_edits("earwax")[:] is [Resample(44100), Remap(_), Earwax] else {
    fail("expected the forced resample and rematrix ahead of earwax")
  }
}

///|
test "virtualbass parses its options and forces stereo" {
  guard decode_audio_parse_edits("virtualbass=cutoff=150:strength=1.5")[:]
    is [Remap(_), VirtualBass(cutoff~, strength~)] else {
    fail("expected the forced rematrix ahead of virtualbass")
  }
  assert_eq(cutoff, 150.0)
  assert_eq(strength, 1.5)
}

///|
test "virtualbass keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("virtualbass")[:]
    is [Remap(_), VirtualBass(cutoff~, strength~)] else {
    fail("expected the default options")
  }
  assert_eq(cutoff, 250.0)
  assert_eq(strength, 3.0)
}

///|
test "virtualbass parses positional options" {
  guard decode_audio_parse_edits("virtualbass=200:2")[:]
    is [Remap(_), VirtualBass(cutoff~, strength~)] else {
    fail("expected positional virtualbass options")
  }
  assert_eq(cutoff, 200.0)
  assert_eq(strength, 2.0)
}

///|
test "compensationdelay parses its options" {
  guard
    decode_audio_parse_edits("compensationdelay=mm=5:cm=34:m=12:dry=0.5:wet=0.5:temp=25")[:]
    is [
      CompensationDelay(
        mm~,
        cm~,
        m~,
        dry~,
        wet~,
        temp~,
      ),
    ] else {
    fail("expected compensationdelay")
  }
  assert_eq(mm, 5)
  assert_eq(cm, 34)
  assert_eq(m, 12)
  assert_eq(dry, 0.5)
  assert_eq(wet, 0.5)
  assert_eq(temp, 25)
}

///|
test "compensationdelay keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("compensationdelay")[:]
    is [
      CompensationDelay(
        mm~,
        cm~,
        m~,
        dry~,
        wet~,
        temp~,
      ),
    ] else {
    fail("expected the default options")
  }
  assert_eq(mm, 0)
  assert_eq(cm, 0)
  assert_eq(m, 0)
  assert_eq(dry, 0.0)
  assert_eq(wet, 1.0)
  assert_eq(temp, 20)
}

///|
test "compensationdelay parses positional options" {
  guard decode_audio_parse_edits("compensationdelay=1:2:3")[:]
    is [
      CompensationDelay(
        mm~,
        cm~,
        m~,
        dry~,
        wet~,
        temp~,
      ),
    ] else {
    fail("expected positional compensationdelay options")
  }
  assert_eq(mm, 1)
  assert_eq(cm, 2)
  assert_eq(m, 3)
  // The dry, wet and temperature defaults survive the positional prefix.
  assert_eq(dry, 0.0)
  assert_eq(wet, 1.0)
  assert_eq(temp, 20)
}

///|
test "acrusher parses its options" {
  guard
    decode_audio_parse_edits(
      "acrusher=level_in=2:level_out=0.5:bits=6:mix=1:mode=log:dc=2:aa=0.3:samples=3:lfo=1:lforange=40:lforate=0.5",
    )[:]
    is [
      ACrusher(
        level_in~,
        level_out~,
        bits~,
        mix~,
        mode~,
        dc~,
        aa~,
        reduction~,
        lfo~,
        lforange~,
        lforate~,
      ),
    ] else {
    fail("expected acrusher")
  }
  assert_eq(level_in, 2.0)
  assert_eq(level_out, 0.5)
  assert_eq(bits, 6.0)
  assert_eq(mix, 1.0)
  guard mode is Logarithmic else {
    fail("expected the log mode")
  }
  assert_eq(dc, 2.0)
  assert_eq(aa, 0.3)
  assert_eq(reduction, 3.0)
  assert_true(lfo)
  assert_eq(lforange, 40.0)
  assert_eq(lforate, 0.5)
}

///|
test "acrusher keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("acrusher")[:]
    is [
      ACrusher(
        level_in~,
        level_out~,
        bits~,
        mix~,
        mode~,
        dc~,
        aa~,
        reduction~,
        lfo~,
        lforange~,
        lforate~,
      ),
    ] else {
    fail("expected the default options")
  }
  assert_eq(level_in, 1.0)
  assert_eq(level_out, 1.0)
  assert_eq(bits, 8.0)
  assert_eq(mix, 0.5)
  guard mode is Linear else {
    fail("expected the lin mode")
  }
  assert_eq(dc, 1.0)
  assert_eq(aa, 0.5)
  assert_eq(reduction, 1.0)
  assert_false(lfo)
  assert_eq(lforange, 20.0)
  assert_eq(lforate, 0.3)
}

///|
test "acrusher parses positional options" {
  guard decode_audio_parse_edits("acrusher=1:0.9:4:0.7:log")[:]
    is [
      ACrusher(
        level_in~,
        level_out~,
        bits~,
        mix~,
        mode~,
        dc~,
        aa~,
        reduction~,
        lfo~,
        lforange~,
        lforate~,
      ),
    ] else {
    fail("expected positional acrusher options")
  }
  assert_eq(level_in, 1.0)
  assert_eq(level_out, 0.9)
  assert_eq(bits, 4.0)
  assert_eq(mix, 0.7)
  guard mode is Logarithmic else {
    fail("expected the log mode")
  }
  // The defaults survive the positional prefix.
  assert_eq(dc, 1.0)
  assert_eq(aa, 0.5)
  assert_eq(reduction, 1.0)
  assert_false(lfo)
  assert_eq(lforange, 20.0)
  assert_eq(lforate, 0.3)
}

///|
test "the small filters reject unknown options" {
  let cases = [
    "crystalizer=x=1",
    "acontrast=curve=1",
    "adenorm=type=saw",
    "virtualbass=gain=2",
    "compensationdelay=km=5",
    "acrusher=shaper=1",
  ]
  for options in cases {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "atilt parses its options" {
  guard decode_audio_parse_edits("atilt=slope=-0.5:freq=2000:order=9:level=0.5")[:]
    is [
      ATilt(freq~, slope~, width~, order~, level~, ..),
    ] else {
    fail("expected atilt")
  }
  assert_eq(freq, 2000.0)
  assert_eq(slope, -0.5)
  assert_eq(order, 9)
  assert_eq(level, 0.5)
}

///|
test "atilt keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("atilt")[:]
    is [
      ATilt(freq~, slope~, width~, order~, level~, ..),
    ] else {
    fail("expected the default options")
  }
  assert_eq(freq, 10000.0)
  assert_eq(slope, 0.0)
  assert_eq(width, 1000.0)
  assert_eq(order, 5)
  assert_eq(level, 1.0)
}

///|
test "atilt parses positional options" {
  guard decode_audio_parse_edits("atilt=1500:0.3")[:]
    is [
      ATilt(freq~, slope~, ..),
    ] else {
    fail("expected positional atilt options")
  }
  assert_eq(freq, 1500.0)
  assert_eq(slope, 0.3)
}

///|
test "aemphasis parses its options" {
  guard decode_audio_parse_edits("aemphasis=level_in=2:level_out=0.5:type=emi:mode=production")[:]
    is [
      AEmphasis(level_in~, level_out~, production~, kind~),
    ] else {
    fail("expected aemphasis")
  }
  assert_eq(level_in, 2.0)
  assert_eq(level_out, 0.5)
  assert_true(production)
  guard kind is Emi else {
    fail("expected the emi type")
  }
}

///|
test "aemphasis keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("aemphasis")[:]
    is [
      AEmphasis(level_in~, level_out~, production~, kind~),
    ] else {
    fail("expected the default options")
  }
  assert_eq(level_in, 1.0)
  assert_eq(level_out, 1.0)
  assert_false(production)
  guard kind is Cd else {
    fail("expected the cd type")
  }
}

///|
test "adecorrelate parses its options" {
  guard decode_audio_parse_edits("adecorrelate=stages=4:seed=42")[:]
    is [ADecorrelate(stages~, seed~)] else {
    fail("expected adecorrelate")
  }
  assert_eq(stages, 4)
  assert_eq(seed, 42L)
  guard decode_audio_parse_edits("adecorrelate")[:]
    is [ADecorrelate(stages~, seed~)] else {
    fail("expected the default options")
  }
  assert_eq(stages, 6)
  assert_eq(seed, -1L)
}

///|
test "the supercut family parses its options" {
  guard decode_audio_parse_edits("asupercut=cutoff=22000:order=5")[:]
    is [
      ASuperCut(kind~, cutoff~, order~, level~, qfactor~, ..),
    ] else {
    fail("expected asupercut")
  }
  guard kind is SuperCut else {
    fail("expected the asupercut kind")
  }
  assert_eq(cutoff, 22000.0)
  assert_eq(order, 5)
}

///|
test "asubcut keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("asubcut")[:]
    is [
      ASuperCut(kind~, cutoff~, order~, level~, qfactor~, ..),
    ] else {
    fail("expected asubcut defaults")
  }
  guard kind is SubCut else {
    fail("expected the asubcut kind")
  }
  assert_eq(cutoff, 20.0)
  assert_eq(order, 10)
}

///|
test "asuperpass parses its options" {
  guard decode_audio_parse_edits("asuperpass=centerf=800:order=8:qfactor=2")[:]
    is [
      ASuperCut(kind~, cutoff~, order~, level~, qfactor~, ..),
    ] else {
    fail("expected asuperpass")
  }
  guard kind is SuperPass else {
    fail("expected the asuperpass kind")
  }
  assert_eq(cutoff, 800.0)
  assert_eq(order, 8)
  assert_eq(qfactor, 2.0)
}

///|
test "asuperstop keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("asuperstop")[:]
    is [
      ASuperCut(kind~, cutoff~, order~, level~, qfactor~, ..),
    ] else {
    fail("expected asuperstop defaults")
  }
  guard kind is SuperStop else {
    fail("expected the asuperstop kind")
  }
  assert_eq(cutoff, 1000.0)
  assert_eq(order, 4)
  assert_eq(level, 1.0)
  assert_eq(qfactor, 1.0)
}

///|
test "apulsator parses its options and asks for stereo" {
  guard decode_audio_parse_edits("apulsator=0.5:2:square:amount=0.5:timing=bpm:bpm=120:width=0.5")[:]
    is [
      Remap(@avfilter.AV_CH_LAYOUT_STEREO),
      APulsator(level_in~, level_out~, mode~, amount~, offset_l~, offset_r~, width~, timing~, freq~),
    ] else {
    fail("expected apulsator behind a stereo remap")
  }
  assert_eq(level_in, 0.5)
  assert_eq(level_out, 2.0)
  guard mode is Square else {
    fail("expected the square mode")
  }
  assert_eq(amount, 0.5)
  assert_eq(offset_r, 0.5)
  assert_eq(width, 0.5)
  guard timing is Bpm else {
    fail("expected the bpm timing")
  }
  assert_eq(freq, 2.0)
}

///|
test "apulsator converts milliseconds to hertz" {
  guard decode_audio_parse_edits("apulsator=timing=ms:ms=250")[:]
    is [
      Remap(_),
      APulsator(level_in~, level_out~, mode~, amount~, offset_l~, offset_r~, width~, timing~, freq~),
    ] else {
    fail("expected apulsator")
  }
  guard timing is Ms && mode is Sine else {
    fail("expected the ms timing and the sine mode")
  }
  assert_eq(freq, 4.0)
}

///|
test "asubboost parses its options and its channel layout" {
  guard decode_audio_parse_edits("asubboost=boost=6:channels=stereo:delay=50")[:]
    is [
      ASubBoost(dry~, wet~, boost~, decay~, feedback~, cutoff~, slope~, delay~, channels~),
    ] else {
    fail("expected asubboost")
  }
  assert_eq(boost, 6.0)
  assert_eq(channels, 0x3U)
  assert_eq(delay, 50.0)
  assert_eq(feedback, 0.9)
}

///|
test "asubboost keeps every channel by default" {
  guard decode_audio_parse_edits("asubboost")[:]
    is [
      ASubBoost(dry~, wet~, boost~, decay~, feedback~, cutoff~, slope~, delay~, channels~),
    ] else {
    fail("expected asubboost defaults")
  }
  assert_eq(channels, 0U)
  assert_eq(slope, 0.5)
}

///|
test "aexciter parses its options" {
  guard decode_audio_parse_edits("aexciter=1:2:0.4:drive=4:blend=-2:listen=1")[:]
    is [
      AExciter(level_in~, level_out~, amount~, drive~, blend~, freq~, ceil~, listen~),
    ] else {
    fail("expected aexciter")
  }
  assert_eq(level_out, 2.0)
  assert_eq(amount, 0.4)
  assert_eq(drive, 4.0)
  assert_eq(blend, -2.0)
  assert_true(listen)
  assert_eq(freq, 7500.0)
  assert_eq(ceil, 9999.0)
}

///|
test "afreqshift and aphaseshift parse their options" {
  guard decode_audio_parse_edits("afreqshift=1000:level=0.5:order=12")[:]
    is [AFreqShift(shift~, level~, order~, phase_only~, ..)] else {
    fail("expected afreqshift")
  }
  assert_eq(shift, 1000.0)
  assert_eq(level, 0.5)
  assert_eq(order, 12)
  assert_false(phase_only)
  guard decode_audio_parse_edits("aphaseshift=shift=-0.25")[:]
    is [AFreqShift(shift~, order~, phase_only~, ..)] else {
    fail("expected aphaseshift")
  }
  assert_eq(shift, -0.25)
  assert_eq(order, 8)
  assert_true(phase_only)
}

///|
test "the modulator filters reject out of range options" {
  for options in [
      "apulsator=mode=noise", "apulsator=hz=200", "asubboost=channels=nope",
      "asubboost=boost=0.5", "aexciter=drive=0.05", "afreqshift=order=17",
      "aphaseshift=shift=2",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "adynamicsmooth parses its options" {
  guard decode_audio_parse_edits("adynamicsmooth=20:1000")[:]
    is [ADynamicsSmooth(sensitivity~, basefreq~)] else {
    fail("expected adynamicsmooth")
  }
  assert_eq(sensitivity, 20.0)
  assert_eq(basefreq, 1000.0)
}

///|
test "adynamicequalizer parses its options" {
  guard decode_audio_parse_edits(
      "adynamicequalizer=0.05:2000:2:3000:0.5:10:100:4:6:12:boostabove:peak:highshelf:on:double")[:]
    is [
      ADynEq(
        threshold~,
        dfrequency~,
        dqfactor~,
        tfrequency~,
        tqfactor~,
        attack~,
        release~,
        ratio~,
        makeup~,
        range~,
        mode~,
        dftype~,
        tftype~,
        detection~,
        precision~,
      ),
    ] else {
    fail("expected adynamicequalizer")
  }
  assert_eq(threshold, 0.05)
  assert_eq(dfrequency, 2000.0)
  assert_eq(dqfactor, 2.0)
  assert_eq(tfrequency, 3000.0)
  assert_eq(tqfactor, 0.5)
  assert_eq(attack, 10.0)
  assert_eq(release, 100.0)
  assert_eq(ratio, 4.0)
  assert_eq(makeup, 6.0)
  assert_eq(range, 12.0)
  guard mode is BoostAbove && detection is On else {
    fail("expected the boostabove mode and the on detection")
  }
  assert_eq(dftype, 3)
  assert_eq(tftype, 2)
  guard precision is Some(Double) else {
    fail("expected the double precision")
  }
}

///|
test "adynamicequalizer keeps the FFmpeg defaults" {
  guard decode_audio_parse_edits("adynamicequalizer")[:]
    is [
      ADynEq(range~, attack~, release~, dftype~, tftype~, mode~, detection~, precision~),
    ] else {
    fail("expected adynamicequalizer defaults")
  }
  guard mode is CutBelow && detection is Off && precision is None else {
    fail("expected cutbelow, off and the auto precision")
  }
  assert_eq(dftype, 0)
  assert_eq(tftype, 0)
  assert_eq(attack, 20.0)
  assert_eq(release, 200.0)
  assert_eq(range, 50.0)
}

///|
test "the dynamics filters reject out of range options" {
  for options in [
      "adynamicsmooth=basefreq=1", "adynamicequalizer=mode=nope",
      "adynamicequalizer=dftype=nope", "adynamicequalizer=tftype=nope",
      "adynamicequalizer=auto=nope", "adynamicequalizer=precision=s16",
      "adynamicequalizer=ratio=40", "adynamicequalizer=attack=0.001",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "mcompand parses its band arguments" {
  guard decode_audio_parse_edits("mcompand=0.005;0.1;0.02;0.2 6 -47/-40;-34/-34 1000 0.01 -40|0;0.025 6 -38/-31;-0/-25 0")[:]
    is [MCompand(bands)] else {
    fail("expected mcompand")
  }
  assert_eq(bands.length(), 2)
  let low = bands[0]
  assert_eq(low.attacks, [0.005, 0.02])
  assert_eq(low.decays, [0.1, 0.2])
  assert_eq(low.points[1], (-34.0, -34.0))
  assert_eq(low.curve, 6.0)
  assert_eq(low.topfreq, 1000.0)
  assert_eq(low.delay, 0.01)
  guard low.volume is Some(-40.0) else {
    fail("expected the initial volume")
  }
  let high = bands[1]
  assert_eq(high.decays, [0.025])
  assert_eq(high.topfreq, 0.0)
  guard high.volume is None else {
    fail("expected no initial volume")
  }
}

///|
test "mcompand keeps the FFmpeg default bands" {
  guard decode_audio_parse_edits("mcompand")[:] is [MCompand(bands)] else {
    fail("expected the default mcompand")
  }
  assert_eq(bands.length(), 5)
  assert_eq(bands[0].attacks, [0.005])
  assert_eq(bands[0].points.length(), 3)
  assert_eq(bands[0].topfreq, 100.0)
  assert_eq(bands[4].topfreq, 22000.0)
}

///|
test "mcompand rejects malformed band arguments" {
  for options in [
      "mcompand=0.005;0.1;0.02 6 -47/-40 0", "mcompand=0.005;0.1 6 -47/-40",
      "mcompand=0.005;0.1 6 -47-40 0", "mcompand=0.005;0.1 6 -47/x 0",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "anlms and anlmf parse their options" {
  guard decode_audio_parse_edits("anlms=order=64:mu=0.5:eps=0.25:leakage=0.1:out_mode=n:precision=double")[:]
    is [ANLMS(order~, mu~, eps~, leakage~, output~, fourth~)] else {
    fail("expected anlms")
  }
  assert_eq(order, 64)
  assert_eq(mu, 0.5)
  assert_eq(eps, 0.25)
  assert_eq(leakage, 0.1)
  assert_true(output is Noise)
  assert_false(fourth)
  guard decode_audio_parse_edits("anlmf")[:] is [ANLMS(order~, mu~, eps~, leakage~, output~, fourth~)]
  else {
    fail("expected anlmf")
  }
  assert_eq(order, 256)
  assert_eq(mu, 0.75)
  assert_eq(eps, 1.0)
  assert_eq(leakage, 0.0)
  assert_true(output is Output)
  assert_true(fourth)
}

///|
test "anlms rejects malformed options" {
  for options in [
      "anlms=order=0", "anlms=mu=2.5", "anlms=eps=-1", "anlms=leakage=1.5", "anlms=out_mode=x",
      "anlms=precision=triple", "anlms=orders=4", "anlmf=mu=abc",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "aap parses its options" {
  guard decode_audio_parse_edits("aap=order=64:projection=4:mu=0.5:delta=0.05:out_mode=n:precision=double")[:]
    is [AAP(order~, projection~, mu~, delta~, output~, precision~)] else {
    fail("expected aap")
  }
  assert_eq(order, 64)
  assert_eq(projection, 4)
  assert_eq(mu, 0.5)
  assert_eq(delta, 0.05)
  assert_true(output is Noise)
  match precision {
    Some(Double) => ()
    _ => fail("expected double precision")
  }
  guard decode_audio_parse_edits("aap")[:] is [AAP(order~, projection~, mu~, delta~, output~, precision~)]
  else {
    fail("expected defaults")
  }
  assert_eq(order, 16)
  assert_eq(projection, 2)
  assert_eq(mu, 0.0001)
  assert_eq(delta, 0.001)
  assert_true(output is Output)
  assert_true(precision is None)
  // The reference fills positional options in declaration order.
  guard decode_audio_parse_edits("aap=8:2:0.5")[:] is [AAP(order~, projection~, mu~, ..)]
  else {
    fail("expected positional options")
  }
  assert_eq(order, 8)
  assert_eq(projection, 2)
  assert_eq(mu, 0.5)
  guard decode_audio_parse_edits("aap=precision=float")[:] is [AAP(precision~, ..)] else {
    fail("expected float precision")
  }
  match precision {
    Some(Float) => ()
    _ => fail("expected float precision")
  }
}

///|
test "aap rejects malformed options" {
  for options in [
      "aap=order=0", "aap=order=40000", "aap=projection=0", "aap=projection=257",
      "aap=mu=1.5", "aap=delta=-0.1", "aap=out_mode=x", "aap=precision=triple",
      "aap=orders=4", "aap=delta=abc",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}

///|
test "arls parses its options" {
  guard decode_audio_parse_edits("arls=order=64:lambda=0.5:delta=10:out_mode=n:precision=double")[:]
    is [ARLS(order~, lambda~, delta~, output~, precision~)] else {
    fail("expected arls")
  }
  assert_eq(order, 64)
  assert_eq(lambda, 0.5)
  assert_eq(delta, 10.0)
  assert_true(output is Noise)
  match precision {
    Some(Double) => ()
    _ => fail("expected double precision")
  }
  guard decode_audio_parse_edits("arls")[:] is [ARLS(order~, lambda~, delta~, output~, precision~)]
  else {
    fail("expected defaults")
  }
  assert_eq(order, 16)
  assert_eq(lambda, 1.0)
  assert_eq(delta, 2.0)
  assert_true(output is Output)
  assert_true(precision is None)
  // The reference fills positional options in declaration order.
  guard decode_audio_parse_edits("arls=8:0.5")[:] is [ARLS(order~, lambda~, ..)] else {
    fail("expected positional options")
  }
  assert_eq(order, 8)
  assert_eq(lambda, 0.5)
  guard decode_audio_parse_edits("arls=precision=float")[:] is [ARLS(precision~, ..)] else {
    fail("expected float precision")
  }
  match precision {
    Some(Float) => ()
    _ => fail("expected float precision")
  }
}

///|
test "arls rejects malformed options" {
  for options in [
      "arls=order=0", "arls=order=40000", "arls=lambda=1.5", "arls=delta=-1",
      "arls=delta=40000", "arls=out_mode=x", "arls=precision=triple",
      "arls=orders=4", "arls=lambda=abc",
    ] {
    let invalid = try {
      ignore(decode_audio_parse_edits(options))
      false
    } catch {
      _ => true
    }
    assert_true(invalid, msg=options)
  }
}
