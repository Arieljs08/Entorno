#!/bin/bash
# beaterInstall.sh - Instalación mínima de Arch Linux para VM (BIOS/MBR)

set -e  # salir en error (pero luego relajamos en partes peligrosas)

# Colores
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log()   { echo -e "${GREEN}[INFO]${NC} $1"; }
warn()  { echo -e "${YELLOW}[WARN]${NC} $1"; }
error() { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }
info()  { echo -e "${BLUE}[+]${NC} $1"; }

# =============================================================================
# PASO 1: VERIFICACIÓN INICIAL
# =============================================================================
info "Iniciando verificación inicial..."

# root
if [ "$(id -u)" -ne 0 ]; then
  error "Este script debe ejecutarse como root (sudo su)."
fi

# Live ISO de Arch
if ! grep -q "Arch Linux" /etc/os-release 2>/dev/null; then
  error "Este script debe ejecutarse desde el Live ISO de Arch Linux."
fi

log "Entorno Live ISO verificado correctamente."

# =============================================================================
# PASO 2: INTERNET
# =============================================================================
info "Verificando conexión a internet..."

if ping -c 1 -W 3 archlinux.org >/dev/null 2>&1; then
  log "Conexión a internet detectada."
else
  error "No hay conexión a internet. Configura la red y vuelve a ejecutar el script."
fi

# =============================================================================
# PASO 3: DETECCIÓN DE DISCO
# =============================================================================
info "Detectando disco principal..."

DISK=$(lsblk -dn -o NAME | grep -E '^sd[a-z]$' | head -n 1)
if [ -z "$DISK" ]; then
  DISK=$(lsblk -dn -o NAME | grep -E '^vd[a-z]$' | head -n 1)
fi
[ -z "$DISK" ] && error "No se pudo detectar el disco principal."

MAIN_DISK="/dev/$DISK"
log "Disco principal detectado: $MAIN_DISK"

[ ! -b "$MAIN_DISK" ] && error "$MAIN_DISK no existe o no es un block device."

# =============================================================================
# PASO 4: DATOS BÁSICOS
# =============================================================================
info "Configuración del sistema"

read -p "Nombre de usuario: " USERNAME
while [ -z "$USERNAME" ]; do
  read -p "El nombre de usuario no puede estar vacío: " USERNAME
done

read -sp "Contraseña para root: " ROOT_PASSWORD; echo
while [ -z "$ROOT_PASSWORD" ]; do
  read -sp "La contraseña root no puede estar vacía: " ROOT_PASSWORD; echo
done

read -sp "Contraseña para $USERNAME: " USER_PASSWORD; echo
while [ -z "$USER_PASSWORD" ]; do
  read -sp "La contraseña de usuario no puede estar vacía: " USER_PASSWORD; echo
done

# =============================================================================
# PASO 5: PARTICIONADO (MBR, TODO EL DISCO)
# =============================================================================
info "Iniciando particionado automático (TODO el disco)..."

log "Limpiando tabla de particiones..."
wipefs -a "$MAIN_DISK"

log "Creando tabla de particiones MBR..."
printf "o\nw\n" | fdisk "$MAIN_DISK"

log "Creando partición raíz (100% del disco)..."
printf "n\np\n1\n\n\nw\n" | fdisk "$MAIN_DISK"

ROOT_PARTITION="${MAIN_DISK}1"
log "Formateando $ROOT_PARTITION como ext4..."
mkfs.ext4 -F "$ROOT_PARTITION"

log "Montando partición raíz en /mnt..."
mount "$ROOT_PARTITION" /mnt

log "Particionado completado."

# =============================================================================
# PASO 6: INSTALACIÓN SISTEMA BASE
# =============================================================================
info "Instalando sistema base (kernel LTS)..."

pacstrap /mnt base base-devel linux-lts linux-lts-headers linux-firmware \
  sudo nano git curl dhcpcd grub bash-completion networkmanager

log "Generando fstab..."
genfstab -U /mnt >> /mnt/etc/fstab

