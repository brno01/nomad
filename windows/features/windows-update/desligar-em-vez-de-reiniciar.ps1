# Cerberus: o Dell nao acha o pendrive em reinicio quente. Windows Update so instala quando o usuario escolher
# ("Atualizar e desligar" como padrao), sem reinicio automatico, e "Reiniciar" some do menu Iniciar.
$wu = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'; $au = "$wu\AU"
New-Item $au -Force | Out-Null
New-ItemProperty $au -Name AUOptions -Value 3 -PropertyType DWord -Force | Out-Null            # baixa e avisa para instalar
New-ItemProperty $au -Name NoAutoRebootWithLoggedOnUsers -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty $au -Name AlwaysAutoRebootAtScheduledTime -Value 0 -PropertyType DWord -Force | Out-Null
New-ItemProperty $au -Name NoAUShutdownOption -Value 0 -PropertyType DWord -Force | Out-Null   # mostra "Atualizar e desligar"
New-ItemProperty $au -Name NoAUAsDefaultShutdownOption -Value 0 -PropertyType DWord -Force | Out-Null
New-ItemProperty $wu -Name SetAutoRestartNotificationDisable -Value 0 -PropertyType DWord -Force | Out-Null
$st = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\default\Start\HideRestart'
New-Item $st -Force | Out-Null
New-ItemProperty $st -Name value -Value 1 -PropertyType DWord -Force | Out-Null
# BIOS de volta ao original (Fastboot/ExtPostTime nao resolveram o reinicio quente)
$b = Get-WmiObject -Namespace root\dcim\sysman\biosattributes -Class BIOSAttributeInterface
"Fastboot -> " + $b.SetAttribute(0,0,0,'Fastboot','Minimal').Status
"ExtPostTime -> " + $b.SetAttribute(0,0,0,'ExtPostTime','0s').Status
Get-ItemProperty $au | Select-Object AUOptions, NoAutoRebootWithLoggedOnUsers, NoAUShutdownOption | Format-List | Out-String
"HideRestart=" + (Get-ItemProperty $st).value
