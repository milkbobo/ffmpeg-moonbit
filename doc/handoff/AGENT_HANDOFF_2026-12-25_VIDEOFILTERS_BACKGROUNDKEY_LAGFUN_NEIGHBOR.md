# 视频滤镜扩展：backgroundkey / lagfun / erosion / dilation / deflate / inflate（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `backgroundkey`（`libavfilter/vf_backgroundkey.c`）、`lagfun`（`libavfilter/vf_lagfun.c`）与 `neighbor` 系列 `erosion`/`dilation`/`deflate`/`inflate`（`libavfilter/vf_neighbor.c`）共 6 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 66 增至 72。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra16.mbt` | `backgroundkey`（首帧背景缓存、Y/U/V 或 G/B/R 像素距离 alpha、blend 软边界与 scene-change 背景更新）、`lagfun`（逐平面 float 衰减状态 `max(src, old*decay)`，整数 `lrintf`/夹取与浮点路径）、`erosion`/`dilation`/`deflate`/`inflate`（8 邻域坐标掩码、逐平面阈值与边界邻域复现）。 |
| `restricted/media/video_filters_extra16_wbtest.mbt` | 5 项白盒测试：`backgroundkey` 3 组单帧 + 1 组 3 帧 Y4M、`lagfun` 1 组单帧 + 2 组 2 帧 Y4M、`erosion`/`dilation` 4 组向量、`deflate`/`inflate` 4 组向量，以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoBackgroundKeyOptions`/`VideoLagFunOptions`/`VideoNeighborOptions`、`BackgroundKey`/`LagFun`/`Erosion`/`Dilation`/`Deflate`/`Inflate` 六个 `VideoTransform` 变体；扩展 `VideoFrameFilterState` 的 `backgrounds`（每操作背景帧）与 `lag_old`（每操作逐平面 float 状态）；补解析器、像素分发和像素滤镜链检测。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 72 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 801 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra16.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **757/757 通过**；wasm target 通过 `-f "*backgroundkey*"`、`-f "*lagfun*"`、`-f "*erosion*"`、`-f "*deflate*"` 覆盖新增 5 项测试（每次均 2/2，含共享拒绝路径测试），均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra16-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（backgroundkey yuva420p blend、backgroundkey gbrap、lagfun gbrpf32le、erosion yuv420p、inflate gbrp）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra16-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1120 files)**；`restricted/source-files.txt` 801 项且排序校验通过；`video_filters_extra16.mbt` 无编译器诊断。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra16_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **backgroundkey**：只接受带 alpha 的平面格式（按 `vf_backgroundkey.c` 表：YUVA 420/422/444 的 8/9/10/12/16-bit，12-bit alpha 仅 422/444；GBRAP 8/10/12/16-bit；拒绝非 alpha、14-bit、浮点与大端）。每个操作首次调用时把首帧保存为背景，后续帧按平面 0/1/2 的绝对差之和计算 alpha；`blend > 0` 时先用 `min_diff - trunc(similarity * max * 3)` 与 `blend` 计算，再把浮点减法结果截断为整数 alpha；`blend == 0` 使用 `diff > min_diff ? max : 0`。所有像素差累加为 `sum`，在 `max_sum * threshold < sum`（按上游 float 语义比较）时把当前帧更新为背景；该更新在计算当前帧 alpha 之后生效，因此体现在下一帧。`max_sum` 的色度项按上游 `(w >> hsub) * (h >> vsub)` 向下取整；背景帧只使用颜色平面，alpha 不参与比较。
2. **lagfun**：整数路径支持非 alpha 的 planar gray/YUV/GBR 8–16-bit（含 yuvj 8-bit；额外保留 10-bit 4:4:0 无 alpha 分支），浮点路径支持 `grayf32le`/`gbrpf32le`/`gbrapf32le`；拒绝整数 alpha、其它浮点格式、大端与平面外格式。每个操作按平面保存首帧尺寸的 float 历史，首帧旧值为 0，因此整数首帧等于输入，浮点负值首帧变为 0；每帧按 `max(src, old*decay)` 更新并写回历史；整数输出用 `lrintf` 语义取整并夹到位深范围；`decay` 0–1，`planes` 0–15，帧尺寸在流中必须保持不变。
3. **neighbor（erosion/dilation/deflate/inflate）**：四个滤镜共享 `vf_neighbor.c` 的 8–16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray 格式集（复用 allow_alpha_12=true 校验：支持 4:2:2/4:4:4 的 12-bit alpha，拒绝浮点与大端；该兼容表在 extra17 批次修正为与上游一致）。`erosion`/`dilation` 的 `coordinates` 位 0–7 对应左上、上、右上、左、右、左下、下、右下；边界列按上游实现把部分“外侧”邻域替换为内侧相邻列（左边界用列 1、右边界用列 width-2），上下边界行折叠到当前行；`deflate`/`inflate` 忽略 `coordinates`，对全部 8 个邻域求和后除以 8，再把结果夹到中心值阈值窗口内；`threshold0`–`threshold3` 默认 65535，阈值 0 的平面原样复制。宽度为 1 的平面在受限实现中用中心值填满 8 邻域（上游会读取行 padding 之外的未定义数据），其余宽度行为与 9.0.2 参考逐字节一致。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补时间窗口/多帧缓冲类滤镜（如 `deflicker`、`shuffleframes`、`tile`/`untile`），或元数据输出类（`bitplanenoise`/`signalstats`），以及需要 framesync 的单输入/多输入滤镜；继续避开 GPL 滤镜。
