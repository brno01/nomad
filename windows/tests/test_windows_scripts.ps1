# Static checks for every script under windows/ (no Windows needed).
# Runs in pwsh 7 (Linux or Windows) and in Windows PowerShell 5.1, which is what SetupComplete and the
# scheduled tasks use: pwsh -NoProfile -File windows/tests/test_windows_scripts.ps1
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) '..')).Path
$script:fail = 0; $script:n = 0
function ok($name, [bool]$cond) {
    $script:n++
    if ($cond) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fail++ }
}
function rel($f) { $f.FullName.Substring($root.Length).TrimStart('\', '/') }

$all = Get-ChildItem -Path $root -Recurse -File | Where-Object { $_.FullName -notmatch '[\\/]tests[\\/]' }
$ps = $all | Where-Object { $_.Extension -in '.ps1', '.psd1' }
ok 'found PowerShell scripts' ($ps.Count -ge 5)

foreach ($f in $ps) {
    $tokens = $null; $errors = $null
    [void][Management.Automation.Language.Parser]::ParseFile($f.FullName, [ref]$tokens, [ref]$errors)
    ok "parses: $(rel $f)" ($errors.Count -eq 0)
    # Windows PowerShell 5.1 reads a file without BOM as ANSI, which breaks accented text.
    $b = [IO.File]::ReadAllBytes($f.FullName)
    ok "UTF-8 BOM: $(rel $f)" ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF)
    # a second BOM is not skipped by the parser: it breaks the first statement
    ok "single BOM: $(rel $f)" (-not ($b.Length -ge 6 -and $b[3] -eq 0xEF -and $b[4] -eq 0xBB -and $b[5] -eq 0xBF))
}

foreach ($f in ($all | Where-Object { $_.Extension -eq '.psd1' })) {
    $data = Import-PowerShellDataFile $f.FullName
    ok "data file loads: $(rel $f)" ($null -ne $data)
}

# Public repository: no real addresses. Only the documentation ranges (RFC 5737) are allowed.
$ipv4 = '\b(?:\d{1,3}\.){3}\d{1,3}\b'
$doc = '^(192\.0\.2|198\.51\.100|203\.0\.113)\.'
foreach ($f in $all) {
    $text = [IO.File]::ReadAllText($f.FullName)
    $bad = @([regex]::Matches($text, $ipv4) | ForEach-Object Value | Where-Object { $_ -notmatch $doc } | Sort-Object -Unique)
    ok "no real IPv4 address: $(rel $f)" ($bad.Count -eq 0)
}

# One folder per feature under features/, copied whole to C:\features on the nomad. C:\Instalar is gone:
# only the one-off migration script may still name it.
foreach ($f in ($all | Where-Object { $_.FullName -notmatch '[\\/]migracao[\\/]' })) {
    $t = [IO.File]::ReadAllText($f.FullName)
    ok "no C:\Instalar left: $(rel $f)" ($t -cnotmatch 'C:\\Instalar|%W%\\Instalar')
}
ok 'every script lives in features/<feature>/ (or reinstalar/ for the WinPE one)' (@($ps | Where-Object { (rel $_) -notmatch '^features[\\/][^\\/]+[\\/]' -and $_.Name -ne 'config.example.psd1' }).Count -eq 0)
# Every script, cmd or xml that a script points at under C:\features\<feature>\ (or %W%\features in WinPE) must exist in the repo.
# Files only the nomad has are not versioned: the local config, the OOBE answer file, the OpenSSH MSI, the BCD backup,
# and the identities and state files the Wi-Fi portal script generates.
$onlyOnNomad = 'config.local.psd1', 'unattend-oobe.xml', 'OpenSSH-Win64.msi', 'BCD-antes-reinstalar', 'identidades.xml', 'estado.xml'
$refs = @{}
foreach ($f in $all) {
    $t = [IO.File]::ReadAllText($f.FullName)
    foreach ($m in [regex]::Matches($t, '(?:C:|%W%)\\features\\([\w-]+)\\([\w.-]+\.(?:ps1|cmd|xml|psd1|msi))')) {
        if ($m.Groups[2].Value -notin $onlyOnNomad) { $refs["features/$($m.Groups[1].Value)/$($m.Groups[2].Value)"] = $true }
    }
}
Write-Host "     ($($refs.Count) distinct C:\features references)"
ok 'found references to C:\features files' ($refs.Count -ge 6)
foreach ($r in ($refs.Keys | Sort-Object)) { ok "referenced file exists: $r" (Test-Path (Join-Path $root $r)) }

# Local files with real values must never be committed.
foreach ($name in 'config.local.psd1', 'unattend-oobe.xml') {
    ok "not versioned: $name" (-not ($all | Where-Object Name -eq $name))
}

# The firmware entry name written by reinstalar.cmd is what boot-pendrive.ps1 looks for.
$cmd = [IO.File]::ReadAllText((Join-Path $root 'reinstalar/reinstalar.cmd'))
$boot = [IO.File]::ReadAllText((Join-Path $root 'features/boot-pendrive/boot-pendrive.ps1'))
$label = [regex]::Match($cmd, 'description "([^"]+)"').Groups[1].Value
ok 'boot entry label set by reinstalar.cmd' ($label -ne '')
# boot-pendrive.ps1 holds the label as a regex, with the parentheses escaped.
ok 'boot-pendrive.ps1 matches that label' ($boot.Contains(($label -replace '([()])', '\$1')))

# Batch files keep CRLF in the working tree (.gitattributes), or cmd.exe misreads labels.
foreach ($f in ($all | Where-Object { $_.Extension -eq '.cmd' })) {
    $t = [IO.File]::ReadAllText($f.FullName)
    ok "CRLF: $(rel $f)" (($t -split "`n").Count -eq ($t -split "`r`n").Count)
}

# The firewall rule fails closed without the local config.
$pb = [IO.File]::ReadAllText((Join-Path $root 'features/primeiro-boot/primeiro-boot.ps1'))
ok 'primeiro-boot reads SshAllowFrom from the local config' ($pb -match 'config\.local\.psd1' -and $pb -match 'SshAllowFrom')
ok 'primeiro-boot opens SSH only inside the if' ($pb -match '(?s)if \(\$sshFrom\) \{\s*New-NetFirewallRule')

Write-Host "$($script:n - $script:fail)/$($script:n) passed"
if ($script:fail) { exit 1 }
