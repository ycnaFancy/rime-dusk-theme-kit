<#
  暮色 dusk —— 小狼毫界面皮肤包 卸载脚本
  用法：
    powershell -ExecutionPolicy Bypass -File uninstall.ps1
    powershell -ExecutionPolicy Bypass -File uninstall.ps1 -Backup "$env:APPDATA\Rime\dusk-backup-20261205-131500"
  做了什么：
    1. 停掉吉祥物、删掉它的安装目录与开机自启
    2. 把 weasel.custom.yaml / rime_ice.custom.yaml 还原成装皮肤之前的样子（从备份里取）
    3. 删掉拷进去的四态图标与预览图
    4. 重新部署并重启 WeaselServer
    5. 重启 explorer，让托盘立刻回到卸载前的图标
  注意：吉祥物会把 display_tray_icon 改成 false。如果还原失败，请手工把
        %APPDATA%\Rime\weasel.custom.yaml 里的 display_tray_icon 改回 true，
        否则卸载后托盘里会连小狼毫自己的图标都没有。
#>
[CmdletBinding()]
param(
  [string]$Backup = "",
  [string]$WeaselRoot = "",
  [switch]$NoRefresh
)

$ErrorActionPreference = "Continue"
$userDir = Join-Path $env:APPDATA "Rime"

function Write-Step($msg) { Write-Host ("  [dusk] " + $msg) -ForegroundColor Cyan }

# 用 WMI 起进程，避免 Start-Process 把子进程挂在调用者进程树上（关终端会连带杀掉）
function Start-Detached {
  param([string]$Exe, [string]$WorkDir)
  $res = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = ('"' + $Exe + '"'); CurrentDirectory = $WorkDir }
  if ($res.ReturnValue -ne 0) { throw ("启动失败 " + $Exe + "  ReturnValue=" + $res.ReturnValue) }
  return $res.ProcessId
}

function Find-WeaselRoot {
  param([string]$Explicit)
  if ($Explicit -and (Test-Path (Join-Path $Explicit "WeaselDeployer.exe"))) { return $Explicit }
  foreach ($k in @("HKLM:\SOFTWARE\WOW6432Node\Rime\Weasel", "HKLM:\SOFTWARE\Rime\Weasel")) {
    if (-not (Test-Path $k)) { continue }
    $p = Get-ItemProperty $k
    $cand = $p.WeaselRoot
    if (-not $cand) { $cand = $p.InstallDir }
    if ($cand -and (Test-Path (Join-Path $cand "WeaselDeployer.exe"))) { return $cand }
  }
  return $null
}

Write-Host ""
Write-Host "暮色 dusk · 卸载" -ForegroundColor Magenta
Write-Host "----------------------------------------"

# ---------- 1. 吉祥物 ----------
$mascotDst = Join-Path $env:LOCALAPPDATA "RimeDuskMascot"
Get-Process RimeMascot -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 400

$lnk = Join-Path ([Environment]::GetFolderPath("Startup")) "Rime 吉祥物.lnk"
if (Test-Path $lnk) { Remove-Item $lnk -Force; Write-Step "已删开机自启快捷方式" }
# 兼容早期版本留下的旧快捷方式名
$oldLnk = Join-Path ([Environment]::GetFolderPath("Startup")) "RimeMascot.lnk"
if (Test-Path $oldLnk) { Remove-Item $oldLnk -Force; Write-Step "已删旧版开机自启" }

if (Test-Path $mascotDst) {
  Remove-Item $mascotDst -Recurse -Force -ErrorAction SilentlyContinue
  Write-Step ("已删吉祥物目录 " + $mascotDst)
} else {
  Write-Step "没有装吉祥物（或已删）"
}

# ---------- 2. 还原配置 ----------
if (-not $Backup) {
  if (Test-Path $userDir) {
    $latest = Get-ChildItem $userDir -Directory -Filter "dusk-backup-*" -ErrorAction SilentlyContinue |
              Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($latest) { $Backup = $latest.FullName }
  }
}

if ($Backup -and (Test-Path $Backup)) {
  Write-Step ("用备份还原: " + $Backup)
  foreach ($t in @("weasel.custom.yaml", "rime_ice.custom.yaml")) {
    $b = Join-Path $Backup $t
    if (Test-Path $b) {
      Copy-Item $b (Join-Path $userDir $t) -Force
      Write-Step ("还原 " + $t)
    } else {
      $live = Join-Path $userDir $t
      if (Test-Path $live) { Remove-Item $live -Force; Write-Step ("备份里没有 " + $t + "，已删掉装进去的那份") }
    }
  }
} else {
  Write-Host "  没找到备份，只把 display_tray_icon 改回 true。" -ForegroundColor Yellow
  $live = Join-Path $userDir "weasel.custom.yaml"
  if (Test-Path $live) {
    $txt = Get-Content $live -Raw -Encoding UTF8
    $txt = $txt -replace "display_tray_icon: false", "display_tray_icon: true"
    [System.IO.File]::WriteAllText($live, $txt, (New-Object System.Text.UTF8Encoding $false))
    Write-Step "display_tray_icon 已改回 true"
  }
}

