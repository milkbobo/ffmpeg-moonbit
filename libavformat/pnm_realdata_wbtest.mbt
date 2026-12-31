///|
/// PNM against FFmpeg 9.0.3. The references are in scratch/pnm_ref/gen.sh:
/// testsrc2 (16x12, and 4x2 and 6x4 ones) written by FFmpeg as PGM, PPM, PBM,
/// PAM and PGMYUV in each pixel format, the raw frames of the same pictures,
/// FFmpeg's frame checksums of those files, and of hand-written files with
/// ASCII samples, comments, CR LF line ends and unusual maximums.

///|
let pnm_ref_d_gray16_pgm_b64 = b"UDUKMTYgMTIKNjU1MzUKS/tL+0v7S/uWy5bL4sbixh05HTkdOR05aTRpNLQEtARL+0v7S/tL+5bLlsvixuLGHTkdOR05HTlpNGk0tAS0BEv7S/sStBK0JWglaDgcOBwHAwcDBwMHAxm3GbcsayxrS/tL+xK0ErQlaCVoOBw4HAcDBwMHAwcDGbcZtyxrLGtL+0v7ErQStCVoJWg4HDgcBwMHAwcDBwMZtxm3LGssa0v7S/sStBK0JWglaDgcOBwHAwcDBwMHAxm3GbcsayxrS/tL+xK0ErQlaCVol/aX9pf2l/YHAwcDGbcZt5f2l/ZL+0v7ErQStCVol/aX9jgcBwOX9pf2BwMZt5f2l/Ysa0v7S/sStBK0l/aX9jgcOBwHAwcDl/aX9pf2l/YsayxrS/tL+xK0ErSX9pf2OBw4HAcDBwOX9pf2l/aX9ixrLGtL+0v7ErQStJf2l/Y4HJf2l/YHA5f2l/aX9pf2LGuX9kv7S/sStBK0l/aX9jgcl/aX9gcDl/aX9pf2l/Ysa5f2"
let pnm_ref_d_gray16_raw_b64 = b"+0v7S/tL+0vLlsuWxuLG4jkdOR05HTkdNGk0aQS0BLT7S/tL+0v7S8uWy5bG4sbiOR05HTkdOR00aTRpBLQEtPtL+0u0ErQSaCVoJRw4HDgDBwMHAwcDB7cZtxlrLGss+0v7S7QStBJoJWglHDgcOAMHAwcDBwMHtxm3GWssayz7S/tLtBK0EmglaCUcOBw4AwcDBwMHAwe3GbcZayxrLPtL+0u0ErQSaCVoJRw4HDgDBwMHAwcDB7cZtxlrLGss+0v7S7QStBJoJWgl9pf2l/aX9pcDBwMHtxm3GfaX9pf7S/tLtBK0Emgl9pf2lxw4Awf2l/aXAwe3GfaX9pdrLPtL+0u0ErQS9pf2lxw4HDgDBwMH9pf2l/aX9pdrLGss+0v7S7QStBL2l/aXHDgcOAMHAwf2l/aX9pf2l2ssayz7S/tLtBK0EvaX9pccOPaX9pcDB/aX9pf2l/aXayz2l/tL+0u0ErQS9pf2lxw49pf2lwMH9pf2l/aX9pdrLPaX"
let pnm_ref_d_gray8_pgm_b64 = b"UDUKMTYgMTIKMjU1CkxMTEyWluLiHR0dHWlps7NMTExMlpbi4h0dHR1pabOzTEwTEyUlODgHBwcHGhosLExMExMlJTg4BwcHBxoaLCxMTBMTJSU4OAcHBwcaGiwsTEwTEyUlODgHBwcHGhosLExMExMlJZeXl5cHBxoal5dMTBMTJZeXOAeXlwcal5csTEwTE5eXODgHB5eXl5csLExMExOXlzg4BweXl5eXLCxMTBMTl5c4l5cHl5eXlyyXTEwTE5eXOJeXB5eXl5cslw=="
let pnm_ref_d_gray8_raw_b64 = b"TExMTJaW4uIdHR0daWmzs0xMTEyWluLiHR0dHWlps7NMTBMTJSU4OAcHBwcaGiwsTEwTEyUlODgHBwcHGhosLExMExMlJTg4BwcHBxoaLCxMTBMTJSU4OAcHBwcaGiwsTEwTEyUll5eXlwcHGhqXl0xMExMll5c4B5eXBxqXlyxMTBMTl5c4OAcHl5eXlywsTEwTE5eXODgHB5eXl5csLExMExOXlziXlweXl5eXLJdMTBMTl5c4l5cHl5eXlyyX"
let pnm_ref_d_monowhite_pbm_b64 = b"UDQKMTYgMTIK1Pyquv//rv7//7r6/X2qqvfHuur3V6rq"
let pnm_ref_d_monowhite_raw_b64 = b"1Pyquv//rv7//7r6/X2qqvfHuur3V6rq"
let pnm_ref_d_rgb24_ppm_b64 = b"UDYKMTYgMTIKMjU1Cv0AAP0AAP0AAP0AAAD+AAD+AP39AP39AAAA/gAA/gAA/gAA/v4A/f4A/QD//wD///0AAP0AAP0AAP0AAAD+AAD+AP39AP39AAAA/gAA/gAA/gAA/v4A/f4A/QD//wD///0AAP0AAD4AAD4AAAA+AAA+AD09AD09AAAAPgAAPgAAPgAAPj0APT0APQA+PgA+Pv0AAP0AAD4AAD4AAAA+AAA+AD09AD09AAAAPgAAPgAAPgAAPj0APT0APQA+PgA+Pv0AAP0AAD4AAD4AAAA+AAA+AD09AD09AAAAPgAAPgAAPgAAPj0APT0APQA+PgA+Pv0AAP0AAD4AAD4AAAA+AAA+AD09AD09AAAAPgAAPgAAPgAAPj0APT0APQA+PgA+Pv0AAP0AAD4AAD4AACMxACMxAOaGF+aGF+OCNOOCNBoADBoADE8ADk8ADtqJKtqJKv0AAP0AAD4AAD4AACMxAJWjVuaGF4YmAFIAAOOCNKuKnRoADE8ADs18jNqJKm8eAP0AAP0AAD4AAD4AAP5/AP5/AD09AD09AAAAPgAAPv5/AP5/AP5/AP5/AAA+PgA+Pv0AAP0AAD4AAD4AAP5/AP5/AD09AD09AAAAPgAAPv5/AP5/AP5/AP5/AAA+PgA+Pv0AAP0AAD4AAD4AAP5/AP5/AG4uAM6OLsaHaDUAAP5/AP5/AP5/AP5/AEgpALOUVP0AAP0AAD4AAD4AAP5/AP5/AG4uAM6OLsaHaDUAAP5/AP5/AP5/AP5/AEgpALOUVA=="
let pnm_ref_d_rgb24_raw_b64 = b"/QAA/QAA/QAA/QAAAP4AAP4A/f0A/f0AAAD+AAD+AAD+AAD+/gD9/gD9AP//AP///QAA/QAA/QAA/QAAAP4AAP4A/f0A/f0AAAD+AAD+AAD+AAD+/gD9/gD9AP//AP///QAA/QAAPgAAPgAAAD4AAD4APT0APT0AAAA+AAA+AAA+AAA+PQA9PQA9AD4+AD4+/QAA/QAAPgAAPgAAAD4AAD4APT0APT0AAAA+AAA+AAA+AAA+PQA9PQA9AD4+AD4+/QAA/QAAPgAAPgAAAD4AAD4APT0APT0AAAA+AAA+AAA+AAA+PQA9PQA9AD4+AD4+/QAA/QAAPgAAPgAAAD4AAD4APT0APT0AAAA+AAA+AAA+AAA+PQA9PQA9AD4+AD4+/QAA/QAAPgAAPgAAIzEAIzEA5oYX5oYX44I044I0GgAMGgAMTwAOTwAO2okq2okq/QAA/QAAPgAAPgAAIzEAlaNW5oYXhiYAUgAA44I0q4qdGgAMTwAOzXyM2okqbx4A/QAA/QAAPgAAPgAA/n8A/n8APT0APT0AAAA+AAA+/n8A/n8A/n8A/n8AAD4+AD4+/QAA/QAAPgAAPgAA/n8A/n8APT0APT0AAAA+AAA+/n8A/n8A/n8A/n8AAD4+AD4+/QAA/QAAPgAAPgAA/n8A/n8Abi4Azo4uxodoNQAA/n8A/n8A/n8A/n8ASCkAs5RU/QAA/QAAPgAAPgAA/n8A/n8Abi4Azo4uxodoNQAA/n8A/n8A/n8A/n8ASCkAs5RU"
let pnm_ref_d_rgb48_ppm_b64 = b"UDYKMTYgMTIKNjU1MzUK/PwAAAAA/PwAAAAA/PwAAAAA/PwAAAAAAAD+/gAAAAD+/gAA/f3+/gAA/f3+/gAAAAAAAP39AAAAAP39AAAAAP39AAAAAP39/f0AAPz8/f0AAPz8AAD+/v7+AAD+/v7+/PwAAAAA/PwAAAAA/PwAAAAA/PwAAAAAAAD+/gAAAAD+/gAA/f3+/gAA/f3+/gAAAAAAAP39AAAAAP39AAAAAP39AAAAAP39/f0AAPz8/f0AAPz8AAD+/v7+AAD+/v7+/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAIiIxMQAAIiIxMQAA5eWGhhcX5eWGhhcX4uKDgzMz4uKDgzMzGhoAAAsLGhoAAAsLT08AAA8PT08AAA8P2dmKiikp2dmKiikp/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAIiIxMQAAlJSkpFZW5eWGhhcXhYUnJwAAUlIAAAAA4uKDgzMzq6uKipubGhoAAAsLT08AAA8PzMx8fIyM2dmKiikpbm4fHwAA/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAAAAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAAAAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAbm4vLwAAzc2Pjy0txcWGhmdnNTUAAAAA/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAASEgqKgAAs7OWllNT/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAbm4vLwAAzc2Pjy0txcWGhmdnNTUAAAAA/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAASEgqKgAAs7OWllNT"
let pnm_ref_d_rgb48_raw_b64 = b"/PwAAAAA/PwAAAAA/PwAAAAA/PwAAAAAAAD+/gAAAAD+/gAA/f3+/gAA/f3+/gAAAAAAAP39AAAAAP39AAAAAP39AAAAAP39/f0AAPz8/f0AAPz8AAD+/v7+AAD+/v7+/PwAAAAA/PwAAAAA/PwAAAAA/PwAAAAAAAD+/gAAAAD+/gAA/f3+/gAA/f3+/gAAAAAAAP39AAAAAP39AAAAAP39AAAAAP39/f0AAPz8/f0AAPz8AAD+/v7+AAD+/v7+/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAAAA9PQAAAAA9PQAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+AAAAAD4+AAAAAD4+PDwAADw8PDwAADw8AAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAIiIxMQAAIiIxMQAA5eWGhhcX5eWGhhcX4uKDgzMz4uKDgzMzGhoAAAsLGhoAAAsLT08AAA8PT08AAA8P2dmKiikp2dmKiikp/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAAIiIxMQAAlJSkpFZW5eWGhhcXhYUnJwAAUlIAAAAA4uKDgzMzq6uKipubGhoAAAsLT08AAA8PzMx8fIyM2dmKiikpbm4fHwAA/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAAAAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAPDw+PgAAPDw+PgAAAAAAAD4+AAAAAD4+/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAAAAA+Pj09AAA+Pj09/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAbm4vLwAAzc2Pjy0txcWGhmdnNTUAAAAA/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAASEgqKgAAs7OWllNT/PwAAAAA/PwAAAAAPT0AAAAAPT0AAAAA/f1/fwAA/f1/fwAAbm4vLwAAzc2Pjy0txcWGhmdnNTUAAAAA/f1/fwAA/f1/fwAA/f1/fwAA/f1/fwAASEgqKgAAs7OWllNT"
let pnm_ref_d_yuv420p_pgmyuv_b64 = b"UDUKMTYgMTgKMjU1ClFRUVGRkdLSKSkpKWpqqqpRUVFRkZHS0ikpKSlqaqqqUVEgIDAwQEAWFhYWJiY2NlFRICAwMEBAFhYWFiYmNjZRUSAgMDBAQBYWFhYmJjY2UVEgIDAwQEAWFhYWJiY2NlFRICAwMJKSkpIWFiYmkpJRUSAgMJKSQBaSkhYmkpI2UVEgIJKSQEAWFpKSkpI2NlFRICCSkkBAFhaSkpKSNjZRUSAgkpJAkpIWkpKSkjaSUVEgIJKSQJKSFpKSkpI2klpaNhDw8Mqm8PAikm5u3hBad25knJySifCcaYR8fJdkWnduZJyckonwnGmEfHyXZFp3YEFPg3tK8Jx/srCNoqpadzVknDU1ifCcwYR8wcFkWnc1TGk1NV/wnMGjnsHBkg=="
let pnm_ref_d_yuv420p_raw_b64 = b"UVFRUZGR0tIpKSkpamqqqlFRUVGRkdLSKSkpKWpqqqpRUSAgMDBAQBYWFhYmJjY2UVEgIDAwQEAWFhYWJiY2NlFRICAwMEBAFhYWFiYmNjZRUSAgMDBAQBYWFhYmJjY2UVEgIDAwkpKSkhYWJiaSklFRICAwkpJAFpKSFiaSkjZRUSAgkpJAQBYWkpKSkjY2UVEgIJKSQEAWFpKSkpI2NlFRICCSkkCSkhaSkpKSNpJRUSAgkpJAkpIWkpKSkjaSWlo2EPDwyqZad25knJySiVp3bmScnJKJWndgQU+De0padzVknDU1iVp3NUxpNTVf8PAikm5u3hDwnGmEfHyXZPCcaYR8fJdk8Jx/srCNoqrwnMGEfMHBZPCcwaOewcGS"
let pnm_ref_d_yuv420p16_pgmyuv_b64 = b"UDUKMTYgMTgKNjU1MzUKUQBRAFEAUQCRAJEA0gDSACkAKQApACkAagBqAKoAqgBRAFEAUQBRAJEAkQDSANIAKQApACkAKQBqAGoAqgCqAFEAUQAgACAAMAAwAEAAQAAWABYAFgAWACYAJgA2ADYAUQBRACAAIAAwADAAQABAABYAFgAWABYAJgAmADYANgBRAFEAIAAgADAAMABAAEAAFgAWABYAFgAmACYANgA2AFEAUQAgACAAMAAwAEAAQAAWABYAFgAWACYAJgA2ADYAUQBRACAAIAAwADAAkgCSAJIAkgAWABYAJgAmAJIAkgBRAFEAIAAgADAAkgCSAEAAFgCSAJIAFgAmAJIAkgA2AFEAUQAgACAAkgCSAEAAQAAWABYAkgCSAJIAkgA2ADYAUQBRACAAIACSAJIAQABAABYAFgCSAJIAkgCSADYANgBRAFEAIAAgAJIAkgBAAJIAkgAWAJIAkgCSAJIANgCSAFEAUQAgACAAkgCSAEAAkgCSABYAkgCSAJIAkgA2AJIAWgBaADYAEADwAPAAygCmAPAA8AAiAJIAbgBuAN4AEABaAHcAbgBkAJwAnACSAIkA8ACcAGkAhAB8AHwAlwBkAFoAdwBuAGQAnACcAJIAiQDwAJwAaQCEAHwAfACXAGQAWgB3AGAAQQBPAIMAewBKAPAAnAB/ALIAsACNAKIAqgBaAHcANQBkAJwANQA1AIkA8ACcAMEAhAB8AMEAwQBkAFoAdwA1AEwAaQA1ADUAXwDwAJwAwQCjAJ4AwQDBAJIA"
let pnm_ref_d_yuv420p16_raw_b64 = b"AFEAUQBRAFEAkQCRANIA0gApACkAKQApAGoAagCqAKoAUQBRAFEAUQCRAJEA0gDSACkAKQApACkAagBqAKoAqgBRAFEAIAAgADAAMABAAEAAFgAWABYAFgAmACYANgA2AFEAUQAgACAAMAAwAEAAQAAWABYAFgAWACYAJgA2ADYAUQBRACAAIAAwADAAQABAABYAFgAWABYAJgAmADYANgBRAFEAIAAgADAAMABAAEAAFgAWABYAFgAmACYANgA2AFEAUQAgACAAMAAwAJIAkgCSAJIAFgAWACYAJgCSAJIAUQBRACAAIAAwAJIAkgBAABYAkgCSABYAJgCSAJIANgBRAFEAIAAgAJIAkgBAAEAAFgAWAJIAkgCSAJIANgA2AFEAUQAgACAAkgCSAEAAQAAWABYAkgCSAJIAkgA2ADYAUQBRACAAIACSAJIAQACSAJIAFgCSAJIAkgCSADYAkgBRAFEAIAAgAJIAkgBAAJIAkgAWAJIAkgCSAJIANgCSAFoAWgA2ABAA8ADwAMoApgBaAHcAbgBkAJwAnACSAIkAWgB3AG4AZACcAJwAkgCJAFoAdwBgAEEATwCDAHsASgBaAHcANQBkAJwANQA1AIkAWgB3ADUATABpADUANQBfAPAA8AAiAJIAbgBuAN4AEADwAJwAaQCEAHwAfACXAGQA8ACcAGkAhAB8AHwAlwBkAPAAnAB/ALIAsACNAKIAqgDwAJwAwQCEAHwAwQDBAGQA8ACcAMEAowCeAMEAwQCS"
let pnm_ref_h_ascii_pgm_b64 = b"UDIKIyBhIGNvbW1lbnQKNCAyCjE1CjAgMSAyIDMgNCA1IDYgNwo="
let pnm_ref_h_crlf_pgm_b64 = b"UDUNCjQgMg0KMjU1DQoBAgMEBQYHCA=="
let pnm_ref_h_m100_pgm_b64 = b"UDUKNCAyCjEwMAoBCiVALT9kKg=="
let pnm_ref_h_m1000_ppm_b64 = b"UDYKNCAyCjEwMDAKAAEACgBVAQAEKwL/CAAAP38BAArlEwkMVQkCAxMSLAEA//8AAAgAAQIDBAUGBwgJ"
let pnm_ref_h_m70000_pgm_b64 = b"UDUKNCAyCjcwMDAwCgECAwQFBgcI"
let pnm_ref_h_p1_pbm_b64 = b"UDEKNCAyCjAgMSAxIDAgMSAwIDAgMQo="
let pnm_ref_h_p3_ppm_b64 = b"UDMKNCAyCjI1NQowIDEwIDIwIDMwIDQwIDUwIDYwIDcwIDgwIDkwIDEwMCAxMTAgMTIwIDEzMCAxNDAgMTUwIDE2MCAxNzAgMTgwIDE5MCAyMDAgMjEwIDIyMCAyMzAK"
let pnm_ref_h_p4_pbm_b64 = b"UDQKNCAyCqBoDYEK"
let pnm_ref_h_p7g_pam_b64 = b"UDcKV0lEVEggNApIRUlHSFQgMgpERVBUSCAxCk1BWFZBTCAyMDAKVFVQTFRZUEUgR1JBWVNDQUxFCkVOREhEUgoBQiv/gAEq/wo="
let pnm_ref_h_p7m_pam_b64 = b"UDcKV0lEVEggNApIRUlHSFQgMgpERVBUSCAxCk1BWFZBTCAxClRVUExUWVBFIEdSQVlTQ0FMRQpFTkRIRFIKMCAxIDEgMCAxIDAgMCAxCg=="
let pnm_ref_h_p7rgb_pam_b64 = b"UDcKV0lEVEggNApIRUlHSFQgMgpERVBUSCAzCk1BWFZBTCAyNTUKVFVQTEVUWVBFIFJHQgpFTkRIRFIKAQIDBAUGBwgJCgsMDQ4PEBESExQVFhcK"
let pnm_ref_h_yuv10_pgmyuv_b64 = b"UDUKNCA2CjEwMjMKAAEACgEABCsC/wgAAD9/AQAK5RMJAAMA/wkJAQHlnAABAAoBAAQrAv8IAAA/fwEACuUTCQADAP8JCQEB5ZwK"
let pnm_ref_o_monowhite_pbm_b64 = b"UDQKNCAyCvW6"
let pnm_ref_o_monowhite_raw_b64 = b"9bo="
let pnm_ref_o_yuv420p_pgmyuv_b64 = b"UDUKNiA2CjI1NQpRUdLSampRUdLSampRUUBAJiZRUUBAJiZaEMrwkt5aZJLwhJc="
let pnm_ref_o_yuv420p_raw_b64 = b"UVHS0mpqUVHS0mpqUVFAQCYmUVFAQCYmWhDKWmSS8JLe8ISX"
let pnm_ref_p_gray8a_pam_b64 = b"UDcKV0lEVEggMTYKSEVJR0hUIDEyCkRFUFRIIDIKTUFYVkFMIDI1NQpUVVBMVFlQRSBHUkFZU0NBTEVfQUxQSEEKRU5ESERSCkz/TP9M/0z/lv+W/+L/4v8d/x3/Hf8d/2n/af+z/7P/TP9M/0z/TP+W/5b/4v/i/x3/Hf8d/x3/af9p/7P/s/9M/0z/E/8T/yX/Jf84/zj/B/8H/wf/B/8a/xr/LP8s/0z/TP8T/xP/Jf8l/zj/OP8H/wf/B/8H/xr/Gv8s/yz/TP9M/xP/E/8l/yX/OP84/wf/B/8H/wf/Gv8a/yz/LP9M/0z/E/8T/yX/Jf84/zj/B/8H/wf/B/8a/xr/LP8s/0z/TP8T/xP/Jf8l/5f/l/+X/5f/B/8H/xr/Gv+X/5f/TP9M/xP/E/8l/5f/l/84/wf/l/+X/wf/Gv+X/5f/LP9M/0z/E/8T/5f/l/84/zj/B/8H/5f/l/+X/5f/LP8s/0z/TP8T/xP/l/+X/zj/OP8H/wf/l/+X/5f/l/8s/yz/TP9M/xP/E/+X/5f/OP+X/5f/B/+X/5f/l/+X/yz/l/9M/0z/E/8T/5f/l/84/5f/l/8H/5f/l/+X/5f/LP+X/w=="
let pnm_ref_p_rgba_pam_b64 = b"UDcKV0lEVEggMTYKSEVJR0hUIDEyCkRFUFRIIDQKTUFYVkFMIDI1NQpUVVBMVFlQRSBSR0JfQUxQSEEKRU5ESERSCv0AAP/9AAD//QAA//0AAP8A/gD/AP4A//39AP/9/QD/AAD+/wAA/v8AAP7/AAD+//4A/f/+AP3/AP///wD////9AAD//QAA//0AAP/9AAD/AP4A/wD+AP/9/QD//f0A/wAA/v8AAP7/AAD+/wAA/v/+AP3//gD9/wD///8A/////QAA//0AAP8+AAD/PgAA/wA+AP8APgD/PT0A/z09AP8AAD7/AAA+/wAAPv8AAD7/PQA9/z0APf8APj7/AD4+//0AAP/9AAD/PgAA/z4AAP8APgD/AD4A/z09AP89PQD/AAA+/wAAPv8AAD7/AAA+/z0APf89AD3/AD4+/wA+Pv/9AAD//QAA/z4AAP8+AAD/AD4A/wA+AP89PQD/PT0A/wAAPv8AAD7/AAA+/wAAPv89AD3/PQA9/wA+Pv8APj7//QAA//0AAP8+AAD/PgAA/wA+AP8APgD/PT0A/z09AP8AAD7/AAA+/wAAPv8AAD7/PQA9/z0APf8APj7/AD4+//0AAP/9AAD/PgAA/z4AAP8jMQD/IzEA/+aGF//mhhf/44I0/+OCNP8aAAz/GgAM/08ADv9PAA7/2okq/9qJKv/9AAD//QAA/z4AAP8+AAD/IzEA/5WjVv/mhhf/hiYA/1IAAP/jgjT/q4qd/xoADP9PAA7/zXyM/9qJKv9vHgD//QAA//0AAP8+AAD/PgAA//5/AP/+fwD/PT0A/z09AP8AAD7/AAA+//5/AP/+fwD//n8A//5/AP8APj7/AD4+//0AAP/9AAD/PgAA/z4AAP/+fwD//n8A/z09AP89PQD/AAA+/wAAPv/+fwD//n8A//5/AP/+fwD/AD4+/wA+Pv/9AAD//QAA/z4AAP8+AAD//n8A//5/AP9uLgD/zo4u/8aHaP81AAD//n8A//5/AP/+fwD//n8A/0gpAP+zlFT//QAA//0AAP8+AAD/PgAA//5/AP/+fwD/bi4A/86OLv/Gh2j/NQAA//5/AP/+fwD//n8A//5/AP9IKQD/s5RU/w=="
let pnm_ref_p_rgba64_pam_b64 = b"UDcKV0lEVEggMTYKSEVJR0hUIDEyCkRFUFRIIDQKTUFYVkFMIDY1NTM1ClRVUExUWVBFIFJHQl9BTFBIQQpFTkRIRFIK/nMAAAAA///+cwAAAAD/////AAAAAP////8AAAAA//8AAP//AAD//wAA//8AAP///////wAA////////AAD//wAAAAD/////AAAAAP////8AAAAA/////wAAAAD///////8AAP///////wAA/////wAA////////AAD////////+cwAAAAD///5zAAAAAP//5CoKrgqA///kKgquCoD//xZl8AEXFf//FmXwARcV///6P/rsITD///o/+uwhMP//BMMEF93R//8EwwQX3dH//wTDBBfd0f//BMMEF93R///onQ8C5+3//+idDwLn7f//Gtj0VfSC//8a2PRV9IL///5zAAAAAP///nMAAAAA//9etgAAAAD//162AAAAAP//AABRqgAA//8AAFGqAAD//0OCRKYAAP//Q4JEpgAA//8AAAAAZyT//wAAAABnJP//AAAAAGck//8AAAAAZyT//1jcAABYYP//WNwAAFhg//8AAEzRTBn//wAATNFMGf///nMAAAAA///+cwAAAAD//zP/BDQFa///M/8ENAVr//8JIziiC0n//wkjOKILSf//OlQ+dQ+1//86VD51D7X//wApAW41g///ACkBbjWD//8BugE0MpL//wG6ATQykv//NEMGmDWv//80QwaYNa///we/O5U9B///B787lT0H///+cwAAAAD///5zAAAAAP//O44A/gId//87jgD+Ah3//wDEPdMGgv//AMQ90waC//83ckECCiL//zdyQQIKIv//AAAA5kfU//8AAADmR9T//wAAADc++P//AAAANz74//85qQIaPqz//zmpAho+rP//AABAnEd+//8AAECcR37///5zAAAAAP///nMAAAAA//8/UgAAAHr//z9SAAAAev//BQ09agAA//8FDT1qAAD//0/uOeoAAP//T+456gAA//8UjwAAGh3//xSPAAAaHf//BAkAADks//8ECQAAOSz//0CqAAA4Cv//QKoAADgK//8abDe9H9f//xpsN70f1////nMAAAAA///+cwAAAAD//z9SAAAAev//P1IAAAB6//8TTzhbAAD//xNPOFsAAP//3cmKcCFS///dyYpwIVL//9lfhRlIZ///2V+FGUhn//8O9gAAJQr//w72AAAlCv//R/oAACVQ//9H+gAAJVD//8wejoI6tP//zB6Ogjq0///+cwAAAAD///5zAAAAAP//P1IAAAB6//8/UgAAAHr//z0CKb4AAP//rx+b20IE///cZYrhIq7//3zqK2YAAP//R3UAAAAA///X2IVQS0r//8ALiM13v///L6gAAAAA//9b4ABpAAD//9mifixrYP//yg6PGT0V//9e7SP4AAD///5zAAAAAP///nMAAAAA//8/UgAAAHr//z9SAAAAev//6buHYhG3///pu4diEbf//0vBOz8AAP//S8E7PwAA//8P+gAAIs7//w/6AAAizv//7kGCSiAX///uQYJKIBf///Uaf3Icxf//9Rp/chzF//8UOTmBJv///xQ5OYEm/////nMAAAAA///+cwAAAAD//z9SAAAAev//P1IAAAB6/////3zNAAD/////fM0AAP//QpU+QQAA//9ClT5BAAD//wUeAAA2vf//BR4AADa9/////37sAAD/////fuwAAP////+AGgAA/////4AaAAD//wW3PcM3JP//Bbc9wzck///+cwAAAAD///5zAAAAAP//P1IAAAB6//8/UgAAAHr/////fuEAAP////9+4QAA//9jLzPUAAD//8Kqk1A6v///uWeJ94Mx//8pAwAAAAD/////f5UAAP////9/lQAA/////3/5AAD/////f/kAAP//Nj8v5QAA//+hX5sGal////5zAAAAAP///nMAAAAA//8/UgAAAHr//z9SAAAAev///x9/6QAW////H3/pABb//3PvLnkAAP//02qN9Spk///L14dZYEr//ztzAAAAAP///x9/6QAW////H3/pABb///8ff+kAFv///x9/6QAW//9PLijGAAD//7pOk+dNpv//"
let pnm_ref_p_ya16_pam_b64 = b"UDcKV0lEVEggMTYKSEVJR0hUIDEyCkRFUFRIIDIKTUFYVkFMIDY1NTM1ClRVUExUWVBFIEdSQVlTQ0FMRV9BTFBIQQpFTkRIRFIKTAP//0wD//9MA///TAP//5bS//+W0v//4s3//+LN//8dQf//HUH//x1B//8dQf//aTz//2k8//+0DP//tAz//0wD//9MA///TAP//0wD//+W0v//ltL//+LN///izf//HUH//x1B//8dQf//HUH//2k8//9pPP//tAz//7QM//9MA///TAP//xK7//8Su///JW///yVv//84I///OCP//wcL//8HC///Bwv//wcL//8Zv///Gb///yxz//8sc///TAP//0wD//8Su///Erv//yVv//8lb///OCP//zgj//8HC///Bwv//wcL//8HC///Gb///xm///8sc///LHP//0wD//9MA///Erv//xK7//8lb///JW///zgj//84I///Bwv//wcL//8HC///Bwv//xm///8Zv///LHP//yxz//9MA///TAP//xK7//8Su///JW///yVv//84I///OCP//wcL//8HC///Bwv//wcL//8Zv///Gb///yxz//8sc///TAP//0wD//8Su///Erv//yVv//8lb///l/7//5f+//+X/v//l/7//wcL//8HC///Gb///xm///+X/v//l/7//0wD//9MA///Erv//xK7//8lb///l/7//5f+//84I///Bwv//5f+//+X/v//Bwv//xm///+X/v//l/7//yxz//9MA///TAP//xK7//8Su///l/7//5f+//84I///OCP//wcL//8HC///l/7//5f+//+X/v//l/7//yxz//8sc///TAP//0wD//8Su///Erv//5f+//+X/v//OCP//zgj//8HC///Bwv//5f+//+X/v//l/7//5f+//8sc///LHP//0wD//9MA///Erv//xK7//+X/v//l/7//zgj//+X/v//l/7//wcL//+X/v//l/7//5f+//+X/v//LHP//5f+//9MA///TAP//xK7//8Su///l/7//5f+//84I///l/7//5f+//8HC///l/7//5f+//+X/v//l/7//yxz//+X/v//"

