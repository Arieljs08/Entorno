#!/usr/bin/env bash

############# Colores ##############
greenColour="\e[0;32m\033[1m"
endColour="\033[0m\e[0m"
redColour="\e[0;31m\033[1m"
blueColour="\e[0;34m\033[1m"
yellowColour="\e[0;33m\033[1m"
purpleColour="\e[0;35m\033[1m"
turquoiseColour="\e[0;36m\033[1m"
grayColour="\e[0;37m\033[1m"
###################################

function ctrl_c() {
  echo -e "\n${redColour}[!] Instalación cancelada por el usuario.${endColour}\n"
  exit 1
}
trap ctrl_c SIGINT

########## Rutas ##########
rutaP="$HOME"
rutaE="$HOME/Downloads/Entorno"
rutaT="$rutaE/configs"
###########################

# Comprobaciones básicas
if ! command -v pacman &>/dev/null; then
  echo -e "${redColour}[!] Esto no parece ser Arch (no se encontró pacman).${endColour}"
  exit 1
fi

if [ ! -d "$rutaT" ]; then
  echo -e "${redColour}[!] No se encontró la carpeta configs en: $rutaT${endColour}"
  echo -e "${yellowColour}    Asegúrate de clonar el repo en ~/Downloads/Entorno${endColour}"
  exit 1
fi

############## Funciones #############

function installDependencias() {

  clear
  echo -e "\n\t ${blueColour} Instalación del Entorno (Dependencias) ${endColour}\n"

  read -rp "$(echo -e "${turquoiseColour}[1] Instalar dependencias [y/n]: ${endColour}")" opt1

  if [[ "$opt1" == "y" || "$opt1" == "Y" ]]; then
    echo -e "\n${purpleColour}    [+] Instalando Dependencias...${endColour}\n"

    # Actualizar sistema
    sudo pacman -Syu --noconfirm

    # base-devel + git (para yay)
    sudo pacman -S --needed --noconfirm base-devel git

    # Instalar yay si no existe
    if ! command -v yay &>/dev/null; then
      echo -e "${blueColour}[+] Instalando yay ${endColour}\n"
      tmpdir="$(mktemp -d)"
      cd "$tmpdir" || exit 1
      git clone https://aur.archlinux.org/yay.git
      cd yay || exit 1
      makepkg -si --noconfirm
      cd /
      rm -rf "$tmpdir"
      cd "$rutaE" || exit 1
    else
      echo -e "${yellowColour}[!] yay ya está instalado, se omite instalación.${endColour}"
    fi

    # Paquetes del entorno
    yay -S --needed --noconfirm \
      net-tools flameshot pocl xclip xsel neovim xorg-xsetroot git vim zsh \
      bspwm sxhkd picom polybar rofi feh kitty zsh-syntax-highlighting \
      bat lsd npm open-vm-tools wmname dash glib2-devel gtkmm3 firefox \
      docker docker-compose unzip sddm wget curl arandr nitrogen less \
      tree ripgrep burpsuite whatweb seclists netcat

    if [ "$?" -eq 0 ]; then
      echo -e "\n${greenColour}    [+] Dependencias instaladas correctamente.${endColour}"
    else
      echo -e "\n${redColour}    [!] Error instalando algunas dependencias (revisa la salida de yay).${endColour}"
    fi

  else
    echo -e "\n\t${redColour}[!] No se instalarán las dependencias. No se recomienda omitir este paso.${endColour}\n"
  fi
}

