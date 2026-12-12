# TranslationX

TranslationX 是一款原生 macOS 菜单栏翻译工具。输入文本后，它会调用 OpenAI 兼容的翻译接口生成译文，也可以用 macOS 系统语音朗读原文和译文。

## 功能

- 常驻菜单栏，点击图标打开翻译面板，不在程序坞显示。
- 支持自动检测源语言、切换翻译方向，并记住语言选择。
- 输入停顿后自动翻译，也可以立即开始翻译；支持复制译文。
- 支持中文拼音、日文罗马字、韩文罗马字和其他语言的音标显示（由翻译模型生成）。
- 使用 macOS 自带语音朗读原文和译文，可按语言选择系统语音并随时停止。
- 可连接本地 Ollama、OpenAI 或其他 OpenAI 兼容服务。
- API Key 保存在 macOS 钥匙串中。

支持的语言包括：简体中文、繁体中文、英语、日语、韩语、法语、德语、西班牙语、葡萄牙语、俄语、阿拉伯语、意大利语、越南语、泰语和印尼语。

## 下载

从 [GitHub Releases](https://github.com/tjlwww/TranslationX/releases/latest) 下载 `TranslationX.dmg`，打开磁盘映像并将应用拖到“应用程序”文件夹。

## 配置翻译服务

首次打开设置，可选择服务预设并填写模型名称：

| 服务 | Base URL | 默认模型 |
| --- | --- | --- |
| Ollama | `http://127.0.0.1:11434/v1` | `qwen2.5` |
| OpenAI | `https://api.openai.com/v1` | `gpt-4o-mini` |
| 自定义 | 填写服务提供方的 OpenAI 兼容地址 | 填写服务支持的模型 |

Ollama 等本地服务可以不填写 API Key。远程服务通常需要填写 API Key。翻译请求使用兼容接口的 `/chat/completions` 端点。

## 朗读

朗读使用 macOS 内置的 `AVSpeechSynthesizer`，不需要额外配置云端语音服务。应用会按文本语言选择系统语音；如果系统没有对应语音，会退回默认语音并提示从“系统设置 → 辅助功能 → 朗读内容”下载语音。

## 从源码构建

需要 macOS 14 或更新版本以及 Xcode。用 Xcode 打开 `TranslationX.xcodeproj`，选择 `Translation` scheme 后运行。
