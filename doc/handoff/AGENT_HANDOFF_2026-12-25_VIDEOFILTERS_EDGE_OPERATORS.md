# 视频滤镜扩展：prewitt / sobel / roberts / kirsch / scharr（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_convolution.c` 与 `libavfilter/convolution.h` 移植同一源文件中的 5 个 LGPL-2.1-or-later 边缘算子滤镜 `prewitt`、`sobel`、`roberts`、`kirsch`、`scharr` 到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 82 增至 87。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra20.mbt` | 5 个 3x3 边缘算子共用引擎：按 `avpriv_mirror` 语义镜像取 3x3 邻域（包含水平/垂直边界反射规则），支持 `planes` 掩码、`scale`（默认 1）与 `delta`（默认 0），按 prewitt/sobel/roberts/scharr 梯度幅值与 kirsch 8 方向最大响应公式计算，先按 C 的 float 运算再以截断转 int 并裁剪到格式最大值；覆盖 8-bit 与 9/10/12/14/16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray。 |
| `restricted/media/video_filters_extra20_wbtest.mbt` | 6 项白盒测试：5 个算子各 1 项参考向量测试（共 14 组：prewitt 3、sobel 4、roberts 2、kirsch 3、scharr 2，覆盖 yuv420p/yuv422p/yuv420p10le/gray16le/gbrp/gbrap/yuva444p、planes 掩码、scale/delta 与 alpha 平面）+ 1 项解析/格式拒绝路径测试。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoEdgeOperatorOptions`、`Prewitt`/`Sobel`/`Roberts`/`Kirsch`/`Scharr` 五个 `VideoTransform` 变体；补解析器（planes/scale/delta）、像素分发和像素滤镜链检测（无需跨帧状态）。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 87 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（807→809 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra20.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra20-test restricted/media -f "*prewitt matches*"`、`-f "*sobel matches*"`、`-f "*roberts matches*"`、`-f "*kirsch matches*"`、`-f "*scharr matches*"`、`-f "*edge operators reject*"` 各 1/1 通过（共 6/6 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra20-full restricted/media` → **775/775 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra20-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（prewitt yuv420p、sobel yuv420p、kirsch gbrp planes=5:scale=0.75、scharr yuv420p10le scale=0.25:delta=5、roberts yuva444p）输出均与 FFmpeg 9.0.2 参考逐字节一致（72/72/72/72/48 字节）。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra20-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1124 files)**；`restricted/source-files.txt` 809 项且排序校验通过；新增源文件与测试文件无编译器诊断。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra20_ref/gen.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **格式表**：严格按 `vf_convolution.c` 的 `pix_fmts` 校验（拒绝大端、浮点和 packed RGB）：
   - 平面 YUV：`yuvj` 8-bit 无 alpha 允许 411/420/422/440/444；带 alpha 允许 8/9/10/16-bit 的 420/422/444 以及 12-bit 的 422/444；有限范围无 alpha 允许 8-bit 的 410/411/420/422/440/444、9/10/14/16-bit 的 420/422/444、12-bit 的 420/422/440/444。
   - 平面 RGB：`gbrp` 8/9/10/12/14/16-bit；`gbrap` 8/10/12/16-bit。
   - 打包灰度：`gray` 8/9/10/12/14/16-bit（8-bit 为 `Packed(1)`，9–16-bit 为 `Packed(2)`）。
2. **算法细节**：邻域通过 `video_extra20_mirror` 复现 `avpriv_mirror(x, w-1)`（边界不重复，反射到内侧像素）；8-bit 与 16-bit 路径都先做整数加权和再转 float（与上游 `filter_*`/`filter16_*` 一致），`scharr` 先对两个方向和除以 `256.f`，`kirsch` 取 8 个方向加权和的最大值后取绝对值；结果表达式按 C 的 `av_clip_uint8`/`av_clip(...,0,peak)` 语义先 float→int 截断再裁剪到 `(1<<depth)-1`。`alpha` 平面在 `planes` 掩码包含 bit3 时与普通平面一样参与算子计算（与上游一致），否则复制输入。
3. **既有 `convolution` 滤镜不变**：此前批次移植的通用 `convolution` 仍保持其 8-bit 限制；本轮只新增 `vf_convolution.c` 中的 5 个算子滤镜，未改动 `convolution` 行为。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动，`scratch/ffv1_cmp/drv/cmp3.mbt` 仍保持 22 个既有编译错误），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `tmix`（因果多帧加权混合，需要为每操作增加帧窗口与 running sum 状态）、`elbg`（需移植 `libavcodec/elbg.c`）、或 `hqx`/`morpho` 等单输入像素滤镜；`dedot`/`deflicker`/`tmidequalizer` 需要前瞻帧窗口或 EOF flush 的流式模型扩展；继续避开 GPL 滤镜（如 `super2xsai`、`smartblur`、`hqdn3d`、`histeq`、`perspective` 等）及多输入 framesync 滤镜。
