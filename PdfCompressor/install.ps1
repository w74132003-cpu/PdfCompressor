# 安裝「壓縮 PDF」右鍵選單
#  ‧ 以系統管理員身分執行 → 安裝給這台電腦所有使用者，程式放在 Program Files（一般使用者無法竄改）【建議】
#  ‧ 一般身分執行         → 只安裝給目前使用者
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'gs-common.ps1')

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)

Write-Host ''
Write-Host '=== 安裝「壓縮 PDF」右鍵選單 ===' -ForegroundColor Cyan
Write-Host ''
if ($isAdmin) {
    Write-Host '模式：全部使用者（系統管理員）' -ForegroundColor Green
} else {
    Write-Host '模式：只安裝給目前使用者' -ForegroundColor Yellow
    Write-Host '  建議改用「右鍵 install.bat → 以系統管理員身分執行」，程式會放在受保護的位置，安全性較高。'
}
Write-Host ''

# 1. 檢查 Ghostscript：位置、數位簽章、版本
$gs = Get-TrustedGhostscript
if ($gs.Error -and $gs.Error -notin 'NotFound', 'Outdated') {
    Write-Host "Ghostscript 未通過安全檢查：$($gs.Error)" -ForegroundColor Red
    Write-Host "  $($gs.Path)"
    Write-Host '為了安全，安裝已中止。請先移除這份 Ghostscript，再從官方來源重新安裝。' -ForegroundColor Red
    exit 1
}
if ($gs.Error -in 'NotFound', 'Outdated') {
    if ($gs.Error -eq 'NotFound') {
        Write-Host '找不到 Ghostscript（PDF 壓縮引擎，免費開源）。' -ForegroundColor Yellow
    } else {
        Write-Host "Ghostscript 版本過舊（$($gs.Version)），舊版有已知安全漏洞，需要更新。" -ForegroundColor Yellow
    }
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget -and (Read-Host '要現在透過 winget（微軟官方套件管理）安裝最新版嗎？(Y/N)') -match '^[Yy]') {
        Write-Host '正在安裝，若跳出「使用者帳戶控制」視窗請按「是」…'
        if ($gs.Error -eq 'Outdated') {
            & winget upgrade --id ArtifexSoftware.GhostScript -e --accept-source-agreements --accept-package-agreements
        } else {
            & winget install --id ArtifexSoftware.GhostScript -e --scope machine --accept-source-agreements --accept-package-agreements
        }
        $gs = Get-TrustedGhostscript
    }
    if ($gs.Error) {
        Write-Host ''
        Write-Host '請從官方網站下載安裝最新的 Ghostscript（64 位元 Windows 版），裝好後再執行一次 install.bat：' -ForegroundColor Yellow
        Write-Host '  https://ghostscript.com/releases/gsdnld.html'
        Write-Host '右鍵選單仍會先裝好，但在 Ghostscript 安裝或更新前不會執行壓縮。'
    }
}
if (-not $gs.Error) { Write-Host "Ghostscript $($gs.Version)：通過安全檢查" -ForegroundColor Green }

# 2. 複製程式
if ($isAdmin) {
    $dest = Join-Path $env:ProgramFiles 'PdfCompressor'
    $base = 'HKLM:\Software\Classes\SystemFileAssociations\.pdf\shell\PdfCompress'
} else {
    $dest = Join-Path $env:LOCALAPPDATA 'PdfCompressor'
    $base = 'HKCU:\Software\Classes\SystemFileAssociations\.pdf\shell\PdfCompress'
}
New-Item -ItemType Directory -Path $dest -Force | Out-Null
foreach ($f in 'compress-pdf.ps1', 'gs-common.ps1') {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $f) -Destination $dest -Force
}
# 舊版留下的設定檔（已不再使用）
Remove-Item -LiteralPath (Join-Path $dest 'gs-path.txt') -Force -ErrorAction SilentlyContinue
$script = Join-Path $dest 'compress-pdf.ps1'

# 3. 寫入右鍵選單（以完整路徑呼叫系統內建的 PowerShell）
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
if (Test-Path $base) { Remove-Item $base -Recurse -Force }
New-Item -Path $base -Force | Out-Null
Set-ItemProperty -Path $base -Name 'MUIVerb' -Value '壓縮 PDF'
Set-ItemProperty -Path $base -Name 'SubCommands' -Value ''

$items = @(
    @{ Key = '1_standard'; Label = '標準壓縮（建議）';             Quality = 'ebook'   },
    @{ Key = '2_strong';   Label = '強力壓縮（檔案最小，圖片較糊）'; Quality = 'screen'  },
    @{ Key = '3_light';    Label = '輕度壓縮（保留畫質，適合列印）'; Quality = 'printer' }
)
foreach ($i in $items) {
    $k = "$base\shell\$($i.Key)"
    New-Item -Path $k -Force | Out-Null
    Set-ItemProperty -Path $k -Name 'MUIVerb' -Value $i.Label
    $cmd = "`"$ps`" -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`" -Quality $($i.Quality) -Path `"%1`""
    New-Item -Path "$k\command" -Value $cmd -Force | Out-Null
}

Write-Host ''
Write-Host "安裝完成！程式位置：$dest" -ForegroundColor Green
Write-Host '對任何 PDF 按右鍵 → 「壓縮 PDF」即可。'
Write-Host 'Windows 11 請先點「顯示更多選項」（或按住 Shift 再按右鍵）。'
Write-Host '壓縮後的檔案會存在原檔同一個資料夾，檔名為「原檔名_壓縮.pdf」。'
Write-Host ''
