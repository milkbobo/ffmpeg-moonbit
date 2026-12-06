///|
#export_name("ff_probe")
pub fn ff_probe(data : String) -> String {
  @api.ff_probe(data)
}

///|
#export_name("ff_cover")
pub fn ff_cover(data : String) -> String {
  @api.ff_cover(data)
}

///|
#export_name("ff_subtitle_tracks")
pub fn ff_subtitle_tracks(data : String) -> String {
  @api.ff_subtitle_tracks(data)
}
