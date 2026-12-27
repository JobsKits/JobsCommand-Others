# Quicktype 反部署 · WindowsOS

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、复制与运行](#jobs-toc-heading-2)
- [二、本地操作](#jobs-toc-heading-3)
- [三、GitHub Pages](#jobs-toc-heading-4)
- [四、关联入口](#jobs-toc-heading-5)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：17（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

双击 [【WindowsOS】Quicktype反部署.cmd](<./【WindowsOS】Quicktype反部署.cmd>)，撤下当前账户或指定站点上由本工具管理的网页。双击入口转交同目录的 [PowerShell 脚本](<./【WindowsOS】Quicktype反部署.ps1>)。配套的[部署说明](<../【WindowsOS】Quicktype部署.ps1/README.md>)可单独查阅。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、复制与运行 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

目标为 Windows 10 / 11、[**Windows PowerShell**](https://learn.microsoft.com/powershell/) 5.1 或更高版本。保留同名的 `.cmd` 和 `.ps1`，遵守本机执行策略。反部署包可独立运行。

空回车通过自述页，在 [**fzf**](https://github.com/junegunn/fzf) 用上下键选择，回车确认，左键返回，Esc 或 Ctrl+C 取消。缺少工具时，可经确认调用 `winget` 安装。本包可脱离 `Common/` 运行。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、本地操作 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

交互时核对路径后输入大写 `YES`。只有安装收据和网页摘要一致才删除该网页，保留其它文件。目标目录为 `%LOCALAPPDATA%\JobsQuicktype`。收据为 `.jobs-quicktype.sha256`。遇到未登记的同名文件或外部改动，请先手工核对，避免丢失内容。

从本说明所在目录依次运行，第一行只检查，第二条**直接删除已登记的本地网页**，跳过交互与确认。

```powershell
& '.\【WindowsOS】Quicktype反部署.ps1' -Check
& '.\【WindowsOS】Quicktype反部署.ps1' -Local
```

`-Check` 离线自检，`-Local` 仅走本地且不依赖 fzf，`-NoOpen` 跳过打开浏览器（反部署本身就不打开），`-Help` 打印帮助。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、GitHub Pages <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

仅选此项时检查 [**GitHub CLI**](https://cli.github.com/)。未授权时可确认后通过浏览器登录。不要把凭据放进脚本。可从列表筛选当前账号有写权限的公开仓库，也可以手工填写 `owner/repo`。

核对账号、仓库、分支、目标路径和版本，手输 `YES` 后只删除带本工具标记的目标页面，并回读分支确认文件消失。线上缓存可能稍后才更新。保留仓库、提交历史、原发布源和 Pages 开关。仓库根目录有 README 时，撤下首页后可能仍显示 README。恢复可使用 Git 历史。

已有站点限分支发布，沿用根目录或 `/docs`。发布目录下的 `index.html` 有本工具标记时操作该文件，否则只处理 `quicktype/index.html`。遇到同名外部网页会停止。整站重建可能移除子目录，采用自定义工作流的站点需在原构建中集成。共享依赖和 GitHub 登录状态均保留。

## <span id="jobs-toc-heading-5" data-jobs-toc="v2">四、关联入口 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

[Quicktype 入口](../README.md) · [WindowsOS 总览](../../README.md) · [网页功能与重建](../../../Release/JobsQuicktype.mjs/README.md) · [验证范围](../../../.项目相关报告/Quicktype资产盘点.md)

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
