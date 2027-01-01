#requires -Version 5.1
# 【WindowsOS】Quicktype反部署.ps1 · Jobs
# 双击同名 CMD 或从 PowerShell 启动。仅处理本机专属网页或选定的公开 Pages 路径。
# -Check 为离线自检，-Local 直接反部署本机网页。Esc / Ctrl+C 取消，日志仅在终端显示。
$RemovePage = $true
$Action = '反部署'
$Marker = '<!doctype html><!-- JobsQuicktype:v1 -->'
$Utf8 = [Text.UTF8Encoding]::new($false, $true)
# BEGIN JOBS_TERMINAL_STYLE_V1 - session-only colors; no profile or registry changes.
function New-JobsTerminalStyleState {
    if ($PSVersionTable.PSVersion.Major -lt 5) { return @{ JobsTerminalPlainFallback = $true; Before = @{} } }
    if ([Environment]::OSVersion.Platform -ne [PlatformID]::Win32NT -or $Host.Name -ne 'ConsoleHost') { return $null }
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or [Console]::IsErrorRedirected) { return $null }
    if ((Test-Path Env:NO_COLOR) -or $env:TERM -ieq 'dumb' -or $env:PLAIN_OUTPUT -eq '1') { return $null }
    foreach ($key in [Environment]::GetEnvironmentVariables().Keys) {
        if ([string]$key -match '^(?i:SOURCE_?TREE)') { return $null }
    }
    if (-not ('Jobs.TerminalStyleV1.Native' -as [type])) {
        try {
        Add-Type -ErrorAction Stop -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Text.RegularExpressions;
namespace Jobs.TerminalStyleV1 {
    public static class Native {
        [StructLayout(LayoutKind.Explicit, Size=20, CharSet=CharSet.Unicode)]
        public struct InputRecord {
            [FieldOffset(0)] public ushort Kind;
            [FieldOffset(4)] public int Down;
            [FieldOffset(8)] public ushort Repeat;
            [FieldOffset(10)] public ushort Key;
            [FieldOffset(12)] public ushort Scan;
            [FieldOffset(14)] public char Character;
            [FieldOffset(16)] public uint Modifiers;
        }
        [DllImport("kernel32.dll")] static extern IntPtr GetStdHandle(int n);
        [DllImport("kernel32.dll")] static extern IntPtr GetConsoleWindow();
        [DllImport("kernel32.dll")] static extern bool GetConsoleMode(IntPtr h, out uint mode);
        [DllImport("kernel32.dll")] static extern bool SetConsoleMode(IntPtr h, uint mode);
        [DllImport("kernel32.dll")] static extern uint WaitForSingleObject(IntPtr h, uint milliseconds);
        [DllImport("kernel32.dll")] static extern bool GetNumberOfConsoleInputEvents(IntPtr h, out uint count);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)] static extern bool ReadConsoleInputW(IntPtr h, [Out] InputRecord[] records, uint count, out uint read);
        [DllImport("kernel32.dll", CharSet=CharSet.Unicode, ExactSpelling=true)] static extern bool WriteConsoleInputW(IntPtr h, InputRecord[] records, uint count, out uint written);
        const string OwnerName = "JOBS_TERMINAL_STYLE_WINDOWS_OWNER";
        static readonly string[] Keys = { "10", "11", "4;0", "4;1", "4;2", "4;3", "4;4", "4;5", "4;6", "4;7", "4;8", "4;9", "4;10", "4;11", "4;12", "4;13", "4;14", "4;15" };
        static readonly string[] Hex = { "000000", "ff5f56", "5fd787", "ffd75f", "5fafff", "d787ff", "5fd7ff", "eeeeee", "9e9e9e", "ff8787", "87ffaf", "ffff87", "87bfff", "ffafff", "afffff", "ffffff" };
        static readonly Regex Reply = new Regex("\\x1b\\](?<key>10|11|4;[0-9]{1,2});(?<rgb>rgb:[0-9a-f]{1,4}/[0-9a-f]{1,4}/[0-9a-f]{1,4})(?:\\x07|\\x1b\\\\)", RegexOptions.IgnoreCase);
        public sealed class State {
            public IntPtr Input, Output;
            public uint OutputMode;
            public ConsoleColor Foreground, Background;
            public Dictionary<string,string> Original, Applied;
            public string Owner, PreviousOwner, Recovery;
            public bool Active, ModeChanged, Fallback;
            public Dictionary<string,string> EnvironmentBefore = new Dictionary<string,string>();
        }
        static string Escape(string key, string value) { return "\x1b]" + key + ";" + value + "\x07"; }
        static string Rgb(string hex) { return "rgb:" + hex.Substring(0,2) + "/" + hex.Substring(2,2) + "/" + hex.Substring(4,2); }
        static string Normal(string rgb) {
            string[] parts = rgb.Substring(4).Split('/');
            for (int n=0; n<3; n++) {
                int maximum = (1 << (4 * parts[n].Length)) - 1;
                int value = Convert.ToInt32(parts[n],16);
                parts[n] = ((value * 65535L + maximum/2) / maximum).ToString("x4");
            }
            return String.Join("/",parts);
        }
        // Preserve unrelated key/window records instead of consuming user input during color queries.
        static Dictionary<string,string> Query(State state) {
            uint pending;
            if (!GetNumberOfConsoleInputEvents(state.Input,out pending) || pending != 0) { return null; }
            StringBuilder commands = new StringBuilder();
            foreach (string key in Keys) { commands.Append(Escape(key,"?")); }
            Console.Write(commands.ToString());
            List<InputRecord> records = new List<InputRecord>();
            List<int> characterIndices = new List<int>();
            StringBuilder text = new StringBuilder();
            Dictionary<string,string> result = new Dictionary<string,string>();
            Stopwatch timer = Stopwatch.StartNew();
            try {
                while (timer.ElapsedMilliseconds < 600) {
                    if (result.Count == Keys.Length && GetNumberOfConsoleInputEvents(state.Input,out pending) && pending == 0) { break; }
                    if (WaitForSingleObject(state.Input,20) != 0) { continue; }
                    InputRecord[] item = new InputRecord[1]; uint read;
                    if (!ReadConsoleInputW(state.Input,item,1,out read) || read != 1) { break; }
                    int index = -1;
                    if (item[0].Kind == 1 && item[0].Character != '\0') {
                        if (item[0].Down != 0) { index = text.Length; text.Append(item[0].Character); }
                        else if (text.Length != 0 && text[text.Length-1] == item[0].Character) { index = text.Length-1; }
                    }
                    records.Add(item[0]); characterIndices.Add(index);
                    foreach (Match match in Reply.Matches(text.ToString())) {
                        string key = match.Groups["key"].Value;
                        if (Array.IndexOf(Keys,key) >= 0) { result[key] = match.Groups["rgb"].Value; }
                    }
                }
            } finally {
                bool[] used = new bool[text.Length];
                foreach (Match match in Reply.Matches(text.ToString())) {
                    for (int n=match.Index; n<match.Index+match.Length; n++) { used[n] = true; }
                }
                List<InputRecord> replay = new List<InputRecord>();
                for (int n=0; n<records.Count; n++) {
                    int index = characterIndices[n];
                    if (index < 0 || !used[index]) { replay.Add(records[n]); }
                }
                if (replay.Count != 0) {
                    uint written;
                    if (!WriteConsoleInputW(state.Input,replay.ToArray(),(uint)replay.Count,out written) || written != replay.Count) {
                        Console.Error.WriteLine("[Jobs] Could not replay terminal input; color protection is unavailable.");
                        result.Clear();
                    }
                }
            }
            return result.Count == Keys.Length ? result : null;
        }
        static void Plain(State state) {
            foreach (string key in new string[] { "NO_COLOR", "PLAIN_OUTPUT", "FORCE_COLOR", "CLICOLOR", "ANSI_COLORS_DISABLED" }) {
                state.EnvironmentBefore[key] = Environment.GetEnvironmentVariable(key);
                Environment.SetEnvironmentVariable(key, key == "FORCE_COLOR" || key == "CLICOLOR" ? "0" : "1");
            }
            state.Fallback = true;
        }
        public static void Enter(State state) {
            try {
                state.Input = GetStdHandle(-10); state.Output = GetStdHandle(-11);
                uint inputMode;
                if (!GetConsoleMode(state.Input,out inputMode) || !GetConsoleMode(state.Output,out state.OutputMode)) { Plain(state); return; }
                IntPtr window = GetConsoleWindow();
                if (window == IntPtr.Zero) { Plain(state); return; }
                string identity = window.ToInt64().ToString("x");
                state.PreviousOwner = Environment.GetEnvironmentVariable(OwnerName);
                if (!String.IsNullOrEmpty(state.PreviousOwner)) {
                    string[] owner = state.PreviousOwner.Split(':');
                    int pid; long started;
                    if (owner.Length == 3 && owner[0] == identity && Int32.TryParse(owner[1],out pid) && Int64.TryParse(owner[2],out started)) {
                        try { if (Process.GetProcessById(pid).StartTime.ToUniversalTime().Ticks == started) { return; } } catch {}
                    }
                }
                state.Foreground = Console.ForegroundColor; state.Background = Console.BackgroundColor;
                if ((state.OutputMode & 4) == 0) {
                    if (!SetConsoleMode(state.Output,state.OutputMode | 4)) { Plain(state); return; }
                    state.ModeChanged = true;
                }
                state.Original = Query(state);
                if (state.Original == null) { Restore(state); Plain(state); return; }
                state.Applied = new Dictionary<string,string>();
                state.Applied["10"] = "rgb:ff/ff/ff"; state.Applied["11"] = "rgb:00/00/00";
                for (int n=0; n<16; n++) { state.Applied["4;"+n] = Rgb(Hex[n]); }
                StringBuilder restore = new StringBuilder();
                foreach (string key in Keys) { restore.Append(Escape(key,state.Original[key])); }
                string encoded = Convert.ToBase64String(Encoding.UTF8.GetBytes(restore.ToString()));
                state.Recovery = Path.Combine(Path.GetTempPath(),"JobsTerminalStyle-"+Process.GetCurrentProcess().Id+"-"+Guid.NewGuid().ToString("N")+".ps1");
                string manual = "# Restore only the session colors saved by this Jobs script.\r\n"+
                    "if ([Console]::IsOutputRedirected) { throw 'Run in the original console.' }\r\n"+
                    "Add-Type -Namespace Jobs -Name RecoveryConsole -MemberDefinition '[System.Runtime.InteropServices.DllImport(\"kernel32.dll\")] public static extern System.IntPtr GetStdHandle(int n); [System.Runtime.InteropServices.DllImport(\"kernel32.dll\")] public static extern bool GetConsoleMode(System.IntPtr h, out uint m); [System.Runtime.InteropServices.DllImport(\"kernel32.dll\")] public static extern bool SetConsoleMode(System.IntPtr h, uint m);'\r\n"+
                    "$h = [Jobs.RecoveryConsole]::GetStdHandle(-11); [uint32]$m = 0\r\n"+
                    "if (-not [Jobs.RecoveryConsole]::GetConsoleMode($h, [ref]$m)) { throw 'Run in the original console.' }\r\n"+
                    "try {\r\nif (-not [Jobs.RecoveryConsole]::SetConsoleMode($h, ($m -bor 4))) { throw 'Cannot enable terminal recovery.' }\r\n"+
                    "[Console]::Write([Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('"+encoded+"')))\r\n"+
                    "[Console]::ForegroundColor = [ConsoleColor]"+((int)state.Foreground)+"\r\n"+
                    "[Console]::BackgroundColor = [ConsoleColor]"+((int)state.Background)+"\r\n"+
                    "[Console]::Write([string][char]27 + '[39;49m')\r\n"+
                    "} finally { [void][Jobs.RecoveryConsole]::SetConsoleMode($h, $m) }\r\n";
                File.WriteAllText(state.Recovery,manual,new UTF8Encoding(false));
                state.Owner = identity+":"+Process.GetCurrentProcess().Id+":"+Process.GetCurrentProcess().StartTime.ToUniversalTime().Ticks;
                Environment.SetEnvironmentVariable(OwnerName,state.Owner);
                state.Active = true;
                foreach (string key in Keys) { Console.Write(Escape(key,state.Applied[key])); }
                Console.ForegroundColor = ConsoleColor.White; Console.BackgroundColor = ConsoleColor.Black;
                Dictionary<string,string> check = Query(state);
                foreach (string key in Keys) {
                    if (check == null || Normal(check[key]) != Normal(state.Applied[key])) { Restore(state); Plain(state); return; }
                }
            } catch (Exception error) {
                Restore(state); Plain(state);
                Console.Error.WriteLine("[Jobs] Terminal style unavailable: " + error.Message);
            }
        }
        public static void Restore(State state) {
            if (state == null) { return; }
            try {
                if (state.Active) {
                    Dictionary<string,string> current = Query(state);
                    bool complete = current != null;
                    if (current != null) {
                        bool restoreForeground = Console.ForegroundColor == ConsoleColor.White && Normal(current["10"]) == Normal(state.Applied["10"]) && Normal(current["4;15"]) == Normal(state.Applied["4;15"]);
                        bool restoreBackground = Console.BackgroundColor == ConsoleColor.Black && Normal(current["11"]) == Normal(state.Applied["11"]) && Normal(current["4;0"]) == Normal(state.Applied["4;0"]);
                        foreach (string key in Keys) {
                            if (Normal(current[key]) == Normal(state.Applied[key])) { Console.Write(Escape(key,state.Original[key])); }
                            else if (Normal(current[key]) != Normal(state.Original[key])) {
                                complete = false; Console.Error.WriteLine("[Jobs] Kept a concurrent color change: " + key);
                            }
                        }
                        if (restoreForeground) { Console.ForegroundColor = state.Foreground; Console.Write("\x1b[39m"); }
                        if (restoreBackground) { Console.BackgroundColor = state.Background; Console.Write("\x1b[49m"); }
                    }
                    if (complete) {
                        Dictionary<string,string> check = Query(state);
                        foreach (string key in Keys) { if (check == null || Normal(check[key]) != Normal(state.Original[key])) { complete = false; } }
                    }
                    if (complete) { File.Delete(state.Recovery); }
                    else { Console.Error.WriteLine("[Jobs] Color restore needs review. Manual recovery: powershell -NoProfile -File \""+state.Recovery+"\""); }
                }
            } catch (Exception error) {
                Console.Error.WriteLine("[Jobs] Color restore failed: "+error.Message+"; recovery: "+state.Recovery);
            } finally {
                if (state.Owner != null && Environment.GetEnvironmentVariable(OwnerName) == state.Owner) { Environment.SetEnvironmentVariable(OwnerName,state.PreviousOwner); }
                state.Active = false;
                uint currentMode;
                if (state.ModeChanged && GetConsoleMode(state.Output,out currentMode) && currentMode == (state.OutputMode | 4)) { SetConsoleMode(state.Output,state.OutputMode); }
                state.ModeChanged = false;
                if (state.Fallback) {
                    foreach (KeyValuePair<string,string> pair in state.EnvironmentBefore) {
                        string applied = pair.Key == "FORCE_COLOR" || pair.Key == "CLICOLOR" ? "0" : "1";
                        if (Environment.GetEnvironmentVariable(pair.Key) == applied) { Environment.SetEnvironmentVariable(pair.Key,pair.Value); }
                    }
                    state.Fallback = false;
                }
            }
        }
    }
}
'@
        } catch {
            [Console]::Error.WriteLine('[Jobs] Terminal style setup failed; using plain output: ' + $_.Exception.Message)
            return @{ JobsTerminalPlainFallback = $true; Before = @{} }
        }
    }
    return New-Object Jobs.TerminalStyleV1.Native+State
}
# Guard setup is optional; failure keeps business behavior and the user's original terminal settings.
function Start-JobsTerminalStyle {
    param($State)
    if ($State -is [Collections.IDictionary] -and $State.Contains('JobsTerminalPlainFallback')) {
        foreach ($key in @('NO_COLOR', 'PLAIN_OUTPUT', 'FORCE_COLOR', 'CLICOLOR', 'ANSI_COLORS_DISABLED')) {
            $State.Before[$key] = [Environment]::GetEnvironmentVariable($key)
            [Environment]::SetEnvironmentVariable($key, $(if (@('FORCE_COLOR', 'CLICOLOR') -contains $key) { '0' } else { '1' }))
        }
        return
    }
    if ($null -ne $State) { [Jobs.TerminalStyleV1.Native]::Enter($State) }
}
# A finally block also runs for script exit and Ctrl+C; direct .NET calls avoid stopped pipelines.
function Stop-JobsTerminalStyle {
    param($State)
    if ($State -is [Collections.IDictionary] -and $State.Contains('JobsTerminalPlainFallback')) {
        foreach ($key in $State.Before.Keys) {
            $applied = if (@('FORCE_COLOR', 'CLICOLOR') -contains $key) { '0' } else { '1' }
            if ([Environment]::GetEnvironmentVariable($key) -ceq $applied) { [Environment]::SetEnvironmentVariable($key, $State.Before[$key]) }
        }
        return
    }
    if ($null -ne $State) { [Jobs.TerminalStyleV1.Native]::Restore($State) }
}
# END JOBS_TERMINAL_STYLE_V1
# 方向键返回时清空紧随其后的连发按键，避免上一页误提交。
function Exit-ChoiceLayer {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.ElapsedMilliseconds -lt 120) {
        if ([Console]::KeyAvailable) { [void][Console]::ReadKey($true) }
        else { Start-Sleep -Milliseconds 10 }
    }
    throw [OperationCanceledException]::new('back')
}
# 确认词原样比对。左方向键立即返回，不把 EOF 视作回车。
function Read-Answer([string]$Prompt, [switch]$First) {
    if ([Console]::IsInputRedirected -or [Console]::IsOutputRedirected -or $Host.Name -ne 'ConsoleHost') {
        throw '此操作需要交互终端。离线检查用 -Check，本地自动化用 -Local。'
    }
    if (!$First) { $Prompt += '  ← 返回上一页' }
    Write-Host "$Red$Prompt  $Reset" -NoNewline
    $answer = ''
    while ($true) {
        $key = [Console]::ReadKey($true)
        switch ($key.Key) {
            'Enter'     { Write-Host; return $answer }
            'Escape'    { Write-Host; throw [OperationCanceledException]::new('cancel') }
            'LeftArrow' { if (!$First) { Write-Host; Exit-ChoiceLayer } }
            'Backspace' {
                if ($answer.Length) {
                    $answer = $answer.Substring(0, $answer.Length - 1)
                    [Console]::Write("`b `b")
                }
            }
            default {
                if ([int]$key.KeyChar -in @(3,4,26)) { throw [OperationCanceledException]::new('cancel') }
                if (![char]::IsControl($key.KeyChar)) {
                    $answer += $key.KeyChar
                    [Console]::Write($key.KeyChar)
                }
            }
        }
    }
}
# 所有可能改变远端或安装工具的动作都先明示目标。
function Confirm-Change([string]$Message) {
    Write-Host "$Red$Message$Reset"
    if ((Read-Answer '输入全大写 YES 确认，区分大小写，其它输入取消。') -cne 'YES') {
        throw [OperationCanceledException]::new('cancel')
    }
}
# 绿色自述与具体操作授权分开。
function Show-Intro {
    Write-Host "$Green【WindowsOS】Quicktype $Action$Reset"
    Write-Host ($Green + '1、在本机用户目录或选定的公开 GitHub Pages 上处理单文件网页。' + $Reset)
    Write-Host ($Green + '2、交互依赖 fzf，只有 Pages 需要 gh。操作记录仅显示在当前终端。' + $Reset)
    do { $line = Read-Answer '按空回车继续，Esc / Ctrl+C 取消。' -First } until ($line.Length -eq 0)
}
# 只接受能运行版本探针的应用程序，避免解析到别名和函数。
function Find-Tool([string]$Name) {
    $paths = @(Get-Command -Name $Name -CommandType Application -ErrorAction SilentlyContinue |
        Select-Object -ExpandProperty Source)
    if ($env:LOCALAPPDATA) { $paths += "$env:LOCALAPPDATA\Microsoft\WinGet\Links\$Name.exe" }
    if ($Name -eq 'gh') { $paths += "$env:ProgramFiles\GitHub CLI\gh.exe" }
    foreach ($path in ($paths | Select-Object -Unique)) {
        if (![IO.File]::Exists($path)) { continue }
        try {
            $version = @(& $path --version 2>$null)
            if ($LASTEXITCODE -eq 0 -and $version.Count) { return $path }
        } catch { continue }
    }
}
# 缺项单独征得授权安装。重新探测后仅返回确实可用的路径。
function Resolve-Tool([string]$Name, [string]$Package) {
    $path = Find-Tool $Name
    if ($path) { return $path }
    $install = "winget install --id $Package --exact --source winget"
    $winget = Find-Tool 'winget'
    if (!$winget) { throw "缺少 $Name。请先安装 App Installer，然后运行 $install。" }
    Confirm-Change "缺少 $Name。将联网安装共享工具，反部署时保留。执行 $install"
    & $winget install --id $Package --exact --source winget
    if ($LASTEXITCODE -ne 0) { throw "winget 安装 $Package 失败，退出码 $LASTEXITCODE。" }
    $path = Find-Tool $Name
    if (!$path) { throw "$Package 安装后未通过检查，请重新打开终端再试。" }
    return $path
}
# 只接受候选表中的原值，明确区分左键、取消、空选与执行失败。
function Select-Item([string]$Title, [string[]]$Items) {
    $opts = @('--no-multi','--expect=left','--layout=reverse','--height=70%',
              "--prompt=$Title > ", '--header=↑↓ 选择 · 回车确认 · ← 返回上一页 · Esc / Ctrl+C 取消')
    if ($Red) { $opts += '--color=prompt:1:bold,header:1:bold' }
    else { $opts += '--no-color' }
    $rows = @($Items | & $Fzf @opts)
    $status = $LASTEXITCODE
    if ($status -in @(0,1) -and $rows[0] -ceq 'left') { Exit-ChoiceLayer }
    if ($status -eq 130) { throw [OperationCanceledException]::new('cancel') }
    if ($status -eq 1 -or ($status -eq 0 -and !$rows.Count)) { throw '没有匹配选项。' }
    if ($status -ne 0 -or $rows[-1] -cnotin $Items) { throw "fzf 返回无效，退出码 $status。" }
    return $rows[-1]
}
# 同一摘要规则用于安装收据和在线响应体。
function Get-Digest([byte[]]$Bytes) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($algorithm.ComputeHash($Bytes)).Replace('-', '').ToLowerInvariant() }
    finally { $algorithm.Dispose() }
}
# 显示产物位置。打开失败时不吞掉已经完成的部署信息。
function Open-Result([string]$Location) {
    Write-Host "$Link$Location$Reset"
    if (!$NoOpen) {
        try { Start-Process -FilePath $Location -ErrorAction Stop }
        catch { Write-Warning '浏览器未自动打开，请使用上方地址。' }
    }
}
# 拒绝重解析点，防止借联接、符号链接或断链替换目标。
function Assert-PlainPath([string]$Path) {
    while ($Path) {
        try {
            if ([IO.File]::GetAttributes($Path) -band [IO.FileAttributes]::ReparsePoint) {
                throw "拒绝处理链接或联接 $Path"
            }
        } catch [IO.FileNotFoundException], [IO.DirectoryNotFoundException] {}
        $Path = [IO.Path]::GetDirectoryName($Path)
    }
}
# 本地和远端使用同一套完整性检查，拒绝截断、非 UTF-8 或仅含标记的内容。
function Get-PageDigest([byte[]]$Bytes) {
    if (!$Bytes -or $Bytes.Length -gt 1048575) { return '' }
    try { $text = $Utf8.GetString($Bytes) }
    catch [Text.DecoderFallbackException] { return '' }
    if (!$text.StartsWith("$Marker`n<html", [StringComparison]::Ordinal) -or
        !$text.TrimEnd().EndsWith('</html>', [StringComparison]::Ordinal) -or $text.Contains([char]0)) {
        return ''
    }
    return Get-Digest $Bytes
}
# 部署端只读取脚本旁的网页，反部署端独立运行。
function Read-Site {
    if ($RemovePage) { return }
    $path = [IO.Path]::Combine($PSScriptRoot, '.官网', 'index.html')
    Assert-PlainPath $path
    $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
    if ($item.PSIsContainer -or $item.Length -gt 1048575) { throw '网页不是有效的单文件发布包。' }
    $script:PageBytes = [IO.File]::ReadAllBytes($path)
    $script:Digest = Get-PageDigest $PageBytes
    if (!$Digest) { throw '网页缺少 JobsQuicktype 标记、结尾或正确的 UTF-8 / LF 编码。' }
}
# 本机文件与收据同卷暂存，更新时用系统原子替换，拒绝未知文件。
function Write-LocalFile([string]$Path, [byte[]]$Bytes, [string]$Before) {
    $stage = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    $backup = "$stage.bak"
    try {
        $file = [IO.File]::Open($stage, 'CreateNew', 'Write', 'None')
        try { $file.Write($Bytes, 0, $Bytes.Length) } finally { $file.Dispose() }
        Assert-PlainPath $Path
        if ($Before) {
            if ((Get-Digest ([IO.File]::ReadAllBytes($Path))) -cne $Before) { throw "检测到并发改动 $Path" }
            [IO.File]::Replace($stage, $Path, $backup)
            if ((Get-Digest ([IO.File]::ReadAllBytes($backup))) -cne $Before) {
                throw "原文件在替换时发生改变，保留备份 $backup"
            }
            [IO.File]::Delete($backup)
        } else {
            [IO.File]::Move($stage, $Path)
        }
    } finally { if ([IO.File]::Exists($stage)) { [IO.File]::Delete($stage) } }
}
# 用命名互斥量保护本工具的所有进程，用两阶段收据允许中断后重试。
function Invoke-Local {
    if (!$env:LOCALAPPDATA -or ![IO.Path]::IsPathRooted($env:LOCALAPPDATA)) { throw 'LOCALAPPDATA 必须是绝对路径。' }
    $folder = [IO.Path]::Combine([IO.Path]::GetFullPath($env:LOCALAPPDATA), 'JobsQuicktype')
    $page = [IO.Path]::Combine($folder, 'index.html')
    $receipt = [IO.Path]::Combine($folder, '.jobs-quicktype.sha256')
    if (!$LocalOnly) {
        Write-Host "本地$Action  $page"
        if ($RemovePage) { Confirm-Change '仅删除本工具登记且内容未变的网页。' }
        elseif ((Read-Answer '空回车确认本地部署，其他输入取消。').Length) { throw [OperationCanceledException]::new('cancel') }
    }
    $mutex = [Threading.Mutex]::new($false, 'JobsQuicktype.Local.Install.v1')
    $locked = $false
    try {
        try { $locked = $mutex.WaitOne(0) }
        catch [Threading.AbandonedMutexException] { $locked = $true }
        if (!$locked) { throw '另一个部署或反部署正在运行。' }
        Assert-PlainPath $page
        Assert-PlainPath $receipt
        $ownedFolder = [int](![IO.Directory]::Exists($folder))
        $hasPage = [IO.File]::Exists($page)
        $old = $stamp = ''
        if ([IO.File]::Exists($receipt)) {
            $bytes = [IO.File]::ReadAllBytes($receipt)
            $stamp = Get-Digest $bytes
            if ($Utf8.GetString($bytes) -cnotmatch '\AJobsQuicktype-v1 ([01]) ([0-9a-f]{64})(?: ([0-9a-f]{64}))?\z') {
                throw '部署收据格式无效，已保留原文件。'
            }
            $ownedFolder = [int]$Matches[1]
            if ($hasPage) {
                $old = Get-Digest ([IO.File]::ReadAllBytes($page))
                if ($old -cnotin @($Matches[2], $Matches[3])) { throw '网页已被外部修改，保留现场。' }
            }
        } elseif ($hasPage) { throw '目标已有网页但没有本工具的部署收据，拒绝操作。' }
        if ($RemovePage) {
            if (!$stamp) { Write-Host '未找到本工具的本地部署。'; return }
            if ($hasPage) {
                Assert-PlainPath $page
                if ((Get-Digest ([IO.File]::ReadAllBytes($page))) -cne $old) { throw '网页发生并发改动。' }
                [IO.File]::Delete($page)
            }
            Assert-PlainPath $receipt
            if ((Get-Digest ([IO.File]::ReadAllBytes($receipt))) -cne $stamp) { throw '收据发生并发改动。' }
            [IO.File]::Delete($receipt)
            if ($ownedFolder -and ![IO.Directory]::GetFileSystemEntries($folder).Length) {
                [IO.Directory]::Delete($folder, $false)
            }
            Write-Host "$Green 本地网页已撤下。$Reset"
            return
        }
        [void][IO.Directory]::CreateDirectory($folder)
        $state = "JobsQuicktype-v1 $ownedFolder $Digest"
        $record = $Utf8.GetBytes($state)
        if ($old -ne $Digest) {
            $pending = if ($old) { $Utf8.GetBytes("$state $old") } else { $record }
            Write-LocalFile $receipt $pending $stamp
            $stamp = Get-Digest $pending
            Write-LocalFile $page $PageBytes $old
        }
        if ((Get-Digest ([IO.File]::ReadAllBytes($page))) -cne $Digest) { throw '网页校验失败，请重试。' }
        if ($stamp -ne (Get-Digest $record)) { Write-LocalFile $receipt $record $stamp }
        Write-Host "$Green 本地网页已就绪。$Reset"
    } finally {
        if ($locked) { $mutex.ReleaseMutex() }
        $mutex.Dispose()
    }
    Open-Result $page
}
# 从 gh 的 HTTP 响应头识别缺项，网络错误和权限不足不可当作 404。
function Invoke-Api([string]$Endpoint, [string]$Method = 'GET', [hashtable]$Body, [switch]$Allow404) {
    $params = @('api','--hostname','github.com','--method',$Method,'--include',$Endpoint)
    $ErrorActionPreference = 'Continue'
    if ($Body) {
        $json = ConvertTo-Json -InputObject $Body -Depth 6 -Compress -ErrorAction Stop
        $result = @($json | & $Gh @params --input - 2>$null)
    } else {
        $result = @(& $Gh @params 2>$null)
    }
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    $raw = $result -join "`n"
    if ($raw -notmatch '^HTTP/\S+\s+(\d{3})\b') { throw "GitHub 未返回 HTTP 状态，退出码 $code。请检查授权和网络。" }
    $http = [int]$Matches[1]
    if ($Allow404 -and $http -eq 404) { return $null }
    if ($code -ne 0 -or $http -lt 200 -or $http -ge 300) {
        throw "GitHub $Method $Endpoint 失败，HTTP $http，退出码 $code。请检查权限、分支保护和并发提交。"
    }
    $parts = $raw -split "`n`n",2
    if ($parts.Length -ne 2 -or !$parts[1]) { throw "GitHub $Method 未返回 JSON。" }
    return ConvertFrom-Json -InputObject $parts[1] -ErrorAction Stop
}
# 避免误用当前工作区远端、其它 GitHub 主机或不可信路径。
function Assert-Repository([string]$Repo) {
    if ($Repo -cnotmatch '\A[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}\z' -or
        $Repo -match '/\.+$|\.git$') { throw '仓库名无效，请使用 owner/repository。' }
}
# 成功登录后重新核对当前用户，不输出凭据。
function Connect-GitHub {
    $script:Gh = Resolve-Tool 'gh' 'GitHub.cli'
    $env:GH_HOST = 'github.com'
    $env:GH_REPO = $null
    $env:GH_PAGER = $null
    $env:GH_PROMPT_DISABLED = $null
    $env:GH_DEBUG = $null
    $ErrorActionPreference = 'Continue'
    & $Gh auth status --hostname github.com *> $null
    $status = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($status -ne 0) {
        Confirm-Change '尚未登录 GitHub.com。将打开浏览器授权，由 GitHub CLI 保存凭据。'
        & $Gh auth login --hostname github.com --web
        if ($LASTEXITCODE -ne 0) { throw 'GitHub 登录未完成。' }
    }
    $user = Invoke-Api 'user'
    Assert-Repository "$($user.login)/JobsQuicktype"
    Write-Host "当前 GitHub 账号  $($user.login)"
    return $user.login
}
# 支持分页，只有公开、可写且未归档的仓库才能成为候选。
function Get-Repositories {
    $query = '.[] | select(.permissions.push and (.private | not) and (.archived | not)) | .full_name'
    $ErrorActionPreference = 'Continue'
    $rows = @(& $Gh api --hostname github.com --paginate 'user/repos?per_page=100&sort=updated&visibility=public' --jq $query 2>$null)
    $status = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($status -ne 0) {
        Write-Warning '无法列出 GitHub 仓库，可手动输入已有仓库。'
        $rows = @()
    }
    if (!$RemovePage) { '新建公开仓库 JobsQuicktype（可改名）' }
    foreach ($repo in $rows) {
        if (!$repo) { continue }
        try { Assert-Repository $repo } catch { continue }
        $repo
    }
    '手动输入 owner/repo'
}
# Contents API 只读目标单文件，已有大文件、目录、链接均不会被覆盖。
function Read-Remote([string]$Repo, [string]$Branch, [string]$Path) {
    $ref = [Uri]::EscapeDataString($Branch)
    $file = Invoke-Api "repos/$Repo/contents/$($Path)?ref=$ref" -Allow404
    if ($null -eq $file) { return $null }
    if ($file.type -ne 'file' -or $file.target -or $file.path -cne $Path -or $file.sha -cnotmatch '^[a-f0-9]{40}$') {
        throw "目标不是可校验的普通文件 $Path"
    }
    $hash = ''
    if ($file.encoding -eq 'base64' -and $file.content -and $file.size -lt 1048576) {
        $data = [Convert]::FromBase64String($file.content)
        $hash = Get-PageDigest $data
    }
    return @{ Sha = $file.sha; Hash = $hash }
}
# 只接受 GitHub 返回的 HTTPS 站点，不向外部站点发送认证头。
function Get-PagesUrl([string]$Url, [string]$Suffix) {
    $parsed = [uri]$Url
    if (!$parsed.IsAbsoluteUri -or $parsed.Scheme -ne 'https' -or !$parsed.Host -or
        $parsed.UserInfo -or $parsed.Query -or $parsed.Fragment -or !$parsed.IsDefaultPort) {
        throw '无法安全确定 Pages 的 HTTPS 地址。'
    }
    return $parsed.AbsoluteUri.TrimEnd('/') + '/' + $Suffix
}
# 确认前读取来源和目标，区分专用站点、现有子路径和未启用 Pages 的仓库。
function Get-Plan([string]$Repo) {
    $info = Invoke-Api "repos/$Repo"
    if ([string]$info.id -notmatch '^[1-9][0-9]*$') { throw '无法确认仓库 ID。' }
    if ($info.full_name -ine $Repo -or $info.visibility -ne 'public' -or !$info.permissions.push -or $info.archived) {
        throw '只处理路径匹配、公开、可写且未归档的仓库。'
    }
    $Repo = $info.full_name
    $pages = Invoke-Api "repos/$Repo/pages" -Allow404
    $prefix = $suffix = ''
    if ($pages) {
        if ($pages.build_type -ne 'legacy' -or $pages.source.path -notin @('/', '/docs')) {
            throw '只支持分支发布的 Pages，不会改动现有工作流或发布源。'
        }
        if ($pages.source.path -eq '/docs') { $prefix = 'docs/' }
        $branch = $pages.source.branch
        $url = $pages.html_url
    } else {
        if ($RemovePage) { throw '未找到 Pages 配置，请核对仓库。' }
        if ($info.has_pages -ne $false) { throw '已有 Pages 但无法查看发布源，请检查 Pages 读取权限。' }
        if (!$RemovePage -and !($info.permissions.admin -or $info.permissions.maintain)) {
            throw '首次启用 Pages 需要管理员或维护者权限。'
        }
        $branch = $info.default_branch
        $owner = $Repo.Split('/')[0].ToLowerInvariant()
        $url = "https://$owner.github.io/"
        if ($info.name -ine "$owner.github.io") { $url += "$($info.name)/" }
    }
    if ($branch -cnotmatch '^[A-Za-z0-9_][A-Za-z0-9_./-]*$' -or $branch -match '\.\.|//') {
        throw '缺少有效的发布分支，或分支名含有不支持的字符。'
    }
    $branchInfo = Invoke-Api "repos/$Repo/branches/$([uri]::EscapeDataString($branch))"
    if ($branchInfo.name -cne $branch) { throw '请先初始化仓库和发布分支。' }
    $file = Read-Remote $Repo $branch ($prefix + 'index.html')
    if ($pages -and !$file.Hash) {
        $suffix = 'quicktype/'
        $file = Read-Remote $Repo $branch ($prefix + $suffix + 'index.html')
    } elseif (!$pages -and !$RemovePage) {
        foreach ($name in @('index.md','CNAME','index.htm','index.markdown')) {
            if (Read-Remote $Repo $branch $name) { throw "已有 $name，拒绝启用整站。请使用专用仓库。" }
        }
    }
    if ($file -and !$file.Hash) { throw '目标已存在且未标记为 JobsQuicktype，保留原文件。' }
    return @{
        Id = $info.id; Repo = $info.full_name; Branch = $branch; Path = $prefix + $suffix + 'index.html'
        Suffix = $suffix; Url = Get-PagesUrl $url $suffix
        Enable = !$pages; Sha = $file.Sha; Hash = $file.Hash
    }
}
# 在无认证头的独立 HTTPS 请求中确认实际发布的字节，超时保留远端提交。
function Wait-PublicPage([string]$Url) {
    $target = [IO.Path]::GetTempFileName()
    $limit = [Diagnostics.Stopwatch]::StartNew()
    try {
        Write-Host '等待 Pages 发布并核对在线网页…'
        while ($limit.Elapsed.TotalSeconds -lt 180) {
            $ErrorActionPreference = 'Continue'
            & $Curl -q -fsS --proto '=https' --connect-timeout 3 --max-time 5 --max-filesize 1048576 -o $target "$($Url)?v=$Digest" 2>$null
            $status = $LASTEXITCODE
            $ErrorActionPreference = 'Stop'
            if ($status -eq 0 -and (Get-Digest ([IO.File]::ReadAllBytes($target))) -ceq $Digest) {
                Write-Host "$Green 线上内容校验通过。$Reset"
                Open-Result $Url
                return
            }
            Start-Sleep -Seconds 5
        }
        throw '远端内容已写入，但线上网页仍待核验。请检查 Pages 构建，稍后重新运行。'
    } finally { [IO.File]::Delete($target) }
}
# 发布前后都核对仓库对象。更新和撤销必须携带确认时的 SHA。
function Invoke-Remote([string]$Repo) {
    $plan = Get-Plan $Repo
    $Repo = $plan.Repo
    Write-Host "GitHub $Action  $Repo (#$($plan.Id))  ·  $($plan.Branch)  ·  $($plan.Path)"
    Write-Host "$Link$($plan.Url)$Reset"
    if ($RemovePage) {
        if (!$plan.Sha) { Write-Host '没有可撤下的 JobsQuicktype 网页。'; return }
        Write-Host '仅删除上述网页。保留 Pages、仓库和历史，必要时可从 Git 历史恢复。'
    } elseif ($plan.Enable) {
        Write-Host "$Red 将启用 Pages，整个默认分支根目录都可能公开。$Reset"
    } elseif ($plan.Suffix) {
        Write-Host "$Red 现有站点再次整站发布时可能清除 quicktype/。$Reset"
    }
    if ($plan.Sha) { Write-Host "原文件 SHA  $($plan.Sha)" }
    Confirm-Change "确认在 GitHub.com $Action 上述公开网页？"
    if ((Invoke-Api 'user').login -cne $User) { throw '当前登录账号已改变，已停止。' }
    $current = Get-Plan $Repo
    foreach ($key in $plan.Keys) {
        if ($plan[$key] -cne $current[$key]) { throw '远端内容或站点配置已变动，请重新选择。' }
    }
    $path = "repos/$Repo/contents/$($plan.Path)"
    $body = @{ message = "JobsQuicktype $Action"; branch = $plan.Branch }
    if ($plan.Sha) { $body.sha = $plan.Sha }
    if ($RemovePage) {
        $deleted = Invoke-Api $path DELETE $body
        if (!$deleted.commit.sha -or (Read-Remote $Repo $plan.Branch $plan.Path)) {
            throw '无法确认已撤下，检查远端分支后再试。'
        }
        Write-Host "$Green 已核对分支中的文件撤下结果。Pages 刷新可能稍有延迟。$Reset"
        return
    }
    if ($plan.Hash -cne $Digest) {
        $body.content = [Convert]::ToBase64String($PageBytes)
        $written = Invoke-Api $path PUT $body
        $readBack = Read-Remote $Repo $plan.Branch $plan.Path
        if (!$written.content.sha -or $written.content.sha -cne $readBack.Sha -or $readBack.Hash -cne $Digest) {
            throw '无法确认文件写入，检查分支内容后再试。'
        }
        Write-Host "已核对文件 SHA  $($readBack.Sha)"
    } else { Write-Host '网页内容相同，跳过提交。' }
    if ($plan.Enable) {
        Write-Host '正在启用 Pages。若中断请重新选择现有仓库。'
        $site = Invoke-Api "repos/$Repo/pages" POST @{
            build_type = 'legacy'; source = @{ branch = $plan.Branch; path = '/' }
        }
        $site = Invoke-Api "repos/$Repo/pages"
        if ($site.build_type -ne 'legacy' -or $site.source.branch -cne $plan.Branch -or $site.source.path -ne '/') {
            throw '网页已写入，但 Pages 发布源未通过复核。'
        }
        $plan.Url = Get-PagesUrl $site.html_url ''
    }
    Wait-PublicPage $plan.Url
}
# 新仓库归当前用户所有。新建与启用站点分别确认，不复用同名旧仓。
function Select-Repository([string]$User, [string]$Choice) {
    if ($Choice -eq '新建公开仓库 JobsQuicktype（可改名）') {
        if ($RemovePage) { throw '反部署不可创建仓库。' }
        $name = Read-Answer '新公开仓库名（回车使用 JobsQuicktype）'
        if (!$name) { $name = 'JobsQuicktype' }
        if ($name -ieq "$User.github.io") { throw '请选择独立仓库名，避开个人主页仓库。' }
        $repo = "$User/$name"
        Assert-Repository $repo
        if (Invoke-Api "repos/$repo" -Allow404) { throw '仓库已存在，请使用已有仓库入口。' }
        Confirm-Change "将为 $User 创建公开仓库 $repo 和 README，取消后续部署也会保留此仓库。"
        if ((Invoke-Api 'user').login -cne $User) { throw '当前登录账号已改变，已停止。' }
        & $Gh repo create $repo --public --add-readme | Out-Host
        if ($LASTEXITCODE -ne 0) { throw '无法确认建仓结果，请先检查 GitHub。' }
        Write-Host "已创建 $repo 。后续如中断，请作为现有仓库重新选择。"
        return $repo
    }
    if ($Choice -eq '手动输入 owner/repo') { $Choice = Read-Answer '请输入 owner/repo' }
    Assert-Repository $Choice
    return $Choice
}
# 仅在选择 Pages 后初始化 GitHub 工具和凭据。
function Invoke-Pages {
    if (!$RemovePage) {
        $script:Curl = Find-Tool 'curl'
        if (!$Curl) { throw '需要 curl.exe 验证线上网页，请先安装或修复 curl。' }
    }
    $user = Connect-GitHub
    while ($true) {
        $choice = Select-Item '公开仓库' @(Get-Repositories)
        try {
            $repo = Select-Repository $user $choice
            Invoke-Remote $repo
            return
        } catch [OperationCanceledException] {
            if ($_.Exception.Message -ne 'back') { throw }
        }
    }
}
# 离线自检按场景显示依赖。本地自动化不需要 fzf 或 gh。
function Show-Check {
    if (!$RemovePage) { Write-Host "离线网页 SHA256  $Digest" }
    else { Write-Host '反部署无需原始网页。' }
    foreach ($name in @('fzf','gh','curl')) {
        $path = Find-Tool $name
        if (!$path) { $path = '未找到' }
        Write-Host "$name  $path"
    }
    Write-Host '交互菜单需要 fzf；GitHub Pages 需要 gh，发布后使用 curl 验证。-Local 无需这些命令。'
}
# 明确区分交互、本地自动化与只读自检。远程变更没有无人值守入口。
function Start-Quicktype([string[]]$Options) {
    foreach ($arg in $Options) {
        switch -Regex ($arg) {
            '^--?(h|help)$' { $ShowHelp = $true }
            '^--?check$' { $Check = $true }
            '^--?local$' { $LocalOnly = $true }
            '^--?no-?open$' { $NoOpen = $true }
            default { throw "未知选项 $arg。可使用 -Help 查看帮助。" }
        }
    }
    if ($ShowHelp) {
        Write-Host "Quicktype $Action · 默认通过 fzf 选择本地或 GitHub Pages。"
        Write-Host '-Check 离线自检  -Local 直接执行本地操作  -NoOpen 不打开浏览器  -Help 帮助'
        return
    }
    if ($Check -and $LocalOnly) { throw '-Check 不可与 -Local 同时使用。' }
    if ($Check -or $LocalOnly) {
        Read-Site
        if ($Check) { Show-Check } else { Invoke-Local }
        return
    }
    $intro = $true
    while ($true) {
        if ($intro) {
            Show-Intro
            Read-Site
            $intro = $false
        }
        try {
            $script:Fzf = Resolve-Tool 'fzf' 'junegunn.fzf'
            $mode = Select-Item "Quicktype $Action" @('本地（离线）','GitHub Pages')
        } catch [OperationCanceledException] {
            if ($_.Exception.Message -ne 'back') { throw }
            $intro = $true
            continue
        }
        try {
            if ($mode -eq '本地（离线）') { Invoke-Local } else { Invoke-Pages }
            return
        } catch [OperationCanceledException] {
            if ($_.Exception.Message -ne 'back') { throw }
        }
    }
}
# 环境变量与控制台编码只对当前脚本有效，退出时逐一还原。
$style = $null
$Red = $Green = $Link = $Reset = ''
$ShowHelp = $Check = $LocalOnly = $NoOpen = $false
$code = 1
$before = @{}
$encodingBefore = [Console]::OutputEncoding
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
try {
    if (!($args -match '^--?(check|h|help|local)$')) {
        $style = New-JobsTerminalStyleState
        Start-JobsTerminalStyle $style
        if ($style -and $Host.UI.SupportsVirtualTerminal -and !(Test-Path Env:NO_COLOR)) {
            $Red = [char]27 + '[1;31m'
            $Green = [char]27 + '[0;32m'
            $Link = [char]27 + '[32;4m'
            $Reset = [char]27 + '[0m'
        }
    }
    [Console]::OutputEncoding = $Utf8
    $OutputEncoding = $Utf8
    foreach ($key in @('GH_HOST','GH_REPO','GH_PAGER','GH_PROMPT_DISABLED','GH_DEBUG','GH_NO_UPDATE_NOTIFIER',
                       'FZF_DEFAULT_OPTS','FZF_DEFAULT_OPTS_FILE','FZF_DEFAULT_COMMAND')) {
        $before[$key] = [Environment]::GetEnvironmentVariable($key)
        [Environment]::SetEnvironmentVariable($key, $null)
    }
    $env:GH_NO_UPDATE_NOTIFIER = '1'
    Start-Quicktype $args
    $code = 0
} catch [OperationCanceledException] {
    Write-Host '已取消。'
    $code = 130
} catch {
    [Console]::Error.WriteLine($Red + $_.Exception.Message + $Reset)
} finally {
    foreach ($key in $before.Keys) { [Environment]::SetEnvironmentVariable($key, $before[$key]) }
    if ($style) {
        $color = if ($code -eq 0) { $Green } else { $Red }
        [Console]::WriteLine("退出码  $color$code$Reset")
    }
    [Console]::OutputEncoding = $encodingBefore
    Stop-JobsTerminalStyle $style
}
exit $code
