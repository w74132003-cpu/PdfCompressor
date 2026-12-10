# 共用：尋找並驗證 Ghostscript
# 只接受安裝在 Program Files（一般使用者無法寫入）的版本，並檢查數位簽章與最低版本。

# 低於此版本拒絕執行（舊版 Ghostscript 有已公開的安全漏洞）。可視需要調高。
$script:MinGsVersion = [version]'10.06.0'

function Get-ProtectedRoots {
    @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ }
}

function Find-Ghostscript {
    foreach ($r in Get-ProtectedRoots) {
        $gsRoot = Join-Path $r 'gs'
        if (-not (Test-Path -LiteralPath $gsRoot)) { continue }
        $found = Get-ChildItem -LiteralPath $gsRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
            $v = $null
            if ([version]::TryParse(($_.Name -replace '^gs', ''), [ref]$v)) {
                foreach ($name in 'gswin64c.exe', 'gswin32c.exe') {
                    $exe = Join-Path $_.FullName "bin\$name"
                    if (Test-Path -LiteralPath $exe) { [pscustomobject]@{ Path = $exe; Version = $v }; break }
                }
            }
        } | Sort-Object Version -Descending | Select-Object -First 1
        if ($found) { return $found }
    }
    return $null
}

# 回傳 @{ Path; Version; Error }，Error 為 $null 代表可安全使用
function Get-TrustedGhostscript {
    $gs = Find-Ghostscript
    if (-not $gs) { return @{ Path = $null; Version = $null; Error = 'NotFound' } }

    $sig = Get-AuthenticodeSignature -FilePath $gs.Path
    if ($sig.Status -eq 'Valid') {
        if ($sig.SignerCertificate.Subject -notmatch 'Artifex') {
            return @{ Path = $gs.Path; Version = $gs.Version; Error = "數位簽章者不是 Artifex（$($sig.SignerCertificate.Subject)）" }
        }
    }
    elseif ($sig.Status -ne 'NotSigned') {
        # 簽章被竄改、過期或不受信任
        return @{ Path = $gs.Path; Version = $gs.Version; Error = "數位簽章無效（$($sig.Status)）" }
    }

    if ($gs.Version -lt $script:MinGsVersion) {
        return @{ Path = $gs.Path; Version = $gs.Version; Error = 'Outdated' }
    }
    return @{ Path = $gs.Path; Version = $gs.Version; Error = $null }
}
