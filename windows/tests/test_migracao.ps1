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

# ---------- path rewriting for scheduled tasks ----------
. $script -SoFuncoes
ok 'task path: repo script -> its feature folder' ((Get-TextoNovo '-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File C:\Instalar\programas.ps1') -eq '-NoProfile -ExecutionPolicy Bypass -WindowStyle Minimized -File C:\features\programas\programas.ps1')
ok 'task path: case-insensitive, quoted' ((Get-TextoNovo '-File "c:\instalar\WU.ps1"') -eq '-File "C:\features\windows-update\wu.ps1"' -or (Get-TextoNovo '-File "c:\instalar\wu.ps1"') -eq '-File "C:\features\windows-update\wu.ps1"')
ok 'task path: a personal script goes where the migration puts it (_antigo)' ((Get-TextoNovo 'C:\Instalar\acao.ps1 -x') -eq 'C:\features\_antigo\acao.ps1 -x')
ok 'task path: a log or mark goes to its feature folder' ((Get-TextoNovo 'C:\Instalar\drivers-dell.ok') -eq 'C:\features\drivers-dell\drivers-dell.ok')
ok 'task path: text without C:\Instalar is untouched' ((Get-TextoNovo '-File D:\x\y.ps1') -eq '-File D:\x\y.ps1')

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
    foreach ($f in 'acao.ps1', 'bw-est.ps1', 'gravity.reg', 'restaurar.log') { Set-Content (Join-Path $old $f) "pessoal:$f" }
    Set-Content (Join-Path $old 'drivers-dell.ps1') "x`n& powershell.exe -File 'C:\Users\Public\energia.ps1'`nSet-Content `$marca 1"

    $rc = Run
    ok 'first run succeeds and C:\Instalar is gone' ($rc -eq 0 -and -not (Test-Path $old) -and (Test-Path $new))
    ok 'logs and marks moved into the feature folder' ((Get-Content (P 'windows-update/wu.log')) -eq 'dado:wu.log' -and (Test-Path (P 'programas/programas.log')) -and (Test-Path (P 'boot-pendrive/boot-pendrive.log')) -and (Test-Path (P 'primeiro-boot/primeiro-boot.log')) -and (Test-Path (P 'primeiro-boot/openssh-msi.log')) -and (Test-Path (P 'drivers-dell/drivers-dell.ok')) -and (Test-Path (P 'drivers-dell/drivers-dell.log')) -and (Test-Path (P 'wifi-portal/wifi-portal.log')))
    ok 'local files follow their feature (msi, OOBE answer file, BCD backup, identities renamed)' ((Test-Path (P 'primeiro-boot/OpenSSH-Win64.msi')) -and (Get-Content (P 'primeiro-boot/unattend-oobe.xml')) -eq '<unattend>local</unattend>' -and (Test-Path (P 'primeiro-boot/BCD-antes-reinstalar')) -and (Get-Content (P 'wifi-portal/identidades.xml')) -eq 'ids')
    ok 'config.local.psd1 stays at the root, untouched' ((Get-Content (P 'config.local.psd1')) -eq '@{ SshAllowFrom = "192.0.2.10" }')
    ok 'personal scripts and files are kept in _antigo, untouched' ((Get-Content (P '_antigo/acao.ps1')) -eq 'pessoal:acao.ps1' -and (Test-Path (P '_antigo/bw-est.ps1')) -and (Test-Path (P '_antigo/gravity.reg')) -and (Test-Path (P '_antigo/restaurar.log')))
    ok 'old loose scripts are kept in _antigo, nothing is deleted' ((Get-Content (P '_antigo/boot-pendrive.ps1')) -eq 'script antigo' -and (Test-Path (P '_antigo/drivers-dell.ps1')))
    ok 'new scripts copied from the repository, one folder per feature' ((Test-Path (P 'boot-pendrive/boot-pendrive.ps1')) -and (Test-Path (P 'wifi-portal/wifi-portal.ps1')) -and (Test-Path (P 'primeiro-boot/SetupComplete.cmd')) -and (Test-Path (P 'config.example.psd1')))
    ok 'the old energia.ps1 hook is re-applied to the new drivers-dell.ps1, before the marker' ((Get-Content (P 'drivers-dell/drivers-dell.ps1') -Raw) -match "(?s)energia\.ps1'\s+Set-Content \`$marca")
    ok 'migration script itself is not copied over a local file name' (-not (Test-Path (P 'migracao/config.local.psd1')))

    $snap = (Get-ChildItem $new -Recurse -File | ForEach-Object { "$($_.FullName.Substring($new.Length)):$($_.Length)" } | Sort-Object) -join '|'
    $rc = Run
    $snap2 = (Get-ChildItem $new -Recurse -File | ForEach-Object { "$($_.FullName.Substring($new.Length)):$($_.Length)" } | Sort-Object) -join '|'
    ok 'second run is a no-op (idempotent)' ($rc -eq 0 -and $snap -eq $snap2)

    # interrupted migration: both folders exist, some files already moved. It must merge, never refuse or lose data.
    New-Item -ItemType Directory -Path $old | Out-Null
    Set-Content (Join-Path $old 'wu.log') 'log mais novo'                  # already migrated once: do not overwrite
    Set-Content (Join-Path $old 'programas.log') 'programas novo'           # also already there
    Set-Content (Join-Path $old 'nova-coisa.txt') 'sobra'
    Set-Content (Join-Path $new 'solto-na-raiz.txt') 'largado por uma tentativa anterior'
    $rc = Run
    ok 'both folders present: merges instead of refusing' ($rc -eq 0 -and -not (Test-Path $old))
    ok 'merge never overwrites: the file already in place stays, the newcomer is kept in _antigo' ((Get-Content (P 'windows-update/wu.log')) -eq 'dado:wu.log' -and @(Get-ChildItem (P '_antigo') -Filter 'wu.log*').Count -eq 1)
    ok 'merge sweeps stray files left at the root of C:\features, keeps config and feature folders' ((Test-Path (P '_antigo/solto-na-raiz.txt')) -and (Test-Path (P '_antigo/nova-coisa.txt')) -and (Test-Path (P 'config.local.psd1')) -and (Test-Path (P 'wifi-portal/wifi-portal.ps1')))

    # only C:\features left (already migrated) and nothing to do
    $rc = Run
    ok 'already migrated: runs clean' ($rc -eq 0)
    Remove-Item -Recurse -Force $new
    $rc = Run
    ok 'neither folder exists: fails with a message' ($rc -ne 0 -and ((Get-Content (Join-Path $T 'out') -Raw) -match 'Nao existe'))
} finally {
    Remove-Item -Recurse -Force $T -ErrorAction SilentlyContinue
}
Write-Host "$($script:n - $script:fail)/$($script:n) passed"
if ($script:fail) { exit 1 }
