#!/system/bin/sh
# Shared helpers for ISOdroid USB gadget scripts (BOT + UASP dual-mode).
# Prepended by RootManager before every script; do NOT execute directly.

UASP_WWN="naa.6001405c3214b06a"
UASP_INITIATOR="naa.6001405c3214b06b"

gadget_log() {
    echo "[isodroid] $1" >&2
}

ensure_modules() {
    for mod in loop libcomposite usb_f_mass_storage target_core_mod target_core_file target_core_iblock usb_f_tcm; do
        modprobe "$mod" >/dev/null 2>&1 || true
    done
}

ensure_configfs() {
    if [ ! -d /sys/kernel/config/usb_gadget ] && [ ! -d /config/usb_gadget ]; then
        mount -t configfs configfs /sys/kernel/config >/dev/null 2>&1 || true
    fi
}

detect_config_root() {
    if [ -d /sys/kernel/config/usb_gadget ]; then
        CONFIG_ROOT=/sys/kernel/config
        return 0
    fi
    if [ -d /config/usb_gadget ]; then
        CONFIG_ROOT=/config
        return 0
    fi
    mount -t configfs configfs /sys/kernel/config >/dev/null 2>&1 || true
    if [ -d /sys/kernel/config/usb_gadget ]; then
        CONFIG_ROOT=/sys/kernel/config
        return 0
    fi
    if [ -d /config/usb_gadget ]; then
        CONFIG_ROOT=/config
        return 0
    fi
    return 1
}

detect_udc_name() {
    UDC_NAME=$(ls -1 /sys/class/udc 2>/dev/null | head -n1 | tr -d '[:space:]')
    if [ -z "$UDC_NAME" ]; then
        UDC_NAME=$(getprop sys.usb.controller 2>/dev/null | tr -d '[:space:]')
    fi
}

gadget_locate() {
    ensure_modules
    ensure_configfs
    if ! detect_config_root; then
        echo "Error: ConfigFS usb_gadget not found"
        return 1
    fi

    if [ -d "$CONFIG_ROOT/usb_gadget/g1" ]; then
        G_DIR="$CONFIG_ROOT/usb_gadget/g1"
    else
        FIRST=$(ls -1 "$CONFIG_ROOT/usb_gadget" 2>/dev/null | head -n1 | tr -d '[:space:]')
        if [ -z "$FIRST" ]; then
            echo "Error: No USB gadget found"
            return 1
        fi
        G_DIR="$CONFIG_ROOT/usb_gadget/$FIRST"
    fi

    EXISTING_FUNC=$(ls -1 "$G_DIR/functions" 2>/dev/null | grep '^mass_storage' | head -n1 | tr -d '[:space:]')
    if [ -n "$EXISTING_FUNC" ]; then
        FUNC_NAME="$EXISTING_FUNC"
    else
        FUNC_NAME="mass_storage.0"
    fi
    FUNC_PATH="$G_DIR/functions/$FUNC_NAME"

    EXISTING_TCM=$(ls -1 "$G_DIR/functions" 2>/dev/null | grep '^tcm' | head -n1 | tr -d '[:space:]')
    if [ -n "$EXISTING_TCM" ]; then
        TCM_FUNC_NAME="$EXISTING_TCM"
    else
        TCM_FUNC_NAME="tcm.0"
    fi
    TCM_FUNC_PATH="$G_DIR/functions/$TCM_FUNC_NAME"

    TARGET_ROOT="$CONFIG_ROOT/target"
    TPG_DIR="$TARGET_ROOT/usb_gadget/$UASP_WWN/tpgt_1"

    EXISTING_CFG=$(ls -1 "$G_DIR/configs" 2>/dev/null | head -n1 | tr -d '[:space:]')
    if [ -n "$EXISTING_CFG" ]; then
        CONFIG_NAME="$EXISTING_CFG"
    else
        CONFIG_NAME="b.1"
    fi
    CONFIG_PATH="$G_DIR/configs/$CONFIG_NAME"

    UDC_FILE="$G_DIR/UDC"
    detect_udc_name
    return 0
}

gadget_ensure_function() {
    mkdir -p "$FUNC_PATH" >/dev/null 2>&1 || true
    if [ ! -d "$FUNC_PATH" ]; then
        echo "Error: Could not set up mass_storage (unbind first)"
        return 1
    fi
    return 0
}

unbind_gadget() {
    if [ -f "$UDC_FILE" ]; then
        echo "" > "$UDC_FILE" 2>/dev/null || true
    fi
}

gadget_is_bound() {
    if [ -z "$UDC_NAME" ]; then return 1; fi
    CUR=$(cat "$UDC_FILE" 2>/dev/null | tr -d '[:space:]')
    [ -n "$CUR" ] && [ "$CUR" = "$UDC_NAME" ]
}

gadget_is_unbound() {
    CUR=$(cat "$UDC_FILE" 2>/dev/null | tr -d '[:space:]')
    [ -z "$CUR" ]
}

udc_state() {
    if [ -z "$UDC_NAME" ]; then return 1; fi
    cat "/sys/class/udc/$UDC_NAME/state" 2>/dev/null | tr -d '[:space:]'
}

udc_state_is() {
    CUR=$(udc_state) || return 1
    [ "$CUR" = "$1" ]
}

udc_state_changed_from() {
    CUR=$(udc_state) || return 1
    [ "$CUR" != "$1" ]
}

