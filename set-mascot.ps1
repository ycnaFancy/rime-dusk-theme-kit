<#
  暮色 dusk —— 输入指示器形象切换
  用法：
    powershell -ExecutionPolicy Bypass -File set-mascot.ps1              # 默认 duo：中文态 deepy、英文态 clawd
    powershell -ExecutionPolicy Bypass -File set-mascot.ps1 -Mascot clawd
    powershell -ExecutionPolicy Bypass -File set-mascot.ps1 -Mascot deepy
    powershell -ExecutionPolicy Bypass -File set-mascot.ps1 -NoRefresh   # 不重启 explorer
  作用：
    按槽位把四态 ico 拷进 %APPDATA%\Rime（保留素材自己的文件名），再部署 + 重启
    WeaselServer，最后重启 explorer 让托盘立刻重读图标。
    -Mascot duo（默认）：中文态 = deepy 蓝鲸，英文态 = clawd 橙蟹；
    全角/半角跟中文态走。传 clawd / deepy 则四态统一用那一只。
  关于 explorer（实测四条，别想着绕）：
    ① 同名换内容（rime_mascot.ico 塞蓝鲸）+ 部署 + 重启 WeaselServer -> 托盘还是旧图
    ② 换全新文件名（rime_deepy.ico）+ 部署 + 重启 WeaselServer -> 托盘还是旧图
    ③ 只重启 explorer、不部署 -> 读到的是新文件名，立刻变
    ④ 删 HKCU\Control Panel\NotifyIconSettings 里那项 + 重启服务 -> 不变
    结论有两条：a) 必须重启 explorer 才刷新；b) 缓存按**文件名**索引，
    同名换内容它不认，所以四个槽位各写自己形象的真实文件名，不压成 rime_mascot*。
    重启只让任务栏闪约 3 秒，已开的窗口不受影响。
#>
[CmdletBinding()]
param(
  [ValidateSet("duo","clawd","deepy")]
  [string]$Mascot = "",
  [string]$WeaselRoot = "",
  [switch]$NoRefresh
)

$ErrorActionPreference = "Stop"
$here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$userDir = Join-Path $env:APPDATA "Rime"
# 不再压成固定名：explorer 图标缓存按文件名区分，同名换内容不生效。$slots 见下。
$srcSuf  = @("","_ascii","_full","_half")

function Write-Step($msg) { Write-Host ("  [dusk] " + $msg) -ForegroundColor Cyan }

function Start-Detached {
  param([string]$Exe, [string]$WorkDir)
  $res = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = (([char]34) + $Exe + ([char]34)); CurrentDirectory = $WorkDir }
  if ($res.ReturnValue -ne 0) { throw ("启动失败 " + $Exe + "  ReturnValue=" + $res.ReturnValue) }
  return $res.ProcessId
}

function Find-WeaselRoot {
  param([string]$Explicit)
  if ($Explicit) {
    if (Test-Path (Join-Path $Explicit "WeaselDeployer.exe")) { return $Explicit }
  }
  foreach ($k in @("HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel", "HKLM:\SOFTWARE\Rime\Weasel")) {
    if (-not (Test-Path $k)) { continue }
    $p = Get-ItemProperty $k
    $cand = $p.WeaselRoot
    if (-not $cand) { $cand = $p.InstallDir }
    if ($cand -and (Test-Path (Join-Path $cand "WeaselDeployer.exe"))) { return $cand }
  }
  return $null
}

function Restart-Explorer {
  Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
  for ($i = 0; $i -lt 40; $i++) {
    Start-Sleep -Milliseconds 250
    if (Get-Process explorer -ErrorAction SilentlyContinue) { return $true }
  }
  return $false
}

$mascotDir = Join-Path $env:LOCALAPPDATA "RimeDuskMascot"
if (-not $Mascot) {
  $Mascot = "duo"
  Write-Step "未指定形象，用默认 duo（中文态 deepy / 英文态 clawd）"
}

# 四个槽位各给一个完整素材路径：icon=中文态，ascii=英文态，full/half=全角/半角。
# 注意 ascii 槽位用该形象的**彩色** ico（rime_clawd.ico），不是灰度版 rime_clawd_ascii.ico ——
# 灰度版是「配色规范里的 ascii 变体」，用户要的是「英文态显示这只吉祥物」。
function Resolve-Sources($mode) {
  $m = @{ }
  if ($mode -eq "duo") {
    $m["icon"]  = "skin\icons\mascot\deepy\rime_deepy.ico"
    $m["ascii"] = "skin\icons\mascot\clawd\rime_clawd.ico"
    $m["full"]  = "skin\icons\mascot\deepy\rime_deepy_full.ico"
    $m["half"]  = "skin\icons\mascot\deepy\rime_deepy_half.ico"
  } else {
    $m["icon"]  = "skin\icons\mascot\" + $mode + "\rime_" + $mode + ".ico"
    $m["ascii"] = "skin\icons\mascot\" + $mode + "\rime_" + $mode + "_ascii.ico"
    $m["full"]  = "skin\icons\mascot\" + $mode + "\rime_" + $mode + "_full.ico"
    $m["half"]  = "skin\icons\mascot\" + $mode + "\rime_" + $mode + "_half.ico"
  }
  return $m
}
$plan = Resolve-Sources $Mascot
foreach ($k in @("icon","ascii","full","half")) {
  $full = Join-Path $here $plan[$k]
  if (-not (Test-Path $full)) { throw ("包里缺少 " + $full) }
}

