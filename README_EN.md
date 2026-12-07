# Ubuntu on Redmi K40 (`alioth`)

[简体中文](README.md) | [English](README_EN.md)

Boot **Ubuntu 24.04 GNOME** directly on the 2021 Redmi K40 / POCO F3
(Snapdragon 870) — mainline kernel 7.2.8, GPU acceleration (Mesa Turnip),
touchscreen, WiFi/BT, portrait display, USB-C power. All verified on real hardware.

**Boot chain**: stock ABL → Android `boot.img` (header v2: kernel + DTB) →
Ubuntu rootfs on the `userdata` partition → systemd → GNOME.

The stock bootloader stays (`abl`/`super`/`vbmeta` are never written).
Getting Android back: flash `boot`/`dtbo` from an official ROM and wipe `userdata`.

## Hardware status (real device)

| Component | Status | Notes |
|---|---|---|
| Display (AMS667XX01 AMOLED) | ✅ | 2400×1080 @ 120Hz, portrait |
| Touch (Focaltech FT8756) | ✅ | incl. GTK4 dropdown fix |
| GPU (Adreno 650 / Turnip) | ✅ | Vulkan 1.3; needs device-signed firmware |
| WiFi / BT (QCA6390 / ath11k) | ✅ | 5GHz 576Mbps |
| Battery / charging (PM8150B) | ✅ | USB-C 5V/3A |
| Storage (UFS 3.1) | ✅ | 3.8GB/s R/W |
| Keys / sensors | ✅ | power, volume, PMIC ADC |
| USB (NCM gadget) | ✅ | 172.16.42.1, serial console |
| Audio (CS35L41×2) | ⚠️ | machine driver lacks TDM; needs MI2S rework |
| Camera / NFC / cellular | ❌ | not implemented in mainline |

## What's in this repo

- `build-kernel.sh` — kernel build (ROCKNIX 20261001 baseline + alioth patches)
- `build-bootimg.py` — Android boot.img packer **with load-address overlap checks**
  (the ABL is picky: kernel@0x8000, ramdisk@0x1000000, dtb@0x2300000)
- `scripts/extract-alioth-firmware.sh` — merge PIL segments into the
  device-signed `a650_zap.mbn` / `adsp.mbn` (TrustZone rejects generic
  linux-firmware signatures — black screen / no audio)
- `flash.sh --install` — flash with an interactive `ERASE` gate
- `docs/pitfalls.md` — **the heart of this repo**: every hardware bug we hit,
  symptom → wrong diagnosis → root cause
- `docs/boot-chain.md` — the boot chain and its constraints

## Quick start

**Flashing guides**: [Beginner's guide (zh)](docs/flash-beginner.md) ·
[Agent guide](docs/flash-agent.md) (exact commands & verification)

```bash
# prerequisites (see docs/prerequisites.md)
sudo apt install clang cmake device-tree-compiler libelf-dev libssl-dev \
  rsync img2simg podman android-tools-fastboot python3

# 1. kernel (~10 min)
./build-kernel.sh

# 2. rootfs + images (see docs/prerequisites.md for firmware)
./scripts/extract-alioth-firmware.sh <modem-dir> <vendor-dir> work/alioth-firmware
./scripts/make-rootfs.sh
./build-bootimg.py --kernel work/kernel/output/current/boot/Image \
  --dtb work/kernel/output/current/dtbs/sm8250-xiaomi-alioth.dtb --out out/boot.img

# 3. flash (writes userdata — irreversible, you type ERASE)
./flash.sh --install
```

## The traps (summary — full detail in docs/pitfalls.md)

1. **The stock ABL does NOT boot ESP/GRUB** — only Android boot.img from `boot_a`
2. **dtbo must be erased** — Android overlays corrupt the mainline DTB
3. **Fixed load addresses** for boot.img segments, no overlap allowed
4. **GPU/audio firmware must be device-signed** — TrustZone rejects
   linux-firmware's generic signatures (same file size, undetectable)
5. **The kernel's built-in initramfs needs `steamos.root=PARTLABEL=userdata`**
6. **fstab must not mount a broken ESP** — systemd drops to emergency mode
7. **GTK4 apps on XWayland** (touch dropdowns) but **portal on Wayland**
   (otherwise 25s app-start delay)
8. **legacy iptables needs `CONFIG_NETFILTER_XTABLES_LEGACY`** —
   without it all firewall rules fail and SSH gets locked out
9. **WiFi power save causes SSH lag** — set `wifi.powersave=2`
10. **Fractional scaling (scale-monitor-framebuffer) breaks scaling** — keep off

## Credits

See [CREDITS.md](CREDITS.md). This work stands on:
[ShouChenICU/SteamOSforAlioth](https://github.com/ShouChenICU/SteamOSforAlioth),
[Techuouo520/linux7.2.2-alioth-mainline](https://github.com/Techuouo520/linux7.2.2-alioth-mainline),
[naruse-love/k40-alioth-ubuntu](https://github.com/naruse-love/k40-alioth-ubuntu),
[ROCKNIX/distribution](https://github.com/ROCKNIX/distribution),
[postmarketOS/pmaports](https://gitlab.postmarketos.org/postmarketOS/pmaports).

## License

GPL-2.0-only. The device-signed firmware (`a650_zap.mbn`/`adsp.mbn`) is
Xiaomi-signed and **not redistributable** — extract it from your own phone.
