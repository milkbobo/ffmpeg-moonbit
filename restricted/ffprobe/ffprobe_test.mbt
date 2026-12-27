// Golden outputs produced by ffprobe 9.0.3 (`fftools/ffprobe.c`) on
// demo/sample.mp4. Regenerate with scratch/ffprobe_ref/gen_test.py,
// which reads the captures kept next to it.

///|
/// Compare a rendered report with ffprobe's output, naming the first line
/// that differs so a golden test fails with a readable message.
fn expect_same(label : String, got : String, want : String) -> Unit raise {
  if got == want {
    return
  }
  let g = got.split("\n").to_array()
  let w = want.split("\n").to_array()
  let n = if g.length() < w.length() { g.length() } else { w.length() }
  for i in 0..<n {
    if g[i] != w[i] {
      fail("\{label}: line \{i}\n  got:      \{g[i]}\n  expected: \{w[i]}")
    }
  }
  fail("\{label}: \{g.length()} lines, ffprobe prints \{w.length()}")
}

fn sample_doc() -> Array[@ffprobe.ProbeNode] {
  let streams = @ffprobe.ProbeNode::new(@ffprobe.Streams)
  let s = streams.sub(@ffprobe.ProbeNode::new(@ffprobe.Stream))
  s.int("index", 0L)
  s.str("codec_name", "h264")
  s.str("codec_long_name", "H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10")
  s.str("profile", "Constrained Baseline")
  s.str("codec_type", "video")
  s.str("codec_tag_string", "avc1")
  s.str("codec_tag", "0x31637661")
  s.str("mime_codec_string", "avc1.42c00a")
  s.int("width", 192L)
  s.int("height", 108L)
  s.int("coded_width", 192L)
  s.int("coded_height", 108L)
  s.int("has_b_frames", 0L)
  s.str("sample_aspect_ratio", "1:1")
  s.str("display_aspect_ratio", "16:9")
  s.str("pix_fmt", "yuv420p")
  s.int("level", 10L)
  s.na("color_range", "unknown")
  s.na("color_space", "unknown")
  s.na("color_transfer", "unknown")
  s.na("color_primaries", "unknown")
  s.str("chroma_location", "left")
  s.str("field_order", "progressive")
  s.str("is_avc", "true")
  s.str("nal_length_size", "4")
  s.str("id", "0x1")
  s.str("r_frame_rate", "8/1")
  s.str("avg_frame_rate", "8/1")
  s.str("time_base", "1/16384")
  s.int("start_pts", 0L)
  s.str("start_time", "0.000000")
  s.int("duration_ts", 65536L)
  s.str("duration", "4.000000")
  s.str("bit_rate", "69740")
  s.na("max_bit_rate", "N/A")
  s.str("bits_per_raw_sample", "8")
  s.str("nb_frames", "32")
  s.na("nb_read_frames", "N/A")
  s.na("nb_read_packets", "N/A")
  s.int("extradata_size", 40L)
  let d = s.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamDisposition))
  d.int("default", 1L)
  d.int("dub", 0L)
  d.int("original", 0L)
  d.int("comment", 0L)
  d.int("lyrics", 0L)
  d.int("karaoke", 0L)
  d.int("forced", 0L)
  d.int("hearing_impaired", 0L)
  d.int("visual_impaired", 0L)
  d.int("clean_effects", 0L)
  d.int("attached_pic", 0L)
  d.int("timed_thumbnails", 0L)
  d.int("non_diegetic", 0L)
  d.int("captions", 0L)
  d.int("descriptions", 0L)
  d.int("metadata", 0L)
  d.int("dependent", 0L)
  d.int("still_image", 0L)
  d.int("multilayer", 0L)
  let t = s.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamTags))
  t.str("language", "und")
  t.str("handler_name", "VideoHandler")
  t.str("encoder", "Lavc61.19.100 libx264")
  let s = streams.sub(@ffprobe.ProbeNode::new(@ffprobe.Stream))
  s.int("index", 1L)
  s.str("codec_name", "aac")
  s.str("codec_long_name", "AAC (Advanced Audio Coding)")
  s.str("profile", "LC")
  s.str("codec_type", "audio")
  s.str("codec_tag_string", "mp4a")
  s.str("codec_tag", "0x6134706d")
  s.str("mime_codec_string", "mp4a.40.2")
  s.str("sample_fmt", "fltp")
  s.str("sample_rate", "44100")
  s.int("channels", 1L)
  s.str("channel_layout", "mono")
  s.int("bits_per_sample", 0L)
  s.int("initial_padding", 1024L)
  s.str("id", "0x2")
  s.str("r_frame_rate", "0/0")
  s.str("avg_frame_rate", "0/0")
  s.str("time_base", "1/44100")
  s.int("start_pts", 0L)
  s.str("start_time", "0.000000")
  s.int("duration_ts", 176400L)
  s.str("duration", "4.000000")
  s.str("bit_rate", "48558")
  s.na("max_bit_rate", "N/A")
  s.na("bits_per_raw_sample", "N/A")
  s.str("nb_frames", "174")
  s.na("nb_read_frames", "N/A")
  s.na("nb_read_packets", "N/A")
  s.int("extradata_size", 5L)
  let d = s.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamDisposition))
  d.int("default", 1L)
  d.int("dub", 0L)
  d.int("original", 0L)
  d.int("comment", 0L)
  d.int("lyrics", 0L)
  d.int("karaoke", 0L)
  d.int("forced", 0L)
  d.int("hearing_impaired", 0L)
  d.int("visual_impaired", 0L)
  d.int("clean_effects", 0L)
  d.int("attached_pic", 0L)
  d.int("timed_thumbnails", 0L)
  d.int("non_diegetic", 0L)
  d.int("captions", 0L)
  d.int("descriptions", 0L)
  d.int("metadata", 0L)
  d.int("dependent", 0L)
  d.int("still_image", 0L)
  d.int("multilayer", 0L)
  let t = s.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamTags))
  t.str("language", "und")
  t.str("handler_name", "SoundHandler")
  let s = streams.sub(@ffprobe.ProbeNode::new(@ffprobe.Stream))
  s.int("index", 2L)
  s.str("codec_name", "mjpeg")
  s.str("codec_long_name", "Motion JPEG")
  s.str("profile", "Baseline")
  s.str("codec_type", "video")
  s.str("codec_tag_string", "[0][0][0][0]")
  s.str("codec_tag", "0x0000")
  s.int("width", 240L)
  s.int("height", 135L)
  s.int("coded_width", 240L)
  s.int("coded_height", 135L)
  s.int("has_b_frames", 0L)
  s.str("sample_aspect_ratio", "1:1")
  s.str("display_aspect_ratio", "16:9")
  s.str("pix_fmt", "yuvj420p")
  s.int("level", -99L)
  s.str("color_range", "pc")
  s.str("color_space", "bt470bg")
  s.na("color_transfer", "unknown")
  s.na("color_primaries", "unknown")
  s.str("chroma_location", "center")
  s.na("field_order", "unknown")
  s.str("id", "0x0")
  s.str("r_frame_rate", "90000/1")
  s.str("avg_frame_rate", "0/0")
  s.str("time_base", "1/90000")
  s.int("start_pts", 0L)
  s.str("start_time", "0.000000")
  s.int("duration_ts", 360000L)
  s.str("duration", "4.000000")
  s.na("bit_rate", "N/A")
  s.na("max_bit_rate", "N/A")
  s.str("bits_per_raw_sample", "8")
  s.na("nb_frames", "N/A")
  s.na("nb_read_frames", "N/A")
  s.na("nb_read_packets", "N/A")
  let d = s.sub(@ffprobe.ProbeNode::new(@ffprobe.StreamDisposition))
  d.int("default", 0L)
  d.int("dub", 0L)
  d.int("original", 0L)
  d.int("comment", 0L)
  d.int("lyrics", 0L)
  d.int("karaoke", 0L)
  d.int("forced", 0L)
  d.int("hearing_impaired", 0L)
  d.int("visual_impaired", 0L)
  d.int("clean_effects", 0L)
  d.int("attached_pic", 1L)
  d.int("timed_thumbnails", 0L)
  d.int("non_diegetic", 0L)
  d.int("captions", 0L)
  d.int("descriptions", 0L)
  d.int("metadata", 0L)
  d.int("dependent", 0L)
  d.int("still_image", 0L)
  d.int("multilayer", 0L)
  let chapters = @ffprobe.ProbeNode::new(@ffprobe.Chapters)
  let format = @ffprobe.ProbeNode::new(@ffprobe.Format)
  format.str("filename", "/work/demo/sample.mp4")
  format.int("nb_streams", 3L)
  format.int("nb_programs", 0L)
  format.int("nb_stream_groups", 0L)
  format.str("format_name", "mov,mp4,m4a,3gp,3g2,mj2")
  format.str("format_long_name", "QuickTime / MOV")
  format.str("start_time", "0.000000")
  format.str("duration", "4.000000")
  format.str("size", "66571")
  format.str("bit_rate", "133142")
  format.int("probe_score", 100L)
  let ft = format.sub(@ffprobe.ProbeNode::new(@ffprobe.FormatTags))
  ft.str("major_brand", "isom")
  ft.str("minor_version", "512")
  ft.str("compatible_brands", "isomiso2avc1mp41")
  ft.str("encoder", "Lavf61.7.100")
  [streams, chapters, format]
}

