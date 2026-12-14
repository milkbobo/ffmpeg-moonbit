#!/usr/bin/env python3
"""Check upstream notices on the audited MoonBit ports.

This is intentionally a focused regression guard, not a complete license audit.
Add an entry when a new direct port is introduced or an existing port is fixed.
"""

from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parent.parent

CHECKS = {
    "LICENSE.md": [
        "GNU C Library and CORE-MATH notices",
        "Free Software Foundation, Inc.",
        "International Business Machines Corp.",
        "Copyright (C) 1993 by Sun Microsystems, Inc.",
        "Copyright (c) 2022-2023 Alexei Sibidanov",
        "Copyright (c) 2022-2024 Alexei Sibidanov",
        "The above copyright notice and this permission notice",
        'THE SOFTWARE IS PROVIDED "AS IS"',
    ],
    "libavutil/glibc_math.mbt": ["GNU C Library 2.43", "See LICENSE.md"],
    "libavutil/glibc_math_tables.mbt": ["GNU C Library 2.43", "See LICENSE.md"],
    "libavutil/glibc_math_f32.mbt": ["GNU C Library 2.43", "CORE-MATH", "See LICENSE.md"],
    "libavutil/glibc_math_f32_tables.mbt": ["GNU C Library 2.43", "CORE-MATH", "See LICENSE.md"],
    "libavfilter/audio_afwtdn.mbt": [
        "libavfilter/af_afwtdn.c",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_afwtdn_tables.mbt": [
        "libavfilter/af_afwtdn.c",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_anlmdn.mbt": [
        "libavfilter/af_anlmdn.c",
        "libavfilter/x86/af_anlmdn.asm",
        "Copyright (c) 2019 Paul B Mahol",
        "Copyright (c) 2017 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_anequalizer.mbt": [
        "libavfilter/af_anequalizer.c",
        "Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others",
        "Copyright (c) 2015 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "cmd/decode-audio/audio_afwtdn_options.mbt": [
        "libavfilter/af_afwtdn.c",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "cmd/decode-audio/audio_anlmdn_options.mbt": [
        "libavfilter/af_anlmdn.c",
        "Copyright (c) 2019 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "cmd/decode-audio/audio_anequalizer_options.mbt": [
        "libavfilter/af_anequalizer.c",
        "Copyright (c) 2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen and others",
        "Copyright (c) 2015 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavutil/tx_float.mbt": [
        "libavutil/x86/tx_float.asm",
        "libavutil/tx.c",
        "libavutil/tx_template.c",
        "Partly based on libdjbfft by D. J. Bernstein",
        "Copyright (c) Lynne",
        "Copyright (c) 2008 Loren Merritt",
        "Copyright (c) 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_stereo_tools.mbt": [
        "libavfilter/af_stereotools.c",
        "libavfilter/af_crossfeed.c",
        "2001-2010 Krzysztof Foltman, Markus Schmidt, Thor Harald Johansen",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_deesser.mbt": [
        "libavfilter/af_deesser.c",
        "MIT licensed and not under the LGPL",
        "Copyright (c) 2018 Chris Johnson",
        "Permission is hereby granted, free of charge",
        'THE SOFTWARE IS PROVIDED "AS IS"',
    ],
    "libavfilter/audio_speechnorm.mbt": [
        "libavfilter/af_speechnorm.c",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_dynaudnorm.mbt": [
        "libavfilter/af_dynaudnorm.c",
        "Copyright (c) 2015 LoRd_MuldeR <mulder2@gmx.de>. Some rights reserved.",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_pass_filter.mbt": [
        "libavfilter/af_biquads.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_channelmap.mbt": [
        "libavfilter/af_channelmap.c",
        "Copyright (c) 2012 Google, Inc.",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_compand.mbt": [
        "libavfilter/af_compand.c",
        "2007-2010 Rob Sykes",
        "2012-2013 Andrew Kelly",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_merge.mbt": [
        "libavfilter/af_amerge.c",
        "libavfilter/af_join.c",
        "2011-2012 Mina Naguib",
        "2012 Marton Balint",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_crystalizer.mbt": [
        "libavfilter/af_crystalizer.c",
        "Copyright (c) 2016 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_acontrast.mbt": [
        "libavfilter/af_acontrast.c",
        "Copyright (c) 2008 Rob Sykes",
        "Copyright (c) 2017 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_adenorm.mbt": [
        "libavfilter/af_adenorm.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_aderivative.mbt": [
        "libavfilter/af_aderivative.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_earwax.mbt": [
        "libavfilter/af_earwax.c",
        "Copyright (c) 2011 Mina Nagy Zaki",
        "Copyright (c) 2000 Edward Beingessner And Sundry Contributors",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_virtualbass.mbt": [
        "libavfilter/af_virtualbass.c",
        "Copyright (c) 2022 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_compensationdelay.mbt": [
        "libavfilter/af_compensationdelay.c",
        "Copyright (c) 2001-2010 Krzysztof Foltman",
        "Copyright (c) 2015 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavutil/lfg.mbt": [
        "libavutil/lfg.c",
        "Copyright (c) 2008 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_atilt.mbt": [
        "libavfilter/af_atilt.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_aemphasis.mbt": [
        "libavfilter/af_aemphasis.c",
        "2001-2010 Krzysztof Foltman",
        "Damien Zammit",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_adecorrelate.mbt": [
        "libavfilter/af_adecorrelate.c",
        "2013-2020 Michael Barbour",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_asupercut.mbt": [
        "libavfilter/af_asupercut.c",
        "Copyright (c) 2005 Bo",
        "Copyright (c) 2020 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_apulsator.mbt": [
        "libavfilter/af_apulsator.c",
        "Copyright (c) 2001-2010 Krzysztof Foltman",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_asubboost.mbt": [
        "libavfilter/af_asubboost.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_aexciter.mbt": [
        "libavfilter/af_aexciter.c",
        "Copyright (c) Markus Schmidt and Christian Holschuh",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_afreqshift.mbt": [
        "libavfilter/af_afreqshift.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_adynamicsmooth.mbt": [
        "libavfilter/af_adynamicsmooth.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_adynamicequalizer.mbt": [
        "libavfilter/af_adynamicequalizer.c",
        "libavfilter/adynamicequalizer_template.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_mcompand.mbt": [
        "libavfilter/af_mcompand.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_anlms.mbt": [
        "libavfilter/af_anlms.c",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "libavfilter/audio_acrusher.mbt": [
        "libavfilter/af_acrusher.c",
        "Copyright (c) Markus Schmidt and Christian Holschuh",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/mov_video_seek.mbt": [
        "libavformat/mov.c",
        "2001 Fabrice Bellard",
        "2009 Baptiste Coudurier",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/format_encode/realmedia_audio_write.mbt": [
        "rmenc.c",
        "Copyright (c) 2000, 2001 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/mov_cenc_boxes.mbt": [
        "FFmpeg mov.c",
        "2001 Fabrice Bellard",
        "2009 Baptiste Coudurier",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/format_decode/alp.mbt": [
        "libavformat/alp.c",
        "2020 Zane van Iperen",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/format_decode/iss.mbt": [
        "libavformat/iss.c",
        "2008 Jaikrishnan Menon",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/format_encode/alp_write.mbt": [
        "libavformat/alp.c",
        "2020 Zane van Iperen",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/opus_shared/caf_opus_head.mbt": [
        "libavformat/cafdec.c",
        "2007 Justin Ruggles",
        "2009 Peter Ross",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/dfpwm_raw.mbt": [
        "libavformat/dfpwmdec.c",
        "2002 Fabrice Bellard",
        "2022 Jack Bruienne",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/ircam_audio.mbt": [
        "ircamdec.c",
        "2012 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/sox_audio.mbt": [
        "soxdec.c",
        "2009 Daniel Verkamp",
        "2008 robs@users.sourceforge.net",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/sphere_audio.mbt": [
        "nistspheredec.c",
        "2012 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/w64_audio.mbt": [
        "libavformat/wavdec.c",
        "2009 Daniel Verkamp",
        "2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/w64_tags.mbt": [
        "libavformat/w64.c",
        "wavdec.c",
        "2009 Daniel Verkamp",
        "2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/wsd_demux.mbt": [
        "libavformat/wsddec.c",
        "2014 Peter Ross",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/wve_audio.mbt": [
        "libavformat/wvedec.c",
        "2015 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_encode/aiff_write.mbt": [
        "aiffenc.c",
        "2006 Patrick Guimond",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_encode/dfpwm_wave.mbt": [
        "libavformat/wavenc.c",
        "2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_encode/pcm_container_write.mbt": [
        "libavformat/ircamenc.c",
        "libavformat/soxenc.c",
        "libavformat/nistspheredec.c",
        "2012 Paul B Mahol",
        "2009 Daniel Verkamp",
        "2008 robs@users.sourceforge.net",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_encode/w64_write.mbt": [
        "libavformat/w64.c",
        "wavenc.c",
        "2009 Daniel Verkamp",
        "2012 Paul B Mahol",
        "2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_shared/pcm_container_fields.mbt": [
        "libavformat/ircam.c",
        "nistspheredec.c",
        "riff.c",
        "2012",
        "Paul B Mahol",
        "2000 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_shared/w64_layout.mbt": [
        "libavformat/w64.c",
        "2009 Daniel Verkamp",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_shared/wve_header.mbt": [
        "libavformat/wvedec.c",
        "2015 Paul B Mahol",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/shared/flac_frame_header.mbt": [
        "libavcodec/flac.c",
        "2009 Justin Ruggles",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac1.mbt": [
        "libavcodec/atrac1.c",
        "libavcodec/atrac1data.h",
        "2009 Maxim Poliakovski",
        "2009 Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac_common.mbt": [
        "libavcodec/atrac.c",
        "2006-2013 Maxim Poliakovski",
        "2006-2008 Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac3.mbt": [
        "libavcodec/atrac3.c",
        "2006-2008 Maxim Poliakovski and Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac3_stereo.mbt": [
        "libavcodec/atrac3.c",
        "2006-2008 Maxim Poliakovski and Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac3_syntax.mbt": [
        "libavcodec/atrac3.c",
        "2006-2008 Maxim Poliakovski and Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/audio_decode/atrac3_tables.mbt": [
        "libavcodec/atrac3data.h",
        "2006-2007 Maxim Poliakovski and Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/format_decode/aea.mbt": [
        "libavformat/aeadec.c",
        "2009 Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "restricted/tx_float/tx_float.mbt": [
        "libavutil/tx_template.c",
        "Copyright (c) Lynne",
        "2008 Loren Merritt",
        "2002 Fabrice Bellard",
        "D. J. Bernstein",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT",
    ],
    "pending_review/ac3_shared/ac3_header.mbt": [
        "libavcodec/ac3_parser.c",
        "Copyright (c) 2003 Fabrice Bellard and (c) 2003 Michael Niedermayer",
        "Copyright (c) 2006 Kartikey Mahendra BHATT",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/format_encode/mov_ac3_mux.mbt": [
        "Copyright (c) 2001 Fabrice Bellard, (c) 2003 Thomas Raivio",
        "(c) 2004 Gildas Bazin, and (c) 2009 Baptiste Coudurier",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/mov_cenc.mbt": [
        "libavformat/mov.c",
        "Copyright (c) 2001 Fabrice Bellard and (c) 2009 Baptiste Coudurier",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/ac3_decode/ac3.mbt": [
        "Copyright (c) 2006 Kartikey Mahendra BHATT",
        "Copyright (c) 2007-2008 Bartlomiej Wolowiec",
        "Copyright (c) 2007 Justin Ruggles",
        "LGPL-2.1-or-later",
        "Distributed without warranty",
    ],
    "libavformat/matroska.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_track.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_block.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/matroska_cues.mbt": [
        "Copyright (c) 2003-2008 The FFmpeg Project",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavformat/probe.mbt": [
        "Copyright (c) 2000, 2001, 2002 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/format_decode/video_probe.mbt": [
        "Copyright (c) 2008 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/format_decode/av1_config.mbt": [
        "libavformat/av1.c",
        "Copyright (c) 2018 James Almer",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/vp9_config.mbt": [
        "libavformat/mov.c and vpcc.c",
        "Copyright (c) 2001 Fabrice Bellard",
        "Copyright (c) 2016 Google Inc. and (c) 2016 KongQun Yang",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/mov_aac_config.mbt": [
        "libavformat/isom.c",
        "Copyright (c) 2001 Fabrice Bellard",
        "(c) 2002 Francois Revol",
        "(c) 2006 Baptiste Coudurier",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/caf_aac_cookie.mbt": [
        "libavformat/cafdec.c",
        "mov_esds.c and isom.c",
        "Copyright (c) 2007 Justin Ruggles and (c) 2009 Peter Ross",
        "Copyright (c) 2001 Fabrice Bellard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/spdif_dtshd.mbt": [
        "libavformat/spdifdec.c",
        "copyright (c) 2010 Anssi Hannula",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/spdif_dtshd.mbt": [
        "libavformat/spdifenc.c",
        "libavcodec/dca_parser.c",
        "Copyright (c) 2009 Bartlomiej Wolowiec",
        "Copyright (c) 2004 Gildas Bazin",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/ts_annexb.mbt": [
        "libavcodec/bsf/h264_mp4toannexb.c",
        "hevc_mp4toannexb.c",
        "Copyright (c) 2007 Benoit Fouet",
        "Copyright (c) 2015 Anton Khirnov",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/hls_vod.mbt": [
        "libavformat/hlsenc.c",
        "Copyright (c) 2012 Luca Barbato and (c) 2017 Akamai Technologies, Inc.",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/dash_vod.mbt": [
        "libavformat/dashenc.c",
        "Copyright (c) 2014 Martin Storsjo and (c) 2018 Akamai Technologies, Inc.",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/fmp4_sidx.mbt": [
        "libavformat/movenc.c",
        "Copyright (c) 2003 Thomas Raivio",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/fmp4_media.mbt": [
        "libavformat/movenc.c",
        "Copyright (c) 2003 Thomas Raivio",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/fmp4_cenc.mbt": [
        "libavformat/movenccenc.c",
        "Copyright (c) 2015 Eran Kornblau",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_encode/mp4_ts_muxer.mbt": [
        "libavformat/mpegtsenc.c",
        "adtsenc.c",
        "Copyright (c) 2003 Fabrice Bellard",
        "Copyright (c) 2006 Baptiste Coudurier",
        "Mans Rullgard",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_shared/spdif_dtshd.mbt": [
        "libavformat/spdifenc.c",
        "Copyright (c) 2009 Bartlomiej Wolowiec",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "pending_review/shared/dts_framing.mbt": [
        "libavformat/dtsdec.c",
        "copyright (c) 2008 Benjamin Larsson",
        "LGPL-2.1-or-later",
        "Distributed WITHOUT ANY WARRANTY",
    ],
    "patented/format_decode/h264_raw/rawh264.mbt": [
        "Copyright (c) 2008 Michael Niedermayer",
        "Copyright (c) 2001 Fabrice Bellard",
        "Copyright (c) 2005 Alex Beregszaszi",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/h264/h264_decode.mbt": [
        "Copyright (c) 2003 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "patented/video_shared/h264_access_unit.mbt": [
        "Copyright (c) 2003 Michael Niedermayer",
        "LGPL-2.1-or-later",
        "Modified for MoonBit on 2026-12-04",
    ],
    "libavutil/adler32.mbt": [
        "Copyright (C) 1995 Mark Adler",
        "This notice may not be removed or altered from any source distribution.",
        "Modified for MoonBit on 2026-12-04",
    ],
}


def main() -> int:
    failures = []
    for relative, required in CHECKS.items():
        path = ROOT / relative
        if not path.is_file():
            failures.append(f"{relative}: file missing")
            continue
        header = "\n".join(path.read_text(encoding="utf-8").splitlines()[:160])
        for notice in required:
            if notice not in header:
                failures.append(f"{relative}: missing {notice!r}")
    if failures:
        print("Port notice check failed:", file=sys.stderr)
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
        return 1
    print(f"Port notice check passed ({len(CHECKS)} files).")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
