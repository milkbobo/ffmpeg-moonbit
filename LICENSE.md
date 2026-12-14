# License / 许可证

**MoonFFmpeg** — a MoonBit port of parts of FFmpeg 9.0.3.

SPDX-License-Identifier: LGPL-2.1-or-later

## License and attribution / 许可与署名

This project is licensed under the **GNU Lesser General Public License version
2.1 or later**, as declared in `moon.mod`, subject to file-specific and third-party
notices. The authoritative license texts are [LGPL 2.1](COPYING.LGPLv2.1) and
[LGPL 3](COPYING.LGPLv3). Choosing LGPL 3 also requires compliance with the GPL 3
terms it incorporates and inclusion of the required license texts when redistributing.

Original FFmpeg code remains copyright its respective authors. MoonBit translation
contributions are copyright (c) 2026 the ffmpeg/moonbit contributors. Preserve
original copyright, license, attribution, and warranty notices, together with
modification notices and dates required by the applicable license. Changing
languages does not remove upstream obligations or authorize relicensing third-party code.

Unless a file states otherwise, this project's source code, development tooling,
and documentation are LGPL-2.1-or-later. Separate third-party notices remain
applicable. Test data requires its own provenance and rights assessment; generating
output with an LGPL/GPL tool does not by itself determine the output's license.

本项目采用 **LGPL-2.1-or-later**，与 `moon.mod` 一致；各文件及第三方组件的
特定许可和通知仍然适用。许可证正文见 [LGPL 2.1](COPYING.LGPLv2.1) 和
[LGPL 3](COPYING.LGPLv3)。选择 LGPL 3 时，还须遵守其纳入的 GPL 3 条款，
并在再分发时附上所需许可证全文。

原始 FFmpeg 代码的版权归相应作者所有；MoonBit 移植贡献的版权归 2026 年
ffmpeg/moonbit 贡献者所有。须保留原始版权、许可、署名和无担保通知，并按适用
许可证标明修改内容及日期。换用语言不解除上游义务，也不授权重新许可第三方代码。
除文件另有说明外，本项目源码、开发工具和文档采用上述许可；第三方通知仍须遵守。
测试数据应单独核对来源和权利，不能仅凭生成工具的许可证确定其许可。

## Distribution policy / 发布政策

The maintainers publish the project in two forms that share this notice.

**Lite build.** The `restricted/` source tree is compiled to WebAssembly and
published to npm. That package does not include H.264, HEVC, AV1, VP9, AAC,
Opus, or AC-3 codecs. Corresponding source is this repository at the git tag
matching the npm version. The package ships with the full license text.

**Full build.** Source code only. The maintainers do not publicly provide or
distribute WASM build artifacts, binaries, executables, object files, static or
shared libraries, compiled artifacts under `bin/`, precompiled packages, or
other prebuilt artifacts of the full build. GitHub Releases carry source
archives only.

This policy governs the maintainers' releases; it does not restrict recipients'
rights to compile, modify, or redistribute under applicable open-source licenses.

维护者以两种形态发布本项目，共用本声明。

**精简版。** `restricted/` 源码编译为 WebAssembly 后发布到 npm。该包不包含
H.264、HEVC、AV1、VP9、AAC、Opus、AC-3 编解码。对应源代码是本仓库与
npm 版本相同的 git tag。随包附许可证全文。

**完整版。** 仅提供源码。维护者不对外提供或分发完整版的 WASM 编译产物、
二进制文件、可执行程序、目标文件、静态库、动态库、`bin/` 目录中的编译产物、
预编译包或其他预构建制品。GitHub Releases 只挂源码包。

这是维护者的发布政策，不限制接收者按适用开源许可证自行编译、修改或再分发的权利。

## Decoder patents / 解码器专利

**The project includes decoder implementations such as H.264/AVC, HEVC/H.265,
and AAC, whose technologies may be covered by third-party patents.** These codecs
are excluded from the lite npm WASM and remain only in the full source tree.
Publishing a lite WASM package does not establish patent clearance or guarantee
royalty-free or non-infringing use. Except for patent rights expressly granted
under applicable licenses, this notice grants no additional patent license.

