///|
#export_name("ff_thumbnail")
pub fn ff_thumbnail(data : String, max_w : Int32) -> String {
  @api.ff_thumbnail(data, max_w)
}

///|
#export_name("ff_export_thumbnail")
pub fn ff_export_thumbnail(
  data : String,
  max_w : Int32,
  format : String,
) -> String {
  @api.ff_export_thumbnail(data, max_w, format)
}

///|
#export_name("ff_export_apng")
pub fn ff_export_apng(data : String, width : Int32, height : Int32) -> String {
  @api.ff_export_apng(data, width, height)
}

///|
#export_name("ff_video_issues")
pub fn ff_video_issues(data : String) -> String {
  @api.ff_video_issues(data)
}

///|
#export_name("ff_player_open")
pub fn ff_player_open(data : String) -> String {
  @api.ff_player_open(data)
}

///|
#export_name("ff_player_open_bulk")
pub fn ff_player_open_bulk(data : String) -> String {
  @api.ff_player_open_bulk(data)
}

///|
#export_name("ff_player_seek")
pub fn ff_player_seek(target : Double) -> String {
  @api.ff_player_seek(target)
}

///|
#export_name("ff_player_frame")
pub fn ff_player_frame(target : Double, max_width : Int32) -> String {
  @api.ff_player_frame(target, max_width)
}

///|
#export_name("ff_player_locate")
pub fn ff_player_locate(target : Double, max_width : Int32) -> String {
  @api.ff_player_locate(target, max_width)
}

///|
#export_name("ff_player_close")
pub fn ff_player_close() -> Unit {
  @api.ff_player_close()
}
