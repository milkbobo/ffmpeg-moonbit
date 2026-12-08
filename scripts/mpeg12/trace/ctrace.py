"""Add a macroblock-level trace to FFmpeg 9.0.3 libavcodec/mpeg12dec.c.

Run inside the ffmpeg-903-ref image on /opt/src (see run_ctrace.txt). The
trace prints only when M12TRACE is set in the environment. Positions are
bit counts within the current slice buffer.
"""
import sys

p = sys.argv[1]
s = open(p, encoding='latin-1').read()

def rep(old, new):
    global s
    assert old in s, old[:60]
    s = s.replace(old, new, 1)

rep('#define A53_MAX_CC_COUNT 2000\n',
    '#define A53_MAX_CC_COUNT 2000\n'
    '#include <stdio.h>\n'
    '#include <stdlib.h>\n'
    'static int m12trace(void) { static int t = -1; if (t < 0) t = !!getenv("M12TRACE"); return t; }\n'
    '#define T(...) do { if (m12trace()) fprintf(stderr, __VA_ARGS__); } while (0)\n')

# motion vectors
rep('''    if (sign)
        val = -val;
    val += pred;

    /* modulo decoding */
    return sign_extend(val, 5 + shift);''',
    '''    if (sign)
        val = -val;
    val += pred;

    /* modulo decoding */
    T("    mv code=%d sign=%d -> %d pos=%d\\n", code, sign, sign_extend(val, 5 + shift), get_bits_count(&s->gb));
    return sign_extend(val, 5 + shift);''')

# macroblock entry and type
rep('''    if ((*mb_skip_run)-- != 0) {
        if (s->c.pict_type == AV_PICTURE_TYPE_P) {''',
    '''    T("  mb(%d,%d) enter skip_run=%d pos=%d\\n", s->c.mb_x, s->c.mb_y, *mb_skip_run, get_bits_count(&s->gb));
    if ((*mb_skip_run)-- != 0) {
        T("  mb(%d,%d) skipped\\n", s->c.mb_x, s->c.mb_y);
        if (s->c.pict_type == AV_PICTURE_TYPE_P) {''')
rep('''    ff_tlog(s->c.avctx, "mb_type=%x\\n", mb_type);''',
    '''    T("  mb(%d,%d) type=%x pos=%d\\n", s->c.mb_x, s->c.mb_y, mb_type, get_bits_count(&s->gb));''')

# motion vectors of the macroblock, before the coded block pattern
rep('''        s->c.mb_intra = 0;
        s->last_dc[0] = s->last_dc[1] = s->last_dc[2] = 128 << s->c.intra_dc_precision;
        if (HAS_CBP(mb_type)) {''',
    '''        s->c.mb_intra = 0;
        s->last_dc[0] = s->last_dc[1] = s->last_dc[2] = 128 << s->c.intra_dc_precision;
        T("  mv_type=%d dir=%d mv=(%d,%d)(%d,%d)/(%d,%d)(%d,%d) fs=%d%d%d%d pos=%d\\n",
          s->c.mv_type, s->c.mv_dir,
          s->c.mv[0][0][0], s->c.mv[0][0][1], s->c.mv[0][1][0], s->c.mv[0][1][1],
          s->c.mv[1][0][0], s->c.mv[1][0][1], s->c.mv[1][1][0], s->c.mv[1][1][1],
          s->c.field_select[0][0], s->c.field_select[0][1], s->c.field_select[1][0], s->c.field_select[1][1],
          get_bits_count(&s->gb));
        if (HAS_CBP(mb_type)) {''')
rep('''            if (cbp <= 0) {
                av_log(s->c.avctx, AV_LOG_ERROR,
                       "invalid cbp %d at %d %d\\n", cbp, s->c.mb_x, s->c.mb_y);''',
    '''            T("  cbp=%d pos=%d\\n", cbp, get_bits_count(&s->gb));
            if (cbp <= 0) {
                av_log(s->c.avctx, AV_LOG_ERROR,
                       "invalid cbp %d at %d %d\\n", cbp, s->c.mb_x, s->c.mb_y);''')

# the block decoders: bit count at entry and at each exit
for name in ['mpeg1_decode_block_inter', 'mpeg2_decode_block_non_intra', 'mpeg2_decode_block_intra']:
    a = s.index('static inline int ' + name + '(')
    b = s.index('{\n', a) + 2
    s = s[:b] + '    int m12start = get_bits_count(&s->gb);\n    (void)m12start;\n' + s[b:]

old = '''    check_scantable_index(s, i);

    s->c.block_last_index[n] = i;
    return 0;
}'''
assert s.count(old) == 2
s = s.replace(old, '''    check_scantable_index(s, i);

    s->c.block_last_index[n] = i;
    T("   blk inter n=%d end last=%d b0=%d b63=%d bits=%d\\n", n, i, block[0], block[63], get_bits_count(&s->gb) - m12start);
    return 0;
}''')
old = '''    check_scantable_index(s, i);

    return 0;
}'''
assert s.count(old) == 1
rep(old, '''    check_scantable_index(s, i);

    T("   blk intra n=%d end last=%d b0=%d bits=%d\\n", n, i, block[0], get_bits_count(&s->gb) - m12start);
    return 0;
}''')

# slice: header, increments, end
rep('''    s->c.resync_mb_x = s->c.mb_x;
    s->c.resync_mb_y = s->c.mb_y = mb_y;
    ff_init_block_index(&s->c);''', '''    T("slice row=%d qscale=%d first mb_x=%d pos=%d\\n", mb_y, s->c.qscale, s->c.mb_x, get_bits_count(&s->gb));
    T("slice mats intra %d %d chroma %d inter %d dcprec %d type %d\\n", s->c.intra_matrix[1], s->c.intra_matrix[8], s->c.chroma_intra_matrix[2], s->c.inter_matrix[1], s->c.intra_dc_precision, s->c.pict_type);
    s->c.resync_mb_x = s->c.mb_x;
    s->c.resync_mb_y = s->c.mb_y = mb_y;
    ff_init_block_index(&s->c);''')
anchor = '                if (code < 0) {\n                    av_log(s->c.avctx, AV_LOG_ERROR, "mb incr damaged'
assert s.count(anchor) == 1
rep(anchor, '''                T("  incr code=%d at (%d,%d) pos=%d next15=%d\\n", code, s->c.mb_x, s->c.mb_y, get_bits_count(&s->gb), show_bits(&s->gb, 15));
''' + anchor)
rep('''eos: // end of slice
    if (get_bits_left(&s->gb) < 0) {''', '''eos: // end of slice
    T("slice end (%d,%d) pos=%d left=%d\\n", s->c.mb_x, s->c.mb_y, get_bits_count(&s->gb), get_bits_left(&s->gb));
    if (get_bits_left(&s->gb) < 0) {''')
open(p, 'w', encoding='latin-1').write(s)
print('patched')
