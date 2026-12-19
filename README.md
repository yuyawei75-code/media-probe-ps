# Media Probe for PowerShell

在 Windows 上读取单个本地音视频文件，输出可直接交给 PowerShell 或其他脚本的 JSON。适合在转写前核对采样率、在剪辑前检查分辨率，或者在批处理前筛掉读不出的文件。

## 开始使用

需要 PowerShell 7.4 或更高版本，以及来自可信来源的 [ffprobe](https://ffmpeg.org/ffprobe.html)。可从 [FFmpeg 下载页](https://ffmpeg.org/download.html) 了解发行包。本仓库只提供 PowerShell 脚本，不分发 FFmpeg、媒体样本或模型。

在仓库根目录打开 PowerShell 7。把下面的示例文件名换成自己的文件名。

```powershell
$file = (Resolve-Path -LiteralPath './sample.wav').Path
$info = ./Get-MediaInfo.ps1 -Path $file | ConvertFrom-Json
$info.format | Select-Object format_name, duration, size
$info.streams | Select-Object index, codec_type, codec_name, sample_rate, channels, width, height
```

默认从 PATH 查找 ffprobe.exe。也可显式指定你信任的程序。

```powershell
$probe = (Resolve-Path -LiteralPath './tools/ffprobe.exe').Path
./Get-MediaInfo.ps1 -Path $file -FfprobePath $probe
```

## 输出和错误

成功时输出一个 JSON 字符串。字段沿用 ffprobe 的名称和类型。时长以秒为单位，大小以字节为单位，采样率以 Hz 为单位。这些数值可能是字符串。容器或流没有提供的字段可能缺失。

一秒钟单声道 WAV 的部分输出如下。

```json
{
  "streams": [
    { "index": 0, "codec_type": "audio", "codec_name": "pcm_s16le", "sample_rate": "24000", "channels": 1 }
  ],
  "format": { "format_name": "wav", "duration": "1.000000" }
}
```

输入不支持、找不到程序、探测失败或超过 30 秒时抛出终止错误。批处理时可用 `try / catch` 单独记录失败项。成功结果省略文件名与自由文本标签。系统异常仍可能带路径，分享错误信息前请先检查。

## 输入范围

- 传入本机固定盘或可移动盘的绝对文件路径。支持空格、中文和方括号。拒绝 URL、UNC 路径、重解析点、备用数据流和播放列表。
- 扩展名范围为 WAV、FLAC、MP3、AAC、M4A、OGG、OPUS、MP4、MOV、MKV、WEBM、AVI 和 M4V。实际支持取决于 ffprobe 构建和媒体内容。只检查元数据，不能保证整段媒体可解码。
- 仅处理可信的本地文件，使用可信的工具和 PATH。脚本将 ffprobe 协议限制为本地文件，路径检查不提供操作系统级隔离。不要把本脚本当作处理任意上传文件的服务。

## 本地验证

测试额外需要 PATH 中的 ffmpeg.exe 和 ffprobe.exe。在新的临时目录生成 WAV 与 MP4，核对字段和原文件哈希，验证损坏文件、播放列表及错误路径等情况。测试结束清理它创建的样例。

```powershell
pwsh -NoProfile -File ./tests/Verify.ps1
```