///|
fn pnm_ref(name : String) -> Bytes raise {
  let b64 = match name {
    "d_gray16.pgm" => pnm_ref_d_gray16_pgm_b64
    "d_gray16.raw" => pnm_ref_d_gray16_raw_b64
    "d_gray8.pgm" => pnm_ref_d_gray8_pgm_b64
    "d_gray8.raw" => pnm_ref_d_gray8_raw_b64
    "d_monowhite.pbm" => pnm_ref_d_monowhite_pbm_b64
    "d_monowhite.raw" => pnm_ref_d_monowhite_raw_b64
    "d_rgb24.ppm" => pnm_ref_d_rgb24_ppm_b64
    "d_rgb24.raw" => pnm_ref_d_rgb24_raw_b64
    "d_rgb48.ppm" => pnm_ref_d_rgb48_ppm_b64
    "d_rgb48.raw" => pnm_ref_d_rgb48_raw_b64
    "d_yuv420p.pgmyuv" => pnm_ref_d_yuv420p_pgmyuv_b64
    "d_yuv420p.raw" => pnm_ref_d_yuv420p_raw_b64
    "d_yuv420p16.pgmyuv" => pnm_ref_d_yuv420p16_pgmyuv_b64
    "d_yuv420p16.raw" => pnm_ref_d_yuv420p16_raw_b64
    "h_ascii.pgm" => pnm_ref_h_ascii_pgm_b64
    "h_crlf.pgm" => pnm_ref_h_crlf_pgm_b64
    "h_m100.pgm" => pnm_ref_h_m100_pgm_b64
    "h_m1000.ppm" => pnm_ref_h_m1000_ppm_b64
    "h_m70000.pgm" => pnm_ref_h_m70000_pgm_b64
    "h_p1.pbm" => pnm_ref_h_p1_pbm_b64
    "h_p3.ppm" => pnm_ref_h_p3_ppm_b64
    "h_p4.pbm" => pnm_ref_h_p4_pbm_b64
    "h_p7g.pam" => pnm_ref_h_p7g_pam_b64
    "h_p7m.pam" => pnm_ref_h_p7m_pam_b64
    "h_p7rgb.pam" => pnm_ref_h_p7rgb_pam_b64
    "h_yuv10.pgmyuv" => pnm_ref_h_yuv10_pgmyuv_b64
    "o_monowhite.pbm" => pnm_ref_o_monowhite_pbm_b64
    "o_monowhite.raw" => pnm_ref_o_monowhite_raw_b64
    "o_yuv420p.pgmyuv" => pnm_ref_o_yuv420p_pgmyuv_b64
    "o_yuv420p.raw" => pnm_ref_o_yuv420p_raw_b64
    "p_gray8a.pam" => pnm_ref_p_gray8a_pam_b64
    "p_rgba.pam" => pnm_ref_p_rgba_pam_b64
    "p_rgba64.pam" => pnm_ref_p_rgba64_pam_b64
    "p_ya16.pam" => pnm_ref_p_ya16_pam_b64
    _ => fail("no such reference: \{name}")
  }
  @libavutil.av_base64_decode(b64, 65536).unwrap()
}

