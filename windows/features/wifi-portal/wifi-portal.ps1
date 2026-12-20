# Cerberus: entra sozinho no Wi-Fi gratuito com portal de cadastro (captive portal). Roda como SYSTEM, numa tarefa
# disparada ao conectar. Fecha por padrao: so age numa rede cujo SSID esteja em WifiPortais, em config.local.psd1
# (na pasta wifi-portal ou na raiz de C:\features; nao versionado), e so envia o cadastro se o portal for o servidor esperado daquela rede (PortalHost).
# CPF, telefone e e-mail sao gerados ao acaso uma vez por rede e guardados em C:\features\wifi-portal (nunca no repositorio).
# O CPF gerado NUNCA passa na conta dos digitos verificadores, para nao cair no CPF de uma pessoa de verdade.
param(
    [string]$Config = '',                                 # vazio: C:\features\wifi-portal\config.local.psd1, senao C:\features\config.local.psd1
    [string]$Ssid,                                        # testes: pula o netsh
    [string]$Probe = 'http://www.msftconnecttest.com/connecttest.txt',
    [string]$Log = 'C:\features\wifi-portal\wifi-portal.log',
    [string]$Identidades = 'C:\features\wifi-portal\identidades.xml',
    [int]$Tentativas = 6,                                 # a conexao pode demorar para ter DHCP
    [int]$EsperaSegundos = 5,
    [switch]$SoFuncoes,                                   # testes: carrega so as funcoes
    [switch]$Diagnostico                                  # a mao: diz na tela por que saiu (nada vai para o log)
)
$ErrorActionPreference = 'Stop'
$esperado = 'Microsoft Connect Test'
$navegador = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'

function Escreve-Log([string]$m) {
    try { "$(Get-Date -Format o) $m" | Add-Content -Path $Log } catch { }
}

# O config fica na pasta da funcionalidade (vale primeiro) ou na raiz de C:\features (vale o primeiro que existir).
function Get-ConfigCaminho([string]$dado, [string[]]$candidatos = @('C:\features\wifi-portal\config.local.psd1', 'C:\features\config.local.psd1')) {
    if ($dado) { return $dado }
    foreach ($c in $candidatos) { if (Test-Path -LiteralPath $c) { return $c } }
    return $candidatos[-1]
}

function Diz([string]$m) { if ($Diagnostico) { Write-Host "[diagnostico] $m" } }

function Get-SsidAtual {
    try { $l = (netsh wlan show interfaces) | Where-Object { $_ -match '^\s*SSID\s*:' } | Select-Object -First 1 } catch { return $null }
    if ($l) { return ($l -replace '^\s*SSID\s*:\s*', '').Trim() }
    return $null
}

function Test-Internet([string]$url) {
    try {
        $r = Invoke-WebRequest -Uri $url -UseBasicParsing -TimeoutSec 10 -UserAgent $navegador -ErrorAction Stop
        return (Get-Texto $r).Trim() -eq $esperado
    } catch { return $false }
}

# Content vem como bytes quando o servidor nao manda Content-Type de texto.
function Get-Texto($resposta) {
    $c = $resposta.Content
    if ($c -is [byte[]]) { return [Text.Encoding]::UTF8.GetString($c) }
    return [string]$c
}

# Windows PowerShell 5.1 e pwsh 7 guardam a URL final em lugares diferentes.
function Get-UrlFinal($resposta) {
    $b = $resposta.BaseResponse
    if ($b.PSObject.Properties['ResponseUri']) { return $b.ResponseUri }
    return $b.RequestMessage.RequestUri
}

function Get-Consulta([uri]$u) {
    $q = @{}
    foreach ($p in $u.Query.TrimStart('?').Split('&')) {
        if (-not $p) { continue }
        $kv = $p.Split('=', 2)
        $k = [uri]::UnescapeDataString($kv[0].Replace('+', ' '))
        $v = ''
        if ($kv.Count -gt 1) { $v = [uri]::UnescapeDataString($kv[1].Replace('+', ' ')) }
        $q[$k] = $v
    }
    return $q
}