///|
test "ffprobe formatters match ffprobe 9.0.3 on the full report" {
  let report = sample_doc()
  let selector = @ffprobe.ProbeSelector::new()
  selector.enable(@ffprobe.Streams)
  selector.enable(@ffprobe.Chapters)
  selector.enable(@ffprobe.Format)
  let json_expected = #|{
  #|    "streams": [
  #|        {
  #|            "index": 0,
  #|            "codec_name": "h264",
  #|            "codec_long_name": "H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10",
  #|            "profile": "Constrained Baseline",
  #|            "codec_type": "video",
  #|            "codec_tag_string": "avc1",
  #|            "codec_tag": "0x31637661",
  #|            "mime_codec_string": "avc1.42c00a",
  #|            "width": 192,
  #|            "height": 108,
  #|            "coded_width": 192,
  #|            "coded_height": 108,
  #|            "has_b_frames": 0,
  #|            "sample_aspect_ratio": "1:1",
  #|            "display_aspect_ratio": "16:9",
  #|            "pix_fmt": "yuv420p",
  #|            "level": 10,
  #|            "chroma_location": "left",
  #|            "field_order": "progressive",
  #|            "is_avc": "true",
  #|            "nal_length_size": "4",
  #|            "id": "0x1",
  #|            "r_frame_rate": "8/1",
  #|            "avg_frame_rate": "8/1",
  #|            "time_base": "1/16384",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 65536,
  #|            "duration": "4.000000",
  #|            "bit_rate": "69740",
  #|            "bits_per_raw_sample": "8",
  #|            "nb_frames": "32",
  #|            "extradata_size": 40,
  #|            "disposition": {
  #|                "default": 1,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 0,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            },
  #|            "tags": {
  #|                "language": "und",
  #|                "handler_name": "VideoHandler",
  #|                "encoder": "Lavc61.19.100 libx264"
  #|            }
  #|        },
  #|        {
  #|            "index": 1,
  #|            "codec_name": "aac",
  #|            "codec_long_name": "AAC (Advanced Audio Coding)",
  #|            "profile": "LC",
  #|            "codec_type": "audio",
  #|            "codec_tag_string": "mp4a",
  #|            "codec_tag": "0x6134706d",
  #|            "mime_codec_string": "mp4a.40.2",
  #|            "sample_fmt": "fltp",
  #|            "sample_rate": "44100",
  #|            "channels": 1,
  #|            "channel_layout": "mono",
  #|            "bits_per_sample": 0,
  #|            "initial_padding": 1024,
  #|            "id": "0x2",
  #|            "r_frame_rate": "0/0",
  #|            "avg_frame_rate": "0/0",
  #|            "time_base": "1/44100",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 176400,
  #|            "duration": "4.000000",
  #|            "bit_rate": "48558",
  #|            "nb_frames": "174",
  #|            "extradata_size": 5,
  #|            "disposition": {
  #|                "default": 1,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 0,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            },
  #|            "tags": {
  #|                "language": "und",
  #|                "handler_name": "SoundHandler"
  #|            }
  #|        },
  #|        {
  #|            "index": 2,
  #|            "codec_name": "mjpeg",
  #|            "codec_long_name": "Motion JPEG",
  #|            "profile": "Baseline",
  #|            "codec_type": "video",
  #|            "codec_tag_string": "[0][0][0][0]",
  #|            "codec_tag": "0x0000",
  #|            "width": 240,
  #|            "height": 135,
  #|            "coded_width": 240,
  #|            "coded_height": 135,
  #|            "has_b_frames": 0,
  #|            "sample_aspect_ratio": "1:1",
  #|            "display_aspect_ratio": "16:9",
  #|            "pix_fmt": "yuvj420p",
  #|            "level": -99,
  #|            "color_range": "pc",
  #|            "color_space": "bt470bg",
  #|            "chroma_location": "center",
  #|            "id": "0x0",
  #|            "r_frame_rate": "90000/1",
  #|            "avg_frame_rate": "0/0",
  #|            "time_base": "1/90000",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 360000,
  #|            "duration": "4.000000",
  #|            "bits_per_raw_sample": "8",
  #|            "disposition": {
  #|                "default": 0,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 1,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            }
  #|        }
  #|    ],
  #|    "chapters": [
  #|
  #|    ],
  #|    "format": {
  #|        "filename": "/work/demo/sample.mp4",
  #|        "nb_streams": 3,
  #|        "nb_programs": 0,
  #|        "nb_stream_groups": 0,
  #|        "format_name": "mov,mp4,m4a,3gp,3g2,mj2",
  #|        "format_long_name": "QuickTime / MOV",
  #|        "start_time": "0.000000",
  #|        "duration": "4.000000",
  #|        "size": "66571",
  #|        "bit_rate": "133142",
  #|        "probe_score": 100,
  #|        "tags": {
  #|            "major_brand": "isom",
  #|            "minor_version": "512",
  #|            "compatible_brands": "isomiso2avc1mp41",
  #|            "encoder": "Lavf61.7.100"
  #|        }
  #|    }
  #|}
  #|
  expect_same("json", @ffprobe.probe_render(report, format=@ffprobe.Json, selector~).unwrap(), json_expected)
  let default_expected = #|[STREAM]
  #|index=0
  #|codec_name=h264
  #|codec_long_name=H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10
  #|profile=Constrained Baseline
  #|codec_type=video
  #|codec_tag_string=avc1
  #|codec_tag=0x31637661
  #|mime_codec_string=avc1.42c00a
  #|width=192
  #|height=108
  #|coded_width=192
  #|coded_height=108
  #|has_b_frames=0
  #|sample_aspect_ratio=1:1
  #|display_aspect_ratio=16:9
  #|pix_fmt=yuv420p
  #|level=10
  #|color_range=unknown
  #|color_space=unknown
  #|color_transfer=unknown
  #|color_primaries=unknown
  #|chroma_location=left
  #|field_order=progressive
  #|is_avc=true
  #|nal_length_size=4
  #|id=0x1
  #|r_frame_rate=8/1
  #|avg_frame_rate=8/1
  #|time_base=1/16384
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=65536
  #|duration=4.000000
  #|bit_rate=69740
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=8
  #|nb_frames=32
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|extradata_size=40
  #|DISPOSITION:default=1
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=0
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|TAG:language=und
  #|TAG:handler_name=VideoHandler
  #|TAG:encoder=Lavc61.19.100 libx264
  #|[/STREAM]
  #|[STREAM]
  #|index=1
  #|codec_name=aac
  #|codec_long_name=AAC (Advanced Audio Coding)
  #|profile=LC
  #|codec_type=audio
  #|codec_tag_string=mp4a
  #|codec_tag=0x6134706d
  #|mime_codec_string=mp4a.40.2
  #|sample_fmt=fltp
  #|sample_rate=44100
  #|channels=1
  #|channel_layout=mono
  #|bits_per_sample=0
  #|initial_padding=1024
  #|id=0x2
  #|r_frame_rate=0/0
  #|avg_frame_rate=0/0
  #|time_base=1/44100
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=176400
  #|duration=4.000000
  #|bit_rate=48558
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=N/A
  #|nb_frames=174
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|extradata_size=5
  #|DISPOSITION:default=1
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=0
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|TAG:language=und
  #|TAG:handler_name=SoundHandler
  #|[/STREAM]
  #|[STREAM]
  #|index=2
  #|codec_name=mjpeg
  #|codec_long_name=Motion JPEG
  #|profile=Baseline
  #|codec_type=video
  #|codec_tag_string=[0][0][0][0]
  #|codec_tag=0x0000
  #|width=240
  #|height=135
  #|coded_width=240
  #|coded_height=135
  #|has_b_frames=0
  #|sample_aspect_ratio=1:1
  #|display_aspect_ratio=16:9
  #|pix_fmt=yuvj420p
  #|level=-99
  #|color_range=pc
  #|color_space=bt470bg
  #|color_transfer=unknown
  #|color_primaries=unknown
  #|chroma_location=center
  #|field_order=unknown
  #|id=0x0
  #|r_frame_rate=90000/1
  #|avg_frame_rate=0/0
  #|time_base=1/90000
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=360000
  #|duration=4.000000
  #|bit_rate=N/A
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=8
  #|nb_frames=N/A
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|DISPOSITION:default=0
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=1
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|[/STREAM]
  #|[FORMAT]
  #|filename=/work/demo/sample.mp4
  #|nb_streams=3
  #|nb_programs=0
  #|nb_stream_groups=0
  #|format_name=mov,mp4,m4a,3gp,3g2,mj2
  #|format_long_name=QuickTime / MOV
  #|start_time=0.000000
  #|duration=4.000000
  #|size=66571
  #|bit_rate=133142
  #|probe_score=100
  #|TAG:major_brand=isom
  #|TAG:minor_version=512
  #|TAG:compatible_brands=isomiso2avc1mp41
  #|TAG:encoder=Lavf61.7.100
  #|[/FORMAT]
  #|
  expect_same("default", @ffprobe.probe_render(report, format=@ffprobe.Default, selector~).unwrap(), default_expected)
  let ini_expected = #|# ffprobe output
  #|
  #|[streams.stream.0]
  #|index=0
  #|codec_name=h264
  #|codec_long_name=H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10
  #|profile=Constrained Baseline
  #|codec_type=video
  #|codec_tag_string=avc1
  #|codec_tag=0x31637661
  #|mime_codec_string=avc1.42c00a
  #|width=192
  #|height=108
  #|coded_width=192
  #|coded_height=108
  #|has_b_frames=0
  #|sample_aspect_ratio=1\:1
  #|display_aspect_ratio=16\:9
  #|pix_fmt=yuv420p
  #|level=10
  #|color_range=unknown
  #|color_space=unknown
  #|color_transfer=unknown
  #|color_primaries=unknown
  #|chroma_location=left
  #|field_order=progressive
  #|is_avc=true
  #|nal_length_size=4
  #|id=0x1
  #|r_frame_rate=8/1
  #|avg_frame_rate=8/1
  #|time_base=1/16384
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=65536
  #|duration=4.000000
  #|bit_rate=69740
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=8
  #|nb_frames=32
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|extradata_size=40
  #|
  #|[streams.stream.0.disposition]
  #|default=1
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=0
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|[streams.stream.0.tags]
  #|language=und
  #|handler_name=VideoHandler
  #|encoder=Lavc61.19.100 libx264
  #|
  #|[streams.stream.1]
  #|index=1
  #|codec_name=aac
  #|codec_long_name=AAC (Advanced Audio Coding)
  #|profile=LC
  #|codec_type=audio
  #|codec_tag_string=mp4a
  #|codec_tag=0x6134706d
  #|mime_codec_string=mp4a.40.2
  #|sample_fmt=fltp
  #|sample_rate=44100
  #|channels=1
  #|channel_layout=mono
  #|bits_per_sample=0
  #|initial_padding=1024
  #|id=0x2
  #|r_frame_rate=0/0
  #|avg_frame_rate=0/0
  #|time_base=1/44100
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=176400
  #|duration=4.000000
  #|bit_rate=48558
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=N/A
  #|nb_frames=174
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|extradata_size=5
  #|
  #|[streams.stream.1.disposition]
  #|default=1
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=0
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|[streams.stream.1.tags]
  #|language=und
  #|handler_name=SoundHandler
  #|
  #|[streams.stream.2]
  #|index=2
  #|codec_name=mjpeg
  #|codec_long_name=Motion JPEG
  #|profile=Baseline
  #|codec_type=video
  #|codec_tag_string=[0][0][0][0]
  #|codec_tag=0x0000
  #|width=240
  #|height=135
  #|coded_width=240
  #|coded_height=135
  #|has_b_frames=0
  #|sample_aspect_ratio=1\:1
  #|display_aspect_ratio=16\:9
  #|pix_fmt=yuvj420p
  #|level=-99
  #|color_range=pc
  #|color_space=bt470bg
  #|color_transfer=unknown
  #|color_primaries=unknown
  #|chroma_location=center
  #|field_order=unknown
  #|id=0x0
  #|r_frame_rate=90000/1
  #|avg_frame_rate=0/0
  #|time_base=1/90000
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=360000
  #|duration=4.000000
  #|bit_rate=N/A
  #|max_bit_rate=N/A
  #|bits_per_raw_sample=8
  #|nb_frames=N/A
  #|nb_read_frames=N/A
  #|nb_read_packets=N/A
  #|
  #|[streams.stream.2.disposition]
  #|default=0
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=1
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|
  #|[format]
  #|filename=/work/demo/sample.mp4
  #|nb_streams=3
  #|nb_programs=0
  #|nb_stream_groups=0
  #|format_name=mov,mp4,m4a,3gp,3g2,mj2
  #|format_long_name=QuickTime / MOV
  #|start_time=0.000000
  #|duration=4.000000
  #|size=66571
  #|bit_rate=133142
  #|probe_score=100
  #|
  #|[format.tags]
  #|major_brand=isom
  #|minor_version=512
  #|compatible_brands=isomiso2avc1mp41
  #|encoder=Lavf61.7.100
  #|
  expect_same("ini", @ffprobe.probe_render(report, format=@ffprobe.Ini, selector~).unwrap(), ini_expected)
  let flat_expected = #|streams.stream.0.index=0
  #|streams.stream.0.codec_name="h264"
  #|streams.stream.0.codec_long_name="H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10"
  #|streams.stream.0.profile="Constrained Baseline"
  #|streams.stream.0.codec_type="video"
  #|streams.stream.0.codec_tag_string="avc1"
  #|streams.stream.0.codec_tag="0x31637661"
  #|streams.stream.0.mime_codec_string="avc1.42c00a"
  #|streams.stream.0.width=192
  #|streams.stream.0.height=108
  #|streams.stream.0.coded_width=192
  #|streams.stream.0.coded_height=108
  #|streams.stream.0.has_b_frames=0
  #|streams.stream.0.sample_aspect_ratio="1:1"
  #|streams.stream.0.display_aspect_ratio="16:9"
  #|streams.stream.0.pix_fmt="yuv420p"
  #|streams.stream.0.level=10
  #|streams.stream.0.color_range="unknown"
  #|streams.stream.0.color_space="unknown"
  #|streams.stream.0.color_transfer="unknown"
  #|streams.stream.0.color_primaries="unknown"
  #|streams.stream.0.chroma_location="left"
  #|streams.stream.0.field_order="progressive"
  #|streams.stream.0.is_avc="true"
  #|streams.stream.0.nal_length_size="4"
  #|streams.stream.0.id="0x1"
  #|streams.stream.0.r_frame_rate="8/1"
  #|streams.stream.0.avg_frame_rate="8/1"
  #|streams.stream.0.time_base="1/16384"
  #|streams.stream.0.start_pts=0
  #|streams.stream.0.start_time="0.000000"
  #|streams.stream.0.duration_ts=65536
  #|streams.stream.0.duration="4.000000"
  #|streams.stream.0.bit_rate="69740"
  #|streams.stream.0.max_bit_rate="N/A"
  #|streams.stream.0.bits_per_raw_sample="8"
  #|streams.stream.0.nb_frames="32"
  #|streams.stream.0.nb_read_frames="N/A"
  #|streams.stream.0.nb_read_packets="N/A"
  #|streams.stream.0.extradata_size=40
  #|streams.stream.0.disposition.default=1
  #|streams.stream.0.disposition.dub=0
  #|streams.stream.0.disposition.original=0
  #|streams.stream.0.disposition.comment=0
  #|streams.stream.0.disposition.lyrics=0
  #|streams.stream.0.disposition.karaoke=0
  #|streams.stream.0.disposition.forced=0
  #|streams.stream.0.disposition.hearing_impaired=0
  #|streams.stream.0.disposition.visual_impaired=0
  #|streams.stream.0.disposition.clean_effects=0
  #|streams.stream.0.disposition.attached_pic=0
  #|streams.stream.0.disposition.timed_thumbnails=0
  #|streams.stream.0.disposition.non_diegetic=0
  #|streams.stream.0.disposition.captions=0
  #|streams.stream.0.disposition.descriptions=0
  #|streams.stream.0.disposition.metadata=0
  #|streams.stream.0.disposition.dependent=0
  #|streams.stream.0.disposition.still_image=0
  #|streams.stream.0.disposition.multilayer=0
  #|streams.stream.0.tags.language="und"
  #|streams.stream.0.tags.handler_name="VideoHandler"
  #|streams.stream.0.tags.encoder="Lavc61.19.100 libx264"
  #|streams.stream.1.index=1
  #|streams.stream.1.codec_name="aac"
  #|streams.stream.1.codec_long_name="AAC (Advanced Audio Coding)"
  #|streams.stream.1.profile="LC"
  #|streams.stream.1.codec_type="audio"
  #|streams.stream.1.codec_tag_string="mp4a"
  #|streams.stream.1.codec_tag="0x6134706d"
  #|streams.stream.1.mime_codec_string="mp4a.40.2"
  #|streams.stream.1.sample_fmt="fltp"
  #|streams.stream.1.sample_rate="44100"
  #|streams.stream.1.channels=1
  #|streams.stream.1.channel_layout="mono"
  #|streams.stream.1.bits_per_sample=0
  #|streams.stream.1.initial_padding=1024
  #|streams.stream.1.id="0x2"
  #|streams.stream.1.r_frame_rate="0/0"
  #|streams.stream.1.avg_frame_rate="0/0"
  #|streams.stream.1.time_base="1/44100"
  #|streams.stream.1.start_pts=0
  #|streams.stream.1.start_time="0.000000"
  #|streams.stream.1.duration_ts=176400
  #|streams.stream.1.duration="4.000000"
  #|streams.stream.1.bit_rate="48558"
  #|streams.stream.1.max_bit_rate="N/A"
  #|streams.stream.1.bits_per_raw_sample="N/A"
  #|streams.stream.1.nb_frames="174"
  #|streams.stream.1.nb_read_frames="N/A"
  #|streams.stream.1.nb_read_packets="N/A"
  #|streams.stream.1.extradata_size=5
  #|streams.stream.1.disposition.default=1
  #|streams.stream.1.disposition.dub=0
  #|streams.stream.1.disposition.original=0
  #|streams.stream.1.disposition.comment=0
  #|streams.stream.1.disposition.lyrics=0
  #|streams.stream.1.disposition.karaoke=0
  #|streams.stream.1.disposition.forced=0
  #|streams.stream.1.disposition.hearing_impaired=0
  #|streams.stream.1.disposition.visual_impaired=0
  #|streams.stream.1.disposition.clean_effects=0
  #|streams.stream.1.disposition.attached_pic=0
  #|streams.stream.1.disposition.timed_thumbnails=0
  #|streams.stream.1.disposition.non_diegetic=0
  #|streams.stream.1.disposition.captions=0
  #|streams.stream.1.disposition.descriptions=0
  #|streams.stream.1.disposition.metadata=0
  #|streams.stream.1.disposition.dependent=0
  #|streams.stream.1.disposition.still_image=0
  #|streams.stream.1.disposition.multilayer=0
  #|streams.stream.1.tags.language="und"
  #|streams.stream.1.tags.handler_name="SoundHandler"
  #|streams.stream.2.index=2
  #|streams.stream.2.codec_name="mjpeg"
  #|streams.stream.2.codec_long_name="Motion JPEG"
  #|streams.stream.2.profile="Baseline"
  #|streams.stream.2.codec_type="video"
  #|streams.stream.2.codec_tag_string="[0][0][0][0]"
  #|streams.stream.2.codec_tag="0x0000"
  #|streams.stream.2.width=240
  #|streams.stream.2.height=135
  #|streams.stream.2.coded_width=240
  #|streams.stream.2.coded_height=135
  #|streams.stream.2.has_b_frames=0
  #|streams.stream.2.sample_aspect_ratio="1:1"
  #|streams.stream.2.display_aspect_ratio="16:9"
  #|streams.stream.2.pix_fmt="yuvj420p"
  #|streams.stream.2.level=-99
  #|streams.stream.2.color_range="pc"
  #|streams.stream.2.color_space="bt470bg"
  #|streams.stream.2.color_transfer="unknown"
  #|streams.stream.2.color_primaries="unknown"
  #|streams.stream.2.chroma_location="center"
  #|streams.stream.2.field_order="unknown"
  #|streams.stream.2.id="0x0"
  #|streams.stream.2.r_frame_rate="90000/1"
  #|streams.stream.2.avg_frame_rate="0/0"
  #|streams.stream.2.time_base="1/90000"
  #|streams.stream.2.start_pts=0
  #|streams.stream.2.start_time="0.000000"
  #|streams.stream.2.duration_ts=360000
  #|streams.stream.2.duration="4.000000"
  #|streams.stream.2.bit_rate="N/A"
  #|streams.stream.2.max_bit_rate="N/A"
  #|streams.stream.2.bits_per_raw_sample="8"
  #|streams.stream.2.nb_frames="N/A"
  #|streams.stream.2.nb_read_frames="N/A"
  #|streams.stream.2.nb_read_packets="N/A"
  #|streams.stream.2.disposition.default=0
  #|streams.stream.2.disposition.dub=0
  #|streams.stream.2.disposition.original=0
  #|streams.stream.2.disposition.comment=0
  #|streams.stream.2.disposition.lyrics=0
  #|streams.stream.2.disposition.karaoke=0
  #|streams.stream.2.disposition.forced=0
  #|streams.stream.2.disposition.hearing_impaired=0
  #|streams.stream.2.disposition.visual_impaired=0
  #|streams.stream.2.disposition.clean_effects=0
  #|streams.stream.2.disposition.attached_pic=1
  #|streams.stream.2.disposition.timed_thumbnails=0
  #|streams.stream.2.disposition.non_diegetic=0
  #|streams.stream.2.disposition.captions=0
  #|streams.stream.2.disposition.descriptions=0
  #|streams.stream.2.disposition.metadata=0
  #|streams.stream.2.disposition.dependent=0
  #|streams.stream.2.disposition.still_image=0
  #|streams.stream.2.disposition.multilayer=0
  #|format.filename="/work/demo/sample.mp4"
  #|format.nb_streams=3
  #|format.nb_programs=0
  #|format.nb_stream_groups=0
  #|format.format_name="mov,mp4,m4a,3gp,3g2,mj2"
  #|format.format_long_name="QuickTime / MOV"
  #|format.start_time="0.000000"
  #|format.duration="4.000000"
  #|format.size="66571"
  #|format.bit_rate="133142"
  #|format.probe_score=100
  #|format.tags.major_brand="isom"
  #|format.tags.minor_version="512"
  #|format.tags.compatible_brands="isomiso2avc1mp41"
  #|format.tags.encoder="Lavf61.7.100"
  #|
  expect_same("flat", @ffprobe.probe_render(report, format=@ffprobe.Flat, selector~).unwrap(), flat_expected)
  let csv_expected = #|stream,0,h264,H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10,Constrained Baseline,video,avc1,0x31637661,avc1.42c00a,192,108,192,108,0,1:1,16:9,yuv420p,10,unknown,unknown,unknown,unknown,left,progressive,true,4,0x1,8/1,8/1,1/16384,0,0.000000,65536,4.000000,69740,N/A,8,32,N/A,N/A,40,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,und,VideoHandler,Lavc61.19.100 libx264
  #|stream,1,aac,AAC (Advanced Audio Coding),LC,audio,mp4a,0x6134706d,mp4a.40.2,fltp,44100,1,mono,0,1024,0x2,0/0,0/0,1/44100,0,0.000000,176400,4.000000,48558,N/A,N/A,174,N/A,N/A,5,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,und,SoundHandler
  #|stream,2,mjpeg,Motion JPEG,Baseline,video,[0][0][0][0],0x0000,240,135,240,135,0,1:1,16:9,yuvj420p,-99,pc,bt470bg,unknown,unknown,center,unknown,0x0,90000/1,0/0,1/90000,0,0.000000,360000,4.000000,N/A,N/A,8,N/A,N/A,N/A,0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
  #|format,/work/demo/sample.mp4,3,0,0,"mov,mp4,m4a,3gp,3g2,mj2",QuickTime / MOV,0.000000,4.000000,66571,133142,100,isom,512,isomiso2avc1mp41,Lavf61.7.100
  #|
  expect_same("csv", @ffprobe.probe_render(report, format=@ffprobe.Csv, selector~).unwrap(), csv_expected)
  let compact_expected = #|stream|index=0|codec_name=h264|codec_long_name=H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10|profile=Constrained Baseline|codec_type=video|codec_tag_string=avc1|codec_tag=0x31637661|mime_codec_string=avc1.42c00a|width=192|height=108|coded_width=192|coded_height=108|has_b_frames=0|sample_aspect_ratio=1:1|display_aspect_ratio=16:9|pix_fmt=yuv420p|level=10|color_range=unknown|color_space=unknown|color_transfer=unknown|color_primaries=unknown|chroma_location=left|field_order=progressive|is_avc=true|nal_length_size=4|id=0x1|r_frame_rate=8/1|avg_frame_rate=8/1|time_base=1/16384|start_pts=0|start_time=0.000000|duration_ts=65536|duration=4.000000|bit_rate=69740|max_bit_rate=N/A|bits_per_raw_sample=8|nb_frames=32|nb_read_frames=N/A|nb_read_packets=N/A|extradata_size=40|disposition:default=1|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=0|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0|tag:language=und|tag:handler_name=VideoHandler|tag:encoder=Lavc61.19.100 libx264
  #|stream|index=1|codec_name=aac|codec_long_name=AAC (Advanced Audio Coding)|profile=LC|codec_type=audio|codec_tag_string=mp4a|codec_tag=0x6134706d|mime_codec_string=mp4a.40.2|sample_fmt=fltp|sample_rate=44100|channels=1|channel_layout=mono|bits_per_sample=0|initial_padding=1024|id=0x2|r_frame_rate=0/0|avg_frame_rate=0/0|time_base=1/44100|start_pts=0|start_time=0.000000|duration_ts=176400|duration=4.000000|bit_rate=48558|max_bit_rate=N/A|bits_per_raw_sample=N/A|nb_frames=174|nb_read_frames=N/A|nb_read_packets=N/A|extradata_size=5|disposition:default=1|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=0|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0|tag:language=und|tag:handler_name=SoundHandler
  #|stream|index=2|codec_name=mjpeg|codec_long_name=Motion JPEG|profile=Baseline|codec_type=video|codec_tag_string=[0][0][0][0]|codec_tag=0x0000|width=240|height=135|coded_width=240|coded_height=135|has_b_frames=0|sample_aspect_ratio=1:1|display_aspect_ratio=16:9|pix_fmt=yuvj420p|level=-99|color_range=pc|color_space=bt470bg|color_transfer=unknown|color_primaries=unknown|chroma_location=center|field_order=unknown|id=0x0|r_frame_rate=90000/1|avg_frame_rate=0/0|time_base=1/90000|start_pts=0|start_time=0.000000|duration_ts=360000|duration=4.000000|bit_rate=N/A|max_bit_rate=N/A|bits_per_raw_sample=8|nb_frames=N/A|nb_read_frames=N/A|nb_read_packets=N/A|disposition:default=0|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=1|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0
  #|format|filename=/work/demo/sample.mp4|nb_streams=3|nb_programs=0|nb_stream_groups=0|format_name=mov,mp4,m4a,3gp,3g2,mj2|format_long_name=QuickTime / MOV|start_time=0.000000|duration=4.000000|size=66571|bit_rate=133142|probe_score=100|tag:major_brand=isom|tag:minor_version=512|tag:compatible_brands=isomiso2avc1mp41|tag:encoder=Lavf61.7.100
  #|
  expect_same("compact", @ffprobe.probe_render(report, format=@ffprobe.Compact, selector~).unwrap(), compact_expected)
  let xml_expected = #|<?xml version="1.0" encoding="UTF-8"?>
  #|<ffprobe>
  #|    <streams>
  #|        <stream index="0" codec_name="h264" codec_long_name="H.264 / AVC / MPEG-4 AVC / MPEG-4 part 10" profile="Constrained Baseline" codec_type="video" codec_tag_string="avc1" codec_tag="0x31637661" mime_codec_string="avc1.42c00a" width="192" height="108" coded_width="192" coded_height="108" has_b_frames="0" sample_aspect_ratio="1:1" display_aspect_ratio="16:9" pix_fmt="yuv420p" level="10" chroma_location="left" field_order="progressive" is_avc="true" nal_length_size="4" id="0x1" r_frame_rate="8/1" avg_frame_rate="8/1" time_base="1/16384" start_pts="0" start_time="0.000000" duration_ts="65536" duration="4.000000" bit_rate="69740" bits_per_raw_sample="8" nb_frames="32" extradata_size="40">
  #|            <disposition default="1" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="0" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|            <tags>
  #|                <tag key="language" value="und"/>
  #|                <tag key="handler_name" value="VideoHandler"/>
  #|                <tag key="encoder" value="Lavc61.19.100 libx264"/>
  #|            </tags>
  #|        </stream>
  #|        <stream index="1" codec_name="aac" codec_long_name="AAC (Advanced Audio Coding)" profile="LC" codec_type="audio" codec_tag_string="mp4a" codec_tag="0x6134706d" mime_codec_string="mp4a.40.2" sample_fmt="fltp" sample_rate="44100" channels="1" channel_layout="mono" bits_per_sample="0" initial_padding="1024" id="0x2" r_frame_rate="0/0" avg_frame_rate="0/0" time_base="1/44100" start_pts="0" start_time="0.000000" duration_ts="176400" duration="4.000000" bit_rate="48558" nb_frames="174" extradata_size="5">
  #|            <disposition default="1" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="0" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|            <tags>
  #|                <tag key="language" value="und"/>
  #|                <tag key="handler_name" value="SoundHandler"/>
  #|            </tags>
  #|        </stream>
  #|        <stream index="2" codec_name="mjpeg" codec_long_name="Motion JPEG" profile="Baseline" codec_type="video" codec_tag_string="[0][0][0][0]" codec_tag="0x0000" width="240" height="135" coded_width="240" coded_height="135" has_b_frames="0" sample_aspect_ratio="1:1" display_aspect_ratio="16:9" pix_fmt="yuvj420p" level="-99" color_range="pc" color_space="bt470bg" chroma_location="center" id="0x0" r_frame_rate="90000/1" avg_frame_rate="0/0" time_base="1/90000" start_pts="0" start_time="0.000000" duration_ts="360000" duration="4.000000" bits_per_raw_sample="8">
  #|            <disposition default="0" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="1" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|        </stream>
  #|    </streams>
  #|
  #|    <chapters>
  #|    </chapters>
  #|
  #|    <format filename="/work/demo/sample.mp4" nb_streams="3" nb_programs="0" nb_stream_groups="0" format_name="mov,mp4,m4a,3gp,3g2,mj2" format_long_name="QuickTime / MOV" start_time="0.000000" duration="4.000000" size="66571" bit_rate="133142" probe_score="100">
  #|        <tags>
  #|            <tag key="major_brand" value="isom"/>
  #|            <tag key="minor_version" value="512"/>
  #|            <tag key="compatible_brands" value="isomiso2avc1mp41"/>
  #|            <tag key="encoder" value="Lavf61.7.100"/>
  #|        </tags>
  #|    </format>
  #|</ffprobe>
  #|
  expect_same("xml", @ffprobe.probe_render(report, format=@ffprobe.Xml, selector~).unwrap(), xml_expected)
}

