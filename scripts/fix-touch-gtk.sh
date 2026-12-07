#!/bin/bash
set -e
# Force GTK apps to run under XWayland (touch clicks work correctly there)
mkdir -p /home/k40/.config/environment.d
cat > /home/k40/.config/environment.d/gtk-x11.conf <<'EOF'
GDK_BACKEND=x11
EOF
chown -R k40:k40 /home/k40/.config/environment.d
# also add to /etc/environment as a fallback for all users
grep -q 'GDK_BACKEND' /etc/environment || echo 'GDK_BACKEND=x11' >> /etc/environment
echo "=== verify ==="
cat /home/k40/.config/environment.d/gtk-x11.conf
tail -2 /etc/environment
systemctl restart gdm
echo GDM_RESTARTED
