///|
#export_name("ff_trim_mp4")
pub fn ff_trim_mp4(data : String, start : Double, end : Double) -> String {
  @api.ff_trim_mp4(data, start, end)
}

///|
#export_name("ff_concat_add")
pub fn ff_concat_add(data : String) -> String {
  @api.ff_concat_add(data)
}

///|
#export_name("ff_concat_finish")
pub fn ff_concat_finish() -> String {
  @api.ff_concat_finish()
}

///|
#export_name("ff_concat_clear")
pub fn ff_concat_clear() -> Unit {
  @api.ff_concat_clear()
}