///|
test "ffprobe formatters apply -show_entries like ffprobe 9.0.3" {
  // "stream" also names program streams and stream-group streams, so
  // ffprobe prints the (empty) programs and stream_groups arrays too
  let report = [@ffprobe.ProbeNode::new(@ffprobe.Programs), @ffprobe.ProbeNode::new(@ffprobe.StreamGroups), ..sample_doc()]
  let selector = @ffprobe.ProbeSelector::new()
  selector.show_entries("stream=index,codec_name,profile,codec_tag_string,sample_aspect_ratio,pix_fmt,level,r_frame_rate,time_base,start_pts,start_time,duration_ts,duration,bit_rate,max_bit_rate,nb_frames:stream_disposition:stream_tags=language:format=filename,nb_streams,format_name,size:format_tags=major_brand:chapters").unwrap()
  let json_expected = #|{
  #|    "programs": [
  #|
  #|    ],
  #|    "stream_groups": [
  #|
  #|    ],
  #|    "streams": [
  #|        {
  #|            "index": 0,
  #|            "codec_name": "h264",
  #|            "profile": "Constrained Baseline",
  #|            "codec_tag_string": "avc1",
  #|            "sample_aspect_ratio": "1:1",
  #|            "pix_fmt": "yuv420p",
  #|            "level": 10,
  #|            "r_frame_rate": "8/1",
  #|            "time_base": "1/16384",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 65536,
  #|            "duration": "4.000000",
  #|            "bit_rate": "69740",
  #|            "nb_frames": "32",
  #|            "disposition": {
  #|                "default": 1,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 0,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            },
  #|            "tags": {
  #|                "language": "und"
  #|            }
  #|        },
  #|        {
  #|            "index": 1,
  #|            "codec_name": "aac",
  #|            "profile": "LC",
  #|            "codec_tag_string": "mp4a",
  #|            "r_frame_rate": "0/0",
  #|            "time_base": "1/44100",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 176400,
  #|            "duration": "4.000000",
  #|            "bit_rate": "48558",
  #|            "nb_frames": "174",
  #|            "disposition": {
  #|                "default": 1,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 0,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            },
  #|            "tags": {
  #|                "language": "und"
  #|            }
  #|        },
  #|        {
  #|            "index": 2,
  #|            "codec_name": "mjpeg",
  #|            "profile": "Baseline",
  #|            "codec_tag_string": "[0][0][0][0]",
  #|            "sample_aspect_ratio": "1:1",
  #|            "pix_fmt": "yuvj420p",
  #|            "level": -99,
  #|            "r_frame_rate": "90000/1",
  #|            "time_base": "1/90000",
  #|            "start_pts": 0,
  #|            "start_time": "0.000000",
  #|            "duration_ts": 360000,
  #|            "duration": "4.000000",
  #|            "disposition": {
  #|                "default": 0,
  #|                "dub": 0,
  #|                "original": 0,
  #|                "comment": 0,
  #|                "lyrics": 0,
  #|                "karaoke": 0,
  #|                "forced": 0,
  #|                "hearing_impaired": 0,
  #|                "visual_impaired": 0,
  #|                "clean_effects": 0,
  #|                "attached_pic": 1,
  #|                "timed_thumbnails": 0,
  #|                "non_diegetic": 0,
  #|                "captions": 0,
  #|                "descriptions": 0,
  #|                "metadata": 0,
  #|                "dependent": 0,
  #|                "still_image": 0,
  #|                "multilayer": 0
  #|            }
  #|        }
  #|    ],
  #|    "chapters": [
  #|
  #|    ],
  #|    "format": {
  #|        "filename": "/work/demo/sample.mp4",
  #|        "nb_streams": 3,
  #|        "format_name": "mov,mp4,m4a,3gp,3g2,mj2",
  #|        "size": "66571",
  #|        "tags": {
  #|            "major_brand": "isom"
  #|        }
  #|    }
  #|}
  #|
  expect_same("json", @ffprobe.probe_render(report, format=@ffprobe.Json, selector~).unwrap(), json_expected)
  let default_expected = #|[STREAM]
  #|index=0
  #|codec_name=h264
  #|profile=Constrained Baseline
  #|codec_tag_string=avc1
  #|sample_aspect_ratio=1:1
  #|pix_fmt=yuv420p
  #|level=10
  #|r_frame_rate=8/1
  #|time_base=1/16384
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=65536
  #|duration=4.000000
  #|bit_rate=69740
  #|max_bit_rate=N/A
  #|nb_frames=32
  #|DISPOSITION:default=1
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=0
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|TAG:language=und
  #|[/STREAM]
  #|[STREAM]
  #|index=1
  #|codec_name=aac
  #|profile=LC
  #|codec_tag_string=mp4a
  #|r_frame_rate=0/0
  #|time_base=1/44100
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=176400
  #|duration=4.000000
  #|bit_rate=48558
  #|max_bit_rate=N/A
  #|nb_frames=174
  #|DISPOSITION:default=1
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=0
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|TAG:language=und
  #|[/STREAM]
  #|[STREAM]
  #|index=2
  #|codec_name=mjpeg
  #|profile=Baseline
  #|codec_tag_string=[0][0][0][0]
  #|sample_aspect_ratio=1:1
  #|pix_fmt=yuvj420p
  #|level=-99
  #|r_frame_rate=90000/1
  #|time_base=1/90000
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=360000
  #|duration=4.000000
  #|bit_rate=N/A
  #|max_bit_rate=N/A
  #|nb_frames=N/A
  #|DISPOSITION:default=0
  #|DISPOSITION:dub=0
  #|DISPOSITION:original=0
  #|DISPOSITION:comment=0
  #|DISPOSITION:lyrics=0
  #|DISPOSITION:karaoke=0
  #|DISPOSITION:forced=0
  #|DISPOSITION:hearing_impaired=0
  #|DISPOSITION:visual_impaired=0
  #|DISPOSITION:clean_effects=0
  #|DISPOSITION:attached_pic=1
  #|DISPOSITION:timed_thumbnails=0
  #|DISPOSITION:non_diegetic=0
  #|DISPOSITION:captions=0
  #|DISPOSITION:descriptions=0
  #|DISPOSITION:metadata=0
  #|DISPOSITION:dependent=0
  #|DISPOSITION:still_image=0
  #|DISPOSITION:multilayer=0
  #|[/STREAM]
  #|[FORMAT]
  #|filename=/work/demo/sample.mp4
  #|nb_streams=3
  #|format_name=mov,mp4,m4a,3gp,3g2,mj2
  #|size=66571
  #|TAG:major_brand=isom
  #|[/FORMAT]
  #|
  expect_same("default", @ffprobe.probe_render(report, format=@ffprobe.Default, selector~).unwrap(), default_expected)
  let ini_expected = #|# ffprobe output
  #|
  #|
  #|
  #|[streams.stream.0]
  #|index=0
  #|codec_name=h264
  #|profile=Constrained Baseline
  #|codec_tag_string=avc1
  #|sample_aspect_ratio=1\:1
  #|pix_fmt=yuv420p
  #|level=10
  #|r_frame_rate=8/1
  #|time_base=1/16384
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=65536
  #|duration=4.000000
  #|bit_rate=69740
  #|max_bit_rate=N/A
  #|nb_frames=32
  #|
  #|[streams.stream.0.disposition]
  #|default=1
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=0
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|[streams.stream.0.tags]
  #|language=und
  #|
  #|[streams.stream.1]
  #|index=1
  #|codec_name=aac
  #|profile=LC
  #|codec_tag_string=mp4a
  #|r_frame_rate=0/0
  #|time_base=1/44100
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=176400
  #|duration=4.000000
  #|bit_rate=48558
  #|max_bit_rate=N/A
  #|nb_frames=174
  #|
  #|[streams.stream.1.disposition]
  #|default=1
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=0
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|[streams.stream.1.tags]
  #|language=und
  #|
  #|[streams.stream.2]
  #|index=2
  #|codec_name=mjpeg
  #|profile=Baseline
  #|codec_tag_string=[0][0][0][0]
  #|sample_aspect_ratio=1\:1
  #|pix_fmt=yuvj420p
  #|level=-99
  #|r_frame_rate=90000/1
  #|time_base=1/90000
  #|start_pts=0
  #|start_time=0.000000
  #|duration_ts=360000
  #|duration=4.000000
  #|bit_rate=N/A
  #|max_bit_rate=N/A
  #|nb_frames=N/A
  #|
  #|[streams.stream.2.disposition]
  #|default=0
  #|dub=0
  #|original=0
  #|comment=0
  #|lyrics=0
  #|karaoke=0
  #|forced=0
  #|hearing_impaired=0
  #|visual_impaired=0
  #|clean_effects=0
  #|attached_pic=1
  #|timed_thumbnails=0
  #|non_diegetic=0
  #|captions=0
  #|descriptions=0
  #|metadata=0
  #|dependent=0
  #|still_image=0
  #|multilayer=0
  #|
  #|
  #|[format]
  #|filename=/work/demo/sample.mp4
  #|nb_streams=3
  #|format_name=mov,mp4,m4a,3gp,3g2,mj2
  #|size=66571
  #|
  #|[format.tags]
  #|major_brand=isom
  #|
  expect_same("ini", @ffprobe.probe_render(report, format=@ffprobe.Ini, selector~).unwrap(), ini_expected)
  let flat_expected = #|streams.stream.0.index=0
  #|streams.stream.0.codec_name="h264"
  #|streams.stream.0.profile="Constrained Baseline"
  #|streams.stream.0.codec_tag_string="avc1"
  #|streams.stream.0.sample_aspect_ratio="1:1"
  #|streams.stream.0.pix_fmt="yuv420p"
  #|streams.stream.0.level=10
  #|streams.stream.0.r_frame_rate="8/1"
  #|streams.stream.0.time_base="1/16384"
  #|streams.stream.0.start_pts=0
  #|streams.stream.0.start_time="0.000000"
  #|streams.stream.0.duration_ts=65536
  #|streams.stream.0.duration="4.000000"
  #|streams.stream.0.bit_rate="69740"
  #|streams.stream.0.max_bit_rate="N/A"
  #|streams.stream.0.nb_frames="32"
  #|streams.stream.0.disposition.default=1
  #|streams.stream.0.disposition.dub=0
  #|streams.stream.0.disposition.original=0
  #|streams.stream.0.disposition.comment=0
  #|streams.stream.0.disposition.lyrics=0
  #|streams.stream.0.disposition.karaoke=0
  #|streams.stream.0.disposition.forced=0
  #|streams.stream.0.disposition.hearing_impaired=0
  #|streams.stream.0.disposition.visual_impaired=0
  #|streams.stream.0.disposition.clean_effects=0
  #|streams.stream.0.disposition.attached_pic=0
  #|streams.stream.0.disposition.timed_thumbnails=0
  #|streams.stream.0.disposition.non_diegetic=0
  #|streams.stream.0.disposition.captions=0
  #|streams.stream.0.disposition.descriptions=0
  #|streams.stream.0.disposition.metadata=0
  #|streams.stream.0.disposition.dependent=0
  #|streams.stream.0.disposition.still_image=0
  #|streams.stream.0.disposition.multilayer=0
  #|streams.stream.0.tags.language="und"
  #|streams.stream.1.index=1
  #|streams.stream.1.codec_name="aac"
  #|streams.stream.1.profile="LC"
  #|streams.stream.1.codec_tag_string="mp4a"
  #|streams.stream.1.r_frame_rate="0/0"
  #|streams.stream.1.time_base="1/44100"
  #|streams.stream.1.start_pts=0
  #|streams.stream.1.start_time="0.000000"
  #|streams.stream.1.duration_ts=176400
  #|streams.stream.1.duration="4.000000"
  #|streams.stream.1.bit_rate="48558"
  #|streams.stream.1.max_bit_rate="N/A"
  #|streams.stream.1.nb_frames="174"
  #|streams.stream.1.disposition.default=1
  #|streams.stream.1.disposition.dub=0
  #|streams.stream.1.disposition.original=0
  #|streams.stream.1.disposition.comment=0
  #|streams.stream.1.disposition.lyrics=0
  #|streams.stream.1.disposition.karaoke=0
  #|streams.stream.1.disposition.forced=0
  #|streams.stream.1.disposition.hearing_impaired=0
  #|streams.stream.1.disposition.visual_impaired=0
  #|streams.stream.1.disposition.clean_effects=0
  #|streams.stream.1.disposition.attached_pic=0
  #|streams.stream.1.disposition.timed_thumbnails=0
  #|streams.stream.1.disposition.non_diegetic=0
  #|streams.stream.1.disposition.captions=0
  #|streams.stream.1.disposition.descriptions=0
  #|streams.stream.1.disposition.metadata=0
  #|streams.stream.1.disposition.dependent=0
  #|streams.stream.1.disposition.still_image=0
  #|streams.stream.1.disposition.multilayer=0
  #|streams.stream.1.tags.language="und"
  #|streams.stream.2.index=2
  #|streams.stream.2.codec_name="mjpeg"
  #|streams.stream.2.profile="Baseline"
  #|streams.stream.2.codec_tag_string="[0][0][0][0]"
  #|streams.stream.2.sample_aspect_ratio="1:1"
  #|streams.stream.2.pix_fmt="yuvj420p"
  #|streams.stream.2.level=-99
  #|streams.stream.2.r_frame_rate="90000/1"
  #|streams.stream.2.time_base="1/90000"
  #|streams.stream.2.start_pts=0
  #|streams.stream.2.start_time="0.000000"
  #|streams.stream.2.duration_ts=360000
  #|streams.stream.2.duration="4.000000"
  #|streams.stream.2.bit_rate="N/A"
  #|streams.stream.2.max_bit_rate="N/A"
  #|streams.stream.2.nb_frames="N/A"
  #|streams.stream.2.disposition.default=0
  #|streams.stream.2.disposition.dub=0
  #|streams.stream.2.disposition.original=0
  #|streams.stream.2.disposition.comment=0
  #|streams.stream.2.disposition.lyrics=0
  #|streams.stream.2.disposition.karaoke=0
  #|streams.stream.2.disposition.forced=0
  #|streams.stream.2.disposition.hearing_impaired=0
  #|streams.stream.2.disposition.visual_impaired=0
  #|streams.stream.2.disposition.clean_effects=0
  #|streams.stream.2.disposition.attached_pic=1
  #|streams.stream.2.disposition.timed_thumbnails=0
  #|streams.stream.2.disposition.non_diegetic=0
  #|streams.stream.2.disposition.captions=0
  #|streams.stream.2.disposition.descriptions=0
  #|streams.stream.2.disposition.metadata=0
  #|streams.stream.2.disposition.dependent=0
  #|streams.stream.2.disposition.still_image=0
  #|streams.stream.2.disposition.multilayer=0
  #|format.filename="/work/demo/sample.mp4"
  #|format.nb_streams=3
  #|format.format_name="mov,mp4,m4a,3gp,3g2,mj2"
  #|format.size="66571"
  #|format.tags.major_brand="isom"
  #|
  expect_same("flat", @ffprobe.probe_render(report, format=@ffprobe.Flat, selector~).unwrap(), flat_expected)
  let csv_expected = #|stream,0,h264,Constrained Baseline,avc1,1:1,yuv420p,10,8/1,1/16384,0,0.000000,65536,4.000000,69740,N/A,32,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,und
  #|stream,1,aac,LC,mp4a,0/0,1/44100,0,0.000000,176400,4.000000,48558,N/A,174,1,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,und
  #|stream,2,mjpeg,Baseline,[0][0][0][0],1:1,yuvj420p,-99,90000/1,1/90000,0,0.000000,360000,4.000000,N/A,N/A,N/A,0,0,0,0,0,0,0,0,0,0,1,0,0,0,0,0,0,0,0
  #|format,/work/demo/sample.mp4,3,"mov,mp4,m4a,3gp,3g2,mj2",66571,isom
  #|
  expect_same("csv", @ffprobe.probe_render(report, format=@ffprobe.Csv, selector~).unwrap(), csv_expected)
  let compact_expected = #|stream|index=0|codec_name=h264|profile=Constrained Baseline|codec_tag_string=avc1|sample_aspect_ratio=1:1|pix_fmt=yuv420p|level=10|r_frame_rate=8/1|time_base=1/16384|start_pts=0|start_time=0.000000|duration_ts=65536|duration=4.000000|bit_rate=69740|max_bit_rate=N/A|nb_frames=32|disposition:default=1|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=0|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0|tag:language=und
  #|stream|index=1|codec_name=aac|profile=LC|codec_tag_string=mp4a|r_frame_rate=0/0|time_base=1/44100|start_pts=0|start_time=0.000000|duration_ts=176400|duration=4.000000|bit_rate=48558|max_bit_rate=N/A|nb_frames=174|disposition:default=1|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=0|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0|tag:language=und
  #|stream|index=2|codec_name=mjpeg|profile=Baseline|codec_tag_string=[0][0][0][0]|sample_aspect_ratio=1:1|pix_fmt=yuvj420p|level=-99|r_frame_rate=90000/1|time_base=1/90000|start_pts=0|start_time=0.000000|duration_ts=360000|duration=4.000000|bit_rate=N/A|max_bit_rate=N/A|nb_frames=N/A|disposition:default=0|disposition:dub=0|disposition:original=0|disposition:comment=0|disposition:lyrics=0|disposition:karaoke=0|disposition:forced=0|disposition:hearing_impaired=0|disposition:visual_impaired=0|disposition:clean_effects=0|disposition:attached_pic=1|disposition:timed_thumbnails=0|disposition:non_diegetic=0|disposition:captions=0|disposition:descriptions=0|disposition:metadata=0|disposition:dependent=0|disposition:still_image=0|disposition:multilayer=0
  #|format|filename=/work/demo/sample.mp4|nb_streams=3|format_name=mov,mp4,m4a,3gp,3g2,mj2|size=66571|tag:major_brand=isom
  #|
  expect_same("compact", @ffprobe.probe_render(report, format=@ffprobe.Compact, selector~).unwrap(), compact_expected)
  let xml_expected = #|<?xml version="1.0" encoding="UTF-8"?>
  #|<ffprobe>
  #|    <programs>
  #|    </programs>
  #|
  #|    <stream_groups>
  #|    </stream_groups>
  #|
  #|    <streams>
  #|        <stream index="0" codec_name="h264" profile="Constrained Baseline" codec_tag_string="avc1" sample_aspect_ratio="1:1" pix_fmt="yuv420p" level="10" r_frame_rate="8/1" time_base="1/16384" start_pts="0" start_time="0.000000" duration_ts="65536" duration="4.000000" bit_rate="69740" nb_frames="32">
  #|            <disposition default="1" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="0" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|            <tags>
  #|                <tag key="language" value="und"/>
  #|            </tags>
  #|        </stream>
  #|        <stream index="1" codec_name="aac" profile="LC" codec_tag_string="mp4a" r_frame_rate="0/0" time_base="1/44100" start_pts="0" start_time="0.000000" duration_ts="176400" duration="4.000000" bit_rate="48558" nb_frames="174">
  #|            <disposition default="1" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="0" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|            <tags>
  #|                <tag key="language" value="und"/>
  #|            </tags>
  #|        </stream>
  #|        <stream index="2" codec_name="mjpeg" profile="Baseline" codec_tag_string="[0][0][0][0]" sample_aspect_ratio="1:1" pix_fmt="yuvj420p" level="-99" r_frame_rate="90000/1" time_base="1/90000" start_pts="0" start_time="0.000000" duration_ts="360000" duration="4.000000">
  #|            <disposition default="0" dub="0" original="0" comment="0" lyrics="0" karaoke="0" forced="0" hearing_impaired="0" visual_impaired="0" clean_effects="0" attached_pic="1" timed_thumbnails="0" non_diegetic="0" captions="0" descriptions="0" metadata="0" dependent="0" still_image="0" multilayer="0"/>
  #|        </stream>
  #|    </streams>
  #|
  #|    <chapters>
  #|    </chapters>
  #|
  #|    <format filename="/work/demo/sample.mp4" nb_streams="3" format_name="mov,mp4,m4a,3gp,3g2,mj2" size="66571">
  #|        <tags>
  #|            <tag key="major_brand" value="isom"/>
  #|        </tags>
  #|    </format>
  #|</ffprobe>
  #|
  expect_same("xml", @ffprobe.probe_render(report, format=@ffprobe.Xml, selector~).unwrap(), xml_expected)
}

