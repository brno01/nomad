# Copie para C:\Instalar\config.local.psd1 (nao versionado) e troque pelo endereco real.
@{
    # Unico endereco que pode entrar por SSH (regra de firewall "sshd-atheron").
    # Sem este arquivo o primeiro boot nao abre o SSH.
    SshAllowFrom = '192.0.2.10'
}
