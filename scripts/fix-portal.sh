#!/bin/bash
set -e
D=/etc/systemd/user/xdg-desktop-portal-gnome.service.d
D2=/etc/systemd/user/xdg-desktop-portal.service.d
mkdir -p $D $D2
cat > $D/wayland.conf <<'EOF'
[Service]
Environment=GDK_BACKEND=wayland
EOF
cat > $D2/wayland.conf <<'EOF'
[Service]
Environment=GDK_BACKEND=wayland
EOF
systemctl --user daemon-reload 2>/dev/null || true
sudo -u k40 XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user daemon-reload
sudo -u k40 XDG_RUNTIME_DIR=/run/user/1000 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus systemctl --user restart xdg-desktop-portal
sleep 5
sudo -u k40 XDG_RUNTIME_DIR=/run/user/1000 systemctl --user status xdg-desktop-portal --no-pager | head -6
echo "=== retime app ==="
export DISPLAY=:0
XAUTH=$(ls /run/user/1000/.mutter-Xwaylandauth.* 2>/dev/null | head -1)
sudo -u k40 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus DISPLAY=:0 XAUTHORITY=$XAUTH bash -c 'time gnome-system-monitor --version' 2>&1 | tail -3
echo DONE