Write-Host ""
Write-Host ("暮色 dusk · 输入指示器切成 " + $Mascot) -ForegroundColor Magenta
Write-Host "----------------------------------------"

$slots = @("icon","ascii","full","half")
$leaves = @{}
foreach ($k in $slots) {
  $src = Join-Path $here $plan[$k]
  Copy-Item $src $userDir -Force
  $leaves[$k] = Split-Path -Leaf $src
}
if ($Mascot -eq "duo") {
  Write-Step "已拷图标（中文态=deepy 蓝鲸，英文态=clawd 橙蟹，全角半角跟中文态）"
} else {
  Write-Step ("已拷图标（四态统一 " + $Mascot + "）")
}

$yamlPath = Join-Path $userDir "rime_ice.custom.yaml"
$want = @(
  "patch:",
  ('  "schema/icon": ' + $leaves["icon"]),
  ('  "schema/ascii_icon": ' + $leaves["ascii"]),
  ('  "schema/full_icon": ' + $leaves["full"]),
  ('  "schema/half_icon": ' + $leaves["half"])
) -join ([Environment]::NewLine)
$cur = ""
if (Test-Path $yamlPath) { $cur = (Get-Content $yamlPath -Raw -Encoding UTF8) }
if ($cur -ne $want) {
  if (Test-Path $yamlPath) {
    $bak = $yamlPath + ".bak-" + (Get-Date -Format "yyyyMMdd-HHmmss")
    Copy-Item $yamlPath $bak -Force
    Write-Step ("旧方案图标配置已备份: " + (Split-Path -Leaf $bak))
  }
  [System.IO.File]::WriteAllText($yamlPath, ($want + [Environment]::NewLine), (New-Object System.Text.UTF8Encoding $false))
  Write-Step "已重写 rime_ice 方案图标的四个槽位"
} else {
  Write-Step "rime_ice 方案图标已是最新，跳过"
}

# duo 是「图标双形象」，不是吉祥物形象名（吉祥物只认 clawd / deepy）。
# 所以 duo 模式下不动 config.ini，免得把它写成非法值。
$cfg = Join-Path $mascotDir "config.ini"
if ($Mascot -eq "duo") {
  Write-Step "吉祥物形象保持 config.ini 原值不变（duo 只影响输入指示器图标）"
} elseif (Test-Path $cfg) {
  $txt = Get-Content $cfg -Raw -Encoding UTF8
  if ($txt -match "(?m)^\s*mascot\s*=") {
    $txt = [System.Text.RegularExpressions.Regex]::Replace($txt, "(?m)^\s*mascot\s*=.*$", ("mascot=" + $Mascot))
  } else {
    $txt = ("mascot=" + $Mascot + [Environment]::NewLine) + $txt
  }
  [System.IO.File]::WriteAllText($cfg, $txt, (New-Object System.Text.UTF8Encoding $false))
  Write-Step ("吉祥物配置已同步为 " + $Mascot + "（重启吉祥物后生效）")
}

$root = Find-WeaselRoot $WeaselRoot
if (-not $root) { throw "找不到小狼毫安装目录，请用 -WeaselRoot 指定" }
Write-Step ("小狼毫目录: " + $root)
$dp = Start-Process (Join-Path $root "WeaselDeployer.exe") -ArgumentList "/deploy" -PassThru
$done = $dp.WaitForExit(60000)
if (-not $done) { Write-Host "  部署超时 60 秒，仍在跑。" -ForegroundColor Yellow }
Start-Sleep -Seconds 1

Get-Process WeaselServer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
$server = Join-Path $root "WeaselServer.exe"
if (Test-Path $server) {
  $spid = Start-Detached $server $root
  Write-Step ("WeaselServer 已重启 pid=" + $spid)
}

$built = Join-Path $userDir "build\rime_ice.schema.yaml"
if (Test-Path $built) {
  $b = Get-Content $built -Raw -Encoding UTF8
  if ($b -match $leaves["icon"] -and $b -match $leaves["ascii"]) {
    Write-Step "校验通过：build 产物已引用新四态"
  } else {
    Write-Host "  build 产物里没找到新图标文件名，部署可能没生效。" -ForegroundColor Yellow
  }
}

if ($NoRefresh) {
  Write-Host "  已跳过 explorer 重启。托盘图标不会立刻变，注销重登或重启电脑后生效。" -ForegroundColor Yellow
} else {
  Write-Step "正在重启 explorer 刷新托盘图标（任务栏闪约 3 秒）"
  if (Restart-Explorer) { Write-Step "explorer 已恢复，托盘图标已重读" }
  else { Write-Host "  explorer 没在 10 秒内回来，请手动运行 explorer.exe" -ForegroundColor Yellow }
}

Write-Host "----------------------------------------"
Write-Host ("输入指示器现在是 " + $Mascot + "。打个字切中英文就能看到四态变化。") -ForegroundColor Green
