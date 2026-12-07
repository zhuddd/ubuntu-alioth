# Ubuntu on Redmi K40 (`alioth`)

[简体中文](README.md) | [English](README_EN.md)

让 2021 年的 Redmi K40 / POCO F3（骁龙 870）直接启动 **Ubuntu 24.04 GNOME 桌面**——
主线内核 7.2.8、GPU 加速（Mesa Turnip）、触控、WiFi/BT、竖屏、USB-C 供电，全部实测可用。

**启动链**：原厂 ABL → Android `boot.img`（header v2：内核 + DTB）→
`userdata` 分区上的 Ubuntu rootfs → systemd → GNOME。

```
┌─────────┐   ┌──────────────┐   ┌──────────────────┐   ┌───────┐
│ stock   │──▶│ boot.img     │──▶│ userdata (ext4)   │──▶│ GNOME │
│ ABL     │   │ kernel 7.2.8 │   │ Ubuntu 24.04 rootfs│   │       │
└─────────┘   └──────────────┘   └──────────────────┘   └───────┘
     不碰 abl/super/vbmeta，救砖只需官方 ROM 刷 boot/dtbo
```

## 硬件状态（真机实测）

| 硬件 | 状态 | 备注 |
|---|---|---|
| 显示屏（AMS667XX01 AMOLED） | ✅ | 2400×1080 @ 120Hz，竖屏 |
| 触控（Focaltech FT8756） | ✅ | 含 GTK4 下拉框修复 |
| GPU（Adreno 650 / Turnip） | ✅ | Vulkan 1.3，需机内签名固件 |
| WiFi / 蓝牙（QCA6390 / ath11k） | ✅ | 5GHz 576Mbps |
| 电池 / 充电（PM8150B） | ✅ | USB-C，5V/3A |
| 存储（UFS 3.1） | ✅ | 读写 3.8GB/s |
| 按键 / 传感器 | ✅ | 电源、音量、PMIC ADC |
| USB（NCM 网卡 gadget） | ✅ | 172.16.42.1，串口控制台 |
| 音频（CS35L41×2） | ⚠️ | 主线 machine driver 不支持 TDM，需改 MI2S（见 docs） |
| 相机 / NFC / 蜂窝 | ❌ | 主线未实现（相机工作量大，蜂窝 sdx55m 无驱动） |

## 快速开始

**刷入教程**：[小白版](docs/flash-beginner.md)（照着做即可）·
[Agent 版](docs/flash-agent.md)（精确命令与验证清单）

### 依赖（x86_64 Linux / WSL）

```bash
sudo apt install bc bison clang cmake device-tree-compiler dwarves flex \
  libelf-dev libssl-dev lld llvm make rsync android-sdk-libsparse-utils \
  android-tools-adb android-tools-fastboot img2simg qemu-user-static git curl python3
```

前置资源（见 [docs/prerequisites.md](docs/prerequisites.md)）：

- [ROCKNIX](https://github.com/ROCKNIX/distribution) 检出 @ `20261001`（内核基线）
- 静态 aarch64 busybox（Alpine 包）
- 本机提取的机内签名固件（`a650_zap.mbn` + `adsp.mbn`，**不可再分发**）

### 构建

```bash
# 1. 内核 + DTB + 模块（~10 分钟）
./build-kernel.sh

# 2. Ubuntu rootfs（debootstrap 或直接用 rootfs 镜像，见 docs/rootfs.md）
./scripts/make-rootfs.sh

# 3. 打包 boot.img + userdata.img
./build-images.py
```

### 刷入

```bash
./flash.sh --install
```

脚本会打印将要执行的操作并等待你输入 `ERASE`（**写 userdata 不可逆**）。

刷入内容：`erase dtbo_a/b` → `flash boot_a/b` → `flash userdata`。

> 写 userdata 前请备份。救回 Android：官方 ROM 刷 `boot`/`dtbo` + 清 `userdata`
> 即可（`super` 从未被写过）。

## 这个移植踩过的坑（精华）

每一条都是真机实测，详见 [docs/pitfalls.md](docs/pitfalls.md)：

1. **ABL 不认 ESP/GRUB**——只引导 `boot_a` 的 Android boot.img（`fastboot boot` 探测出 "No Media"）
2. **dtbo 必须清空**——Android 设备树覆盖层会污染主线 DTB
3. **加载地址固定**：kernel@0x8000、ramdisk@0x1000000、dtb@0x1f00000，段间不许重叠
4. **GPU/音频固件必须用机内签名版**——TrustZone 拒收 linux-firmware 通用签名（黑屏/无声）
5. **内核内建 initramfs 需要 `steamos.root=PARTLABEL=userdata`** 才能找到 rootfs
6. **fstab 不能挂损坏的 ESP**——systemd 进紧急模式（"can't access tty"）
7. **GTK4 应用走 XWayland**（触控下拉框）而 **portal 服务走 Wayland**（否则 25 秒启动延迟）
8. **legacy iptables 需要 `CONFIG_NETFILTER_XTABLES_LEGACY`**——缺了它防火墙规则全部失效
9. **WiFi 省电导致 SSH 卡顿**——`wifi.powersave=2` 关闭
10. **分数缩放（scale-monitor-framebuffer）会把缩放搞坏**——保持关闭
11. **重启后自动回落 fastboot**——ABL 槽位重试计数耗尽 + BCB 命令残留，
    主线内核不回写"启动成功"，约 7 次重启后必现（`scripts/fix-boot-slot.sh` 自愈）
12. **登录界面与锁屏壁纸/主题不同**——GDM 走 `com.ubuntu.login-screen` +
    按 `color-scheme` 选浅/深壁纸变体（`scripts/unify-login-style.sh` 统一）

## 相关项目

本仓库站在以下项目的肩膀上，见 [CREDITS.md](CREDITS.md)：

- [ShouChenICU/SteamOSforAlioth](https://github.com/ShouChenICU/SteamOSforAlioth) — 内核构建体系、
  alioth 硬件补丁（面板/触控/音频/GPU 时钟）、四个黑屏修复、文档规范
- [Techuouo520/linux7.2.2-alioth-mainline](https://github.com/Techuouo520/linux7.2.2-alioth-mainline) —
  原厂 ABL 引导 Ubuntu 的路线验证
- [naruse-love/k40-alioth-ubuntu](https://github.com/naruse-love/k40-alioth-ubuntu) — Ubuntu rootfs 构建思路
- [ROCKNIX/distribution](https://github.com/ROCKNIX/distribution) — 内核基线
- [postmarketOS / pmaports](https://gitlab.postmarketos.org/postmarketOS/pmaports) — 设备树、面板/触控驱动来源

## 许可证

GPL-2.0-only（与上游内核补丁一致）。机内签名固件（`a650_zap.mbn`/`adsp.mbn`）
是小米签发、不可再分发——请从你自己的手机提取（`scripts/extract-alioth-firmware.sh`）。
