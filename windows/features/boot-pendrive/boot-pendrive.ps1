# Cerberus: a cada inicializacao, marca a entrada de firmware do pendrive como proximo boot (BootNext),
# para reinicios quentes (Windows Update) voltarem ao pendrive. So age se a entrada existir (no Dell).
$log = 'C:\features\boot-pendrive\boot-pendrive.log'
$txt = (bcdedit /enum firmware) -join "`n"
$id = $null
foreach ($b in ($txt -split "`n\s*`n")) {
  if ($b -match 'description\s+Windows LTSC \(DataTraveler Max\)' -and $b -match '(identifier|identificador)\s+(\{[0-9a-f-]+\})') { $id = $Matches[2]; break }
}
if ($id) { $r = bcdedit /set '{fwbootmgr}' bootsequence $id 2>&1; "$(Get-Date -Format o) bootsequence=$id -> $r" | Add-Content $log }
else { "$(Get-Date -Format o) entrada do pendrive nao encontrada" | Add-Content $log }
