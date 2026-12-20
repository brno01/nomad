# Copie para C:\Instalar\config.local.psd1 (nao versionado) e troque pelo endereco real.
@{
    # Unico endereco que pode entrar por SSH (regra de firewall "sshd-atheron").
    # Sem este arquivo o primeiro boot nao abre o SSH.
    SshAllowFrom = '192.0.2.10'

    # Wi-Fi gratuito com portal de cadastro (wifi-portal.ps1). So estas redes sao tocadas; as outras sao ignoradas.
    # PortalHost: IP ou nome do portal desta rede. Se o portal for outro servidor, nada e enviado.
    # CPF, telefone e e-mail sao gerados ao acaso (o CPF nunca e valido) se voce nao fixar Cpf/Telefone/Email aqui.
    WifiPortais = @(
        @{ Ssid = 'NOME-DA-REDE'; PortalHost = '192.0.2.22'; Ddd = '31' }
    )
}
