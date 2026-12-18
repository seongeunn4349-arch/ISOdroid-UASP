#!/system/bin/sh
# Configure and enable USB gadget for BOT (mass_storage) or UASP (f_tcm).

MAX_DEVICES=$1
case "$MAX_DEVICES" in
    ''|*[!0-9]*) MAX_DEVICES=1 ;;
esac
if [ "$MAX_DEVICES" -lt 1 ]; then MAX_DEVICES=1; fi

USB_MANUFACTURER=$2
USB_PRODUCT=$3
USB_SERIAL=$4
TRANSPORT_MODE=${5:-bot}
RAM_WRITE_CACHE=${6:-0}

gadget_locate || exit 1

setprop sys.usb.config uas_test 2>/dev/null || true
OLD_STATE=$(udc_state)
if ! gadget_is_unbound; then
    unbind_gadget
    poll_until_success 5 udc_state_changed_from "$OLD_STATE" || true
fi

# Save original Samsung VID/PID once so we can restore it on turn_off or BOT mode.
ORIG_FILE="/data/local/tmp/.isodroid_orig_usb_ids"
if [ ! -f "$ORIG_FILE" ] && [ -f "$G_DIR/idVendor" ]; then
    CUR_VID=$(cat "$G_DIR/idVendor" 2>/dev/null | tr -d '[:space:]')
    if [ "$CUR_VID" != "0x1d6b" ] && [ "$CUR_VID" != "1d6b" ]; then
        printf '%s %s %s %s %s\n' \
            "$(cat "$G_DIR/idVendor" 2>/dev/null | tr -d '[:space:]')" \
            "$(cat "$G_DIR/idProduct" 2>/dev/null | tr -d '[:space:]')" \
            "$(cat "$G_DIR/bDeviceClass" 2>/dev/null | tr -d '[:space:]')" \
            "$(cat "$G_DIR/bDeviceSubClass" 2>/dev/null | tr -d '[:space:]')" \
            "$(cat "$G_DIR/bDeviceProtocol" 2>/dev/null | tr -d '[:space:]')" > "$ORIG_FILE" 2>/dev/null || true
    fi
fi

