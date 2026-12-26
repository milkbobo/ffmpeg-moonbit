# 视频滤镜扩展：despill / yaepblur / hsvkey / hsvhold（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `despill`（`libavfilter/vf_despill.c`）、`yaepblur`（`libavfilter/vf_yaepblur.c`）与 `hsvkey`/`hsvhold`（`libavfilter/vf_hsvkey.c`）4 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 56 增至 60。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra13.mbt` | `despill`（8-bit 打包 RGBA/BGRA/ARGB/ABGR 像素、`type`/`mix`/`expand`/`red`/`green`/`blue`/`brightness`/`alpha`、float 溢色图与 `av_clip_uint8`）、`yaepblur`（uint64 求和/平方积分图、边缘保持局部统计、`radius`/`r`、`sigma`/`s`、`planes`/`p`、半径按 ceil(min(w,h)/2) 截断）、`hsvkey` 与 `hsvhold`（HSV 距离关键色、float 运算、`hsvkey` 写 alpha / `hsvhold` 收缩 U/V 色度、8–16-bit 路径）。 |
| `restricted/media/video_filters_extra13_wbtest.mbt` | 4 项白盒测试、4 组 despill + 11 组 yaepblur + 9 组 hsvkey/hsvhold 参考向量逐字节比对（覆盖 rgba/bgra/argb/abgr、yuv420p/yuv444p10le/yuva420p/yuva444p10le/gbrp/gbrap/gray），以及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoDespillOptions`/`VideoYaepBlurOptions`/`VideoHsvKeyOptions`、四个 `VideoTransform` 变体，以及解析器、像素分发和像素滤镜链检测接线。无需新增格式解析或跨帧状态。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 60 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（共 795 项，已按字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra13.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm-gc 与 wasm target）：wasm-gc 完整 `restricted/media` 套件 **744/744 通过**；wasm target 通过 `-f "*despill*"`、`-f "*yaepblur*"`、`-f "*hsvkey*"` 共覆盖新增 4 项测试，均通过。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra13-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（despill rgba default、despill bgra blue、yaepblur yuv420p、hsvkey yuva420p、hsvhold yuv420p）输出均与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra13-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1117 files)**；`restricted/source-files.txt` 795 项且排序校验通过。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra13_ref/gen.py` 生成（不提交）。

## 已知边界与后续

1. **despill**：仅接受 8-bit 打包 `rgba`/`bgra`/`argb`/`abgr`（`Packed(4)` 且带 alpha，`co[4]` 直接取红/绿/蓝/alpha 槽位）；公式按上游 float 计算，`factor=(1-mix)*(1-expand)`，alpha 模式以 `1-spillmap` 覆盖 alpha 字节；默认 `green` 屏、mix 0.5、green scale -1。
2. **yaepblur**：积分图使用 `UInt64` 并按 luma 宽度 `frame.width+1` 作 stride（与上游一致），均值/方差/输出均为整数运算（`(sigma*mean + var*src)/(sigma+var)`）；半径按 `min(radius, ceil_shift(min(w,h),1))` 截断，`radius=0` 或未选平面保持原样；支持与 `fillborders` 相同的非浮点、非大端 8–16-bit 平面 YUV/YUVA、GBR/GBRA 与 packed gray 格式；`radius`/`r`、`sigma`/`s`、`planes`/`p` 别名已接。
3. **hsvkey / hsvhold**：HSV 数学保持单精度运算，`atan2f` 以 `av_atan2` 双精度结果舍入到 float 实现（测试向量与 9.0.2 逐字节一致）；`hue` 先按上游 `FFSIGN * M_PI * fmodf(526-fabsf(hue),360)/180` 转为 float；`hsvkey` 仅接受平面 YUVA 420/422/444 8/9/10/12(422/444)/16-bit，`hsvhold` 接受平面 YUV/YUVA 420/422/444 8/9/10/12(alpha 422/444)/14(仅无 alpha)/16-bit（拒绝 `yuvj`、浮点与大端）；`hsvhold` 的色度循环用 `width>>hsub` / `height>>vsub` 的 floor 尺寸并只修改 U/V，`hsvkey` 只写 alpha 平面。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `il`（(de)interleave fields，纯像素行重排）、`premultiply_dynamic`（单输入 inplace alpha 路径，需确认 rawvideo color_range/alpha_mode 语义）、`dedot`（需扩展多帧延迟模型）或先扩展链路输入模型以支持 `threshold`/`lut2` 等多输入滤镜；继续避开 GPL 滤镜与多输入滤镜。
