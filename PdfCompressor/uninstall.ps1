# 移除「壓縮 PDF」右鍵選單（不會移除 Ghostscript）
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
$key = 'Software\Classes\SystemFileAssociations\.pdf\shell\PdfCompress'

# 目前使用者
if (Test-Path "HKCU:\$key") { Remove-Item "HKCU:\$key" -Recurse -Force }
$userDir = Join-Path $env:LOCALAPPDATA 'PdfCompressor'
if (Test-Path -LiteralPath $userDir) { Remove-Item -LiteralPath $userDir -Recurse -Force }

# 全部使用者
$machineDir = Join-Path $env:ProgramFiles 'PdfCompressor'
if ((Test-Path "HKLM:\$key") -or (Test-Path -LiteralPath $machineDir)) {
    if ($isAdmin) {
        if (Test-Path "HKLM:\$key") { Remove-Item "HKLM:\$key" -Recurse -Force }
        if (Test-Path -LiteralPath $machineDir) { Remove-Item -LiteralPath $machineDir -Recurse -Force }
    } else {
        Write-Host ''
        Write-Host '這台電腦有「全部使用者」版本，需要「右鍵 uninstall.bat → 以系統管理員身分執行」才能移除。' -ForegroundColor Yellow
    }
}

Write-Host ''
Write-Host '已移除「壓縮 PDF」右鍵選單。' -ForegroundColor Green
Write-Host 'Ghostscript 若不再需要，可到「設定 → 應用程式」自行解除安裝。'
Write-Host ''