# ---------- 3. 删图标 / 预览图 ----------
# 固定名四件套：还原配置后如果 rime_ice.custom.yaml 已经不再指向它们，就删掉；
# 但若还原出来的旧配置本来就用 rime_dusk*，那四个 dusk ico 要一起删。
$liveSchema = Join-Path $userDir "rime_ice.custom.yaml"
$stillUseMascot = $false
if (Test-Path $liveSchema) {
  if ((Get-Content $liveSchema -Raw -Encoding UTF8) -match "rime_mascot") { $stillUseMascot = $true }
}
if (-not $stillUseMascot) {
  foreach ($n in @("rime_mascot.ico","rime_mascot_ascii.ico","rime_mascot_full.ico","rime_mascot_half.ico")) {
    $p = Join-Path $userDir $n
    if (Test-Path $p) { Remove-Item $p -Force; Write-Step ("删 " + $n) }
  }
} else {
  Write-Step "还原后的方案仍指向 rime_mascot 四态，图标保留"
}
foreach ($n in @("rime_dusk.ico","rime_dusk_ascii.ico","rime_dusk_full.ico","rime_dusk_half.ico")) {
  $p = Join-Path $userDir $n
  if ((Test-Path $p) -and (-not $stillUseMascot)) { Remove-Item $p -Force; Write-Step ("删 " + $n) }
}
foreach ($n in @("rime_clawd.ico","rime_clawd_ascii.ico","rime_clawd_full.ico","rime_clawd_half.ico","rime_deepy.ico","rime_deepy_ascii.ico","rime_deepy_full.ico","rime_deepy_half.ico")) {
  $p = Join-Path $userDir $n
  if (Test-Path $p) { Remove-Item $p -Force; Write-Step ("删 " + $n) }
}
foreach ($n in @("color_scheme_dusk_light.png","color_scheme_dusk_dark.png")) {
  $p = Join-Path (Join-Path $userDir "preview") $n
  if (Test-Path $p) { Remove-Item $p -Force; Write-Step ("删 preview\" + $n) }
}

# ---------- 4. 重新部署 ----------
$root = Find-WeaselRoot $WeaselRoot
if ($root) {
  Write-Step "重新部署……"
  $ud = Start-Process (Join-Path $root "WeaselDeployer.exe") -ArgumentList "/deploy" -PassThru
  [void]$ud.WaitForExit(45000)
  Start-Sleep -Seconds 1
  Get-Process WeaselServer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Milliseconds 400
  $spid = Start-Detached (Join-Path $root "WeaselServer.exe") $root
  Write-Step ("WeaselServer 已重启 pid=" + $spid)
} else {
  Write-Host "  找不到小狼毫目录，请手工跑一次 WeaselDeployer.exe /deploy。" -ForegroundColor Yellow
}

# ---------- 5. 刷新托盘图标 ----------
# 托盘的输入指示器图标被 explorer 缓存在自己进程里，与文件名、内容都无关，只能重启 explorer 刷新。
if ($NoRefresh) {
  Write-Host "  已跳过 explorer 重启。托盘图标不会立刻变，注销重登或重启电脑后生效。" -ForegroundColor Yellow
} else {
  Write-Step "正在重启 explorer 刷新托盘图标（任务栏闪约 3 秒）"
  Get-Process explorer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 2
  if (-not (Get-Process explorer -ErrorAction SilentlyContinue)) { Start-Process explorer.exe }
  $expOk = $false
  for ($i = 0; $i -lt 40; $i++) {
    Start-Sleep -Milliseconds 250
    if (Get-Process explorer -ErrorAction SilentlyContinue) { $expOk = $true; break }
  }
  if ($expOk) { Write-Step "explorer 已恢复，托盘图标已重读" }
  else { Write-Host "  explorer 没在 10 秒内回来，请手动运行 explorer.exe" -ForegroundColor Yellow }
}

Write-Host "----------------------------------------"
Write-Host "卸载完成，已回到装皮肤之前的样子。" -ForegroundColor Green
Write-Host "托盘图标若仍不出现：右键开始菜单 > 运行 > 输入 WeaselServer.exe 手动起一次。" -ForegroundColor DarkGray
