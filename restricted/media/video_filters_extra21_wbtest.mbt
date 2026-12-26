///|
let vf_extra21_yuv444 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=0,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra21_yuv422 : VideoLayout = PlanarYuv(
  sample_bytes=1,
  chroma_w_shift=1,
  chroma_h_shift=0,
  alpha=false,
)

///|
let vf_extra21_yuv420p10 : VideoLayout = PlanarYuv(
  sample_bytes=2,
  chroma_w_shift=1,
  chroma_h_shift=1,
  alpha=false,
)

///|
let vf_extra21_gbrap : VideoLayout = PlanarRgb(sample_bytes=1, alpha=true)

///|
let vf_extra21_hqx_input_8x6 : String = "51433fff3d2fcbff6e635b406f625c40e5f2f8ff131612004f483aff51443eff3c32c8ff3c31c9ff6e635b40463c96ff" +
  "e4f3f7ffe6f0faff50463cff4e4939ff14131500ff02feff494434ff494434ff1d1608ff1c1707ff12171100fe01fd80" +
  "1316120013161200494434ff4b4137ffc13e82c81e140afffe00fe8000fc0280463b97ff453e94ffc13d83c801fe02ff" +
  "28b478ff29b27affc13e82c8bf427ec81e140aff463b97ff000000fffe03fdff28b379ff000000ffbe437dc8bf417fc8"

///|
let vf_extra21_hqx_input_5x4 : String = "51433fff3d2fcbff6e635b406f625c40e5f2f8ff3b34c6ff3b34c6ff6f625c40ffffff80e6effbff14131500463c96ff" +
  "494434ff4b4137ff1e140aff12171100141315004a4335ff494434fffd02fc80"

///|
let vf_extra21_field_input_yuv420_8x6 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b6085aacff4193e6388add2f71c41668bb0d5fa1f44698eb3d8" +
  "477cb1e61b5085baef24598e8da0b3c6d9ecff1225384b5e"

///|
let vf_extra21_field_input_yuv420_8x8 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b6085aacff4193e6388add2f71c41668bb0d5fa1f44698eb3d8" +
  "fd22476c91b6db00254a6f94b9de0328477cb1e61b5085baef24598ec3f82d628da0b3c6d9ecff1225384b5e718497aa"

///|
let vf_extra21_field_input_yuv444_6x5 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b6085aacff4193e477cb1e61b5085baef24598ec3f82d6297cc" +
  "01366ba0d50a3f74a9de13488da0b3c6d9ecff1225384b5e718497aabdd0e3f6091c2f4255687b8ea1b4"

///|
let vf_extra21_field_input_yuv422_6x4 : String = "0d32577ca1c6eb10355a7fa4c9ee13385d82a7ccf1163b60477cb1e61b5085baef24598e8da0b3c6d9ecff1225384b5e"

///|
let vf_extra21_field_input_yuv420p10_6x8 : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b036003" +
  "8503aa03cf03f40319003e0063008800ad00d200f7001c01410166018b01b001d501fa011f02440269028e02b302d802" +
  "ab00e00015014a017f01b401e9011e0253028802bd02f202550168017b018e01a101b401c701da01ed01000213022602"

///|
let vf_extra21_field_input_rgb24_5x3 : String = "07305982abd4fd264f78a1caf31c456e97c0e9123b648db6df08315a83acd5fe275079a2cbf41d466f98c1ea13"

///|
let vf_extra21_field_input_gbrap_6x4 : String = "03203d5a7794b1ceeb0825425f7c99b6d3f00d2a4764819ebbd8f5122f4c6986a3c0ddfa1734516e8ba8c5e2ff1c3956" +
  "7390adcae704213e5b7895b2cfec092643607d9ab7d4f10e2b4865829fbcd9f613304d6a87a4c1defb1835526f8ca9c6"

///|
let vf_extra21_field_input_gray16_4x4 : String = "e70388132923ca326b420c52ad614e71ef80909031a0d2af73bf14cfb5de56ee"

///|
let vf_extra21_tmix_input_yuv420_4x3_4f : String = "05162738495a6b7c8d9eafc00b2845621f2c394630415263748596a7b8c9daeb4865829f808d9aa75b6c7d8e9fb0c1d2" +
  "e3f4051685a2bfdce1eefb088697a8b9cadbecfd0e1f3041c2dffc19424f5c69"

///|
let vf_extra21_tmix_input_yuv420_4x4_4f : String = "05162738495a6b7c8d9eafc0d1e2f3040b2845621f2c394630415263748596a7b8c9daebfc0d1e2f4865829f808d9aa7" +
  "5b6c7d8e9fb0c1d2e3f405162738495a85a2bfdce1eefb088697a8b9cadbecfd0e1f304152637485c2dffc19424f5c69"

///|
let vf_extra21_tmix_input_rgb24_4x2_3f : String = "071e354c637a91a8bfd6ed041b324960778ea5bcd3ea0118425970879eb5cce3fa11283f566d849bb2c9e0f70e253c53" +
  "7d94abc2d9f0071e354c637a91a8bfd6ed041b324960778e"

///|
let vf_extra21_tmix_input_yuv444p10_4x3_3f : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b036003" +
  "8503aa03cf03f40319003e0063008800ad00d200f7001c01e00005012a014f0174019901be01e30108022d0252027702" +
  "9c02c102e6020b03300355037a039f03c403e9030e00330058007d00a200c700ec00110136015b018001a501ca01ef01" +
  "b301d801fd01220247026c029102b602db02000325034a036f039403b903de03030028004d0072009700bc00e1000601" +
  "2b01500175019a01bf01e40109022e02530278029d02c202"

///|
let vf_extra21_tmix_input_gbrap_4x2_3f : String = "032241607f9ebddcfb1a39587796b5d4f31231506f8eadcceb0a29486786a5c44c6b8aa9c8e70625446382a1c0dffe1d" +
  "3c5b7a99b8d7f61534537291b0cfee0d95b4d3f211304f6e8daccbea0928476685a4c3e201203f5e7d9cbbdaf9183756"

