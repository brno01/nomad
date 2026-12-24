# Cerberus: registra a tarefa 'cerberus-wifi-portal', que roda o wifi-portal.ps1 como SYSTEM quando o Windows conecta
# a uma das redes listadas em WifiPortais (C:\features\config.local.psd1). O filtro do evento 8001 do WLAN-AutoConfig
# leva o SSID, entao em outras redes a tarefa nem acorda. Repete a cada 15 minutos para renovar a sessao do portal;
# fora da lista o script sai na hora. Idempotente: rodar de novo troca a tarefa.
param(
    [string]$Config = '',                                 # vazio: C:\features\wifi-portal\config.local.psd1, senao C:\features\config.local.psd1
    [switch]$SoFuncoes                                    # testes: carrega so as funcoes
)
$ErrorActionPreference = 'Stop'

# O config fica na pasta da funcionalidade (vale primeiro) ou na raiz de C:\features (vale o primeiro que existir).
function Get-ConfigCaminho([string]$dado, [string[]]$candidatos = @('C:\features\wifi-portal\config.local.psd1', 'C:\features\config.local.psd1')) {
    if ($dado) { return $dado }
    foreach ($c in $candidatos) { if (Test-Path -LiteralPath $c) { return $c } }
    return $candidatos[-1]
}

function New-TarefaXml([string[]]$ssids) {
    $filtro = ($ssids | ForEach-Object { "Data[@Name='SSID']='$($_.Replace("'", "''"))'" }) -join ' or '
    $consulta = '<QueryList><Query Id="0" Path="Microsoft-Windows-WLAN-AutoConfig/Operational"><Select Path="Microsoft-Windows-WLAN-AutoConfig/Operational">' +
        "*[System[EventID=8001]] and *[EventData[$filtro]]" + '</Select></Query></QueryList>'
    $sub = [Security.SecurityElement]::Escape($consulta)
    @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <Triggers>
    <EventTrigger>
      <Enabled>true</Enabled>
      <Repetition><Interval>PT15M</Interval><StopAtDurationEnd>false</StopAtDurationEnd></Repetition>
      <Subscription>$sub</Subscription>
    </EventTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author"><UserId>S-1-5-18</UserId><RunLevel>HighestAvailable</RunLevel></Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <ExecutionTimeLimit>PT5M</ExecutionTimeLimit>
    <Enabled>true</Enabled>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>powershell.exe</Command>
      <Arguments>-NoProfile -ExecutionPolicy Bypass -File C:\features\wifi-portal\wifi-portal.ps1</Arguments>
    </Exec>
  </Actions>
</Task>
"@
}

if ($SoFuncoes) { return }

$Config = Get-ConfigCaminho $Config
if (-not (Test-Path $Config)) { throw "Falta config.local.psd1 em C:\features\wifi-portal ou em C:\features (copie de config.example.psd1 e preencha WifiPortais)." }
$cfg = Import-PowerShellDataFile $Config
$ssids = @($cfg.WifiPortais | ForEach-Object { $_.Ssid } | Where-Object { $_ })
if ($ssids.Count -eq 0) { throw 'WifiPortais vazio em config.local.psd1: nenhuma rede para vigiar.' }
$pasta = 'C:\features\wifi-portal'
New-Item -ItemType Directory -Path $pasta -Force | Out-Null
if ((Resolve-Path $PSScriptRoot).Path -ne $pasta) { Copy-Item (Join-Path $PSScriptRoot 'wifi-portal.ps1') (Join-Path $pasta 'wifi-portal.ps1') -Force }
Register-ScheduledTask -TaskName 'cerberus-wifi-portal' -Xml (New-TarefaXml $ssids) -Force | Out-Null
"cerberus-wifi-portal registrada para $($ssids.Count) rede(s)."
Get-ScheduledTask -TaskName 'cerberus-wifi-portal' | Format-List TaskName, State | Out-String
