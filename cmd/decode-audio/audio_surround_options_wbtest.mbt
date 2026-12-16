// Options tests adapted from FFmpeg n9.0.3 (D:/project/FFmpeg),
// libavfilter/af_surround.c, for the CLI's surround parsing.
// Copyright (c) 2017 Paul B Mahol
// MoonBit CLI adaptation by the project contributors, 2026-12-15.
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.
// Distributed WITHOUT ANY WARRANTY, including the implied warranty of
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE.

///|
test "surround defaults and named options parse as upstream" {
  guard decode_audio_parse_edits("surround") is [Surround(options)] else {
    fail("expected surround")
  }
  assert_eq(options.chl_out, 0x3FU)
  assert_eq(options.chl_in, 0x3U)
  assert_eq(options.level_in, 1.0)
  assert_eq(options.level_out, 1.0)
  assert_true(options.lfe)
  assert_eq(options.lfe_low, 128)
  assert_eq(options.lfe_high, 256)
  assert_eq(options.lfe_mode, 0)
  assert_eq(options.smooth, 0.0)
  assert_eq(options.angle, 90.0)
  assert_eq(options.focus, 0.0)
  assert_true(options.f_i.all(value => value == 1.0))
  assert_true(options.f_o.all(value => value == 1.0))
  assert_eq(options.all_x, -1.0)
  assert_eq(options.all_y, -1.0)
  assert_true(options.f_x.all(value => value == 0.5))
  assert_true(options.f_y.all(value => value == 0.5))
  assert_eq(options.win_size, 4096)
  assert_true(options.win_func is WFUNC_HANNING)
  assert_eq(options.overlap, 0.5)
  guard
    decode_audio_parse_edits(
      "surround=chl_out=7.1:chl_in=FL+FR:level_in=0.5:level_out=0.25:lfe=0:lfe_low=64:lfe_high=128:lfe_mode=sub:smooth=0.25:angle=180:focus=-0.5:fc_in=2:fc_out=2:fl_in=3:fl_out=3:fr_in=4:fr_out=4:sl_in=5:sl_out=5:sr_in=6:sr_out=6:bl_in=7:bl_out=7:br_in=8:br_out=8:bc_in=9:bc_out=9:lfe_in=10:lfe_out=10:allx=2:ally=3:fcx=1:flx=2:frx=3:blx=4:brx=5:slx=6:srx=7:bcx=8:fcy=1:fly=2:fry=3:bly=4:bry=5:sly=6:sry=7:bcy=8:win_size=2048:win_func=tukey:overlap=0.75",
    )
    is [Surround(options)] else {
    fail("expected surround")
  }
  assert_eq(options.chl_out, 0x63FU)
  assert_eq(options.chl_in, 0x3U)
  assert_eq(options.level_in, 0.5)
  assert_eq(options.level_out, 0.25)
  assert_false(options.lfe)
  assert_eq(options.lfe_low, 64)
  assert_eq(options.lfe_high, 128)
  assert_eq(options.lfe_mode, 1)
  assert_eq(options.smooth, 0.25)
  assert_eq(options.angle, 180.0)
  assert_eq(options.focus, -0.5)
  assert_eq(options.f_i[2], 2.0)
  assert_eq(options.f_o[2], 2.0)
  assert_eq(options.f_i[0], 3.0)
  assert_eq(options.f_o[0], 3.0)
  assert_eq(options.f_i[1], 4.0)
  assert_eq(options.f_o[1], 4.0)
  assert_eq(options.f_i[7], 5.0)
  assert_eq(options.f_o[7], 5.0)
  assert_eq(options.f_i[8], 6.0)
  assert_eq(options.f_o[8], 6.0)
  assert_eq(options.f_i[4], 7.0)
  assert_eq(options.f_o[4], 7.0)
  assert_eq(options.f_i[5], 8.0)
  assert_eq(options.f_o[5], 8.0)
  assert_eq(options.f_i[6], 9.0)
  assert_eq(options.f_o[6], 9.0)
  assert_eq(options.f_i[3], 10.0)
  assert_eq(options.f_o[3], 10.0)
  assert_eq(options.all_x, 2.0)
  assert_eq(options.all_y, 3.0)
  assert_eq(options.f_x[2], 1.0)
  assert_eq(options.f_x[0], 2.0)
  assert_eq(options.f_x[1], 3.0)
  assert_eq(options.f_x[4], 4.0)
  assert_eq(options.f_x[5], 5.0)
  assert_eq(options.f_x[7], 6.0)
  assert_eq(options.f_x[8], 7.0)
  assert_eq(options.f_x[6], 8.0)
  assert_eq(options.f_y[2], 1.0)
  assert_eq(options.f_y[0], 2.0)
  assert_eq(options.f_y[1], 3.0)
  assert_eq(options.f_y[4], 4.0)
  assert_eq(options.f_y[5], 5.0)
  assert_eq(options.f_y[7], 6.0)
  assert_eq(options.f_y[8], 7.0)
  assert_eq(options.f_y[6], 8.0)
  assert_eq(options.win_size, 2048)
  assert_true(options.win_func is WFUNC_TUKEY)
  assert_eq(options.overlap, 0.75)
  guard
    decode_audio_parse_edits(
      "surround=chl_out=0x63f:chl_in=2c:lfe=off:lfe_mode=add:win_func=14",
    )
    is [Surround(options)] else {
    fail("expected surround")
  }
  assert_eq(options.chl_out, 0x63FU)
  assert_eq(options.chl_in, 0x3U)
  assert_false(options.lfe)
  assert_eq(options.lfe_mode, 0)
  assert_true(options.win_func is WFUNC_TUKEY)
}

