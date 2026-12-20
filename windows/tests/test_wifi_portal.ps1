# Tests for windows/features/wifi-portal/wifi-portal.ps1 and registrar-tarefa.ps1 against a fake captive portal on loopback.
# Runs in pwsh 7 (Linux or Windows): pwsh -NoProfile -File windows/tests/test_wifi_portal.ps1
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$script = (Resolve-Path (Join-Path $here '..' 'features' 'wifi-portal' 'wifi-portal.ps1')).Path
$tarefa = (Resolve-Path (Join-Path $here '..' 'features' 'wifi-portal' 'registrar-tarefa.ps1')).Path
$T = Join-Path ([IO.Path]::GetTempPath()) ("wifi-" + [guid]::NewGuid())
New-Item -ItemType Directory -Path $T | Out-Null
$script:fail = 0; $script:n = 0
function ok($name, [bool]$cond) {
    $script:n++
    if ($cond) { Write-Host "ok   $name" } else { Write-Host "FAIL $name"; $script:fail++ }
}
$pw = (Get-Process -Id $PID).Path
$env:NO_PROXY = '127.0.0.1,localhost'; $env:no_proxy = $env:NO_PROXY   # the sandbox proxy must not see the fake portal

# ---------- pure functions ----------
. $script -SoFuncoes
ok 'Test-Cpf accepts a well-known valid CPF' (Test-Cpf '52998224725')
ok 'Test-Cpf rejects a wrong check digit' (-not (Test-Cpf '52998224726'))
ok 'Test-Cpf rejects repeated digits' (-not (Test-Cpf '11111111111'))
$gen = 1..300 | ForEach-Object { (New-Identidade '31').Cpf }
ok 'generated CPFs are 11 digits and NEVER pass the check digits (not a real person)' (@($gen | Where-Object { ($_ -notmatch '^\d{11}$') -or (Test-Cpf $_) }).Count -eq 0)
$ids = 1..50 | ForEach-Object { New-Identidade '21' }
ok 'generated phone is DDD + 9 + 8 digits' (@($ids | Where-Object { $_.Telefone -notmatch '^219\d{8}$' }).Count -eq 0)
ok 'generated email is on example.com (RFC 2606)' (@($ids | Where-Object { $_.Email -notmatch '^[a-z0-9]{8}@example\.com$' }).Count -eq 0)
$html = @'
<form method="post"><input type='hidden' name='csrfmiddlewaretoken' value='tok&amp;1'>
<INPUT value="aa:bb" TYPE="hidden" NAME="ap"><input type="text" name="cpf"><input data-name="x" type=hidden name=ssid value=REDE>
<input type="hidden" name="vazio"></form>
'@
$c = Get-CamposOcultos $html
ok 'hidden fields: any quote style, attribute order and case; HTML entities decoded; text inputs ignored' ($c['csrfmiddlewaretoken'] -eq 'tok&1' -and $c['ap'] -eq 'aa:bb' -and $c['ssid'] -eq 'REDE' -and $c['vazio'] -eq '' -and -not $c.Contains('cpf'))
$q = Get-Consulta ([uri]'http://192.0.2.22/wifi/?ap=00%3A00%3A5e&id=00%3A00%3A5e&ssid=A+B&url=http%3A%2F%2Fx')
ok 'query string parsed and decoded' ($q['ap'] -eq '00:00:5e' -and $q['id'] -eq '00:00:5e' -and $q['ssid'] -eq 'A B')