///|
fn pnm_md5(data : Bytes) -> String {
  let digest = FixedArray::make(16, b'\x00')
  @libavutil.av_md5_sum(digest, data, data.length())
  let hex = "0123456789abcdef"
  let text = StringBuilder()
  for byte in digest {
    text.write_char(hex.get_char((byte.to_int() >> 4) & 15).unwrap())
    text.write_char(hex.get_char(byte.to_int() & 15).unwrap())
  }
  text.to_string()
}

///|
/// Decode a reference file and compare the picture with FFmpeg's frame. A
/// `monoblack` frame of FFmpeg is checksummed as gray (255 for a set bit).
fn pnm_check_decode(
  name : String,
  width : Int32,
  height : Int32,
  size : Int,
  pix_fmt : String,
  md5 : String,
  yuv : Bool,
) -> Unit raise {
  let image = @libavcodec.av_pnm_decode(pnm_ref(name), yuv=yuv).unwrap()
  assert_eq(image.width, width)
  assert_eq(image.height, height)
  assert_eq(image.pix_fmt, pix_fmt)
  let frame = if pix_fmt == "monoblack" {
    let out : Array[Byte] = []
    let row = ((width.to_int() + 7) / 8)
    for y in 0..<height.to_int() {
      for x in 0..<width.to_int() {
        out.push(if (image.data[y * row + x / 8].to_int() & (128 >> (x % 8))) != 0 {
          255
        } else {
          0
        })
      }
    }
    Bytes::from_array(out)
  } else {
    image.data
  }
  assert_eq(frame.length(), size)
  assert_eq(pnm_md5(frame), md5)
}

