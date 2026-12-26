// Pixel geometry from FFmpeg libavfilter/vf_crop.c, vf_hflip.c,
// vf_vflip.c and vf_transpose.c.
// Copyright (c) 2007 Bobby Bingham and Benoit Fouet
// Copyright (c) 2008 Vitor Sessak
// Copyright (c) 2010 Stefano Sabatini
// Licensed under LGPL-2.1-or-later. See COPYING.LGPLv2.1.

///|
/// Layout of tightly packed frame bytes. Planes are stored consecutively.
/// Indexed pixels are followed by the original 1024-byte BGRA palette.
pub(all) enum VideoLayout {
  Packed(Int32)
  PlanarRgb(sample_bytes~ : Int32, alpha~ : Bool)
  PlanarYuv(
    sample_bytes~ : Int32,
    chroma_w_shift~ : Int32,
    chroma_h_shift~ : Int32,
    alpha~ : Bool,
  )
  Indexed
}

///|
/// The four directions of FFmpeg's transpose filter.
pub(all) enum TransposeDirection {
  CounterclockwiseFlip
  Clockwise
  Counterclockwise
  ClockwiseFlip
}

///|
pub(all) enum VideoTransform {
  HorizontalFlip
  VerticalFlip
  Transpose(TransposeDirection)
  Crop(width~ : Int32, height~ : Int32, x~ : Int32, y~ : Int32)
  Negate(VideoNegateOptions)
  Limiter(VideoLimiterOptions)
  LumaKey(VideoLumaKeyOptions)
  Hue(VideoHueOptions)
  Vignette(VideoVignetteOptions)
  ColorBalance(VideoColorBalanceOptions)
  ColorChannelMixer(VideoColorChannelMixerOptions)
  ColorKey(VideoColorKeyOptions)
  DrawBox(VideoDrawBoxOptions)
  DrawGrid(VideoDrawGridOptions)
  EdgeDetect(VideoEdgeDetectOptions)
  Unsharp(VideoUnsharpOptions)
  SwapUv
  ColorLevels(VideoColorLevelsOptions)
  Chromakey(VideoChromakeyOptions)
  Convolution(VideoConvolutionOptions)
  Pad(VideoPadOptions)
  Rotate(VideoRotateOptions)
  Median(VideoMedianOptions)
  Fade(VideoFadeOptions)
  GBlur(VideoGBlurOptions)
  Lut(VideoLutOptions)
  LutRgb(VideoLutOptions)
  LutYuv(VideoLutOptions)
  Curves(VideoCurvesOptions)
  ColorContrast(VideoColorContrastOptions)
  Vibrance(VideoVibranceOptions)
  Colorize(VideoColorizeOptions)
  HueSaturation(VideoHueSaturationOptions)
  ColorTemperature(VideoColorTemperatureOptions)
  SelectiveColor(VideoSelectiveColorOptions)
  ColorCorrect(VideoColorCorrectOptions)
  GradFun(VideoGradFunOptions)
  Deband(VideoDebandOptions)
  ChromaShift(VideoChromaShiftOptions)
  RgbaShift(VideoRgbaShiftOptions)
  Monochrome(VideoMonochromeOptions)
  Pixelize(VideoPixelizeOptions)
  Exposure(VideoExposureOptions)
  Geq(VideoGeqOptions)
  AvgBlur(VideoAvgBlurOptions)
  Cas(VideoCasOptions)
  DBlur(VideoDBlurOptions)
  Scroll(VideoScrollOptions)
  RemoveGrain(VideoRemoveGrainOptions)
  Noise(VideoNoiseOptions)
  Bilateral(VideoBilateralOptions)
  FillBorders(VideoFillBordersOptions)
  LensCorrection(VideoLensCorrectionOptions)
  SwapRect(VideoSwapRectOptions)
  ShufflePlanes(VideoShufflePlanesOptions)
  Guided(VideoGuidedOptions)
  Despill(VideoDespillOptions)
  YaepBlur(VideoYaepBlurOptions)
  HsvKey(VideoHsvKeyOptions)
  HsvHold(VideoHsvKeyOptions)
  ChromaNR(VideoChromaNROptions)
  GrayWorld
  Il(VideoIlOptions)
  Shear(VideoShearOptions)
  MaskFun(VideoMaskFunOptions)
  Epx(VideoEpxOptions)
  BackgroundKey(VideoBackgroundKeyOptions)
  LagFun(VideoLagFunOptions)
  Erosion(VideoNeighborOptions)
  Dilation(VideoNeighborOptions)
  Deflate(VideoNeighborOptions)
  Inflate(VideoNeighborOptions)
  ShufflePixels(VideoShufflePixelsOptions)
  Floodfill(VideoFloodfillOptions)
  Deblock(VideoDeblockOptions)
  Tonemap(VideoToneMapOptions)
  Normalize(VideoNormalizeOptions)
  Nlmeans(VideoNlmeansOptions)
  Xbr(VideoXbrOptions)
  Premultiply(VideoPremultiplyOptions)
  Unpremultiply(VideoPremultiplyOptions)
  PremultiplyDynamic(VideoPremultiplyOptions)
  Prewitt(VideoEdgeOperatorOptions)
  Sobel(VideoEdgeOperatorOptions)
  Roberts(VideoEdgeOperatorOptions)
  Kirsch(VideoEdgeOperatorOptions)
  Scharr(VideoEdgeOperatorOptions)
  Hqx(VideoHqxOptions)
  Field(VideoFieldOptions)
  Tmix(VideoTmixOptions)
  GreyEdge(VideoGreyEdgeOptions)
  CopyFrame
  NullFrame
  DctDnoiz(VideoDctDnoizOptions)
  PseudoColor(VideoPseudoColorOptions)
  FftFilt(VideoFftFiltOptions)
}

