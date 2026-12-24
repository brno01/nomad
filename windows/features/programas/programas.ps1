# Cerberus: reinstala os programas do Windows antigo (inventario em INVENTARIO.md). Roda como o usuario admin, numa tarefa interativa (o winget nao acha pacotes pela sessao SSH).
$ErrorActionPreference = 'Continue'
$log = 'C:\features\programas\programas.log'
$w = (Get-ChildItem 'C:\Program Files\WindowsApps\Microsoft.DesktopAppInstaller_*_x64__8wekyb3d8bbwe\winget.exe' | Select-Object -Last 1).FullName
$comum = @('--accept-package-agreements', '--accept-source-agreements', '--silent', '--disable-interactivity')
$maquina = @('7zip.7zip', 'Git.Git', 'Microsoft.VisualStudioCode', 'SublimeHQ.SublimeText.4', 'Microsoft.PowerShell',
  'Microsoft.PowerToys', 'Valve.Steam', 'Microsoft.DotNet.DesktopRuntime.10', 'Microsoft.EdgeWebView2Runtime',
  'Microsoft.VCRedist.2005.x64', 'Microsoft.VCRedist.2008.x64', 'Microsoft.VCRedist.2010.x64', 'Microsoft.VCRedist.2012.x64',
  'Microsoft.VCRedist.2013.x64', 'Microsoft.VCRedist.2015+.x64', 'Microsoft.VCRedist.2015+.x86', 'Python.Python.3.15', 'Microsoft.WindowsTerminal',
  'Bitwarden.Bitwarden')
$usuario = @('Obsidian.Obsidian', 'Discord.Discord', 'GitHub.GitHubDesktop', 'Anthropic.Claude')
$store = @('9NKSQGP7F2NH')   # WhatsApp
"inicio $(Get-Date -Format o)" | Out-File $log
foreach ($id in $maquina) { $o = & $w install --id $id -e --scope machine @comum 2>&1 | Select-Object -Last 2; if ($LASTEXITCODE -ne 0) { $o = & $w install --id $id -e @comum 2>&1 | Select-Object -Last 2 }; "$id -> $LASTEXITCODE | $($o -join ' ')" | Add-Content $log }
foreach ($id in $usuario) { $o = & $w install --id $id -e @comum 2>&1 | Select-Object -Last 2; "$id -> $LASTEXITCODE | $($o -join ' ')" | Add-Content $log }
foreach ($id in $store) { $o = & $w install --id $id -s msstore @comum 2>&1 | Select-Object -Last 2; "$id -> $LASTEXITCODE | $($o -join ' ')" | Add-Content $log }
"FIM $(Get-Date -Format o)" | Add-Content $log