# ---------- renewal rules ----------
$agora = [datetime]'2026-12-20T20:00:00'
$vel = @{ Url = 'http://192.0.2.22/wifi/?ap=x&t=1797764781&ssid=A'; UltimoLogin = $agora.AddHours(-9).ToString('o'); UltimaTentativa = '' }
$rec = @{ Url = 'http://192.0.2.22/wifi/?t=1'; UltimoLogin = $agora.AddHours(-7).ToString('o'); UltimaTentativa = '' }
ok 'renewal: due after 8 h' (Test-PrecisaRenovar $vel 8 $agora)
ok 'renewal: not due before 8 h' (-not (Test-PrecisaRenovar $rec 8 $agora))
ok 'renewal: RenovarHoras = 0 turns it off' (-not (Test-PrecisaRenovar $vel 0 $agora))
ok 'renewal: no record of a login -> nothing to renew' ((-not (Test-PrecisaRenovar $null 8 $agora)) -and (-not (Test-PrecisaRenovar @{ UltimoLogin = $agora.AddHours(-20).ToString('o') } 8 $agora)))
$falhou = @{ Url = $vel.Url; UltimoLogin = $vel.UltimoLogin; UltimaTentativa = $agora.AddMinutes(-30).ToString('o') }
ok 'renewal: after a failed attempt waits 1 h' (-not (Test-PrecisaRenovar $falhou 8 $agora))
$falhou.UltimaTentativa = $agora.AddMinutes(-61).ToString('o')
ok 'renewal: ... and tries again after that' (Test-PrecisaRenovar $falhou 8 $agora)
$novaUrl = Get-UrlRenovacao $vel.Url $agora
ok 'renewal URL: only the t= timestamp is replaced, with the current one' ($novaUrl -match '^http://192\.0\.2\.22/wifi/\?ap=x&t=(\d+)&ssid=A$' -and [long]$Matches[1] -eq (New-Object DateTimeOffset ($agora.ToUniversalTime())).ToUnixTimeSeconds())

# ---------- where the config is looked up ----------
$ca = Join-Path $T 'pasta'; $cb = Join-Path $T 'raiz'; New-Item -ItemType Directory $ca, $cb | Out-Null
$fa = Join-Path $ca 'config.local.psd1'; $fb = Join-Path $cb 'config.local.psd1'
ok 'config lookup: explicit path wins' ((Get-ConfigCaminho 'x.psd1' @($fa, $fb)) -eq 'x.psd1')
ok 'config lookup: nothing exists -> falls back to the last candidate (the root)' ((Get-ConfigCaminho '' @($fa, $fb)) -eq $fb)
Set-Content $fb '@{}'
ok 'config lookup: only in the root -> the root' ((Get-ConfigCaminho '' @($fa, $fb)) -eq $fb)
Set-Content $fa '@{}'
ok 'config lookup: in the feature folder AND in the root -> the feature folder wins' ((Get-ConfigCaminho '' @($fa, $fb)) -eq $fa)

# ---------- scheduled task XML ----------
. $tarefa -SoFuncoes
$xml = [xml](New-TarefaXml @('REDE-A', "REDE'B"))
$ns = New-Object Xml.XmlNamespaceManager $xml.NameTable; $ns.AddNamespace('t', 'http://schemas.microsoft.com/windows/2004/02/mit/task')
$sub = $xml.SelectSingleNode('//t:Subscription', $ns).InnerText
$inner = [xml]$sub
ok 'task XML: event trigger filtered on WLAN-AutoConfig 8001 and on every listed SSID' ($sub -match 'EventID=8001' -and $sub -match "Data\[@Name='SSID'\]='REDE-A'" -and $sub -match "'REDE''B'" -and $inner.QueryList.Query.Select.Path -eq 'Microsoft-Windows-WLAN-AutoConfig/Operational')
ok 'task XML: SYSTEM, one instance, runs C:\features\wifi-portal\wifi-portal.ps1' ($xml.Task.Principals.Principal.UserId -eq 'S-1-5-18' -and $xml.Task.Settings.MultipleInstancesPolicy -eq 'IgnoreNew' -and $xml.Task.Actions.Exec.Arguments -like '*C:\features\wifi-portal\wifi-portal.ps1')

