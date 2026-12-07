#!/usr/bin/env bash
# 修补/准备 Ubuntu rootfs 镜像（ext4）
#
#   ./scripts/make-rootfs.sh [rootfs.ext4] [alioth-firmware-dir]
#
# 对已有的 Ubuntu ARM64 ext4 镜像做增量修补：
#   1. fstab 只留 root（ESP 挂载会因 FAT 损坏进紧急模式）
#   2. 首启扩容服务（用 /dev/sda36，不要用 by-partlabel——udev 未就绪）
#   3. 内核模块（7.2.8-sm8250-steamos）
#   4. 通用固件（ath11k/qca WiFi 等）
#   5. ★签名固件最后注入★（顺序反了会被通用版覆盖，大小相同查不出来）
#   6. 运行时配置（性能模式/WiFi 省电/竖屏/GTK X11/portal Wayland）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
IMG="${1:-$ROOT/work/ubuntu-rootfs.ext4}"
FW="${2:-$ROOT/work/alioth-firmware}"
KMOD="${KMOD:-$ROOT/work/kernel-sm8250/output/current/modules}"
KREL="${KREL:-7.2.8-sm8250-steamos}"
MNT="${MNT:-/mnt/ubuntu}"
DEV="${DEV:-/dev/sda36}"
ROOT_UUID="293363df-4eb1-4a0d-980a-610f9a6d8dfa"

die() { echo "[rootfs] ERROR: $*" >&2; exit 1; }
[[ -f "$IMG" ]] || die "找不到 rootfs 镜像: $IMG"
[[ -d "$FW" ]] || die "找不到签名固件目录: $FW（跑 scripts/extract-alioth-firmware.sh）"
command -v img2simg >/dev/null || die "需要 img2simg（apt install android-sdk-libsparse-utils）"

SUDO=""
[[ $EUID -ne 0 ]] && SUDO="sudo"

echo "[rootfs] 挂载 $IMG"
$SUDO mkdir -p "$MNT"
$SUDO mount -o loop "$IMG" "$MNT"
trap '$SUDO umount "$MNT" 2>/dev/null || true' EXIT

echo "[rootfs] 1. fstab（只留 root）"
$SUDO tee "$MNT/etc/fstab" > /dev/null <<EOF
UUID=$ROOT_UUID  /          ext4  defaults,noatime,errors=remount-ro  0  1
EOF

echo "[rootfs] 2. 首启扩容服务"
$SUDO tee "$MNT/etc/systemd/system/alioth-growfs.service" > /dev/null <<EOF
[Unit]
Description=Grow root filesystem to fill partition
DefaultDependencies=no
Before=local-fs.target
After=systemd-fsck-root.service
ConditionPathExists=!/var/lib/alioth-growfs-done
[Service]
Type=oneshot
ExecStart=/usr/sbin/resize2fs $DEV
ExecStart=/bin/touch /var/lib/alioth-growfs-done
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
$SUDO ln -sf /etc/systemd/system/alioth-growfs.service \
  "$MNT/etc/systemd/system/multi-user.target.wants/alioth-growfs.service"

if [[ -d "$KMOD/$KREL" ]]; then
  echo "[rootfs] 3. 内核模块 $KREL"
  $SUDO mkdir -p "$MNT/lib/modules/$KREL"
  $SUDO cp -a "$KMOD/$KREL/." "$MNT/lib/modules/$KREL/"
  $SUDO depmod -b "$MNT" -a "$KREL"
else
  echo "[rootfs] 3. 跳过内核模块（找不到 $KMOD/$KREL）"
fi

# 4. 通用固件（内核构建产物里的 ath11k/qca 等）
KFW="$ROOT/work/kernel-sm8250/output/current/firmware"
if [[ -d "$KFW" ]]; then
  echo "[rootfs] 4. 通用固件（WiFi 等）"
  $SUDO cp -a "$KFW/." "$MNT/usr/lib/firmware/"
fi

# 5. ★签名固件最后注入★
echo "[rootfs] 5. 签名固件（a650_zap + adsp）"
$SUDO mkdir -p "$MNT/usr/lib/firmware/qcom/sm8250"
$SUDO rm -f "$MNT/usr/lib/firmware/qcom/sm8250/"*.zst
$SUDO cp -f "$FW/qcom/sm8250/a650_zap.mbn" "$FW/qcom/sm8250/adsp.mbn" \
  "$MNT/usr/lib/firmware/qcom/sm8250/"
ls -la "$MNT/usr/lib/firmware/qcom/sm8250/a650_zap.mbn"

echo "[rootfs] 6. 运行时配置"
$SUDO tee "$MNT/etc/systemd/system/cpu-performance.service" > /dev/null <<EOF
[Unit]
Description=CPU governor to performance
After=multi-user.target
[Service]
Type=oneshot
ExecStart=/bin/sh -c "for p in /sys/devices/system/cpu/cpufreq/policy*; do echo performance > \$p/scaling_governor; done"
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
EOF
$SUDO ln -sf /etc/systemd/system/cpu-performance.service \
  "$MNT/etc/systemd/system/multi-user.target.wants/cpu-performance.service"
$SUDO mkdir -p "$MNT/etc/NetworkManager/conf.d"
$SUDO tee "$MNT/etc/NetworkManager/conf.d/default-wifi-powersave-on.conf" > /dev/null <<EOF
[connection]
wifi.powersave = 2
EOF
# 触屏下拉框修复：GTK 应用走 XWayland；portal 服务走 Wayland（否则启动慢 25s）
$SUDO mkdir -p "$MNT/home/k40/.config/environment.d"
$SUDO tee "$MNT/home/k40/.config/environment.d/gtk-x11.conf" > /dev/null <<EOF
GDK_BACKEND=x11
EOF
for d in xdg-desktop-portal xdg-desktop-portal-gnome; do
  $SUDO mkdir -p "$MNT/etc/systemd/user/$d.service.d"
  $SUDO tee "$MNT/etc/systemd/user/$d.service.d/wayland.conf" > /dev/null <<EOF
[Service]
Environment=GDK_BACKEND=wayland
EOF
done
# 竖屏（mode 必须是 mutter 识别的 2400x1080@120）
$SUDO mkdir -p "$MNT/home/k40/.config"
$SUDO tee "$MNT/home/k40/.config/monitors.xml" > /dev/null <<EOF
<monitors version="2">
  <configuration>
    <logicalmonitor>
      <x>0</x><y>0</y><scale>2</scale><primary>yes</primary>
      <transform><rotation>left</rotation><flipped>no</flipped></transform>
      <monitor>
        <monitorspec><connector>DSI-1</connector><vendor>unknown</vendor><product>unknown</product><serial>unknown</serial></monitorspec>
        <mode><width>2400</width><height>1080</height><rate>120</rate></mode>
      </monitor>
    </logicalmonitor>
  </configuration>
</monitors>
EOF
$SUDO chown -R 1000:1000 "$MNT/home/k40/.config"
# GDM 登录界面也是竖屏（greeter 跑在 gdm 用户下，用它自己的 monitors.xml）
$SUDO mkdir -p "$MNT/var/lib/gdm3/.config"
$SUDO cp "$MNT/home/k40/.config/monitors.xml" "$MNT/var/lib/gdm3/.config/monitors.xml"
$SUDO chown -R gdm:gdm "$MNT/var/lib/gdm3/.config"

$SUDO umount "$MNT"
trap - EXIT

OUT_SIMG="${IMG%.ext4}.simg"
echo "[rootfs] 打包 sparse: $OUT_SIMG"
img2simg "$IMG" "$OUT_SIMG"
echo "[rootfs] 完成"