function configuracionEntorno() {

  echo -e ""
  read -rp "$(echo -e "${blueColour}[2] Desea configurar el Entorno [y/n]: ${endColour}")" opt2

  if [[ "$opt2" != "y" && "$opt2" != "Y" ]]; then
    echo -e "${redColour}\n\t[!] Configuración del Entorno cancelada.\n${endColour}"
    return
  fi

  echo -e "\n${turquoiseColour}[+] Configuración del Entorno...${endColour}\n"

  mkdir -p "$rutaT/fonts"

  # Nerd Font Hack
  echo -e "${blueColour}[+] Descargando fuente Hack Nerd Font...${endColour}"
  wget -O "$rutaT/Hack.zip" \
    "https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/Hack.zip"
  unzip -o "$rutaT/Hack.zip" -d "$rutaT/fonts"
  rm -f "$rutaT/Hack.zip"

  # Directorios básicos
  mkdir -p "$rutaP/.config/bin"
  touch "$rutaP/.config/bin/target"

  mkdir -p "$rutaP/.config"
  mkdir -p "$rutaP/Pictures"

  # Copiar configs de bspwm, sxhkd, picom, kitty, nvim, polybar, rofi
  cp -r "$rutaT/bspwm" "$rutaP/.config"
  cp -r "$rutaT/sxhkd" "$rutaP/.config"
  cp -r "$rutaT/picom" "$rutaP/.config"
  cp -r "$rutaT/nvim" "$rutaP/.config"
  cp -r "$rutaT/kitty" "$rutaP/.config"
  cp -r "$rutaT/polybar" "$rutaP/.config"
  cp -r "$rutaT/rofi" "$rutaP/.config"
  cp -r "$rutaT/wallpapers" "$rutaP/Pictures"

  # ZSH por defecto para usuario y root
  chsh -s /bin/zsh
  sudo chsh -s /bin/zsh

  # Dar permisos a scripts bspwm
  chmod +x "$HOME/.config/bspwm/scripts/"* 2>/dev/null || true

  # Instalar fuentes
  sudo mkdir -p /usr/share/fonts
  sudo cp -r "$rutaT/fonts/"* /usr/share/fonts/
  fc-cache -f >/dev/null 2>&1 || true

  # Plugin sudo para zsh
  sudo mkdir -p /usr/share/zsh-sudo/
  sudo wget -q -O /usr/share/zsh-sudo/sudo.plugin.zsh \
    https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/plugins/sudo/sudo.plugin.zsh

  # Habilitar servicios (si existen)
  sudo systemctl enable --now vmtoolsd.service 2>/dev/null || echo -e "${yellowColour}[!] vmtoolsd.service no se pudo habilitar (posible VM no VMware).${endColour}"
  sudo systemctl enable --now vmware-vmblock-fuse.service 2>/dev/null || true
  sudo systemctl enable --now docker.service 2>/dev/null || echo -e "${yellowColour}[!] docker.service no se habilitó, revisa si está instalado.${endColour}"
  sudo systemctl enable sddm.service 2>/dev/null || echo -e "${yellowColour}[!] sddm no se pudo habilitar, revisa la instalación de SDDM.${endColour}"

  # Sesión X para bspwm
  sudo tee /usr/share/xsessions/bspwm.desktop >/dev/null <<'EOF'
[Desktop Entry]
Name=bspwm
Comment=Binary space partitioning window manager
Exec=bspwm
Type=Application
EOF

  # Tema powerlevel10k para usuario
  echo -e "${blueColour}[+] Instalando powerlevel10k para usuario...${endColour}"
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$HOME/powerlevel10k" &>/dev/null

  rm -f "$rutaP/.p10k.zsh" "$rutaP/.zshrc"
  cp "$rutaT/files/.zshrc" "$rutaP"
  cp "$rutaT/files/.p10k.zsh" "$rutaP"
  cp "$rutaT/files/.gitconfig" "$rutaP"

  # Config para root
  echo -e "${blueColour}[+] Configurando zsh/p10k para root...${endColour}"
  sudo mkdir -p /root/.config
  sudo git clone --depth=1 https://github.com/romkatv/powerlevel10k.git /root/powerlevel10k &>/dev/null || true

  sudo rm -f /root/.p10k.zsh /root/.zshrc
  sudo cp "$rutaT/files_root/.zshrc" /root
  sudo cp "$rutaT/files_root/.p10k.zsh" /root
  sudo cp -r "$rutaT/kitty" /root/.config/
  sudo cp -r "$rutaT/nvim" /root/.config/

  # (Opcional) vincular .zshrc del usuario con root
  # sudo ln -s -f "$rutaP/.zshrc" /root/.zshrc

  # fzf para usuario
  echo -e "${blueColour}[+] Instalando fzf para usuario...${endColour}"
  if [ ! -d "$HOME/.fzf" ]; then
    git clone --depth 1 https://github.com/junegunn/fzf.git "$HOME/.fzf"
    "$HOME/.fzf/install" --key-bindings --completion --no-update-rc
  fi

  if [ "$?" -eq 0 ]; then
    echo -e "\n${greenColour}[+] Configuración del Entorno completada.${endColour}\n"
  else
    echo -e "\n${redColour}[!] Ocurrieron errores en la configuración del Entorno.${endColour}\n"
  fi
}

########## Orden de ejecución ##########
installDependencias
configuracionEntorno
