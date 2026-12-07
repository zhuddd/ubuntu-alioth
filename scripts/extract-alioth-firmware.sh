#!/usr/bin/env bash
# 从 alioth 自己的分区/线刷包提取两份机内签名固件：
#   qcom/sm8250/a650_zap.mbn   Adreno 650 zap shader（GPU）
#   qcom/sm8250/adsp.mbn       ADSP（音频）
#
# 为什么必须用机内这两份：TrustZone 拒收 linux-firmware 的通用签名版
# （qcom_scm_pas_init_image 返 -EINVAL），症状是黑屏/无声，
# 且两份文件大小完全相同（zap 都是 13964 字节）——看文件名/大小查不出来。
#
# 用法:
#   extract-alioth-firmware.sh <modem-dir> <vendor-dir> [OUT]
#
#   <modem-dir>  modem_a 的内容，含 image/adsp.mdt + image/adsp.bNN
#   <vendor-dir> super 里 vendor_a 的内容，含 firmware/a650_zap.mdt + .bNN
#   OUT          默认 work/alioth-firmware
#
# 获取方式：
#   a) 线刷包：NON-HLOS.bin 是 vfat 镜像，mtools 直读 ::/image/adsp.*；
#      vendor 固件在 super 解包后的 vendor_a 里
#   b) 手机上（需 root/TWRP）：mount modem_a (vfat) 直接读 image/
#
# 提取的固件不可再分发（小米签发），不要提交进 git。
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
M="${1:-}"
V="${2:-}"
OUT="${3:-${ROOT}/work/alioth-firmware}"

log() { printf '[alioth-fw] %s\n' "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

[[ -n "$M" && -n "$V" ]] || die "用法: $0 <modem-dir> <vendor-dir> [OUT]"
[[ -f "$M/image/adsp.mdt" ]] || die "$M 里没有 image/adsp.mdt"
[[ -f "$V/firmware/a650_zap.mdt" ]] || die "$V 里没有 firmware/a650_zap.mdt"

command -v python3 >/dev/null || die "需要 python3"

merge_pil() {
  # 把 Qualcomm PIL 分段（.mdt + .bNN）合并成单个 .mbn
  # 校验并逐段拷贝到 ELF program header 指定的 offset
  local dir="$1" base="$2" out="$3"
  python3 - "$dir" "$base" "$out" <<'PY'
import struct, sys, os
d, base, out = sys.argv[1], sys.argv[2], sys.argv[3]
mdt = open(os.path.join(d, base + ".mdt"), "rb").read()
assert mdt[:4] == b"\x7fELF", "mdt 不是 ELF"
e_phoff = struct.unpack_from("<I", mdt, 28)[0]
e_phentsize = struct.unpack_from("<H", mdt, 42)[0]
e_phnum = struct.unpack_from("<H", mdt, 44)[0]
phdrs = [struct.unpack_from("<8I", mdt, e_phoff + i * e_phentsize)
         for i in range(e_phnum)]
end = len(mdt)
segs = []
for i, p in enumerate(phdrs):
    seg = open(os.path.join(d, f"{base}.b{i:02d}"), "rb").read()
    assert len(seg) == p[4], f"b{i:02d} 大小不符 {len(seg)} != {p[4]}"
    segs.append((i, p[1], seg))
    end = max(end, p[1] + len(seg))
buf = bytearray(end)
buf[:len(mdt)] = mdt
for i, off, seg in segs:
    buf[off:off + len(seg)] = seg
open(out, "wb").write(buf)
print(f"{base}.mbn: {len(buf)} bytes from {len(phdrs)} phdrs")
PY
}

mkdir -p "$OUT/qcom/sm8250"
log "adsp <- $M/image/adsp.mdt"
merge_pil "$M/image" "adsp" "$OUT/qcom/sm8250/adsp.mbn"
log "a650_zap <- $V/firmware/a650_zap.mdt"
merge_pil "$V/firmware" "a650_zap" "$OUT/qcom/sm8250/a650_zap.mbn"

log "完成: $OUT"
log "下一步: 把 $OUT/qcom/sm8250/ 的两个 .mbn 放进 rootfs 的 /usr/lib/firmware/qcom/sm8250/"
log "注意: 机内签名固件不可再分发——不要提交进 git"
