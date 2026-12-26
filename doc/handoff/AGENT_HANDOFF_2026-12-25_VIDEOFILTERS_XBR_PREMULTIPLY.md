# 视频滤镜扩展：xbr / premultiply / unpremultiply / premultiply_dynamic（2026-12-25）

本轮继续按“常用音视频工具”补齐视频滤镜，从 FFmpeg 9.0.3 移植 `xbr`（`libavfilter/vf_xbr.c`）与 `premultiply`、`unpremultiply`、`premultiply_dynamic`（`libavfilter/vf_premultiply.c`）共 4 个 LGPL-2.1-or-later 视频滤镜到受限源码，并接入既有 Y4M / 原始帧双端入口（CLI `y4m-filter` / `filter-video-frame`，JS `y4mFilter` / `filterVideoFrame`）。无新增 CLI 命令、JS 方法或 Wasm 导出；受限视频滤镜数量从 78 增至 82。

## 已交付

| 文件 | 内容 |
| --- | --- |
| `restricted/media/video_filters_extra19.mbt` | `xbr`（2/3/4 倍 xBR 去像素化缩放：仅小端 `bgr0`/AV_PIX_FMT_0RGB32，按 RGB 到 YUV 距离表实现 pixel_diff，FILT2/3/4 四向宏的 Alpha 混合分支与邻域钳制，输出尺寸随倍率变化）；`premultiply`/`unpremultiply`（单输入 `inplace=1`，按 planes 掩码对 `yuva444p` 8/9/10/12/16-bit、`gbrap` 8/10/12/16-bit、`gbrapf32le` 的选定平面用帧内 alpha 做原位预乘/反预乘，YUV 亮度使用 offset 变体、色度使用居中变体，GBR 使用直接乘除，alpha 原样复制）；`premultiply_dynamic`（无 alpha_mode 元数据时原样通帧）。 |
| `restricted/media/video_filters_extra19_wbtest.mbt` | 4 项白盒测试：3 组 xbr（n=2/3/4）、10 组 premultiply（含 planes 掩码、f32 与动态直通、9/10/16-bit 与 8-bit）、7 组 unpremultiply 参考向量及解析/格式拒绝路径。 |
| `restricted/media/video_geometry.mbt`、`video_pixel.mbt`、`video_filters.mbt`、`video_filter_parse.mbt` | 新增 `VideoXbrOptions`/`VideoPremultiplyOptions`、`Xbr`/`Premultiply`/`Unpremultiply`/`PremultiplyDynamic` 四个 `VideoTransform` 变体；补解析器、像素分发和像素滤镜链检测（无需跨帧状态）。 |
| 文档/清单 | `restricted/browser/README.md`、`doc/FORMAT_DISTRIBUTION.md`、`doc/NPM_CLI_REMAINING.md`、`doc/NPM_CLI_GAP_REVIEW.md`、`doc/NPM_CLI_INTEGRATION_AUDIT.md`、`doc/NPM_FEATURE_CHECKLIST.md` 更新为 82 个视频滤镜；`restricted/source-files.txt` 新增 2 个文件（805→807 项，已按字符码字典序排序）；`scripts/check_port_notices.py` 登记 `video_filters_extra19.mbt` 的上游路径、版权与 LGPL 声明检查。 |

## 验证记录

- 新增测试（wasm target）：`moon test --target wasm --target-dir _build/extra19-test restricted/media -f "*xbr matches*"`、`-f "*premultiply*"` 覆盖新增 4 项测试，均通过（premultiply 过滤匹配到 premultiply/unpremultiply/拒绝共 3 项 + xbr 1 项）。
- 完整 `restricted/media` 套件：`moon test --target wasm-gc --target-dir _build/extra19-full restricted/media` → **769/769 通过**。
- 受限 CLI 构建：`moon build --target wasm --release --target-dir _build/extra19-cli restricted/cmd/restricted` → exit 0；冒烟 5 条 `filter-video-frame`（xbr bgr0 n=3、premultiply yuva444p、unpremultiply yuva444p、premultiply gbrapf32le、premultiply_dynamic gbrapf32le）输出均与参考逐字节一致（576/48/48/192/192 字节）。
- 受限 browser Wasm 构建：`moon build --target wasm-gc --release --target-dir _build/extra19-browser restricted/browser` → exit 0。
- 许可声明检查：`python scripts/check_port_notices.py` → **Port notice check passed (1123 files)**；`restricted/source-files.txt` 807 项且排序校验通过；新增源文件与测试文件无编译器诊断。
- FFmpeg 9.0.2 参考向量由 `scratch/filter_extra19_ref/gen.py` 生成（`-cpuflags 0 -filter_threads 1`，不提交）。

