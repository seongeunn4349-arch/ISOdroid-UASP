#!/system/bin/sh
# Restore Android USB mode (MTP/ADB) immediately without rebooting.

gadget_locate || exit 1

sync 2>/dev/null || true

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

# Clear stale links before restoring Android's standard ConfigFS functions.
for l in "$CONFIG_PATH"/*; do
    [ -L "$l" ] && rm -f "$l" 2>/dev/null || true
done

# Re-link all standard Android USB functions (mtp, ptp, rndis, acm, ffs.adb, etc.)
# so Samsung CONFIG_USB_CONFIGFS_UEVENT (gi->linked_func) and AOSP init can freely
# switch to File Transfer (MTP) / PTP / RNDIS / ADB without needing a reboot.
for fn_dir in "$G_DIR/functions"/mtp* "$G_DIR/functions"/ptp* "$G_DIR/functions"/rndis* "$G_DIR/functions"/acm* "$G_DIR/functions"/midi* "$G_DIR/functions"/accessory* "$G_DIR/functions/ffs.adb"; do
    if [ -d "$fn_dir" ]; then
        fn_name=$(basename "$fn_dir")
        ln -s "$fn_dir" "$CONFIG_PATH/$fn_name" 2>/dev/null || true
    fi
done

RESTORE_CFG=$(getprop persist.sys.usb.config 2>/dev/null | tr -d '[:space:]')
if [ -z "$RESTORE_CFG" ] || [ "$RESTORE_CFG" = "none" ] || [ "$RESTORE_CFG" = "uas_test" ]; then
    RESTORE_CFG="mtp,adb"
fi

# Bounce sys.usb.config through none so init re-applies functions_store cleanly
setprop sys.usb.config none 2>/dev/null || true
sleep 1
setprop sys.usb.config "$RESTORE_CFG" 2>/dev/null || true
sleep 1

if gadget_is_unbound; then
    bind_gadget >/dev/null 2>&1 || true
fi

VM_ORIG_FILE="/data/local/tmp/.isodroid_orig_vm_dirty"
if [ -f "$VM_ORIG_FILE" ]; then
    read O_DB O_DBB O_DR O_DBR O_DE O_DW < "$VM_ORIG_FILE" 2>/dev/null || true
    if [ -n "$O_DB" ] && [ "$O_DB" -gt 0 ] 2>/dev/null; then
        echo "$O_DB" > /proc/sys/vm/dirty_bytes 2>/dev/null || true
    elif [ -n "$O_DR" ]; then
        echo 0 > /proc/sys/vm/dirty_bytes 2>/dev/null || true
        echo "$O_DR" > /proc/sys/vm/dirty_ratio 2>/dev/null || true
    fi
    if [ -n "$O_DBB" ] && [ "$O_DBB" -gt 0 ] 2>/dev/null; then
        echo "$O_DBB" > /proc/sys/vm/dirty_background_bytes 2>/dev/null || true
    elif [ -n "$O_DBR" ]; then
        echo 0 > /proc/sys/vm/dirty_background_bytes 2>/dev/null || true
        echo "$O_DBR" > /proc/sys/vm/dirty_background_ratio 2>/dev/null || true
    fi
    [ -n "$O_DE" ] && echo "$O_DE" > /proc/sys/vm/dirty_expire_centisecs 2>/dev/null || true
    [ -n "$O_DW" ] && echo "$O_DW" > /proc/sys/vm/dirty_writeback_centisecs 2>/dev/null || true
    rm -f "$VM_ORIG_FILE" 2>/dev/null || true
fi

echo "Success"
