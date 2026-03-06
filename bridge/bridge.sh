#!/bin/bash
# ============================================================
# bridge/bridge.sh v2
#
# Уроки из v1:
# - log() должна писать в stderr (>&2) иначе попадает в SOURCE_ARGS
# - uvc-gadget запускается ПЕРВЫМ, потом ffmpeg
# - exclusive_caps=1 на loopback требует сначала читателя потом писателя
# - Порядок запуска: uvc-gadget → (пауза 2с) → ffmpeg
# ============================================================

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
source "$SCRIPT_DIR/config.env"

# ВАЖНО: log пишет в stderr чтобы не попасть в переменные
log() { echo "[bridge] $*" >&2; }
err() { echo "[bridge] ❌ $*" >&2; exit 1; }

# --- Проверки устройств ---
[ ! -e "$LOOPBACK_DEVICE" ] && err "Loopback не найден: $LOOPBACK_DEVICE — запусти gadget/setup.sh"
[ ! -e "$UVC_DEVICE" ]      && err "UVC gadget не найден: $UVC_DEVICE — запусти gadget/setup.sh"

# --- Источник ---
case "$SOURCE_MODE" in
    test)
        log "Режим: TEST PATTERN"
        SOURCE_ARGS="-f lavfi -i testsrc=size=${WIDTH}x${HEIGHT}:rate=${FPS}"
        ;;
    rtsp)
        log "Режим: RTSP ← $RTSP_URL"
        SOURCE_ARGS="-rtsp_transport tcp -i $RTSP_URL"
        ;;
    file)
        [ ! -f "$FILE_PATH" ] && err "Файл не найден: $FILE_PATH"
        log "Режим: FILE ← $FILE_PATH"
        SOURCE_ARGS="-stream_loop -1 -re -i $FILE_PATH"
        ;;
    *)
        err "Неизвестный SOURCE_MODE: $SOURCE_MODE (варианты: test | rtsp | file)"
        ;;
esac

# --- Запуск uvc-gadget (читатель loopback) ---
log "Запуск uvc-gadget: $UVC_DEVICE ← $LOOPBACK_DEVICE"
uvc-gadget -u "$UVC_DEVICE" -v "$LOOPBACK_DEVICE" &
UVC_PID=$!
sleep 2  # ждём пока uvc-gadget откроет loopback

# --- Проверка что uvc-gadget жив ---
if ! kill -0 $UVC_PID 2>/dev/null; then
    err "uvc-gadget упал при старте — проверь make logs-gadget"
fi

log "Запуск ffmpeg: $SOURCE_MODE → ${WIDTH}x${HEIGHT}@${FPS} → $LOOPBACK_DEVICE"

# Cleanup при выходе
cleanup() {
    log "Остановка..."
    kill $UVC_PID 2>/dev/null || true
    exit 0
}
trap cleanup SIGTERM SIGINT

# --- ffmpeg pipeline ---
# Пишет в loopback, uvc-gadget читает и отдаёт в Windows
ffmpeg \
    -loglevel warning \
    $SOURCE_ARGS \
    -vf "scale=${WIDTH}:${HEIGHT},fps=${FPS}" \
    -vcodec mjpeg \
    -q:v 5 \
    -f v4l2 \
    "$LOOPBACK_DEVICE"

wait $UVC_PID