///|
test "surround positional arguments fill the upstream order" {
  let values = [
    "7.1", "stereo", "0.5", "0.25", "0", "64", "128", "sub", "0.25", "180",
    "-0.5", "2", "2", "3", "3", "4", "4", "5", "5", "6", "6", "7", "7", "8",
    "8", "9", "9", "10", "10", "2", "3", "1", "2", "3", "4", "5", "6", "7",
    "8", "1", "2", "3", "4", "5", "6", "7", "8", "2048", "tukey", "0.75",
  ]
  guard
    decode_audio_parse_edits("surround=" + values.join(":"))
    is [Surround(options)] else {
    fail("expected surround")
  }
  assert_eq(options.chl_out, 0x63FU)
  assert_eq(options.chl_in, 0x3U)
  assert_eq(options.level_in, 0.5)
  assert_eq(options.level_out, 0.25)
  assert_false(options.lfe)
  assert_eq(options.lfe_low, 64)
  assert_eq(options.lfe_high, 128)
  assert_eq(options.lfe_mode, 1)
  assert_eq(options.smooth, 0.25)
  assert_eq(options.angle, 180.0)
  assert_eq(options.focus, -0.5)
  assert_eq(options.f_i[2], 2.0)
  assert_eq(options.f_i[0], 3.0)
  assert_eq(options.f_i[1], 4.0)
  assert_eq(options.f_i[7], 5.0)
  assert_eq(options.f_i[8], 6.0)
  assert_eq(options.f_i[4], 7.0)
  assert_eq(options.f_i[5], 8.0)
  assert_eq(options.f_i[6], 9.0)
  assert_eq(options.f_i[3], 10.0)
  assert_eq(options.f_o[3], 10.0)
  assert_eq(options.all_x, 2.0)
  assert_eq(options.all_y, 3.0)
  assert_eq(options.f_x[2], 1.0)
  assert_eq(options.f_x[0], 2.0)
  assert_eq(options.f_x[1], 3.0)
  assert_eq(options.f_x[4], 4.0)
  assert_eq(options.f_x[5], 5.0)
  assert_eq(options.f_x[7], 6.0)
  assert_eq(options.f_x[8], 7.0)
  assert_eq(options.f_x[6], 8.0)
  assert_eq(options.f_y[2], 1.0)
  assert_eq(options.f_y[0], 2.0)
  assert_eq(options.f_y[1], 3.0)
  assert_eq(options.f_y[4], 4.0)
  assert_eq(options.f_y[5], 5.0)
  assert_eq(options.f_y[7], 6.0)
  assert_eq(options.f_y[8], 7.0)
  assert_eq(options.f_y[6], 8.0)
  assert_eq(options.win_size, 2048)
  assert_true(options.win_func is WFUNC_TUKEY)
  assert_eq(options.overlap, 0.75)
}

///|
test "surround rejects out-of-range and unknown options" {
  let bad = [
    "surround=chl_out=bogus", "surround=chl_in=FL+FL", "surround=chl_in=0",
    "surround=level_in=-0.1", "surround=level_in=10.1",
    "surround=level_out=-0.1", "surround=level_out=10.1", "surround=lfe=2",
    "surround=lfe_low=-1", "surround=lfe_low=257", "surround=lfe_high=-1",
    "surround=lfe_high=513", "surround=lfe_mode=2", "surround=lfe_mode=maybe",
    "surround=smooth=-0.1", "surround=smooth=1.1", "surround=angle=-1",
    "surround=angle=361", "surround=focus=-1.1", "surround=focus=1.1",
    "surround=fc_in=10.1", "surround=fl_out=-1", "surround=allx=-2",
    "surround=allx=16", "surround=ally=16", "surround=fcx=0.05",
    "surround=flx=16", "surround=fcy=0.05", "surround=win_size=1023",
    "surround=win_size=65537", "surround=win_func=bogus",
    "surround=win_func=21", "surround=overlap=-0.1",
    "surround=overlap=1.1", "surround=bogus=1",
    "surround=1:2:3:4:5:6:7:8:9:10:11:12:13:14:15:16:17:18:19:20:21:22:23:24:25:26:27:28:29:30:31:32:33:34:35:36:37:38:39:40:41:42:43:44:45:46:47:48:49:50:51",
  ]
  for chain in bad {
    let mut rejected = false
    ignore(decode_audio_parse_edits(chain)) catch {
      _ => rejected = true
    }
    if !rejected {
      fail("\{chain} should have been rejected")
    }
  }
}