///|
let vf_extra21_tmix_input_grayf32_4x2_3f : String = "00000cc10000e4c00000b0c0000078c0000010c0000020bf0000803f00002840000084c0000020c0000060bf0000403f" +
  "00001840000080400000b4400000e8400000003f00000840000070400000ac400000e04000000a410000244100003e41"

///|
let vf_extra21_tmix_input_yuv420_4x3_1f : String = "05162738495a6b7c8d9eafc00b2845621f2c3946"

///|
let vf_extra21_field_bottom_gray16_4x4 : String = "6b420c52ad614e7173bf14cfb5de56ee"

///|
let vf_extra21_field_bottom_rgb24_5x3 : String = "6e97c0e9123b648db6df08315a83ac"

///|
let vf_extra21_field_bottom_yuv420_8x8 : String = "355a7fa4c9ee133885aacff4193e6388d5fa1f44698eb3d8254a6f94b9de03281b5085bac3f82d62d9ecff12718497aa"

///|
let vf_extra21_field_bottom_yuv422_6x4 : String = "eb10355a7fa4a7ccf1163b60e61b5024598ec6d9ec384b5e"

///|
let vf_extra21_field_top_gbrap_6x4 : String = "03203d5a77945f7c99b6d3f0bbd8f5122f4c1734516e8ba87390adcae704cfec092643602b4865829fbc87a4c1defb18"

///|
let vf_extra21_field_top_rgb24_5x3 : String = "07305982abd4fd264f78a1caf31c45d5fe275079a2cbf41d466f98c1ea13"

///|
let vf_extra21_field_top_yuv420_8x6 : String = "0d32577ca1c6eb105d82a7ccf1163b60add2f71c41668bb0477cb1e6ef24598e8da0b3c625384b5e"

///|
let vf_extra21_field_top_yuv420p10_6x8 : String = "0d00320057007c00a100c600c901ee01130238025d0282028503aa03cf03f40319003e00410166018b01b001d501fa01" +
  "ab00e0001501e9011e025302550168017b01c701da01ed01"

///|
let vf_extra21_field_top_yuv444_6x5 : String = "0d32577ca1c6c9ee13385d8285aacff4193e477cb1e61b50c3f82d6297cc3f74a9de13488da0b3c6d9ec718497aabdd0" +
  "55687b8ea1b4"

///|
let vf_extra21_hqx_n2_bgra : String = "51433fff51433fff3d2fcbff3d2fcbff6e635b406e625b406e625b406f625c40e5f2f8ffe5f2f8ff474d4b3f22221c3f" +
  "403b30bf4f473bff50453dff51443eff51433fff4e4050ff3c30c9ff3c2fcaff6e635b406e625b406e625b406f625c40" +
  "e4f2f7ffe5f1f8ffb0babfbf312e267f403b30bf4f463bff4f463bff50453cff3c32c8ff3c31c9ff3c30c9ff3c30c9ff" +
  "6e635b406e625b404b408ee7463c96ffe4f2f7ffe4f2f8ffe5f1f8ff8b8f90bf403a31bf4f473aff4f473bff4e473aff" +
  "3c32c8ff3c31c8ff3c31c8ff3c31c9ff645b516f5b53479f483e8cf3463c96ffe4f3f7ffe4f2f7ffe5f0f9ffe6f0faff" +
  "403a31bf403b30bf3f3b2fbf4e4939ff1413150014131500ff02feffff02feff524b3dcf524b3dcf524b3dcf3e3829ff" +
  "282113ff1c1607ff1c1607ff191709bf2422197f302f257f63245b7fd213cc9f1313140013141300e104e0dfff02feff" +
  "494434ff494434ff494334ff3e3729ff332c1eff1d1508ff1c1608ff1a160abf17160c7f880b8740fe00fd80fe01fd80" +
  "13151200131512001315120013161200494434ff494334ff4a4235ff3f372affaf3b75ceac3872ce1d1508ff1a150bbf" +
  "8b0a857ffe00fd801fdc218000fc028013161200131612001316120013161200494434ff494334ff4a4136ff4b4137ff" +
  "c13e82c8c13e82c81e140aff1e140afffe00fe80fe00fe8000fc028000fc0280463b97ff453b96ff453d94ff453e94ff" +
  "c13d83c8c13d83c801fe02ff01fe02ff28b478ff28b378ff28b279ff29b27affc13e82c8c03f81c8bf417fc8bf427ec8" +
  "463b97ff453b96ff453c95ff453d94ffc13d83c8c13d83c801fe02ff01fe02ff28b378ff28b378ff28b279ff29b27aff" +
  "c03f80c8bf407fc8bf407fc8bf417ec81e140aff23181bff453b96ff453b96ff000000ff000000fffe03fdfffe03fdff" +
  "28b378ff28b379ff05160fff000000ffbe417ec8bf417ec8be417ec8bf417ec81e140aff1e140aff463b97ff463b97ff" +
  "000000ff000000fffe03fdfffe03fdff28b379ff28b379ff000000ff000000ffbe437dc8be427dc8be417ec8bf417fc8"

