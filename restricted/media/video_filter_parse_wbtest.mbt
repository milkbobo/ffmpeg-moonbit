///|
test "extract-frame video filter chain parses geometry and pixel filters" {
  let filters = extract_parse_filters(
    "crop=320:240:0:0,hflip,transpose=clock,negate=components=r+g:negate_alpha=1,limiter=40:200:3,lumakey=0.5:0.1:0.2,hue=90:2",
  )
  match filters[:] {
    [
      Crop(width~, height~, x~, y~),
      HorizontalFlip,
      Transpose(Clockwise),
      Negate(negate),
      Limiter(limiter),
      LumaKey(lumakey),
      Hue(hue),
    ] => {
      assert_eq([width, height, x, y], [320, 240, 0, 0])
      assert_eq(negate.components, 0x03)
      assert_true(negate.negate_alpha)
      assert_eq([limiter.min, limiter.max, limiter.planes], [40, 200, 3])
      assert_eq([lumakey.threshold, lumakey.tolerance, lumakey.softness], [
        0.5,
        0.1,
        0.2,
      ])
      assert_eq(hue.hue_deg, Some("90"))
      assert_eq(hue.saturation, Some("2"))
      assert_eq(hue.hue_rad, None)
      assert_eq(hue.brightness, None)
    }
    _ => fail("unexpected video filter chain")
  }
  match extract_parse_filters("negate,limiter,lumakey,hue")[:] {
    [Negate(a), Limiter(b), LumaKey(c), Hue(d)] => {
      assert_eq(a.components, 0x77)
      assert_false(a.negate_alpha)
      assert_eq([b.min, b.max, b.planes], [0, 65535, 15])
      assert_eq([c.threshold, c.tolerance, c.softness], [0.0, 0.01, 0.0])
      assert_eq(d.hue_deg, None)
      assert_eq(d.hue_rad, None)
      assert_eq(d.saturation, None)
      assert_eq(d.brightness, None)
    }
    _ => fail("unexpected default video filter chain")
  }
  match extract_parse_filters("hue=b=1:H=0.5")[:] {
    [Hue(hue)] => {
      assert_eq(hue.brightness, Some("1"))
      assert_eq(hue.hue_rad, Some("0.5"))
      assert_eq(hue.hue_deg, None)
    }
    _ => fail("unexpected named hue")
  }
  // Escaped commas survive chain splitting for expressions.
  match extract_parse_filters("hue=h=if(gt(t\\,0)\\,30\\,0)")[:] {
    [Hue(hue)] => assert_eq(hue.hue_deg, Some("if(gt(t,0),30,0)"))
    _ => fail("unexpected escaped hue expression")
  }
  assert_true(video_chain_has_pixel_filter(
    extract_parse_filters("crop=2:2:0:0,hflip,negate"),
  ))
  assert_false(video_chain_has_pixel_filter(
    extract_parse_filters("crop=2:2:0:0,hflip,transpose=clock"),
  ))
}

