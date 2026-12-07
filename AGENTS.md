# Working on this repository as an agent

本文件面向被要求**刷机 / 移植 / 调试**的 LLM 代理。先读完这个再动手。
文档主体为中文。

如果只是小改动（typo、脚本微调）：跑断言、别绕过失败的断言、别碰下面"绝不写入"的分区。

---

## 这个仓库是什么

Redmi K40 / POCO F3（`alioth`，骁龙 870）上的 Ubuntu 24.04 GNOME：
主线内核 7.2.8（ROCKNIX 基线 + alioth 硬件补丁）+ 原厂 ABL 引导 +
userdata 分区上的 rootfs。

移植中有两个教训决定了本仓库的行为准则：

1. **几乎所有硬件 bug 的病因都离症状很远。** 黑屏是四个独立缺陷叠加；
   "SSH 卡顿"是 WiFi 省电；"应用启动 25 秒"是门户服务被 X11 环境变量搞崩。
   从症状直接猜病因，在这个仓库里基本都会猜错，代价是刷机次数和硬件损耗。
2. **规则要被检查，不能只靠记忆。** 只存在于注释里的规则，
   下一个着急的人一定会违反。

---

## 硬规则

**绝不写入这些分区：**

| 分区 | 原因 |
|---|---|
| `abl_a`, `abl_b` | bootloader。写坏只能靠高通 EDL 9008 + 签名 firehose 救砖 |
| `super` | Android 系统分区。不动它 = 随时可救回 Android |
| `vbmeta` | 从不需要。设备以 `verifiedbootstate=orange` 运行 |

**`userdata` 可写但不可逆。** Ubuntu rootfs 就住在上面。只有
`flash.sh --install` 会写它，且必须由**操作者本人**在交互式终端输入 `ERASE`
（脚本设计成 AI/脚本无法代输）。

**固件必须用机内签名版。** `a650_zap.mbn` / `adsp.mbn` 走 TrustZone PAS 验证，
linux-firmware 的通用签名版会被拒收（-EINVAL），症状是黑屏/无声，
且文件大小与通用版**完全相同**（zap 两边都是 13964 字节），
光看文件名/大小/存在性都发现不了。见 `scripts/extract-alioth-firmware.sh`。
**不要提交固件到 git。**

**日志/转储提交前抹掉设备唯一标识**：MAC、`ro.boot.cpuid`、序列号、
触控 lockdown info、vbmeta 摘要、PARTUUID。

---

## 文档阅读顺序

| 你要做什么 | 读什么 |
|---|---|
| 任何事 | 本文件 → [README.md](README.md) |
| 刷机 / 调硬件 / 改内核 | [docs/pitfalls.md](docs/pitfalls.md)——每条坑的实测记录 |
| 构建环境 | [docs/prerequisites.md](docs/prerequisites.md) |
| 引导链细节 | [docs/boot-chain.md](docs/boot-chain.md) |

`docs/pitfalls.md` 按"症状 → 误诊 → 真因"组织。改某个子系统前，
先读对应章节——每节几乎都记录着一个"看起来对"的错误答案。

---

## 任务 A：刷入本仓库的镜像

前提（代理无法提供）：已解锁 bootloader、物理接触设备、操作者知晓 userdata 会被清空。

```bash
./build-kernel.sh          # 内核 + DTB + 模块（需 docker/podman + ROCKNIX 检出）
./scripts/make-rootfs.sh   # Ubuntu rootfs（需签名固件）
./build-images.py          # 打包 boot.img + userdata.img
for t in scripts/assert-*; do bash "$t" || echo "FAILED: $t"; done
./flash.sh --install       # 打印计划后等待操作者输入 ERASE
```

**不要替操作者输入 `ERASE`。** 提示设计成交互式终端，
就是为了让脚本/代理无法代劳。

## 任务 B：调试硬件问题

按 `docs/pitfalls.md` 的对应章节走。通用纪律（来自上游项目，付出过代价）：

- **改代码前先在真机上验证前提。** 这个仓库里不止一轮工作花在了修一个根本没坏的东西上。
- **阶段一（无 rootfs）里 `=m` 等于不存在。** 没有 modprobe，模块永远不加载，
  症状是"设备不存在"而不是"缺模块"。
- **连续猜错两次就停下来打印数据。** 用串口日志（`scripts/log-console.ps1`）
  或 initramfs shell，别第三次猜。

## 调试通道

- **USB 串口控制台**：内核 `console=ttyGS0`，Windows 侧 COM3/COM4；
  `scripts/log-console.ps1` 抓取内核日志
- **SSH**：rootfs 预装 OpenSSH（`k40`/`k40`）；USB NCM 网卡 IP `172.16.42.1`
- **initramfs shell**：`steamos.usbshell=1`，ttyGS1 上有最小 root shell（无 coreutils）

---

## 断言套件

`scripts/assert-*` 每个守一件事。失败时**不要绕过**——
要么代码错了，要么断言过时了（那就明确地改断言并说明）。
把断言删掉让它变绿，是本仓库唯一真正禁止的事。