## 已知边界与后续

1. **xbr**：按上游 `FILTER_SINGLE_PIXFMT(AV_PIX_FMT_0RGB32)` 仅接受小端 `bgr0`（`AV_PIX_FMT_0RGB32 = AV_PIX_FMT_NE(0RGB, BGR0)`），拒绝 `0rgb`/`rgb24`/`rgba` 等其它打包格式及非 8-bit 布局。`n` 范围 2–4（默认 3），输出宽高按倍率放大；`pixel_diff` 使用与上游 1<<24 查找表等价的按需 RGB→YUV 整数公式（含 `u`/`v` 负值到 uint32 的取模与字节掩码行为），FILT2/3/4 的邻居坐标按源指针语义做边界钳制，`ALPHA_BLEND_*` 用 UInt32 位运算复现（注意 FILT4 宏参数顺序为 N15,N14,N11,N3,… 的非升序，已按宏定义对齐）。该实现不分配 64MB 查找表，按需计算以适配 wasm 运行环境；测试帧与参考逐字节一致。
2. **premultiply / unpremultiply**：上游默认 `inplace=0` 需要第二路 alpha 输入，单输入受限链不支持，因此这两个滤镜在 `inplace=0` 时运行期拒绝，必须显式 `inplace=1` 使用帧内 alpha 平面。接受格式严格按 `alpha_pix_fmts`：`yuva444p` 8/9/10/12/16-bit、`gbrap` 8/10/12/16-bit、`gbrapf32le`（拒绝大端、4:2:0/4:2:2、GBRAP9/14、非 alpha 格式）。`planes` 范围 0–15（默认 15），alpha 平面（p=3）始终原样复制；未选中平面保持输入像素。YUV444 亮度平面按 `premultiply8offset`/`premultiply16offset`/`unpremultiply8offset`/`unpremultiply16offset`（offset=16<<(depth-8)）处理，色度平面按居中（yuv）变体处理；GBRAP 平面使用无 offset 直接乘除（8/16-bit 与 f32）。受限帧没有 color_range 与 alpha_mode 元数据，因此对这些帧固定走 raw 帧对应的分支（未标记 range → 亮度 offset、GBR 非 offset）。测试参考显式使用 `-alpha_mode straight`（premultiply）与 `-alpha_mode premultiplied`（unpremultiply）生成，避免 FFmpeg CLI 对未标记 raw 帧自动插入 `auto_premultiply_dynamic` 转换；受限链不做 alpha_mode 自动插入，`unpremultiply` 直接施加反预乘公式（调用者需保证输入已预乘）。
3. **premultiply_dynamic**：上游在 `inplace=1` 且输入/输出 alpha_mode 相同时克隆原帧；受限原始帧无 alpha_mode 元数据，对应 FFmpeg raw 帧未标记场景，因此该滤镜为格式校验后原样返回帧（测试与 FFmpeg 9.0.2 `premultiply_dynamic` 输出逐字节一致）。仍按 alpha 格式表校验输入布局。
4. **未提交**：本片改动保留在工作树（仓库另有大量既有未提交改动，`scratch/ffv1_cmp/drv/cmp3.mbt` 仍保持 22 个既有编译错误），未 commit、未打 tag、未发布 npm。
5. **下一步建议**：可继续补 `tmix`（因果多帧加权混合，需新增每操作帧窗口与 running sum 状态）、`elbg`（需移植 `libavcodec/elbg.c`，pal8=0 路径或扩展索引输出模型）、`dedot`/`deflicker`/`tmidequalizer`（需要前瞻帧窗口或 EOF flush 的流式模型扩展）等；继续避开 GPL 滤镜及多输入 framesync 滤镜。