function Get-Atributo([string]$tag, [string]$nome) {
    $m = [regex]::Match($tag, '(?i)(?<![\w-])' + $nome + '\s*=\s*(?:"([^"]*)"|''([^'']*)''|([^\s>"'']+))')
    if (-not $m.Success) { return $null }
    foreach ($g in 1..3) { if ($m.Groups[$g].Success) { return [System.Net.WebUtility]::HtmlDecode($m.Groups[$g].Value) } }
    return ''
}

# Campos <input type="hidden"> do formulario (token CSRF, ap, ssid, mac...), na ordem em que aparecem.
function Get-CamposOcultos([string]$html) {
    $campos = [ordered]@{}
    foreach ($m in [regex]::Matches($html, '(?is)<input\b[^>]*>')) {
        $tag = $m.Value
        if ((Get-Atributo $tag 'type') -ne 'hidden') { continue }
        $n = Get-Atributo $tag 'name'
        if (-not $n) { continue }
        $v = Get-Atributo $tag 'value'
        if ($null -eq $v) { $v = '' }
        $campos[$n] = $v
    }
    return $campos
}

function Test-Cpf([string]$cpf) {
    if ($cpf -notmatch '^\d{11}$') { return $false }
    if ($cpf -match '^(\d)\1{10}$') { return $false }
    $d = $cpf.ToCharArray() | ForEach-Object { [int][string]$_ }
    foreach ($pos in 9, 10) {
        $soma = 0
        for ($i = 0; $i -lt $pos; $i++) { $soma += $d[$i] * ($pos + 1 - $i) }
        $dv = ($soma * 10) % 11
        if ($dv -eq 10) { $dv = 0 }
        if ($dv -ne $d[$pos]) { return $false }
    }
    return $true
}

function Get-DigitosAleatorios([int]$n) { -join (1..$n | ForEach-Object { Get-Random -Minimum 0 -Maximum 10 }) }

function New-Identidade([string]$ddd) {
    do { $cpf = Get-DigitosAleatorios 11 } while ((Test-Cpf $cpf) -or $cpf -match '^(\d)\1{10}$')
    $letras = -join (1..8 | ForEach-Object { 'abcdefghijklmnopqrstuvwxyz0123456789'[(Get-Random -Minimum 0 -Maximum 36)] })
    return @{
        Cpf      = $cpf
        Telefone = $ddd + '9' + (Get-DigitosAleatorios 8)
        Email    = "$letras@example.com"        # example.com e reservado (RFC 2606): nao e de ninguem
    }
}

# Identidade da rede: o que estiver na configuracao manda; o resto e gerado uma vez e reaproveitado.
function Get-Identidade($rede, [string]$arquivo) {
    $ddd = '31'
    if ($rede.Ddd) { $ddd = [string]$rede.Ddd }
    $todas = @{}
    if (Test-Path $arquivo) { $todas = Import-Clixml $arquivo }
    $id = $todas[$rede.Ssid]
    if (-not $id) {
        $id = New-Identidade $ddd
        $todas[$rede.Ssid] = $id
        $todas | Export-Clixml $arquivo
    }
    $final = @{ Cpf = $id.Cpf; Telefone = $id.Telefone; Email = $id.Email }
    foreach ($k in 'Cpf', 'Telefone', 'Email') { if ($rede[$k]) { $final[$k] = [string]$rede[$k] } }
    return $final
}

if ($SoFuncoes) { return }

