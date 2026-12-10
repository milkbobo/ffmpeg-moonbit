///|
/// The kind of an elementary stream.
#derive(Eq)
pub(all) enum MediaType {
  Audio
  Video
  Subtitle
}

///|
pub extend MediaType with Eq::{not_equal, equal}
