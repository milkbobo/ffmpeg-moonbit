# FFmpeg → MoonBit 测试审查与补充交接

更新时间：2026-12-04

## 1. 当前结论

现有测试属于“正常路径和真实码流覆盖较强”，但还不能算补充完整。主要缺口：

1. Windows 下 `libavcodec` 根包和全量测试因 `CreateProcessW` 命令行过长而无法生成测试驱动。
2. 部分 SIMD 测试只与测试文件中的标量复制实现互证，缺少独立 FFmpeg 黄金向量。
3. AV1 编码测试主要使用 MoonBit 自家编码器→自家解码器闭环，缺少独立解码器验证。
4. 解析器缺少系统化的截断、极值和变异输入性质测试。
5. `ffref` 与 `libavcodec/x264` 是项目明确下线的 native-only 历史代码，不计入当前默认测试覆盖。

## 2. 本轮已完成的改动

### 2.1 数学模块上游漏例（已完成并验证）

文件：`libavutil/mathematics_wbtest.mbt`

补充内容：

- `av_gcd(0, 0)`
- `AV_ROUND_PASS_MINMAX` 的 `INT64_MIN`、`INT64_MAX` 和普通值
- 48 kHz → 44.1 kHz 的 `av_rescale_q`
- `av_compare_ts` 的相等、大小、不同时间基和大数路径
- `av_add_stable` 连续 10,000 次、每次 1024 样本的误差累积

验证：

```text
moon test --target wasm libavutil
Total tests: 75, passed: 75, failed: 0
```

### 2.2 H.264 IDCT SIMD 独立黄金向量（已完成并验证）

文件：`libavcodec/h264_idct_v128/h264_idct_v128_wbtest.mbt`

新增测试：

```text
h264 idct v128: FFmpeg simple-idct golden add vectors
```

向量由 Docker 镜像 `ffmpeg-moonbit-ffref:nine-x264` 中的 FFmpeg 9.0.3
`libavcodec_ref.a` 独立生成，覆盖：

- 稀疏系数，8 bit
- 稀疏系数，10 bit
- 极端系数，8 bit
- 非整块 stride
- 输出裁剪
- 系数块清零

生成器与临时产物：

- `.scratch/h264_idct_golden.c`
- `.scratch/h264_idct_golden`（Docker 中编译出的 Linux 可执行文件）

验证结果：

```text
moon test --target wasm libavcodec/h264_idct_v128
Total tests: 4, passed: 4, failed: 0
```

复现命令：

```sh
moon fmt libavcodec/h264_idct_v128/h264_idct_v128_wbtest.mbt
moon test --target wasm libavcodec/h264_idct_v128
```

### 2.3 HEVC ITX SIMD 独立黄金向量（已完成并验证）

文件：`libavcodec/hevc_itx_v128/hevc_itx_v128_wbtest.mbt`

独立向量来自 `.scratch/p1_golden_gen.c` 调用的 FFmpeg 9.0.3 纯 C 参考实现，覆盖：

- IDCT：4/8/16/32、8/10/12 bit、稀疏与极端系数、非满 `col_limit`
- IDCT DC：全部尺寸与位深
- `add_residual`：4/8、8/10/12 bit、上下裁剪
- `dequant`：全部尺寸与位深的 12 组 FNV-1a 黄金哈希

验证：

```text
moon check --target wasm libavcodec/hevc_itx_v128
Finished. moon: ran 3 tasks, now up to date

moon test --target wasm libavcodec/hevc_itx_v128
Total tests: 7, passed: 7, failed: 0
```

### 2.4 H.264 Prediction SIMD 独立黄金向量（已完成并验证）

文件：`libavcodec/h264_pred_v128/h264_pred_v128_wbtest.mbt`

独立向量来自 `.scratch/p1_golden_gen.c` 调用的 FFmpeg 9.0.3 `ff_h264_pred_init`，覆盖：