///|
/// Encode the raw frame of a reference picture and compare with the file
/// FFmpeg wrote from it.
fn pnm_check_encode(
  file : String,
  raw : String,
  width : Int32,
  height : Int32,
  pix_fmt : String,
  md5 : String,
) -> Unit raise {
  let frame = pnm_ref(raw)
  let image : @libavcodec.PnmImage = {
    width,
    height,
    pix_fmt,
    bit_depth: 8,
    data: frame,
  }
  assert_eq(@libavcodec.av_pnm_encode(image).unwrap(), pnm_ref(file))
  // and the file decodes back to the frame
  assert_eq(
    @libavcodec.av_pnm_decode(pnm_ref(file), yuv=pix_fmt.has_prefix("yuv"))
    .unwrap()
    .data,
    frame,
  )
  assert_eq(pnm_md5(frame), md5)
}

///|
test "pnm: FFmpeg's files decode to FFmpeg's frames" {
  pnm_check_decode("h_ascii.pgm", 4, 2, 8, "gray8", "3ba0b50e0b22e80cfad5d2713d34cff9", false)
  pnm_check_decode("h_crlf.pgm", 4, 2, 8, "gray8", "f3c6331a77e8dd41c9185e7e372ac426", false)
  pnm_check_decode("h_m100.pgm", 4, 2, 8, "gray8", "30d0a60701f44f630186ef507558550d", false)
  pnm_check_decode("h_m70000.pgm", 4, 2, 8, "gray8", "0ee0646c1c77d8131cc8f4ee65c7673b", false)
  pnm_check_decode("h_p1.pbm", 4, 2, 2, "monowhite", "788f830c0b3e89f3c1ee879b46f5bb8b", false)
  pnm_check_decode("h_p4.pbm", 4, 2, 2, "monowhite", "e51a9a5a2e592e6b6fe5d703e9675a79", false)
  pnm_check_decode("h_p3.ppm", 4, 2, 24, "rgb24", "09bbb5c599a029341e684679a997cbe6", false)
  pnm_check_decode("h_m1000.ppm", 4, 2, 48, "rgb48", "c821887cfb0d696d8b35b4fe3923de9c", false)
  pnm_check_decode("h_p7g.pam", 4, 2, 8, "gray8", "2c48c791bca05a557a6d3e6c961c5799", false)
  pnm_check_decode("h_p7m.pam", 4, 2, 8, "monoblack", "6d4833ef8d7b47c12230331f3702a014", false)
  pnm_check_decode("h_p7rgb.pam", 4, 2, 24, "rgb24", "658c03341ec6895ca756abee919ceef0", false)
  pnm_check_decode("h_yuv10.pgmyuv", 4, 4, 48, "yuv420p10", "4a860b7dc76b1ad141192abb01949ec1", true)
  pnm_check_decode("d_gray8.pgm", 16, 12, 192, "gray8", "2f17e22bd09c1e2e1913eeabc94f48f4", false)
  pnm_check_decode("d_gray16.pgm", 16, 12, 384, "gray16", "ad1fcfbe6eb84d636b75b9d94417df06", false)
  pnm_check_decode("d_rgb24.ppm", 16, 12, 576, "rgb24", "721a55fd2cf1e98304d7fc9c3524b2d4", false)
  pnm_check_decode("d_rgb48.ppm", 16, 12, 1152, "rgb48", "c21c6479b86bac3034e2f9adddfc2794", false)
  pnm_check_decode("d_monowhite.pbm", 16, 12, 24, "monowhite", "49a8b25529fe1bfa060a464cc1df6e26", false)
  pnm_check_decode("d_yuv420p.pgmyuv", 16, 12, 288, "yuv420p", "5fe2bdb1b5850d5294d5c55c5affbf66", true)
  pnm_check_decode("d_yuv420p16.pgmyuv", 16, 12, 576, "yuv420p16", "4d8dd67d3a04d3c09d1e03e2b2509957", true)
  pnm_check_decode("o_monowhite.pbm", 4, 2, 2, "monowhite", "8679954a81f7047011bc1480193624ff", false)
  pnm_check_decode("o_yuv420p.pgmyuv", 6, 4, 36, "yuv420p", "9ab1845e300cd671ba71a75b2480d6a1", true)
  pnm_check_decode("p_gray8a.pam", 16, 12, 384, "gray8a", "ec517f06f3676446f5e019d92dba7fe0", false)
  pnm_check_decode("p_rgba.pam", 16, 12, 768, "rgba", "2768a384296e8d6a4a0a3a075f849f89", false)
  pnm_check_decode("p_ya16.pam", 16, 12, 768, "ya16", "99f2837a2ad1f94a4838f54c7afdf900", false)
  pnm_check_decode("p_rgba64.pam", 16, 12, 1536, "rgba64", "ed1cfbfd9231bdf0c2970b939b43add5", false)
}