///|
test "extract-frame video filter options reject malformed values" {
  for
    spec in [
      "hflip=1", "vflip=x", "negate=components=", "negate=components=q",
      "negate=components=r:extra", "negate=negate_alpha=maybe",
      "negate=unknown=1", "limiter=min=10:max=5", "limiter=planes=16",
      "limiter=min=-1", "limiter=unknown=1", "lumakey=threshold=2",
      "lumakey=tolerance=-0.1", "lumakey=softness=1.5", "lumakey=x=1",
      "hue=h=bad(", "hue=h=90:H=1", "hue=s=1:unknown=2",
      "transpose=bad", "crop=1:2", "bogus",
      "vignette=mode=2", "vignette=angle=bad(", "vignette=aspect=1/0",
      "vignette=aspect=-1", "vignette=dither=maybe", "vignette=unknown=1",
      "colorbalance=rs=2", "colorbalance=unknown=1",
      "colorchannelmixer=rr=3", "colorchannelmixer=zz=1",
      "colorkey=color=notacolor", "colorkey=color=random",
      "colorkey=similarity=0.001", "colorkey=blend=-1", "colorkey=extra=1",
     "drawbox=x=bad(", "drawbox=color=nope", "drawbox=color=random",
     "drawbox=unknown=1", "drawbox=1:2:3:4:red:1:extra",
     "drawgrid=x=bad(", "drawgrid=color=nope", "drawgrid=unknown=1",
     "drawgrid=1:2:3:4:red:1:extra",
     "edgedetect=high=2", "edgedetect=low=-0.1", "edgedetect=mode=x",
     "edgedetect=unknown=1", "edgedetect=0.3:0.1:wires:colormix",
     "unsharp=lx=4", "unsharp=ly=64", "unsharp=cx=2", "unsharp=cy=4",
     "unsharp=la=6", "unsharp=ca=-3", "unsharp=opencl=1",
     "unsharp=unknown=1", "unsharp=lx=3.5", "unsharp=3:3:1:3:3:0:0:1",
     "swapuv=1",
     "colorlevels=rimin=2", "colorlevels=rimin=-2",
     "colorlevels=romin=-0.1", "colorlevels=aomax=1.5",
     "colorlevels=unknown=1",
     "colorlevels=0:0:0:0:1:1:1:1:0:0:0:0:1:1:1:1:2",
     "chromakey=color=nope", "chromakey=color=random",
     "chromakey=similarity=0.001", "chromakey=similarity=1.1",
     "chromakey=blend=-0.1", "chromakey=blend=1.1",
     "chromakey=yuv=maybe", "chromakey=unknown=1",
     "chromakey=red:0.1:0.2:1:extra",
     "convolution=0m=1 2 3", "convolution=0m=1 1 1 1 1 1 1 1 1 9",
     "convolution=0rdiv=-1", "convolution=0bias=-0.5",
     "convolution=0rdiv=1e20", "convolution=0rdiv=nan",
     "convolution=unknown=1",
     "convolution=4m=1 1 1 1 1 1 1 1 1",
    ] {
    let mut rejected = false
    ignore(extract_parse_filters(spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}

///|
test "extract-frame parses vignette, colorbalance, colorchannelmixer and colorkey" {
  match extract_parse_filters(
    "vignette,colorbalance,colorchannelmixer,colorkey",
  )[:] {
    [Vignette(vignette), ColorBalance(balance), ColorChannelMixer(mixer), ColorKey(key)] => {
      assert_eq(vignette.angle, "PI/5")
      assert_eq(vignette.x0, "w/2")
      assert_eq(vignette.y0, "h/2")
      assert_false(vignette.backward)
      assert_false(vignette.eval_frame)
      assert_true(vignette.dither)
      assert_eq(vignette.aspect, 1.0)
      assert_eq([
        balance.rs, balance.gs, balance.bs, balance.rm, balance.gm, balance.bm,
        balance.rh, balance.gh, balance.bh,
      ], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])
      assert_eq([
        mixer.rr, mixer.rg, mixer.rb, mixer.ra, mixer.gr, mixer.gg, mixer.gb,
        mixer.ga, mixer.br, mixer.bg, mixer.bb, mixer.ba, mixer.ar, mixer.ag,
        mixer.ab, mixer.aa,
      ], [
        1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0,
        0.0, 1.0,
      ])
      assert_eq([key.red, key.green, key.blue], [0, 0, 0])
      assert_eq([key.similarity, key.blend], [0.01, 0.0])
    }
    _ => fail("unexpected default filter chain")
  }
  match extract_parse_filters(
    "vignette=a=PI/4:x0=w/3:y0=h/3:mode=backward:eval=frame:dither=0:aspect=16/9,colorbalance=rs=0.5:bh=-0.25,colorchannelmixer=rr=1.2:ra=0.1:aa=0.5,colorkey=color=#336699@0.5:similarity=0.2:blend=0.1",
  )[:] {
    [Vignette(vignette), ColorBalance(balance), ColorChannelMixer(mixer), ColorKey(key)] => {
      assert_eq(vignette.angle, "PI/4")
      assert_eq(vignette.x0, "w/3")
      assert_eq(vignette.y0, "h/3")
      assert_true(vignette.backward)
      assert_true(vignette.eval_frame)
      assert_false(vignette.dither)
      assert_true(vignette.aspect == 16.0 / 9.0)
      assert_eq([balance.rs, balance.bh], [0.5, -0.25])
      assert_eq([mixer.rr, mixer.ra, mixer.aa], [1.2, 0.1, 0.5])
      assert_eq([key.red, key.green, key.blue], [51, 102, 153])
      assert_eq([key.similarity, key.blend], [0.2, 0.1])
    }
    _ => fail("unexpected configured filter chain")
  }
  assert_true(video_chain_has_pixel_filter(extract_parse_filters("vignette")))
  assert_true(video_chain_has_pixel_filter(extract_parse_filters("colorbalance")))
  assert_true(
    video_chain_has_pixel_filter(extract_parse_filters("colorchannelmixer")),
  )
  assert_true(video_chain_has_pixel_filter(extract_parse_filters("colorkey")))
}

///|
test "video color parser: names, hex, alpha and rejection" {
  let (r, g, b, a) = video_parse_color("AliceBlue")
  assert_eq([r, g, b, a], [240, 248, 255, 255])
  let (r, g, b, a) = video_parse_color("DarkOrange")
  assert_eq([r, g, b, a], [255, 140, 0, 255])
  let (r, g, b, a) = video_parse_color("0x11223344")
  assert_eq([r, g, b, a], [17, 34, 51, 68])
  let (r, g, b, a) = video_parse_color("red@0.5")
  assert_eq([r, g, b, a], [255, 0, 0, 127])
  let (r, g, b, a) = video_parse_color("brown@0x80")
  assert_eq([r, g, b, a], [165, 42, 42, 128])
  for spec in [
    "", "#abc", "0x12345", "#zzzzzz", "no-such-color", "red@1.5",
    "red@0x100", "red@0x", "red@", "random", "bikeshed", "red@nan",
  ] {
    let mut rejected = false
    ignore(video_parse_color(spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
///|
test "extract-frame parses drawbox, drawgrid, edgedetect and unsharp" {
  match extract_parse_filters("drawbox")[:] {
    [DrawBox(box)] => {
      assert_eq([box.x, box.y, box.width, box.height], ["0", "0", "0", "0"])
      assert_eq(box.color, "black")
      assert_eq(box.thickness, "3")
    }
    _ => fail("unexpected drawbox defaults")
  }
  match extract_parse_filters("drawgrid")[:] {
    [DrawGrid(grid)] => {
      assert_eq([grid.x, grid.y, grid.width, grid.height], ["0", "0", "0", "0"])
      assert_eq(grid.color, "black")
      assert_eq(grid.thickness, "1")
    }
    _ => fail("unexpected drawgrid defaults")
  }
  match extract_parse_filters("edgedetect")[:] {
    [EdgeDetect(edge)] => {
      assert_true(edge.high == 50.0 / 255.0)
      assert_true(edge.low == 20.0 / 255.0)
      assert_false(edge.colormix)
    }
    _ => fail("unexpected edgedetect defaults")
  }
  match extract_parse_filters("unsharp")[:] {
    [Unsharp(sharp)] => {
      assert_eq([
        sharp.luma_msize_x, sharp.luma_msize_y, sharp.chroma_msize_x,
        sharp.chroma_msize_y,
      ], [5, 5, 5, 5])
      assert_eq([sharp.luma_amount, sharp.chroma_amount], [1.0, 0.0])
    }
    _ => fail("unexpected unsharp defaults")
  }
  match extract_parse_filters(
    "drawbox=1:2:3:4:red:2,drawgrid=x=-1:y=2:width=4:height=3:c=invert:t=2",
  )[:] {
    [DrawBox(box), DrawGrid(grid)] => {
      assert_eq([box.x, box.y, box.width, box.height], ["1", "2", "3", "4"])
      assert_eq(box.color, "red")
      assert_eq(box.thickness, "2")
      assert_eq([grid.x, grid.y, grid.width, grid.height], ["-1", "2", "4", "3"])
      assert_eq(grid.color, "invert")
      assert_eq(grid.thickness, "2")
    }
    _ => fail("unexpected draw chain")
  }
  match extract_parse_filters(
    "edgedetect=high=0.3:low=0.1:mode=colormix,edgedetect=mode=wires,edgedetect=mode=1",
  )[:] {
    [EdgeDetect(first), EdgeDetect(second), EdgeDetect(third)] => {
      assert_true(first.high == 0.3)
      assert_true(first.low == 0.1)
      assert_true(first.colormix)
      assert_false(second.colormix)
      assert_true(third.colormix)
    }
    _ => fail("unexpected edgedetect chain")
  }
  match extract_parse_filters(
    "unsharp=lx=7:ly=5:la=2.5:cx=3:cy=3:ca=-0.5",
  )[:] {
    [Unsharp(sharp)] => {
      assert_eq([
        sharp.luma_msize_x, sharp.luma_msize_y, sharp.chroma_msize_x,
        sharp.chroma_msize_y,
      ], [7, 5, 3, 3])
      assert_true(sharp.luma_amount == 2.5)
      assert_true(sharp.chroma_amount == -0.5)
    }
    _ => fail("unexpected unsharp options")
  }
  for name in ["drawbox", "drawgrid", "edgedetect", "unsharp"] {
    assert_true(video_chain_has_pixel_filter(extract_parse_filters(name)), msg=name)
  }
}
///|
test "extract-frame parses swapuv, colorlevels, chromakey and convolution" {
  match extract_parse_filters("swapuv")[:] {
    [SwapUv] => ()
    _ => fail("unexpected swapuv")
  }
  match extract_parse_filters("colorlevels")[:] {
    [ColorLevels(levels)] => {
      assert_eq([
        levels.rimin, levels.gimin, levels.bimin, levels.aimin,
        levels.rimax, levels.gimax, levels.bimax, levels.aimax,
      ], [0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0])
      assert_eq([
        levels.romin, levels.gomin, levels.bomin, levels.aomin,
        levels.romax, levels.gomax, levels.bomax, levels.aomax,
      ], [0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0, 1.0])
    }
    _ => fail("unexpected colorlevels defaults")
  }
  match extract_parse_filters(
    "colorlevels=0.1:0.2:0.3:0.4:0.9:0.8:0.7:0.6:0.05:0.06:0.07:0.08:0.95:0.94:0.93:0.92",
  )[:] {
    [ColorLevels(levels)] => {
      assert_eq([
        levels.rimin, levels.gimin, levels.bimin, levels.aimin,
      ], [0.1, 0.2, 0.3, 0.4])
      assert_eq([
        levels.rimax, levels.gimax, levels.bimax, levels.aimax,
      ], [0.9, 0.8, 0.7, 0.6])
      assert_eq([
        levels.romin, levels.gomin, levels.bomin, levels.aomin,
      ], [0.05, 0.06, 0.07, 0.08])
      assert_eq([
        levels.romax, levels.gomax, levels.bomax, levels.aomax,
      ], [0.95, 0.94, 0.93, 0.92])
    }
    _ => fail("unexpected positional colorlevels")
  }
  match extract_parse_filters("chromakey")[:] {
    [Chromakey(key)] => {
      assert_eq([key.red, key.green, key.blue], [0, 0, 0])
      assert_eq([key.similarity, key.blend], [0.01, 0.0])
      assert_false(key.yuv)
    }
    _ => fail("unexpected chromakey defaults")
  }
  match extract_parse_filters(
    "chromakey=color=0x336699:similarity=0.2:blend=0.1:yuv=1",
  )[:] {
    [Chromakey(key)] => {
      assert_eq([key.red, key.green, key.blue], [51, 102, 153])
      assert_eq([key.similarity, key.blend], [0.2, 0.1])
      assert_true(key.yuv)
    }
    _ => fail("unexpected configured chromakey")
  }
  match extract_parse_filters("convolution")[:] {
    [Convolution(options)] => {
      assert_eq(options.matrix0, "0 0 0 0 1 0 0 0 0")
      assert_eq(options.matrix3, "0 0 0 0 1 0 0 0 0")
      assert_eq([
        options.rdiv0, options.rdiv1, options.rdiv2, options.rdiv3,
      ], [1.0, 1.0, 1.0, 1.0])
      assert_eq([
        options.bias0, options.bias1, options.bias2, options.bias3,
      ], [0.0, 0.0, 0.0, 0.0])
    }
    _ => fail("unexpected convolution defaults")
  }
  match extract_parse_filters(
    "convolution=0m=0 -1 0 -1 5 -1 0 -1 0:1rdiv=2.5:2bias=1.5",
  )[:] {
    [Convolution(options)] => {
      assert_eq(options.matrix0, "0 -1 0 -1 5 -1 0 -1 0")
      assert_eq(options.matrix1, "0 0 0 0 1 0 0 0 0")
      assert_eq([options.rdiv0, options.rdiv1], [1.0, 2.5])
      assert_eq([options.bias1, options.bias2], [0.0, 1.5])
    }
    _ => fail("unexpected configured convolution")
  }
  for name in ["swapuv", "colorlevels", "chromakey", "convolution"] {
    assert_true(video_chain_has_pixel_filter(extract_parse_filters(name)), msg=name)
  }
}
