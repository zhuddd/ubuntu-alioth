#!/usr/bin/env bash
# 构建 alioth 的 sm8250 主线内核（Ubuntu 用）
#
# 依赖（见 docs/prerequisites.md）：
#   - docker 或 podman（内核在 Fedora 容器里交叉编译）
#   - ROCKNIX 检出 @ 20261001（内核基线），路径 ../rocknix-20261001
#   - 静态 aarch64 busybox → work/busybox-aarch64-static
#
# 与 SteamOSforAlioth 的 build-alioth-kernel.sh 同源，另加：
#   - CONFIG_NETFILTER_XTABLES_LEGACY + iptables 全家桶（防火墙/宝塔需要）
#     缺了它 legacy iptables 报 "Table does not exist"，
#     iptables-nft 兼容层不认 multiport 等匹配（见 docs/pitfalls.md#8）
set -euo pipefail

PORT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROCKNIX_REF=20261001

export MOUNT="${MOUNT:-$(dirname "$PORT_ROOT")}"
export WORK="${WORK:-$PORT_ROOT/work/kernel-sm8250}"
export BUSYBOX="${BUSYBOX:-$PORT_ROOT/work/busybox-aarch64-static}"
ROCKNIX_DIR="${ROCKNIX_DIR:-$MOUNT/rocknix-$ROCKNIX_REF}"
export ROCKNIX_DIR

die() { echo "[kernel] ERROR: $*" >&2; exit 1; }

# ---- 前提检查 ----
[[ -x "$BUSYBOX" ]] || die "没有 busybox: $BUSYBOX"
bb="$(file "$BUSYBOX")"
echo "$bb" | grep -q aarch64 || die "busybox 不是 aarch64: $bb"
echo "$bb" | grep -q 'statically linked' || die "busybox 不是静态链接: $bb"
[[ -d "$ROCKNIX_DIR" ]] || die "没有 ROCKNIX 检出: $ROCKNIX_DIR"
git -C "$ROCKNIX_DIR" rev-parse --short=12 HEAD >/dev/null 2>&1 || die "ROCKNIX 不是 git 检出"
if command -v podman >/dev/null; then DOCKER=podman
elif command -v docker >/dev/null; then DOCKER=docker
else die "需要 podman 或 docker"; fi
export DOCKER

# ---- 内核配置补丁（本仓库新增）----
CFG="$ROCKNIX_DIR/projects/ROCKNIX/devices/SM8250/linux/linux.aarch64.conf"
[[ -f "$CFG" ]] || die "找不到内核配置: $CFG"
if ! grep -q '^CONFIG_NETFILTER_XTABLES_LEGACY=y' "$CFG"; then
  echo "[kernel] 追加 iptables legacy 配置"
  cat >> "$CFG" <<'EOF'
CONFIG_NETFILTER_XTABLES=y
CONFIG_NETFILTER_XTABLES_LEGACY=y
CONFIG_IP_NF_IPTABLES=y
CONFIG_IP_NF_FILTER=y
CONFIG_IP_NF_NAT=y
CONFIG_IP_NF_MANGLE=y
CONFIG_IP_NF_RAW=y
CONFIG_IP6_NF_IPTABLES=y
CONFIG_IP6_NF_FILTER=y
CONFIG_IP6_NF_NAT=y
CONFIG_IP6_NF_MANGLE=y
CONFIG_IP6_NF_RAW=y
CONFIG_NETFILTER_XT_MATCH_MULTIPORT=y
CONFIG_NETFILTER_XT_MATCH_LIMIT=y
CONFIG_NETFILTER_XT_MATCH_STATE=y
CONFIG_NETFILTER_XT_MATCH_CONNTRACK=y
CONFIG_NETFILTER_XT_MATCH_COMMENT=y
CONFIG_NETFILTER_XT_MATCH_ADDRTYPE=y
CONFIG_NETFILTER_XT_MATCH_MARK=y
CONFIG_NETFILTER_XT_TARGET_LOG=y
CONFIG_NETFILTER_XT_TARGET_MASQUERADE=y
CONFIG_NETFILTER_XT_TARGET_REDIRECT=y
EOF
fi

# ---- 调用上游构建体系（SteamOSforAlioth 的 kernel-common）----
# 若你有完整的 SteamOSforAlioth 检出，把 KERNEL_BUILDER 指向它的 build 脚本；
# 否则按其 build.sh 的流程：容器内 dnf 装工具链 → make defconfig + merge → make
KERNEL_BUILDER="${KERNEL_BUILDER:-$PORT_ROOT/kernel-common/build.sh}"
[[ -f "$KERNEL_BUILDER" ]] || die "找不到内核构建器: $KERNEL_BUILDER（见 docs/prerequisites.md）"

echo "[kernel] 开始构建（约 10 分钟）"
bash "$PORT_ROOT/build-kernel-impl.sh"

echo "[kernel] 产物:"
ls -lh "$WORK/output/current/boot/" 2>/dev/null || ls -lh "$WORK/output/"*/boot/ 2>/dev/null
