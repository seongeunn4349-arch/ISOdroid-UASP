#!/system/bin/sh
# Restore Android USB mode (MTP/ADB) immediately without rebooting.

gadget_locate || exit 1

for f in "$FUNC_PATH"/lun*/file; do
    if [ -f "$f" ]; then
        echo "" > "$f" 2>/dev/null || true
    fi
done

OLD_STATE=$(udc_state)
unbind_gadget
poll_until_success 5 udc_state_changed_from "$OLD_STATE" || true

for l in "$CONFIG_PATH"/*; do
    if [ -L "$l" ]; then
        T=$(readlink "$l" 2>/dev/null)
        case "$T" in
            *mass_storage*|*tcm*) rm "$l" 2>/dev/null || true ;;
        esac
    fi
done
rm -f "$CONFIG_PATH/f100" 2>/dev/null || true

uasp_cleanup_all

ORIG_FILE="/data/local/tmp/.isodroid_orig_usb_ids"
if [ -f "$ORIG_FILE" ]; then
    read OV OP OC OS OPR < "$ORIG_FILE" 2>/dev/null || true
    [ -n "$OV" ] && echo "$OV" > "$G_DIR/idVendor" 2>/dev/null || true
    [ -n "$OP" ] && echo "$OP" > "$G_DIR/idProduct" 2>/dev/null || true
    [ -n "$OC" ] && echo "$OC" > "$G_DIR/bDeviceClass" 2>/dev/null || true
    [ -n "$OS" ] && echo "$OS" > "$G_DIR/bDeviceSubClass" 2>/dev/null || true
    [ -n "$OPR" ] && echo "$OPR" > "$G_DIR/bDeviceProtocol" 2>/dev/null || true
fi

if [ -d "$CONFIG_ROOT/usb_gadget/g2" ]; then
    echo "" > "$CONFIG_ROOT/usb_gadget/g2/UDC" 2>/dev/null || true
    rm -f "$CONFIG_ROOT/usb_gadget/g2/configs/"*/* 2>/dev/null || true
    rmdir "$CONFIG_ROOT/usb_gadget/g2/functions/mass_storage.0/lun."* 2>/dev/null || true
    rmdir "$CONFIG_ROOT/usb_gadget/g2/functions/mass_storage.0" 2>/dev/null || true
    rmdir "$CONFIG_ROOT/usb_gadget/g2/functions" "$CONFIG_ROOT/usb_gadget/g2/configs/b.1" "$CONFIG_ROOT/usb_gadget/g2/configs" "$CONFIG_ROOT/usb_gadget/g2/strings/0x409" "$CONFIG_ROOT/usb_gadget/g2/strings" "$CONFIG_ROOT/usb_gadget/g2" 2>/dev/null || true
fi

RESTORE_CFG=$(getprop persist.sys.usb.config 2>/dev/null | tr -d '[:space:]')
if [ -z "$RESTORE_CFG" ] || [ "$RESTORE_CFG" = "none" ]; then
    RESTORE_CFG="mtp,adb"
fi

setprop sys.usb.config uas_test 2>/dev/null || true
sleep 0.3 2>/dev/null || sleep 1

# Pre-link mtp and ffs.adb BEFORE init runs 'write .../UDC' so init never hits -EINVAL (-22)
MTP_FUNC=$(ls -1d "$G_DIR/functions"/mtp* 2>/dev/null | head -n1)
ADB_FUNC="$G_DIR/functions/ffs.adb"
case "$RESTORE_CFG" in
    *mtp*)
        [ -n "$MTP_FUNC" ] && [ -d "$MTP_FUNC" ] && [ ! -e "$CONFIG_PATH/f1" ] && ln -s "$MTP_FUNC" "$CONFIG_PATH/f1" 2>/dev/null || true
        ;;
esac
case "$RESTORE_CFG" in
    *adb*)
        [ -d "$ADB_FUNC" ] && [ ! -e "$CONFIG_PATH/f2" ] && ln -s "$ADB_FUNC" "$CONFIG_PATH/f2" 2>/dev/null || true
        setprop ctl.restart adbd 2>/dev/null || true
        # Wait briefly for adbd to open ffs ep0 (sys.usb.ffs.ready=1)
        i=0
        while [ $i -lt 20 ]; do
            [ "$(getprop sys.usb.ffs.ready 2>/dev/null)" = "1" ] && break
            sleep 0.1 2>/dev/null || sleep 1
            i=$((i + 1))
        done
        ;;
esac

setprop sys.usb.config "$RESTORE_CFG" 2>/dev/null || true
svc usb setFunctions mtp 2>/dev/null || true
sleep 0.8 2>/dev/null || sleep 1

if gadget_is_unbound; then
    bind_gadget >/dev/null 2>&1 || true
fi
echo "Success"
