# 真机踩坑实录（症状 → 误诊 → 真因）

每条都是在 Redmi K40（alioth）真机上踩出来的。按"症状"组织，
因为排查时你面对的就是症状。

---

## 1. 引导：ABL 不认 ESP/GRUB，只认 boot_a 的 Android boot.img

**症状**：按某项目文档把 GRUB + 内核写进 ESP 分区（sda36），重启无反应，
回 fastboot 或显示 "press any key to shutdown"。

**误诊**：以为 FAT32 格式不对（换 512/4K 扇区都试过）、以为 GPT 类型码不对
（EF00 也设过）、以为要清空 boot_a。

**真因**：这台机的原厂 ABL（`kernel:uefi`）**根本不扫描 ESP 引导 EFI 应用**。
清空 boot_a 后 `fastboot continue` 直接报 `No Media`——
ABL 只从 `boot_a`（Android boot.img）引导。

**结论**：必须把内核打包成 **Android boot.img**（header v2）刷进 boot_a。
`dtbo` 清空后，ABL → boot.img → 内核这条路是唯一可行的（也是
[Techuouo520/linux7.2.2-alioth-mainline](https://github.com/Techuouo520/linux7.2.2-alioth-mainline)
验证过的路线）。

**调试技巧**：`fastboot boot <img>`（RAM 启动，零写入）可以试启动任意 boot.img，
配合 USB 串口日志能看到内核是否真的跑起来。

---

## 2. dtbo 必须清空，否则主线内核起不来/黑屏

**症状**：主线内核刷入后，内核日志出现（串口可见）但很快挂掉，或黑屏。

**真因**：ABL 会把 `dtbo_a` 的 Android 设备树覆盖层合并到内核 DTB 上，
污染主线设备树（节点/属性不兼容）。

**结论**：`fastboot erase dtbo_a` + `dtbo_b`。这也是
SteamOSforAlioth 的 `flash-alioth.sh` 第一步。
副作用：TWRP 等依赖 stock dtbo 的老内核会黑屏（TWRP 的 Android 12 内核需要它）。

---

## 3. boot.img 加载地址必须是 stock 三件套，且不能重叠

**症状**：`fastboot boot` 报 `Load Error`，或启动秒挂回 fastboot。

**误诊**：以为是 AVB 签名、以为是 GPT 空洞、以为是 A/B 槽位状态。

**真因**（用微型段矩阵测试逐项排除出来的）：
- **有 ramdisk 时**，kernel 必须在 `0x8000`、ramdisk 必须在 `0x1000000`
  （其他组合一律 `Load Error`）
- **段间不许重叠**：34MB 未压缩内核从 0x8000 到 0x2208000，
  把 ramdisk（0x1000000）和 dtb（0x1f00000）压烂 → 秒挂
- **无 ramdisk 时** kernel 地址可放宽（0x800000 也能跑）；
  dtb 地址灵活（0x2300000 验证可用）

**结论**：两种合法布局：
- 有 initrd：kernel@0x8000（<16MB！）+ ramdisk@0x1000000 + dtb@0x1f00000
- 无 initrd（UFS/ext4 内建）：kernel@0x8000 + dtb@0x2300000（避开内核区）

**另一个坑**：`fastboot boot` 每次成功启动后（内核挂掉回落 fastboot），
**必须先 `fastboot reboot bootloader` 才能再次 boot**，否则报 `Load Error`。

---

## 4. GPU/音频固件必须用机内签名版（黑屏/无声的头号原因）

**症状**：`dmesg` 报 `error -22 initializing firmware qcom/sm8250/a650_zap.mbn`；
Turnip 报 `could not get GPU ID`；PipeWire 只有 Dummy Output。

**误诊**：以为固件路径不对、以为内核缺驱动。

**真因**：`a650_zap.mbn`（GPU zap shader）和 `adsp.mbn`（音频 DSP）走
Qualcomm PAS 加载路径，由 **TrustZone 验签**。linux-firmware 里的通用签名版
会被拒收（`qcom_scm_pas_init_image` 返 -EINVAL）。两份文件连**大小都一样**
（zap 两边都是 13964 字节），只有签名不同。

**结论**：从自己的手机提取（`scripts/extract-alioth-firmware.sh`）：
- `a650_zap.mdt + .b00..b02`（vendor 分区 `firmware/` 下）→ 合并为 `a650_zap.mbn`
- `adsp.mdt + .b00..b18`（modem 分区 `image/` 下）→ 合并为 `adsp.mbn`
- 或从线刷包的 `NON-HLOS.bin`（vfat 镜像）里取 `image/adsp.*`

**组装顺序坑**：若 rootfs 组装时先放签名固件、后复制内核构建的
linux-firmware，通用版会**覆盖**签名版（大小相同查不出来）。
**签名固件必须最后注入。**

---

## 5. 内核内建 initramfs 需要 `steamos.root=` 才能找到 rootfs

**症状**：屏幕显示 `root mount failed: see bootlog.txt on the FAT partition`
+ `can't access tty: job control turned off`。

**真因**：SteamOSforAlioth 的内核用 `CONFIG_INITRAMFS_SOURCE` **内建了**
一个 busybox initramfs（含 usbshell）。它的 `/init` 按 `steamos.root=`
（而非 `root=`）找 rootfs——没传就报 root mount failed。

**结论**：cmdline 加 `steamos.root=PARTLABEL=userdata`
（前提是分区名就叫 userdata；或 `steamos.root=UUID=...`）。
`root=UUID=` 仍保留给内核自己的回退路径。

---

## 6. fstab 挂载损坏的 ESP → systemd 紧急模式

**症状**：`can't access tty: job control turned off`（紧急 shell），
系统起不来但 rootfs 实际已挂载。

**真因**：rootfs 的 fstab 有 `LABEL=ESP /boot/efi vfat` 一行，
而 ESP 的 FAT 被反复改写已损坏 → 挂载失败 → local-fs.target 失败 → 紧急模式。

**结论**：Ubuntu 不需要挂 ESP（内核在 boot_a）。fstab 只留 root 一行。

---

## 7. GTK4 触控下拉框 vs 应用启动速度（X11/Wayland 的取舍）

**症状 A**：触屏点下拉框无反应（能聚焦、键盘 Enter 能开）。
**症状 B**：应用启动要 25 秒（`--version` 都 25s）。

**真因**：
- GTK4 在 Wayland 下触控事件只聚焦不激活（已知 bug，
  [GNOME Discourse](https://discourse.gnome.org/) 有讨论）→ 修法是让应用走 XWayland
- 但 `GDK_BACKEND=x11` 全局设置会让 `xdg-desktop-portal-gnome` 崩溃
  （它必须用 Wayland 连 display）→ 门户服务启动超时 → GTK4 每次启动死等 25 秒

**结论**（两全其美）：
- 用户应用：`GDK_BACKEND=x11`（environment.d + /etc/environment）
- 门户服务：systemd drop-in 单独设 `GDK_BACKEND=wayland`

---

## 8. iptables / 防火墙（宝塔锁死 SSH 的根因）

**症状**：宝塔/ufw 配置防火墙后 SSH 永久连不上；日志报
`Extension tcp/multiport/conntrack not supported, missing kernel module`、
`RULE_APPEND failed`。

**真因**（多层叠加）：
1. 内核没编 `CONFIG_NETFILTER_XTABLES_LEGACY` → legacy iptables 的
   filter/nat 表不存在（`Table does not exist`）
2. iptables-nft 兼容层**不支持** multiport 等匹配（即使 =y 内建）
3. 规则文件整体加载失败，但默认策略已改成 `deny incoming` → SSH 被挡

**结论**：
- 内核开 `CONFIG_NETFILTER_XTABLES_LEGACY=y` + `IP_NF_FILTER` 等表
- `update-alternatives --set iptables /usr/sbin/iptables-legacy`
- 规则里避免 `-m multiport`（用 `-p tcp --dport A:B` 原生范围语法）
- 装防火墙类软件前确认 SSH 白名单规则存在

---

## 9. WiFi 省电导致 SSH 卡顿

**症状**：SSH 输入延迟抖动（ping 平均 13ms、峰值 40ms），本地屏幕操作不卡。

**真因**：ath11k 的 WiFi 省电模式（射频周期休眠）。

**结论**：`iw dev wlp1s0 set power_save off` +
NetworkManager 配置 `wifi.powersave = 2`（持久化）。

---

## 10. 分数缩放（scale-monitor-framebuffer）把缩放搞坏

**症状**：界面缩放失灵，设置里调不回来。

**真因**：`org.gnome.mutter experimental-features` 里的
`scale-monitor-framebuffer`（分数缩放实验特性）。

**结论**：`gsettings set org.gnome.mutter experimental-features "[]"`，
缩放只用整数（本机 2 倍）。

---

## 11. 屏幕旋转（竖屏）

**症状**：GNOME 默认横屏（面板 rotation=270 未被应用）。

**结论**：`monitors.xml` 里对 DSI-1 设 `transform/rotation=left`，
**mode 必须写 mutter 实际识别的 `2400x1080@120`**（不是物理分辨率
1080x2400——写了不匹配就不生效）。

---

## 12. rootfs 首启扩容

**症状**：`/` 只有 3GB（userdata 分区 225GB 没用上）。

**结论**：firstboot 服务跑 `resize2fs /dev/sda36`。
注意 systemd 服务里**别用 `/dev/disk/by-partlabel/` 路径**
（启动早期 udev 还没就绪），用实际设备名 `/dev/sda36`。

---

## 13. 重启后自动回落 fastboot（A/B 槽位计数耗尽）

**症状**：系统用得好好的，某次重启后直接进 fastboot，反复重启都"自动回到
fastboot"，进不去 Ubuntu。启动链（boot_a 镜像）完好无损。

**真因**（两个叠加，都在 misc 分区的启动元数据里）：
1. **BCB 命令残留**：misc 开头的 bootloader_message command 字段残留
   `bootonce-bootloader`（"下次启动进 bootloader"指令，之前 fastboot 调试
   留下的），冷启动会被拉进 fastboot；
2. **槽位重试计数耗尽**：ABL 防变砖机制——每次开机尝试把 `slot-retry-count`
   减 1，归零就把该槽标记 `slot-unbootable` 拒绝引导（`fastboot getvar all`
   可见）。**主线内核从不回写"启动成功"标记**，所以计数只减不增，刷机后
   重启约 7 次必然耗尽。

**结论**：跑 `sudo bash scripts/fix-boot-slot.sh`（清 BCB + 重写槽位元数据，
successful=1 停止倒计时 + 安装 `fix-boot-slot.service` 每次开机自愈）。
手动急救：`fastboot set_active a` 重置计数后 `fastboot reboot`。
misc@2048 是 AOSP BootloaderControl（magic `\0AB0`），字节布局
`priority:4|tries:3|successful:1`，与 getvar 的 retry-count 交叉验证一致。

---

## 14. 登录界面与锁屏的壁纸/主题不同

**症状**：登录界面（GDM greeter）和锁屏壁纸不一致、明暗风格不一致。
改 `org.gnome.desktop.background` 也没用。

**真因**（三层，实测从 gnome-shell JS 逆出）：
1. **登录界面背景由 Ubuntu 补丁控制**：GNOME 46 的 screenShield 里
   `com.ubuntu.login-screen` 的 `background-picture-uri` 直接给
   `#lockDialogGroup` 上内联样式；为空时回退 CSS 纯色 `#282828`。
   系统级 dconf 还需要 `/etc/dconf/profile/gdm`（Ubuntu 默认不带，
   不建的话 gdm 根本不读系统配置）；
2. **壁纸有浅/深两个变体**：`picture-uri` / `picture-uri-dark` 按
   `color-scheme` 二选一。k40 是 `prefer-dark`（取深色图），gdm 是
   `default`（取浅色图）——两边永远各显示一张；
3. **控件明暗由 `color-scheme` 决定**：登录界面与锁屏的对话框、时钟等
   深浅风格也靠这个键，必须一致。

**结论**：跑 `sudo bash scripts/unify-login-style.sh [壁纸]`——所有壁纸键
（background/screensaver/com.ubuntu.login-screen）指到同一张图 + 两个用户
`color-scheme` 对齐（如 `prefer-dark`）+ 主题字体屏幕键盘写入
`gdm.d/01-style`。断言验证后重启 GDM 生效。

---

## 附：Windows + WSL 调试的坑

- **WSL 默认看不到 USB 设备**——`usbipd-win` 把手机挂进 WSL
  （`usbipd bind --busid X-Y` + `attach --wsl`），或直接用 Windows 侧
  `fastboot.exe`（在 PATH 里加 platform-tools）
- **PowerShell → WSL 的 `$` 变量会被吞**——长命令一律写成脚本文件再执行
- **`fastboot flash userdata` 大文件会 `std::bad_alloc`**——
  先 `img2simg` 转 sparse 格式
- **USB 连接会抖**（`Status read failed (Too many links)`）——重试即可，
  通常刷写已成功
