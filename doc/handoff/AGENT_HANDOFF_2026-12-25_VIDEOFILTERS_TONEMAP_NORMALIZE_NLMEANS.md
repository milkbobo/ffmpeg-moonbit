# 视频滤镜扩展：tonemap / normalize / nlmeans（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `tonemap`（`libavfilter/vf_tonemap.c`）、`normalize`（`libavfilter/vf_normalize.c`）与 `nlmeans`（`libavfilter/vf_nlmeans.c`，含 `libavfilter/vf_nlmeans_init.h` 的标量积分/权重实现）3 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `filter-video-frame`，JS `filterVideoFrame`；Y4M 入口不支持这三个滤镜的格式，因此多帧 `normalize` 通过白盒 `video_filter_stateful` 验证）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 75 增至 78。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra18.mbt` | `tonemap`（none/linear/gamma/clip/reinhard/hable/mobius 七种色调映射算法、参数初值解析、RGB 系数 desaturation、默认 peak 10.0、alpha 复制）、`normalize`（逐通道 min/max 扫描、滚动历史平滑、black/white 输出点映射与 LUT、8/16-bit packed RGB/RGBA 及平面 GBR/GBRA，跨帧历史状态）、`nlmeans`（非局部均值去噪：权重表、平方差积分图、patch/research 奇偶化、chroma 覆盖与 8-bit 平面 YUV/GBRP/packed gray）。 |
| `restricted/media/video_filters_extra18_wbtest.mbt` | 4 项白盒测试：9 组 tonemap（gbrpf32le 七种算法/默认参数及 gbrapf32le alpha 路径）、8 组 normalize（rgb24/gbrp/gbrap/rgba/gbrp16le/rgb48le/rgba64le 与 3 帧平滑状态测试）、8 组 nlmeans（yuv420p 默认及自定义、gbrp、gray 默认与偶数化参数、yuv440p/yuv410p/yuv411p）参考向量及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoToneMapOptions`/`VideoNormalizeOptions`/`VideoNlmeansOptions`、`Tonemap`/`Normalize`/`Nlmeans` 三个 `VideoTransform` 变体；扩展 `VideoFrameFilterState` 的 `normalize_states`（每操作平滑历史与帧计数）；补解析器、像素分发和像素滤镜链检测。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 78 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（803→805 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra18.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra18-test restricted/media -f "*tonemap matches*"`、`-f "*normalize matches*"`、`-f "*nlmeans matches*"`、`-f "*tonemap, normalize and nlmeans reject*"` 各 1/1 通过（共 4/4 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra18-full restricted/media` → **765/765 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra18-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（tonemap linear gbrpf32le、tonemap linear gbrapf32le、normalize smoothing/independence/strength rgb24、normalize rgb48le、nlmeans yuv420p custom）输出均与 FFmpeg 9.0.2 参考逐字节一致（144/192/36/48/72 字节）。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra18-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1122 files)**；`restricted/source-files.txt` 805 项且排序校验通过；`video_filters_extra18.mbt` / `video_filters_extra18_wbtest.mbt` 无编译器诊断。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra18_ref/gen.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）；`tonemap` 的 `gbrapf32le` 参考向量因 FFmpeg 9.0.2 在 rawvideo 直通 alpha 平面行进 `av_image_copy_plane` 时断言失败，参考生成时经 `format=gbrapf32be,format=gbrapf32le` 无损往返强制由 swscale 分配帧后测得，端口实现本身不受该生成器问题影响。

## 已知边界与后续

1. **tonemap**：只接受 `gbrpf32le`/`gbrapf32le`（拒绝大端、非浮点和其他格式），与上游 `FILTER_PIXFMTS` 一致。`tonemap` 选项接受枚举名或 0–6 数值，`param` 需为正有限数（默认按算法解析：gamma 1.8f、mobius 0.3f、reinhard 对给定参数做 `(1-p)/p`、其余默认 1.0），`desat` 默认 2 且按 RGB 三通道等权系数（1,1,1）参与去饱和（与受限 rawvideo RGB 帧在 FFmpeg 9.0.2 中的实际行为一致；无色彩空间元数据可切换其他系数），`peak` 为 0 时使用默认 10.0（无 HDR 帧 side data，无法触发 SMPTE2084 的 100.0 分支）。所有算法运算按上游 float/double 混合精度实现，输出 float 逐位匹配参考；alpha 平面原样复制。
2. **normalize**：接受 `rgb24`/`bgr24`/`argb`/`rgba`/`abgr`/`bgra`/`0rgb`/`rgb0`/`0bgr`/`bgr0`、小端 `rgb48`/`bgr48`/`rgba64`/`bgra64`，以及平面 `gbrp` 8/9/10/12/14/16-bit 与 `gbrap` 8/10/12/16-bit（拒绝浮点与大端）。`blackpt`/`whitept` 解析颜色名或 `#`/`0x` 十六进制（忽略 alpha 通道），按上游公式计算 `sblackpt`/`swhitept`（8-bit 时含低位偏置，因此 whitept=white 得到 256，在非等值 LUT 分支由 `av_clip_uintp2_c` 裁剪）；同一滤波链的平滑历史按操作索引保存在 `VideoFrameFilterState.normalize_states`，`frame_num` 每帧递增，`smoothing` 大于等于 0 且历史环满后丢弃最旧值；未使用的打包填充字节与 alpha 通道保持不变。多帧平滑测试使用同一 `VideoFilterState` 连续调用 3 帧与 3 帧 FFmpeg 参考比对（首帧、历史平均与丢弃最旧值三阶段）。
3. **nlmeans**：按 `vf_nlmeans.c` 像素格式表只接受 8-bit 平面 `yuv410p`/`yuv411p`/`yuv420p`/`yuv422p`/`yuv440p`/`yuv444p` 及对应 `yuvj` 全范围变体（均不含 alpha）、`gbrp` 与 packed `gray8`，拒绝浮点、大端和其他位深/alpha 格式。`s` 范围 1–30（默认 1），`p` 默认 7、`pc` 默认 0（取 `p`）、`r` 默认 15、`rc` 默认 0（取 `r`），范围均为 0–99；偶数尺寸在默认回退前后按上游规则变为奇数再加一，半尺寸为 patch/research 窗口半径；平面索引 0 使用 luma 的 `p`/`r`，其余平面使用 chroma 的 `pc`/`rc`（对 `gbrp` 的 G/B 平面同样适用）。权重表按 `exp(-i * pdiff_scale)` 以双精度计算后截断为 float，积分图使用 uint32 乘法累加并保留补零顶行/左列；无有效像素重叠的偏移跳过（上游单线程执行 `nb_jobs<=0` 时不执行 slice，等价于无贡献）；中心像素以权重 1 参与平均并截断到 0–255。默认参数在 8×6/6×4 小帧上按参考运行时间可接受。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动，`scratch/ffv1_cmp/drv/cmp3.mbt` 仍保持 22 个既有编译错误），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `elbg`（需移植 `libavcodec/elbg.c`，posterize/pal8 输出）、`xbr`（仅 `0rgb32`，2×/3×/4×）、`tmidequalizer`（多帧缓冲）、`dedot`/`deflicker`/`shuffleframes`（需扩展流式窗口模型）或 `premultiply_dynamic`（语义受限需文档标注）；继续避开 GPL 滤镜及 `amplify` 等多输入 framesync 滤镜。