# Remove any existing mass_storage or tcm links; in UASP mode also clear other
# composite links so Windows loads native uaspstor.sys instead of ssudbus2.sys.
for l in "$CONFIG_PATH"/*; do
    if [ -L "$l" ]; then
        rm "$l" 2>/dev/null || true
    fi
done
rm -f "$CONFIG_PATH/f100" 2>/dev/null || true

# Apply USB identity strings.
mkdir -p "$G_DIR/strings/0x409" 2>/dev/null || true
if [ -n "$USB_MANUFACTURER" ]; then
    ID_MANUFACTURER=$USB_MANUFACTURER
else
    ID_MANUFACTURER=$(getprop ro.product.manufacturer 2>/dev/null)
    [ -z "$ID_MANUFACTURER" ] && ID_MANUFACTURER=$(getprop ro.product.brand 2>/dev/null)
fi
if [ -n "$USB_PRODUCT" ]; then
    ID_PRODUCT=$USB_PRODUCT
else
    ID_PRODUCT=$(getprop ro.product.model 2>/dev/null)
    [ -z "$ID_PRODUCT" ] && ID_PRODUCT=$(getprop ro.product.device 2>/dev/null)
fi
if [ -n "$USB_SERIAL" ]; then
    ID_SERIAL=$USB_SERIAL
else
    ID_SERIAL=$(getprop ro.serialno 2>/dev/null)
    [ -z "$ID_SERIAL" ] && ID_SERIAL=$(getprop ro.boot.serialno 2>/dev/null)
fi
[ -n "$ID_MANUFACTURER" ] && printf '%s' "$ID_MANUFACTURER" | cut -c1-64 > "$G_DIR/strings/0x409/manufacturer" 2>/dev/null || true
[ -n "$ID_PRODUCT" ] && printf '%s' "$ID_PRODUCT" | cut -c1-64 > "$G_DIR/strings/0x409/product" 2>/dev/null || true
[ -n "$ID_SERIAL" ] && printf '%s' "$ID_SERIAL" | cut -c1-64 > "$G_DIR/strings/0x409/serialnumber" 2>/dev/null || true

if [ "$TRANSPORT_MODE" = "uasp" ]; then
    uasp_cleanup_all
    mkdir -p "$TCM_FUNC_PATH" 2>/dev/null || true
    mkdir -p "$TARGET_ROOT/usb_gadget" 2>/dev/null || true
    if [ ! -d "$TCM_FUNC_PATH" ] || [ ! -d "$TARGET_ROOT/usb_gadget" ]; then
        echo "Error: Kernel does not support UASP (f_tcm)"
        exit 1
    fi
    # Use generic Linux Foundation VID/PID + interface-defined class so Windows
    # never binds Samsung's ssudbus2.sys (which BSODs on UASP alt-setting descriptors).
    echo "0x1d6b" > "$G_DIR/idVendor" 2>/dev/null || true
    echo "0x0104" > "$G_DIR/idProduct" 2>/dev/null || true
    echo "0x0310" > "$G_DIR/bcdUSB" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceClass" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceSubClass" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceProtocol" 2>/dev/null || true

    mkdir -p "$TPG_DIR" 2>/dev/null || true
    if [ ! -d "$TPG_DIR" ]; then
        echo "Error: Could not create UASP target portal group"
        exit 1
    fi
    echo "$UASP_INITIATOR" > "$TPG_DIR/nexus" 2>/dev/null || true
    if ! echo 1 > "$TPG_DIR/enable" 2>/dev/null; then
        uasp_cleanup_all
        echo "Error: Could not enable UASP target (check kernel f_tcm)"
        exit 1
    fi
    ln -s "$TCM_FUNC_PATH" "$CONFIG_PATH/$TCM_FUNC_NAME" 2>/dev/null || true
else
    uasp_cleanup_all
    echo "0x1d6b" > "$G_DIR/idVendor" 2>/dev/null || true
    echo "0x0104" > "$G_DIR/idProduct" 2>/dev/null || true
    echo "0x0310" > "$G_DIR/bcdUSB" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceClass" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceSubClass" 2>/dev/null || true
    echo "0x00" > "$G_DIR/bDeviceProtocol" 2>/dev/null || true
    if ! gadget_ensure_function; then
        echo "Error: Could not set up mass_storage (toggle off and retry)"
        exit 1
    fi
    i=0
    while [ $i -lt "$MAX_DEVICES" ]; do
        LUN_DIR="$FUNC_PATH/lun.$i"
        mkdir -p "$LUN_DIR" 2>/dev/null || true
        echo 1 > "$LUN_DIR/removable" 2>/dev/null || true
        i=$((i + 1))
    done

    ln -s "$FUNC_PATH" "$CONFIG_PATH/$FUNC_NAME" 2>/dev/null || true

    i=$MAX_DEVICES
    while [ $i -le 31 ]; do
        STALE_DIR="$FUNC_PATH/lun.$i"
        if [ -d "$STALE_DIR" ]; then
            CONTENT=$(cat "$STALE_DIR/file" 2>/dev/null | tr -d '[:space:]')
            if [ -z "$CONTENT" ]; then
                rmdir "$STALE_DIR" 2>/dev/null || true
            fi
        fi
        i=$((i + 1))
    done
fi


# Enable aggressive RAM write-back cache only when user toggled it ON in Settings
if [ "$RAM_WRITE_CACHE" = "1" ]; then
    VM_ORIG_FILE="/data/local/tmp/.isodroid_orig_vm_dirty"
    if [ ! -f "$VM_ORIG_FILE" ]; then
        O_DB=$(cat /proc/sys/vm/dirty_bytes 2>/dev/null || echo 0)
        O_DBB=$(cat /proc/sys/vm/dirty_background_bytes 2>/dev/null || echo 0)
        O_DR=$(cat /proc/sys/vm/dirty_ratio 2>/dev/null || echo 20)
        O_DBR=$(cat /proc/sys/vm/dirty_background_ratio 2>/dev/null || echo 5)
        O_DE=$(cat /proc/sys/vm/dirty_expire_centisecs 2>/dev/null || echo 3000)
        O_DW=$(cat /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null || echo 500)
        printf '%s %s %s %s %s %s\n' "$O_DB" "$O_DBB" "$O_DR" "$O_DBR" "$O_DE" "$O_DW" > "$VM_ORIG_FILE" 2>/dev/null || true
    fi
    echo 0 > /proc/sys/vm/dirty_bytes 2>/dev/null || true
    echo 0 > /proc/sys/vm/dirty_background_bytes 2>/dev/null || true
    echo 60 > /proc/sys/vm/dirty_ratio 2>/dev/null || true
    echo 40 > /proc/sys/vm/dirty_background_ratio 2>/dev/null || true
    echo 3000 > /proc/sys/vm/dirty_expire_centisecs 2>/dev/null || true
    echo 500 > /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null || true
fi

if ! bind_gadget; then
    echo "Error: Could not bind USB controller (toggle off and retry)"
    exit 1
fi

await_live_gadget 15
RC=$?
if [ "$RC" -eq 0 ]; then
    echo "Success"
elif [ "$RC" -eq 2 ]; then
    echo "Success:waiting-host"
else
    echo "Error: Bind did not stick (unplug cable, enable, replug)"
    exit 1
fi
exit 0
