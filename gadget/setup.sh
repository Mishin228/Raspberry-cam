#!/bin/bash
# ============================================================
# gadget/setup.sh v2
#
# Уроки из v1:
# - Убран блок uncompressed (Permission denied на новых ядрах)
# - Используется dwFrameInterval вместо dwMin/dwMaxFrameInterval
# - Добавлена полная очистка перед созданием
# - set -e убран чтобы очистка не прерывалась на ошибках
# ============================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$SCRIPT_DIR/config.env"

GADGET_DIR=/sys/kernel/config/usb_gadget/rpicam

echo "🔧 Настройка USB UVC Gadget..."

# --- Полная очистка старого gadget ---
if [ -d "$GADGET_DIR" ]; then
    echo "⚙️  Очистка старого gadget..."
    echo "" > "$GADGET_DIR/UDC" 2>/dev/null || true
    rm -f "$GADGET_DIR/configs/c.1/uvc.usb0" 2>/dev/null || true
    rmdir "$GADGET_DIR/configs/c.1/strings/0x409" 2>/dev/null || true
    rmdir "$GADGET_DIR/configs/c.1" 2>/dev/null || true
    rm -rf "$GADGET_DIR/functions/uvc.usb0" 2>/dev/null || true
    rmdir "$GADGET_DIR/strings/0x409" 2>/dev/null || true
    rmdir "$GADGET_DIR" 2>/dev/null || true
    sleep 1
fi

# --- Загрузка модулей ---
modprobe libcomposite
# v4l2loopback: одно устройство /dev/video0 для ffmpeg
modprobe v4l2loopback devices=1 video_nr=0 card_label="LoopbackCam" exclusive_caps=1 2>/dev/null || true

# --- Создание gadget ---
mkdir -p "$GADGET_DIR"
cd "$GADGET_DIR"

# USB идентификаторы — Windows видит без драйверов
echo "$USB_VENDOR"  > idVendor
echo "$USB_PRODUCT" > idProduct
echo 0x0100         > bcdDevice
echo 0x0200         > bcdUSB

# Строки (имя в Диспетчере устройств Windows)
mkdir -p strings/0x409
echo "$USB_SERIAL"        > strings/0x409/serialnumber
echo "$USB_MANUFACTURER"  > strings/0x409/manufacturer
echo "$USB_PRODUCT_NAME"  > strings/0x409/product

# --- UVC функция ---
mkdir -p functions/uvc.usb0

# MJPEG 720p
# Урок v1: используем dwFrameInterval (не Min/Max — их нет в ядре 6.12)
mkdir -p functions/uvc.usb0/streaming/mjpeg/m/720p
echo $WIDTH   > functions/uvc.usb0/streaming/mjpeg/m/720p/wWidth
echo $HEIGHT  > functions/uvc.usb0/streaming/mjpeg/m/720p/wHeight
echo 333333   > functions/uvc.usb0/streaming/mjpeg/m/720p/dwDefaultFrameInterval
echo 333333   > functions/uvc.usb0/streaming/mjpeg/m/720p/dwFrameInterval
echo $((WIDTH*HEIGHT*30)) > functions/uvc.usb0/streaming/mjpeg/m/720p/dwMaxVideoFrameBufferSize

# MJPEG 1080p
mkdir -p functions/uvc.usb0/streaming/mjpeg/m/1080p
echo 1920     > functions/uvc.usb0/streaming/mjpeg/m/1080p/wWidth
echo 1080     > functions/uvc.usb0/streaming/mjpeg/m/1080p/wHeight
echo 333333   > functions/uvc.usb0/streaming/mjpeg/m/1080p/dwDefaultFrameInterval
echo 333333   > functions/uvc.usb0/streaming/mjpeg/m/1080p/dwFrameInterval
echo $((1920*1080*30)) > functions/uvc.usb0/streaming/mjpeg/m/1080p/dwMaxVideoFrameBufferSize

# Связываем форматы
mkdir -p functions/uvc.usb0/streaming/header/h
ln -sf "$(pwd)/functions/uvc.usb0/streaming/mjpeg/m" \
       functions/uvc.usb0/streaming/header/h/m
ln -sf "$(pwd)/functions/uvc.usb0/streaming/header/h" \
       functions/uvc.usb0/streaming/class/fs/
ln -sf "$(pwd)/functions/uvc.usb0/streaming/header/h" \
       functions/uvc.usb0/streaming/class/hs/
ln -sf "$(pwd)/functions/uvc.usb0/streaming/header/h" \
       functions/uvc.usb0/streaming/class/ss/

# --- Конфигурация ---
mkdir -p configs/c.1/strings/0x409
echo 500              > configs/c.1/MaxPower
echo "RPi UVC Config" > configs/c.1/strings/0x409/configuration
ln -sf "$(pwd)/functions/uvc.usb0" configs/c.1/

# --- Подключаем к UDC ---
UDC=$(ls /sys/class/udc | head -1)
if [ -z "$UDC" ]; then
    echo "❌ UDC не найден!"
    echo "   Проверь: grep dwc2 /boot/firmware/config.txt"
    echo "   Должно быть: dtoverlay=dwc2"
    exit 1
fi
echo "$UDC" > UDC

echo "✅ USB UVC Gadget готов!"
echo "   UDC: $UDC"
echo "   UVC device: $UVC_DEVICE"
echo "   Loopback: $LOOPBACK_DEVICE"
