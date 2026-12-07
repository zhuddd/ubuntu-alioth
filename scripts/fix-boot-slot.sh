#!/bin/bash
# A/B 槽位自愈：修复"重启后自动回落 fastboot"
#
#   sudo bash scripts/fix-boot-slot.sh
#
# 根因（实测 + fastboot getvar 交叉验证）：
#   1. misc 开头 BCB command 残留 "bootonce-bootloader"（"下次进 bootloader"
#      指令）→ 冷启动被拉进 fastboot；
#   2. ABL 防变砖机制：每次开机尝试把槽位 tries 减 1，归零即标记
#      slot-unbootable 拒绝引导。主线内核从不回写 successful，7 次开机
#      额度耗尽后任何一次重启都掉 fastboot。
#
# 本脚本幂等：清 BCB + 重写槽位元数据（successful=1 停止倒计时），
# 并安装 fix-boot-slot.service 每次开机自动重置。
# 修改记录写入 /var/log/fix-boot-slot.log。
set -e

[[ $EUID -eq 0 ]] || { echo "请用 sudo 运行"; exit 1; }
MISC=/dev/disk/by-partlabel/misc
[[ -e "$MISC" ]] || { echo "找不到 misc 分区"; exit 1; }

echo "[slot] 安装自愈脚本"
cat > /usr/local/sbin/fix-boot-slot.sh <<'SCRIPT'
#!/bin/bash
# A/B 槽位自愈（幂等）：记录原值 -> 清 BCB -> 重写槽位元数据
MISC=/dev/disk/by-partlabel/misc
LOG=/var/log/fix-boot-slot.log
[ -e "$MISC" ] || exit 0
python3 - <<'EOF'
import os, datetime
MISC = '/dev/disk/by-partlabel/misc'
LOG = '/var/log/fix-boot-slot.log'
fd = os.open(MISC, os.O_RDWR)
before = os.pread(fd, 2112, 0)
line = f"{datetime.datetime.now()} before: bcb={before[:20]!r} slot_blk={before[2048:2070].hex()}\n"
os.pwrite(fd, b'\x00' * 32, 0)          # BCB command 清零 = 正常启动
blk = bytearray(22)
blk[0] = 0xFF                            # slot a: prio15/tries7/successful=1 停止倒计时
blk[1] = 0x7E                            # slot b: prio14/tries7/successful=0
blk[5:8] = b'AB0'                        # magic
blk[16:18] = b'_a'                       # slot suffix
os.pwrite(fd, bytes(blk), 2048)
os.fsync(fd)
os.close(fd)
open(LOG, 'a').write(line)
EOF
SCRIPT
chmod 755 /usr/local/sbin/fix-boot-slot.sh

echo "[slot] 安装开机自愈服务"
tee /etc/systemd/system/fix-boot-slot.service > /dev/null <<'UNIT'
[Unit]
Description=Reset A/B slot metadata (self-heal against fastboot fallback)
After=local-fs.target
Before=gdm.service

[Service]
Type=oneshot
ExecStart=/usr/local/sbin/fix-boot-slot.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable fix-boot-slot.service > /dev/null 2>&1
systemctl start fix-boot-slot.service

echo "[slot] 断言验证"
python3 -c "
d = open('/dev/disk/by-partlabel/misc', 'rb').read(2112)
assert d[:32] == b'\x00' * 32, 'BCB clear FAILED'
assert d[2048] == 0xFF and d[2053:2056] == b'AB0', 'slot meta FAILED'
b = d[2048]
print(f'slot_a: priority={b & 0xF}, tries={(b >> 4) & 7}, successful={b >> 7}')
print('ALL_ASSERTS_PASS')
"
echo "[slot] 完成 — 以后重启不会再掉 fastboot"
