# RPi UVC Camera v2

RPi Zero 2W как настоящая USB вебка для Windows 10/11.
Принимает RTSP поток или файлы, отдаёт через USB как UVC камеру.

```
[Источник] → RPi Zero 2W → micro-USB → Windows "RPi UVC Camera"
```

---

## Архитектура (важно понять!)

```
ffmpeg → /dev/video0 (v4l2loopback) → uvc-gadget → /dev/video1 (UVC gadget) → Windows
         ↑                             ↑
    пишет кадры                  читает и отдаёт
```

Два процесса работают одновременно:
1. **uvc-gadget** — запускается ПЕРВЫМ, читает loopback `/dev/video0`, отдаёт в Windows через `/dev/video1`
2. **ffmpeg** — запускается вторым, пишет кадры в `/dev/video0`

**Порядок критичен!** Если ffmpeg стартует раньше uvc-gadget — ошибка `VIDIOC_G_FMT: Invalid argument`

---

## Устройства на RPi (после настройки)

```
v4l2-ctl --list-devices:

3f980000.usb (gadget.0):        → /dev/video1  ← UVC gadget (отдаёт в Windows)
UVC Gadget (v4l2loopback-000):  → /dev/video0  ← loopback (ffmpeg пишет сюда)
bcm2835-codec, bcm2835-isp:     → /dev/video10-23 (не трогаем)
```

---

## Быстрый старт

### Шаг 1 — Первичная настройка RPi (один раз)

```bash
ssh qqolld@192.168.178.90 "bash -s" < setup_rpi.sh
ssh qqolld@192.168.178.90 "sudo reboot"
# ждём 30 секунд
```

Проверь после ребута:
```bash
ssh qqolld@192.168.178.90 "ls /sys/class/udc"
# должно вывести: 3f980000.usb
```

### Шаг 2 — Деплой

```bash
make install
```

### Шаг 3 — Подключи RPi к Windows

Используй **DATA micro-USB порт** (ближе к центру платы, НЕ крайний PWR порт).

Windows 10/11 → Диспетчер устройств → Камеры → **RPi UVC Camera** ✅

### Шаг 4 — Проверь в приложении

Открой **Камера**, **Zoom**, **OBS**, **Teams** → выбери **RPi UVC Camera**.

---

## Смена источника

```bash
make source MODE=test    # тестовый паттерн (по умолчанию)
make source MODE=rtsp    # RTSP поток
make source MODE=file    # файл

# Отправить видео/фото:
make send FILE=./video.mp4
make send FILE=./photo.jpg
```

---

## Команды

```bash
make deploy    # только скопировать файлы
make install   # деплой + установить сервисы
make status    # статус сервисов
make logs      # логи bridge (ffmpeg + uvc-gadget)
make logs-gadget  # логи настройки gadget
make restart   # перезапустить bridge
make diag      # полная диагностика
make ssh       # подключиться к RPi
```

---

## Известные ошибки и решения

### ❌ `VIDIOC_G_FMT: Invalid argument` при запуске ffmpeg
**Причина:** ffmpeg запустился раньше uvc-gadget  
**Решение:** bridge.sh v2 автоматически запускает uvc-gadget первым с паузой 2с

### ❌ `Permission denied` на `dwMinFrameInterval`
**Причина:** Ядро 6.12 не имеет этих файлов в configfs  
**Решение:** Используем `dwFrameInterval` вместо Min/Max (исправлено в v2)

### ❌ `Failed to load environment files: No such file or directory`
**Причина:** В сервисе прописан путь `/home/pi/` вместо реального юзера  
**Решение:** Все сервисы используют `/home/qqolld/` (исправлено в v2)

### ❌ `User=pi: No such user (status=217)`
**Причина:** Юзер `pi` не существует, реальный юзер `qqolld`  
**Решение:** `User=qqolld` в сервисах (исправлено в v2)

### ❌ Переменная содержит мусор (`/dev/video0#!/bin/bash`)
**Причина:** Комментарии после значений в config.env (`DEVICE=/dev/video0 # комментарий`)  
**Решение:** Никогда не ставь комментарий в той же строке что и значение (исправлено в v2)

### ❌ `Module v4l2loopback not found`
**Решение:**
```bash
sudo apt install -y v4l2loopback-dkms
sudo reboot
```

### ❌ UDC пустой (`ls /sys/class/udc` ничего не выводит)
**Причина:** `dtoverlay=dwc2` не добавлен или не в том файле  
**Решение:**
```bash
# Найти правильный config.txt:
ls /boot/firmware/config.txt  # новые RPi OS
ls /boot/config.txt           # старые RPi OS

# Добавить:
echo "dtoverlay=dwc2" | sudo tee -a /boot/firmware/config.txt
sudo reboot
```

### ❌ Windows показывает "Код 10" (камера есть но не работает)
**Причина:** Windows подключился к UVC gadget но ffmpeg ещё не пишет кадры  
**Решение:** Запустить bridge — `make start` или `make restart`

### ❌ `uvc-gadget: command not found`
**Причина:** uvc-gadget нет в apt репозиториях  
**Решение:** setup_rpi.sh автоматически собирает из https://github.com/peterbay/uvc-gadget

---

## Структура проекта

```
camera/
├── config.env              # настройки (ВАЖНО: без комментариев в строках!)
├── setup_rpi.sh            # первичная настройка (один раз)
├── Makefile                # все команды
├── gadget/
│   └── setup.sh            # настройка USB UVC Gadget
├── bridge/
│   └── bridge.sh           # запускает uvc-gadget + ffmpeg
├── sources/
│   ├── rtsp_server.sh      # RTSP сервер (mediamtx)
│   └── send_file.sh        # отправка файла
├── services/
│   ├── uvc-gadget.service
│   └── uvc-bridge.service
└── cursor-skills/
    └── ALL_SKILLS.md
```

---

## Ручной тест (без systemd)

Если хочешь проверить вручную через tmux:

```bash
# На RPi:
tmux

# Панель 1 (Ctrl+B затем "):
sudo bash /home/qqolld/camera/gadget/setup.sh
uvc-gadget -u /dev/video1 -v /dev/video0

# Панель 2 (Ctrl+B затем стрелка вниз):
ffmpeg -f lavfi -i testsrc=size=1280x720:rate=30 \
    -vf "scale=1280:720,fps=30" \
    -vcodec mjpeg -q:v 5 \
    -f v4l2 /dev/video0
```

Если видишь в панели 1:
```
PROCESSING LOOP: V4L2 -> UVC
DEVICE_UVC: UVC_EVENT_CONNECT
```
И ffmpeg пишет `frame=` — всё работает! 🎉
