<#
  暮色 dusk —— 小狼毫界面皮肤包 安装脚本
  用法：
    powershell -ExecutionPolicy Bypass -File install.ps1
    powershell -ExecutionPolicy Bypass -File install.ps1 -WithMascot
    powershell -ExecutionPolicy Bypass -File install.ps1 -WithMascot -SchemaIcon deepy
  参数：
    -WithMascot    同时安装候选框吉祥物（会把 display_tray_icon 改成 false）
    -SchemaIcon    输入指示器（托盘里那个中/英/全角/半角小图标）用哪套：
                   duo   = 中文态蓝鲸 deepy、英文态橙蟹 clawd（默认）
                   dusk  = 紫色渐变 + 白猫头
                   clawd = 白卡 + 橙蟹，四态全用 clawd
                   deepy = 白卡 + 蓝鲸，四态全用 deepy
                   native = 不写覆盖，方案回到 rime_ice 自带默认图标
                   none  = 保留现有方案图标不动
                   省略时 = duo：中文态 deepy、英文态 clawd（推荐）
    -DuskSchemaIcons  已保留，等价于 -SchemaIcon dusk
    -WeaselRoot    手填小狼毫安装目录，省略则自动读注册表
    -NoRefresh     装完不重启 explorer（托盘图标要注销重登或重启电脑后才变）
#>
[CmdletBinding()]
param(
  [switch]$WithMascot,
  [switch]$DuskSchemaIcons,
  [ValidateSet("duo","dusk","clawd","deepy","native","none")]
  [string]$SchemaIcon = "",
  [string]$WeaselRoot = "",
  [switch]$NoRefresh
)

$ErrorActionPreference = "Stop"
$here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$userDir = Join-Path $env:APPDATA "Rime"
$stamp   = Get-Date -Format "yyyyMMdd-HHmmss"

function Write-Step($msg) { Write-Host ("  [dusk] " + $msg) -ForegroundColor Cyan }

# 用 WMI 起进程，而不是 Start-Process。
# 原因：Start-Process 起的子进程会挂在调用者的进程树上，从终端/编辑器里跑脚本时，
# 一关掉那个终端，吉祥物和 WeaselServer 会跟着被一起带走（实测过）。
# WMI 创建的进程由 WmiPrvSE 代管，脱离调用者，关终端不受影响。
function Start-Detached {
  param([string]$Exe, [string]$WorkDir)
  $res = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = ('"' + $Exe + '"'); CurrentDirectory = $WorkDir }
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

Write-Host ""
Write-Host "暮色 dusk · 小狼毫皮肤包" -ForegroundColor Magenta
Write-Host "----------------------------------------"

# ---------- 1. 定位 ----------
$root = Find-WeaselRoot $WeaselRoot
if (-not $root) {
  Write-Host "找不到小狼毫安装目录。" -ForegroundColor Red
  Write-Host "请先装小狼毫，或用 -WeaselRoot 指定，例如：" -ForegroundColor Yellow
  Write-Host '  .\install.ps1 -WeaselRoot "<WEASEL_DIR>"' -ForegroundColor Yellow
  exit 1
}
Write-Step ("小狼毫目录: " + $root)

if (-not (Test-Path $userDir)) {
  New-Item -ItemType Directory -Path $userDir | Out-Null
  Write-Step ("新建用户目录: " + $userDir)
} else {
  Write-Step ("用户目录: " + $userDir)
}

# ---------- 2. 备份 ----------
$backupDir = Join-Path $userDir ("dusk-backup-" + $stamp)
$targets = @("weasel.custom.yaml", "rime_ice.custom.yaml")
$needBackup = $false
foreach ($t in $targets) {
  if (Test-Path (Join-Path $userDir $t)) { $needBackup = $true }
}
if ($needBackup) {
  New-Item -ItemType Directory -Path $backupDir | Out-Null
  foreach ($t in $targets) {
    $src = Join-Path $userDir $t
    if (Test-Path $src) {
      Copy-Item $src (Join-Path $backupDir $t) -Force
      Write-Step ("已备份 " + $t)
    }
  }
  Write-Step ("备份放在 " + $backupDir)
} else {
  Write-Step "没有旧配置需要备份（全新安装）"
}

# ---------- 3. 界面配置 ----------
$srcYaml = Join-Path $here "skin\weasel.custom.yaml"
if (-not (Test-Path $srcYaml)) { throw ("包里缺少 " + $srcYaml) }
$yamlText = Get-Content $srcYaml -Raw -Encoding UTF8

