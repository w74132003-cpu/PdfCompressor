# PDF 壓縮（右鍵選單用）
# 由檔案總管右鍵選單呼叫：compress-pdf.ps1 -Quality ebook -Path "C:\...\檔案.pdf"
param(
    [Parameter(Mandatory = $true)][string]$Path,
    [ValidateSet('screen', 'ebook', 'printer')][string]$Quality = 'ebook'
)
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot 'gs-common.ps1')
Add-Type -AssemblyName System.Windows.Forms

$TimeoutMinutes = 10   # 超過就強制中止，避免惡意或異常檔案讓電腦卡住

function Show-Msg([string]$Text, [string]$Icon = 'Information') {
    [System.Windows.Forms.MessageBox]::Show($Text, 'PDF 壓縮', 'OK', $Icon) | Out-Null
}

function Format-Size([long]$Bytes) {
    if ($Bytes -ge 1MB) { return ('{0:N1} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

function Test-PdfHeader([string]$File) {
    $fs = [System.IO.File]::OpenRead($File)
    try {
        $buf = New-Object byte[] 1024
        $n = $fs.Read($buf, 0, $buf.Length)
        return ([System.Text.Encoding]::ASCII.GetString($buf, 0, $n)).Contains('%PDF-')
    }
    finally { $fs.Dispose() }
}

$tmp = $null
try {
    $src = Get-Item -LiteralPath $Path -ErrorAction Stop
    if ($src.PSIsContainer -or $src.Extension -ne '.pdf' -or -not (Test-PdfHeader $src.FullName)) {
        Show-Msg "這不是有效的 PDF 檔，已略過：`n$($src.Name)" 'Warning'
        exit 1
    }

    $gs = Get-TrustedGhostscript
    if ($gs.Error -eq 'NotFound') {
        Show-Msg "找不到 Ghostscript（壓縮引擎）。`n`n請重新執行「install.bat」，或請資訊組安裝 Ghostscript。" 'Error'; exit 1
    }
    elseif ($gs.Error -eq 'Outdated') {
        Show-Msg "Ghostscript 版本過舊（$($gs.Version)），舊版有已知安全漏洞，為了安全已停止壓縮。`n`n請更新到最新版：重新執行「install.bat」，或請資訊組更新。" 'Error'; exit 1
    }
    elseif ($gs.Error) {
        Show-Msg "Ghostscript 未通過安全檢查，已停止壓縮：`n$($gs.Error)`n`n$($gs.Path)`n`n請通知資訊組。" 'Error'; exit 1
    }

    # 輸出檔名：原檔名_壓縮.pdf，若已存在就加 (2)、(3)…（絕不覆蓋任何現有檔案）
    $dir  = $src.DirectoryName
    $base = [System.IO.Path]::GetFileNameWithoutExtension($src.Name)
    $dest = Join-Path $dir ($base + '_壓縮.pdf')
    $n = 2
    while (Test-Path -LiteralPath $dest) {
        $dest = Join-Path $dir ("{0}_壓縮({1}).pdf" -f $base, $n)
        $n++
    }

    # 在使用者個人的暫存資料夾作業（其他帳號無法讀取），檔名固定，
    # 原始檔名完全不會傳給 Ghostscript，避免檔名被當成參數或指令解讀。
    $tmp = Join-Path $env:TEMP ('pdfc_' + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $tmp -Force | Out-Null
    $in  = Join-Path $tmp 'in.pdf'
    $out = Join-Path $tmp 'out.pdf'
    Copy-Item -LiteralPath $src.FullName -Destination $in

    $gsArgs = @(
        '-dSAFER',                    # 沙箱模式：禁止 PDF 內容存取檔案或執行程式
        '-dNOPAUSE', '-dBATCH', '-dQUIET',
        '-sDEVICE=pdfwrite',
        '-dCompatibilityLevel=1.5',
        "-dPDFSETTINGS=/$Quality",
        '-dDetectDuplicateImages=true',
        '-dCompressFonts=true',
        "-sOutputFile=$out",
        $in
    ) | ForEach-Object { '"' + $_ + '"' }

    $p = Start-Process -FilePath $gs.Path -ArgumentList ($gsArgs -join ' ') -PassThru -WindowStyle Hidden `
        -RedirectStandardOutput (Join-Path $tmp 'stdout.txt') -RedirectStandardError (Join-Path $tmp 'stderr.txt')
    $null = $p.Handle   # 確保之後取得得到 ExitCode
    if (-not $p.WaitForExit($TimeoutMinutes * 60 * 1000)) {
        try { $p.Kill() } catch { }
        $p.WaitForExit(5000) | Out-Null
        Show-Msg "壓縮超過 $TimeoutMinutes 分鐘仍未完成，已中止：$($src.Name)" 'Warning'
        exit 1
    }

    if ($p.ExitCode -ne 0 -or -not (Test-Path -LiteralPath $out) -or (Get-Item -LiteralPath $out).Length -eq 0) {
        $detail = ((Get-Content -LiteralPath (Join-Path $tmp 'stderr.txt'), (Join-Path $tmp 'stdout.txt') -Raw -ErrorAction SilentlyContinue) -join "`n").Trim()
        if ($detail.Length -gt 400) { $detail = $detail.Substring(0, 400) + '…' }
        Show-Msg "壓縮失敗：$($src.Name)`n`n常見原因：檔案有密碼保護或已損毀。`n`n$detail" 'Error'
        exit 1
    }

    $old = $src.Length
    $new = (Get-Item -LiteralPath $out).Length
    if ($new -ge $old) {
        Show-Msg "「$($src.Name)」已經很精簡了，壓縮後沒有變小（$(Format-Size $old)），所以沒有產生新檔。"
        exit 0
    }

    Move-Item -LiteralPath $out -Destination $dest   # 目的地若已存在會失敗，不會覆蓋
    $pct = [math]::Round((1 - $new / $old) * 100)
    Show-Msg ("完成！`n`n{0}  →  {1}（減少 {2}%）`n`n已存成：{3}" -f (Format-Size $old), (Format-Size $new), $pct, (Split-Path $dest -Leaf))
}
catch {
    Show-Msg "發生錯誤：`n$($_.Exception.Message)" 'Error'
    exit 1
}
finally {
    # 不論成功失敗都刪除暫存副本，不留下文件內容
    if ($tmp -and (Test-Path -LiteralPath $tmp)) { Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue }
}
