# Tests for windows/features/migracao/migrar-instalar.ps1 on temporary folders (no Windows, no scheduled tasks).
# Runs in pwsh 7 (Linux or Windows): pwsh -NoProfile -File windows/tests/test_migracao.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = (Resolve-Path (Join-Path $here '..' 'features' 'migracao' 'migrar-instalar.ps1')).Path
$T = Join-Path ([IO.Path]::GetTempPath()) ("migra-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $T | Out-Null
$script:fail = 0; $script:n = 0
function ok($name, [bool]$cond) {
    $script:n++
    if ($cond) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fail++ }
}
$pw = (Get-Process -Id $PID).Path
$old = Join-Path $T 'Instalar'; $new = Join-Path $T 'features'
function Run { & $pw -NoProfile -File $script -Antiga $old -Nova $new -SemTarefas *> (Join-Path $T 'out'); return $LASTEXITCODE }
function P([string]$rel) { Join-Path $new ($rel.Replace('/', [IO.Path]::DirectorySeparatorChar)) }

try {
    # an old, loose C:\Instalar as the nomad has it today
    New-Item -ItemType Directory -Path $old | Out-Null
    foreach ($f in 'wu.log', 'programas.log', 'boot-pendrive.log', 'primeiro-boot.log', 'openssh-msi.log', 'drivers-dell.ok', 'drivers-dell.log', 'wifi-portal.log', 'OpenSSH-Win64.msi', 'BCD-antes-reinstalar') {
        Set-Content (Join-Path $old $f) "dado:$f"
    }
    Set-Content (Join-Path $old 'config.local.psd1') '@{ SshAllowFrom = "192.0.2.10" }'
    Set-Content (Join-Path $old 'unattend-oobe.xml') '<unattend>local</unattend>'
    Set-Content (Join-Path $old 'wifi-portal-identidades.xml') 'ids'
    Set-Content (Join-Path $old 'boot-pendrive.ps1') 'script antigo'
    Set-Content (Join-Path $old 'drivers-dell.ps1') "x`n& powershell.exe -File 'C:\Users\Public\energia.ps1'`nSet-Content `$marca 1"

    $rc = Run
    ok 'first run succeeds and C:\Instalar is gone' ($rc -eq 0 -and -not (Test-Path $old) -and (Test-Path $new))
    ok 'logs and marks moved into the feature folder' ((Get-Content (P 'windows-update/wu.log')) -eq 'dado:wu.log' -and (Test-Path (P 'programas/programas.log')) -and (Test-Path (P 'boot-pendrive/boot-pendrive.log')) -and (Test-Path (P 'primeiro-boot/primeiro-boot.log')) -and (Test-Path (P 'primeiro-boot/openssh-msi.log')) -and (Test-Path (P 'drivers-dell/drivers-dell.ok')) -and (Test-Path (P 'drivers-dell/drivers-dell.log')) -and (Test-Path (P 'wifi-portal/wifi-portal.log')))
    ok 'local files follow their feature (msi, OOBE answer file, BCD backup, identities renamed)' ((Test-Path (P 'primeiro-boot/OpenSSH-Win64.msi')) -and (Get-Content (P 'primeiro-boot/unattend-oobe.xml')) -eq '<unattend>local</unattend>' -and (Test-Path (P 'primeiro-boot/BCD-antes-reinstalar')) -and (Get-Content (P 'wifi-portal/identidades.xml')) -eq 'ids')
    ok 'config.local.psd1 stays at the root, untouched' ((Get-Content (P 'config.local.psd1')) -eq '@{ SshAllowFrom = "192.0.2.10" }')
    ok 'old loose scripts are kept in _antigo, nothing is deleted' ((Get-Content (P '_antigo/boot-pendrive.ps1')) -eq 'script antigo' -and (Test-Path (P '_antigo/drivers-dell.ps1')))
    ok 'new scripts copied from the repository, one folder per feature' ((Test-Path (P 'boot-pendrive/boot-pendrive.ps1')) -and (Test-Path (P 'wifi-portal/wifi-portal.ps1')) -and (Test-Path (P 'primeiro-boot/SetupComplete.cmd')) -and (Test-Path (P 'config.example.psd1')))
    ok 'the old energia.ps1 hook is re-applied to the new drivers-dell.ps1, before the marker' ((Get-Content (P 'drivers-dell/drivers-dell.ps1') -Raw) -match "(?s)energia\.ps1'\s+Set-Content \`$marca")
    ok 'migration script itself is not copied over a local file name' (-not (Test-Path (P 'migracao/config.local.psd1')))

    $snap = (Get-ChildItem $new -Recurse -File | ForEach-Object { "$($_.FullName.Substring($new.Length)):$($_.Length)" } | Sort-Object) -join '|'
    $rc = Run
    $snap2 = (Get-ChildItem $new -Recurse -File | ForEach-Object { "$($_.FullName.Substring($new.Length)):$($_.Length)" } | Sort-Object) -join '|'
    ok 'second run is a no-op (idempotent)' ($rc -eq 0 -and $snap -eq $snap2)

    # both folders at once: refuse, touch nothing
    New-Item -ItemType Directory -Path $old | Out-Null
    $rc = Run
    ok 'C:\Instalar and C:\features both present: refuses' ($rc -ne 0 -and (Test-Path $old) -and ((Get-Content (Join-Path $T 'out') -Raw) -match 'existem ao mesmo tempo'))
} finally {
    Remove-Item -Recurse -Force $T -ErrorAction SilentlyContinue
}
Write-Host "$($script:n - $script:fail)/$($script:n) passed"
if ($script:fail) { exit 1 }
