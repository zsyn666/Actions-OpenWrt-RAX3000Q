# 刷机与回滚（RAX3000Q）

目标：从当前的 OpenWrt 21.02（QSDK 5.4）跨代升级到 OpenWrt SNAPSHOT（6.18 + NSS）。
跨大版本 + 跨 target 布局，属于高风险操作，**按顺序做，别跳步**。

## 0. 先备份（务必）

```sh
# 在现在跑着的 21.02 上
cat /proc/mtd                       # 记下分区表
dd if=/dev/mtd0 of=/tmp/mtd0.bin    # 按需备份关键分区（ART / factory / ubi）
```

至少备份：`0:art`（caldata 来源）、`factory`/`bdinfo`（MAC 等）。
把文件拷到电脑上保存，别只留在路由器里。

## 1. 准备两个镜像

从 [Releases](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/releases) 下载同一版本的 `*-squashfs-sysupgrade.bin`、`*-initramfs-uImage.itb` 和校验清单，按 [README](../README.md#固件) 核对 SHA-256。`*-squashfs-factory.ubi` 仅用于明确支持该格式的 U-Boot，不能作为 sysupgrade 镜像。

## 2. 升级路径

### 路径 A：兼容的 OpenWrt 系统

把已校验的 sysupgrade 镜像以 `/tmp/rax3000q.bin` 为名上传，在设备上先检查兼容性。

```sh
sysupgrade -T /tmp/rax3000q.bin
```

检查通过后再通过 LuCI 升级。跨大版本不建议保留旧配置。若校验失败，停止操作并核对硬件、镜像及分区布局，不要强制写入。

### 路径 B：U-Boot 刷（路径 A 失败或设备起不来时）

1. 电脑网卡设 `192.168.1.8`，接 **LAN1**；
2. 按住 reset 上电进 U-Boot Web（[hzyitc U-Boot](https://github.com/hzyitc/openwrt-redmi-ax3000/issues/73#issuecomment-2259591683)）；
3. 从内存临时引导 initramfs 镜像，检查网络与闪存识别情况；
4. 在 initramfs 系统里再 `sysupgrade` 刷 sysupgrade 镜像。

## 3. 刷完立即自检

```sh
nss-check
```

逐项看：

| 检查 | 期望 | 不符时含义 |
|---|---|---|
| `ls /etc/rc.d \| grep -i nss` | 有 `S19nss` | 运行时包没进镜像，卸载不会 arm |
| `ls /etc/modules.d/ath11k*` | **空** | ath11k 早于 NSS 核心加载，Wi-Fi 会走主机路径 |
| `grep -c dsa_port_from_netdev /lib/modules/$(uname -r)/ecm.ko` | `1` | ECM 没打 DSA 补丁，LAN/WAN 加速会卡死 |
| `logread -e nss \| tail` | 结尾 `NSS wired plane + ECM up` | 平面没起来 |
| `free -m` | 512 MB 档（≈480 可用） | 若 ≈240 MB，需改内存档位，见下 |
| `iwinfo` | 两个 radio 都在 | BDF/caldata 有问题 |

## 4. 内存配置

RAX3000Q 使用 256 MB 内存。构建时会校验 `CONFIG_NSS_MEM_PROFILE_LOW=y`，ath11k 在运行时根据可用内存选择档位。无需手动添加旧版的 ath11k 内存选项。

## 5. 回滚

优先使用已备份、确认适配本机分区的镜像。仓库保留了手动触发的 [21.02 工作流](../.github/workflows/build-openwrt.yml) 和旧版配置，但旧版软件源可能发生变化，请提前准备可用的恢复文件。

如果系统无法启动，请按当前 U-Boot 的说明进入恢复界面。核对设备型号、镜像格式和分区后再操作，不要覆盖引导程序与校准分区。

## 6. 收集诊断信息

```sh
nss-check > /tmp/nss-check.txt
logread > /tmp/logread.txt
dmesg > /tmp/dmesg.txt
cat /etc/openwrt_release
```

分享日志前先遮盖公网地址、密钥等敏感信息。`nss-check` 看平面状态，`dmesg` 看 ath11k/BDF/caldata 报错，
`logread` 看 `nss` 服务时序，`openwrt_release` 确认版本。
