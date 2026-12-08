///|
/// Re-export the canonical `BitReader` from `restricted/shared` so all codec
/// packages (`restricted/`, `pending_review/`, `patented/`, `libavcodec/`)
/// share one type identity.
pub using @shared {type BitReader}

///|
/// `ff_ctz`: number of trailing zero bits of a non-zero byte.
pub fn ctz8(v : Int32) -> Int32 {
  let mut n = 0
  while ((v >> n) & 1) == 0 {
    n = n + 1
  }
  n
}
