"""Bitstream patches for the paths the FFmpeg encoder cannot produce.

    python -I patch_es.py in.m2v lowdelay|repeat|qmatrix out.m2v

"""
import sys
# Bitstream patches for paths the FFmpeg encoder cannot produce. Each patch
# keeps the slices intact, so the pictures still decode (differently).
src = open(sys.argv[1], 'rb').read()
mode = sys.argv[2]
out = bytearray()
i = 0
n = 0
while i < len(src):
    if i + 9 <= len(src) and src[i] == 0 and src[i+1] == 0 and src[i+2] == 1:
        code = src[i+3]
        if mode == 'lowdelay' and code == 0xB5 and src[i+4] >> 4 == 1:
            # sequence extension: low_delay follows the 8-bit vbv size
            # extension: ext id 4 + 1 + 3 + 4 + 1 + 2 + 2 + 2 + 12 + 1 + 8 = 40 bits
            # bit 40 is low_delay, i.e. the top bit of byte i+9.
            out += src[i:i+9]
            out.append(src[i+9] | 0x80)
            i += 10
            n += 1
            continue
        if mode == 'repeat' and code == 0xB5 and src[i+4] >> 4 == 8:
            out += src[i:i+7]
            out.append(src[i+7] | 0x02)  # repeat_first_field
            out.append(src[i+8])
            i += 9
            n += 1
            continue
        if mode == 'qmatrix' and code == 0xB5 and src[i+4] >> 4 == 1 and n == 0:
            # After the first sequence extension, add a quant matrix
            # extension: load flag, the intra matrix (luma and chroma
            # together), load flag, the non-intra matrix, then two clear
            # flags. Each flag is followed at once by its own matrix. The
            # intra DC value is not 8, so the decoder has to force it back
            # to 8. The values stay small so the coefficients keep the IDCT
            # in its exact range.
            j = src.index(b'\x00\x00\x01', i + 4)
            out += src[i:j]
            zig = [0,1,8,16,9,2,3,10,17,24,32,25,18,11,4,5,12,19,26,33,40,48,41,34,
                   27,20,13,6,7,14,21,28,35,42,49,56,57,50,43,36,29,22,15,23,30,37,
                   44,51,58,59,52,45,38,31,39,46,53,60,61,54,47,55,62,63]
            intra = [0] * 64
            nonintra = [0] * 64
            for k, z in enumerate(zig):
                intra[z] = 8 + k % 8
                nonintra[z] = 12 + k % 4
            intra[0] = 3
            bits = '0011' + '1' + ''.join(format(v, '08b') for v in intra) + \
                   '1' + ''.join(format(v, '08b') for v in nonintra) + '00'
            bits += '0' * (-len(bits) % 8)
            ext = bytes([0x00, 0x00, 0x01, 0xB5]) + int(bits, 2).to_bytes(len(bits) // 8, 'big')
            out += ext
            i = j
            n += 1
            continue
    out.append(src[i])
    i += 1
open(sys.argv[3], 'wb').write(bytes(out))
print(mode, 'patched', n)
