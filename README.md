# RimeKit

macOS 鼠须管的原生配置应用（macOS 14+）。只需要已安装的鼠须管，不用打开终端，也不需要 Python、Node.js、`git` 或浏览器。中央舞台实时预览候选窗并可直接用系统里的鼠须管试打，底部悬浮控制坞切换配色、排版与字体、方案与模型。外观要点保存才写入；雾凇拼音和万象语法模型点了马上生效。不含个人配置。

## 安装与打开

打开 `RimeKit.dmg`，把 `RimeKit.app` 拖进「应用程序」（Applications）文件夹即可。

当前发布包使用本地自签名（ad-hoc），尚未加入 Apple Developer 签名与公证。首次打开如果遇到 macOS 提示「无法验证开发者」或被拦截，按下面任一方式放行即可：

1. 在 Finder 中右键（或按住 Control 点击）`RimeKit.app`，选「打开」，在弹窗里再点「打开」。
2. 如果直接双击后被拦截，打开「系统设置 → 隐私与安全性」，拉到底部找到拦截提示，点「仍要打开」。

## 使用方式

先安装鼠须管，并在系统输入法里切换到鼠须管、点一次「重新部署」，让它生成 `~/Library/Rime` 里的 `squirrel.custom.yaml` 和 `default.custom.yaml`。如果还没安装鼠须管或还没初始化用户目录，应用内会给出引导，完成后点「重新检测」即可，不用重启。不设 `RIME_USER_DIR` 时读写 `~/Library/Rime`；没有这个目录时只展示内置示例，保存、安装和撤回都会拒绝；缺少上述两份 `.custom.yaml` 时同样能预览，但不能保存。

外观（浅色/深色模式独立配色、横排/竖排、候选数、字号、序号字号、字体、拼音留在光标那一行）先改预览，要点「保存外观」（或按 `⌘S`）才写入并部署。舞台上方可切换正在编辑的浅色与深色槽位，底部配色栏按当前模式分组展示（支持自动配对或自由混搭，保存时同步写入 `style/color_scheme` 与 `style/color_scheme_dark`）。字体菜单包含常用中文字体以及本机已安装字体。按 `⌘R` 可重新读取磁盘配置。

雾凇拼音和万象语法模型各自有一行状态；按钮只写下一步：「安装」「启用」「停用」或「取消安装」。安装由应用直接下载：雾凇拼音来自 https://github.com/iDvel/rime-ice （下载仓库 zip 归档并解压，不依赖 `git`），万象模型来自 https://github.com/amzxyz/RIME-LMDG 的 LTS 配方，约 399MB。缺哪个装哪个，下载过程显示进度并可随时取消，取消会删掉半成品。不覆盖已有皮肤、`custom_phrase.txt` 和个人补丁。

停用雾凇只从方案列表去掉 `rime_ice`，其它方案不动。如果列表里只剩雾凇，停用会拒绝，否则鼠须管会因没有输入方案而部署失败。停用万象写回本工具启用前保存的那份 `rime_ice.custom.yaml`；如果不是在这里启用的，没有那份备份，就不会猜原来的模型。「撤回上次写入」回到最近一次真正写入之前：改过的文件复原，这次新装的文件删掉，包括雾凇的词库、lua 和模型。每次改动先备份再部署，部署失败会把改过的文件收回，丢掉坏的 `build/default.yaml` 再按收回后的文件部署。

读写 `~/Library/Rime` 时，备份保存在 `~/Library/Application Support/rime-kit/backups`。

## 本地构建与测试

需要 macOS 14+ 和 Xcode 命令行工具（Swift 5.9+）：

```sh
# 运行全部单元测试与集成测试
swift test

# 构建并自签名 .app（输出 build/RimeKit.app；加 --universal 可打 arm64 + x86_64 通用包）
./scripts/build-app.sh

# 打包拖拽安装镜像（输出 build/RimeKit.dmg；同样支持 --universal）
./scripts/build-dmg.sh
```

隔离目录测试：把 `RIME_USER_DIR` 指向别的目录时，应用只改那一份，备份写在该目录的 `.rime-kit-backup`，不会动 `~/Library/Rime`，也不会部署本机鼠须管：

```sh
RIME_USER_DIR=/tmp/rime-test build/RimeKit.app/Contents/MacOS/RimeKitApp
```

## 预设

| 选项 | 来源 | 写入 |
|---|---|---|
| 雾凇拼音 | https://github.com/iDvel/rime-ice | `default.custom.yaml` 的方案列表，不删已有方案 |
| 万象语法模型 | https://github.com/amzxyz/RIME-LMDG （LTS 配方里的 `wanxiang-lts-zh-hans.gram`，418078764 字节） | `rime_ice.custom.yaml` 的 `grammar`，以及 `contextual_suggestions`、`max_homophones` |

模型文件不放进仓库。应用只在本机缺少该文件时下载。

## 上游与许可

用到的上游：

- 鼠须管 Squirrel：https://github.com/rime/squirrel
- Rime 输入法引擎：https://github.com/rime/librime
- 雾凇拼音：https://github.com/iDvel/rime-ice
- 万象语法模型：https://github.com/amzxyz/RIME-LMDG

许可：MIT。
