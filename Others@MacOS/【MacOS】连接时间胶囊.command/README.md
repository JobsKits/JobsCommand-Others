# <span id="前言">连接时间胶囊</span>

![Jobs出品，必属精品](https://picsum.photos/1500/400)

<!-- jobs-toc:start -->
<!-- jobs-toc:source {"v":2,"token":"[toc]"} -->
<details>
<summary>📚 目录（点击展开 / 收起）</summary>

- [🔥 前言](#jobs-toc-heading-1)
- [一、使用方式](#usage)
- [二、连接行为与日志](#behavior)
  - [2.1、既有配置下的工作盘连接](#managed-work-volumes)
- [三、验证范围](#validation)
  - [3.1、本机迁移状态（2026-11-16）](#migration-status)

</details>
<!-- jobs-toc:end -->

---

## <span id="jobs-toc-heading-1" data-jobs-toc="v2">🔥 前言</span><!-- jobs-toc:heading-end -->

> 当前总行数：39（有效行，不计空行、以 # 开头的行和代码围栏行，代码正文计入）

在 [**MacOS**](https://www.apple.com/macos/) 上双击桌面的 `【MacOS】连接时间胶囊.command的替身`，先看终端自述，再直接按回车，交由访达打开时间胶囊的 Data 共享（`smb://AirPort.local/Data`）。存在本人既有迁移配置时，还会验证共享身份、维护稳定的 Data 入口并装载缓存工作卷。

## 一、<span id="usage">使用方式</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 先确保电脑和时间胶囊处于可互通的局域网，设备已通电。
- 双击桌面快捷入口，或本目录的[真实脚本](./【MacOS】连接时间胶囊.command)。本机桌面入口是指向真实脚本的访达替身。
- 自述后的提示出现时，直接按回车开始连接。输入任意内容后回车，或按 `Ctrl+C`，可以取消。脚本在确认后才创建日志和执行连接。
- 若出现系统登录框，在系统窗口完成本人认证，也可在该窗口取消。脚本不读取或保存密码，不访问钥匙串、不设置自动登录，README 和日志不记录密码。
- 已连接时可以再次双击。存在迁移配置时须等待终端明确显示“工作卷已就绪”，再启动VM或使用迁出的缓存；单纯出现Data文件夹或连接请求提交成功不代表缓存工作卷就绪。
- 重启 Mac 后，双击桌面快捷入口并按回车重新挂载。`JobsCache` 是长期保留的缓存工作卷，实体为时间胶囊上的 `JobsMacStorage/JobsCache.asif`；不要删除此文件，程序使用期间也不要推出工作卷。
- 使用结束后先停止VM及正在使用迁出缓存的程序，再在访达推出 `JobsCache`（实际挂载点名为 `CacheVolume`），最后推出Data共享；待全部推出后再断开网络或关闭设备。脚本不提供强制推出或跳过锁定的操作。

## 二、<span id="behavior">连接行为与日志</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 无 `~/Library/Application Support/JobsTimeCapsule/migration.json` 时，由访达处理连接和认证，终端最多等待 120 秒获取目标共享的实际挂载和 SMB 统计。统计查不到时显示警告，访达仍处理原连接请求；不创建或修改 Data／CacheVolume 入口。
- “连接请求已交给访达”仅表示系统已接收请求；认证和原生失败提示由系统处理。配置模式继续执行下述身份验证，不能用 `open` 的退出码0替代挂载验收。
- 配置已启用时先短时检查已有共享。发现身份正确的唯一挂载时，复用该挂载并在核验工作卷后打开 Data 一次。尚无匹配挂载时，由访达负责连接和打开 Data，脚本有界等待挂载并核验工作卷。身份冲突或查询失败会保留现状并返回非零。
- 确认目标共享已挂载后，终端和日志显示 `AirPort.local` 解析出的局域网 IPv4，以及 `smbutil statshares -m <实际挂载点>` 的完整统计。存在迁移配置时，工作卷身份核验通过后再打印统计。以 `SMB_VERSION` 为本次连接协商的版本。诊断查不到时显示警告。
- 设备离线、网络不通、认证失败或标记缺失时会等待或明确报错；查找共享最长120秒，终端显示等待状态，可按 `Ctrl+C` 取消。恢复网络后可再次双击；取消时不承诺系统已撤回先前提交的连接或挂载请求，应按系统实际状态确认。
- 回车确认后，在系统临时目录新建独立私有日志，文件名以 `【MacOS】连接时间胶囊.` 开头，完整位置显示在终端中。日志记录连接阶段、验证结果、失败原因及真实退出码，不记录身份标记内容或凭据；临时文件可能被系统清理。终端中的 URL 使用绿色下划线，局域网 IPv4 地址值显示为绿色。`NO_COLOR` 或非交互输出保持纯文本，落盘日志始终无颜色控制码。

### 2.1、<span id="managed-work-volumes">既有配置下的工作盘连接</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 配置必须是本人拥有的普通文件。脚本只读取现有 `storage_token`、`cache_volume_uuid` 及可选的 `cache_image_name` 字符串字段，不生成配置、不编造UUID，也不把标记写入日志。镜像名白名单仅允许 `JobsCache.dmg` 或 `JobsCache.asif`，省略时默认 `JobsCache.dmg`，其它文件名及路径穿越均拒绝。
- 先将受管路径 `~/Library/Application Support/JobsTimeCapsule/DataMount` 纳入候选，再检查 `/Volumes/` 下的候选；每项均须同时出现在真实SMB挂载表中且共享内 `JobsMacStorage/.jobs-storage-token` 与配置一致。同名本地Data目录或空DataMount目录不会被当成共享；没有匹配项会有界等待，存在多个匹配项则保留现状并停止。此发现逻辑不修改挂载策略或保存认证信息。
- `~/Library/Application Support/JobsTimeCapsule/Data` 是受管符号链接。验证唯一共享后原子更新到实际挂载位置，可适配Data被系统改挂为 `Data-1` 的情况；同名真实文件或目录保留并报错。
- 缓存使用实时APFS工作卷，供迁出后沿原路径直接使用，不是归档。`JobsCache` 是迁移时新建的ASIF工作卷，当前逻辑容量32 GiB，物理占用随内容增长，后续可按需另行扩容；既有镜像位于共享内 `JobsMacStorage/<cache_image_name>`，由完成准备后的配置指定 `JobsCache.asif`。省略镜像名时仍兼容默认DMG，实际卷容量以配置方案和卷信息为准。脚本不自行创建镜像，也不把创建或复制完成当成挂载成功；挂载点固定为支持目录下的 `CacheVolume`，须经过实际身份与使用验收。VM仍位于共享中的原目录，不放入缓存镜像。
- `CacheVolume` 已挂载时，通过 `diskutil info -plist` 与 `plutil`核对实际挂载点及卷UUID；尚未挂载时，确认既有镜像存在，再用系统 `diskutil image attach --mountPoint ... --mountOptions owners,nosuid,nodev ...` 装载。装载命令等待上限为120秒；超时后复核实际挂载点，已挂载且身份核验通过才继续，否则返回124并提示稍后再次运行。系统请求可能在命令结束后继续处理，超时不等于已经撤回挂载；其它装载失败保留原生错误日志和退出码。
- 系统默认会为磁盘镜像附加隔离标志 `quarantine`，首次运行卷内程序可能需要在解锁后的Mac上完成安全确认。连接成功与数据校验通过不能代替程序启动验证；脚本保持系统安全策略。
- 未挂载的 `CacheVolume` 仅含 `.autodiskmounted` 时，先核对目录与支持目录在同一设备、目录及标记属于当前用户、标记是非符号链接的普通零字节文件。随后复核挂载状态、目录身份和全部内容，将该标记留存到支持目录内独立私有的 `CacheMountBackup.XXXXXXXX/`，再用 `rmdir` 移除空目录，由系统重新建立挂载点；留存位置同步显示并写入日志。留存文件不会自动删除；装载失败时仍保留，恢复网络或处理系统错误后可再次双击。
- 含其它文件（包括隐藏文件）的本地目录、非空或类型异常的挂载标记、其它UUID的已挂载卷、身份不符或锁定状态均保留并报错，不覆盖、不强制推出。检查期间出现新内容或新挂载时停止，不迁移或删除新增数据。最终还须核对卷内 `.jobs-cache-token` 与同一个 `storage_token` 匹配，全部通过后才显示“工作卷已就绪”。
- 此入口仅连接和装载既有工作盘，不复制或删除迁移数据、不切换原路径、不调整代理或其它全局设置。迁出的目录通过原路径直接使用前，仍需完成各自的程序使用验收。

## 三、<span id="validation">验证范围</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- 当前共享盘已通过原生认证、挂载、文件写入回读校验、小文件读写和改名验证，测试文件已清理。
- 2026-11-15 实测连接使用 SMB1。2026-11-21 通过桌面入口复用 `/Volumes/Data`，日志中局域网 IPv4 为 `192.168.1.3`、`SMB_VERSION` 为 `SMB_3.1.1`，工作卷身份核验通过。后续每次运行以当次日志为准。保留在可信局域网内使用，不向公网开放文件共享。实际传输速度取决于当前网络、设备负载和磁盘状态。
- 此快捷入口负责连接，并在有配置时核对和装载既有缓存工作卷；日常使用不会自动执行测速、文件读写验证或数据迁移。语法检查及受控隔离下的无配置请求成功／失败／超时、运行目录保留、退出清理、受管DataMount身份匹配和假本地目录拒绝验证通过。真实共享复用、正常卸载后由本入口重新装载已有数据工作卷也已通过；实际断网恢复尚未验证。
- 2026-12-07，首次连接、复用挂载及无配置的打开请求次数均通过隔离回归，每种成功路径只请求一次。本机以真实脚本复用已挂载共享成功。首次连接的实际访达窗口待验。
- 当前脚本语法检查及25项隔离回归通过，覆盖残留标记留存、真实／隐藏数据保护、异常文件类型、并发变化、装载失败与超时后的身份复核。本机于2026-11-18核实：本地挂载目录仅残留零字节 `.autodiskmounted`；标记已留存，`JobsCache.asif` 已重新挂载，后续入口复用共享并完成挂载点、卷UUID及卷内身份标记核验，退出码0。此结果仅确认连接与身份，不代替迁出程序运行或断网恢复验收。

### 3.1、<span id="migration-status">本机迁移状态（2026-11-16）</span> <a href="#前言" style="font-size:17px; color:green;"><b>🔼</b></a> <a href="#🔚" style="font-size:17px; color:green;"><b>🔽</b></a>

- `~/.cache/` 下的 `claude`、`gh`、`huggingface`、`paddle`、`pkg`、`powershell`、`supertonic3`、`uv`、`yt-dlp` 已通过相对符号链接从原路径直接使用时间胶囊，九项本机原件已删除。完整缓存副本的114090个普通文件已完成SHA-256、权限位及链接检查，无差异；实际写入／同步／回读、跨进程锁、从该缓存离线安装依赖并导入均通过。
- `codex-runtimes` 和 `puppeteer` 也已通过原路径相对符号链接切至NAS，两项本机原件已删除。用户已明确允许两份程序的单程序安全例外；[**Python**](https://www.python.org) 经原路径启动、标准库及动态库导入、SSL上下文、SQLite、压缩与哈希操作均通过，[**Chrome**](https://www.google.com/chrome/) 的 `chrome-headless-shell --version` 返回成功，两者真实路径均已核对位于NAS。全局Gatekeeper设置保持原样；此验收不代表运行时内所有其它程序均已逐一执行。两项原件删除阶段观测本机可用空间增加约5.366 GB，当时约可用14.831 GB，数值受同期系统活动影响。
- 按已确认的运行范围，`JobsIM` 和 `mesa_shader_cache` 继续留在本机，现有开发服务与Android模拟器保持运行。
- 虚拟机复制及42个普通文件的完整SHA-256校验均已通过，文件内容和路径无差异；共享盘的权限映射差异及44个正常属性侧车已单独记录，不代表完整元数据保真。`~/Virtual Machines.localized` 现已通过相对符号链接指向共享盘。
- NAS虚拟机具备启动能力，但当前2.4GHz Wi-Fi方案未通过日常响应验收。Fusion启动时出现过Windows标志、长时间黑屏与Windows背景，随后用户确认能进入桌面，但打开程序或保存明显卡顿；实际打开的17个VMDK分片全部位于NAS，未引用本机回退。2026-11-16约11:46的日志评估中，已记录慢操作的最大读取等待46.127秒、写入等待45.662秒；这些记录只覆盖VMware输出的慢操作，不能代表全部读写，也不能单独确定网络或磁盘原因。曾尝试请求正常关机，最后进程仍在，不能视为已关机；未绕过虚拟机加密认证。
- 本机VM原件仍以临时回退保留；先由用户阅读 `时间胶囊工作盘评估报告.md` 后决定是否原路回迁，当前不自动回迁或删除回退。`Documents/GitHub` 与 `Documents/GitLab` 仅作为备选方案只读评估，是否迁移留待后续决定。用户当前只能使用Wi-Fi，评估按此条件进行。

<a id="🔚" href="#前言" style="font-size:17px; color:green; font-weight:bold;">我是有底线的➤点我回到首页</a>
