# Cerberus: instala os drivers oficiais da Dell (C:\Drivers\pacotes) uma unica vez, no primeiro boot em hardware Dell.
# Roda como SYSTEM pela tarefa "cerberus-drivers-dell" (na inicializacao). Rede primeiro, depois o resto.
$marca = 'C:\features\drivers-dell\drivers-dell.ok'
if (Test-Path $marca) { exit 0 }
$fab = (Get-CimInstance Win32_ComputerSystem).Manufacturer
if ($fab -notmatch 'Dell') { "pulado: fabricante=$fab $(Get-Date -Format o)" | Add-Content C:\features\drivers-dell\drivers-dell.log; exit 0 }
Start-Transcript -Path 'C:\features\drivers-dell\drivers-dell.log' -Append
New-Item -ItemType Directory -Force C:\Drivers\logs | Out-Null
$pac = Get-ChildItem 'C:\Drivers\pacotes' -Filter '*.EXE' | Sort-Object { if ($_.Name -like 'Network_*') { 0 } else { 1 } }, Name
foreach ($p in $pac) {
  $l = "C:\Drivers\logs\$($p.BaseName.Substring(0, [Math]::Min(60, $p.BaseName.Length))).log"
  $r = Start-Process $p.FullName -ArgumentList '/s', "/l=`"$l`"" -Wait -PassThru
  "$($p.Name) -> $($r.ExitCode)"
}
Set-Content $marca (Get-Date -Format o)
Stop-Transcript
