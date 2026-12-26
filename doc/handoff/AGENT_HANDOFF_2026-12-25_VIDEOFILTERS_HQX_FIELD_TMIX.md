# 视频滤镜扩展：hqx / field / tmix（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 的 `libavfilter/vf_hqx.c`、`libavfilter/vf_field.c` 与 `libavfilter/vf_mix.c` 移植 `hqx`（ISC）、`field`（LGPL-2.1-or-later）与 `tmix`（LGPL-2.1-or-later）3 个滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 87 增至 90。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra21.mbt` | 3 个滤镜实现：`hqx` 对 8-bit 打包 BGRA（`AV_PIX_FMT_RGB32`）按 2/3/4 倍执行 hq2x/hq3x/hq4x 放大，按需计算 `rgb2yuv`（保留原 32 位无符号回绕语义）、YUV 差阈值 `yuv_diff`、`interp_2px`/`interp_3px` 与 `k_shuffled` 掩码模板，输出尺寸随倍率变化；`field` 输出 `(h + (top?1:0))/2` 的抽场帧，按平面复制 `2*y + (bottom?1:0)` 行，底部场校验色度平面完整性与高度下限；`tmix` 维护每操作帧窗口与快速路径 running sum（8-bit 用 uint16 回绕、9–16-bit 用 int32/uint32 求和、浮点用单精度），实现均匀权重快速路径与非均匀权重的 `lrintf` 舍入裁剪路径，支持 `frames`/`weights`/`scale`/`planes` 与未选中平面复制最旧帧语义。 |
| `restricted/media/video_filters_extra21_wbtest.mbt` | 4 项白盒测试：4 组 `hqx`（n=2/3/4 及小图）、9 组 `field`（yuv420p 上下、yuv444p 奇数高度、yuv422p、yuv420p10le、rgb24 上下、gbrap 位置参数 `field=top`、gray16le）、18 组 `tmix` 多帧状态参考向量（默认快速路径、`weights=1|2|3` 与空格分隔、`planes=1/3`、frames=1/2/3/4、`scale=0.5`、权重补全、单帧、rgb24、yuv444p10le、gbrap、grayf32le）与 1 项解析/格式/维度拒绝测试。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoHqxOptions`、`VideoFieldOptions`、`VideoTmixOptions` 与 `Hqx`/`Field`/`Tmix` 三个 `VideoTransform` 变体；新增解析器 `extract_parse_hqx`/`extract_parse_field`/`extract_parse_tmix`（含按空格/`|` 分词的权重解析、行首浮点解析、缺失权重沿用上一项、`scale` 的快速路径判定）；像素分发、像素滤镜链检测与 `VideoFrameFilterState.tmix_states` 运行时字段接线（`video_filter`、`filter_y4m` 及 `video_filters_extra18_wbtest.mbt` 状态构造同步初始化）。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 90 个视频滤镜并补充行为/限制说明；`restricted/source-files.txt` 新增 2 个文件（809→811 项，按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra21.mbt` 的上游路径、版权、ISC 许可短语与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra21-test restricted/media -f "*hqx matches*"`、`-f "*field matches*"`、`-f "*tmix matches*"`、`-f "*hqx, field and tmix*"` 各 1/1 通过（共 4/4 项新测试）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra21-full restricted/media` → **779/779 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra21-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（hqx n=2 bgra 8x6 768 字节、hqx n=4 bgra 8x6 3072 字节、field=type=top yuv420p 8x6 40 字节、field=type=bottom rgb24 5x3 15 字节、tmix=frames=3 单帧 yuv420p 4x3 20 字节）输出均与 FFmpeg 9.0.2 参考逐字节一致；另用 `y4m-filter` 对 4 帧 yuv420p 4x3 Y4M 执行 `tmix=frames=3`，输出 80 字节与参考逐字节一致。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra21-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1125 files)**；`restricted/source-files.txt` 811 项且排序校验通过；`moon check` 无 `video_filters_extra21` 相关诊断（仓库既有 `scratch/ffv1_cmp/drv/cmp3.mbt` 22 个错误保持不变）。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra21_ref/gen.py` 与 `make_test.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **`hqx` 格式边界**：严格匹配上游 `FILTER_SINGLE_PIXFMT(AV_PIX_FMT_RGB32)`，受限端仅接受 8-bit 打包 `bgra`（小端 RGB32，channel order B/G/R/A）；其他 `rgba`/`argb`/`abgr`、packed RGB、planar 与 float 格式均拒绝。`rgb2yuv` 改为按需计算而非 16M 表，保持上游 init 表的无符号 32 位算术（YUV 差与模板条件均按掩码字节比较）。
2. **`field` 格式边界**：输出尺寸由输入高度与 `top`/`bottom` 决定；底部场按上游 `AV_CEIL_RSHIFT` 规则检查色度平面完整（例如 yuv420p 8x6 底部场拒绝），高度为 1 的底部场（输出高度 0）拒绝。受限像素管线不提供 `pal8` 的 `VideoPixelInfo`，因此 `field` 不能用于索引帧（几何链仍可用）；其余打包/平面、8–16-bit 及 float 布局均可用。
3. **`tmix` 行为细节**：`frames=1` 原样返回输入；窗口首帧在未满时复制首帧参与平均；均匀权重且 `scale` 满足上游快速路径判定时走 running sum（8-bit 使用 uint16 累加并按 16 位回绕，9–16-bit 使用 32 位求和，float 使用单精度、无裁剪）；非均匀权重走 `lrintf`（ties-to-even）再按格式范围裁剪，8-bit 的 `av_clip_uint8` 路径与既有辅助函数一致（INT_MIN → 255）。未选中平面复制的上游 `in[0]`（对 tmix 为帧窗口最旧帧）行为已保留；拒绝大端和 indexed 格式。运行时状态保存在 `VideoFrameFilterState.tmix_states`（按滤镜操作索引）。
4. **解析细节**：`tmix` 权重支持空格或 `|` 分隔，按 `sscanf("%f")` 风格解析行首浮点数（尾部非数字忽略），权重缺失时沿用上一项；`field` 接受 `type=top|bottom`、`0|1` 以及位置参数 `top|bottom`；所有选项越界、未知选项与非法 token 均报错。
5. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动），未 commit、未打 tag、未发布 npm。
6. **下一步建议**：可继续补 `bitplanenoise`/`entropy`（元数据/日志型需评估）、`tmix` 的更多格式或双输入 `mix`（需 framesync 多输入模型），或继续考虑 `shuffleframes`/`freezeframes`/`tile`/`untile`（需要多帧缓存）；继续避开 GPL 滤镜（`histeq`、`find_rect`、`repeatfields`、`mcdeint`、`sab`、`phase`、`cover_rect` 等）、DNN/外部模型（`derain`、`sr`）与需要 EOF flush 的流式模型滤镜。
