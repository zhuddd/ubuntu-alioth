#!/bin/bash
set -e
cat > /etc/NetworkManager/conf.d/default-wifi-powersave-on.conf <<'EOF'
[connection]
wifi.powersave = 2
EOF
echo "=== verify ==="
cat /etc/NetworkManager/conf.d/default-wifi-powersave-on.conf
iw dev wlp1s0 get power_save
echo "=== ssh latency test ==="
time ssh -o StrictHostKeyChecking=no -o BatchMode=yes k40@192.168.110.41 'echo SSH_OK' 2>&1 | tail -4
echo DONE
