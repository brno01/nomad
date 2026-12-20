# Cerberus: UMA vez, no nomad ja instalado. Passa de C:\Instalar (tudo solto) para C:\features (uma pasta por funcionalidade).
#  1) renomeia C:\Instalar para C:\features;  2) leva logs, marcas e arquivos locais para a pasta da funcionalidade;
#  3) o que sobrar na raiz (scripts antigos) vai para C:\features\_antigo, nada e apagado;
#  4) copia os scripts novos do repositorio (config.local.psd1 e unattend-oobe.xml nunca sao sobrescritos);
#  5) aponta as tarefas cerberus-boot-pendrive e cerberus-drivers-dell para os caminhos novos e refaz o ajuste de energia.
# Rode como administrador, a partir do clone do repositorio. Idempotente.
param(
    [string]$Antiga = 'C:\Instalar',
    [string]$Nova = 'C:\features',
    [switch]$SemTarefas                                   # testes: nao mexe no Agendador de Tarefas
)
$ErrorActionPreference = 'Stop'

# arquivo antigo (raiz de C:\Instalar) -> destino novo, relativo a C:\features
$mapa = [ordered]@{
    'wu.log'                       = 'windows-update\wu.log'
    'programas.log'                = 'programas\programas.log'
    'boot-pendrive.log'            = 'boot-pendrive\boot-pendrive.log'
    'primeiro-boot.log'            = 'primeiro-boot\primeiro-boot.log'
    'openssh-msi.log'              = 'primeiro-boot\openssh-msi.log'
    'OpenSSH-Win64.msi'            = 'primeiro-boot\OpenSSH-Win64.msi'
    'unattend-oobe.xml'            = 'primeiro-boot\unattend-oobe.xml'
    'BCD-antes-reinstalar'         = 'primeiro-boot\BCD-antes-reinstalar'
    'drivers-dell.ok'              = 'drivers-dell\drivers-dell.ok'
    'drivers-dell.log'             = 'drivers-dell\drivers-dell.log'
    'wifi-portal.log'              = 'wifi-portal\wifi-portal.log'
    'wifi-portal-identidades.xml'  = 'wifi-portal\identidades.xml'
}
$ficamNaRaiz = 'config.local.psd1', 'config.example.psd1'
$locais = 'config.local.psd1', 'unattend-oobe.xml'        # arquivos so do nomad: a copia do repositorio nunca os sobrescreve

function Caminho([string]$base, [string]$rel) { Join-Path $base ($rel.Replace('\', [IO.Path]::DirectorySeparatorChar)) }

# 1) pasta
if (Test-Path $Antiga) {
    if (Test-Path $Nova) { throw "$Antiga e $Nova existem ao mesmo tempo: junte a mao antes de rodar." }
    Move-Item -LiteralPath $Antiga -Destination $Nova
    "renomeada: $Antiga -> $Nova"
}
if (-not (Test-Path $Nova)) { throw "Nao existe $Antiga nem $Nova." }

# 2) logs e marcas para a pasta da funcionalidade
foreach ($par in $mapa.GetEnumerator()) {
    $de = Join-Path $Nova $par.Key
    if (-not (Test-Path -LiteralPath $de)) { continue }
    $para = Caminho $Nova $par.Value
    New-Item -ItemType Directory -Force -Path (Split-Path $para) | Out-Null
    if (Test-Path -LiteralPath $para) { continue }
    Move-Item -LiteralPath $de -Destination $para
    "movido: $($par.Key) -> $($par.Value)"
}

# 3) o resto da raiz (scripts antigos soltos) vai para _antigo
$sobras = @(Get-ChildItem -LiteralPath $Nova -File | Where-Object { $_.Name -notin $ficamNaRaiz })
if ($sobras.Count -gt 0) {
    $arq = Caminho $Nova '_antigo'
    New-Item -ItemType Directory -Force -Path $arq | Out-Null
    foreach ($f in $sobras) { Move-Item -LiteralPath $f.FullName -Destination (Join-Path $arq $f.Name) -Force; "guardado em _antigo: $($f.Name)" }
}

# 4) scripts novos
$origem = (Resolve-Path (Split-Path $PSScriptRoot -Parent)).Path
if ($origem -ne (Resolve-Path $Nova).Path) {
    Get-ChildItem -LiteralPath $origem -Recurse -File | Where-Object { $_.Name -notin $locais } | ForEach-Object {
        $rel = $_.FullName.Substring($origem.Length).TrimStart('\', '/')
        $alvo = Join-Path $Nova $rel
        New-Item -ItemType Directory -Force -Path (Split-Path $alvo) | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $alvo -Force
    }
    "scripts novos copiados de $origem"
}

# 5) o ajuste de energia que o redundancia.ps1 tinha enfiado no drivers-dell.ps1 antigo
$velho = Caminho $Nova '_antigo\drivers-dell.ps1'
$novo = Caminho $Nova 'drivers-dell\drivers-dell.ps1'
if ((Test-Path $velho) -and (Test-Path $novo) -and (Select-String -Path $velho -Pattern 'energia.ps1' -Quiet) -and -not (Select-String -Path $novo -Pattern 'energia.ps1' -Quiet)) {
    (Get-Content $novo) -replace '^Set-Content \$marca', "& powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\Public\energia.ps1'`r`nSet-Content `$marca" | Set-Content $novo -Encoding UTF8
    'energia.ps1 religado no drivers-dell.ps1 novo'
}

# 6) tarefas
if (-not $SemTarefas) {
    foreach ($t in @(@('cerberus-boot-pendrive', "$Nova\boot-pendrive\boot-pendrive.ps1"), @('cerberus-drivers-dell', "$Nova\drivers-dell\drivers-dell.ps1"))) {
        if (-not (Get-ScheduledTask -TaskName $t[0] -ErrorAction SilentlyContinue)) { "tarefa $($t[0]) nao existe: pulada"; continue }
        $a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -File $($t[1])"
        Set-ScheduledTask -TaskName $t[0] -Action $a | Out-Null
        "tarefa $($t[0]) -> $($t[1])"
    }
}
'migracao concluida. Confira: Get-ScheduledTask cerberus-* | Select TaskName, State'