poll_until_success() {
    TENTHS=$1; shift
    while [ "$TENTHS" -gt 0 ]; do
        if "$@" >/dev/null 2>&1; then return 0; fi
        sleep 0.1 2>/dev/null || sleep 1
        TENTHS=$((TENTHS - 1))
    done
    return 1
}

uasp_link_present() {
    if [ -L "$CONFIG_PATH/$TCM_FUNC_NAME" ] || [ -L "$CONFIG_PATH/tcm.0" ]; then
        return 0
    fi
    for l in "$CONFIG_PATH"/*; do
        if [ -L "$l" ]; then
            T=$(readlink "$l" 2>/dev/null)
            case "$T" in
                *tcm*) return 0 ;;
            esac
        fi
    done
    return 1
}

our_link_present() {
    [ -L "$CONFIG_PATH/$FUNC_NAME" ] || [ -L "$CONFIG_PATH/f100" ] || [ -L "$CONFIG_PATH/mass_storage" ] || uasp_link_present
}

await_live_gadget() {
    TENTHS=$1
    BAD=0
    while [ "$TENTHS" -gt 0 ]; do
        if gadget_is_bound && our_link_present; then
            BAD=0
            if [ "$(udc_state)" = "configured" ]; then
                return 0
            fi
        else
            BAD=$((BAD + 1))
            if [ "$BAD" -ge 3 ]; then
                return 1
            fi
        fi
        sleep 0.1 2>/dev/null || sleep 1
        TENTHS=$((TENTHS - 1))
    done
    if gadget_is_bound && our_link_present; then
        return 2
    fi
    return 1
}

bind_gadget() {
    if [ -z "$UDC_NAME" ]; then
        echo "Error: No UDC controller found"
        return 1
    fi
    echo "$UDC_NAME" > "$UDC_FILE" 2>/dev/null || true
    if gadget_is_bound; then
        return 0
    fi
    echo "Error: Cannot bind UDC $UDC_NAME (controller busy)"
    return 1
}

find_free_lun() {
    MAX=$1
    i=0
    while [ $i -le "$MAX" ]; do
        if [ "$i" -eq 0 ] && [ -f "$FUNC_PATH/lun/file" ]; then
            NODE="$FUNC_PATH/lun/file"
        else
            NODE="$FUNC_PATH/lun.$i/file"
        fi
        if [ -f "$NODE" ]; then
            CONTENT=$(cat "$NODE" 2>/dev/null | tr -d '[:space:]')
            if [ -z "$CONTENT" ]; then
                echo "$i"
                return 0
            fi
        fi
        i=$((i + 1))
    done
    echo ""
    return 1
}

lun_dir_for() {
    IDX=$1
    if [ "$IDX" -eq 0 ] && [ -d "$FUNC_PATH/lun" ]; then
        echo "$FUNC_PATH/lun"
    else
        echo "$FUNC_PATH/lun.$IDX"
    fi
}

uasp_find_free_lun() {
    MAX=$1
    i=0
    while [ $i -le "$MAX" ]; do
        if [ ! -d "$TPG_DIR/lun/lun_$i" ]; then
            echo "$i"
            return 0
        fi
        i=$((i + 1))
    done
    echo ""
    return 1
}

uasp_cleanup_lun() {
    IDX=$1
    LDIR="$TPG_DIR/lun/lun_$IDX"
    if [ -d "$LDIR" ]; then
        for lnk in "$LDIR"/*; do
            if [ -L "$lnk" ]; then
                rm -f "$lnk" 2>/dev/null || true
            fi
        done
        rmdir "$LDIR" 2>/dev/null || true
    fi

    FDEV="$TARGET_ROOT/core/fileio_0/isodroid_lun$IDX"
    if [ -d "$FDEV" ]; then
        echo 0 > "$FDEV/enable" 2>/dev/null || true
        rmdir "$FDEV" 2>/dev/null || true
    fi

    IDEV="$TARGET_ROOT/core/iblock_0/isodroid_lun$IDX"
    if [ -d "$IDEV" ]; then
        LOOP_DEV=""
        if [ -f "$IDEV/info" ]; then
            LOOP_DEV=$(sed -n 's/.*udev_path: *\([^ ]*\).*/\1/p' "$IDEV/info" 2>/dev/null | head -n1)
        fi
        echo 0 > "$IDEV/enable" 2>/dev/null || true
        rmdir "$IDEV" 2>/dev/null || true
        case "$LOOP_DEV" in
            /dev/loop*|/dev/block/loop*)
                losetup -d "$LOOP_DEV" 2>/dev/null || true
                ;;
        esac
    fi
}

uasp_cleanup_all() {
    if [ -d "$TPG_DIR" ]; then
        echo 0 > "$TPG_DIR/enable" 2>/dev/null || true
    fi
    i=0
    while [ $i -le 31 ]; do
        uasp_cleanup_lun "$i"
        i=$((i + 1))
    done
    if [ -d "$TPG_DIR" ]; then
        echo NULL > "$TPG_DIR/nexus" 2>/dev/null || true
        rmdir "$TPG_DIR" 2>/dev/null || true
    fi
    if [ -d "$TARGET_ROOT/usb_gadget/$UASP_WWN" ]; then
        rmdir "$TARGET_ROOT/usb_gadget/$UASP_WWN" 2>/dev/null || true
    fi
}
