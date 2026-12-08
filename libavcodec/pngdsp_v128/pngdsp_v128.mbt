///|
#cfg(any(target="native", target="wasm"))
pub using @image_decode {png_add_bytes_l2_v128, png_add_paeth_v128}

///|
#cfg(any(target="native", target="wasm"))
pub using @image_encode {png_enc_filter_row_v128}