- 16x16 与 8x8：全部模式、8/10 bit
- 4x4：全部 12 模式、8/10 bit
- 8x8l：全部模式、8/10 bit、4 种 topleft/topright 可用性组合

验证：

```text
moon check --target wasm libavcodec/h264_pred_v128
Finished. moon: ran 4 tasks, now up to date

moon test --target wasm libavcodec/h264_pred_v128
Total tests: 8, passed: 8, failed: 0
```

### 2.5 VP9 MC SIMD 独立黄金向量（已完成并验证）

文件：`libavcodec/vp9_mc_v128/vp9_mc_v128_wbtest.mbt`

独立向量来自 `.scratch/p1_golden_gen.c` 调用的 FFmpeg 9.0.3 `ff_vp9dsp_init`，覆盖：

- fpel put/avg
- bilinear H/V/HV
- 8-tap smooth/regular/sharp
- 8/10 bit
- 4x4 与 8x8
- 极端像素与平均路径

本轮补充了 4x4 的 bilinear、smooth、sharp 在 8/10 bit 下的独立向量。

验证：

```text
moon check --target wasm libavcodec/vp9_mc_v128
Finished. moon: ran 1 task, now up to date

moon test --target wasm libavcodec/vp9_mc_v128
Total tests: 5, passed: 5, failed: 0
```

### 2.6 AV1 DSP SIMD 独立规范黄金向量（已完成并验证）

文件：

- `libavcodec/av1_dsp_v128/av1_dsp_v128_wbtest.mbt`
- `libavcodec/av1_dsp_v128/av1_lf_itx_v128_wbtest.mbt`

独立向量来自 `.scratch/av1_spec_golden.c` 的纯 C AV1 规范实现，覆盖：

- CDEF：8/10/12 bit、4 种方向/强度组合
- Wiener H/V：8/10/12 bit；本轮将 V 参考输入改为非零有效区间，替换原先全零、无区分度的黄金值
- Loop filter：4/6/8/16 tap、8/10 bit、flat/normal/HEV/masked 分支
- ITX：DCT4、DCT8、ADST4（两种翻转）、Identity 4/8/16/32、WHT4x4 的 FNV-1a 黄金哈希

验证：

```text
moon check --target wasm libavcodec/av1_dsp_v128
Finished. moon: ran 3 tasks, now up to date

moon test --target wasm libavcodec/av1_dsp_v128
Total tests: 7, passed: 7, failed: 0
```

## 3. 本轮已运行的验证

工具链：

```text
moon 0.1.20261126
moonc v1.0.0-rc1+3c0520448
```

结果：

| 命令 | 结果 |
|---|---|
| `moon check --target all` | 通过：0 errors，152 warnings（在新增测试前运行） |
| `moon test --target wasm libavutil` | 75/75 通过（补充后） |
| `moon test --target wasm libavformat` | 1159/1159 通过 |
| `moon test --target wasm libavfilter libswresample libswscale` | 86/86 通过 |
| AAC/音频/PNG SIMD 子包 | 46/46 通过 |
| H.264/HEVC/VP9/AV1 SIMD 子包 | 39/39 通过 |
| H.264 IDCT 独立黄金向量子包 | 4/4 通过（补充后） |
| HEVC ITX 独立黄金向量子包 | 7/7 通过（补充后） |
| H.264 Prediction 独立黄金向量子包 | 8/8 通过（补充后） |
| VP9 MC 独立黄金向量子包 | 5/5 通过（补充后） |
| AV1 DSP 独立规范黄金向量子包 | 7/7 通过（补充后） |
| 五个 SIMD 独立黄金向量子包组合 | 31/31 通过（补充后） |
| 全量 `moon test --target wasm` | 失败：Windows `CreateProcessW: 文件名或扩展名太长` |
| `libavcodec` 根包单文件测试 | 同样被命令行长度阻断 |
| native 测试 | 未运行：Windows 找不到 `cc/gcc/clang` |

## 4. 环境与可用替代路径

### Docker 可用

镜像：

