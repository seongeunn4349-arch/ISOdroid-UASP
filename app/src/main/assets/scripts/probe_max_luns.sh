#!/system/bin/sh
# Probe max LUN count for BOT (mass_storage) or UASP (target_core).

TRANSPORT_MODE=${1:-bot}
gadget_locate || exit 1

if [ "$TRANSPORT_MODE" = "uasp" ]; then
    mkdir -p "$TARGET_ROOT/usb_gadget" 2>/dev/null || true
    if [ -d "$TARGET_ROOT/usb_gadget" ]; then
        echo "Success:16"
        exit 0
    fi
    echo "Error: Kernel does not support UASP (f_tcm)"
    exit 1
fi

PROBE_NAME="mass_storage.probe"
PROBE_PATH="$G_DIR/functions/$PROBE_NAME"
HARD_CAP=32

if [ -d "$PROBE_PATH" ]; then
    for d in "$PROBE_PATH"/lun.*; do
        [ -d "$d" ] && rmdir "$d" 2>/dev/null || true
    done
    rmdir "$PROBE_PATH" 2>/dev/null || true
fi

if ! mkdir "$PROBE_PATH" 2>/dev/null; then
    echo "Error: Cannot probe (disable the USB gadget and retry)"
    exit 1
fi

COUNT=0
for d in "$PROBE_PATH"/lun.*; do
    [ -d "$d" ] && COUNT=$((COUNT + 1))
done

i=$COUNT
while [ $i -lt "$HARD_CAP" ]; do
    if mkdir "$PROBE_PATH/lun.$i" 2>/dev/null; then
        COUNT=$((COUNT + 1))
        i=$((i + 1))
    elif [ -d "$PROBE_PATH/lun.$i" ]; then
        COUNT=$((COUNT + 1))
        i=$((i + 1))
    else
        break
    fi
done

i=0
while [ $i -lt "$HARD_CAP" ]; do
    rmdir "$PROBE_PATH/lun.$i" 2>/dev/null || true
    i=$((i + 1))
done
rmdir "$PROBE_PATH" 2>/dev/null || true

if [ "$COUNT" -lt 1 ]; then
    echo "Error: Could not probe LUN limit"
    exit 1
fi
echo "Success:$COUNT"
