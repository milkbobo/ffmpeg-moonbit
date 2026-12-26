# 视频滤镜扩展：pixelize / exposure / geq（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `pixelize`（`libavfilter/vf_pixelize.c`）、`exposure`（`libavfilter/vf_exposure.c`）与 `geq`（`libavfilter/vf_geq.c`）3 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 41 增至 44。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra8.mbt` | `pixelize`（按色度位移调整块宽高、avg/min/max 模式、planes 掩码、8–16-bit 平面与灰度）、`exposure`（GBRPF32/GBRAPF32 浮点路径、`(value-black)*scale`、零差 1/1024 回退、alpha 复制）、`geq`（按平面表达式、变量 X/Y/W/H/N/SW/SH/T、像素/积分函数、nearest/bilinear 采样、YCbCr/RGB 互斥与默认表达式回退、8/16/f32 与 grayf32/gbrapf32 输出）。 |
| `restricted/media/video_filters_extra8_wbtest.mbt` | 4 项白盒测试、13 组 FFmpeg 9.0.2（`-cpuflags 0 -filter_threads 1`）参考向量逐字节比对：`pixelize` 4 组（yuv420p avg/min+planes、gbrp10le max、gray avg），`exposure` 2 组（gbrpf32le、gbrapf32le alpha 保留），`geq` 7 组（yuv420p bilinear/nearest、gbrp 通道函数、gbrap alpha、grayf32le、yuv420p 积分求和、yuv444p10le），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增三个选项结构（`VideoPixelizeOptions`/`VideoExposureOptions`/`VideoGeqOptions`）、`VideoTransform` 三个变体、解析器、像素分发与像素滤镜链检测接线；新增 `grayf32le`/`grayf32be` 与 `gbrapf32le`/`gbrapf32be` 受限格式布局与像素信息解析。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 44 个视频滤镜并补充选项/格式/表达式说明；`restricted/source-files.txt` 新增 2 个文件（共 785 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra8.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm target 针对 `video_filters_extra8_wbtest.mbt` 运行 **4/4 通过**；wasm-gc 包含在完整套件中通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra8-full restricted/media` → **724/724 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra8-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（pixelize yuv420p、exposure gbrpf32le、geq yuv420p bilinear、geq grayf32le、geq yuv420p 积分求和）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra8-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1112 files)**；`restricted/source-files.txt` 785 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra8_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **geq 表达式语法与格式**：表达式中的逗号在过滤器链字符串中需按 FFmpeg 规则写为 `\,`（例如 `p(X\,Y)`）；解析器在 `extract_parse_geq` 阶段用与过滤器相同的变量/函数表校验表达式。受限 `geq` 支持 YCbCr 模式（平面 YUV/YUVA 8–16-bit 与 gray 8–16-bit、grayf32le）与 RGB 模式（GBRP/GBRAP 8–16-bit 与 gbrpf32le/gbrapf32le），不含 yuvj 格式，且分别按上游格式表限制 alpha 深度（如无 YUVA12、GBRAP 无 9/14-bit）。
2. **geq 帧时间与整数写入**：`N` 取受限帧序号，`T` 取帧时间（Y4M 按帧率计算；直接原始帧路径为 0.0）。输出到 8/16-bit 时沿用 FFmpeg 的直接转换（截断写入低位，不做额外裁剪），参考向量均保持表达式结果在有效范围内；积分函数 `psum`/`*sum` 按上游二维前缀和与反射边界实现。
3. **exposure 浮点格式**：按上游仅接受 GBRPF32/GBRAPF32 的本机小端形式 `gbrpf32le`/`gbrapf32le`，大端格式被拒绝；alpha 平面原样复制。新增的 `grayf32le`/`gbrapf32le` 布局/像素信息同时供 `geq` 使用。
4. **pixelize 块尺寸**：严格按上游先按色度位移取 `max(1, size >> shift)` 再左移回有效块尺寸的规则（可能将奇数块尺寸向下取整为色度对齐尺寸），plane mask 按位选择，未选平面原样复制。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `noise`（需接入已有 AVLFG 与逐帧/时间状态）、`scroll`（逐帧位置状态）、`removegrain`（多模式邻域公式）或 `bitplanenoise`/`signalstats`（若扩展帧元数据输出）；继续避开 GPL 滤镜与多输入滤镜。