```text
ffmpeg-moonbit-ffref:nine-x264
ffmpeg-903-ref:n9.0.3
```

Git Bash 调用 Docker 时必须加 `MSYS_NO_PATHCONV=1`，否则 `/bin/sh` 会被错误转换为 Windows 路径。

生成 H.264 IDCT 黄金向量的命令：

```sh
MSYS_NO_PATHCONV=1 docker run --rm --entrypoint /bin/sh \
  -v "D:/project/FFmpeg-n9.0.2/moonbit/.scratch:/work" \
  ffmpeg-moonbit-ffref:nine-x264 -c \
  "gcc -O2 /work/h264_idct_golden.c /usr/local-ref/libavcodec_ref.a \
   -L/usr/local/lib -lswresample -lavutil -ldav1d -lshine -lxml2 \
   -llzma -lz -lm -o /work/h264_idct_golden && /work/h264_idct_golden"
```

当前黄金输出：

```text
sparse8: 95 116 169 202 198 231 33 54 62 92 131 180 164 214 246 20
sparse10: 832 907 942 976 192 250 296 305 601 617 667 683 936 1009 1023 29
ramp8: 109 137 173 205 181 249 23 65 60 116 120 180 149 248 255 44
```

### WSL 可用

```text
Ubuntu-24.04
docker-desktop
```

下一步应优先在 WSL/容器 Linux 环境运行完整测试，绕开 Windows 命令行长度限制。

## 5. 下一步执行顺序

### P0-1：SIMD 黄金向量（已完成）

H.264 IDCT 独立黄金向量已通过，详见 §2.2。后续如修改该内核，重新运行：

```sh
moon test --target wasm libavcodec/h264_idct_v128
```

失败时不要直接改期望值迎合实现；先回到 C 生成器核对布局、舍入和裁剪。

### P0-2：在 Linux 环境跑完整测试（用户继续处理）

在 WSL 或 Docker 中进入仓库根目录后运行：

```sh
moon check --target all
moon test --target wasm
moon test --target wasm libavcodec
```

记录完整测试总数、失败数和具体测试名。

### P1：扩大独立 SIMD 黄金向量

当前只补了 H.264 IDCT。建议按同样方式补：

- HEVC ITX：4/8/16/32、8/10/12 bit、DC-only、极端系数
- H.264 prediction：边界像素、不可用邻居、8/10 bit
- VP9 MC：整像素、双线性、8-tap、subpixel 极值
- AV1 DSP：CDEF、loop filter、restoration 的固定小块向量

每个内核保留现有“SIMD vs 标量”测试，再增加少量独立 C/FATE 黄金向量。

### P1：AV1 编码独立验证

当前 `av1_encoder_test.mbt` 主要是自家编码→自家解码闭环。建议增加：

- 固定输入下编码字节或 OBU 结构摘要
- 多帧参考轮换与 tail padding 的独立参考
- 使用外部 AV1 解码器验证输出
- 明确目标码率控制尚未实现，不把相关路径算作已覆盖

### P2：解析器性质测试

对公开解析入口增加：

- 任意截断前缀不 panic
- 不越界、不无限循环
- 失败后状态可预测
- 长度、计数、偏移极值安全拒绝
- 种子化随机/变异输入可重复运行

优先：MP4、Matroska、H.264/HEVC NAL、AAC、PNG/APNG。

## 6. 工作区注意事项

- 本轮没有修改生产源码，只修改了上述两个测试文件，并新增本交接文档。
- 仓库原本已有大量未提交改动，尤其是 `doc/PORTING_HISTORY.md`、SIMD 实现和编码器相关文件；不要覆盖或回退。
- `.scratch/h264_idct_golden.c` 和 `.scratch/h264_idct_golden` 是本轮临时生成器与产物。交接完成后可询问用户是否删除；未获确认前不要自行删除。
- `ffref/moon.pkg` 和 `libavcodec/x264/moon.pkg` 明确记录已下线，不要仅因测试被注释就判断为遗漏。