if ($WithMascot) {
  $yamlText = $yamlText -replace "display_tray_icon: true", "display_tray_icon: false"
  Write-Step "已把 display_tray_icon 改为 false（小狼毫原生托盘图标移除，右键入口交给吉祥物）"
}
$dstYaml = Join-Path $userDir "weasel.custom.yaml"
[System.IO.File]::WriteAllText($dstYaml, $yamlText, (New-Object System.Text.UTF8Encoding $false))
Write-Step ("已写入 " + $dstYaml)
# ---------- 4. 四态图标 ----------
# 四个槽位各拷一份、**保留素材自己的文件名**（rime_deepy*.ico / rime_clawd*.ico）。
# 为什么不再压成固定名 rime_mascot*.ico：explorer 的图标缓存按**文件名**索引，
# 把蓝鲸内容写成 rime_mascot.ico 之后换形象，托盘会一直显示旧图（实测过）；
# 换文件名则同一个 explorer 重启动作立刻生效。另注：部署本身不会让托盘刷新，
# 必须重启 explorer 才看得见变化。
# 每个模式给出四个槽位的源文件（相对包根）。
# duo = 中文态 deepy 蓝鲸、英文态 clawd 橙蟹，全角/半角跟中文态走。
# 注意 ascii 槽位用彩色 ico（rime_clawd.ico），不用灰度版 rime_clawd_ascii.ico ——
# 灰度版是配色规范里的 ascii 变体，而这里要的是「英文态换成这只吉祥物」。
$iconPlans = @{
  "duo" = @{
    icon  = "skin\icons\mascot\deepy\rime_deepy.ico"
    ascii = "skin\icons\mascot\clawd\rime_clawd.ico"
    full  = "skin\icons\mascot\deepy\rime_deepy_full.ico"
    half  = "skin\icons\mascot\deepy\rime_deepy_half.ico"
  }
  "dusk" = @{
    icon  = "skin\icons\dusk\rime_dusk.ico"
    ascii = "skin\icons\dusk\rime_dusk_ascii.ico"
    full  = "skin\icons\dusk\rime_dusk_full.ico"
    half  = "skin\icons\dusk\rime_dusk_half.ico"
  }
  "clawd" = @{
    icon  = "skin\icons\mascot\clawd\rime_clawd.ico"
    ascii = "skin\icons\mascot\clawd\rime_clawd_ascii.ico"
    full  = "skin\icons\mascot\clawd\rime_clawd_full.ico"
    half  = "skin\icons\mascot\clawd\rime_clawd_half.ico"
  }
  "deepy" = @{
    icon  = "skin\icons\mascot\deepy\rime_deepy.ico"
    ascii = "skin\icons\mascot\deepy\rime_deepy_ascii.ico"
    full  = "skin\icons\mascot\deepy\rime_deepy_full.ico"
    half  = "skin\icons\mascot\deepy\rime_deepy_half.ico"
  }
}

if (-not $SchemaIcon) {
  if ($DuskSchemaIcons) {
    $SchemaIcon = "dusk"
  } else {
    # 默认：中文态 deepy、英文态 clawd。
    # 想换别的就显式传 -SchemaIcon dusk / clawd / deepy / native / none。
    $SchemaIcon = "duo"
  }
}

if ($SchemaIcon -eq "native") {
  Write-Step "按 -SchemaIcon native，不拷图标；方案图标回到 rime_ice 默认"
} elseif ($SchemaIcon -ne "none") {
  $plan = $iconPlans[$SchemaIcon]
  if (-not $plan) { throw ("未知的图标集: " + $SchemaIcon) }
  # 一律用素材自己的文件名（rime_deepy*.ico / rime_clawd*.ico），不压成固定名：
  # explorer 的图标缓存按文件名区分，同名换内容它不认，换文件名才立刻生效。
  $slots = @("icon", "ascii", "full", "half")
  foreach ($k in $slots) {
    $srcIco = Join-Path $here $plan[$k]
    if (-not (Test-Path $srcIco)) { throw ("缺少素材 " + $srcIco) }
    Copy-Item $srcIco $userDir -Force
  }
  Write-Step ("已装四态图标: " + $SchemaIcon + "（中文/英文/全角/半角）")
} else {
  Write-Step "按 -SchemaIcon none，保留现有方案图标不动"
}

# ---------- 5. 配色预览图 ----------
$prevSrc = Join-Path $here "skin\preview"
if (Test-Path $prevSrc) {
  $prevDst = Join-Path $userDir "preview"
  if (-not (Test-Path $prevDst)) { New-Item -ItemType Directory -Path $prevDst | Out-Null }
  Copy-Item (Join-Path $prevSrc "*.png") $prevDst -Force
  Write-Step "已复制配色预览图（输入法设定里能看到）"
}

