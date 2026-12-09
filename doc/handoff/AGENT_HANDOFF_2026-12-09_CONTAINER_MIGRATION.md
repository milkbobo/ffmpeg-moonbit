# 容器迁移与剩余功能交接

当前剩余项目及待核条目的公开资料复查见 [专利相关功能迁移交接](AGENT_HANDOFF_2026-12-09_PATENT_BACKLOG.md)。

复审修复补记（2026-12-09）。两批迁移已合并为 `6a35a62`。其后的修复包括 HLS VOD 保留媒体序号、CENC 写入按盒子布局计算 `saio`、CENC 读取在解密前校验子样本长度，以及将 AC-3/E-AC-3 帧头移入 `pending_review/ac3_shared`。IEC 61937 的 `libavformat` 公开入口继续接受原始字节，待核写入包改为接收门面提供的帧索引。独立构建已核对待核写入包的产物范围。

修复后 Wasm GC 相关测试 1934 项全部通过，另有 6 项 AC-3/E-AC-3 实样测试通过。受限独立快照核对通过，源码 345 条，CLI、仅读取、仅写入产物分别为 11、16、11 个。以下条目保留迁移期间的历史记录。

盘点日期为 2026-12-09，北京时间。工作目录为 `D:\project\FFmpeg-n9.0.2\moonbit`。本地 `master` 与本地记录的 `origin/master` 都指向 `19d3629`。上游对照库为 `D:\project\FFmpeg`，本次核对到的标签与提交为 `n9.0.3` / `76c070aa05`。专项迁移仍在工作树中。撰写本文前，`git status --porcelain=v1 -uall` 显示 95 条本地改动，含 49 个修改、4 个删除和 42 个未跟踪文件。接手时先查看现有改动，保留新文件及其门面接线。

## 还剩多少

| 统计范围 | 可核实数量 | 说明 |
| --- | ---: | --- |
| 已实现、仍有专用逻辑留在门面的容器方向 | 6 组 | 本次逐项核对的接手清单见下一节。每组可包含多个文件和读写方向。 |
| README 当前支持表明示的功能缺口 | 48 行 | `编解码支持范围` 的表格中，匹配「未实现」「无编码器」「编码器暂」或「目标码率控制待实现」的行数。多格式共用一行，部分格式在不同容器下重复，不能换算成 48 个独立功能。 |
| 与完整 FFmpeg n9.0.3 的差距 | 暂无总数 | 当前没有逐项对照的能力清单。完整差距需要逐一核对编解码方向、格式/profile、容器组合、滤镜和平台能力。项目以纯 MoonBit Wasm 为交付范围。 |

