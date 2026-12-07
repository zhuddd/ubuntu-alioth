#!/usr/bin/env python3
"""打包 Android boot.img（header v2）—— alioth 的 ABL 只认这个格式。

布局（真机实测硬约束，见 docs/pitfalls.md#3）：
  - 有 ramdisk：kernel@0x8000（须 <16MB）、ramdisk@0x1000000、dtb@0x1f00000
  - 无 ramdisk：kernel@0x8000、dtb@0x2300000（避开内核区）
  - 段间绝不许重叠——重叠会让 ABL 报 Load Error 或内核秒挂

用法:
  ./build-bootimg.py --kernel <Image> --dtb <dtb> --out out/boot.img \
      [--initrd <img>] [--cmdline "..."]
"""
import argparse
import struct
import sys
import os

PAGE = 4096


def pad(d: bytes, a: int = PAGE) -> bytes:
    return d + b"\x00" * ((a - len(d) % a) % a)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--kernel", required=True)
    ap.add_argument("--dtb", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--initrd", default=None)
    ap.add_argument("--cmdline", default=(
        "video=efifb:off mem_sleep_default=s2idle fw_devlink.sync_state=timeout "
        "console=tty0 loglevel=7 rw rootwait "
        "root=UUID=293363df-4eb1-4a0d-980a-610f9a6d8dfa rootfstype=ext4 errors=remount-ro "
        "steamos.root=PARTLABEL=userdata steamos.bootlabel=steamos-arm-no-boot-partition "
        "ft8756.ignore_id=1 panic=120 initcall_blacklist=simpledrm_platform_driver_init"
    ))
    args = ap.parse_args()

    kernel = open(args.kernel, "rb").read()
    dtb = open(args.dtb, "rb").read()
    ramdisk = open(args.initrd, "rb").read() if args.initrd else b""
    cmdline = args.cmdline.encode()
    if len(cmdline) > 512:
        sys.exit("cmdline 超过 512 字节")

    # 地址约束
    KADDR, RADDR, DADDR_NO_RD, DADDR_RD = 0x8000, 0x1000000, 0x2300000, 0x1F00000
    if ramdisk:
        if len(kernel) > RADDR - KADDR:
            sys.exit(f"内核 {len(kernel)}B 超过 ramdisk 前的空间（须 <16MB）——"
                     "用压缩内核或去掉 ramdisk")
        kaddr, raddr, daddr = KADDR, RADDR, DADDR_RD
    else:
        kaddr, raddr, daddr = KADDR, 0, DADDR_NO_RD

    # 重叠校验
    segs = [("kernel", kaddr, len(kernel)), ("ramdisk", raddr, len(ramdisk)),
            ("dtb", daddr, len(dtb))]
    segs = [s for s in segs if s[2] > 0]
    for i in range(len(segs)):
        for j in range(i + 1, len(segs)):
            a1, a2 = segs[i], segs[j]
            if a1[1] < a2[1] + a2[2] and a2[1] < a1[1] + a1[2]:
                sys.exit(f"段重叠: {a1[0]}(0x{a1[1]:x}+{a1[2]}) vs {a2[0]}(0x{a2[1]:x}+{a2[2]})")

    hdr = bytearray(1660)
    hdr[0:8] = b"ANDROID!"
    struct.pack_into("<10I", hdr, 8,
                     len(kernel), kaddr, len(ramdisk), raddr,
                     0, 0, 0x100, PAGE, 2, 0)
    name = b"ubuntu-alioth"
    hdr[48:48 + len(name)] = name
    hdr[64:64 + len(cmdline)] = cmdline
    struct.pack_into("<IQIIQ", hdr, 1632, 0, 0, 1660, len(dtb), daddr)

    img = pad(bytes(hdr)) + pad(kernel)
    if ramdisk:
        img += pad(ramdisk)
    img += pad(dtb)

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    open(args.out, "wb").write(img)
    print(f"wrote {args.out} ({len(img)} bytes)")
    for n, a, s in segs:
        print(f"  {n}: 0x{a:x}-0x{a + s:x} ({s}B)")
    print("layout OK (no overlap)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