///|
let vf_extra21_hqx_n3_bgra : String = "51433fff51433fff51433fff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b406e625b406f625c406f625c40" +
  "e5f2f8ffe5f2f8ffe5f2f8ff474d4b3f1316120022221c3f403b30bf4f483aff4f473bff50453dff51443eff51443eff" +
  "51433fff51433fff51433fff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b406e625b406f625c406f625c40" +
  "e5f2f8ffe5f2f8ffe5f2f8ffb0bbbebf1316120022221c3f403b30bf4f483aff4f473bff50453dff51443eff51443eff" +
  "51433fff51433fff463984ff3c2fcaff3c2fcaff3c2fcaff6e635b406e635b406e625b406e625b406f625c406f625c40" +
  "e4f2f7ffe4f2f7ffe5f1f8ffe5f1f9ff474c4c3f22221c3f403b30bf4f473aff4f463bff4f463bff50453cff50453cff" +
  "3c32c8ff3c32c8ff3c31c8ff3c30c9ff3c30c9ff3c30c9ff6e635b406e635b406e625b405a4f789f463c96ff463c96ff" +
  "e4f2f7ffe4f2f7ffe4f2f8ffe5f0f9ffcbd4dddf4846418f403a31bf4f463bff4f473aff4f473bff4e473aff4e473aff" +
  "3c32c8ff3c32c8ff3c31c8ff3c31c8ff3c31c9ff3c31c9ff6e635b406e635b406e635b40463c96ff463c96ff463c96ff" +
  "e4f3f7ffe4f3f7ffe4f2f7ffe5f0f9ffe6f0faffe6f0faff50463cff50463cff4f463bff4e4839ff4e4939ff4e4939ff" +
  "3c32c8ff3c32c8ff3c31c8ff3c31c8ff3c31c9ff3c31c9ff645b516f645b516f645b516f50476ecf463c96ff463c96ff" +
  "e4f3f7ffe4f3f7ffe4f2f7ffe5f0f9ffe6f0faffe6f0faff403a31bf403a31bf403b30bf3f3c2fbf4e4939ff4e4939ff" +
  "141315001413150014131500ff02feffff02feffff02feff524b3dcf524b3dcf524b3dcf524b3dcf494434ff3e3829ff" +
  "282113ff1d1608ff1c1607ff1c1607ff1c1707ff191709bf2422197f21221b3f21231b3f3030257f7a376adfd213cc9f" +
  "141315001413150014131500ff02feffff02feffff02feff494434ff494434ff494434ff494434ff494434ff3e3829ff" +
  "282113ff1d1608ff1c1607ff1c1607ff1c1707ff191709bf14170e3f121711002f142e10c306c260fe01fd80fe01fd80" +
  "131314001313140013131400890b887fff02feffff02feff494434ff494434ff494434ff494334ff494334ff3e3729ff" +
  "282013ff1d1608ff1d1508ff1c1608ff1c1607ff1a160abf15160f3f2f142e10e003df70fe00fd80fe01fd80fe01fd80" +
  "131512001315120013151200131512001316120013161200494434ff494434ff494334ff4a4235ff4a4136ff3f362bff" +
  "7a3450e3c13e82c86f2945e31d1409ff1d1409ff1b140bbf34122b7fe002e070fe00fd807f7e7f8000fc028000fc0280" +
  "131612001316120013161200131612001316120013161200494434ff494434ff494334ff4a4136ff4b4137ff4b4137ff" +
  "c13e82c8c13e82c8c13e82c81e140aff1e140aff1e140afffe00fe80fe00fe80fe00fe8000fc028000fc028000fc0280" +
  "131612001316120013161200131612001316120013161200494434ff494434ff494334ff4a4136ff4b4137ff4b4137ff" +
  "c13e82c8c13e82c8c13e82c81e140aff1e140aff1e140afffe00fe80fe00fe80fe00fe8000fc028000fc028000fc0280" +
  "463b97ff463b97ff453b96ff453d94ff453e94ff453e94ffc13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff" +
  "28b478ff28b478ff28b378ff28b279ff29b27aff29b27affc13e82c8c13e82c8c03f81c8bf417fc8bf427ec8bf427ec8" +
  "463b97ff463b97ff453b96ff453d94ff453e94ff453e94ffc13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff" +
  "28b478ff28b478ff28b378ff28b279ff29b27aff29b27affc13e82c8c13e82c8c03f81c8bf417fc8bf427ec8bf427ec8" +
  "463b97ff463b97ff463b97ff453c95ff453d94ff453d94ffc13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff" +
  "28b378ff28b378ff28b378ff28b279ff29b27aff29b27affc03f80c8c03f80c8bf407fc8bf407fc8bf417ec8bf417ec8" +
  "1e140aff1e140aff322750ff463b97ff453b96ff453b96ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdff" +
  "28b378ff28b378ff28b279ff14593cff000000ff000000ffbe417ec8be417ec8bf417ec8be417ec8bf417ec8bf417ec8" +
  "1e140aff1e140aff1e140aff463b97ff463b97ff463b97ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdff" +
  "28b379ff28b379ff28b379ff000000ff000000ff000000ffbe437dc8be437dc8be427dc8be417ec8bf417fc8bf417fc8" +
  "1e140aff1e140aff1e140aff463b97ff463b97ff463b97ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdff" +
  "28b379ff28b379ff28b379ff000000ff000000ff000000ffbe437dc8be437dc8be427dc8be417ec8bf417fc8bf417fc8"

