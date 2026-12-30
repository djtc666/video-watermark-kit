# video-watermark-kit

视频固定位置水印去除工具包：**Qwen Desktop Skill + 独立批处理脚本**，基于 FFmpeg `delogo` 滤镜。适用于去除视频角落的平台水印、台标、logo（如右下角的半透明角标）。

> ⚠️ **请仅处理你自己拥有版权或已获授权的视频。** 他人作品的水印通常是版权标识，去除后传播可能构成侵权。

---

## 目录

- [项目简介](#项目简介)
- [工作原理](#工作原理)
- [目录结构](#目录结构)
- [环境要求](#环境要求)
- [安装](#安装)
- [使用方法](#使用方法)
- [如何确定水印坐标](#如何确定水印坐标)
- [三种去水印方法对比](#三种去水印方法对比)
- [常见问题](#常见问题)
- [版权与免责声明](#版权与免责声明)

---

## 项目简介

本项目把一套经过真实视频验证的去水印流程沉淀为可复用的工具：

1. **Qwen Desktop Skill**（`remove-video-watermark/`）：在 Qwen Desktop 里说一句"帮我去掉这个视频右下角的水印"，AI 自动完成 *读取参数 → 抽帧视觉定位水印坐标 → delogo 修复 → 抽帧放大验证 → 输出新文件* 的全流程。
2. **独立脚本**（`remove-video-watermark/scripts/delogo.bat`）：不依赖任何 AI 工具，一条命令完成去水印，适合手动使用或集成到自己的流程。

特点：

- ✅ **原视频永不改动**，输出始终是新文件
- ✅ 音频流直接复制（`-c:a copy`），不损失音质
- ✅ 视频高质量重编码（H.264 CRF 18），肉眼几乎无损
- ✅ 处理前后抽帧对比验证，效果可检查
- ✅ 脚本自动探测随包 `tools\ffmpeg.exe`，也支持系统 PATH 中的 ffmpeg

## 工作原理

FFmpeg 的 [`delogo` 滤镜](https://ffmpeg.org/ffmpeg-filters.html#delogo)针对**固定位置的矩形水印**：取矩形四周边缘的像素，向内部做插值填充，从而"抹掉"水印区域。

- 背景平滑或虚化（人像虚化背景、天空、纯色）时，效果接近无痕；
- 水印压住清晰的结构线条或复杂纹理时，会留下一块轻微的插值模糊——这是数学插值的固有局限，不是参数问题；
- 本项目**不包含 AI 视频修复（inpainting）模型**，大面积半透明水印只能减轻、无法无痕去除。

## 目录结构

```
video-watermark-kit/
├── README.md                     ← 本说明
├── LICENSE                       ← MIT（覆盖本仓库的 skill、脚本与文档）
├── .gitignore
└── remove-video-watermark/       ← Qwen Desktop skill（整体复制即可安装）
    ├── SKILL.md                  ← AI 执行的去水印工作流
    └── scripts/
        └── delogo.bat            ← 一键去水印脚本（可独立使用）
```

> 本仓库**不包含 FFmpeg 二进制**（单个 exe 约 242MB，超过 GitHub 100MB 单文件限制）。按下文[安装](#安装)一节自行获取，只需一条命令。

## 环境要求

| 项目 | 要求 |
|---|---|
| 操作系统 | Windows 10 / 11（脚本为 cmd 批处理；ffmpeg 命令本身跨平台） |
| FFmpeg | 任意较新版本，需包含 `delogo` 滤镜与 `libx264` 编码器（常见发行版均自带） |
| Qwen Desktop | 可选。仅"方法一"需要；手动使用脚本不需要 |

## 安装

### 第 1 步：安装 FFmpeg（必选）

任选其一：

```bat
:: 方式 A：winget（Windows 10/11 自带）
winget install Gyan.FFmpeg
```

- 方式 B：到 <https://www.gyan.dev/ffmpeg/builds/> 或 <https://ffmpeg.org/download.html> 下载 Windows 构建，解压后把 `bin` 目录加入系统 `PATH`。
- 方式 C（绿色用法）：把 `ffmpeg.exe` 放到本仓库根目录的 `tools\` 文件夹里（自建即可，已被 `.gitignore` 排除）。`delogo.bat` 会**自动优先使用**它，无需配置 PATH。

验证安装：

```bat
ffmpeg -version
```

### 第 2 步：安装 Skill（可选，仅 Qwen Desktop 用户）

1. 把 `remove-video-watermark` 整个文件夹复制到：
   ```
   %USERPROFILE%\.qwen-desktop\skills\
   ```
   （没有 `skills` 目录就新建一个。）
2. 新开一个 Qwen Desktop 会话，skill 即生效。

## 使用方法

### 方法一：Qwen Desktop Skill（推荐，全自动）

新会话中任选一种触发方式：

- 输入 `/remove-video-watermark` 并附上视频文件；
- 或直接说：**"帮我去掉这个视频右下角的水印"** 并附上视频。

AI 会自动执行：

1. `ffprobe` 读取分辨率、帧率、时长、编码；
2. 在开头/中段/结尾抽帧，视觉定位水印的精确像素矩形，并确认位置固定；
3. 用 `delogo` 处理（外扩约 4px 边距），输出新文件；
4. 对输出抽帧放大验证，如实报告是否有残留痕迹；
5. 交付新文件路径，删除临时帧图，原视频保持未动。

### 方法二：一键脚本（无需 AI）

```bat
remove-video-watermark\scripts\delogo.bat <输入视频> <x> <y> <w> <h> [输出视频]
```

| 参数 | 含义 |
|---|---|
| `输入视频` | 原视频路径（含空格请加引号） |
| `x` `y` | 水印矩形**左上角**像素坐标 |
| `w` `h` | 水印矩形的宽、高（像素） |
| `输出视频` | 可选。省略时自动生成 `<输入名>_delogo.mp4` |

示例（1280×720 视频，右下角约 91×47 的水印，外扩 4px 边距）：

```bat
remove-video-watermark\scripts\delogo.bat "我的视频.mp4" 1139 651 101 57
:: 输出：我的视频_delogo.mp4

remove-video-watermark\scripts\delogo.bat "我的视频.mp4" 1139 651 101 57 "D:\out\clean.mp4"
```

脚本逻辑：优先使用 `%~dp0..\..\tools\ffmpeg.exe`（即仓库根目录 `tools\`），否则回退到 PATH 中的 `ffmpeg`。

### 方法三：原始 FFmpeg 命令（跨平台）

```bat
ffmpeg -y -i "input.mp4" -vf "delogo=x=1139:y=651:w=101:h=57" -c:v libx264 -crf 18 -preset slow -c:a copy "output.mp4"
```

- `-crf 18`：视觉近无损的质量档位（数值越小质量越高、体积越大）；
- `-preset slow`：更高压缩效率，速度换体积；追求速度可改 `medium`；
- `-c:a copy`：音频不重编码；
- 水印只在某时间段出现时，加 `enable='between(t,起始秒,结束秒)'`：
  ```
  -vf "delogo=x=1139:y=651:w=101:h=57:enable='between(t,0,5)'"
  ```

## 如何确定水印坐标

1. 抽一帧：
   ```bat
   ffmpeg -y -i "视频.mp4" -frames:v 1 frame.png
   ```
2. 用"画图"（mspaint）打开 `frame.png`，鼠标悬停在水印矩形的左上角和右下角，读取状态栏显示的像素坐标；
3. 计算 `w = 右下x − 左上x`，`h = 右下y − 左上y`；
4. **四周各外扩约 4 像素**边距（左上角坐标各减 4，宽高各加 8），给插值留出过渡带；
5. 矩形**不能贴到画面边缘**（四周至少留 1px），否则 delogo 报错。

## 三种去水印方法对比

| 方法 | 原理 | 优点 | 缺点 | 适用场景 |
|---|---|---|---|---|
| **delogo**（本项目默认） | 边缘像素插值填充 | 保留完整画面 | 复杂背景留轻微模糊块 | 固定位置水印、背景较平滑 |
| **crop 裁剪** | 直接裁掉含水印的画面边缘 | 最干净、无修复痕迹 | 损失部分画面、改变分辨率 | 水印在边角、画面边缘可舍弃 |
| **模糊/色块遮挡** | 用马赛克或色块盖住 | 简单粗暴 | 不是真正去除，观感差 | 兜底方案 |

crop 示例（裁掉底部 60 像素）：

```bat
ffmpeg -y -i "input.mp4" -vf "crop=iw:ih-60:0:0" -c:v libx264 -crf 18 -c:a copy "output.mp4"
```

## 常见问题

**Q：处理后水印位置有一块模糊，正常吗？**
正常。delogo 是插值修复，水印压住清晰线条/纹理时会留下模糊块。介意的话改用 crop 裁剪，或接受轻微痕迹。

**Q：水印会移动/时有时无怎么办？**
按时间段分别处理：给 delogo 加 `enable='between(t,a,b)'`，或把视频分段处理后拼接。Qwen skill 会自动识别这种情况。

**Q：为什么仓库里不带 ffmpeg.exe？**
单个 exe 约 242MB，超过 GitHub 单文件 100MB 限制。用 `winget install Gyan.FFmpeg` 一条命令即可安装，或把 exe 放进本地 `tools\` 目录（脚本自动识别）。

**Q：画质会下降吗？**
视频流以 CRF 18 重编码，肉眼几乎无损；音频流原样复制。只有水印矩形区域被修改，其余画面内容不变。

**Q：支持 macOS / Linux 吗？**
`delogo.bat` 是 Windows 批处理；macOS/Linux 直接用"方法三"的 ffmpeg 命令即可，滤镜参数完全相同。Qwen skill 中的命令也注明了跨平台替换方式。

## 版权与免责声明

- 本项目仅供处理**你自己拥有版权或已获授权**的视频（例如自己用带水印的试用软件导出的作品）。去除他人作品水印后传播可能构成侵权，后果由使用者自行承担。
- 本仓库的 skill、脚本与文档以 [MIT](LICENSE) 许可开源。
- [FFmpeg](https://ffmpeg.org) 是独立项目，采用 LGPL/GPL 许可（取决于构建配置），**不随本仓库分发**。自行下载的二进制请遵守其随附许可（如 gyan.dev 构建为 GPLv3，附 LICENSE 与源码说明）。

## 致谢

- [FFmpeg](https://ffmpeg.org) 及其 `delogo` 滤镜
- [gyan.dev](https://www.gyan.dev/ffmpeg/builds/) Windows 构建
