///|
#export_name("ff_decode_audio")
pub fn ff_decode_audio(data : String, rate : Int32) -> String {
  @api.ff_decode_audio(data, rate)
}

///|
#export_name("ff_encode_flac")
pub fn ff_encode_flac(data : String, rate : Int32) -> String {
  @api.ff_encode_flac(data, rate)
}

///|
#export_name("ff_export_audio")
pub fn ff_export_audio(data : String, rate : Int32, format : String) -> String {
  @api.ff_export_audio(data, rate, format)
}

///|
#export_name("ff_analyze_audio")
pub fn ff_analyze_audio(data : String) -> String {
  @api.ff_analyze_audio(data)
}

///|
#export_name("ff_process_audio")
pub fn ff_process_audio(
  source : String,
  mix_source : String,
  format : String,
  rate : Int32,
  trim : Bool,
  fade_in : Double,
  fade_out : Double,
  normalize : Bool,
  target_lufs : Double,
  ceiling_dbfs : Double,
  mix_weight : Double,
) -> String {
  @api.ff_process_audio(
    source, mix_source, format, rate, trim, fade_in, fade_out, normalize, target_lufs,
    ceiling_dbfs, mix_weight,
  )
}