///|
let vf_extra21_hqx_n3_small_bgra : String = "51433fff51433fff51433fff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b406e625b406f625c408c86836f" +
  "e5f2f8ffe5f2f8ffe5f2f8ff51433fff51433fff51433fff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b40" +
  "6e625b406f625c40c7ced1cfe5f2f8ffe5f2f8ffe5f2f8ff51433fff51433fff463a83ff3c30c9ff3c30c9ff3c30c9ff" +
  "6e625b406e625b406e625b406f625c4093898450f2f8fbbfebf5f9dfe5f1f8ffe5f1f8ff3b34c6ff3b34c6ff3b32c7ff" +
  "3b32c7ff3b32c7ff3b32c7ff6e625b406e625b406f625c4081757048edebea78f8fbfd9fecf3fbdfe5effaffe5effaff" +
  "3b34c6ff3b34c6ff3b34c6ff3b34c6ff3b34c6ff3b34c6ff6f625c406f625c406f625c40ffffff80ffffff80f8fbfe9f" +
  "ecf3fcdfe6effbffe6effbff3b34c6ff3b34c6ff3b34c6ff3b34c6ff3b34c6ff3b34c6ff655a526f655a526f6659526f" +
  "aea8a48fffffff80f8fbfe9fecf3fcdfe6effbffe6effbff141315001413150014131500463c96ff463c96ff463c96ff" +
  "524b3ecf524b3ecf534a3ecf544940cf4b4137ff3f352bff291f15ff1e140aff1e140aff141315001413150014131500" +
  "463c96ff463c96ff463c96ff494434ff494434ff494334ff4a4136ff4b4137ff3f352bff291f15ff1e140aff1e140aff" +
  "1314140013141400141315002d27557f463c96ff463c96ff494334ff494334ff494335ff4a4235ff4a4136ff3f362bff" +
  "282014ff1e140aff1e140aff121612001216120013151300141315001413150014131500494334ff494334ff494334ff" +
  "494335ff494334ff3e3829ff98178dbffd02fc80fd02fc80121711001217110012161200131414001413150014131500" +
  "4a4335ff4a4335ff494334ff494334ff494434ff494434fffd02fc80fd02fc80fd02fc80121711001217110012161200" +
  "1314140014131500141315004a4335ff4a4335ff494334ff494334ff494434ff494434fffd02fc80fd02fc80fd02fc80"

