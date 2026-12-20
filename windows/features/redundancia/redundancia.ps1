# Cerberus: camadas de recuperacao e controle do Windows Update no Windows do pendrive.
$ErrorActionPreference = 'Continue'
# 1) Restauracao do Sistema + espaco de sombra (30 GB) + ponto a qualquer momento
Enable-ComputerRestore -Drive 'C:\'
vssadmin resize shadowstorage /for=C: /on=C: /maxsize=30GB | Out-Null
New-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name SystemRestorePointCreationFrequency -Value 0 -PropertyType DWord -Force | Out-Null
# 2) Copia periodica do registro (pasta RegBack)
New-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Configuration Manager' -Name EnableRegBackup -Value 1 -PropertyType DWord -Force | Out-Null
Enable-ScheduledTask -TaskPath '\Microsoft\Windows\Registry\' -TaskName 'RegIdleBackup' -ErrorAction SilentlyContinue | Out-Null
# 3) Windows Update: atualizacoes de qualidade adiadas 7 dias, sem reinicio automatico com usuario logado, horario ativo 8h-2h
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'; $au = "$wu\AU"
New-Item $au -Force | Out-Null
New-ItemProperty $wu -Name DeferQualityUpdates -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty $wu -Name DeferQualityUpdatesPeriodInDays -Value 7 -PropertyType DWord -Force | Out-Null
New-ItemProperty $wu -Name SetActiveHours -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty $wu -Name ActiveHoursStart -Value 8 -PropertyType DWord -Force | Out-Null
New-ItemProperty $wu -Name ActiveHoursEnd -Value 2 -PropertyType DWord -Force | Out-Null
New-ItemProperty $au -Name NoAutoRebootWithLoggedOnUsers -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty $au -Name AUOptions -Value 4 -PropertyType DWord -Force | Out-Null
New-ItemProperty $au -Name NoAutoUpdate -Value 0 -PropertyType DWord -Force | Out-Null
# 4) Proximo boot = pendrive, a cada inicializacao
$a = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File C:\features\boot-pendrive\boot-pendrive.ps1'
Register-ScheduledTask -TaskName 'cerberus-boot-pendrive' -Action $a -Trigger (New-ScheduledTaskTrigger -AtStartup) -User 'SYSTEM' -RunLevel Highest -Force | Out-Null
# 5) Energia (USB/Wi-Fi sem suspensao) depois dos drivers da Dell
if (-not (Select-String -Path 'C:\features\drivers-dell\drivers-dell.ps1' -Pattern 'energia.ps1' -Quiet)) {
  (Get-Content 'C:\features\drivers-dell\drivers-dell.ps1') -replace "^Set-Content \`$marca", "& powershell.exe -NoProfile -ExecutionPolicy Bypass -File 'C:\Users\Public\energia.ps1'`r`nSet-Content `$marca" | Set-Content 'C:\features\drivers-dell\drivers-dell.ps1'
}
# 6) ponto de restauracao inicial
Checkpoint-Computer -Description 'Cerberus: Windows reinstalado' -RestorePointType MODIFY_SETTINGS
'## estado'
Get-ComputerRestorePoint | Format-Table SequenceNumber, Description, CreationTime -AutoSize | Out-String
Get-ScheduledTask -TaskName 'cerberus-*' | Format-Table TaskName, State -AutoSize | Out-String
Select-String -Path 'C:\features\drivers-dell\drivers-dell.ps1' -Pattern 'energia'
