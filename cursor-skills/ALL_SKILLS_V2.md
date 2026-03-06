# RPi UVC Camera — Cursor Skills v2
# Создай папку .cursor/rules/ в проекте и положи каждый блок в отдельный .mdc файл

# ══════════════════════════════════════════════
# .cursor/rules/rpi-hardware.mdc
# ══════════════════════════════════════════════

---
description: RPi Zero 2W hardware and SSH context
globs: ["**/*.sh", "**/Makefile", "**/*.env", "**/*.service"]
---

## Hardware: Raspberry Pi Zero 2W

- CPU: ARM Cortex-A53 quad-core 1GHz — экономь ресурсы!
- RAM: 512MB
- OS: Raspberry Pi OS Lite 64-bit (kernel 6.12), headless
- SSH: qqolld@192.168.178.90
- Project dir: /home/qqolld/camera/
- Deploy: rsync через `make deploy`

### Критические факты
- Юзер НЕ pi — юзер qqolld
- config.txt находится в /boot/firmware/config.txt (не /boot/config.txt)
- uvc-gadget нет в apt — собран из https://github.com/peterbay/uvc-gadget
- Всегда используй `make` команды вместо ручного ssh/rsync


# ══════════════════════════════════════════════
# .cursor/rules/uvc-architecture.mdc
# ══════════════════════════════════════════════

---
description: UVC gadget architecture — critical order of operations
globs: ["**/bridge/**", "**/gadget/**", "**/*.service"]
---

## UVC Gadget архитектура

```
ffmpeg → /dev/video0 (loopback) → uvc-gadget → /dev/video1 (UVC) → Windows
```

### Устройства
- /dev/video0 = v4l2loopback (ffmpeg ПИШЕТ сюда)
- /dev/video1 = UVC gadget 3f980000.usb (Windows ЧИТАЕТ отсюда)

### КРИТИЧЕСКИЙ ПОРЯДОК ЗАПУСКА
1. gadget/setup.sh (настройка USB gadget)
2. uvc-gadget -u /dev/video1 -v /dev/video0 (читатель loopback) — ПЕРВЫМ
3. ffmpeg ... -f v4l2 /dev/video0 (писатель) — ВТОРЫМ, через 2с паузу

Если ffmpeg стартует раньше uvc-gadget → VIDIOC_G_FMT: Invalid argument

### Известные баги ядра 6.12
- dwMinFrameInterval и dwMaxFrameInterval НЕ существуют в configfs
- Использовать только dwFrameInterval
- Блок uncompressed (YUV) даёт Permission denied — не использовать


# ══════════════════════════════════════════════
# .cursor/rules/config-rules.mdc
# ══════════════════════════════════════════════

---
description: Config.env rules — never put inline comments
globs: ["**/config.env", "**/Makefile"]
---

## Правила config.env

### НИКОГДА не ставь комментарий после значения!
```bash
# ❌ СЛОМАЕТ переменную:
GADGET_DEVICE=/dev/video0      # виртуальный UVC gadget

# ✅ ПРАВИЛЬНО:
# виртуальный UVC gadget
GADGET_DEVICE=/dev/video0
```

Makefile читает config.env через `include` — комментарий после значения
станет частью переменной и сломает все команды.

### Шаблон config.env
```
RPI_HOST=qqolld@192.168.178.90
RPI_DIR=/home/qqolld/camera
WIDTH=1280
HEIGHT=720
FPS=30
LOOPBACK_DEVICE=/dev/video0
UVC_DEVICE=/dev/video1
SOURCE_MODE=test
```


# ══════════════════════════════════════════════
# .cursor/rules/systemd-services.mdc
# ══════════════════════════════════════════════

---
description: Systemd service rules for RPi
globs: ["**/*.service"]
---

## Правила systemd сервисов

### Всегда проверяй:
1. EnvironmentFile путь = реальный юзер (qqolld, не pi)
2. User= = реальный юзер (qqolld, не pi)
3. ExecStart пути = реальный юзер

### Шаблон сервиса:
```ini
[Service]
User=qqolld
EnvironmentFile=/home/qqolld/camera/config.env
ExecStart=/bin/bash /home/qqolld/camera/bridge/bridge.sh
Restart=always
RestartSec=5
```

### Диагностика сервисов:
```bash
journalctl -u uvc-bridge -n 50 --no-pager   # логи
systemctl status uvc-bridge --no-pager       # статус
```

### Частые ошибки:
- status=217/USER → неправильный User= в сервисе
- Failed to load environment files → неправильный путь EnvironmentFile
