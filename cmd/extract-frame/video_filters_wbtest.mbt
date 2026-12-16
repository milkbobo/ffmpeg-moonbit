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
  assert_true(extract_has_pixel_filter(
    extract_parse_filters("crop=2:2:0:0,hflip,negate"),
  ))
  assert_false(extract_has_pixel_filter(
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
    ] {
    let mut rejected = false
    ignore(extract_parse_filters(spec)) catch {
      _ => rejected = true
    }
    assert_true(rejected, msg=spec)
  }
}