///|
pub struct TransformedVideoFrame {
  width : Int32
  height : Int32
  data : Bytes
}

///|
priv suberror VideoGeometryError {
  VideoGeometryError(String)
}

///|
priv struct GeometryPlane {
  x_shift : Int32
  y_shift : Int32
  step : Int32
}

///|
fn video_planes(
  layout : VideoLayout,
) -> Array[GeometryPlane] raise VideoGeometryError {
  let (step, x_shift, y_shift, planar, alpha) = match layout {
    Packed(step) => (step, 0, 0, false, false)
    Indexed => (1, 0, 0, false, false)
    PlanarRgb(sample_bytes~, alpha~) => (sample_bytes, 0, 0, true, alpha)
    PlanarYuv(sample_bytes~, chroma_w_shift~, chroma_h_shift~, alpha~) =>
      (sample_bytes, chroma_w_shift, chroma_h_shift, true, alpha)
  }
  if step < 1 ||
    step > 16 ||
    x_shift < 0 ||
    x_shift > 2 ||
    y_shift < 0 ||
    y_shift > 2 {
    raise VideoGeometryError("Invalid packed or planar frame layout")
  }
  let full = { x_shift: 0, y_shift: 0, step, }
  if !planar {
    [full]
  } else {
    let color = { x_shift, y_shift, step, }
    if alpha {
      [full, color, color, full]
    } else {
      [full, color, color]
    }
  }
}

///|
fn video_plane_extent(extent : Int32, shift : Int32) -> Int32 {
  ((extent - 1) >> shift) + 1
}

///|
fn video_plane_size(
  width : Int32,
  height : Int32,
  plane : GeometryPlane,
) -> Int64 {
  video_plane_extent(width, plane.x_shift).to_int64() *
  video_plane_extent(height, plane.y_shift).to_int64() *
  plane.step.to_int64()
}

///|
/// Apply an ordered chain to a tightly packed frame. Crop uses FFmpeg's
/// default chroma alignment and clamps the origin to the input frame.
/// Transpose accepts packed pixels and planes with equal chroma shifts.
///
/// ```mbt check
/// test {
///   let frame = video_transform(b"\x01\x02\x03", 3, 1, Packed(1), [
///     HorizontalFlip,
///   ]).unwrap()
///   assert_eq(frame.data, b"\x03\x02\x01")
/// }
/// ```
pub fn video_transform(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  transforms : ArrayView[VideoTransform],
) -> Result[TransformedVideoFrame, String] {
  Ok(video_transform_checked(data, width, height, layout, transforms)) catch {
    VideoGeometryError(message) => Err(message)
  }
}

///|
fn video_transform_is_geometry(operation : VideoTransform) -> Bool {
  match operation {
    HorizontalFlip |
    VerticalFlip |
    Transpose(_) |
    Crop(..) |
    CopyFrame |
    NullFrame => true
    _ => false
  }
}

