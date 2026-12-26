# 视频滤镜扩展：avgblur / cas / dblur（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `avgblur`（`libavfilter/vf_avgblur.c`，MIT）、`cas`（`libavfilter/vf_cas.c`，LGPL-2.1-or-later）与 `dblur`（`libavfilter/vf_dblur.c`，LGPL-2.1-or-later）3 个滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 44 增至 47。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra9.mbt` | `avgblur`（边缘复制可分离盒式模糊、sizeX/sizeY 按色度平面半尺寸裁剪、sizeY=0 回退 sizeX、planes 掩码）、`cas`（3×3 邻域 min/max 对比度自适应锐化、strength 0–1 映射、8/16-bit 路径）、`dblur`（angle/radius 递归方向 IIR 模糊、R3 正负两套扫描方向、8/16-bit 与 grayf32/gbrpf32/gbrapf32 浮点路径、planes 掩码）。 |
| `restricted/media/video_filters_extra9_wbtest.mbt` | 4 项白盒测试、12 组 FFmpeg 9.0.2（`-cpuflags 0 -filter_threads 1`）参考向量逐字节比对：`avgblur` 4 组（yuv420p 矩形/裁剪、yuv444p10le、gbrp）、`cas` 4 组（yuv420p 半强度/仅亮度、yuv444p10le、gbrp）、`dblur` 4 组（yuv420p R3 正/负分支、yuv444p10le、grayf32le），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoAvgBlurOptions`/`VideoCasOptions`/`VideoDBlurOptions`、`VideoTransform` 三个变体、解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 47 个视频滤镜并补充选项/格式/算法说明；`restricted/source-files.txt` 新增 2 个文件（共 787 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra9.mbt` 的上游路径、版权、MIT 与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm target 针对 `video_filters_extra9_wbtest.mbt` 运行 **4/4 通过**；wasm-gc 包含在完整套件中通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra9-full restricted/media` → **728/728 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra9-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（avgblur yuv420p、avgblur yuv444p10le、cas yuv420p、dblur yuv420p、dblur grayf32le）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra9-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1113 files)**；`restricted/source-files.txt` 787 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra9_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **avgblur 许可与格式**：`vf_avgblur.c` 为 MIT 许可，文件头保留完整 MIT 权限/免责声明；`cas`、`dblur` 为 LGPL-2.1-or-later。`avgblur` 的 LUT 与整数除法在数学上都是向下取整的 `sum/area`，本移植直接使用 Int64 累加与整数除法；`sizeY=0` 先回退为 `sizeX`，再把 `sizeX`/`sizeY` 分别裁剪到色度平面宽度/高度的一半。10-bit 非 alpha YUV 列表按上游不包含 `yuv440p10`。
2. **cas 格式**：`cas` 复用与 `pixelize` 相同的 8–16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray 兼容表（不含浮点与 8-bit `yuvj` alpha/410 组合）；`strength` 通过 `-lerpf(16.f, 4.01f, strength)` 映射，16-bit 路径的 `amp` 上限使用 `2*(1<<depth)-1`，输出再按位深裁剪。
3. **dblur 浮点路径**：支持 `grayf32le`、`gbrpf32le` 与 `gbrapf32le`（大端变体被拒绝）；R3 正负决定两套扫描方向，8/16-bit 输出使用 `lrintf` 等价取整与位深裁剪，f32 输出保持单精度缓冲值。上游深度 32 的逐行 `memcpy` 写法等价于逐行复制，这里按行复制实现。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `noise`（接入已有 AVLFG 与逐帧状态）、`scroll`（逐帧位置状态）、`removegrain`（多模式邻域公式）、`premultiply`/`unpremultiply` 或 `geq` 之外的分析/元数据滤镜；继续避开 GPL 滤镜与多输入滤镜。