# ---------- 6. 方案图标指向固定名 ----------
if ($SchemaIcon -eq "native") {
  # 删掉整个 rime_ice.custom.yaml，方案回到自带默认图标（= 从未设过覆盖）
  $p = Join-Path $userDir "rime_ice.custom.yaml"
  if (Test-Path $p) {
    Copy-Item $p ($p + ".bak-" + $stamp) -Force
    Remove-Item $p -Force
    Write-Step ("已删除 " + $p + "（方案图标回到默认，旧内容已备份）")
  } else {
    Write-Step "rime_ice.custom.yaml 本来就不存在，方案图标已是默认"
  }
} elseif ($SchemaIcon -ne "none") {
  $lines = @("patch:")
  $slots = @(@("icon","schema/icon"), @("ascii","schema/ascii_icon"), @("full","schema/full_icon"), @("half","schema/half_icon"))
  foreach ($s in $slots) {
    $leaf = Split-Path -Leaf $plan[$s[0]]
    $lines += ('  "' + $s[1] + '": ' + $leaf)
  }
  $p = Join-Path $userDir "rime_ice.custom.yaml"
  if (Test-Path $p) { Copy-Item $p ($p + ".bak-" + $stamp) -Force }
  [System.IO.File]::WriteAllText($p, (($lines -join [Environment]::NewLine) + [Environment]::NewLine), (New-Object System.Text.UTF8Encoding $false))
  Write-Step ("已把 rime_ice 方案图标写成: " + (($lines | Select-Object -Skip 1) -join " / "))
}
# ---------- 7. 吉祥物（可选） ----------
if ($WithMascot) {
  $mascotSrc = Join-Path $here "mascot"
  if (-not (Test-Path (Join-Path $mascotSrc "RimeMascot.exe"))) { throw "包里缺少 mascot\RimeMascot.exe" }
  $mascotDst = Join-Path $env:LOCALAPPDATA "RimeDuskMascot"

  # 老版本装在别处的，先清掉，避免两个吉祥物同时在托盘
  $oldLnk = Join-Path ([Environment]::GetFolderPath("Startup")) "RimeMascot.lnk"
  if (Test-Path $oldLnk) { Remove-Item $oldLnk -Force; Write-Step "清理旧开机项: RimeMascot.lnk" }
  $staleDir = Join-Path $env:LOCALAPPDATA "RimeMascot"
  if (Test-Path $staleDir) {
    Get-Process RimeMascot -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    Remove-Item $staleDir -Recurse -Force -ErrorAction SilentlyContinue
    Write-Step ("清理旧位置: " + $staleDir)
  }

  if (Test-Path $mascotDst) {
    if (-not (Test-Path $backupDir)) { New-Item -ItemType Directory -Path $backupDir -Force | Out-Null }
    Copy-Item (Join-Path $mascotDst "config.ini") (Join-Path $backupDir "mascot-config.ini") -Force -ErrorAction SilentlyContinue
    Get-Process RimeMascot -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Milliseconds 400
    Remove-Item $mascotDst -Recurse -Force
  }
  New-Item -ItemType Directory -Path $mascotDst -Force | Out-Null
  Copy-Item (Join-Path $mascotSrc "*") $mascotDst -Recurse -Force
  Write-Step ("吉祥物已装到 " + $mascotDst)

  # 让吉祥物形象与这次选的图标集保持一致（-SchemaIcon 为 none 时不改，保留包内默认）
  if ($SchemaIcon -eq "clawd" -or $SchemaIcon -eq "deepy") {
    $cfgOut = Join-Path $mascotDst "config.ini"
    $cfgTxt = Get-Content $cfgOut -Raw -Encoding UTF8
    if ($cfgTxt -match "(?m)^\s*mascot\s*=") {
      $cfgTxt = [System.Text.RegularExpressions.Regex]::Replace($cfgTxt, "(?m)^\s*mascot\s*=.*$", ("mascot=" + $SchemaIcon))
    } else {
      $cfgTxt = ("mascot=" + $SchemaIcon + [Environment]::NewLine) + $cfgTxt
    }
    [System.IO.File]::WriteAllText($cfgOut, $cfgTxt, (New-Object System.Text.UTF8Encoding $false))
    Write-Step ("吉祥物形象同步为 " + $SchemaIcon)
  }

  Get-Process RimeMascot -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
  $mpid = Start-Detached (Join-Path $mascotDst "RimeMascot.exe") $mascotDst
  Write-Step ("吉祥物已启动 pid=" + $mpid + "（已脱离本窗口，关终端不会退出）")

  $lnk = Join-Path ([Environment]::GetFolderPath("Startup")) "Rime 吉祥物.lnk"
  $ws = New-Object -ComObject WScript.Shell
  $sc = $ws.CreateShortcut($lnk)
  $sc.TargetPath = Join-Path $mascotDst "RimeMascot.exe"
  $sc.WorkingDirectory = $mascotDst
  $sc.Description = "小狼毫候选框吉祥物"
  $sc.Save()
  Write-Step ("已加开机自启: " + $lnk)
}