///|
fn video_validate_frame(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
) -> (Array[GeometryPlane], Int32) raise VideoGeometryError {
  if width <= 0 ||
    height <= 0 ||
    width.to_int64() * height.to_int64() > 0x7fffffffL {
    raise VideoGeometryError("Invalid video dimensions")
  }
  let planes = video_planes(layout)
  let indexed = layout is Indexed
  let palette_size = if indexed { 1024 } else { 0 }
  let mut expected = palette_size.to_int64()
  for plane in planes {
    expected += video_plane_size(width, height, plane)
  }
  if expected != data.length().to_int64() {
    raise VideoGeometryError("Video frame size does not match its layout")
  }
  (planes, palette_size)
}

///|
fn video_transform_checked(
  data : Bytes,
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  transforms : ArrayView[VideoTransform],
) -> TransformedVideoFrame raise VideoGeometryError {
  let (planes, palette_size) = video_validate_frame(data, width, height, layout)
  let indexed = layout is Indexed
  let mut frame = { width, height, data, }
  for transform in transforms {
    if !video_transform_is_geometry(transform) {
      raise VideoGeometryError("Pixel video filters need video_filter")
    }
    if transform is Transpose(_) &&
      (indexed || planes.any(plane => plane.x_shift != plane.y_shift)) {
      raise VideoGeometryError(
        "Transpose requires a non-indexed frame with symmetric chroma sampling",
      )
    }
    frame = video_transform_one(frame, planes, palette_size, transform)
  }
  frame
}

///|
fn video_transform_one(
  frame : TransformedVideoFrame,
  planes : Array[GeometryPlane],
  palette_size : Int32,
  operation : VideoTransform,
) -> TransformedVideoFrame raise VideoGeometryError {
  match operation {
    CopyFrame | NullFrame => return frame
    _ => ()
  }
  let (width, height, x, y) = match operation {
    Crop(width~, height~, x~, y~) => {
      let mut hshift = 0
      let mut vshift = 0
      for plane in planes {
        hshift = hshift.max(plane.x_shift)
        vshift = vshift.max(plane.y_shift)
      }
      let width = width & -(1 << hshift)
      let height = height & -(1 << vshift)
      if width <= 0 ||
        height <= 0 ||
        width > frame.width ||
        height > frame.height {
        raise VideoGeometryError(
          "Crop size exceeds the input frame or is empty",
        )
      }
      (
        width,
        height,
        x.max(0).min(frame.width - width) & -(1 << hshift),
        y.max(0).min(frame.height - height) & -(1 << vshift),
      )
    }
    Transpose(_) => (frame.height, frame.width, 0, 0)
    _ => (frame.width, frame.height, 0, 0)
  }
  let mut size = palette_size.to_int64()
  for plane in planes {
    size += video_plane_size(width, height, plane)
  }
  let out = FixedArray::make(size.to_int(), (0 : Byte))
  let mut src = 0
  let mut dst = 0
  for plane in planes {
    let in_width = video_plane_extent(frame.width, plane.x_shift)
    let in_height = video_plane_extent(frame.height, plane.y_shift)
    let out_width = video_plane_extent(width, plane.x_shift)
    let out_height = video_plane_extent(height, plane.y_shift)
    let step = plane.step
    let stride = in_width * step
    let (first, across, down) = match operation {
      Crop(_) =>
        (
          (y >> plane.y_shift) * stride + (x >> plane.x_shift) * step,
          step,
          stride,
        )
      HorizontalFlip => (stride - step, -step, stride)
      VerticalFlip => ((in_height - 1) * stride, step, -stride)
      Transpose(CounterclockwiseFlip) => (0, stride, step)
      Transpose(Clockwise) => ((in_height - 1) * stride, -stride, step)
      Transpose(Counterclockwise) => (stride - step, stride, -step)
      Transpose(ClockwiseFlip) => (in_height * stride - step, -stride, -step)
      _ =>
        raise VideoGeometryError("Unsupported video geometry operation")
    }
    for row in 0..<out_height {
      let start = src + first + row * down
      for col in 0..<out_width {
        let pixel = start + col * across
        for byte in 0..<step {
          out[dst + byte] = frame.data[pixel + byte]
        }
        dst += step
      }
    }
    src += stride * in_height
  }
  for i in 0..<palette_size {
    out[dst + i] = frame.data[src + i]
  }
  { width, height, data: Bytes::from_array(out[:]), }
}
