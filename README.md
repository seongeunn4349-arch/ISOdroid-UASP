> **English** | [한국어](README.ko.md)

# ISOdroid UASP + BOT (Beta) — Dual-Mode USB Mass Storage / UASP App & Kernel Patching Guide

> [!NOTE]
> **Beta Release (`v1.1.0-beta`)**: While **Galaxy S9 (`starlte`, Linux 4.9 `#45`)** is fully verified and released as **Stable** in [`S9-AOSP-UASP-Kernel`](https://github.com/seongeunn4349-arch/S9-AOSP-UASP-Kernel), **this generic app & kernel patching guide remains in Beta**. On other SoCs or newer kernel versions (e.g., Linux 4.19+ / non-Exynos DWC3 glue), UASP mode may fail to enumerate or require device-specific DWC3 adjustments (BOT mode generally works across devices). Please back up your `boot.img` before applying kernel patches.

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

### Real-World CrystalDiskMark Proof (Galaxy S9 `starlte`, UFS 2.1, Kernel `#45`)

| Mode | SEQ1M Q8T1 (R / W) | **RND4K Q32T1 (R / W)** | RND4K Q1T1 (R / W) |
| :--- | :---: | :---: | :---: |
| **BOT (`f_mass_storage`)** | **415.03 / 225.97 MB/s** | 27.32 / 27.34 MB/s | **27.18 / 27.19 MB/s** |
| **UASP (`f_tcm`)** | 236.24 / **230.00 MB/s** | **84.89 / 74.96 MB/s (3.1× BOT!)** | 24.31 / 26.38 MB/s |

| BOT (`f_mass_storage`) | UASP (`f_tcm`, Kernel `#45`) |
| :---: | :---: |
| ![BOT CrystalDiskMark](docs/images/bench_bot.png) | ![UASP CrystalDiskMark](docs/images/bench_uasp.png) |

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
# Increase BOT pipeline buffers from default 2 -> 16 (required for 400+ MB/s sequential speed)
CONFIG_USB_GADGET_STORAGE_NUM_BUFFERS=16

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

Simply enabling the Kconfig options on Linux 4.9 mobile kernels (such as Exynos 9810 DWC3) causes **ADB `offline`, Windows BSOD, mount hangs, and infinite Windows Format loops**. Apply the following 5 patches (UASP fixes are included in `patches/S9_Exynos9810_UASP_fix_45.patch`; patch ⑤ is required on **all** kernel versions — 4.9, 4.19, 5.x, 6.x — to unlock 400+ MB/s BOT throughput):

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

### ④ `drivers/target/target_core_transport.c` & `target_core_file.c` — 4K Latency & Readahead Optimization
- Add `WQ_HIGHPRI` to `target_completion_wq`.
- Use a stack-allocated `struct bio_vec stack_bvec[16]` in `fd_do_rw()` for transfers ≤ 16 SG entries (4KB–64KB) to eliminate per-I/O `kcalloc`/`kfree`.
- In `fd_configure_device()`: Set `file->f_ra.ra_pages = 1024;` (4 MB VFS readahead) for high-speed sequential streaming.

### ⑤ `drivers/usb/gadget/function/storage_common.h`, `storage_common.c` & `f_mass_storage.c` — BOT 400+ MB/s Speed Optimization
> **Why BOT caps at ~200–300 MB/s on stock kernels:** Stock Linux `f_mass_storage` uses tiny `16 KB` buffers (`FSG_BUFLEN`) with only `2` pipeline slots (`NUM_BUFFERS=2`), routes `/storage/emulated/0/` through Android's slow FUSE daemon, and lets the worker thread run on LITTLE cores with CPU deep-idle latency. Apply these 4 tweaks to hit **400+ MB/s** on USB 3.0 SuperSpeed (works on **Linux 4.9, 4.19, 5.x, and 6.x**):
- **`storage_common.h`**: Change `#define FSG_BUFLEN ((u32)16384)` → **`((u32)65536)`** (64 KB chunks, 4× larger).
- **`.config` / `defconfig`**: Set **`CONFIG_USB_GADGET_STORAGE_NUM_BUFFERS=16`** (default `2` → 8× deeper USB pipeline).
- **`storage_common.c` (`fsg_lun_open`)**:
  - **Android FUSE bypass**: Rewrite `/storage/emulated/<id>/...` → `/data/media/<id>/...` when opening backing files directly in kernel space (with fallback to original path).
  - **4 MB VFS Readahead**: Set `filp->f_ra.ra_pages = 1024;`.
  - **>4 GB ISO support**: Remove the legacy `256*60*75` CDROM sector cap.
- **`f_mass_storage.c`**:
  - In `fsg_main_thread()`: Elevate worker thread to `SCHED_FIFO` (priority `1`) and pin to Big/Prime CPU cores (`CPU 4–7`).
  - In `do_read()` / `do_write()`: Kick `pm_qos_update_request_timeout(&fsg_qos_dma, 0, 1500000)` (`PM_QOS_CPU_DMA_LATENCY = 0`) to prevent CPU deep-idle USB IRQ latency spikes.
  - In `do_synchronize_cache()`: Return `0` immediately when `curlun->nofua` is set to avoid redundant `fsync` stalls.

### Applying the Patch (Linux 4.9 Kernels)
```bash
cd /path/to/your/kernel
git apply --check patches/S9_Exynos9810_UASP_fix_45.patch
git apply patches/S9_Exynos9810_UASP_fix_45.patch
```

---

## 5. Kernel Version Guide (Linux 4.9 vs Modern 5.10–6.6+ GKI) & What NOT to Do

### Linux 4.9 Legacy Kernels
- The included `patches/S9_Exynos9810_UASP_fix_45.patch` is built for **Linux 4.9 (DWC3 + `f_tcm`)**.
- On **Exynos 9810 Linux 4.9** kernels, it applies cleanly with `git apply`.
- On **other SoC Linux 4.9** kernels (Qualcomm/MediaTek/other Exynos), `f_fs.c`, `f_tcm.c`, `tcm.h`, `target_core_file.c`, and `target_core_transport.c` are mostly identical, while `dwc3/gadget.c` may require minor manual merge depending on vendor backports.

### Modern Kernels (Linux 5.4 / 5.10 / 5.15 / 6.1 / 6.6+ GKI)
- **Do NOT blindly `git apply` the 4.9 patch on 5.10–6.6+ kernels** — line numbers and DWC3 internal state machines have changed significantly.
- **Good news**: Most bugs we had to fix in Linux 4.9 (`f_fs.c` descriptor pointer bug, `f_tcm.c` `tcm_get_alt` & SCSI opcodes, `dwc3` Bulk Stream `LST`/`XFER_COMPLETE`/link wakeup) are **already fixed upstream** in Linux 5.10+.
- On modern kernels, enabling the **Kconfig options in Section 3** (`=y` or `=m`) is usually enough to get UASP working right away. Optionally check:
  - SoC glue code (`dwc3-*.c`) does not disable bulk streams (`stream_capable`).
  - `f_tcm.c`: `bMaxBurst = 15` and SuperSpeed `ep_cmd` pipelining in `uasp_cmd_complete()` for higher throughput.
- **`ISOdroid_UASP.apk` itself is kernel-version agnostic** and works across Linux 4.9 through 6.6+ GKI.

### What NOT to Do (Especially on Modern / GKI Kernels)
1. **Do NOT force-apply Linux 4.9 DWC3 workarounds onto Linux 5.10–6.6+**: Modern `dwc3` already handles `DWC3_EP_END_TRANSFER_PENDING` and stream transitions properly; pasting 4.9 `stream_timer` / `ENDTRANSFER` workarounds can break the modern DWC3 state machine.
2. **Do NOT break KMI (Kernel Module Interface) ABI on GKI kernels**: Avoid adding custom fields to core structs (e.g., `struct dwc3_ep`, `struct usbg_cmd`) on GKI kernels where vendor `.ko` modules depend on strict struct layouts.
3. **Do NOT enable `is_nonrot=1` on `fileio_0` backstores**: Advertising SSD/TRIM/UNMAP on `TCM_FILEIO` can trigger Windows Format compatibility issues.
4. **Do NOT bind UASP under vendor-specific VID/PIDs (e.g., Samsung `0x04e8`)**: Vendor Windows drivers (such as `ssudbus2.sys`) can intercept UASP descriptors and cause BSOD. Keep standard Linux Foundation `0x1d6b:0x0104` (`bcdUSB=0x0310`).
5. **Do NOT pass Android 11+ FUSE paths (`/sdcard/...`) directly to `fileio_0`**: Always resolve to `/data/media/0/...` (handled automatically by `ISOdroid_UASP.apk`).

---

## 6. Building the App

```bash
./gradlew assembleDebug
# Output: app/build/outputs/apk/debug/app-debug.apk
```

---

## Credits / License

- Built upon [rodrig20/ISOdroid](https://github.com/rodrig20/ISOdroid).