[分发清单第 5.5 节](../FORMAT_DISTRIBUTION.md#55-迁移批次总账已全部完成)的六个已完成批次是历史分目录总账。当前容器收尾以本交接的六组为准。功能支持以 [README 支持表](../../README.md#编解码支持范围)和实际入口、测试为依据。

## 六组已实现、待收尾的容器逻辑（2026-12-09 全部收尾）

| 顺序 | 待收尾组 | 收尾落位 |
| ---: | --- | --- |
| 1 | H.264 / HEVC 容器参数桥接 | 参数集解析本体（`h264_ps.mbt`、`hevc_ps.mbt` 及其解析测试）迁入 [patented/video_shared](../../patented/video_shared/)；首个 SPS 的 profile/裁剪尺寸/VUI 帧率/SAR 提取迁入 [patented/format_decode/h264_hevc_config.mbt](../../patented/format_decode/h264_hevc_config.mbt)（`h264_container_params` / `hevc_container_params`）。[codec_parameters.mbt](../../libavformat/codec_parameters.mbt) 只保留容器字段合并。独立读取构建的 `.core` 依赖已核对：拉入 `video_shared`，不拉入 `patented/h264`、`patented/hevc` 等编解码器包。 |
| 2 | Matroska 音视频组合的 AAC 写入 | `mkv_av_aac_private` 迁为 [patented/format_encode/mkv_aac_mux.mbt](../../patented/format_encode/mkv_aac_mux.mbt) 的 `mkv_av_aac_asc`；门面 [mkv_av_mux.mbt](../../libavformat/mkv_av_mux.mbt) 只保留组合音轨接线与 EBML 写入。 |
| 3 | MOV/fMP4 的 CENC 读取 | 四种 scheme 的样本解密核心（`cenc_ctr/cbc/cens/cbcs_decrypt` 与 `cenc_decrypt_sample`）及 `MovSubSample`/`MovEncSample` 迁入 [patented/format_decode/mov_cenc.mbt](../../patented/format_decode/mov_cenc.mbt)；`schm`/`tenc`/`senc`/`saiz`/`saio` 的 box 解析与轨道接线按交接原则保留在门面 atom 遍历中，`mov_decrypt_sample` 成为薄壳。 |
| 4 | AC-3 / E-AC-3 的 MP4/fMP4 写入 | 位率表、`dac3`/`dec3` 位序列化、`ac-3`/`ec-3` sample entry 与 fMP4 初始化段迁入新包 [pending_review/format_encode/mov_ac3_mux.mbt](../../pending_review/format_encode/mov_ac3_mux.mbt)；门面 `mp4_ac3_muxer_new`/`mp4_eac3_muxer_new` 只保留共享音频 muxer 接线。 |
| 5 | Opus 的 fMP4 初始化段 | `fmp4_opus_init_segment` 迁入 [pending_review/format_encode/mov_opus_mux.mbt](../../pending_review/format_encode/mov_opus_mux.mbt)；门面文件 `libavformat/fmp4_mux.mbt` 已删除。`dOps` 构建仍在 `restricted/format_encode`（公开规范）。 |
| 6 | IEC 61937 的 AC-3、E-AC-3 与 DTS 核心分支 | 突发校验与 (E-)AC-3 裸流开包（`av_ac3_open`，对应 ac3dec.c）迁入 [pending_review/format_decode/spdif_ac3_dts.mbt](../../pending_review/format_decode/spdif_ac3_dts.mbt)；突发类型选择与帧组合（`spdif_mux_ac3_stream`/`spdif_mux_dts_core_stream`）迁入 [pending_review/format_encode/spdif_ac3_dts.mbt](../../pending_review/format_encode/spdif_ac3_dts.mbt)。门面保留前导码、载体字序、`spdif_write_burst`、MPEG/TrueHD-MAT 分支与外层分发；DTS-HD Type IV 回调 `spdif_dts_core` 留在门面（服务于已拆至 patented 的 Type IV 模块）。 |

这六组是代码盘点出的接手任务，落位按 [AGENT.md](../../AGENT.md) 和[格式分发清单](../FORMAT_DISTRIBUTION.md)的现有分类执行。通用 MP4 atom、EBML、时间轴和公开 API 门面属于跨格式依赖。发现新的专用分支时可在对应组追加。

## 本轮已经落位

| 方向 | 已迁移内容 |
| --- | --- |
| 读取 `patented/format_decode` | MPEG-PS/VOB、AAC ADTS 与 LOAS/LATM、AMR 存储格式、FLV 专用视频和 AAC 标签、AAC 与 DTS-HD Type IV 的 IEC 61937 读取、MP4/MOV AAC 配置和 CAF AAC cookie、AV1 `av1C` 与 VP9 `vpcC`。 |
| 写入 `patented/format_encode` | MPEG-PS/VOB、AAC ADTS/LOAS/CAF/FLV 及 Matroska 单音轨、AAC 专用 MP4 sample entry、AMR 裸流/3GP、AAC 与 DTS-HD Type IV 的 IEC 61937 写入、MP4 转 MPEG-TS 的 Annex B 与音频配置、HLS VOD 资源与播放列表、DASH VOD 索引及 MPD、普通与 CENC fMP4 分片及专用初始化段。 |
| 共用 | AAC ASC 和声道布局位于 `patented/shared`；IEC 61937 的 AAC、DTS-HD Type IV 共用头部位于 `patented/format_shared`；DTS 核心帧边界规则仍在 `pending_review/shared`；通用 CAF、FLV 音频和 Matroska 音频写入工具位于 `restricted/format_encode`。 |

早期 MPEG-1/2 交接记录的是当时的代码路径。当前解码器位于 [patented/mpeg12_decode](../../patented/mpeg12_decode/)，原记录的容器向量仍可用于回归。见 [MPEG-1/2 交接](AGENT_HANDOFF_2026-12-08_MPEG12.md)。

## 上游能力缺口举例

- **VP9、MPEG-1/2 视频编码器**。项目可解码或重封装已有帧，编码器是独立移植任务。
- **AMR-NB、AMR-WB 编码器**。已有裸流与 3GP 的重封装。
- **DTS-HD 扩展子流解码**。现有解封装能提取并解出内嵌核心；Type IV 写入可以携带已有 EXSS。
- **AV1 目标码率控制**。README 将该能力列为待实现；AV1 帧间编码本体已有实现。
- **JPEG 2000 编码、HTJ2K**。README 的静态图像覆盖条目仍列为缺口。

以上示例应分别建立验收标准。历史交接中曾标为待做的条目可能已经实现，直接从当前源码和端到端测试核对。

## 验证记录与接手命令

- 2026-12-09 收尾后：`moon check --target wasm --no-render` 通过（仅既有警告）。专项 Wasm GC 回归 **1930 通过 / 0 失败**，覆盖下面命令中列出的包，另加 `patented/video_shared`、`patented/h264`、`patented/hevc`、`pending_review/format_encode`。独立构建核对：`patented/format_decode`（读取）拉入 `patented/video_shared` 但无任何编解码器 `.core`；`patented/format_encode`（写入）与 `pending_review/format_encode` 的 `.core` 依赖均在各自待核/专利归类内，读取与写入包互不依赖。受限快照（345 条源码路径）本轮未改动，沿用上一轮构建核对。
- 历史记录：收尾前一次专项 Wasm GC 回归为 **1462 通过 / 0 失败**，含不支持的 `vpcC` 版本仍可读取样本的测试。
- 写本交接时，以当前工作树重新生成独立受限源码快照。实际 **345 条源码路径**与白名单一致。独立 Wasm Release 构建的产物白名单全匹配，受限 CLI **11 个** `.core`，仅读取 **16 个**，仅写入 **11 个**。构建流程对应 [CI 配置](../../.github/workflows/moonbit.yml)。
- 最近一次 `moon check --target wasm --no-render` 通过，存在既有编译警告。上游署名检查覆盖 **26 个文件**。本地工作树尚未提交或推送，未重新运行全仓测试或发布 npm 包。

```powershell
moon check --target wasm --no-render
moon test libavformat patented/audio_decode patented/format_decode patented/format_encode patented/format_decode/latm pending_review/format_decode pending_review/format_encode patented/video_shared patented/h264 patented/hevc --target wasm-gc --no-render
python scripts/check_port_notices.py
git diff --check
```

修改包边界后，再独立构建 `patented/format_decode` 和 `patented/format_encode`，检查实际 `.core` 依赖。涉及 `restricted/` 时重复独立快照的三种构建。若准备创建受限 Git tag 或 npm 包，先核对快照文件清单和实际 npm 压缩包内容。
