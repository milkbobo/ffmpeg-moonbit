# 视频滤镜扩展：fftfilt（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_fftfilt.c` 移植 `fftfilt`（LGPL-2.1-or-later）到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 95 增至 96。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra25.mbt` | `fftfilt` 实现：按上游 `pix_fmts_fftfilt` 校验 8/9/10/12/14/16-bit packed `gray` 与平面 `yuv420p`/`yuv422p`/`yuv444p`、`yuvj420p`/`yuvj422p`/`yuvj444p` 及高位深小端平面 YUV（拒绝浮点、大端、alpha、`yuvj` 高位深、4:4:0/4:1:1 等）；每平面水平 RDFT（长度 `1 << (32 - ff_clz(w))`，即严格大于平面宽/高的最小 2 的幂，`copy_rev` 镜像延拓到 `hlen`）→ 转置并 `copy_rev(h, vlen)` → 垂直 RDFT；`weight_Y`/`weight_U`/`weight_V` 表达式（变量 `X`/`Y`/`W`/`H`/`N`/`WS`/`HS`，`func2` 回调 `weight_Y`/`weight_U`/`weight_V` 读取对应平面 `vdata_out[((int)x & (hlen-1))][((int)y & (vlen-1))]`），`eval=init` 在零谱上求值、`eval=frame` 在垂直 RDFT 后用 `state.frame_index` 作 `N` 逐帧求值；频谱乘权重（double 乘后转 float）、`vdata_out[0] += hlen*vlen*dc*(1<<(depth-8))`，逆垂直 RDFT、转回、逆水平 RDFT，按 `scale = 1.f/(hlen*vlen)` 缩放并以 `lrintf`（ties-to-even）舍入、8/16 位裁剪写回；`initialize` 的 `dc_U`/`dc_V` 与 `weight_U`/`weight_V` 继承规则在解析器内复现。 |
| `restricted/media/video_filters_extra25_wbtest.mbt` | 3 项白盒测试：26 组单帧 FFmpeg 9.0.2 参考向量（gray8 默认/dc/权重表达式/`if`/位置参数/位置参数权重、4x4 与 3x3 尺寸、gray10le、gray16le dc、yuv420p 默认/三平面 dc/两种 dc 继承/三平面权重/权重继承/`eval=frame` `weight_Y` 回调/跨平面回调/`eval=init` 回调/`X`/`Y`/`N` 逐帧、yuvj420p dc、yuv422p 权重、yuv444p dc、yuv420p10le 默认与 dc、yuv420p16le dc）、2 帧 `eval=frame`（`weight_V=N/10`，验证 `N` 从 0 起逐帧求值）逐帧向量与解析/格式/表达式解析失败及 1x1 RDFT 初始化拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoFftFiltOptions` 与 `FftFilt` `VideoTransform` 变体，解析器 `extract_parse_fftfilt`（`dc_Y`/`dc_U`/`dc_V` 0–1000、`weight_Y`/`weight_U`/`weight_V`、`eval=init|frame` 与数字 0/1、位置参数顺序），像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 96 个视频滤镜并补充 `fftfilt` 语法与行为说明；`restricted/source-files.txt` 新增 2 个文件（817→819 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra25.mbt` 的上游路径与 LGPL/版权声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra25-test restricted/media -f "fftfilt matches FFmpeg 9.0.2 references"`、`-f "fftfilt evaluates weights per frame"`、`-f "fftfilt rejects invalid options and formats"` 各 1/1 通过（共 3/3 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra25-full restricted/media` → **789/789 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra25-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（gray8 默认 91 字节、yuv420p 三平面 dc 90 字节、yuv420p `eval=frame` `weight_Y` 回调 90 字节、yuv422p 权重 120 字节、yuv420p16le dc 180 字节）输出均与 FFmpeg 9.0.2 参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra25-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1129 files)**；`restricted/source-files.txt` 819 项且排序校验通过；`moon check` 无 `video_filters_extra25` 相关诊断（仓库既有 `scratch/ffv1_cmp/drv/cmp3.mbt` 22 个错误保持不变）。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra25_ref/gen.py` 与 `make_test.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交；同输入下 AVX2 与 `-cpuflags 0` 的 `fftfilt` 输出逐字节一致，现有 `AvTxFloat` 与该纯 C 参考逐字节匹配）。

## 已知边界与后续

1. **格式表**：严格按上游 `pix_fmts_fftfilt` 校验 8/9/10/12/14/16-bit packed gray 与 4:2:0/4:2:2/4:4:4 平面 YUV/YUVJ（`yuvj` 仅 8-bit，高位深须小端；拒绝 alpha、packed RGB、4:4:0/4:1:1、浮点与大端）。
2. **RDFT 长度**：`hlen`/`vlen` 取严格大于平面宽高的 2 的幂；宽或高为 1 时长为 2，上游 `av_tx_init` 与 `AvTxFloat::init` 均拒绝（1x1 帧被拒绝，与 FFmpeg 一致）。
3. **对齐**：`hstride`/`vstride` 取 `len + 2`（不模拟 `av_cpu_max_align()` 填充，因所有访问都限制在有效元素内，参考逐字节一致）。
4. **权重缓存**：表达式与权重表在每个滤镜调用内按帧重建（无状态模型），确定性表达式与上游 `eval=init` 缓存一致；`eval=init` 时 `weight_*` 回调按上游零初始化谱返回 0，`eval=frame` 时读取已完成的当前帧垂直频谱。若表达式使用会改变内部状态的随机数函数，`eval=frame` 下每帧会重置 PRNG 状态（与其它无状态表达式滤镜一致）。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续评估 `fftdnoiz`（静态默认路径）、`vf_colorspace`，以及需要延迟/EOF flush 模型扩展的时序滤镜；继续避开 GPL 滤镜与多输入 framesync 滤镜。