# =============================================================================
# PASO 7: CONFIG BASE (chroot)
# =============================================================================
info "Configurando sistema base dentro de chroot..."

arch-chroot /mnt /bin/bash <<EOF
# Zona horaria Ecuador
ln -sf /usr/share/zoneinfo/America/Guayaquil /etc/localtime
hwclock --systohc

# Locale
echo "en_US.UTF-8 UTF-8" >> /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf

# Teclado
echo "KEYMAP=us" > /etc/vconsole.conf

# Hostname
echo "beater" > /etc/hostname

cat << HOSTS > /etc/hosts
127.0.0.1   localhost
::1         localhost
127.0.1.1   beater.localdomain beater
HOSTS

# Usuarios
echo "root:$ROOT_PASSWORD" | chpasswd
useradd -m -G wheel -s /bin/bash "$USERNAME"
echo "$USERNAME:$USER_PASSWORD" | chpasswd

# sudo para wheel
echo "%wheel ALL=(ALL) ALL" >> /etc/sudoers

# Carpetas de usuario
sudo -u "$USERNAME" mkdir -p /home/"$USERNAME"/{Desktop,Documents,Downloads,Music,Pictures,Public,Templates,Videos}

# Servicios de red básicos
systemctl enable NetworkManager
systemctl enable dhcpcd.service
systemctl enable systemd-resolved.service
EOF

# =============================================================================
# PASO 8: INSTALAR GRUB (ANTES DE COSAS QUE PUEDEN FALLAR)
# =============================================================================
info "Instalando GRUB bootloader..."

arch-chroot /mnt /bin/bash <<EOF
grub-install --target=i386-pc "$MAIN_DISK"
grub-mkconfig -o /boot/grub/grub.cfg
EOF

log "GRUB instalado correctamente."

# =============================================================================
# PASO 9: OPEN-VM-TOOLS (si falla, NO rompemos la instalación)
# =============================================================================
info "Instalando y configurando open-vm-tools..."

arch-chroot /mnt /bin/bash <<'EOF'
set +e
pacman -S --noconfirm --needed open-vm-tools

systemctl enable vmtoolsd.service 2>/dev/null || echo "[WARN] vmtoolsd.service no se pudo habilitar (revisar luego)."
systemctl enable vmware-vmblock-fuse.service 2>/dev/null || echo "[WARN] vmware-vmblock-fuse.service no se pudo habilitar (revisar luego)."
set -e
EOF

# =============================================================================
# PASO 10: BLACKARCH (OPCIONAL, ERRORES NO DETIENEN INSTALACIÓN)
# =============================================================================
info "Intentando instalar repositorio BlackArch (opcional)..."

arch-chroot /mnt /bin/bash <<'EOF'
set +e
curl -O https://blackarch.org/strap.sh
if [ -f strap.sh ]; then
  chmod +x strap.sh
  ./strap.sh
  rm -f strap.sh
else
  echo "[WARN] No se pudo descargar strap.sh de BlackArch."
fi
set -e
EOF

warn "Si hubo errores de BlackArch, puedes corregirlos luego desde el sistema instalado."

# =============================================================================
# PASO 11: AJUSTES FINALES
# =============================================================================
info "Aplicando ajustes finales..."

arch-chroot /mnt /bin/bash <<'EOF'
# Ajustes de VM (opcionales)
echo "vm.swappiness=10"        > /etc/sysctl.d/99-vm.conf
echo "vm.vfs_cache_pressure=50" >> /etc/sysctl.d/99-vm.conf
EOF

info "Limpiando cache de paquetes dentro del sistema..."
arch-chroot /mnt /bin/bash <<'EOF'
rm -rf /var/cache/pacman/pkg/*
EOF

log "Desmontando /mnt..."
umount -R /mnt

log "¡Instalación completada exitosamente!"
log "Ahora puedes escribir: reboot"
log "Recuerda quitar la ISO o poner el disco duro como primer dispositivo de arranque en la BIOS/VMware."
