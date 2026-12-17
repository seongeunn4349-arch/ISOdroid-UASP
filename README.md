> **English** | [한국어](README.ko.md)

# ISOdroid UASP + BOT (Stable) — Dual-Mode USB Mass Storage / UASP App & Kernel Patching Guide

> [!NOTE]
> **Stable Release (`v1.1.0`)**: Verified on Galaxy S9 (`starlte`, Linux 4.9 `#45`, Android 17 / API 37) across **all 6 disk formats**, **16 simultaneous LUNs** in both BOT & UASP modes, Windows quick format, and automatic ADB recovery with zero storage warnings. Please back up your `boot.img` before applying kernel patches.

Based on [rodrig20/ISOdroid](https://github.com/rodrig20/ISOdroid), this repository provides a dual-mode Android app supporting both **BOT (`f_mass_storage`)** and **UASP (`f_tcm` / USB Attached SCSI Protocol)**, along with a complete **Linux kernel UASP enablement & patching guide**.

---

## 1. Is Root Required?

- **Yes, root is mandatory.** (KernelSU / KernelSU-Next / Magisk supported)
- Controlling Android USB gadgets requires direct root access to `/config/usb_gadget` (ConfigFS), `/config/target` (LIO Target Core), and the real storage path `/data/media/0/...` (to bypass Android 17+ FUSE restrictions for kernel `TCM_FILEIO` and `mkfs.*`).

---

## 2. App Features & Supported Formats (`ISOdroid_UASP.apk`)

- **Identical UI & settings layout to upstream ISOdroid**
- **Dual USB Transport Mode (`Settings → USB → USB transport`)**:
  - **BOT (`f_mass_storage`, Default)**: Works on almost any rooted AOSP kernel; achieves peak speed on Linux 4.9 (~410 MB/s Read / ~225 MB/s Write) and full BIOS/UEFI ISO boot compatibility.
  - **UASP (`f_tcm`)**: Includes `UASP buffered I/O` (`fd_buffered_io=1`) and `UASP write cache` (`emulate_write_cache=1`) toggles.
- **Android 17+ FUSE Path Translation**: Automatically maps `/sdcard/...` and `/storage/emulated/0/...` → `/data/media/0/...`
- **Windows `ssudbus2.sys` BSOD Avoidance**: Uses Linux Foundation VID/PID (`0x1d6b:0x0104`, `bcdUSB=0x0310`) instead of Samsung `0x04e8` so Windows loads native `UASPStor.sys` / `USBSTOR.sys`.

### Supported Disk Image Formats (Verified 6/6)

| Format | Device Tool | Windows Explorer | Linux / macOS | Notes |
| :--- | :--- | :---: | :---: | :--- |
| **exFAT** (`exfat`) | `mkfs.exfat` | Direct mount | Direct mount | Best for >4GB files & cross-platform |
| **FAT32** (`vfat32`) | `newfs_msdos` / `mkfs.vfat` | Direct mount | Direct mount | Best for UEFI / BIOS boot |
| **NTFS** (`ntfs`) | `mkfs.ntfs` (`-F -f`) | Direct mount | Read/Write | Native Windows filesystem |
| **ext4** (`ext4`) | `mkfs.ext4` / `mke2fs` | Disk Mgmt / WSL | Direct mount | Native Linux filesystem |
| **F2FS** (`f2fs`) | `make_f2fs` / `mkfs.f2fs` | Disk Mgmt / WSL | Direct mount | Flash-friendly Linux / Android filesystem |
| **RAW** (`none`) | `truncate` | Prompt to format | Partition manually | Unformatted blank disk image |

---

## Changelog & Bug Fixes

### `v1.1-beta`
- **Fixed F2FS detection (`probe_fs_tools.sh`)**: Added `make_f2fs` check alongside `mkfs.f2fs` so F2FS is properly detected on LineageOS/AOSP devices.
- **Fixed ADB auto-recovery (`turn_off_gadget.sh`)**: Removed `svc usb setFunctions mtp` clobbering `adb`; turning off the USB gadget now restores ADB automatically without replugging the USB cable.
- **Fixed BOT composite link conflict (`turn_on_gadget.sh`)**: Clears stale vendor composite links in BOT mode as well as UASP mode.
- **Fixed UASP force-eject (`force_eject_item.sh`)**: Properly disables `tpgt_1` and waits 1s before cleaning up LUNs.
- **Fixed transport mode mismatch (`SettingsScreen.kt`, `mount_item.sh`)**: Locks `USB transport` while the gadget is active and auto-detects the active BOT/UASP link in `mount_item.sh`.
- **Fixed Android 17+ FUSE path validation (`validate_path.sh`)**: Maps `/sdcard/*` and `/storage/emulated/0/*` to `/data/media/0/*`.
- **Verified**: Passed full E2E BOT + UASP mount/eject/ADB-recovery cycle on Galaxy S9 (`#45` kernel) with zero Windows storage warnings.

### `v1.0-beta`
- Initial Beta release of `ISOdroid-UASP` dual-mode app and Linux 4.9 DWC3/`f_tcm` kernel patching guide.

---

## 3. Required Kernel Kconfig Options

To use UASP mode, enable the following options in your kernel `defconfig`:

```kconfig
# UASP (USB Attached SCSI) Gadget + LIO Target Core
CONFIG_USB_CONFIGFS=y
CONFIG_USB_F_TCM=y
CONFIG_USB_CONFIGFS_F_TCM=y
CONFIG_TARGET_CORE=y
CONFIG_TCM_FILEIO=y

# Keep standard BOT mode (coexists cleanly with f_tcm)
CONFIG_USB_CONFIGFS_MASS_STORAGE=y

# USB 3.0/3.1 SuperSpeed Controller (DWC3)
CONFIG_USB_DWC3=y
CONFIG_USB_DWC3_DUAL_ROLE=y
```

### Pre-Patch Checklist
1. Verify `drivers/usb/gadget/function/f_tcm.c` exists in your kernel tree.
2. Verify `drivers/usb/dwc3/gadget.c` has `stream_capable` / `DEPEVT_STREAMEVT` support and your SoC glue (`dwc3-*.c`) does not disable bulk streams.
3. `USB_CONFIGFS_MASS_STORAGE` and `USB_CONFIGFS_F_TCM` do not conflict in ConfigFS.

---

## 4. Kernel Patching Guide (Linux 4.9 / DWC3)

Simply enabling the Kconfig options on Linux 4.9 mobile kernels (such as Exynos 9810 DWC3) causes **ADB `offline`, Windows BSOD, mount hangs, and infinite Windows Format loops**. Apply the following 4 patches (all included in `patches/S9_Exynos9810_UASP_fix_45.patch`):

### ① `drivers/usb/gadget/function/f_fs.c` — Fix ADB `offline`
- Fix the SuperSpeed descriptor pointer arithmetic bug `ds + USB_DT_ENDPOINT_SIZE` → `((u8 *)ds + ds->bLength)` so `ffs.adb` does not read garbage memory and falsely enable `dep->stream_capable`.

### ② `drivers/usb/dwc3/gadget.c` & `core.h` — Fix DWC3 Bulk Streams
- `dwc3_gadget_set_ep_config()`: Enable `DWC3_DEPCFG_XFER_COMPLETE_EN | DWC3_DEPCFG_XFER_NOT_READY_EN` on `stream_capable` bulk endpoints and disable `DWC3_DEPCFG_XFER_IN_PROGRESS_EN`.
- `dwc3_prepare_one_trb()`: Set `DWC3_TRB_CTRL_LST` and clear `DWC3_TRB_CTRL_CSP` on the last TRB of a stream transfer.
- `__dwc3_gadget_kick_transfer()`: Pass `req->request.stream_id` in `STARTTRANSFER`, and fix the U1/U2/U3 link wakeup check in `dwc3_send_gadget_ep_cmd()` to `(cmd & 0xf) == DWC3_DEPCMD_STARTTRANSFER`.
- Add a 100ms `stream_timer` and `last_resource_index` recovery for `DEPEVT_TRANSFER_NO_RESOURCE (-22)`.
- Do **not** issue forced `ENDTRANSFER` inside `DEPEVT_STREAMEVT_NOTFOUND`.

### ③ `drivers/usb/gadget/function/f_tcm.c` & `tcm.h` — Fix UASP Protocol, Format & Performance
- Implement `tcm_get_alt()` callback (prevents `composite.c` from rejecting `SET_INTERFACE(alt=1)` with `-EOPNOTSUPP`).
- Update `uasp_set_alt()` to use `config_ep_by_speed_and_alt(..., USB_G_ALT_INT_UAS)` and `gadget->speed >= USB_SPEED_SUPER`.
- In `usbg_prepare_w_request()`: Use a 1024B-aligned OUT bounce buffer whenever `se_cmd->data_length % maxp != 0` (fixes 512B MBR/GPT and 16,896B backup GPT writes during Windows Format).
- In `get_cmd_dir()`: Add Windows Format SCSI opcodes (`UNMAP`, `WRITE_SAME`, `WRITE_SAME_16`, `0x8e`, `SYNCHRONIZE_CACHE_16`, `VERIFY_16`, `FORMAT_UNIT`, `LOG_SENSE`).
- In `usbg_data_write_cmpl()` / `uasp_send_write_request()`: Always call `complete(&cmd->write_complete)` on error, add a 10s timeout + `usb_ep_dequeue()`, and free cleanly to prevent unmount deadlocks and watchdog reboots.
- **Performance**: Set `bMaxBurst = 15`, pipeline `ep_cmd` immediately in `uasp_cmd_complete()` for SuperSpeed streams (QD=16), and configure `tpg->workqueue` with `WQ_HIGHPRI | WQ_MEM_RECLAIM | WQ_CPU_INTENSIVE` (8 workers pinned to the USB3 IRQ big core).

### ④ `drivers/target/target_core_transport.c` & `target_core_file.c` — 4K Latency Optimization
- Add `WQ_HIGHPRI` to `target_completion_wq`.
- Use a stack-allocated `struct bio_vec stack_bvec[16]` in `fd_do_rw()` for transfers ≤ 16 SG entries (4KB–64KB) to eliminate per-I/O `kcalloc`/`kfree`.

### Applying the Patch
```bash
cd /path/to/your/kernel
git apply --check patches/S9_Exynos9810_UASP_fix_45.patch
git apply patches/S9_Exynos9810_UASP_fix_45.patch
```

---

## 5. Building the App

```bash
./gradlew assembleDebug
# Output: app/build/outputs/apk/debug/app-debug.apk
```

---

## Credits / License

- Built upon [rodrig20/ISOdroid](https://github.com/rodrig20/ISOdroid).
