@echo off
rem Cerberus: primeiro boot do Windows reinstalado (roda como SYSTEM antes do primeiro logon)
powershell -NoProfile -ExecutionPolicy Bypass -File C:\features\primeiro-boot\primeiro-boot.ps1