///|
test "pnm: the encoder gives FFmpeg's files from the same frames" {
  pnm_check_encode("d_gray8.pgm", "d_gray8.raw", 16, 12, "gray8", "2f17e22bd09c1e2e1913eeabc94f48f4")
  pnm_check_encode("d_gray16.pgm", "d_gray16.raw", 16, 12, "gray16", "ad1fcfbe6eb84d636b75b9d94417df06")
  pnm_check_encode("d_rgb24.ppm", "d_rgb24.raw", 16, 12, "rgb24", "721a55fd2cf1e98304d7fc9c3524b2d4")
  pnm_check_encode("d_rgb48.ppm", "d_rgb48.raw", 16, 12, "rgb48", "c21c6479b86bac3034e2f9adddfc2794")
  pnm_check_encode("d_monowhite.pbm", "d_monowhite.raw", 16, 12, "monowhite", "49a8b25529fe1bfa060a464cc1df6e26")
  pnm_check_encode("d_yuv420p.pgmyuv", "d_yuv420p.raw", 16, 12, "yuv420p", "5fe2bdb1b5850d5294d5c55c5affbf66")
  pnm_check_encode("d_yuv420p16.pgmyuv", "d_yuv420p16.raw", 16, 12, "yuv420p16", "4d8dd67d3a04d3c09d1e03e2b2509957")
  pnm_check_encode("o_monowhite.pbm", "o_monowhite.raw", 4, 2, "monowhite", "8679954a81f7047011bc1480193624ff")
  pnm_check_encode("o_yuv420p.pgmyuv", "o_yuv420p.raw", 6, 4, "yuv420p", "9ab1845e300cd671ba71a75b2480d6a1")
}

