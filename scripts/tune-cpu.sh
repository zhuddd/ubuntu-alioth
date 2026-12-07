#!/bin/bash
# tune CPU governor for desktop responsiveness
set -e
SSHP="sshpass -p k40 ssh -o StrictHostKeyChecking=no k40@192.168.110.41"
$SSHP 'sudo sed -i "s/^GOVERNOR=.*/GOVERNOR=performance/" /etc/default/cpufrequtils 2>/dev/null; for p in /sys/devices/system/cpu/cpufreq/policy*; do echo performance | sudo tee $p/scaling_governor; done; echo ---; for p in /sys/devices/system/cpu/cpufreq/policy*; do echo "$p: $(cat $p/scaling_governor) $(cat $p/scaling_cur_freq)"; done'
# persist: systemd oneshot service
$SSHP 'sudo tee /etc/systemd/system/cpu-performance.service > /dev/null <<EOF
[Unit]
Description=Set CPU governor to performance
After=multi-user.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c "for p in /sys/devices/system/cpu/cpufreq/policy*; do echo performance > \$p/scaling_governor; done"
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl enable cpu-performance.service && echo SERVICE_ENABLED'
echo TUNE_DONE