///|
let vf_extra21_hqx_n4_bgra : String = "51433fff51433fff51433fff51433fff3d2fcbff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b406e625b40" +
  "6e625b406e625b406f625c406f625c40e5f2f8ffe5f2f8ffe5f2f8ffe5f2f8ff474d4b3f131612001a1c171f22221c3f" +
  "403b30bf474135df4f473aff4f473bff50453dff50443dff51443eff51443eff51433fff51433fff51433fff51433fff" +
  "3d2fcbff3d2fcbff3d2fcbff3d2fcbff6e635b406e635b406e625b406e625b406e625b406e625b406f625c406f625c40" +
  "e5f2f8ffe5f2f8ffe5f2f8ffe5f2f8ffb0bbbebf131612001a1c171f22221c3f403b30bf474135df4f473aff4f473bff" +
  "50453dff50443dff51443eff51443eff51433fff51433fff51433fff51433fff3c2fcaff3c2fcaff3c2fcaff3c2fcaff" +
  "6e635b406e635b406e625b406e625b406e625b406e625b406f625c406f625c40e4f2f7ffe4f2f7ffe5f1f8ffe5f1f8ff" +
  "e5f1f8ff474c4b3f1a1c171f2928215f403b30bf474135df4f473aff4f463bff50453cff50453cff50443dff50443dff" +
  "51433fff51433fff51433fff463984ff3c30c9ff3c2fcaff3c2fcaff3c2fcaff6e635b406e635b406e625b406e625b40" +
  "6e625b406e625b406f625c406f625c40e4f2f7ffe4f2f7ffe4f2f8ffe5f1f8ffe5f1f9ffb1babfbf22221c3f2928215f" +
  "403b30bf474135df4f473bff4f463bff4f463bff50453cff50453cff50453cff3c32c8ff3c32c8ff3c31c8ff3c30c9ff" +
  "3c30c9ff3c30c9ff3c30c9ff3c30c9ff6e635b406e635b406e625b406e625b405a4f789f463c96ff463c96ff463c96ff" +
  "e4f2f7ffe4f2f7ffe4f2f7ffe4f2f8ffe5f0f9ffe5f0f9ff7c83867f312e277f39342c9f484036df4f463bff4f473aff" +
  "4f473bff4f473aff4e473aff4e473aff3c32c8ff3c32c8ff3c31c8ff3c31c8ff3c31c9ff3c30c9ff3c30c9ff3c30c9ff" +
  "6e635b406e635b406e625b406e625b40463c96ff463c96ff463c96ff463c96ffe4f2f7ffe4f2f7ffe4f2f7ffe4f2f7ff" +
  "e5f1f9ffe5f0f9ffe6f0faff9b9b9bff403a31bf484036df4f463bff4f473bff4e473aff4e483aff4e4839ff4e4839ff" +
  "3c32c8ff3c32c8ff3c31c8ff3c31c8ff3c31c8ff3c31c8ff3c31c9ff3c31c9ff695f5657695f5657695f5657645b516f" +
  "463c96ff463c96ff463c96ff463c96ffe4f3f7ffe4f3f7ffe4f2f7ffe4f1f8ffe5f1f8ffe5f0f9ffe6f0faffe6f0faff" +
  "484036df484036df484036df474035df474234df464234df4e4939ff4e4939ff3c32c8ff3c32c8ff3c31c8ff3c31c8ff" +
  "3c31c8ff3c31c8ff3c31c9ff3c31c9ff60574c8760574c8760574c8760574c8750476ecf463c96ff463c96ff463c96ff" +
  "e4f3f7ffe4f3f7ffe4f2f7ffe4f1f8ffe5f1f8ffe5f0f9ffe6f0faffe6f0faff38342b9f38342b9f403a30bf403b30bf" +
  "37362a9f3f3c2fbf4e4939ff4e4939ff14131500141315001413150014131500ff02feffff02feffff02feffff02feff" +
  "564f42b7564f42b7524b3dcf524b3dcf564f42b7524b3dcf433e2eff383223ff2d2718ff221b0dff1c1607ff1c1607ff" +
  "1c1607ff1c1607ff1a1708df18170a9f2422197f22221a5f2929205f2829205f3030257f37362a9f7a376adfd213cc9f" +
  "14131500141315001413150014131500ff02feffff02feffff02feffff02feff4d4738e74d4738e74d4738e74d4738e7" +
  "4d4738e74d4738e7433e2eff383223ff2d2718ff221b0dff1c1607ff1c1607ff1c1607ff1c1607ff1a1708df18170a9f" +
  "1c1c135f1b1c153f191d161f21231b3f5c1e565fca0cc77ffe01fd80fe01fd8013131400131314001313140013131400" +
  "ff02feffff02feffff02feffff02feff494434ff494434ff494434ff494434ff494334ff494334ff433d2eff3e3829ff" +
  "2d2618ff221b0dff1d1508ff1c1608ff1c1607ff1c1607ff1b1608df191609bf16160d5f1316101f12171100880c8740" +
  "fe00fd80fe00fd80fe01fd80fe01fd8013131400131314001314130013141300890b887fff02feffff02feffff02feff" +
  "494434ff494434ff494434ff494434ff494334ff494334ff443d2fff3e3729ff2e2619ff282013ff1d1508ff1d1508ff" +
  "1c1608ff1c1607ff1b1609df1a160abf16150e5f15160f3f880b8740fe00fd80fe00fd80fe00fd80fe01fd80fe01fd80" +
  "1315120013151200131512001315120013141300131512001316120013161200494434ff494434ff494334ff494334ff" +
  "4a4235ff4a4235ff443c30ff393025ff7a3450e3c13e82c8c13e82c86f2945e31d1409ff1d1509ff1c150adf19150c9f" +
  "18150d7f880b8740fe00fd80fe00fd807f7e7f8000fc028000fc028000fc028013151200131512001315120013151200" +
  "13151200131512001316120013161200494434ff494434ff494334ff494334ff4a4235ff4a4136ff453b31ff3f362bff" +
  "c13e82c8c13e82c8c13e82c8c13e82c81d1409ff1d1409ff1c140adf1b140bbf8e0a84bffe00fe80fe00fd80fe00fd80" +
  "00fc028000fc028000fc028000fc02801316120013161200131612001316120013161200131612001316120013161200" +
  "494434ff494434ff494334ff494235ff4a4235ff4a4136ff4b4137ff4b4137ffc13e82c8c13e82c8c13e82c8c13e82c8" +
  "1e140aff1e140aff1e140aff1e140afffe00fe80fe00fe80fe00fe80fe00fe8000fc028000fc028000fc028000fc0280" +
  "1316120013161200131612001316120013161200131612001316120013161200494434ff494434ff494334ff494235ff" +
  "4a4235ff4a4136ff4b4137ff4b4137ffc13e82c8c13e82c8c13e82c8c13e82c81e140aff1e140aff1e140aff1e140aff" +
  "fe00fe80fe00fe80fe00fe80fe00fe8000fc028000fc028000fc028000fc0280463b97ff463b97ff453b96ff453c95ff" +
  "453c95ff453d94ff453e94ff453e94ffc13d83c8c13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff01fe02ff" +
  "28b478ff28b478ff28b378ff28b378ff28b279ff28b279ff29b27aff29b27affc13e82c8c13e82c8c03e81c8c03f80c8" +
  "bf407fc8bf417ec8bf427ec8bf427ec8463b97ff463b97ff453b96ff453c95ff453c95ff453d94ff453e94ff453e94ff" +
  "c13d83c8c13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff01fe02ff28b478ff28b478ff28b378ff28b378ff" +
  "28b279ff28b279ff29b27aff29b27affc13e82c8c13e82c8c03e81c8c03f80c8bf407fc8bf417ec8bf427ec8bf427ec8" +
  "463b97ff463b97ff463b97ff453b96ff453c95ff453d94ff453d94ff453d94ffc13d83c8c13d83c8c13d83c8c13d83c8" +
  "01fe02ff01fe02ff01fe02ff01fe02ff28b378ff28b378ff28b378ff28b378ff28b279ff28b279ff29b27aff29b27aff" +
  "c03e81c8c03e81c8c03f80c8c03f80c8bf407fc8bf417ec8bf417ec8bf417ec8463b97ff463b97ff463b97ff463b97ff" +
  "453c95ff453c95ff453c95ff453c95ffc13d83c8c13d83c8c13d83c8c13d83c801fe02ff01fe02ff01fe02ff01fe02ff" +
  "28b378ff28b378ff28b378ff28b378ff28b279ff28b279ff29b27aff29b27affbf3f80c8bf3f80c8c03f80c8bf407fc8" +
  "bf407fc8bf417ec8bf417ec8bf417ec81e140aff1e140aff1e140aff322750ff463b97ff453b96ff453c95ff453c95ff" +
  "000000ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdfffe03fdff28b378ff28b378ff28b378ff28b279ff" +
  "14593cff000000ff000000ff000000ffbf417ec8bf417ec8be417ec8bf417ec8be417ec8be417ec8bf417ec8bf417ec8" +
  "1e140aff1e140aff1e140aff1e140aff463b97ff463b97ff453b96ff453b96ff000000ff000000ff000000ff000000ff" +
  "fe03fdfffe03fdfffe03fdfffe03fdff28b378ff28b378ff28b279ff28b279ff000000ff000000ff000000ff000000ff" +
  "be427dc8be427dc8be427dc8be417ec8be417ec8be417ec8bf417ec8bf417ec81e140aff1e140aff1e140aff1e140aff" +
  "463b97ff463b97ff463b97ff463b97ff000000ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdfffe03fdff" +
  "28b379ff28b379ff28b379ff28b379ff000000ff000000ff000000ff000000ffbe437dc8be437dc8be427dc8be427dc8" +
  "be417ec8be417ec8bf417fc8bf417fc81e140aff1e140aff1e140aff1e140aff463b97ff463b97ff463b97ff463b97ff" +
  "000000ff000000ff000000ff000000fffe03fdfffe03fdfffe03fdfffe03fdff28b379ff28b379ff28b379ff28b379ff" +
  "000000ff000000ff000000ff000000ffbe437dc8be437dc8be427dc8be427dc8be417ec8be417ec8bf417fc8bf417fc8"

///|
let vf_extra21_tmix_gbrap_f3_default : String = "032241607f9ebddcfb1a39587796b5d4f31231506f8eadcceb0a29486786a5c41b3a597897b6809fbe3251708faecd97" +
  "b62a496887a6c58fae2241607f9ebd874c6b8aa973925b7a996382a16b8aa972915b7a996382a16a89537291b07a9962"

