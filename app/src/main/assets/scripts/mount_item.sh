#!/system/bin/sh
# Mount a file (ISO/disk image) to a free LUN in BOT or UASP mode.

FILE_PATH=$1
DISPLAY_NAME=$2
MODE=$3
ACTUAL_FILE_PATH=$4
MAX_INDEX=$5
ARG_RO=$6
ARG_CDROM=$7
TRANSPORT_MODE=${8:-uasp}
UASP_BUFFERED_IO=${9:-1}
UASP_WRITE_CACHE=${10:-1}
RAM_WRITE_CACHE=${11:-0}

case "$MAX_INDEX" in
    ''|*[!0-9]*) MAX_INDEX=0 ;;
esac

gadget_locate || exit 1

if ! gadget_is_bound; then
    echo "Error: Gadget is not bound, toggle USB gadget off and on again"
    exit 1
fi

if uasp_link_present; then
    TRANSPORT_MODE="uasp"
elif [ -L "$CONFIG_PATH/$FUNC_NAME" ] || [ -L "$CONFIG_PATH/mass_storage.0" ]; then
    TRANSPORT_MODE="bot"
fi

if [ -n "$ACTUAL_FILE_PATH" ]; then
    BACKING="$ACTUAL_FILE_PATH"
else
    BACKING="$FILE_PATH"
