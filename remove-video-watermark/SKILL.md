---
name: remove-video-watermark
description: "去除视频中固定位置的水印/台标/logo（如右下角平台水印）。当用户要求给视频去水印、去掉角标或 logo 时使用。用本机 ffmpeg 抽帧定位水印像素坐标，以 delogo 滤镜修复（备选裁剪/模糊遮挡），输出新文件并抽帧验证，原视频保持不变。"
---

# 视频去水印（ffmpeg delogo）

仅处理用户自有版权或已获授权的视频。他人作品的水印通常是版权标识，去除后传播可能构成侵权；来源不明时先提醒并确认。

## 前置条件

- 需要 ffmpeg/ffprobe，用 `ffmpeg -version` 验证。不在 PATH 时，若存在随包工具目录（如本 skill 上两级目录下的 `tools/`），改用其中可执行文件的绝对路径。
- 命令按 Windows cmd 编写；其他系统替换为对应 shell 的路径与引号风格。
- 临时帧图放临时目录（如 `.qwen/tmp/`），完成后删除。输出视频放工作目录并注册为工件。

## 步骤

1. **读取参数**（分辨率、帧率、时长、编码）：
   ```
   ffprobe -v error -select_streams v:0 -show_entries stream=width,height,r_frame_rate,duration,codec_name -of default=noprint_wrappers=1 "input.mp4"
   ```
2. **抽帧定位水印**：在开头、中段、结尾各抽一帧：
   ```
   ffmpeg -y -v error -ss <秒> -i "input.mp4" -frames:v 1 ".qwen\tmp\frame_<秒>.png"
   ```
   用读图能力查看帧，必要时放大水印区域，得到精确像素矩形 `x,y,w,h`；对比多帧确认位置固定。位置随时间变化时，按时间段分别处理（delogo 加 `enable='between(t,a,b)'`）或分段剪辑。
3. **选择方法**：
   - **delogo**（默认）：固定位置水印、背景较平滑。矩形在水印外扩约 4px 边距，且不得贴画面边缘（四周至少留 1px 供插值）。
   - **crop**：水印在边角且可接受损失画面，效果最干净。
   - **模糊/色块遮挡**：兜底方案，非真正去除，需向用户说明。
4. **处理**（输出新文件，绝不覆盖原视频）：
   ```
   ffmpeg -y -v error -i "input.mp4" -vf "delogo=x=<X>:y=<Y>:w=<W>:h=<H>" -c:v libx264 -crf 18 -preset slow -c:a copy "output.mp4"
   ```
    或调用 [scripts/delogo.bat](scripts/delogo.bat)（推荐，已内置探测与校验）：
    ```
    delogo.bat <input> <x> <y> <w> <h> [output] [开关]
    ```
    脚本会自动完成：定位 ffmpeg（随包 `tools\` → PATH → winget/scoop 等）→ ffprobe 读取真实分辨率 → 按 `margin` 外扩矩形 → 校验矩形是否越界或贴边 → 处理 → 输出前后帧对比图。常用开关：
    - `/method=delogo|crop|blur|cover` 四种策略（`/method crop` 空格写法同样有效）
    - `/margin=N` 外扩像素（默认 4，`/no-margin` 关闭）
    - `/start=S /end=E` 仅处理时间段（水印晚出现或只出现一段时必备）
    - `/crf=N` `/preset=NAME` `/codec=NAME` 质量与编码控制
    - `/preview` 输出前后对比帧 PNG，便于自查残留
    - `/dry-run` 只打印将要执行的 ffmpeg 命令，便于排错
    - 省略 output 时自动生成 `<输入名>_delogo.mp4`；已存在的输出默认报错退出，需 `/y` 才覆盖。

5. **验证**：对输出视频在相同时间点抽帧，放大原水印区域，确认文字与边框完全消失。如实报告残留痕迹（复杂背景会有轻微插值模糊），不得未验证就宣称成功。
6. **交付**：告知输出文件路径并注册工件；删除临时帧图；原视频保持未动。

## 限制

- 无 AI 视频修复（inpainting）模型：大面积半透明水印、复杂纹理背景只能减轻，无法无痕去除。
- delogo 矩形压住结构线条时会留下插值模糊块；用户介意时改用 crop 并说明画面损失。
