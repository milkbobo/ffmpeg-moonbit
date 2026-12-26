# 视频滤镜扩展：colorcorrect / gradfun（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `colorcorrect`（`libavfilter/vf_colorcorrect.c`）和 `gradfun`（`libavfilter/vf_gradfun.c`、`libavfilter/gradfun.h`）2 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 35 增至 37。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra6.mbt` | `colorcorrect`（手动 `rl`/`bl`/`rh`/`bh` 与 `saturation`，`analyze=manual|average|minmax|median` 整平面统计，FP32 亮度/色度重建与截断裁剪，支持平面 YUV/YUVA 8–16-bit 与 8-bit `yuvj`，拒绝 `yuv410p`）、`gradfun`（8-bit 梯度去色带：偶数化/4–32 裁剪的 radius、`chroma_r` 子采样半径、2r×2r 盒式模糊、`dc_factor` 定点缩放、8×8 dither 表、`min(w,h) <= 2r` 平面原样复制，支持 yuv410p/420p/422p/444p/411p/440p、gray、gbrp）。 |
| `restricted/media/video_filters_extra6_wbtest.mbt` | 3 项白盒测试、11 组 FFmpeg 9.0.2（`-cpuflags 0 -filter_threads 1`）参考向量逐字节比对：`colorcorrect` 7 组（yuv420p manual/average/minmax/median、yuv444p10le、yuva420p、yuvj420p average），`gradfun` 4 组（yuv420p 24×20 radius 4、gray 24×20 radius 4、gbrp 24×20 radius 4、yuv420p 40×20 radius 8），以及解析/格式拒绝和 `gradfun` 小尺寸原样复制路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoColorCorrectOptions`/`VideoGradFunOptions`、`VideoTransform` 两个变体、解析器（含 `analyze` 名称与 0–3 数字、`strength` 0.51–64、`radius` 4–32 范围校验）、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 37 个视频滤镜并补充选项与格式说明；`restricted/source-files.txt` 新增 2 个文件（共 781 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra6.mbt` 的上游路径、版权与 LGPL-2.1-or-later 检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：`wasm target` 针对 `video_filters_extra6_wbtest.mbt` 运行 **3/3 通过**；wasm-gc 包含在完整套件中通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra6-full restricted/media` → **716/716 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra6-cli restricted/cmd/restricted` → exit 0；冒烟 `filter-video-frame yuv420p 8 6 ... "colorcorrect=rl=0.2:bl=-0.1:rh=-0.15:bh=0.25:saturation=1.5"` 输出 72 字节与 `cc_manual_420` 参考逐字节一致，`filter-video-frame yuv420p 24 20 ... "gradfun=strength=1.2:radius=4"` 输出 720 字节与 `gf_yuv420_r4` 参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra6-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1110 files)**；`restricted/source-files.txt` 781 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra6_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **colorcorrect 分析模式与线程**：本移植按单线程整平面统计实现 `average`/`minmax`/`median`。参考向量均用 FFmpeg `-filter_threads 1` 生成；FFmpeg 默认多线程会把 `average`/`minmax` 的切片均值再平均，极小或非均匀尺寸下可能与单线程整平面结果有细微差异。`median` 在上游本身单线程，直方图扫描从 `0..max` 找累计数 ≥ `width*height/2` 的首个值，与源码一致。
2. **colorcorrect 格式范围**：按 `vf_colorcorrect.c` 的像素格式表实现，支持平面 YUV/YUVA 8–16-bit（含 8-bit `yuvj411p`/`440p`/`422p`/`420p`），不支持 `yuv410p`、浮点或大端格式；格式列表由共享 YUV 判断加 `yuv410p` 排除实现。
3. **gradfun 格式与边界**：按 `vf_gradfun.c` 仅接受 8-bit `yuv410p`、`yuv420p`、`yuv422p`、`yuv444p`、`yuv411p`、`yuv440p`、`gray` 与 `gbrp`；不支持 16-bit、alpha、`yuvj` 或其他格式。半径为偶数化并裁剪到 4–32，色度半径按 `chroma_r = clip((((radius>>hsub)+(radius>>vsub))/2+1)&~1, 4, 32)` 计算，`min(w,h) <= 2*r` 的平面原样复制。
4. **参考路径**：gradfun 参考向量用 `-cpuflags 0` 走 FFmpeg C 实现（对应本移植的整数/定点运算），未依赖 x86 汇编差异；`colorcorrect` 参考向量额外使用 `-filter_threads 1`。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `deband`（需评估 16-bit/格式与依赖）、`exposure`（需浮点/GBRPF32 布局支持）、`eq` 属 GPL 需避开，或 `geq`（表达式逐像素滤镜）；继续避开 GPL 滤镜（如 `eq`、`histeq`、`smartblur`、`vf_boxblur.c`、`vf_hqdn3d.c`）与多输入滤镜（`overlay`/`blend`）。