# ---- fluxo principal ----
$Config = Get-ConfigCaminho $Config
if (-not (Test-Path $Config)) { Diz "nao existe config.local.psd1 (procurei em C:\features\wifi-portal e em C:\features)"; exit 0 }
Diz "config: $Config"
$cfg = Import-PowerShellDataFile $Config
if (-not $cfg.ContainsKey('WifiPortais')) { Diz "$Config nao tem a chave WifiPortais"; exit 0 }
if (-not $Ssid) { $Ssid = Get-SsidAtual }
if (-not $Ssid) { Diz 'nenhum SSID: sem Wi-Fi conectado (cabo) ou o netsh nao achou a interface'; exit 0 }
$rede = @($cfg.WifiPortais) | Where-Object { $_.Ssid -ceq $Ssid } | Select-Object -First 1
if (-not $rede) {                                         # rede fora da lista: nao faz nada, nem log
    Diz "SSID atual [$Ssid] NAO esta na lista. Redes na lista: $((@($cfg.WifiPortais) | ForEach-Object { '[' + $_.Ssid + ']' }) -join ' ')"
    exit 0
}
Diz "rede [$Ssid] esta na lista; portal esperado: [$($rede.PortalHost)]"
if (-not $rede.PortalHost) { Escreve-Log "[$Ssid] PortalHost ausente na configuracao: nada enviado"; exit 1 }

# 1) a internet ja funciona?
$resp = $null
for ($t = 1; $t -le $Tentativas; $t++) {
    try {
        $resp = Invoke-WebRequest -Uri $Probe -UseBasicParsing -TimeoutSec 10 -UserAgent $navegador -SessionVariable sessao -ErrorAction Stop
        break
    } catch {
        if ($t -eq $Tentativas) { Escreve-Log "[$Ssid] sem resposta da rede: $($_.Exception.Message)"; exit 1 }
        Start-Sleep -Seconds $EsperaSegundos
    }
}
if ((Get-Texto $resp).Trim() -eq $esperado) { Diz 'a internet ja funciona (o teste devolveu o texto esperado): nada a fazer'; exit 0 }   # ja liberado
Diz "o teste de internet caiu em [$((Get-UrlFinal $resp).Host)] (esperado: [$($rede.PortalHost)])"

# 2) caiu no portal esperado?
$u = Get-UrlFinal $resp
if ($u.Host -ne $rede.PortalHost) {
    Escreve-Log "[$Ssid] portal inesperado ($($u.Host)): nada enviado"
    exit 1
}
$campos = Get-CamposOcultos (Get-Texto $resp)
if (-not $campos.Contains('csrfmiddlewaretoken')) { Escreve-Log "[$Ssid] formulario sem token CSRF: nada enviado"; exit 1 }
$q = Get-Consulta $u
if (-not $campos.Contains('ap') -and $q.ContainsKey('ap')) { $campos['ap'] = $q['ap'] }
if (-not $campos.Contains('ssid')) { $campos['ssid'] = $Ssid }
if (-not $campos.Contains('mac') -and $q.ContainsKey('id')) { $campos['mac'] = $q['id'] }

# 3) cadastro
$id = Get-Identidade $rede $Identidades
$campos['cpf'] = $id.Cpf
$campos['telefone'] = $id.Telefone
$campos['email'] = $id.Email
$campos['aceite'] = 'on'
$origem = $u.GetLeftPart([UriPartial]::Authority)
try {
    $post = Invoke-WebRequest -Uri ($origem + $u.AbsolutePath) -Method Post -Body $campos -WebSession $sessao -UseBasicParsing `
        -UserAgent $navegador -TimeoutSec 15 -Headers @{ Referer = $u.AbsoluteUri; Origin = $origem } -ErrorAction Stop
    Escreve-Log "[$Ssid] cadastro enviado, HTTP $([int]$post.StatusCode)"
} catch {
    Escreve-Log "[$Ssid] cadastro recusado: $($_.Exception.Message)"
    exit 1
}

# 4) liberou?
for ($t = 1; $t -le 4; $t++) {
    Start-Sleep -Seconds ([Math]::Min($EsperaSegundos, 2))
    if (Test-Internet $Probe) { Escreve-Log "[$Ssid] internet liberada"; exit 0 }
}
Escreve-Log "[$Ssid] cadastro enviado, mas a internet nao liberou"
exit 1