///|
let vf_extra21_tmix_gbrap_f3_planes3 : String = "032241607f9ebddcfb1a39587796b5d4f31231506f8eadcceb0a29486786a5c428466684a4c26280a03e5e7c9cbada78" +
  "f31231506f8eadcceb0a29486786a5c46483a2c1607f4968877b9ab958779660f31231506f8eadcceb0a29486786a5c4"

///|
let vf_extra21_tmix_grayf32_f3_default : String = "00000cc10000e4c00000b0c0000078c0000010c0000020bf0000803f00002840abaae6c0abaab2c055557dc0555515c0" +
  "555535bfabaa6a3fabaa224055558540000084c0000020c0000060bf0000403f00001840000080400000b4400000e840"

///|
let vf_extra21_tmix_grayf32_f3_w123 : String = "00000cc10000e4c00000b0c0000078c0000010c0000020bf0000803f000028400000cec000009ac000004cc00000c8bf" +
  "0000803d0000d83f0000544000009e40565525c0565575bfabaa2a3fabaa1240abaa7a405655b1405655e540abaa0c41"

///|
let vf_extra21_tmix_rgb24_f3_default : String = "071e354c637a91a8bfd6ed041b324960778ea5bcd3ea01181b324960778ea5bcd394ab182f465d748ba2b9d091a8152c" +
  "425970879eb5778ea5667d3f566d849bb2748ba2637a3c53"

///|
let vf_extra21_tmix_rgb24_f3_w123 : String = "071e354c637a91a8bfd6ed041b324960778ea5bcd3ea0118243c526a8098aec6dc748a223850667e94acc2da70881e36" +
  "566d849bb2c960778e4f66536a8198afc65d748b4c635067"

///|
let vf_extra21_tmix_yuv420_f1 : String = "05162738495a6b7c8d9eafc00b2845621f2c394630415263748596a7b8c9daeb4865829f808d9aa75b6c7d8e9fb0c1d2" +
  "e3f4051685a2bfdce1eefb088697a8b9cadbecfd0e1f3041c2dffc19424f5c69"

///|
let vf_extra21_tmix_yuv420_f2_default : String = "05162738495a6b7c8d9eafc00b2845621f2c39461b2c3d4e5f708192a3b4c5d62a476481505d6a77465768798a9bacbd" +
  "cedf70816784a1beb1becb58718293a4b5c6d7e8798a1b2ca4c1de7b929fac39"

///|
let vf_extra21_tmix_yuv420_f2_scale : String = "05162738495a6b7c8d9eafc00b2845621f2c39461b2c3d4e5f708192a3b4c5d62a476481505d6a77465768798a9bacbd" +
  "cedf70816784a1beb1becb58718293a4b5c6d7e8798a1b2ca4c1de7b929fac39"

///|
let vf_extra21_tmix_yuv420_f3_default : String = "05162738495a6b7c8d9eafc00b2845621f2c3946132435465768798a9bacbdce1f3c59763f4c596630415263748596a7" +
  "b8c985964865829f808d9a525b6c7d8e9fb0c1d28e9f5a6b85a2bf878c99a65d"

///|
let vf_extra21_tmix_yuv420_f3_planes1 : String = "05162738495a6b7c8d9eafc0d1e2f3040b2845621f2c3946132435465768798a9bacbdcedf9bac120b2845621f2c3946" +
  "30415263748596a7b8c98596a762732f0b2845621f2c39465b6c7d8e9fb0c1d28e9f5a6b7c38495a4865829f808d9aa7"

///|
let vf_extra21_tmix_yuv420_f3_scale : String = "08213a546e87a0bad4edffff103c68932e4256691d36506a839cb6d0e9ffffff2f5a86b25f72869a48627b94aec8e1fa" +
  "ffffc7e06c98c3eec0d4e77a88a2bcd5eeffffffd4ee88a1c8f3ffcad2e5f88c"

///|
let vf_extra21_tmix_yuv420_f3_w123 : String = "05162738495a6b7c8d9eafc00b2845621f2c39461a2c3c4e5e708092a2b4c4d62a466480505c6a763e4f60718293a4b5" +
  "c6d768795c7996b3a0adba47697a8b9cadbecfe071823e4f99b6d370818e9b53"

///|
let vf_extra21_tmix_yuv420_f3_w123_spaces : String = "05162738495a6b7c8d9eafc00b2845621f2c39461a2c3c4e5e708092a2b4c4d62a466480505c6a763e4f60718293a4b5" +
  "c6d768795c7996b3a0adba47697a8b9cadbecfe071823e4f99b6d370818e9b53"

///|
let vf_extra21_tmix_yuv420_f4_w24 : String = "05162738495a6b7c8d9eafc00b2845621f2c3946112233445566778899aabbcc1c3956733b4855622a3b4c5d6e7f90a1" +
  "b2c38b9c3f5c7996727f8c504f60718293a4b5c68e9f66777491ae817c89965a"

///|
let vf_extra21_tmix_yuv420_single_frame : String = "05162738495a6b7c8d9eafc00b2845621f2c3946"

///|
let vf_extra21_tmix_yuv444p10_f3_default : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b036003" +
  "8503aa03cf03f40319003e0063008800ad00d200f7001c01530078009d00c200e7000c01310156017b01a001c501ea01" +
  "0f02340259027e02a302c802ed02120337035c032c02510276029b02c002e5025f008400a900ce00f30018013d016201" +
  "e00005012a014f0174019901be01e30108022d02520277029c02c102e6020b03db01000225024a026f02940263018801" +
  "ad01d201f7011c02ec00110136015b018001a501ca01ef01"

