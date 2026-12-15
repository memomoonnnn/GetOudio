<p align="center">
  <img src="assets/群组@2x.png" width="256" />
</p>

<h1 align="center">Get! OOOOOOOOOudio</h1>

「Get Oudio」是为音频工作者们开发的实用性工具。软件做了一些微小的工作，集成了一些优秀的开源项目，并使它们可以在MacOS上被方便地调用，感谢这些开发者的无私奉献！

过去 Permute、Downie 这样的软件在交互层面可谓是愚蠢至极，零个人知道为这种简单任务设计独立窗口的意义在哪。Get Oudio 参考了一众解压缩软件的设计逻辑，将操作入口集成在 Mac 本身的组件中；所有功能预制化，不需要任何临时设置、恼人的文件拖放和窗口切换，全程仅有有右上角的横幅通知告知进程状态，就如同 Mac 天生自带这个功能一般。

## 功能

- 靠双击和右键重新编码音频文件，包含音频行业惯用的所有制式。
- 靠右键提取视频文件的音频轨，保留原始编码。
- 靠双击和右键剥离`.ncm`文件的加密。
- 靠右键分享从Apple Music下载无损音源(请务必在Apple的相关条款规定下使用)。
- 靠小组件回录系统音频，自动剥离无声并标准化。（目前依赖Protools AudioBridge）

## 演示

Get Oudio 最早源于我为了解决日常工作生活中的痛点而搭建的一些AutoMator和Shortcuts流程，后来萌生了集成为单一软件的想法，希望这能让更多人获得如此便捷的交互体验：


https://github.com/user-attachments/assets/76467424-9f24-431f-8d07-c2409525a779

https://github.com/user-attachments/assets/4c4d2fb1-a253-4d7f-9c66-d6f0349ab373

https://github.com/user-attachments/assets/0d378436-9c3d-46da-bc4b-f86bb281a2c9

https://github.com/user-attachments/assets/e9335076-ce8e-46fd-9b43-4596bb17e950

软件的设置窗口内附有更多说明：

![Get Oudio 设置窗口](assets/2026-07-12%2005.07.08.png)

## 使用到的项目

- [FFmpeg](https://github.com/FFmpeg/FFmpeg)
- [ncmdump](https://github.com/taurusxin/ncmdump)
- [wrapper](https://github.com/SyngUp/wrapper)
- [apple-music-downloader](https://github.com/zhaarey/apple-music-downloader)

## 许可证

本项目采用 [GNU General Public License v3.0](LICENSE.txt) 许可证。
