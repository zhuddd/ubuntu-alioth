# 构建前置依赖

宿主：x86_64 Linux 或 Windows WSL2（Ubuntu 24.04 验证过）。

## 系统包

```bash
sudo apt install bc bison clang cmake device-tree-compiler dwarves flex \
  libelf-dev libssl-dev lld llvm make rsync git curl python3 \
  android-sdk-libsparse-utils android-tools-adb android-tools-fastboot \
  img2simg python3-zstandard qemu-user-static sshpass iw libinput-tools
```

## 容器运行时

内核在 Fedora 43 容器里交叉编译（工具链由构建脚本自动装）：

```bash
# 二选一
sudo apt install podman    # 或
sudo apt install docker.io && sudo systemctl enable --now docker
```

## ROCKNIX 内核基线（tag 20261001）

```bash
cd <仓库同级目录>   # 即 MOUNT，默认是仓库的上一级
git clone --filter=blob:none --no-checkout --depth 1 --branch 20261001 \
  https://github.com/ROCKNIX/distribution rocknix-20261001
cd rocknix-20261001
git sparse-checkout init --cone && git sparse-checkout set projects packages
git checkout 20261001
```

约 99MB。commit 应为 `c445081a59518f37d9776e5412dd7b14910696f7`
（build-kernel.sh 会校验基线存在，不校验具体 commit，建议手动核对）。

## 静态 aarch64 busybox

busybox.net 没有 aarch64 预编译，从 Alpine 取：

```bash
mkdir -p work && cd /tmp
curl -fLO https://dl-cdn.alpinelinux.org/alpine/v3.22/main/aarch64/busybox-static-1.37.0-r20.apk
tar -xzf busybox-static-1.37.0-r20.apk  # apk 就是 tar.gz
cp bin/busybox.static <仓库>/work/busybox-aarch64-static
file <仓库>/work/busybox-aarch64-static   # 必须同时含 ARM aarch64 与 statically linked
```

**架构断言必须做**：x86 的静态 busybox 能骗过"statically linked"检查，
但产出的 initramfs 在手机上根本跑不起来，症状是黑屏，极易误判为内核/DTS 问题。

## SteamOSforAlioth 的 kernel-common（内核构建容器）

本仓库的 `build-kernel-impl.sh` 依赖 SteamOSforAlioth 的
`external-and-mods/kernel-common`（构建容器 + `mkbootimg-v0.py`）。
两种用法：

```bash
# a) 完整克隆 SteamOSforAlioth 作为依赖
git clone https://github.com/ShouChenICU/SteamOSforAlioth.git kernel-common-src
export KERNEL_BUILDER=$PWD/kernel-common-src/external-and-mods/kernel-common/build.sh

# b) 或把它的 kernel-common 目录拷进本仓库的 kernel-common/
```

## 机内签名固件（不可再分发）

`a650_zap.mbn` + `adsp.mbn` 必须从你自己的设备/线刷包提取：

```bash
# 从线刷包（alioth_images_*.tgz）：
#   NON-HLOS.bin 是 vfat 镜像 → mtools 直读 ::/image/adsp.mdt + adsp.bNN
#   super 解包出 vendor_a → firmware/a650_zap.mdt + .bNN
scripts/extract-alioth-firmware.sh <modem-dir> <vendor-dir> work/alioth-firmware
```

TrustZone 拒收 linux-firmware 的通用签名版——症状黑屏/无声，
且文件大小与通用版完全相同，光看文件名/大小发现不了（见 docs/pitfalls.md#4）。

## rootfs

Ubuntu 24.04 ARM64 GNOME。两种来源：

- **自建**：mmdebstrap + chroot 配置（参考
  [naruse-love/k40-alioth-ubuntu](https://github.com/naruse-love/k40-alioth-ubuntu)
  的 build-rootfs.sh）
- **现成镜像**：本仓库 `scripts/make-rootfs.sh` 支持对已有 ext4 镜像做增量修补
  （注入固件/模块/配置），实测流程见 docs/pitfalls.md 各章节

## Windows + WSL 调试提示

- WSL 默认看不到 USB 设备：用 [usbipd-win](https://github.com/dorssel/usbipd-win)
  把手机挂进 WSL（`usbipd bind --busid X-Y && usbipd attach --wsl --busid X-Y`），
  或直接用 Windows 侧 `fastboot.exe`
- PowerShell 会吞 WSL 命令里的 `$` 变量——长命令写成脚本文件执行
- `fastboot flash userdata` 大镜像报 `std::bad_alloc`：先 `img2simg` 转 sparse
