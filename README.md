# Rime Dusk Theme Kit

面向 Windows 平台小狼毫（Weasel / Rime）的 dusk 风格界面资源包。提供候选框配色、四态输入指示器图标、预览图，以及可选的候选窗旁动画跟随组件。

> 适用范围：Windows 10/11 + 小狼毫 0.17.x。其他平台的 Rime 发行版键名和目录结构不同，需按目标平台调整配置。

## 功能

- 两套候选框配色：浅色与深色，可跟随系统主题切换。
- 四态输入指示器图标：中文、英文、全角、半角。
- 候选窗邻侧动画跟随组件：按候选窗口的可见状态显示或隐藏动画帧。
- PowerShell 本地安装脚本：写入前备份用户配置，支持卸载还原。
- 图标与预览图生成脚本：使用 Python 和 Pillow 生成 ico/png 资源。

## 边界

- 不处理账号、凭据或支付信息。
- 不读取或上传输入内容。
- 不依赖网络服务。
- 跟随组件只读取候选窗口的可见状态与位置，用于绘制动画资源；不介入输入流程。

## 目录

```text
.
├─ README.md            项目说明
├─ LICENSE              MIT 许可
├─ .gitignore           忽略规则
├─ 项目概览.md           功能、结构与公开边界
├─ install.ps1          本地安装脚本
├─ uninstall.ps1        卸载脚本
├─ set-mascot.ps1       输入指示器形象切换
├─ skin/                配色、图标与预览图
├─ mascot/              跟随组件配置与资源帧
└─ src/                 C# 源码与资源生成脚本
```

## 安装

在仓库根目录执行：

```powershell
powershell -File .\install.ps1
powershell -File .\install.ps1 -WithMascot
powershell -File .\install.ps1 -WithMascot -SchemaIcon deepy
```

常用参数：

- `-WithMascot`：安装候选窗旁动画跟随组件。
- `-SchemaIcon duo`：中文态与英文态使用不同图标。
- `-SchemaIcon clawd` / `deepy`：四态使用同一组图标。
- `-SchemaIcon none`：保留现有输入指示器图标。
- `-WeaselRoot <路径>`：手动指定小狼毫安装目录。
- `-NoRefresh`：安装后不刷新资源管理器图标缓存。

## 配色

| 位置 | dusk_light | dusk_dark |
| --- | --- | --- |
| 背景 | #FAF8FF | #201E28 |
| 正文 | #121116 | #FCF9FF |
| 选中块 | #E4DAFF | #3A2F59 |
| 点缀 | #8A6AE6 | #A183F4 |
| 边框 | #E3DDF5 | #32303A |

## 跟随组件配置

配置文件位于 `%LOCALAPPDATA%\RimeDuskMascot\config.ini`：

```ini
mascot=clawd
scale=2.00
debug=0
```

资源目录中的 png 帧会按文件名顺序加入轮播；修改配置后重启跟随组件即可生效。

## 从源码生成资源

资源生成脚本位于 `src/`。安装依赖：

```powershell
python -m pip install pillow
```

资源生成脚本默认输出到仓库内 `out/` 目录（脚本顶部 `OUT` 常量可改）：

```powershell
python .\src\make_assets.py
python .\src\sheet.py
```

跟随组件源码位于 `src/RimeMascot.cs`；公开仓库未附带可执行文件。需要使用 `-WithMascot` 时，请先自行编译源码并把生成的 `RimeMascot.exe` 放到 `mascot/` 目录。

## 卸载与恢复

```powershell
powershell -File .\uninstall.ps1
```

卸载脚本会从备份目录还原 `weasel.custom.yaml` 与 `rime_ice.custom.yaml`，删除本包写入的图标与预览图，并重新部署小狼毫配置。

## 故障排查

- 候选框没有变化：确认小狼毫部署成功，检查 `%APPDATA%\Rime\build\weasel.yaml` 中是否存在 `dusk_light`。
- 输入指示器图标未更新：确认配置已部署，并按平台要求刷新资源管理器或重新登录。
- 跟随组件不显示：确认已按源码构建 `RimeMascot.exe` 并放入 `mascot/`，且 `config.ini` 中的资源名称正确。

## 许可

代码与配置采用 MIT License，详见 `LICENSE`。

第三方图片、图标、字体与品牌名称的权利状态需单独确认；权利不明的素材不应随公开版本分发。

作者：见 LICENSE。
