# 刷入文档（面向 AI 代理）

> 本文档供执行刷机任务的 AI 代理使用。硬规则见 [AGENTS.md](../AGENTS.md)。
> 小白版见 [flash-beginner.md](flash-beginner.md)。

## 目标与前提

把 Ubuntu 24.04 刷进 Redmi K40（alioth）。前提（代理无法提供）：

- 已解锁 bootloader（`fastboot getvar unlocked` 应为 `yes`）
- 手机可进 fastboot（音量下 + 电源）
- 操作者已知晓 **userdata 将被清空** 且已获得其明确同意
- PC 侧有 `fastboot`（Windows：platform-tools；WSL 需 usbipd 挂载或用 Windows 侧）

## 产物清单（缺一不可）

| 文件 | 来源 | 校验 |
|---|---|---|
| `boot-alioth-1.0.img` | Release 下载 | SHA256SUMS.txt |
| `userdata-alioth-1.0.img.gz` | Release 下载 | SHA256SUMS.txt |
| `k40-ubuntu-toolkit-1.0.tar.gz` | Release 下载 | SHA256SUMS.txt |
| 签名固件 `a650_zap.mbn` + `adsp.mbn` | **操作者自备**（见下） | 大小 13964 / ~21MB |

**签名固件不可代为生成、不可从公网下载通用版替代。**
TrustZone 拒收通用签名（症状黑屏/无声），且大小与通用版相同——
只接受从操作者自己的手机/线刷包提取的版本（`scripts/extract-alioth-firmware.sh`）。

## 执行序列

### 0. 校验

```bash
sha256sum -c SHA256SUMS.txt        # 全部 OK 才继续
fastboot devices                     # 必须列出设备
fastboot getvar unlocked 2>&1 | grep -q 'unlocked: yes' || echo "BL 未解锁，停止"
```

### 1. 解压 rootfs（~1 分钟）

```bash
gunzip -k userdata-alioth-1.0.img.gz
```

### 2. 刷写（顺序固定）

```bash
fastboot erase dtbo_a && fastboot erase dtbo_b   # ① 必须：DTBO 污染主线 DTB
fastboot flash boot_a boot-alioth-1.0.img        # ② 双槽同一镜像
fastboot flash boot_b boot-alioth-1.0.img
fastboot flash userdata userdata-alioth-1.0.img  # ③ 不可逆 ★
fastboot --set-active=a                          # ④ 清 unbootable 标志
fastboot continue                                # ⑤ 或等用户手动开机
```

**绝不执行**：`fastboot flash abl_*`、`fastboot flash super`、`fastboot flash vbmeta*`
（abl 写坏只能 EDL 9008 救；super 动了 Android 就回不去了）。

**③ 步的 ERASE 确认必须由操作者本人在交互式终端输入**——
`flash.sh` 的 `read -r` 设计即为此。不要用管道喂 `echo ERASE` 代输。

### 3. 首启观察（1-2 分钟）

预期：黑屏数秒 → 启动日志（可选）→ GDM 登录界面（竖屏）。
文件系统自动扩容（alioth-growfs 服务）。

异常分支：

| 现象 | 处置 |
|---|---|
| 卡小米 logo / 反复重启 | dtbo 没清干净？重新 `fastboot erase dtbo_a/b` |
| `root mount failed` + `can't access tty` | cmdline 缺 `steamos.root=PARTLABEL=userdata`（检查 boot.img） |
| 黑屏但系统疑似在跑 | 大概率缺签名固件（GPU 初始化失败）——先完成步骤 4 |
| 回到 fastboot | 记录屏幕文字；查 docs/pitfalls.md 对应章节 |

### 4. 注入签名固件（GPU/音频必需）

```bash
# 操作者提供 modem-dir / vendor-dir 后：
scripts/extract-alioth-firmware.sh <modem-dir> <vendor-dir> work/alioth-firmware
# 首启后 SSH（k40/k40）注入：
sudo cp work/alioth-firmware/qcom/sm8250/*.mbn /usr/lib/firmware/qcom/sm8250/
sudo reboot
```

验证：`vulkaninfo --summary` 应出现 `Turnip Adreno (TM) 650`；
`dmesg | grep zap` 不应有 `error -22`。

### 5. 验收清单

```bash
uname -r                                   # 7.2.8-sm8250-steamos
vulkaninfo --summary | grep Turnip         # GPU ✓
ip link show wlp1s0                        # WiFi ✓
df -h /                                    # ~222G（扩容完成）
systemctl is-active gdm3 ssh               # 桌面 + SSH ✓
```

## 与操作者协作的边界

- **必须由操作者做**：进 fastboot（按键）、输入 ERASE、提供固件来源、
  首启后在屏幕上确认桌面出现
- **代理做**：校验、解压、执行刷写命令、注入固件、验收
- **每步报告实测结果**而非预期（"vulkaninfo 输出了 Turnip"而不是"GPU 应该好了"）

## 回退

- 只是想回 Android：官方线刷包刷 `boot`/`dtbo` + 清 `userdata`（super 未动）
- 刷入后任何阶段手机无响应：长按电源 15 秒强制关机 → 音量下+电源进 fastboot
  （fastboot 在 bootloader 里，永远可达）
