# 故障排查记录

## 1. GPU 固件缺失导致 Linux 黑屏

### 症状

Linux 启动时能看到启动文字，但随后黑屏（有背光），无法进入 GNOME 桌面。

### 根本原因

`lib/rootfs-common.sh` 中的 `download_firmware()` 函数默认将固件下载到 `firmware-xiaomi-sheng/usr/lib`，而非 `firmware-xiaomi-sheng/usr/lib/firmware`。导致 `.deb` 包安装后固件位于 `/usr/lib/` 而非内核期望的 `/usr/lib/firmware/`。

缺失的关键固件：

| 固件 | 用途 |
|------|------|
| `qcom/a740_sqe.fw` | Adreno 740 GPU SQE 固件 |
| `qcom/gmu_gen70200.bin` | Adreno 740 GMU 固件 |
| `qcom/sm8550/sheng/*.mbn` | DSP/视频编解码器固件 |
| `ath12k/WCN7850/hw2.0/*` | WiFi 固件 |

### 修复

**代码修复**（已推送）：将 `download_firmware()` 默认路径改为 `firmware-xiaomi-sheng/usr/lib/firmware`。

**手动修复**（已刷入设备）：通过 TWRP 挂载 linux 分区，将所有固件从 `/usr/lib/` 复制到 `/usr/lib/firmware/`，并补充下载了 `a740_sqe.fw` 和 `gmu_gen70200.bin`（这两个文件在上游固件仓库中不存在，从 kernel.org linux-firmware 仓库获取）。

### 注意事项

- `a740_sqe.fw` 和 `gmu_gen70200.bin` 不在 `lzxcr/linux-firmware-sheng` 仓库中，需要从 https://git.kernel.org/pub/scm/linux/kernel/git/firmware/linux-firmware.git/ 下载
- 使用符号链接修复时注意相对路径深度，避免造成符号链接循环（ELOOP 错误 -40）

---

## 2. Android 无法启动（刷 Linux 后）

### 症状

刷入 Linux 双系统后，切回 Slot A 无法进入 Android，自动进入 TWRP Recovery。

### 原因

1. **userdata 文件系统格式错误**：用 `parted` 重建分区后格式化为 ext4，但小米 Android 要求 userdata 为 f2fs 格式
2. **metadata 分区残留旧加密数据**：Android 文件加密（FBE）的元数据和旧 userdata 绑定，不清除会导致 Android 无法解密
3. **userdata 分区残留旧文件系统标记**：`fastboot -w` 擦除后 Android 首次启动时自动格式化

### 修复

在 fastboot 模式下执行：

```bash
# 1. 清除 metadata 分区（Android 加密元数据）
fastboot erase metadata

# 2. 擦除 userdata 分区
fastboot -w

# 3. 确保激活 Slot A
fastboot --set-active=a

# 4. 重启
fastboot reboot
```

Android 首次启动时会自动格式化 userdata 为 f2fs 并初始化系统。

### 注意事项

- `fastboot -w` 可能报 `make_f2fs failed` 错误，这正常 — Android 会自行格式化
- 如果仍无法启动，可通过 TWRP 手动格式化：`make_f2fs -f /dev/block/sda29`
- 不要手动用 ext4 格式化 userdata，Android 不兼容

---

## 3. 双系统分区方案

### 分区表

| 编号 | 名称 | 文件系统 | 大小 | 用途 |
|------|------|----------|------|------|
| 28 | super | - | 11.8GB | Android 系统镜像 |
| 29 | userdata | f2fs | 200GB | Android 用户数据 |
| 30 | linux | ext4 | 49.5GB | Ubuntu rootfs |

### 槽位分配

| 槽位 | boot | rootfs |
|------|------|--------|
| Slot A | Android 内核（原厂） | userdata（Android） |
| Slot B | Linux 内核（boot_sheng_dualboot.img） | linux（Ubuntu） |

### 切换系统

```bash
# Android → Linux
fastboot --set-active=b && fastboot reboot

# Linux → Android
fastboot --set-active=a && fastboot reboot
```

---

## 4. 构建相关修复

### alsa-ucm-conf 文件冲突

构建 rootfs 时 `alsa-xiaomi-sheng.deb` 与 Ubuntu 自带的 `alsa-ucm-conf` 包文件冲突。

修复：在 `build-ubuntu26-rootfs.sh` 中添加 `--force-overwrite`：

```bash
chroot "$ROOTDIR" bash -c "export DEBIAN_FRONTEND=noninteractive && apt-get -o Dpkg::Options::='--force-overwrite' install -y /tmp/*.deb"
```

### ARM64 debootstrap 镜像

x86 上构建 ARM64 rootfs 需要使用 `ports.ubuntu.com` 镜像，而非清华镜像的 `/ubuntu/` 路径。

### GitHub Actions Fork 下载内核

Fork 仓库没有 kernel-bundle Release，需要 fallback 到上游仓库下载。