# ---------- 8. 部署 ----------
Write-Step "调用 WeaselDeployer 部署……"
$deployer = Join-Path $root "WeaselDeployer.exe"
# WeaselDeployer 是 GUI 程序，用 -Wait 会被子进程句柄卡住；显式 WaitForExit + 超时
$dp = Start-Process $deployer -ArgumentList "/deploy" -PassThru
$done = $dp.WaitForExit(45000)
if (-not $done) { Write-Host "  部署超时 45 秒，仍在跑，继续往下走。" -ForegroundColor Yellow }
Start-Sleep -Seconds 2

# 校验部署产物
$built = Join-Path $userDir "build\weasel.yaml"
if (Test-Path $built) {
  $txt = Get-Content $built -Raw -Encoding UTF8
  if ($txt -match "dusk_light" -and $txt -match "dusk_dark") {
    Write-Step "部署成功：build\weasel.yaml 里已出现 dusk_light / dusk_dark"
  } else {
    Write-Host "  部署产物里没找到配色名，可能部署失败，请手工检查。" -ForegroundColor Yellow
  }
} else {
  Write-Host "  没找到 build\weasel.yaml，小狼毫可能还没成功初始化。" -ForegroundColor Yellow
}

if ($SchemaIcon -ne "none" -and $SchemaIcon -ne "native") {
  $builtSchema = Join-Path $userDir "build\rime_ice.schema.yaml"
  if (Test-Path $builtSchema) {
    $bs = Get-Content $builtSchema -Raw -Encoding UTF8
    $miss = @()
    foreach ($k in @("icon","ascii","full","half")) {
      $leaf = Split-Path -Leaf $plan[$k]
      if ($bs -notmatch [regex]::Escape($leaf)) { $miss += $leaf }
    }
    if ($miss.Count -eq 0) {
      Write-Step ("部署成功：方案图标四态已指向 " + (Split-Path -Leaf $plan["icon"]) + " / " + (Split-Path -Leaf $plan["ascii"]) + " 等")
    } else {
      Write-Host ("  build\rime_ice.schema.yaml 里没找到: " + ($miss -join ", ") + "，图标可能没生效。") -ForegroundColor Yellow
    }
  }
}

# ---------- 9. 重启服务 ----------
$server = Join-Path $root "WeaselServer.exe"
Get-Process WeaselServer -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 500
if (Test-Path $server) {
  $spid = Start-Detached $server $root
  Write-Step ("WeaselServer 已重启 pid=" + $spid)
}

# ---------- 10. 刷新托盘图标 ----------
# 托盘的输入指示器图标被 explorer 缓存在自己进程里，缓存键与文件名、内容都无关。
# 实测：同名换内容 / 换新文件名 + 部署 + 重启 WeaselServer，托盘都不变；
# 杀掉 explorer 让它自己重启，图标立刻变。所以必须重启 explorer。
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
Write-Host "装好了。随便打个字看候选框。" -ForegroundColor Green
if ($WithMascot) {
  $mn = "clawd"
  $cfgChk = Join-Path $env:LOCALAPPDATA "RimeDuskMascot\config.ini"
  if (Test-Path $cfgChk) {
    $hit2 = Select-String -Path $cfgChk -Pattern "^\s*mascot\s*=\s*(\w+)" | Select-Object -First 1
    if ($hit2) { $mn = $hit2.Matches[0].Groups[1].Value }
  }
  Write-Host ("托盘里有吉祥物（" + $mn + "），右键它有小狼毫的全部设置入口。") -ForegroundColor Green
}
Write-Host "想换形象：.\set-mascot.ps1 -Mascot clawd 或 -Mascot deepy（同时改吉祥物与方案图标）" -ForegroundColor DarkGray
Write-Host ("想还原：.\uninstall.ps1    （备份在 " + $backupDir + "）") -ForegroundColor DarkGray
