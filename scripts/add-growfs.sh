#!/bin/bash
set -e
U=/mnt/ubuntu
# one-shot: grow the rootfs to fill the partition on first boot
sudo mkdir -p "$U/etc/systemd/system"
sudo tee "$U/etc/systemd/system/alioth-growfs.service" > /dev/null <<'EOF'
[Unit]
Description=Grow root filesystem to fill partition
DefaultDependencies=no
Before=local-fs.target
After=systemd-fsck-root.service
ConditionPathExists=!/var/lib/alioth-growfs-done

[Service]
Type=oneshot
ExecStart=/usr/sbin/resize2fs /dev/disk/by-partlabel/userdata
ExecStart=/bin/touch /var/lib/alioth-growfs-done
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
sudo ln -sf /etc/systemd/system/alioth-growfs.service "$U/etc/systemd/system/multi-user.target.wants/alioth-growfs.service"
# fstab: ensure root mounts by UUID (already does) and drop stale label refs
sudo grep -n 'UUID\|PARTLABEL' "$U/etc/fstab" || true
echo GROWFS_INSTALLED
