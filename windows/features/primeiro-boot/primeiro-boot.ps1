# Cerberus: primeiro boot do Windows reinstalado no DataTraveler. Roda como SYSTEM pelo SetupComplete.cmd.
# 1) drivers de rede da Dell  2) OpenSSH com as chaves antigas, so para o atheron  3) Tailscale com a identidade antiga
$ErrorActionPreference = 'Continue'
Start-Transcript -Path 'C:\features\primeiro-boot\primeiro-boot.log' -Append
$old = 'C:\Windows.old'

# 1) Drivers da Dell: tarefa que roda na inicializacao e so age em hardware Dell (a 1a vez pode ser numa VM)
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\features\drivers-dell\drivers-dell.ps1'
$g = New-ScheduledTaskTrigger -AtStartup
$s = New-ScheduledTaskSettingsSet -ExecutionTimeLimit (New-TimeSpan -Hours 2) -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries
Register-ScheduledTask -TaskName 'cerberus-drivers-dell' -Action $a -Trigger $g -Settings $s -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
& powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\features\drivers-dell\drivers-dell.ps1

# 2) OpenSSH Server (MSI oficial PowerShell/Win32-OpenSSH)
$p = Start-Process msiexec -ArgumentList '/i', 'C:\features\primeiro-boot\OpenSSH-Win64.msi', '/qn', '/l*v', 'C:\features\primeiro-boot\openssh-msi.log' -Wait -PassThru
"openssh msi -> $($p.ExitCode)"
Stop-Service sshd -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force 'C:\ProgramData\ssh' | Out-Null
Copy-Item "$old\ProgramData\ssh\ssh_host_*" 'C:\ProgramData\ssh\' -Force
Copy-Item "$old\ProgramData\ssh\administrators_authorized_keys" 'C:\ProgramData\ssh\' -Force
Get-ChildItem 'C:\ProgramData\ssh\ssh_host_*_key', 'C:\ProgramData\ssh\administrators_authorized_keys' | ForEach-Object {
  icacls $_.FullName /inheritance:r /grant '*S-1-5-18:F' /grant '*S-1-5-32-544:F' | Out-Null
}
New-Item -Path 'HKLM:\SOFTWARE\OpenSSH' -Force | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Force -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' | Out-Null
Set-Service sshd -StartupType Automatic
Start-Service sshd
Get-NetFirewallRule | Where-Object { $_.DisplayName -like '*OpenSSH*' -or $_.Name -like 'OpenSSH*' } | Disable-NetFirewallRule
Remove-NetFirewallRule -Name 'sshd-atheron' -ErrorAction SilentlyContinue
# Endereco do servidor que pode entrar por SSH: C:\features\config.local.psd1 (copiado de config.example.psd1).
# Sem ele, nenhuma regra e criada e o SSH fica fechado (falha fechado).
$cfgPath = 'C:\features\config.local.psd1'
$sshFrom = $null
if (Test-Path $cfgPath) { $sshFrom = (Import-PowerShellDataFile $cfgPath).SshAllowFrom }
if ($sshFrom) {
  New-NetFirewallRule -Name 'sshd-atheron' -DisplayName 'SSH so do atheron' -Direction Inbound -Protocol TCP `
    -LocalPort 22 -RemoteAddress $sshFrom -Action Allow -Profile Any | Out-Null
  "firewall: SSH liberado so para $sshFrom"
} else {
  "firewall: sem SshAllowFrom em $cfgPath, SSH continua fechado"
}
"sshd: $((Get-Service sshd).Status)"

# 3) Tailscale: mesmos binarios e mesmo estado (modo servidor), sem novo login
robocopy "$old\Program Files\Tailscale" 'C:\Program Files\Tailscale' /E /COPY:DAT /R:1 /W:1 /NP | Out-Null
robocopy "$old\ProgramData\Tailscale" 'C:\ProgramData\Tailscale' /E /COPY:DAT /R:1 /W:1 /NP | Out-Null
& 'C:\Program Files\Tailscale\tailscaled.exe' installSystemDaemon
"tailscale: $((Get-Service Tailscale -ErrorAction SilentlyContinue).Status)"
"FIM $(Get-Date -Format o)"
Stop-Transcript