///|
test "probe_time prints C %f on the exact binary value" {
  assert_eq(@ffprobe.probe_time(0.0), "0.000000")
  assert_eq(@ffprobe.probe_time(4.0), "4.000000")
  // -1024 / 44100
  assert_eq(@ffprobe.probe_time(-1024.0 / 44100.0), "-0.023220")
  assert_eq(@ffprobe.probe_time(1001.0 / 30000.0 * 1000.0), "33.366667")
  assert_eq(@ffprobe.probe_time(0.0000001), "0.000000")
  assert_eq(@ffprobe.probe_time(-0.0000001), "-0.000000")
  assert_eq(@ffprobe.probe_time(0.15625), "0.156250")
  assert_eq(@ffprobe.probe_time(1.0 / 3.0), "0.333333")
  assert_eq(@ffprobe.probe_time(2.0 / 3.0), "0.666667")
}

///|
test "show_entries rejects unknown sections" {
  let selector = @ffprobe.ProbeSelector::new()
  assert_eq(selector.show_entries("nosuch=x"), Err("No match for section 'nosuch'"))
  assert_eq(selector.show_entries(""), Ok(()))
  assert_true(@ffprobe.all_sections().length() > 50)
  for id in @ffprobe.all_sections() {
    assert_true(selector.check(id) == false)
  }
  for id in @ffprobe.all_sections() {
    assert_true(@ffprobe.section_name(id) != "")
  }
  assert_eq(@ffprobe.section_unique_name(@ffprobe.StreamTags), "stream_tags")
}