fi
case "$BACKING" in
    /sdcard/*) BACKING="/data/media/0/${BACKING#/sdcard/}" ;;
    /storage/emulated/0/*) BACKING="/data/media/0/${BACKING#/storage/emulated/0/}" ;;
esac
if [ ! -f "$BACKING" ] && [ ! -b "$BACKING" ]; then
    echo "Error: Backing file not found: $BACKING"
    exit 1
fi

if [ "$ARG_CDROM" = "1" ]; then
    CDROM_VALUE=1
else
    CDROM_VALUE=0
fi
if [ -n "$ARG_RO" ]; then
    case "$ARG_RO" in
        0) RO_VALUE=0 ;;
        *) RO_VALUE=1 ;;
    esac
elif [ "$MODE" = "Disk" ] || [ "$MODE" = "disk" ]; then
    RO_VALUE=0
else
    RO_VALUE=1
fi
if [ "$CDROM_VALUE" = "1" ]; then
    RO_VALUE=1
fi

if [ "$TRANSPORT_MODE" = "uasp" ]; then
    if [ ! -d "$TPG_DIR" ]; then
        echo "Error: UASP gadget is off, enable USB gadget first"
        exit 1
    fi

    SELECTED_LUN=$(uasp_find_free_lun "$MAX_INDEX" 2>/dev/null)
    if [ -z "$SELECTED_LUN" ]; then
        echo "Error: No free UASP slots"
        exit 1
    fi

    unbind_gadget
    echo 0 > "$TPG_DIR/enable" 2>/dev/null || true
    sleep 1

    BACKSTORE_LINK=""
    if [ -b "$BACKING" ]; then
        mkdir -p "$TARGET_ROOT/core/iblock_0/isodroid_lun$SELECTED_LUN" 2>/dev/null || true
        BACKSTORE_LINK="$TARGET_ROOT/core/iblock_0/isodroid_lun$SELECTED_LUN"
        echo "udev_path=$BACKING" > "$BACKSTORE_LINK/control" 2>/dev/null || true
        if ! echo 1 > "$BACKSTORE_LINK/enable" 2>/dev/null; then
            rmdir "$BACKSTORE_LINK" 2>/dev/null || true
            echo 1 > "$TPG_DIR/enable" 2>/dev/null || true; bind_gadget >/dev/null 2>&1 || true
            echo "Error: UASP iblock failed for $BACKING"
            exit 1
        fi
    else
        ATTACHED_LOOP=""
        if [ "$RO_VALUE" = "1" ] && [ -d "$TARGET_ROOT/core/iblock_0" ] || [ "$RO_VALUE" = "1" ]; then
            ATTACHED_LOOP=$(losetup -f -r --show "$BACKING" 2>/dev/null || true)
        fi
        if [ -n "$ATTACHED_LOOP" ] && [ -b "$ATTACHED_LOOP" ]; then
            mkdir -p "$TARGET_ROOT/core/iblock_0/isodroid_lun$SELECTED_LUN" 2>/dev/null || true
            BACKSTORE_LINK="$TARGET_ROOT/core/iblock_0/isodroid_lun$SELECTED_LUN"
            echo "udev_path=$ATTACHED_LOOP" > "$BACKSTORE_LINK/control" 2>/dev/null || true
                if ! echo 1 > "$BACKSTORE_LINK/enable" 2>/dev/null; then
                rmdir "$BACKSTORE_LINK" 2>/dev/null || true
                losetup -d "$ATTACHED_LOOP" 2>/dev/null || true
                BACKSTORE_LINK=""
            fi
        fi

        if [ -z "$BACKSTORE_LINK" ]; then
            SIZE_BYTES=$(stat -c %s "$BACKING" 2>/dev/null || toybox stat -c %s "$BACKING" 2>/dev/null || ls -lL "$BACKING" 2>/dev/null | awk '{print $5}')
            SIZE_BYTES=$(printf '%s' "$SIZE_BYTES" | tr -cd '0-9')
            case "$SIZE_BYTES" in
                ''|0)
                    echo 1 > "$TPG_DIR/enable" 2>/dev/null || true; bind_gadget >/dev/null 2>&1 || true
                    echo "Error: Could not determine size of $BACKING"
                    exit 1
                    ;;
            esac
            mkdir -p "$TARGET_ROOT/core/fileio_0/isodroid_lun$SELECTED_LUN" 2>/dev/null || true
            BACKSTORE_LINK="$TARGET_ROOT/core/fileio_0/isodroid_lun$SELECTED_LUN"
            if [ "$UASP_BUFFERED_IO" = "1" ]; then
                echo "fd_dev_name=$BACKING,fd_dev_size=$SIZE_BYTES,fd_buffered_io=1" > "$BACKSTORE_LINK/control" 2>/dev/null || true
            else
                echo "fd_dev_name=$BACKING,fd_dev_size=$SIZE_BYTES" > "$BACKSTORE_LINK/control" 2>/dev/null || true
            fi
            echo "$UASP_WRITE_CACHE" > "$BACKSTORE_LINK/attrib/emulate_write_cache" 2>/dev/null || true
            [ -e "$BACKSTORE_LINK/attrib/optimal_sectors" ] && echo 1024 > "$BACKSTORE_LINK/attrib/optimal_sectors" 2>/dev/null || true
            [ -e "/sys/block/sda/queue/read_ahead_kb" ] && echo 2048 > /sys/block/sda/queue/read_ahead_kb 2>/dev/null || true
            [ -e "$TPG_DIR/attrib/demo_mode_write_protect" ] && echo "$RO_VALUE" > "$TPG_DIR/attrib/demo_mode_write_protect" 2>/dev/null || true
                if ! echo 1 > "$BACKSTORE_LINK/enable" 2>/dev/null; then
                rmdir "$BACKSTORE_LINK" 2>/dev/null || true
                echo 1 > "$TPG_DIR/enable" 2>/dev/null || true; bind_gadget >/dev/null 2>&1 || true
                echo "Error: UASP fileio failed for $BACKING"
                exit 1
            fi
        fi
    fi

    mkdir -p "$TPG_DIR/lun/lun_$SELECTED_LUN" 2>/dev/null || true
    if ! ln -s "$BACKSTORE_LINK" "$TPG_DIR/lun/lun_$SELECTED_LUN/isodroid_lun$SELECTED_LUN" 2>/dev/null; then
        uasp_cleanup_lun "$SELECTED_LUN"
        echo 1 > "$TPG_DIR/enable" 2>/dev/null || true; bind_gadget >/dev/null 2>&1 || true
        echo "Error: Could not link UASP LUN $SELECTED_LUN"
        exit 1
    fi

    echo 1 > "$TPG_DIR/enable" 2>/dev/null || true
    if ! bind_gadget; then
        echo "Error: Could not re-bind USB controller after UASP mount"
        exit 1
    fi
    await_live_gadget 10 >/dev/null 2>&1 || true
    echo "Success:$SELECTED_LUN"
    exit 0
fi

if [ ! -d "$FUNC_PATH" ]; then
    echo "Error: Gadget is off, enable USB gadget first"
    exit 1
fi

SELECTED_LUN=$(find_free_lun "$MAX_INDEX" 2>/dev/null)
if [ -z "$SELECTED_LUN" ]; then
    echo "Error: No free slots"
    exit 1
fi
TARGET=$(lun_dir_for "$SELECTED_LUN")
FILE_NODE="$TARGET/file"

echo "" > "$FILE_NODE" 2>/dev/null || true
echo "$RO_VALUE" > "$TARGET/ro" 2>/dev/null || true
echo 1 > "$TARGET/removable" 2>/dev/null || true
echo "$CDROM_VALUE" > "$TARGET/cdrom" 2>/dev/null || true
echo "$RAM_WRITE_CACHE" > "$TARGET/nofua" 2>/dev/null || true
printf '%s' "$DISPLAY_NAME" 2>/dev/null | cut -c1-16 > "$TARGET/inquiry_string" 2>/dev/null || true

if echo "$BACKING" > "$FILE_NODE" 2>/dev/null; then
    echo "Success:$SELECTED_LUN"
else
    echo "Error: Host locked this LUN (eject/unmount on the PC first, then retry)"
    exit 1
fi
