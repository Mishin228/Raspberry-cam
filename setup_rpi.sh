#!/bin/bash
# ============================================================
# setup_rpi.sh v2
# Первичная настройка RPi Zero 2W — запускается ОДИН РАЗ
#
# Запуск с компа:
#   ssh qqolld@192.168.178.90 "bash -s" < setup_rpi.sh
#
# Уроки из v1:
# - uvc-gadget нет в apt — собираем из исходников (peterbay/uvc-gadget)
# - dtoverlay=dwc2 нужен в /boot/firmware/config.txt (не /boot/config.txt!)
#   на новых RPi OS путь изменился
# - SSH включён по умолчанию если создать файл /boot/ssh на SD карте
# ============================================================

set -e

echo "======================================"
echo "  RPi UVC Camera v2 — первичная настройка"
echo "======================================"

# --- 1. Системные пакеты ---
echo "[1/6] Установка пакетов..."
sudo apt update -q
sudo apt install -y \
    ffmpeg \
    v4l-utils \
    v4l2loopback-dkms \
    wget curl git \
    build-essential \
    tmux

# --- 2. /boot/firmware/config.txt ---
# ВАЖНО: на RPi OS Bullseye+ путь /boot/firmware/config.txt
# на старых версиях /boot/config.txt
echo "[2/6] Настройка config.txt..."

CONFIG_FILE=""
if [ -f /boot/firmware/config.txt ]; then
    CONFIG_FILE=/boot/firmware/config.txt
elif [ -f /boot/config.txt ]; then
    CONFIG_FILE=/boot/config.txt
else
    echo "❌ config.txt не найден!"
    exit 1
fi

echo "   Используем: $CONFIG_FILE"

if ! grep -q "dtoverlay=dwc2" "$CONFIG_FILE"; then
    echo "dtoverlay=dwc2" | sudo tee -a "$CONFIG_FILE"
    echo "  ✅ dtoverlay=dwc2 добавлен"
else
    echo "  ✅ dtoverlay=dwc2 уже есть"
fi

# --- 3. /etc/modules ---
echo "[3/6] Настройка модулей ядра..."
for MODULE in dwc2 libcomposite v4l2loopback; do
    if ! grep -q "^$MODULE" /etc/modules; then
        echo "$MODULE" | sudo tee -a /etc/modules
        echo "  ✅ $MODULE добавлен"
    else
        echo "  ✅ $MODULE уже есть"
    fi
done

# --- 4. cmdline.txt ---
echo "[4/6] Настройка cmdline.txt..."
CMDLINE_FILE=""
if [ -f /boot/firmware/cmdline.txt ]; then
    CMDLINE_FILE=/boot/firmware/cmdline.txt
elif [ -f /boot/cmdline.txt ]; then
    CMDLINE_FILE=/boot/cmdline.txt
fi

if [ -n "$CMDLINE_FILE" ]; then
    if ! grep -q "modules-load=dwc2" "$CMDLINE_FILE"; then
        sudo sed -i 's/rootwait/rootwait modules-load=dwc2/' "$CMDLINE_FILE"
        echo "  ✅ modules-load=dwc2 добавлен в $CMDLINE_FILE"
    else
        echo "  ✅ modules-load уже есть"
    fi
fi

# --- 5. Сборка uvc-gadget из исходников ---
# ВАЖНО: uvc-gadget нет в apt репозиториях RPi OS!
# Используем peterbay/uvc-gadget
echo "[5/6] Сборка uvc-gadget..."
if [ ! -f /usr/local/bin/uvc-gadget ]; then
    cd /tmp
    git clone https://github.com/peterbay/uvc-gadget.git
    cd uvc-gadget
    make
    sudo cp uvc-gadget /usr/local/bin/
    cd /tmp && rm -rf uvc-gadget
    echo "  ✅ uvc-gadget установлен в /usr/local/bin/"
else
    echo "  ✅ uvc-gadget уже установлен"
fi

# --- 6. Директории ---
echo "[6/6] Создание директорий..."
mkdir -p ~/camera/media
echo "  ✅ ~/camera/media создан"

echo ""
echo "======================================"
echo "  ✅ Настройка завершена!"
echo "  ⚠️  Нужна перезагрузка:"
echo "     sudo reboot"
echo "======================================"
echo ""
echo "После перезагрузки выполни с компа:"
echo "  make install"
echo ""
echo "Проверь UDC после ребута:"
echo "  ls /sys/class/udc"
echo "  # должен показать: 3f980000.usb"
