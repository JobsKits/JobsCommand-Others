# Quicktype 双端部署与网页资产盘点

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、入口与状态](#jobs-toc-heading-2)
- [二、转换页面](#jobs-toc-heading-3)
- [三、已验与待验](#jobs-toc-heading-4)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：25（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

核对日期为 2026-12-27。范围限 [JobsCommand@Others](../README.md) 中的 Quicktype 工具。部署和反部署都由用户在终端选择目标。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、入口与状态 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 平台 | 部署 | 反部署 | 本机位置与差异 |
| --- | --- | --- | --- |
| MacOS | [zsh](<../Others@MacOS/【MacOS】Quicktype.command/【MacOS】Quicktype部署.command/【MacOS】Quicktype部署.command>) | [zsh](<../Others@MacOS/【MacOS】Quicktype.command/【MacOS】Quicktype反部署.command/【MacOS】Quicktype反部署.command>) | `~/Library/Application Support/JobsQuicktype`，文件锁与临时日志 |
| WindowsOS | [CMD](<../Others@WindowsOS/【WindowsOS】Quicktype.ps1/【WindowsOS】Quicktype部署.ps1/【WindowsOS】Quicktype部署.cmd>) · [PowerShell](<../Others@WindowsOS/【WindowsOS】Quicktype.ps1/【WindowsOS】Quicktype部署.ps1/【WindowsOS】Quicktype部署.ps1>) | [CMD](<../Others@WindowsOS/【WindowsOS】Quicktype.ps1/【WindowsOS】Quicktype反部署.ps1/【WindowsOS】Quicktype反部署.cmd>) · [PowerShell](<../Others@WindowsOS/【WindowsOS】Quicktype.ps1/【WindowsOS】Quicktype反部署.ps1/【WindowsOS】Quicktype反部署.ps1>) | `%LOCALAPPDATA%\JobsQuicktype`，命名互斥量与终端日志 |

- [MacOS 工具包](<../Others@MacOS/【MacOS】Quicktype.command/README.md>)和 [WindowsOS 工具包](<../Others@WindowsOS/【WindowsOS】Quicktype.ps1/README.md>)各包含部署及反部署子目录。构建器将网页写入两个部署子目录的 `.官网/index.html`，脚本从自身位置加载。反部署不依赖原网页。
- 本地是菜单首项，部署时复制单个网页并打开浏览器，终端退出后可继续使用。收据记录目录归属与页面摘要，更新期间同时保留旧摘要。反部署保留内容有变化的文件、原有目录和共享工具。
- GitHub Pages 只处理确认的公开仓库与单个目标。同版跳过提交，检测发布源和目标版本变化。首次建仓与发布分开确认。撤下网页保留仓库、历史和 Pages 配置，未包含撤销账号授权或卸载共享工具。
- 既有整站构建会覆盖分支时，请使用独立仓库。未对 JobsDocs 或其工作流作任何修改。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、转换页面 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

[源码与重建入口](../Release/JobsQuicktype.mjs/README.md) 使用 `quicktype-core 27.0.0`。两个发布包内置相同的单页。初始为 Swift 与 Album 样例，输入和结果仅在内存中保留，不读写项目目录。编辑时终止过时转换任务，错误时禁用旧结果的复制与下载。

`ui-ux-pro-max` 与 `frontend-design` 用于安排输入、结果与文件选择。按 `impeccable` 检查桌面左右分栏和手机上下分栏、可读性及错误状态。单一工具跟随系统主题，按浏览器语言选择十种文案之一，未匹配时用英文。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、已验与待验 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 项目 | 实际结果 |
| --- | --- |
| 构建 | 隔离环境按锁文件重新安装构建依赖，重建网页与双端成品逐字节一致，600306 字节 |
| 目录迁移回归（2026-12-27） | macOS zsh 与 macOS 上的 PowerShell 7.7.1 从无关工作目录验证整包改名、单独复制子目录、重复部署、反部署保留无关文件。仅保留旧网页目录时，两端自检均拒绝。隔离重建只生成两份 `.官网/index.html`，与随包原件逐字节一致。 |
| 本地生命周期 | 原生 macOS zsh 和 macOS 上的 PowerShell 7.7.1 已验证目录迁移、独立工作目录、自检、重复运行、升级、外部修改保护、反部署及保留其它文件 |
| 交互与模拟发布 | Mac 已实测 fzf。两端各 27 项模拟网络用例通过，覆盖新建、更新、跳过、撤下、根目录、子目录、权限、取消、版本变动与外部文件保护 |
| 浏览器 | 断网 Chrome 检查 1270 × 790 浅色及 390 × 844 深色布局，11 种输出、导入、清空、格式化、错误恢复、仅生成类型、多文件切换与下载均通过。复制使用隔离的剪贴板替身，页面无外部请求 |
| 待验 | 原生 Windows 双击与 PowerShell 5.1、缺少工具时的真实安装、GitHub 网页登录与实际建仓发布、线上传播与撤下、其它浏览器和各语言生成代码的编译 |

本次网页 SHA-256 为 `b5332e8f0b304cc621bf1d136d53ab9e601b9990d9fd0ac6e6f0cf81dbd1eeb1`。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
