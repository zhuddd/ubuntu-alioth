#!/usr/bin/env bash
# 刷入 Ubuntu 到 Redmi K40 (alioth)
#
#   ./flash.sh --install   # 完整刷入（写 userdata，不可逆）
#
# 安全规则（见 AGENTS.md）：
#   - 绝不写 abl_*/super/vbmeta
#   - userdata 写入需要操作者在交互式终端输入 ERASE（AI/脚本无法代输）
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMG_BOOT="${IMG_BOOT:-$HERE/out/boot.img}"
IMG_ROOT="${IMG_ROOT:-$HERE/out/userdata.img}"

die() { echo "flash: ERROR: $*" >&2; exit 1; }

MODE="${1:-}"
[[ "$MODE" == "--install" ]] || die "用法: $flash.sh --install"

command -v fastboot >/dev/null || die "fastboot 不在 PATH"
[[ -f "$IMG_BOOT" ]] || die "缺 boot.img: $IMG_BOOT（先跑 build-images.py）"
[[ -f "$IMG_ROOT" ]] || die "缺 userdata.img: $IMG_ROOT（先跑 build-images.py）"

# ---- 设备校验 ----
fastboot getvar product 2>&1 | grep -q alioth || die "设备不是 alioth"
CUR=$(fastboot getvar current-slot 2>&1 | sed -n 's/current-slot: //p')
[[ -n "$CUR" ]] || die "读不到 current-slot"
echo "==> 设备 alioth，当前槽位 $CUR"

# ---- 计划 ----
cat <<EOF
即将执行（不可逆步骤标 ★）：
  1. fastboot erase dtbo_a
  2. fastboot erase dtbo_b        （主线需要，否则 DTBO 污染设备树）
  3. fastboot flash boot_a  boot.img
  4. fastboot flash boot_b  boot.img
  5. fastboot flash userdata userdata.img   ★ 清空原数据，不可逆
  6. fastboot --set-active=$CUR            （清启动失败标志）

不写的分区：abl_a/abl_b、super、vbmeta（救回 Android 只需官方 ROM 刷 boot/dtbo）
EOF

# ---- ERASE 人工确认 ----
echo
echo -n "确认写 userdata 请输入 ERASE: "
read -r ANSWER
[[ "$ANSWER" == "ERASE" ]] || die "已取消（输入不是 ERASE）"

# ---- 执行 ----
echo "==> erase dtbo"
fastboot erase dtbo_a
fastboot erase dtbo_b

echo "==> flash boot (both slots)"
fastboot flash boot_a "$IMG_BOOT"
fastboot flash boot_b "$IMG_BOOT"

echo "==> flash userdata ★"
fastboot flash userdata "$IMG_ROOT"

echo "==> set-active=$CUR"
fastboot --set-active="$CUR" || true

cat <<EOF
完成。首次开机约 1-2 分钟（文件系统自动扩容）。
默认登录：k40 / k40（sudo 免密）。
SSH：ssh k40@<手机IP>（WiFi 连接后）；USB NCM：172.16.42.1
EOF
