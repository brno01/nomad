# nomad

<!-- Mantenha curto (< 200 linhas): só o que o Claude não descobre sozinho lendo o código. -->

## Visão geral
- Área: personal. Repositório **público**.
- O que é: configuração do nomad, um Windows 11 Enterprise LTSC 2024 (build 26100) em pendrive (Windows To Go) num notebook Dell. Desde 24/11/2026; a versão Bazzite está na tag `bazzite-final`.
- O nomad é só o terminal: o desenvolvimento roda num servidor Linux, acessado por SSH (Windows Terminal, VS Code Remote-SSH). Você provavelmente está nesse servidor, não no Windows.

## Stack
PowerShell (scripts de sistema em Windows PowerShell 5.1; testes em PowerShell 7) e `.cmd` para o WinPE. Sem gerenciador de pacotes.

## Comandos
| Ação | Comando |
|---|---|
| Testes (sem pwsh local) | `podman run --rm -v "$PWD:/repo:Z" -w /repo mcr.microsoft.com/powershell:lts-ubuntu-22.04 pwsh -NoProfile -File windows/tests/test_windows_scripts.ps1` (idem para `test_s22_microscopio.ps1`, `test_wifi_portal.ps1` e `test_migracao.ps1`) |
| Hook de segredos (uma vez por clone) | `git config core.hooksPath .githooks` (precisa do `gitleaks`) |

## Estrutura
- `windows/features/`: uma pasta por funcionalidade, copiada inteira para `C:\features` no pendrive (o que era `C:\Instalar`). `redundancia/` (recuperação e Windows Update), `windows-update/` (`wu.ps1`, desligar em vez de reiniciar), `boot-pendrive/` (BootNext), `programas/` (winget), `wifi-portal/` (cadastro do Wi-Fi com portal e a tarefa), `primeiro-boot/` (`SetupComplete.cmd`, `primeiro-boot.ps1`, `san_policy.xml`), `drivers-dell/`, `s22-microscopio/` e `migracao/` (`migrar-instalar.ps1`, só para nomad antigo). `config.local.psd1` fica na raiz de `C:\features`.
- `windows/reinstalar/reinstalar.cmd` roda no WinPE e move o Windows antigo para `Windows.old`, preservando `C:\Jogos` e `C:\Drivers`. O `SetupComplete.cmd` chama o `primeiro-boot.ps1` (drivers Dell, OpenSSH, Tailscale).
- `s22-microscopio/`: scrcpy com `--video-source=camera`, adb local; tira o `ANDROID_ADB_SERVER_PORT` herdado do lançador do S10. Nos testes, os falsos no Linux são scripts sh: um falso em PowerShell parseia `--tcpip=host:porta` como `-nome:valor`.
- `windows/tests/test_windows_scripts.ps1`: checagem estática de tudo em `windows/`. Arquivo novo em `windows/` entra sozinho.

## Convenções
- Branch padrão: `master`. Trabalhe em branches de feature.
- `.ps1`/`.psd1` com BOM UTF-8: o PowerShell 5.1 lê sem BOM como ANSI. O teste estático cobra isso.
- `.cmd` com CRLF (`.gitattributes`).
- Scripts de sistema escrevem log em `C:\features\<funcionalidade>\*.log` e devem ser idempotentes. Funcionalidade nova ganha a própria pasta em `windows/features/`; o teste estático confere que todo `C:\features\<pasta>\<arquivo>` citado existe e que ninguém cita `C:\Instalar` (só a migração).
- O nome da entrada de boot "Windows LTSC (DataTraveler Max)" aparece no `reinstalar.cmd` e no `boot-pendrive.ps1`. Mude nos dois; o teste confere.

## Cuidados
- **Repositório público:** nada de IP real, MAC, nome de usuário, caminho de home ou senha em arquivo versionado, issue ou PR. Valores reais vão em `config.local.psd1` e `unattend-oobe.xml`, que estão no `.gitignore` e o teste barra. Nos exemplos, use as faixas da RFC 5737 (`192.0.2.x`).
- O SSH do nomad falha fechado: sem `SshAllowFrom` no `config.local.psd1`, o `primeiro-boot.ps1` não cria regra de firewall.
- Pela sessão SSH (sessão 0), o `winget` não acha pacotes e programas com tela não aparecem. Use uma tarefa agendada interativa (`schtasks /ru <usuario> /it`) com o usuário logado.
- O Dell não acha o pendrive em reinício quente; nada aqui deve depender de reinício automático.
- O `reinstalar.cmd` consolidado ainda não rodou nessa forma: trate qualquer mudança nele como não testada até rodar numa VM.

## Detalhes locais
Endereços e outros fatos reais ficam no `CLAUDE.local.md`, que não é versionado.