///|
test "formatter options follow the -of name=key=value syntax" {
  let report = sample_doc()
  let selector = @ffprobe.ProbeSelector::new()
  selector.enable(@ffprobe.Format)
  assert_eq(
    @ffprobe.probe_render(report, format=@ffprobe.Csv, selector~).unwrap(),
    "format,/work/demo/sample.mp4,3,0,0,\"mov,mp4,m4a,3gp,3g2,mj2\",QuickTime / MOV,0.000000,4.000000,66571,133142,100,isom,512,isomiso2avc1mp41,Lavf61.7.100\n",
  )
  // nokey drops the whole key, the TAG: prefix with it
  assert_eq(
    @ffprobe.probe_render(report, format=@ffprobe.Default, args="nk=1", selector~).unwrap(),
    "[FORMAT]\n/work/demo/sample.mp4\n3\n0\n0\nmov,mp4,m4a,3gp,3g2,mj2\nQuickTime / MOV\n0.000000\n4.000000\n66571\n133142\n100\nisom\n512\nisomiso2avc1mp41\nLavf61.7.100\n[/FORMAT]\n",
  )
  // json=c=1 only shortens the separators; the section headers keep
  // their newlines and indents
  let json_c1_expected = #|{
  #|    "format": { "filename": "/work/demo/sample.mp4", "nb_streams": 3, "nb_programs": 0, "nb_stream_groups": 0, "format_name": "mov,mp4,m4a,3gp,3g2,mj2", "format_long_name": "QuickTime / MOV", "start_time": "0.000000", "duration": "4.000000", "size": "66571", "bit_rate": "133142", "probe_score": 100,
  #|        "tags": { "major_brand": "isom", "minor_version": "512", "compatible_brands": "isomiso2avc1mp41", "encoder": "Lavf61.7.100" } }
  #|}
  #|
  expect_same("json=c=1", @ffprobe.probe_render(report, format=@ffprobe.Json, args="c=1", selector~).unwrap(), json_c1_expected)
  assert_eq(
    @ffprobe.probe_render(report, format=@ffprobe.Json, args="x=1", selector~),
    Err("Failed to set option 'x' with value '1' provided to textformat context")
  )
  assert_eq(@ffprobe.probe_parse_output_format("flat=s=_"), Ok((@ffprobe.Flat, "s=_")))
  assert_eq(@ffprobe.probe_format_by_name("nope"), Err("Unknown output format with name 'nope'"))
}

