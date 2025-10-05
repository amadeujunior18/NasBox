# NasBOX — README

Este documento explica passo a passo o script `nasbox-setup.sh` (NasBOX) para transformar um SBC Armbian em um mini NAS com Samba.

---

## Sumário

* O que o script faz
* Avisos importantes (perda de dados)
* Requisitos
* Como usar (instalar/rodar)
* Fluxo passo a passo (o que cada etapa faz)
* Acesso via rede
* Troubleshooting rápido
* Segurança e recomendações
* Personalizações e extensões

---

## O que o script faz

O `nasbox-setup.sh` automatiza a criação de um NasBOX:

1. Atualiza o sistema (`apt update` + `apt upgrade -y`).
2. Lista discos USB e pede para o usuário escolher o disco a ser usado.
3. Cria (se necessário) o usuário do sistema que também será usado para Samba.
4. Apaga a tabela de partições do disco escolhido e cria uma nova partição (GPT).
5. Formata a partição em `ext4` com label `NasBOX` e reduz a reserva do ext4 para 1%.
6. Monta a partição em `/mnt/nasbox` e ajusta dono/permissões para o usuário escolhido.
7. Adiciona uma entrada no `/etc/fstab` para montar automaticamente no boot.
8. Instala pacotes essenciais e Samba.
9. Cria o usuário Samba com a mesma senha do usuário do sistema.
10. Configura um compartilhamento Samba `NasBOX` com `force user/group` para evitar conflitos de permissão.
11. Detecta o IP da box e imprime o endereço de acesso: `\\IP_DO_BOX\\NasBOX`.

---

## Avisos IMPORTANTES (leia antes de rodar)

* **O script apaga toda a tabela de partições do disco escolhido.** Tudo no disco será perdido.
* Verifique duas vezes qual dispositivo (`/dev/sdX`) você escolhe.
* Tenha backup dos dados importantes antes de rodar.
* O script cria/usa contas locais e Samba com a senha informada — guarde a senha com segurança.

---

## Requisitos

* Armbian (Debian Bookworm) em modo CLI
* Acesso root / sudo
* Conexão de rede para baixar pacotes
* Disco USB conectado (pendrive/HD/SSD)
* Espaço suficiente no sistema

---

## Como colocar o script no sistema

1. No seu PC/servidor crie o arquivo `nasbox-setup.sh` e cole o script (ou faça `wget`/`curl` se hospedado).

```bash
# se for colar via SSH, use nano/vim
nano nasbox-setup.sh
# cole o conteudo do script e salve
```

2. Se você editou em Windows, converta fim de linha para LF:

```bash
sudo apt update && sudo apt install -y dos2unix
dos2unix nasbox-setup.sh
```

3. Recomendo rodar com o bash explicitamente para evitar problemas de "text file busy" ou CRLF:

```bash
sudo bash nasbox-setup.sh
```

(Se preferir tornar executavel: `chmod +x nasbox-setup.sh && sudo ./nasbox-setup.sh`)

---

## Uso — o que o script vai perguntar

* Nome do disco USB (ex: `sdb`) — **confirme com `lsblk` se tiver dúvidas**.
* Confirmação `yes/no` para continuar (evite `yes` por engano).
* Nome do usuário do sistema (será também usuário Samba).
* Senha (digitada em oculto) e confirmação da senha.

---

## Passo-a-passo do script (o que ocorre internamente)

1. **Atualiza o sistema**

   * `apt update && apt upgrade -y && apt autoremove -y`

2. **Lista discos USB**

   * `lsblk -d -o NAME,SIZE,MODEL,TRAN | grep usb`
   * Usuário informa qual dispositivo usar (ex: `sdb`).

3. **Cria usuário (se não existir)**

   * `useradd -m -s /bin/bash $NASUSER` + `chpasswd` com a senha informada.

4. **Apaga tabela de partições e cria GPT**

   * `parted /dev/sdX -- mklabel gpt -s`
   * `parted -a optimal /dev/sdX -- mkpart primary ext4 0% 100% -s`

5. **Formata em ext4**

   * `mkfs.ext4 -L NasBOX /dev/sdX1`
   * `tune2fs -m 1 /dev/sdX1` (reduz reserva para 1%)

6. **Montagem e permissões**

   * `mkdir -p /mnt/nasbox`
   * `mount /dev/sdX1 /mnt/nasbox`
   * `chown -R NASUSER:NASUSER /mnt/nasbox`
   * `chmod -R 775 /mnt/nasbox`

7. **fstab**

   * Pega `UUID=$(blkid -s UUID -o value /dev/sdX1)` e adiciona:
     `UUID=$UUID /mnt/nasbox ext4 defaults,nofail 0 0`

8. **Pacotes e Samba**

   * `apt install -y samba samba-common-bin curl wget vim htop net-tools`
   * `smbpasswd -a -s NASUSER` (senha passada via stdin)

9. **Config Samba**

   * Acrescenta seção no `/etc/samba/smb.conf`:

```ini
[NasBOX]
   path = /mnt/nasbox
   browseable = yes
   read only = no
   guest ok = no
   valid users = NASUSER
   force user = NASUSER
   force group = NASUSER
   create mask = 0664
   directory mask = 0775
```

10. **Reinicia e habilita**

    * `systemctl restart smbd`
    * `systemctl enable smbd`

11. **Detecta IP e imprime instrução**

    * `IP_BOX=$(hostname -I | awk '{print $1}')`
    * Mostra `\\IP_BOX\\NasBOX` no final

---

## Acesso via rede (Windows / Linux / macOS)

* No Windows Explorer: `\\<IP_DO_BOX>\NasBOX` (ex.: `\\192.168.1.100\NasBOX`)
* No Linux (Nautilus): `smb://<IP_DO_BOX>/NasBOX`
* No macOS Finder: Ir -> Conectar ao Servidor -> `smb://<IP_DO_BOX>/NasBOX`

Use o mesmo **usuário/senha** criado durante o script.

---

## Troubleshooting rapido

* **Script diz "No such file or directory"**: converta fim de linha (dos2unix) ou rode com `sudo bash nasbox-setup.sh`.
* **Erro "Text file busy"**: rode `sudo bash nasbox-setup.sh` ou remova editores abertos.
* **Confirma se montou**: `mount | grep nasbox` ou `df -h | grep nasbox`.
* **Ver logs do Samba**: `/var/log/samba/log.smbd` ou `journalctl -u smbd -b`.
* **Se o disco não aparece**: `dmesg | tail -n 50` e `lsblk`.
* **Se nao consegue gravar**: verifique dono/permissões (chown/chmod) e `smb.conf` (force user).

---

## Seguranca e boas praticas

* Use senhas fortes e únicas.
* Considere firewall (ufw/iptables) e limitar acesso Samba somente à sua rede local.
* Faça backups regulares de dados importantes.
* Não exponha Samba diretamente à internet sem VPN.

---

## Personalizações possíveis

* Mudar ponto de montagem para `/srv/nasbox` ou outro caminho.
* Habilitar `acl` no ext4 (`mkfs.ext4 -O acl` / montar com opção `acl`) para permissões mais refinadas.
* Adicionar `ramdisk`/`tmpfs` para cache temporário (cuidado com 1 GB RAM).
* Substituir `samba` por `nfs` se o ambiente for só Linux/Unix.

---