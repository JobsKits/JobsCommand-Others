# JobsQuicktype 网页与打包入口

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#%E5%89%8D%E8%A8%80)
- [一、从 JSON 生成模型](#jobs-toc-heading-2)
- [二、重新构建](#jobs-toc-heading-3)
- [三、源码与验证](#jobs-toc-heading-4)

</details>
<!-- jobs-toc:end -->

---

## 🔥 <span id="前言">前言</span>

> 当前总行数：23（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

一次构建生成两份相同的离线网页。使用工具只需复制对应系统的部署目录，见 [MacOS](<../../Others@MacOS/【MacOS】Quicktype.command/【MacOS】Quicktype部署.command/README.md>) 或 [WindowsOS](<../../Others@WindowsOS/【WindowsOS】Quicktype.ps1/【WindowsOS】Quicktype部署.ps1/README.md>)。

## <span id="jobs-toc-heading-2" data-jobs-toc="v2">一、从 JSON 生成模型 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

打开 `.官网/index.html`，粘贴 JSON、拖入文件或用「打开文件」选择一个样本。默认用相册示例演示 Swift，可更改模型名、切换语言或在支持时勾选「仅生成类型」。输入变化后自动转换，切换文件名可分别复制或下载 Objective-C 的 `.h`、`.m` 及 Java 的各个文件。

- 可选 Swift、Dart、Objective-C、TypeScript、Kotlin、Java、Go、Python、Rust、C# 和 JSON Schema。Swift 传入 `initializers=false` 和 `coding-keys=false`，最终输出由引擎决定。
- 仅接受标准 JSON，一次最多 5 MiB。模型名称使用英文字母、数字和下划线，首位不能为数字。语法错误时旧结果失效，修正后重新生成。格式化保留原数字文本。
- 请使用支持 Web Worker、Blob 和 `DecompressionStream` 的现代浏览器。主题与界面语言跟随系统和浏览器，输入不会上传或保存。关闭前请下载要保留的源码。

## <span id="jobs-toc-heading-3" data-jobs-toc="v2">二、重新构建 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

只在修改界面或升级 [**quicktype-core**](https://github.com/glideapps/quicktype#calling-quicktype-from-javascript) 时需要 [**Node.js**](https://nodejs.org/) 20 或更高版本。保留仓库相对结构，从本说明所在目录运行。

```shell
npm ci \
  --ignore-scripts
npm run build
```

[构建入口](./JobsQuicktype.mjs) 从自身位置解析源码，使用锁定版本的 esbuild 打包并压缩引擎，收集依赖许可，合并为单个 HTML。它会同时覆盖两个部署目录中的 `.官网/index.html`，不修改已安装副本或远程仓库。重新部署后新版本才会生效。

## <span id="jobs-toc-heading-4" data-jobs-toc="v2">三、源码与验证 <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a></span><!-- jobs-toc:heading-end -->

| 文件 | 职责 |
| --- | --- |
| [page.html](./page.html) 与 [style.css](./style.css) | 单页面结构、配色、窄屏上下分栏 |
| [app.js](./app.js) | 多语言、编辑、文件读取、任务切换与导出 |
| [worker.js](./worker.js) | 隔离 JSON 验证与多文件生成 |
| [package.json](./package.json) 与 [package-lock.json](./package-lock.json) | 构建命令和锁定依赖 |
| [Quicktype.LICENSE](./Quicktype.LICENSE) | 随页面分发的上游 Apache 2.0 许可 |

先用浏览器离线打开成品，切换目标语言、输入无效和有效 JSON，再核对浏览器下载文件。发布前比较两端网页字节并对照[验证记录](../../.项目相关报告/Quicktype资产盘点.md)。不要直接编辑随包网页。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