///|
let vf_extra21_tmix_yuv444p10_f3_w123 : String = "0d00320057007c00a100c600eb00100135015a017f01a401c901ee01130238025d028202a702cc02f10216033b036003" +
  "8503aa03cf03f40319003e0063008800ad00d200f7001c0176009c00c000e6000a01300154017a019e01c401e8010e02" +
  "320258027c02a202c602ec02100336035a038003a401ca01ee01140238025e028200a800cc00f20016013c0160018601" +
  "26014b0170019501ba01df01040229024e0273029802bd02e20207032c03510376019b01c001e5010a022f02ff002401" +
  "49016e019301b801320157017c01a101c601eb0110023502"

///|
fn vf_extra21_new_state(n : Int32) -> VideoFrameFilterState {
  {
    dither: Array::makei(n, _ => 0UL),
    fade_state: Array::make(n, 0),
    fade_factor: Array::make(n, 0),
    fade_start_frame: Array::make(n, -1),
    fade_start_time: Array::make(n, -1L),
    noise_states: Array::makei(n, _ => video_noise_runtime_new()),
    scroll_h_pos: Array::make(n, 0.0F),
    scroll_v_pos: Array::make(n, 0.0F),
    scroll_init: Array::make(n, false),
    backgrounds: Array::make(n, (None : Bytes?)),
    lag_old: Array::make(n, ([] : Array[FixedArray[Float]])),
    shuffle_maps: Array::make(n, (None : Option[FixedArray[Int32]])),
    normalize_states: Array::make(n, (None : Option[VideoNormalizeRuntime])),
    tmix_states: Array::make(n, (None : Option[VideoTmixRuntime])),
    frame_index: 0,
    frame_time: 0.0,
    fps_num: 25,
    fps_den: 1,
  }
}

///|
fn vf_extra21_tmix_frames(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  frame_bytes : Int32,
  expected_hex : String,
) -> Unit raise {
  let input = vf_extra_hex(input_hex)
  let expected = vf_extra_values(vf_extra_hex(expected_hex))
  let operations = extract_parse_filters(filter)
  let state = vf_extra21_new_state(operations.length())
  let out : Array[Int] = []
  let count = input.length() / frame_bytes
  for i in 0..<count {
    state.frame_index = i
    let frame = input[i * frame_bytes:(i + 1) * frame_bytes].to_owned()
    let result = match
      video_filter_stateful(
        frame,
        width,
        height,
        layout,
        format,
        operations,
        state,
      ) {
      Ok(value) => value
      Err(message) =>
        fail(
          "\{filter} failed: \{message} (len=\{input.length()} fb=\{frame_bytes} i=\{i})",
        )
    }
    out.append(vf_extra_values(result.data))
  }
  assert_eq(out, expected, msg=filter)
}

///|
fn vf_extra21_check_dims(
  width : Int32,
  height : Int32,
  layout : VideoLayout,
  format : String,
  filter : String,
  input_hex : String,
  out_w : Int32,
  out_h : Int32,
  expected_hex : String,
) -> Unit raise {
  vf_extra_check_dims(
    width,
    height,
    layout,
    format,
    filter,
    input_hex,
    out_w,
    out_h,
    expected_hex,
  )
}

///|
test "hqx matches FFmpeg 9.0.2 references" {

  vf_extra21_check_dims(
    8,
    6,
    Packed(4),
    "bgra",
    "hqx=n=2",
    vf_extra21_hqx_input_8x6,
    16,
    12,
    vf_extra21_hqx_n2_bgra,
  )

  vf_extra21_check_dims(
    8,
    6,
    Packed(4),
    "bgra",
    "hqx",
    vf_extra21_hqx_input_8x6,
    24,
    18,
    vf_extra21_hqx_n3_bgra,
  )

  vf_extra21_check_dims(
    8,
    6,
    Packed(4),
    "bgra",
    "hqx=n=4",
    vf_extra21_hqx_input_8x6,
    32,
    24,
    vf_extra21_hqx_n4_bgra,
  )

  vf_extra21_check_dims(
    5,
    4,
    Packed(4),
    "bgra",
    "hqx=n=3",
    vf_extra21_hqx_input_5x4,
    15,
    12,
    vf_extra21_hqx_n3_small_bgra,
  )

}

///|
test "field matches FFmpeg 9.0.2 references" {

  vf_extra21_check_dims(
    8,
    6,
    vf_extra_yuv420,
    "yuv420p",
    "field=type=top",
    vf_extra21_field_input_yuv420_8x6,
    8,
    3,
    vf_extra21_field_top_yuv420_8x6,
  )

  vf_extra21_check_dims(
    8,
    8,
    vf_extra_yuv420,
    "yuv420p",
    "field=type=bottom",
    vf_extra21_field_input_yuv420_8x8,
    8,
    4,
    vf_extra21_field_bottom_yuv420_8x8,
  )

  vf_extra21_check_dims(
    6,
    5,
    vf_extra21_yuv444,
    "yuv444p",
    "field",
    vf_extra21_field_input_yuv444_6x5,
    6,
    3,
    vf_extra21_field_top_yuv444_6x5,
  )

  vf_extra21_check_dims(
    6,
    4,
    vf_extra21_yuv422,
    "yuv422p",
    "field=type=bottom",
    vf_extra21_field_input_yuv422_6x4,
    6,
    2,
    vf_extra21_field_bottom_yuv422_6x4,
  )

  vf_extra21_check_dims(
    6,
    8,
    vf_extra21_yuv420p10,
    "yuv420p10le",
    "field=type=top",
    vf_extra21_field_input_yuv420p10_6x8,
    6,
    4,
    vf_extra21_field_top_yuv420p10_6x8,
  )

  vf_extra21_check_dims(
    5,
    3,
    Packed(3),
    "rgb24",
    "field=type=top",
    vf_extra21_field_input_rgb24_5x3,
    5,
    2,
    vf_extra21_field_top_rgb24_5x3,
  )

  vf_extra21_check_dims(
    5,
    3,
    Packed(3),
    "rgb24",
    "field=type=bottom",
    vf_extra21_field_input_rgb24_5x3,
    5,
    1,
    vf_extra21_field_bottom_rgb24_5x3,
  )

  vf_extra21_check_dims(
    6,
    4,
    vf_extra21_gbrap,
    "gbrap",
    "field=top",
    vf_extra21_field_input_gbrap_6x4,
    6,
    2,
    vf_extra21_field_top_gbrap_6x4,
  )

  vf_extra21_check_dims(
    4,
    4,
    Packed(2),
    "gray16le",
    "field=type=bottom",
    vf_extra21_field_input_gray16_4x4,
    4,
    2,
    vf_extra21_field_bottom_gray16_4x4,
  )

}

