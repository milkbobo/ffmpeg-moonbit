///|
/// FFmpeg testsrc2 MPEG-2 packets without sequence headers, wrapped in AVI
/// with VCR2 and 32x32 coded dimensions. Hashes use FFmpeg's decoded output.
test "VCR2 decodes textured headerless I and P pictures like FFmpeg" {
  let first = m12v_b64(b"AAABAAAP//gAAAG1j//zQYAAAAEBI/nCMAaEIBgGE0CqhqSVmAz0lpSn5CEFFOlKeORvzb1ABqALgAwAYhhQaWQhqEFpJmxLAT4vBr7cMAxi8GksB4MdlnXNANUFowA6AqNAbBgYAHZSSG2SghJIeJQYlOAkNN4QP+e7YaUGgAlADcDLkLghADAByMxK4bgHQDbhow4lAZA+ATOobeSAJABoUANAwEIAYhpKL5QFywzANgMpJnSVkcY4F050rSnhJINvZANAB6G4AycorZADsAqwaVuYMxeJpYSgahCUsEoyHAS6/n4IQBgA/AdFkoC5Q3lF7gZKSgspOdBaEjCyk7mJ24dehAHIAyAGWQGJAdkxQ0YgC4Ff+ktmQhBSRqfx239QAaFANwQf6QKljQEJCJoYBQMAyUgYAHfAoQuUQwGyEfHpfI6OM/UhKrWAPUAYBBATJpWSAwJgYGE0oaWh+A6AbkJBRMAyhP53bcb23JPveAdADAA0JgDsDBRRSMeoMK3G8CgGQMPkZJLGgKACZ3MdVyhgCcsMAQgUAQoRsQyt0IDcpKEcssM5eS++KGfl8BTs362XAAAAAQIj+XgIAQwDCg8Ev/32gB2B4PIlnAQAhgGFB4Jf/vtADsDweRLykAh/9lgj/+pu0AUAhgMBgComAlgBhl8EmgOOHEe6gFQPB5EuWTQHHDiPdQCoHg8iX1IFCLyNcRMBD/yJgCrgA0TA")
  let second = m12v_b64(b"AAABAABX//uAAAABtYEf80GAAAABASKYAcigNHbmb+ANwO7HhRsA1FsQRDdtzHgDlRFUByBl//NE7HPu3gAfYcHmCySEVMBqABwc3Z054A9PYiBW/O3gAdE8imv/oA5Ijc/nKZ87+AB8sA2A9AHoD7mGK/X4AAABAiKMAbgNwAPqcA==")
  let dec = @mpeg12.Mpeg12Decoder::new_tagged("VCR2", 32, 32)
  let a = dec.decode(first)
  let b = dec.decode(second)
  assert_eq(a.length(), 1)
  assert_eq(b.length(), 1)
  assert_eq(m12v_md5(a[0].data), "c1a08c4fd593320559a3a6fc3d0c91fb")
  assert_eq(m12v_md5(b[0].data), "735827946fe7a2e28e47833c66f44a92")
  assert_true(!a[0].corrupt && !b[0].corrupt)
  assert_eq(dec.error_count(), 0)
}
