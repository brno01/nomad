# Cerberus: UMA vez, no nomad ja instalado. Passa de C:\Instalar (tudo solto) para C:\features (uma pasta por funcionalidade).
#  1) pede administrador sozinho;  2) leva cada arquivo para a pasta da sua funcionalidade (arquivo por arquivo, sem renomear
#  a pasta, entao um arquivo em uso nao trava tudo);  3) o que nao tem lugar (scripts e arquivos seus) vai para
#  C:\features\_antigo, NADA e apagado;  4) copia os scripts novos do repositorio (config.local.psd1 e unattend-oobe.xml
#  nunca sao sobrescritos);  5) aponta TODA tarefa agendada que cite C:\Instalar para o caminho novo.
# Idempotente, e aceita C:\Instalar e C:\features existindo ao mesmo tempo (migracao interrompida no meio).
param(
    [string]$Antiga = 'C:\Instalar',
    [string]$Nova = 'C:\features',
    [switch]$SemTarefas,                                  # testes: nao mexe no Agendador de Tarefas
    [switch]$SoFuncoes                                    # testes: carrega so as funcoes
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
# scripts que o repositorio tem: a tarefa que apontava para eles passa a apontar para a pasta nova
$scripts = @{
    'boot-pendrive.ps1' = 'boot-pendrive'; 'drivers-dell.ps1' = 'drivers-dell'; 'programas.ps1' = 'programas'
    'wu.ps1' = 'windows-update'; 'desligar-em-vez-de-reiniciar.ps1' = 'windows-update'; 'redundancia.ps1' = 'redundancia'
    'primeiro-boot.ps1' = 'primeiro-boot'; 'SetupComplete.cmd' = 'primeiro-boot'; 'san_policy.xml' = 'primeiro-boot'
}
$ficamNaRaiz = 'config.local.psd1', 'config.example.psd1'
$locais = 'config.local.psd1', 'unattend-oobe.xml'        # arquivos so do nomad: a copia do repositorio nunca os sobrescreve

function Caminho([string]$base, [string]$rel) { Join-Path $base ($rel.Replace('\', [IO.Path]::DirectorySeparatorChar)) }

# Troca C:\Instalar\<arquivo> pelo caminho novo dentro de um texto (argumentos de uma tarefa).
function Get-TextoNovo([string]$texto) {
    if (-not $texto) { return $texto }
    $padrao = '(?i)' + [regex]::Escape($Antiga) + '\\([^\s"'']+)'
    [regex]::Replace($texto, $padrao, {
        param($m)
        $arq = $m.Groups[1].Value
        if ($scripts.ContainsKey($arq)) { return "$Nova\$($scripts[$arq])\$arq" }
        if ($mapa.Contains($arq)) { return "$Nova\$($mapa[$arq])" }
        return "$Nova\_antigo\$arq"
    })
}

function Test-Administrador {
    if ($env:OS -ne 'Windows_NT') { return $true }       # testes em Linux
    $p = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if ($SoFuncoes) { return }

# 0) administrador: sem ele o Windows nega mover arquivos de C:\Instalar e mexer nas tarefas
if (-not (Test-Administrador)) {
    'Sem administrador: abrindo uma janela elevada (aceite o aviso do Windows).'
    $args2 = "-NoProfile -ExecutionPolicy Bypass -NoExit -File `"$PSCommandPath`" -Antiga `"$Antiga`" -Nova `"$Nova`""
    Start-Process powershell.exe -Verb RunAs -ArgumentList $args2
    return
}

if (-not (Test-Path $Antiga) -and -not (Test-Path $Nova)) { throw "Nao existe $Antiga nem $Nova." }
New-Item -ItemType Directory -Force -Path $Nova | Out-Null
$arq = Caminho $Nova '_antigo'

function Guarda-Antigo([IO.FileSystemInfo]$item) {
    New-Item -ItemType Directory -Force -Path $arq | Out-Null
    $alvo = Join-Path $arq $item.Name
    if (Test-Path -LiteralPath $alvo) { $alvo = $alvo + '.' + (Get-Date -Format 'yyyyMMddHHmmss') }
    Move-Item -LiteralPath $item.FullName -Destination $alvo
    "guardado em _antigo: $($item.Name)"
}

# 1) cada arquivo da raiz de C:\Instalar (e da raiz de C:\features, se uma tentativa anterior largou coisas ali)
foreach ($fonte in @($Antiga, $Nova)) {
    if (-not (Test-Path -LiteralPath $fonte)) { continue }
    foreach ($item in @(Get-ChildItem -LiteralPath $fonte -Force)) {
        $nome = $item.Name
        if ($item.PSIsContainer) {
            if ($fonte -eq $Antiga) { Guarda-Antigo $item }       # pasta nova de features nao se mexe
            continue
        }
        if ($fonte -eq $Nova -and ($ficamNaRaiz -contains $nome)) { continue }
        try {
            if ($mapa.Contains($nome)) {
                $para = Caminho $Nova $mapa[$nome]
                New-Item -ItemType Directory -Force -Path (Split-Path $para) | Out-Null
                if (Test-Path -LiteralPath $para) { Guarda-Antigo $item; continue }
                Move-Item -LiteralPath $item.FullName -Destination $para
                "movido: $nome -> $($mapa[$nome])"
            } elseif ($ficamNaRaiz -contains $nome) {
                $para = Join-Path $Nova $nome
                if (Test-Path -LiteralPath $para) { Guarda-Antigo $item; continue }
                Move-Item -LiteralPath $item.FullName -Destination $para
                "movido: $nome -> raiz"
            } else {
                Guarda-Antigo $item
            }
        } catch {
            "AVISO: nao consegui mover $nome ($($_.Exception.Message)). Ele continua em $fonte."
        }
    }
}
if ((Test-Path -LiteralPath $Antiga) -and -not (Get-ChildItem -LiteralPath $Antiga -Force)) {
    Remove-Item -LiteralPath $Antiga
    "removida a pasta vazia $Antiga"
} elseif (Test-Path -LiteralPath $Antiga) {
    "AVISO: $Antiga ainda tem arquivos (em uso?). Feche terminais e programas que usem a pasta e rode de novo."
}

# 2) scripts novos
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

# 3) o ajuste de energia que o redundancia.ps1 tinha enfiado no drivers-dell.ps1 antigo
$velho = Join-Path $arq 'drivers-dell.ps1'
$novo = Caminho $Nova 'drivers-dell\drivers-dell.ps1'
if ((Test-Path $velho) -and (Test-Path $novo) -and (Select-String -Path $velho -Pattern 'energia.ps1' -Quiet) -and -not (Select-String -Path $novo -Pattern 'energia.ps1' -Quiet)) {
    (Get-Content $novo) -replace '^Set-Content \$marca', "& powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\Public\energia.ps1'`r`nSet-Content `$marca" | Set-Content $novo -Encoding UTF8
    'energia.ps1 religado no drivers-dell.ps1 novo'
}

# 4) tarefas: qualquer uma que cite C:\Instalar
if (-not $SemTarefas) {
    foreach ($t in @(Get-ScheduledTask)) {
        $tem = $false
        foreach ($a in $t.Actions) { if ("$($a.Execute) $($a.Arguments) $($a.WorkingDirectory)" -match [regex]::Escape($Antiga)) { $tem = $true } }
        if (-not $tem) { continue }
        try {
            $novas = @(foreach ($a in $t.Actions) {
                $p = @{ Execute = (Get-TextoNovo $a.Execute) }
                if ($a.Arguments) { $p.Argument = Get-TextoNovo $a.Arguments }
                if ($a.WorkingDirectory) { $p.WorkingDirectory = Get-TextoNovo $a.WorkingDirectory }
                New-ScheduledTaskAction @p
            })
            Set-ScheduledTask -TaskName $t.TaskName -TaskPath $t.TaskPath -Action $novas | Out-Null
            "tarefa $($t.TaskName) repontada: $((Get-TextoNovo ($t.Actions[0].Arguments)))"
        } catch {
            "AVISO: nao consegui repontar a tarefa $($t.TaskName): $($_.Exception.Message)"
        }
    }
}
'migracao concluida. Confira: Get-ScheduledTask cerberus-* | Select TaskName, State'
