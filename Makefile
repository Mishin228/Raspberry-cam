# ============================================================
# Makefile v2 — RPi UVC Camera
# Уроки из v1:
# - include config.env работает только если в config.env
#   НЕТ комментариев после значений переменных (#...)
# - Все пути используют RPI_DIR из config.env
# ============================================================

include config.env
export

HOST = $(RPI_HOST)
DIR  = $(RPI_DIR)

# ─── Деплой ──────────────────────────────────────────────────
deploy:
	rsync -avz \
		--exclude='.git' \
		--exclude='__pycache__' \
		--exclude='*.pyc' \
		--exclude='media/' \
		./ $(HOST):$(DIR)/
	@echo "✅ Деплой завершён → $(HOST):$(DIR)"

# Полная установка (deploy + сервисы)
install: deploy
	ssh $(HOST) "sudo bash $(DIR)/gadget/setup.sh"
	ssh $(HOST) "sudo cp $(DIR)/services/*.service /etc/systemd/system/"
	ssh $(HOST) "sudo systemctl daemon-reload"
	ssh $(HOST) "sudo systemctl enable uvc-gadget uvc-bridge"
	ssh $(HOST) "sudo systemctl start uvc-gadget uvc-bridge"
	@echo "✅ Установка завершена"

# ─── Управление ──────────────────────────────────────────────
start:
	ssh $(HOST) "sudo systemctl start uvc-gadget uvc-bridge"

stop:
	ssh $(HOST) "sudo systemctl stop uvc-bridge uvc-gadget"

restart:
	ssh $(HOST) "sudo systemctl restart uvc-bridge"

status:
	ssh $(HOST) "sudo systemctl status uvc-gadget uvc-bridge --no-pager"

# ─── Логи ────────────────────────────────────────────────────
logs:
	ssh $(HOST) "journalctl -u uvc-bridge -f"

logs-gadget:
	ssh $(HOST) "journalctl -u uvc-gadget -n 50 --no-pager"

# ─── Смена источника ─────────────────────────────────────────
# make source MODE=test
# make source MODE=rtsp
# make source MODE=file
source:
	ssh $(HOST) "sed -i 's/^SOURCE_MODE=.*/SOURCE_MODE=$(MODE)/' $(DIR)/config.env"
	$(MAKE) restart
	@echo "✅ Источник → $(MODE)"

# Отправить файл и переключиться на него
# make send FILE=./video.mp4
send:
	rsync -avz $(FILE) $(HOST):$(DIR)/media/
	ssh $(HOST) "sed -i 's|^FILE_PATH=.*|FILE_PATH=$(DIR)/media/$(notdir $(FILE))|' $(DIR)/config.env"
	$(MAKE) source MODE=file
	@echo "✅ Файл отправлен: $(notdir $(FILE))"

# ─── RTSP сервер ─────────────────────────────────────────────
rtsp-start:
	ssh $(HOST) "sudo systemctl start uvc-rtsp"
	$(MAKE) source MODE=rtsp

rtsp-stop:
	ssh $(HOST) "sudo systemctl stop uvc-rtsp"

# ─── Диагностика ─────────────────────────────────────────────
diag:
	@echo "=== V4L2 устройства ==="
	ssh $(HOST) "v4l2-ctl --list-devices"
	@echo "\n=== UDC ==="
	ssh $(HOST) "ls /sys/class/udc"
	@echo "\n=== USB устройства ==="
	ssh $(HOST) "lsusb"
	@echo "\n=== dmesg UVC ==="
	ssh $(HOST) "dmesg | grep -i uvc | tail -10"
	@echo "\n=== uvc-gadget бинарник ==="
	ssh $(HOST) "which uvc-gadget && uvc-gadget --version 2>/dev/null || echo 'установлен'"

ssh:
	ssh $(HOST)

.PHONY: deploy install start stop restart status logs logs-gadget source send rtsp-start rtsp-stop diag ssh
