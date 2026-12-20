# nomad

[![ci](https://github.com/brno01/nomad/actions/workflows/ci.yml/badge.svg)](https://github.com/brno01/nomad/actions/workflows/ci.yml)
[![security](https://github.com/brno01/nomad/actions/workflows/security.yml/badge.svg)](https://github.com/brno01/nomad/actions/workflows/security.yml)

Configuração e automações do "nomad", um Windows 11 Enterprise LTSC 2024 (build 26100) que roda de um pendrive (Windows To Go) num notebook Dell. O repositório guarda os scripts que deixam esse Windows estável fora do disco interno: boot sempre pelo pendrive, Windows Update sem reinício quente, camadas de recuperação, reinstalação que preserva dados e jogos, lista de programas e o lançador do Galaxy S22 como microscópio.

## Estado
Em uso diário desde 24/11/2026, quando o nomad trocou o Bazzite pelo Windows LTSC. A versão Linux (Bazzite: failover de DNS, exportador do Obsidian, `ragnarok-stream` com Sunshine) está congelada na tag [`bazzite-final`](https://github.com/brno01/nomad/tree/bazzite-final).

O desenvolvimento não acontece no nomad: ele é o terminal de acesso a um servidor Linux por SSH (Windows Terminal e VS Code Remote-SSH).

## Requisitos
- Windows 11 Enterprise LTSC 2024 em pendrive (Windows To Go: `PortableOperatingSystem=1`).
- Windows PowerShell 5.1 (já vem no sistema) para os scripts de sistema; PowerShell 7 para os testes.
- `winget` (App Installer) para os programas.
- Os scripts de sistema rodam como administrador ou `SYSTEM`. Leia cada um antes de rodar: eles mudam políticas do Windows Update, do registro e, no Dell, atributos da BIOS.

## Uso
| O que | Comando |
|---|---|
| Camadas de recuperação e Windows Update controlado | `windows/sistema/redundancia.ps1` (admin) |
| Desligar em vez de reiniciar (o Dell não acha o pendrive em reinício quente) | `windows/sistema/desligar-em-vez-de-reiniciar.ps1` (admin) |
| Marcar o pendrive como próximo boot | `windows/sistema/boot-pendrive.ps1` (a tarefa `cerberus-boot-pendrive` roda a cada boot) |
| Instalar as atualizações pendentes sem drivers | `windows/sistema/wu.ps1` (`SYSTEM`) |
| Reinstalar os programas | `windows/sistema/programas.ps1` (tarefa interativa do usuário admin) |
| Entrar sozinho no Wi-Fi gratuito com portal de cadastro | `windows/sistema/wifi-portal-tarefa.ps1` (admin; lê `WifiPortais` do `C:\Instalar\config.local.psd1`) |
| Reinstalar o Windows mantendo dados e jogos | ver [Reinstalação](#reinstalação) |
| Instalar o S22 microscópio | `pwsh -File windows/instalar-s22.ps1` (`-Desfazer` remove) |
| Ver a câmera do S22 ao vivo | menu Iniciar > **S22 microscopio** (Ctrl+Alt+M), ou `s22-microscopio.ps1 [-Zoom 2] [-Lanterna] [-Gravar x.mp4] [-SemFio ip:porta] [-Parear ip:porta]` |

### O que cada script de sistema faz
- `redundancia.ps1`:
  - Restauração do Sistema com 30 GB de sombra e ponto a qualquer momento;
  - cópia periódica do registro (`EnableRegBackup`);
  - Windows Update com qualidade adiada 7 dias, sem reinício automático com usuário logado e horário ativo das 8h às 2h;
  - tarefa `cerberus-boot-pendrive`;
  - liga o `C:\Users\Public\energia.ps1` (USB e Wi-Fi sem suspensão; fica fora do repositório) ao fim da tarefa dos drivers da Dell;
  - ponto de restauração inicial.
- `desligar-em-vez-de-reiniciar.ps1`:
  - Windows Update só instala quando você escolhe, com "Atualizar e desligar" como padrão (`AUOptions=3`, sem reinício automático);
  - "Reiniciar" some do menu Iniciar (`HideRestart`);
  - devolve `Fastboot` e `ExtPostTime` da BIOS Dell aos valores originais, pela interface WMI da Dell, sem senha de BIOS.
- `boot-pendrive.ps1`: procura a entrada de firmware "Windows LTSC (DataTraveler Max)" e grava `bootsequence` (BootNext) nela.
- `wu.ps1`: instala pela API do Windows Update as atualizações de software pendentes, sem drivers, com log em `C:\Instalar\wu.log`.
- `wifi-portal.ps1` e `wifi-portal-tarefa.ps1`: fazem o cadastro do Wi-Fi gratuito com portal cativo (formulário com CSRF e cadastro por CPF, telefone e e-mail) sem abrir o navegador.
  - Fecha por padrão: só age nos SSIDs listados em `WifiPortais` (`config.local.psd1`, nunca versionado, modelo em `config.example.psd1`). Em qualquer outra rede, ou no cabo, sai sem fazer nada.
  - Só envia o cadastro se o portal for o servidor esperado (`PortalHost`) daquela rede. Um Wi-Fi falso com o mesmo nome não recebe nada.
  - CPF, telefone e e-mail são gerados ao acaso, uma vez por rede, e guardados em `C:\Instalar\wifi-portal-identidades.xml`. O CPF gerado nunca passa na conta dos dígitos verificadores (não é o CPF de ninguém) e o e-mail é de `example.com`. Para fixar valores, ponha `Cpf`, `Telefone` e `Email` no bloco da rede.
  - A tarefa `cerberus-wifi-portal` (`SYSTEM`) dispara no evento 8001 do WLAN-AutoConfig filtrado pelo SSID e repete a cada 15 minutos para renovar a sessão do portal. Log em `C:\Instalar\wifi-portal.log`, sem dados pessoais.
  - O portal é HTTP e a rede é aberta: tudo o que for enviado ao portal trafega em texto puro. Mande o mínimo.
- `programas.ps1`: instala os programas da máquina e do usuário pelo `winget` (7-Zip, Git, VS Code, PowerShell 7, PowerToys, Windows Terminal, Python, Steam, Bitwarden, Obsidian, Discord, GitHub Desktop, Claude e os runtimes do Visual C++ e do .NET). O WhatsApp vem da Store. Pela sessão SSH o `winget` não acha pacotes: rode numa tarefa interativa com o usuário logado.

## Reinstalação
`windows/reinstalar/` reinstala o Windows no pendrive sem perder `C:\Jogos`, `C:\Drivers` nem os dados. O Windows antigo vai inteiro para `C:\Windows.old`. Roda a partir do WinPE da ISO do LTSC, por exemplo numa VM com o pendrive ligado por USB.

1. Copie `windows/reinstalar/Instalar/` para `C:\Instalar` no pendrive, com o MSI oficial do OpenSSH (`OpenSSH-Win64.msi`).
2. Crie dois arquivos locais, que nunca vão para o repositório (estão no `.gitignore`):
   - `C:\Instalar\config.local.psd1`, copiado de `config.example.psd1`, com o único endereço que pode entrar por SSH. Sem ele, o SSH fica fechado.
   - `C:\Instalar\unattend-oobe.xml`, com a conta local e a senha.
3. Copie `reinstalar.cmd` para a raiz do pendrive e rode-o no WinPE. O script:
   - move `Windows`, `Program Files`, `ProgramData`, `Users` e o resto para `Windows.old`, tirando os atributos de oculto antes, porque o `move` não vê pastas ocultas;
   - aplica a imagem da ISO;
   - recria o BCD com o nome que o `boot-pendrive.ps1` procura;
   - aplica o `SanPolicy=4`, que deixa discos novos offline;
   - marca o sistema como portátil e desliga hibernação e inicialização rápida.
4. No primeiro boot, o `SetupComplete.cmd` roda `primeiro-boot.ps1`, que:
   - registra a tarefa dos drivers da Dell, que só age em hardware Dell;
   - instala o OpenSSH com as chaves de host e as chaves autorizadas antigas, aceitando login só do endereço do `config.local.psd1`;
   - religa o Tailscale com a identidade antiga, sem novo login.
5. Depois, rode `redundancia.ps1`, `desligar-em-vez-de-reiniciar.ps1` e `programas.ps1`, nessa ordem: o segundo troca o `AUOptions=4` do primeiro por 3.

O `reinstalar.cmd` junta as duas passadas usadas na reinstalação de 23/11/2026 e ainda não rodou nesta forma. Leia o log `reinstalar.txt` na raiz do pendrive antes de reiniciar.

## Cuidados
- **Reinício quente:** o Dell não acha o pendrive. Desligue e ligue em vez de reiniciar; a entrada do SSD interno fica desmarcada no BIOS.
- **Gravação interrompida:** um desligamento no meio de uma atualização já deixou arquivos do sistema vazios (SAM, drivers). Por isso existem a Restauração do Sistema, o `RegBackup` e a reinstalação que preserva dados.
- **Backup:** dos dados, não do sistema. Fica fora deste repositório.
- **Encoding:** arquivos `.ps1` com BOM UTF-8, porque o PowerShell 5.1 lê arquivo sem BOM como ANSI. Os `.cmd` ficam com CRLF (`.gitattributes`).

## Testes e CI
```bash
pwsh -NoProfile -File windows/tests/test_windows_scripts.ps1   # análise estática de todos os scripts
pwsh -NoProfile -File windows/tests/test_s22_microscopio.ps1   # lançador do S22 com scrcpy/adb falsos
# sem pwsh instalado:
podman run --rm -v "$PWD:/repo:Z" -w /repo mcr.microsoft.com/powershell:lts-ubuntu-22.04 pwsh -NoProfile -File windows/tests/test_windows_scripts.ps1
```
O `test_windows_scripts.ps1` confere em todos os scripts de `windows/`:
- que cada um é lido sem erro de sintaxe e tem BOM;
- que não há endereço IPv4 real (só as faixas de documentação da RFC 5737) e que os arquivos locais não estão versionados;
- que o nome da entrada de boot bate entre o `reinstalar.cmd` e o `boot-pendrive.ps1`;
- que os `.cmd` têm CRLF;
- que o SSH só abre com a configuração local.

No GitHub, todo PR e todo push na `master` rodam:
- `ci`: os testes no PowerShell 7 (Linux) e a análise estática no Windows PowerShell 5.1 (`windows-latest`).
- `security`: segredos, dependências vulneráveis, análise estática e os próprios workflows. Uma falha na `master` abre uma issue `security-scan`.

O `claude` é o revisor sob demanda: comente `@claude` num PR ou numa issue, ou rode o workflow à mão para uma auditoria que abre issues. Só o dono do repositório consegue acioná-lo.

Ative o hook que barra segredos, uma vez por clone (Git Bash; precisa do `gitleaks`): `git config core.hooksPath .githooks`.

## Estrutura
- `windows/sistema/`: scripts do Windows instalado (recuperação, Windows Update, boot, programas, Wi-Fi com portal).
- `windows/reinstalar/`: `reinstalar.cmd` (WinPE) e `Instalar/` (primeiro boot, drivers da Dell, OpenSSH, `SanPolicy`, exemplo de configuração local).
- `windows/s22-microscopio.ps1` e `windows/instalar-s22.ps1`: a câmera traseira do Galaxy S22 ao vivo pelo scrcpy, por cabo USB ou depuração sem fio. Zoom com Alt+↑/↓ e lanterna com Alt+T na janela. O S22 não tem lente macro (foco mínimo de uns 10 cm); para aumento de verdade, use uma lente de clipe. No S22, uma vez: Opções do desenvolvedor > Depuração USB.
- `windows/tests/`: testes em PowerShell.
- `docs/`: páginas de apoio (`aviso-iphone.html`).
- `.githooks/`: hook `pre-commit` com o gitleaks.

Detalhes para quem mexe no código: `CLAUDE.md`.

## Licença
[MIT](LICENSE)
