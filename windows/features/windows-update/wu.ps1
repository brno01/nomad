# Cerberus: instala as atualizacoes de software pendentes (sem drivers) pela API do Windows Update. Roda como SYSTEM.
$log = 'C:\features\windows-update\wu.log'
"=== $(Get-Date -Format o)" | Add-Content $log
$s = New-Object -ComObject Microsoft.Update.Session
$s.ClientApplicationID = 'cerberus-wu'
$r = $s.CreateUpdateSearcher().Search("IsInstalled=0 and Type='Software' and IsHidden=0")
"encontradas: $($r.Updates.Count)" | Add-Content $log
if ($r.Updates.Count -eq 0) { 'NADA-PENDENTE' | Add-Content $log; exit 0 }
$col = New-Object -ComObject Microsoft.Update.UpdateColl
foreach ($u in $r.Updates) { if (-not $u.EulaAccepted) { $u.AcceptEula() }; [void]$col.Add($u); "  + $($u.Title)" | Add-Content $log }
$d = $s.CreateUpdateDownloader(); $d.Updates = $col; $dr = $d.Download(); "download rc=$($dr.ResultCode)" | Add-Content $log
$i = $s.CreateUpdateInstaller(); $i.Updates = $col; $ir = $i.Install()
"instalacao rc=$($ir.ResultCode) reiniciar=$($ir.RebootRequired)" | Add-Content $log
for ($k = 0; $k -lt $col.Count; $k++) { "  $($ir.GetUpdateResult($k).ResultCode) $($col.Item($k).Title)" | Add-Content $log }
if ($ir.RebootRequired) { 'REINICIAR' | Add-Content $log }