# ---------- fake captive portal ----------
$tcp = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $tcp.Start(); $port = $tcp.LocalEndpoint.Port; $tcp.Stop()
$state = [hashtable]::Synchronized(@{ liberado = $false; rejeitar = $false; gets = 0; posts = @(); stop = $false })
$listener = [Net.HttpListener]::new(); $listener.Prefixes.Add("http://127.0.0.1:$port/"); $listener.Start()
$rs = [runspacefactory]::CreateRunspace(); $rs.Open(); $rs.SessionStateProxy.SetVariable('state', $state); $rs.SessionStateProxy.SetVariable('listener', $listener); $rs.SessionStateProxy.SetVariable('port', $port)
$ps = [powershell]::Create(); $ps.Runspace = $rs
[void]$ps.AddScript({
    while ($true) {
        try { $ctx = $listener.GetContext() } catch { break }
        $req = $ctx.Request; $res = $ctx.Response; $path = $req.Url.AbsolutePath
        $body = ''; $res.StatusCode = 200; $res.ContentType = 'text/html; charset=utf-8'
        if ($path -eq '/connecttest.txt') {
            if ($state.liberado) { $body = 'Microsoft Connect Test' }
            else { $res.StatusCode = 302; $res.RedirectLocation = "http://127.0.0.1:$port/wifi/?ap=00%3A00%3A5e%3A00%3A53%3A10&id=00%3A00%3A5e%3A00%3A53%3A20&t=1&url=http%3A%2F%2Fwww.msftconnecttest.com%2Fredirect&ssid=REDE-TESTE" }
        } elseif ($path -eq '/wifi/' -and $req.HttpMethod -eq 'GET') {
            $state.gets++
            $res.AppendHeader('Set-Cookie', 'csrftoken=cookie123; Path=/')
            $body = '<form method="post"><input type="hidden" name="csrfmiddlewaretoken" value="form456"><input type="hidden" name="ap" value="00:00:5e:00:53:10"><input type="hidden" name="ssid" value="REDE-TESTE"><input type="hidden" name="mac" value="00:00:5e:00:53:20"><input name="cpf"><input name="telefone"><input name="email"><input type="checkbox" name="aceite"></form>'
        } elseif ($path -eq '/wifi/' -and $req.HttpMethod -eq 'POST') {
            $raw = (New-Object IO.StreamReader($req.InputStream)).ReadToEnd()
            $f = @{}
            foreach ($p in $raw.Split('&')) { $kv = $p.Split('=', 2); $f[[uri]::UnescapeDataString($kv[0])] = [uri]::UnescapeDataString($kv[1].Replace('+', ' ')) }
            $f['_cookie'] = $req.Headers['Cookie']; $f['_origin'] = $req.Headers['Origin']; $f['_referer'] = $req.Headers['Referer']; $f['_ctype'] = $req.ContentType
            $state.posts += , $f
            if (-not $state.rejeitar -and $f['csrfmiddlewaretoken'] -eq 'form456' -and $f['_cookie'] -match 'csrftoken=cookie123') { $state.liberado = $true } else { $res.StatusCode = 403 }
        } else { $res.StatusCode = 404 }
        $buf = [Text.Encoding]::UTF8.GetBytes($body); $res.OutputStream.Write($buf, 0, $buf.Length); $res.Close()
    }
})
$async = $ps.BeginInvoke()

