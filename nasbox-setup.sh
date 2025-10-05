#!/bin/bash
# ===================================================
# NasBOX Setup Script
# Atualiza o sistema, configura disco USB, monta, instala Samba
# ===================================================

function print_title {
    echo
    echo "========================================"
    echo "NasBOX - $1"
    echo "========================================"
    echo
}

# Etapa 0: Atualizar o sistema antes de tudo
print_title "Atualizando o sistema..."
sudo apt update
sudo apt upgrade -y
sudo apt autoremove -y

# Etapa 1: Listar discos USB
print_title "Procurando discos USB..."
lsblk -d -o NAME,SIZE,MODEL,TRAN | grep usb
echo
read -p "Digite o nome do disco USB que deseja usar (ex: sdb): " USBDISK

DISK_PATH="/dev/$USBDISK"

# Confirmar uso do disco
read -p "Deseja usar o disco $DISK_PATH para o NasBOX? (yes/no): " CONFIRM
if [[ "$CONFIRM" != "yes" ]]; then
    echo "Saindo..."
    exit 1
fi

# Etapa 2: Escolher usuário do sistema (será também usuário Samba)
read -p "Digite o nome do usuário do sistema (ex: Usuario): " NASUSER

# Perguntar a senha que será usada para o usuário do sistema e Samba
read -s -p "Digite a senha para o usuário $NASUSER: " NASPASS
echo
read -s -p "Confirme a senha: " NASPASS2
echo

if [ "$NASPASS" != "$NASPASS2" ]; then
    echo "As senhas nao conferem. Saindo..."
    exit 1
fi

# Verifica se usuário existe, se não cria
if ! id -u "$NASUSER" >/dev/null 2>&1; then
    print_title "Usuario $NASUSER nao existe. Criando usuario..."
    sudo useradd -m -s /bin/bash "$NASUSER"
    echo "$NASUSER:$NASPASS" | sudo chpasswd
fi

# Etapa 3: Apagar e criar tabela de particoes GPT
print_title "Criando tabela GPT no disco $DISK_PATH..."
sudo parted $DISK_PATH -- mklabel gpt -s

# Etapa 4: Criar particao ext4 ocupando todo o disco
print_title "Criando particao ext4..."
sudo parted -a optimal $DISK_PATH -- mkpart primary ext4 0% 100% -s
PARTITION="${DISK_PATH}1"

# Etapa 5: Formatar particao em ext4
print_title "Formatando particao em ext4..."
sudo mkfs.ext4 -L NasBOX $PARTITION

# Etapa 6: Reduzir reserva para 1%
print_title "Reduzindo reserva de 5% para 1%..."
sudo tune2fs -m 1 $PARTITION

# Etapa 7: Criar ponto de montagem
MOUNT_POINT="/mnt/nasbox"
print_title "Criando ponto de montagem em $MOUNT_POINT..."
sudo mkdir -p $MOUNT_POINT
sudo mount $PARTITION $MOUNT_POINT

# Etapa 7.1: Ajustar dono e permissao para usuario do sistema
print_title "Configurando permissao para usuario $NASUSER..."
sudo chown -R $NASUSER:$NASUSER $MOUNT_POINT
sudo chmod -R 775 $MOUNT_POINT

# Etapa 8: Adicionar no fstab para montar no boot
UUID=$(blkid -s UUID -o value $PARTITION)
print_title "Adicionando disco no /etc/fstab..."
echo "UUID=$UUID $MOUNT_POINT ext4 defaults,nofail 0 0" | sudo tee -a /etc/fstab

# Etapa 9: Instalar pacotes essenciais e Samba
print_title "Instalando pacotes essenciais e Samba..."
sudo apt install -y samba samba-common-bin curl wget vim htop net-tools

# Etapa 10: Criar usuário Samba com mesma senha
print_title "Configurando usuário Samba $NASUSER..."
(echo "$NASPASS"; echo "$NASPASS") | sudo smbpasswd -a -s $NASUSER

# Etapa 11: Configurar compartilhamento Samba
print_title "Configurando compartilhamento Samba..."
sudo bash -c "cat >> /etc/samba/smb.conf <<EOL

[NasBOX]
   path = $MOUNT_POINT
   browseable = yes
   read only = no
   guest ok = no
   valid users = $NASUSER
   force user = $NASUSER
   force group = $NASUSER
   create mask = 0664
   directory mask = 0775
EOL"

# Etapa 12: Reiniciar Samba
print_title "Reiniciando servicos Samba..."
sudo systemctl restart smbd
sudo systemctl enable smbd

# Etapa 13: Detectar IP da Box
IP_BOX=$(hostname -I | awk '{print $1}')

# Etapa 14: Exibir resumo
print_title "NasBOX Setup Concluido!"
echo "Disco usado: $PARTITION"
echo "Ponto de montagem: $MOUNT_POINT"
echo "Usuario do sistema e Samba: $NASUSER"
echo "Acesse via rede: \\\\$IP_BOX\\NasBOX"

echo
echo "Parabens! Seu NasBOX esta pronto para uso."
