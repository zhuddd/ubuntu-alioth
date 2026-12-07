# CREDITS

本仓库是社区成果的汇编与再验证。所有硬件适配的"正确答案"几乎都来自以下项目，
这里逐一标注借鉴的内容。

## 主要来源

### [ShouChenICU/SteamOSforAlioth](https://github.com/ShouChenICU/SteamOSforAlioth)（GPL-2.0）

Valve ARM64 SteamOS 在 Redmi K40 上的移植。本仓库大量借鉴：

- **内核构建体系**：`build-alioth-kernel.sh` 的包装思路、ROCKNIX 基线用法、
  busybox 架构断言等六条前提检查
- **alioth 硬件补丁**：面板（AMS667XX01）与触控（FT8756）驱动移植、
  音频 TDM→MI2S 三补丁、GPU 负载率导出补丁
- **"黑屏是四个缺陷叠加"的结论**：GPU 时钟上限（删 650–925MHz 九档）、
  TrustZone 拒收通用签名固件、`/home` 幻影挂载、drop-in 超时
- **机内签名固件提取**：`extract-alioth-firmware.sh` 的 PIL 分段合并逻辑
  （`a650_zap.mdt + .bNN` → `a650_zap.mbn`）
- **文档与仓库规范**：AGENTS.md 的硬规则格式、断言驱动的构建流程、
  "猜两次不中就打印数据"的调试纪律
- **cmdline 关键参数**：`ft8756.ignore_id=1`、`initcall_blacklist=simpledrm_platform_driver_init`、
  `fw_devlink.sync_state=timeout`、`mem_sleep_default=s2idle` 等

### [Techuouo520/linux7.2.2-alioth-mainline](https://github.com/Techuouo520/linux7.2.2-alioth-mainline)（GPL-2.0）

Linux 7.2.2 主线内核移植 + Ubuntu 26.04 GNOME。本仓库借鉴：

- **启动链路线**：原厂 ABL → Android boot.img（header v2）→ userdata 上的 rootfs
  ——本仓库的启动方案与之一致
- **不换 bootloader 的决策**：abl_a/abl_b 只能 EDL 9008 救砖，绝不写入

### [naruse-love/k40-alioth-ubuntu](https://github.com/naruse-love/k40-alioth-ubuntu)

Ubuntu 24.04 GNOME rootfs 构建思路（mmdebstrap + chroot 配置）。本仓库借鉴：

- rootfs 软件包选型（GNOME/Mesa Turnip/PipeWire/中文字体）
- rootfs 内的实用配置（zram、电源策略、USB NCM gadget、SSH 加固）

### [ROCKNIX/distribution](https://github.com/ROCKNIX/distribution)

内核基线（tag `20261001`，commit `c445081`）：sm8250 平台支持、
4K 页/抢占/MGLRU 配置。本仓库直接以其 `linux.aarch64.conf` 为内核配置基础。

### [postmarketOS / pmaports](https://gitlab.postmarketos.org/postmarketOS/pmaports)

alioth 设备树（`sm8250-xiaomi-alioth.dts`）与面板/触控驱动的上游来源
（经 SteamOSforAlioth 转植）。

### [hashtagbasit/SteamOS-ARM-Port](https://github.com/hashtagbasit/SteamOS-ARM-Port)

SteamOSforAlioth 的上游项目，提供内核构建容器与 `mkbootimg` 工具链基础。

## 其他工具与资源

- [libavb](https://android.googlesource.com/platform/external/avb/) — AVB 结构解析（调试固件签名问题时参考）
- [dosfstools / mtools](https://www.gnu.org/software/mtools/) — FAT32 ESP 制作
- [usbipd-win](https://github.com/dorssel/usbipd-win) — Windows 侧 USB 挂载进 WSL 调试
- Ubuntu / Debian 社区文档

## 免责声明

- 与 Valve、Xiaomi、Qualcomm 无任何关联
- 机内签名固件（`a650_zap.mbn`、`adsp.mbn`）是小米签发的专有固件，
  **不可再分发**——请从自己的设备提取
- 刷机有风险，变砖需 EDL 9008 + 授权线刷工具救砖（本仓库从不触碰 abl/super/vbmeta，
  但 userdata 写入不可逆）
