# 引导链详解

```
┌──────────────────────────────────────────────────────────────┐
│ stock ABL (Qualcomm UEFI, kernel:uefi)                        │
│   - 只从 boot_a 引导 Android boot.img（不认 ESP/GRUB！）        │
│   - 会把 dtbo_a 的覆盖层合并进内核 DTB → 必须 erase dtbo        │
│   - androidboot.* 参数自动追加到 cmdline 之后                   │
└──────────────┬───────────────────────────────────────────────┘
               ▼
┌──────────────────────────────────────────────────────────────┐
│ boot.img (header v2)                                          │
│   kernel @ 0x8000     ← 7.2.8-sm8250（含 UFS/ext4/DRM 内建）   │
│   ramdisk @ 0x1000000 ← 可选（本方案不用，UFS 内建）             │
│   dtb    @ 0x2300000  ← sm8250-xiaomi-alioth.dtb               │
│   段间不许重叠（docs/pitfalls.md#3）                            │
└──────────────┬───────────────────────────────────────────────┘
               ▼
┌──────────────────────────────────────────────────────────────┐
│ 内核（无 initrd 也能挂 rootfs）                                 │
│   cmdline: root=UUID=…  + steamos.root=PARTLABEL=userdata      │
│   （后者是内核内建 initramfs 找 rootfs 的钥匙）                  │
└──────────────┬───────────────────────────────────────────────┘
               ▼
┌──────────────────────────────────────────────────────────────┐
│ userdata (ext4, ~225GB)                                       │
│   Ubuntu 24.04 GNOME rootfs                                   │
│   首启 alioth-growfs 自动扩容                                   │
└──────────────────────────────────────────────────────────────┘
```

## 关键约束

| 约束 | 原因 | 出处 |
|---|---|---|
| 引导必须是 Android boot.img（非 ESP/GRUB） | ABL 不扫描 ESP | pitfalls.md#1 |
| dtbo 必须 erase | Android 覆盖层污染主线 DTB | pitfalls.md#2 |
| kernel@0x8000 + ramdisk@0x1000000 | ABL 只认这组地址（有 ramdisk 时） | pitfalls.md#3 |
| 段间不重叠 | 34MB 内核会压烂 ramdisk/dtb | pitfalls.md#3 |
| `steamos.root=PARTLABEL=userdata` | 内核内建 initramfs 的 rootfs 定位 | pitfalls.md#5 |
| 分区名须为 `userdata` | 同上（或改用 UUID 形式） | pitfalls.md#5 |

## fastboot boot 的怪癖

`fastboot boot <img>`（RAM 启动，零写入）非常适合试启动，但：
**每次成功启动后（哪怕内核秒挂回落 fastboot），必须先
`fastboot reboot bootloader` 才能再次 boot**，否则报 `Load Error`。

## A/B 槽位

- ABL 的槽位元数据在 **GPT 表项 attributes 的高位**（不是 misc）：
  `bit 48-49 priority, bit 50 active, bit 51-53 tries, bit 54 successful,
  bit 55 unbootable`
- 首启由 `alioth-mark-slot-successful` 标记成功（镜像里没有 qbootctl）
- `fastboot --set-active=<slot>` 可清 unbootable 标志和重试计数

## 救砖

- **fastboot 可达**（音量下+电源）：基本都能救
- **Android 完整救回**：官方线刷包 `flash_all` 或只刷 `boot`/`dtbo` + 清 `userdata`
  （`super` 从未被写过，Android 系统还在）
- **abl 写坏**：只能 EDL 9008 + 签名 firehose——所以本仓库绝不碰 abl
