# 视频滤镜扩展：scroll / removegrain / noise（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `scroll`（`libavfilter/vf_scroll.c`）、`removegrain`（`libavfilter/vf_removegrain.c`）与 `noise`（`libavfilter/vf_noise.c`/`vf_noise.h`）3 个 LGPL-2.1-or-later 滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 47 增至 50。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra10.mbt` | `scroll`（hpos/vpos 初始位置、逐帧 horizontal/vertical 速度、fmodf/int 截断、平面字节旋转）、`removegrain`（全部 25 种模式、全局奇偶行跳过、边界保持、8-bit 平面格式）、`noise`（AVLFG、Gaussian/Uniform、pattern、averaged、temporal、c0–c3 参数、跨帧状态）。 |
| `restricted/media/video_filters_extra10_wbtest.mbt` | 4 项白盒测试、20 组单帧 + 2 组双帧 Y4M 参考向量逐字节比对：`scroll` 5 组（yuv420p/yuv444p10le/yuva420p/gbrp/gray）+ 双帧速度，`removegrain` 10 组（覆盖 1–24 全部模式、GBR 与 YUVA），`noise` 5 组（Gaussian、uniform+pattern、averaged+uniform、averaged+pattern、gbrp 分量参数）+ 双帧 temporal，以及解析/格式拒绝路径。 |
| `restricted/media/video_pixel.mbt`、`video_filters.mbt`、`video_filters_extra10.mbt` | 扩展 `VideoFrameFilterState`，加入 `noise_states`（per-operation LFG/noise/prev_shift/rand_shift）与 `scroll_h_pos`/`scroll_v_pos`/`scroll_init`，并在单帧与 Y4M 两处状态构造中初始化。 |
| `restricted/media/video_geometry.mbt`、`video_filter_parse.mbt` | 新增 `VideoScrollOptions`/`VideoRemoveGrainOptions`/`VideoNoiseOptions`、`VideoTransform` 三个变体、解析器、像素分发与像素滤镜链检测接线。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 50 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 789 项，已排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra10.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm target 针对 `video_filters_extra10_wbtest.mbt` 运行 **4/4 通过**；wasm-gc 包含在完整套件中通过。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra10-full restricted/media` → **732/732 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra10-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（scroll yuv420p、removegrain yuv420p/gbrp、noise yuv420p/gbrp）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra10-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1114 files)**；`restricted/source-files.txt` 789 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra10_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **scroll 状态与算法**：每个滤镜实例在首帧按 `h_pos=(1-hpos)*width`、`v_pos=(1-vpos)*height` 以单精度初始化，每帧先做 fmodf 等价的浮点余数、截断为整数位置，再在输出后叠加 `speed*width/height`；Y4M 多帧携带状态，`filterVideoFrame` 只使用首帧状态。色度平面位置按 `ceil_rsift` 计算，alpha 平面使用全尺寸位移。
2. **removegrain 模式**：全部 25 种模式按上游公式实现，模式 0 复制平面；任何一个平面使用 13/15 会把 `skip_odd` 设为全局、14/16 会把 `skip_even` 设为全局（与上游一致影响所有平面）；顶/底行及左右边界列保持原值。仅支持上游 8-bit 平面列表（packed gray、YUV/YUVA、GBRP/GBRAP），不包含 `yuvj410p`、9-bit 以上或浮点格式。
3. **noise 参数与状态**：按上游 query_formats 仅接受带 PLANAR 标志且分量深度为 8 的倍数的平面格式（8/16-bit 与 f32 的 YUV/YUVA/GBR/GBRA；packed gray 因缺少 PLANAR 标志被拒绝，9/10/12/14-bit 被拒绝），内核逐字节处理样本。按上游 `init()` 逻辑，`all_seed >= 0` 时覆盖所有分量 seed，否则统一设为 123457（分量 `c*_seed` 会被覆盖）；`all_strength`/`all_flags` 非零时覆盖各分量设置。`rand_shift`、`prev_shift`、LFG 状态跨 Y4M 帧持久化，temporal 标志每帧重新生成 shift，averaged 模式保留上一帧 shift 指针；单帧路径生成首帧参考并保留状态数组。Gaussian 分支使用 `av_log` 与 double sqrt，参考向量与 FFmpeg 9.0.2 逐字节一致。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `premultiply_dynamic`（单输入 inplace alpha 路径）、`bitplanenoise`/`signalstats`（若扩展帧元数据输出）、`bilateral`/`guided` 类降噪，或 `threshold`/`lut2` 等多输入滤镜前先扩展链路输入模型；继续避开 GPL 滤镜与多输入滤镜。