///|
test "pnm: headers and what is refused" {
  // a P7 header in another order, with comments and the old TUPLTYPE spelling
  let pam = b"P7\n# made by hand\nDEPTH 1 MAXVAL 255\nWIDTH 3\nHEIGHT 2\nTUPLTYPE\nGRAYSCALE\nENDHDR\n\x01\x02\x03\x04\x05\x06"
  assert_eq(@libavcodec.av_pnm_decode(pam).unwrap().data, b"\x01\x02\x03\x04\x05\x06")
  // the maximum is missing: the data is taken as the maximum
  assert_true(@libavcodec.av_pnm_decode(b"P5\n4 2\n") is Err(_))
  // a picture with too little data
  assert_true(@libavcodec.av_pnm_decode(b"P5\n4 2\n255\n\x01\x02") is Err(_))
  assert_true(@libavcodec.av_pnm_decode(b"P1\n4 2\n0 1 1") is Err(_))
  // a sample above the maximum
  assert_true(@libavcodec.av_pnm_decode(b"P2\n4 2\n15\n0 1 16 3 4 5 6 7") is Err(_))
  // a height that is not a multiple of three for a YUV file
  assert_true(@libavcodec.av_pnm_decode(b"P5\n4 5\n255\n" + Bytes::make(40, 0), yuv=true) is Err(_))
  // an unknown P7 tag, a missing TUPLTYPE, an odd YUV width
  assert_true(
    @libavcodec.av_pnm_decode(b"P7\nWIDTH 4\nHEIGHT 2\nDEPTH 1\nMAXVAL 255\nFOO 1\nENDHDR\n\x01")
     is Err(_),
  )
  assert_true(
    @libavcodec.av_pnm_decode(b"P7\nWIDTH 4\nHEIGHT 2\nDEPTH 1\nMAXVAL 255\nENDHDR\n\x01\x02\x03\x04")
     is Err(_),
  )
  assert_true(
    @libavcodec.av_pnm_decode(b"P5\n3 6\n255\n" + Bytes::make(40, 0), yuv=true) is Err(_),
  )
  // float PNM formats (PFM) are supported
  let pfm = @libavcodec.av_pnm_decode(b"Pf\n4 2\n-1.0\n" + Bytes::make(32, 0)).unwrap()
  assert_eq(pfm.pix_fmt, "grayf32le")
  assert_eq(pfm.bit_depth, 32)
  assert_eq(pfm.data.length(), 32)
  assert_true(@libavcodec.av_pnm_decode(b"P9\n4 2\n255\n") is Err(_))
  // the encoder takes the 8 and 16 bit gray, RGB and YUV formats only
  let odd : @libavcodec.PnmImage = {
    width: 4,
    height: 2,
    pix_fmt: "rgba",
    bit_depth: 8,
    data: Bytes::make(32, 0),
  }
  assert_true(@libavcodec.av_pnm_encode(odd) is Err(_))
  let odd_yuv : @libavcodec.PnmImage = {
    width: 3,
    height: 6,
    pix_fmt: "yuv420p",
    bit_depth: 8,
    data: Bytes::make(27, 0),
  }
  assert_true(@libavcodec.av_pnm_encode(odd_yuv) is Err(_))
}