$cfgPath = Join-Path $T 'config.local.psd1'
$logPath = Join-Path $T 'wifi.log'; $idPath = Join-Path $T 'ids.xml'; $estPath = Join-Path $T 'estado.xml'
function Cfg($body) { Set-Content -Path $cfgPath -Value "@{ WifiPortais = @( $body ) }" }
function Run([string]$ssid, [string[]]$extra = @()) {
    & $pw -NoProfile -File $script -Config $cfgPath -Ssid $ssid -Probe "http://127.0.0.1:$port/connecttest.txt" -Log $logPath -Identidades $idPath -Estado $estPath -Tentativas 2 -EsperaSegundos 0 @extra *> (Join-Path $T 'out')
    return $LASTEXITCODE
}
try {
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; Ddd = '31' }"

    $state.liberado = $false
    $rc = Run 'OUTRA-REDE'
    ok 'SSID not in the list: exits 0, touches nothing, writes no log' ($rc -eq 0 -and $state.gets -eq 0 -and $state.posts.Count -eq 0 -and -not (Test-Path $logPath))

    $rc = Run 'OUTRA-REDE' @('-Diagnostico')
    $o = Get-Content (Join-Path $T 'out') -Raw
    ok '-Diagnostico says why it left (SSID not in the list, shows both) and still writes no log' ($rc -eq 0 -and $o -match 'NAO esta na lista' -and $o -match '\[OUTRA-REDE\]' -and $o -match '\[REDE-TESTE\]' -and -not (Test-Path $logPath))

    $rc = Run $null
    ok 'no Wi-Fi (no SSID, e.g. cable): exits 0, touches nothing' ($rc -eq 0 -and $state.gets -eq 0)

    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '192.0.2.99' }"
    $rc = Run 'REDE-TESTE'
    ok 'portal host different from PortalHost (evil twin): nothing is sent' ($rc -eq 1 -and $state.posts.Count -eq 0 -and (Get-Content $logPath -Raw) -match 'portal inesperado')

    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; Ddd = '31' }"
    $rc = Run 'REDE-TESTE'
    if ($rc -ne 0 -or $state.posts.Count -ne 1) { Write-Host "--- saida:"; Get-Content (Join-Path $T 'out'); Write-Host "--- log:"; Get-Content $logPath }
    $p = $state.posts[0]
    ok 'listed network: registers once and the internet is released' ($rc -eq 0 -and $state.posts.Count -eq 1 -and $state.liberado)
    ok 'POST carries the CSRF token from the form, the cookie, Origin and Referer' ($p['csrfmiddlewaretoken'] -eq 'form456' -and $p['_cookie'] -match 'csrftoken=cookie123' -and $p['_origin'] -eq "http://127.0.0.1:$port" -and $p['_referer'] -like "http://127.0.0.1:$port/wifi/?ap=*" -and $p['_ctype'] -like 'application/x-www-form-urlencoded*')
    ok 'POST keeps the hidden ap/ssid/mac of the form and ticks aceite' ($p['ap'] -eq '00:00:5e:00:53:10' -and $p['ssid'] -eq 'REDE-TESTE' -and $p['mac'] -eq '00:00:5e:00:53:20' -and $p['aceite'] -eq 'on')
    ok 'POST identity: random CPF (not valid), phone, example.com email' ($p['cpf'] -match '^\d{11}$' -and -not (Test-Cpf $p['cpf']) -and $p['telefone'] -match '^319\d{8}$' -and $p['email'] -match '@example\.com$')
    $logTxt = Get-Content $logPath -Raw
    ok 'log says what happened but never holds the personal data' ($logTxt -match 'internet liberada' -and $logTxt -notmatch [regex]::Escape($p['cpf']) -and $logTxt -notmatch [regex]::Escape($p['telefone']) -and $logTxt -notmatch [regex]::Escape($p['email']))

    $rc = Run 'REDE-TESTE' @('-Diagnostico')
    ok 'already online: idempotent, no new registration (and -Diagnostico says so)' ($rc -eq 0 -and $state.posts.Count -eq 1 -and ((Get-Content (Join-Path $T 'out') -Raw) -match 'ja funciona'))

    $state.liberado = $false
    $rc = Run 'REDE-TESTE'
    $p2 = $state.posts[1]
    ok 'session expired: registers again with the SAME stored identity' ($rc -eq 0 -and $state.posts.Count -eq 2 -and $p2['cpf'] -eq $p['cpf'] -and $p2['telefone'] -eq $p['telefone'] -and $p2['email'] -eq $p['email'])

    $state.liberado = $false
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; Cpf = '00000000000'; Telefone = '31900000000'; Email = 'eu@example.org' }"
    $rc = Run 'REDE-TESTE'
    $p3 = $state.posts[2]
    ok 'values in the config override the generated ones' ($rc -eq 0 -and $p3['cpf'] -eq '00000000000' -and $p3['telefone'] -eq '31900000000' -and $p3['email'] -eq 'eu@example.org')

    # ---- by hand through a portal page, with the internet already working (seeds the renewal state) ----
    Remove-Item $estPath -ErrorAction SilentlyContinue
    $state.liberado = $true
    $antes0 = $state.posts.Count
    $rc = Run 'REDE-TESTE' @('-UrlPortal', "http://127.0.0.1:$port/wifi/?ap=00%3A00%3A5e&id=00%3A00%3A5e&t=1&ssid=REDE-TESTE")
    $e0 = (Import-Clixml $estPath)['REDE-TESTE']
    ok '-UrlPortal: signs up through the given page even though the internet works, and saves the state' ($rc -eq 0 -and $state.posts.Count -eq $antes0 + 1 -and $e0.Url -like "http://127.0.0.1:$port/wifi/*" -and $e0.UltimoLogin)
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '192.0.2.99' }"
    $rc = Run 'REDE-TESTE' @('-UrlPortal', "http://127.0.0.1:$port/wifi/?ap=x")
    ok '-UrlPortal: a page whose host is not the PortalHost sends nothing' ($rc -eq 1 -and $state.posts.Count -eq $antes0 + 1)
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; Ddd = '31' }"

    # ---- renewal every 10 h while the internet still works ----
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; Ddd = '31' }"
    function Envelhece([double]$horas) {
        $e = Import-Clixml $estPath
        $e['REDE-TESTE'].UltimoLogin = (Get-Date).AddHours(-$horas).ToString('o'); $e['REDE-TESTE'].UltimaTentativa = ''
        $e | Export-Clixml $estPath
    }
    $state.liberado = $true
    $antes = $state.posts.Count
    $rc = Run 'REDE-TESTE'
    ok 'online and the last sign-up is recent: no renewal' ($rc -eq 0 -and $state.posts.Count -eq $antes)
    Envelhece 9
    $rc = Run 'REDE-TESTE'
    ok 'default is 10 h: a 9 h old sign-up is not renewed yet' ($rc -eq 0 -and $state.posts.Count -eq $antes)
    Envelhece 11
    $rc = Run 'REDE-TESTE'
    $est = (Import-Clixml $estPath)['REDE-TESTE']
    ok 'online and the last sign-up is 11 h old: renews (one POST), stays online, resets the clock' ($rc -eq 0 -and $state.posts.Count -eq $antes + 1 -and $state.liberado -and ([datetime]$est.UltimoLogin) -gt (Get-Date).AddMinutes(-1) -and -not $est.UltimaTentativa -and (Get-Content $logPath -Raw) -match 'renovacao enviado, HTTP 200')
    $rc = Run 'REDE-TESTE'
    ok 'right after a renewal: nothing more' ($rc -eq 0 -and $state.posts.Count -eq $antes + 1)
    Envelhece 11
    $state.rejeitar = $true
    $rc = Run 'REDE-TESTE'
    ok 'renewal refused by the portal: tried once, logged, still exits 0 (the internet works)' ($rc -eq 0 -and $state.posts.Count -eq $antes + 2 -and (Get-Content $logPath -Raw) -match 'renovacao recusado')
    $rc = Run 'REDE-TESTE'
    ok 'after a failed renewal it waits (no hammering the portal)' ($rc -eq 0 -and $state.posts.Count -eq $antes + 2)
    $state.rejeitar = $false
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; RenovarHoras = 0 }"
    Envelhece 30
    $rc = Run 'REDE-TESTE'
    ok 'RenovarHoras = 0 in the config: never renews' ($rc -eq 0 -and $state.posts.Count -eq $antes + 2)
    Cfg "@{ Ssid = 'REDE-TESTE'; PortalHost = '127.0.0.1'; RenovarHoras = 4 }"
    Envelhece 5
    $rc = Run 'REDE-TESTE'
    ok 'RenovarHoras = 4 in the config: renews after 5 h' ($rc -eq 0 -and $state.posts.Count -eq $antes + 3)
    $state.liberado = $false
    Envelhece 1
    $rc = Run 'REDE-TESTE'
    ok 'session really expired: the normal sign-up runs and saves the new page and time' ($rc -eq 0 -and $state.posts.Count -eq $antes + 4 -and $state.liberado -and ([datetime](Import-Clixml $estPath)['REDE-TESTE'].UltimoLogin) -gt (Get-Date).AddMinutes(-1))

    Remove-Item $cfgPath
    $antes2 = $state.posts.Count
    $rc = Run 'REDE-TESTE'
    ok 'missing config: exits 0 and does nothing' ($rc -eq 0 -and $state.posts.Count -eq $antes2)
} finally {
    $listener.Stop(); $listener.Close(); $ps.Dispose(); $rs.Dispose()
    Remove-Item -Recurse -Force $T -ErrorAction SilentlyContinue
}

Write-Host "$($script:n - $script:fail)/$($script:n) passed"
if ($script:fail) { exit 1 }