///|
test "tmix matches FFmpeg 9.0.2 references" {

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f3_default,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3:weights=1|2|3",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f3_w123,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3:weights=1 2 3",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f3_w123_spaces,
  )

  vf_extra21_tmix_frames(
    4,
    4,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3:planes=1",
    vf_extra21_tmix_input_yuv420_4x4_4f,
    24,
    vf_extra21_tmix_yuv420_f3_planes1,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=2",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f2_default,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=2:weights=1|1:scale=0.5",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f2_scale,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3:weights=1|1|1:scale=0.5",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f3_scale,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=4:weights=2|4",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f4_w24,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=1",
    vf_extra21_tmix_input_yuv420_4x3_4f,
    20,
    vf_extra21_tmix_yuv420_f1,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv420,
    "yuv420p",
    "tmix=frames=3",
    vf_extra21_tmix_input_yuv420_4x3_1f,
    20,
    vf_extra21_tmix_yuv420_single_frame,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    Packed(3),
    "rgb24",
    "tmix=frames=3",
    vf_extra21_tmix_input_rgb24_4x2_3f,
    24,
    vf_extra21_tmix_rgb24_f3_default,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    Packed(3),
    "rgb24",
    "tmix=frames=3:weights=1|2|3",
    vf_extra21_tmix_input_rgb24_4x2_3f,
    24,
    vf_extra21_tmix_rgb24_f3_w123,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "tmix=frames=3",
    vf_extra21_tmix_input_yuv444p10_4x3_3f,
    72,
    vf_extra21_tmix_yuv444p10_f3_default,
  )

  vf_extra21_tmix_frames(
    4,
    3,
    vf_extra_yuv444p10,
    "yuv444p10le",
    "tmix=frames=3:weights=1|2|3",
    vf_extra21_tmix_input_yuv444p10_4x3_3f,
    72,
    vf_extra21_tmix_yuv444p10_f3_w123,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    vf_extra21_gbrap,
    "gbrap",
    "tmix=frames=3",
    vf_extra21_tmix_input_gbrap_4x2_3f,
    32,
    vf_extra21_tmix_gbrap_f3_default,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    vf_extra21_gbrap,
    "gbrap",
    "tmix=frames=3:weights=1|2|3:planes=3",
    vf_extra21_tmix_input_gbrap_4x2_3f,
    32,
    vf_extra21_tmix_gbrap_f3_planes3,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    Packed(4),
    "grayf32le",
    "tmix=frames=3",
    vf_extra21_tmix_input_grayf32_4x2_3f,
    32,
    vf_extra21_tmix_grayf32_f3_default,
  )

  vf_extra21_tmix_frames(
    4,
    2,
    Packed(4),
    "grayf32le",
    "tmix=frames=3:weights=1|2|3",
    vf_extra21_tmix_input_grayf32_4x2_3f,
    32,
    vf_extra21_tmix_grayf32_f3_w123,
  )

}

///|
test "hqx, field and tmix reject invalid options and formats" {

  assert_true(vf_extra_parse_fails("hqx=n=1"))

  assert_true(vf_extra_parse_fails("hqx=n=5"))

  assert_true(vf_extra_parse_fails("hqx=n=foo"))

  assert_true(vf_extra_parse_fails("hqx=unknown=1"))

  assert_true(vf_extra_parse_fails("hqx=2:4"))

  assert_true(vf_extra_parse_fails("field=type=left"))

  assert_true(vf_extra_parse_fails("field=type=top:bottom"))

  assert_true(vf_extra_parse_fails("field=unknown=1"))

  assert_true(vf_extra_parse_fails("tmix=frames=0"))

  assert_true(vf_extra_parse_fails("tmix=frames=1025"))

  assert_true(vf_extra_parse_fails("tmix=planes=16"))

  assert_true(vf_extra_parse_fails("tmix=planes=-1"))

  assert_true(vf_extra_parse_fails("tmix=scale=-1"))

  assert_true(vf_extra_parse_fails("tmix=scale=40000"))

  assert_true(vf_extra_parse_fails("tmix=scale=foo"))

  assert_true(vf_extra_parse_fails("tmix=weights=foo"))

  assert_true(vf_extra_parse_fails("tmix=weights=1|bad"))

  assert_true(vf_extra_parse_fails("tmix=unknown=1"))

  assert_true(vf_extra_parse_fails("tmix=1:2:3:4:5"))

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      Packed(4),
      "rgba",
      "hqx",
      vf_extra21_hqx_input_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      Packed(3),
      "rgb24",
      "hqx",
      vf_extra_input_rgb_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "hqx",
      vf_extra21_field_input_yuv420_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      8,
      6,
      vf_extra_yuv420,
      "yuv420p",
      "field=type=bottom",
      vf_extra21_field_input_yuv420_8x6,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      1,
      1,
      Packed(3),
      "rgb24",
      "field=type=bottom",
      vf_extra21_input_1x1_rgb24,
    ),
  )

  assert_true(
    vf_extra_filter_rejects(
      4,
      4,
      Packed(2),
      "gray16be",
      "tmix=frames=3",
      vf_extra21_field_input_gray16_4x4,
    ),
  )

}
///|
let vf_extra21_input_1x1_rgb24 : String = "000000"
