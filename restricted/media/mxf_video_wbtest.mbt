///|
test "mxf OP1a DV wraps PCM and reports full interlaced frame dimensions" {
  let frame = Array::make(144000, b'\x00')
  frame[3] = b'\x80'
  frame[451] = b'\x20'
  frame[456] = b'\x10'
  let dv = Bytes::from_array(frame)
  let pcm = Bytes::make(1920 * 4, b'\x00')
  let wav = require(@wav_encoder.pcm_wav_write({
    channels: 2, sample_rate: 48000, bits_per_sample: 16, samples: pcm[:],
  }))
  let mxf = dv_to_mxf(dv, wav~)
  let demux = require(@format_decode.av_mxf_open(mxf))
  assert_eq(demux.streams.length(), 2)
  assert_eq(demux.streams[0].codec, "dvvideo")
  assert_eq(demux.streams[0].width, 720)
  assert_eq(demux.streams[0].height, 576)
  assert_eq(demux.streams[1].codec, "pcm_s16le")
  assert_eq(demux.packets.length(), 2)
  assert_eq(require(demux.packet_data(mxf, demux.packets[0])), dv)
  assert_eq(require(demux.packet_data(mxf, demux.packets[1])), pcm)
}