**本项目包含 H.264/AVC、HEVC/H.265、AAC 等解码器实现，相关技术可能受第三方
专利保护。** 这些编解码器不进入精简版 npm WASM，仅保留在完整版源码中。
发布精简版 WASM 不代表已取得专利许可，也不保证免版税或不侵权。除适用许可证
明确授予的专利权利外，本声明不授予额外专利许可。具体说明见 [LEGAL.md](LEGAL.md)。

## Distribution obligations / 分发义务

Source distribution remains subject to LGPL 2.1 §§1–2. Downstream distribution
of compiled libraries or linked applications requires assessment of §§4–6 as
applicable, including corresponding source and any required materials or mechanism
for modifying the library and relinking the application. A separate `.wasm` file
or dynamic linking alone does not establish compliance. Do not impose terms that
conflict with the LGPL. See [LEGAL.md](LEGAL.md) §2.

源码分发仍须遵守 LGPL 2.1 §§1–2。下游若分发编译后的库或链接应用，应按实际情况
遵守 §§4–6，包括对应源码及适用时供用户修改库和重新链接的材料或机制。
独立 `.wasm` 文件或动态链接形式本身不保证合规；不得施加与 LGPL 冲突的条款。
详见 [LEGAL.md](LEGAL.md) §2。

## GNU C Library and CORE-MATH notices / 第三方数学函数声明

The `libavutil/glibc_math*.mbt` implementations and coefficient tables
are adapted from GNU C Library 2.43. The file headers and table declarations
identify the upstream routines and data. The MoonBit adaptations were made
by the project contributors on 2026-12-13 and 2026-12-14.

GNU C Library portions are copyright (C) Free Software Foundation, Inc.
The upstream files carry the year ranges 1997–2026, 2001–2026, 2012–2026,
2017–2026, 2018–2026, and 2021–2026. The IBM Accurate Mathematical Library
routines were written by International Business Machines Corp. The GNU C
Library portions are distributed under the GNU Lesser General Public License,
version 2.1 or later, without any warranty. See [LGPL 2.1](COPYING.LGPLv2.1).

The `e_log10.c`, `s_expm1.c`, `s_tanh.c`, and `e_sinh.c` portions retain
the following upstream notice. The original `s_expm1.c` also credits
Naohiko Shimizu of Tokai University, Japan, for modifications dated 1997-08-25.

> Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
>
> Developed at SunPro, a Sun Microsystems, Inc. business.
> Permission to use, copy, modify, and distribute this
> software is freely granted, provided that this notice
> is preserved.

The binary32 `log10f`, `atanf`, `tanf`, `tanhf`, and `erff` implementations
and constants include MIT-licensed CORE-MATH portions. The glibc 2.43 files
identify the source revisions as `bc385c2` for `log10f` and `erff`,
`a8066a5` for `atanf`, `59d21d7` for `tanf`, and `b1ecd83` for `tanhf`.

> Copyright (c) 2022-2023 Alexei Sibidanov (`log10f`).
> Copyright (c) 2022-2024 Alexei Sibidanov (`atanf`, `tanf`, `tanhf`, `erff`).
>
> Permission is hereby granted, free of charge, to any person obtaining a copy
> of this software and associated documentation files (the "Software"), to deal
> in the Software without restriction, including without limitation the rights
> to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
> copies of the Software, and to permit persons to whom the Software is
> furnished to do so, subject to the following conditions:
>
> The above copyright notice and this permission notice shall be included in all
> copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
> AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
> OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
> SOFTWARE.

## Trademark and warranty / 商标与无担保

FFmpeg is a trademark of Fabrice Bellard. This is an independent port and does
not imply affiliation with or endorsement by the FFmpeg project.

This library is distributed in the hope that it will be useful, but WITHOUT ANY
WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR
A PARTICULAR PURPOSE. See the applicable GNU Lesser General Public License.

FFmpeg 是 Fabrice Bellard 的商标。本项目为独立移植，不暗示与 FFmpeg 官方存在
附属或背书关系。本库不提供担保，包括适销性或特定用途适用性的默示担保；
具体无担保和责任限制以适用许可证及法律为准。

This notice does not amend the licenses. Applicable license texts govern.
本声明不修改许可证；存在冲突时以适用许可证正文为准。

Updated / 更新：2026-12-14.
