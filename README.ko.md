> [English](README.md) | **한국어**

# ISOdroid UASP + BOT (Beta) — 듀얼 모드 USB Mass Storage / UASP 앱 및 커널 패치 가이드

> [!NOTE]
> **베타 버전 (`v1.1.0-beta`)**: **Galaxy S9 (`starlte`, Linux 4.9 `#45`) 전용 커널([`S9-AOSP-UASP-Kernel`](https://github.com/seongeunn4349-arch/S9-AOSP-UASP-Kernel))은 Stable로 유지**되지만, **범용 앱 및 커널 패치 가이드 저장소는 Beta로 전환**되었습니다. 타 기기/타 SoC 또는 Linux 4.19+ 커널에서는 벤더 DWC3 글루 차이로 UASP 모드가 정상 동작하지 않거나 추가 패치가 필요할 수 있습니다(BOT 모드는 대부분 정상 동작). 커널 패치 적용 전 반드시 기존 `boot.img`를 백업하세요.

[rodrig20/ISOdroid](https://github.com/rodrig20/ISOdroid)를 기반으로, 기존 **BOT (`f_mass_storage`)** 뿐만 아니라 **UASP (`f_tcm` / USB Attached SCSI Protocol)**까지 완벽하게 지원하는 듀얼 모드 Android 앱과 **Linux 커널 UASP 활성화/패치 가이드**입니다.

---

## 1. 루팅이 필요한가요?

- **네, 루팅이 필수입니다.** (KernelSU / KernelSU-Next / Magisk 지원)
- Android에서 USB 가젯을 제어하려면 `/config/usb_gadget` (ConfigFS)와 `/config/target` (LIO Target Core), 그리고 Android 17+ FUSE 우회 경로(`/data/media/0/...`)에 루트 권한으로 직접 접근해야 하기 때문입니다.

---

## 2. 앱 주요 기능 및 지원 포맷 (`ISOdroid_UASP.apk`)

- **ISOdroid 원본과 동일한 UI / 설정 구조**
- **듀얼 전송 모드 (`설정 → USB → USB transport`)**:
  - **BOT (`f_mass_storage`, 기본값)**: 대부분의 AOSP 커널에서 바로 동작, Linux 4.9에서 최고 속도(~410 MB/s R / ~225 MB/s W) 및 BIOS/UEFI ISO 부팅 호환
  - **UASP (`f_tcm`)**: `UASP buffered I/O` (`fd_buffered_io=1`) 및 `UASP write cache` (`emulate_write_cache=1`) 스위치 지원
- **Android 17+ FUSE 경로 자동 변환**: `/sdcard/...` → `/data/media/0/...` (커널 `TCM_FILEIO` 및 `mkfs.*` 오류 방지)
- **Windows `ssudbus2.sys` BSOD 회피**: Samsung VID(`0x04e8`) 대신 Linux Foundation VID/PID(`0x1d6b:0x0104`, `bcdUSB=0x0310`) 사용

### 실측 CrystalDiskMark 비교 (Galaxy S9 `starlte`, UFS 2.1, 커널 `#45`)

| 모드 | SEQ1M Q8T1 (읽기 / 쓰기) | **RND4K Q32T1 (읽기 / 쓰기)** | RND4K Q1T1 (읽기 / 쓰기) |
| :--- | :---: | :---: | :---: |
| **BOT (`f_mass_storage`)** | **415.03 / 225.97 MB/s** | 27.32 / 27.34 MB/s | **27.18 / 27.19 MB/s** |
| **UASP (`f_tcm`)** | 236.24 / **230.00 MB/s** | **84.89 / 74.96 MB/s (BOT 대비 3.1배!)** | 24.31 / 26.38 MB/s |

| BOT (`f_mass_storage`) | UASP (`f_tcm`, 커널 `#45`) |
| :---: | :---: |
| ![BOT CrystalDiskMark](docs/images/bench_bot.png) | ![UASP CrystalDiskMark](docs/images/bench_uasp.png) |

### 지원 디스크 이미지 포맷 (6종 전수 검증 완료)

| 포맷 | 기기 내 사용 도구 | Windows 탐색기 | Linux / macOS | 비고 |
| :--- | :--- | :---: | :---: | :--- |
| **exFAT** (`exfat`) | `mkfs.exfat` | 바로 인식 | 바로 인식 | 4GB 이상 대용량 파일 및 범용 추천 |
| **FAT32** (`vfat32`) | `newfs_msdos` / `mkfs.vfat` | 바로 인식 | 바로 인식 | UEFI / BIOS 부팅 및 최고 호환성 |
| **NTFS** (`ntfs`) | `mkfs.ntfs` (`-F -f`) | 바로 인식 | 읽기/쓰기 | Windows 기본 파일시스템 |
| **ext4** (`ext4`) | `mkfs.ext4` / `mke2fs` | 디스크 관리 / WSL | 바로 인식 | Linux 기본 파일시스템 |
| **F2FS** (`f2fs`) | `make_f2fs` / `mkfs.f2fs` | 디스크 관리 / WSL | 바로 인식 | 플래시 친화적 Linux / Android 파일시스템 |
| **RAW** (`none`) | `truncate` | 포맷 팝업 표시 | 직접 파티션 | 미포맷 빈 디스크 이미지 |

---

## 변경 이력 및 버그 수정 내역

### `v1.1-beta`
- **F2FS 도구 미감지 버그 수정 (`probe_fs_tools.sh`)**: LineageOS/AOSP의 `make_f2fs` 바이너리를 함께 감지하도록 수정해 설정 화면에서 F2FS가 미지원으로 뜨던 문제 해결.
- **가젯 OFF 시 ADB 자동 복구 수정 (`turn_off_gadget.sh`)**: `adb` 설정을 덮어쓰던 `svc usb setFunctions mtp` 호출을 제거해, BOT/UASP 모두 토글 OFF 시 케이블 재연결 없이 ADB 자동 복구.
- **BOT 모드 삼성 복합 링크 충돌 수정 (`turn_on_gadget.sh`)**: BOT 모드에서도 기존 제조사 복합 링크를 정리하도록 수정.
- **UASP 강제 추출 보강 (`force_eject_item.sh`)**: `tpgt_1` 비활성화 + 1초 대기 후 LUN 정리하도록 `eject_item.sh`와 통일.
- **전송 모드 불일치 방지 (`SettingsScreen.kt`, `mount_item.sh`)**: 가젯이 켜진 동안 `USB transport` 변경 잠금 및 `mount_item.sh`에서 활성 BOT/UASP 링크 자동 감지 추가.
- **Android 17+ FUSE 경로 검증 일관화 (`validate_path.sh`)**: `/sdcard/*`, `/storage/emulated/0/*` → `/data/media/0/*` 변환 추가.
- **실기기 자동화 검증 완료**: 갤럭시 S9 (`#45` 커널)에서 BOT + UASP 전체 마운트/추출/ADB 자동복구 사이클 통과, Windows 스토리지 경고 0건 확인.

### `v1.0-beta`
- `ISOdroid-UASP` 듀얼 모드 앱 및 Linux 4.9 DWC3/`f_tcm` 커널 패치 가이드 최초 베타 배포.

---

## 3. 커널에 반드시 추가해야 하는 Kconfig 옵션

UASP 모드를 사용하려면 커널 `defconfig`에 아래 옵션들이 활성화되어 있어야 합니다.

```kconfig
# UASP (USB Attached SCSI) Gadget + LIO Target Core
CONFIG_USB_CONFIGFS=y
CONFIG_USB_F_TCM=y
CONFIG_USB_CONFIGFS_F_TCM=y
CONFIG_TARGET_CORE=y
CONFIG_TCM_FILEIO=y

# 기존 BOT 모드 유지 (f_tcm과 충돌 없음)
CONFIG_USB_CONFIGFS_MASS_STORAGE=y
# BOT 파이프라인 버퍼 수 확장 (기본값 2 -> 16, 순차 400+ MB/s 달성에 필수)
CONFIG_USB_GADGET_STORAGE_NUM_BUFFERS=16

# USB 3.0/3.1 SuperSpeed 컨트롤러 (DWC3 기준)
CONFIG_USB_DWC3=y
CONFIG_USB_DWC3_DUAL_ROLE=y
```

### 패치 전 커널 소스 체크리스트
1. `drivers/usb/gadget/function/f_tcm.c` 존재 여부 확인
2. `drivers/usb/dwc3/gadget.c`에 `stream_capable` / `DEPEVT_STREAMEVT` 관련 코드 존재 여부 및 SoC 글루(`dwc3-*.c`)에서 스트림 차단 여부 확인
3. `USB_CONFIGFS_MASS_STORAGE`와 `USB_CONFIGFS_F_TCM`은 ConfigFS에서 공존 가능

---

## 4. 커널 패치 방법 (Linux 4.9 / DWC3 기준)

Linux 4.9 기반 모바일 커널(특히 Exynos 9810 DWC3)은 위 Kconfig만 켜서는 **Windows에서 BSOD, ADB offline, 마운트 멈춤, 포맷 무한로딩**이 발생합니다. 아래 5가지 영역을 패치해야 합니다. (①~④는 UASP 안정화 패치로 `patches/S9_Exynos9810_UASP_fix_45.patch`에 포함되어 있으며, **⑤ BOT 400+ MB/s 고속화 패치**는 4.9 / 4.19 / 5.x / 6.x **모든 커널 버전**에 공통으로 적용됩니다.)

### ① `drivers/usb/gadget/function/f_fs.c` — ADB `offline` 버그 수정
- SuperSpeed `ffs.adb` 디스크립터 파싱 시 `ds + USB_DT_ENDPOINT_SIZE` 포인터 연산 버그로 쓰레기 메모리를 읽어 `stream_capable=true`가 켜지는 버그가 있습니다.
- `((u8 *)ds + ds->bLength)`로 수정합니다.

### ② `drivers/usb/dwc3/gadget.c` & `core.h` — DWC3 Bulk Stream 수정
- `dwc3_gadget_set_ep_config()`: `stream_capable` Bulk 엔드포인트에 `DWC3_DEPCFG_XFER_COMPLETE_EN | DWC3_DEPCFG_XFER_NOT_READY_EN` 활성화, `DWC3_DEPCFG_XFER_IN_PROGRESS_EN`은 비활성화
- `dwc3_prepare_one_trb()`: 스트림 마지막 TRB에 `DWC3_TRB_CTRL_LST` 설정 및 `DWC3_TRB_CTRL_CSP` 해제
- `__dwc3_gadget_kick_transfer()`: `STARTTRANSFER` 파라미터에 `req->request.stream_id` 전달, `dwc3_send_gadget_ep_cmd()`의 링크 웨이크업 조건을 `(cmd & 0xf) == DWC3_DEPCMD_STARTTRANSFER`로 수정
- `stream_timer`(100ms) 및 `last_resource_index` 기반 `DEPEVT_TRANSFER_NO_RESOURCE(-22)` 자동 복구 추가
- `DEPEVT_STREAMEVT_NOTFOUND`에서 강제 `ENDTRANSFER` 호출 금지

### ③ `drivers/usb/gadget/function/f_tcm.c` & `tcm.h` — UASP 프로토콜·포맷·성능 수정
- `tcm_get_alt()` 콜백 구현 (`SET_INTERFACE(alt=1)`이 `-EOPNOTSUPP`로 거절되는 문제 해결)
- `uasp_set_alt()`: `config_ep_by_speed_and_alt(..., USB_G_ALT_INT_UAS)` 및 `gadget->speed >= USB_SPEED_SUPER` 적용
- `usbg_prepare_w_request()`: SuperSpeed Bulk OUT에서 1024B 배수가 아닌 쓰기(512B MBR/GPT, 16896B GPT 백업 등)를 위해 1024B 정렬 바운스 버퍼 사용
- `get_cmd_dir()`: Windows 포맷 시 사용하는 SCSI opcode 추가 (`UNMAP`, `WRITE_SAME`, `WRITE_SAME_16`, `0x8e`, `SYNCHRONIZE_CACHE_16`, `VERIFY_16`, `FORMAT_UNIT`, `LOG_SENSE`)
- `usbg_data_write_cmpl()` / `uasp_send_write_request()`: 오류 시 반드시 `complete(&cmd->write_complete)` 호출 + 10초 타임아웃 + `usb_ep_dequeue()` 후 `transport_generic_free_cmd()`로 언마운트 데드락 및 워치독 재부팅 방지
- **성능 최적화**: `bMaxBurst = 15`, SuperSpeed `uasp_cmd_complete()`에서 `ep_cmd` 즉시 재큐잉(QD=16 파이프라이닝), `tpg->workqueue` `WQ_HIGHPRI | WQ_CPU_INTENSIVE` (8워커)

### ④ `drivers/target/target_core_transport.c` & `target_core_file.c` — 4K 레이턴시 및 Readahead 최적화
- `target_completion_wq`에 `WQ_HIGHPRI` 플래그 추가
- `fd_do_rw()`에서 16 SG 이하(4KB~64KB) I/O 시 `kcalloc`/`kfree` 대신 스택 `struct bio_vec stack_bvec[16]` 사용
- `fd_configure_device()`에서 `file->f_ra.ra_pages = 1024;` (4 MB VFS Readahead) 설정

### ⑤ `drivers/usb/gadget/function/storage_common.h`, `storage_common.c` & `f_mass_storage.c` — BOT 400+ MB/s 고속화 패치
> **순정 커널에서 BOT 속도가 200~300 MB/s에 막히는 이유:** 기본 `f_mass_storage`는 전송 버퍼가 `16 KB`(`FSG_BUFLEN`), 파이프라인 버퍼가 `2개`(`NUM_BUFFERS=2`)로 매우 작고, `/storage/emulated/0/` 경로가 느린 Android FUSE 데몬을 거치며, I/O 스레드가 리틀 코어와 CPU 절전(deep idle) 지연을 겪기 때문입니다. 아래 4가지를 적용하면 **Linux 4.9 / 4.19 / 5.x / 6.x 공통으로 400+ MB/s**가 나옵니다.
- **`storage_common.h`**: `#define FSG_BUFLEN ((u32)16384)` → **`((u32)65536)`** (64 KB, 4배 확장)
- **`.config` / `defconfig`**: **`CONFIG_USB_GADGET_STORAGE_NUM_BUFFERS=16`** (기본 `2` → 8배 깊은 USB 파이프라인)
- **`storage_common.c` (`fsg_lun_open`)**:
  - **Android FUSE 우회**: 커널이 파일을 열 때 `/storage/emulated/<id>/...` 경로를 네이티브 `/data/media/<id>/...`로 자동 변환해 직접 오픈 (실패 시 원본 경로 폴백)
  - **4 MB VFS Readahead**: `filp->f_ra.ra_pages = 1024;` 적용
  - **4 GB 초과 ISO 지원**: 구형 CDROM 섹터 상한(`256*60*75`) 제거
- **`f_mass_storage.c`**:
  - `fsg_main_thread()`: I/O 워커 스레드에 `SCHED_FIFO`(우선순위 `1`) 실시간 스케줄러 적용 및 빅/프라임 코어(`CPU 4~7`) 고정
  - `do_read()` / `do_write()`: `pm_qos_update_request_timeout(&fsg_qos_dma, 0, 1500000)` (`PM_QOS_CPU_DMA_LATENCY = 0`) 부스트로 USB 3.0 인터럽트 절전 지연 제거
  - `do_synchronize_cache()`: `curlun->nofua` 설정 시 불필요한 `fsync` 스킵

### 패치 적용 예시 (Linux 4.9 커널)
```bash
cd /path/to/your/kernel
git apply --check patches/S9_Exynos9810_UASP_fix_45.patch
git apply patches/S9_Exynos9810_UASP_fix_45.patch
```

---

## 5. 커널 버전별 호환성 (Linux 4.9 vs 최신 5.10~6.6+ GKI) 및 주의사항

### Linux 4.9 구형 커널
- 포함된 `patches/S9_Exynos9810_UASP_fix_45.patch`는 **Linux 4.9 (DWC3 + `f_tcm`)** 기준으로 작성되었습니다.
- **Exynos 9810 Linux 4.9** 커널에서는 `git apply`로 그대로 적용됩니다.
- **다른 SoC의 Linux 4.9** 커널(Qualcomm / MediaTek / 기타 Exynos)에서는 `f_fs.c`, `f_tcm.c`, `tcm.h`, `target_core_file.c`, `target_core_transport.c`는 대부분 그대로 호환되며, `dwc3/gadget.c`만 벤더 백포트 차이에 따라 일부 수동 병합이 필요할 수 있습니다.

### 최신 커널 (Linux 5.4 / 5.10 / 5.15 / 6.1 / 6.6+ GKI)
- **4.9용 `.patch` 파일을 최신 커널(5.10~6.6+)에 그대로 `git apply`하지 마세요.** 코드 구조와 DWC3 내부 상태 머신이 크게 달라 충돌이 납니다.
- **오히려 최신 커널이 훨씬 간편합니다**: 4.9에서 수동 패치해야 했던 버그들(`f_fs.c` 포인터 버그, `f_tcm.c` `tcm_get_alt` 및 SCSI opcode, `dwc3` Bulk Stream `LST`/`XFER_COMPLETE`/링크 웨이크업 등)은 **Linux 5.10+ 업스트림에 이미 대부분 수정되어 있습니다.**
- 따라서 최신 커널에서는 **3번 항목의 Kconfig 옵션(`=y` 또는 `=m`)만 켜도 대부분 바로 UASP가 동작**합니다. 추가로 확인할 부분은 아래 두 가지뿐입니다:
  - SoC 글루 코드(`dwc3-*.c`)가 벌크 스트림(`stream_capable`)을 강제로 막지 않는지 확인
  - 속도 최적화가 필요하면 `f_tcm.c`의 `bMaxBurst = 15` 및 `uasp_cmd_complete()` SuperSpeed 파이프라이닝 확인
- **`ISOdroid_UASP.apk` 앱 자체는 커널 버전과 무관**하게 Linux 4.9 ~ 6.6+ GKI까지 그대로 호환됩니다.

### 절대 하면 안 되는 것 (특히 최신 / GKI 커널)
1. **Linux 4.9용 DWC3 워크어라운드를 최신 커널(5.10~6.6+)에 강제 적용하지 않기**: 최신 `dwc3`는 `DWC3_EP_END_TRANSFER_PENDING`과 스트림 전환을 자체 처리하므로, 4.9용 `stream_timer` / `ENDTRANSFER` 코드를 덮어씌우면 오히려 최신 DWC3 상태 머신이 망가집니다.
2. **GKI 커널에서 KMI(ABI)를 깨는 구조체 수정하지 않기**: GKI 커널에서는 벤더 `.ko` 모듈이 구조체 레이아웃에 의존하므로 `struct dwc3_ep`, `struct usbg_cmd` 등에 임의 필드를 추가하지 말고 가급적 Kconfig/모듈 수준으로 유지하세요.
3. **`fileio_0` 백스토어에 `is_nonrot=1` 함부로 켜지 않기**: Windows가 SSD(TRIM/UNMAP 지원)로 오인해 포맷 중 호환성 문제를 유발할 수 있습니다.
4. **제조사 전용 VID/PID(예: 삼성 `0x04e8`)로 UASP 바인딩하지 않기**: Windows에서 제조사 USB 드라이버(`ssudbus2.sys` 등)가 UASP 디스크립터를 가로채 BSOD를 유발합니다. 표준 `0x1d6b:0x0104` (`bcdUSB=0x0310`)을 유지하세요.
5. **Android 11+ FUSE 경로(`/sdcard/...`)를 커널 `fileio_0`에 직접 넘기지 않기**: 반드시 `/data/media/0/...` 실제 경로로 변환해서 넘겨야 합니다 (`ISOdroid_UASP.apk`는 자동 처리됨).

---

## 6. 빌드 방법 (앱)

```bash
./gradlew assembleDebug
# 출력: app/build/outputs/apk/debug/app-debug.apk
```

---

## 라이선스 / 원본 프로젝트

- 앱 UI 및 기본 구조는 [rodrig20/ISOdroid](https://github.com/rodrig20/ISOdroid)를 기반으로 합니다.
