#!/bin/bash
set -e
U=/mnt/ubuntu
sudo cp "$U/etc/fstab" "$U/etc/fstab.bak"
sudo tee "$U/etc/fstab" > /dev/null <<'EOF'
UUID=293363df-4eb1-4a0d-980a-610f9a6d8dfa  /          ext4  defaults,noatime,errors=remount-ro  0  1
# ESP mount removed: the ESP partition's FAT is not needed (kernel boots from boot_a)
EOF
cat "$U/etc/fstab"
# make sure gdm3 starts; also enable a debug shell on tty0 in case of trouble
sudo mkdir -p "$U/etc/systemd/system/serial-getty@ttyGS0.service.d" 2>/dev/null || true
echo FSTAB_FIXED
