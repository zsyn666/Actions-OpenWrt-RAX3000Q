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

从本仓库 release 下载：

- `openwrt-qualcommax-ipq50xx-cmcc_rax3000q-squashfs-sysupgrade.bin` —— 目标固件
- `*initramfs*`（若 release 里有）—— 用于 U-Boot 下临时启动

**没有 factory 镜像**：这棵基线树只产 sysupgrade。

## 2. 升级路径

### 路径 A：直接从 21.02 sysupgrade（先试这条）

```sh
# 传镜像到 /tmp
sysupgrade -T /tmp/openwrt-qualcommax-ipq50xx-cmcc_rax3000q-squashfs-sysupgrade.bin
```

- `-T` 只做校验。若输出**只有**"镜像与当前设备不符/版本检查"一类告警，继续；
- 若报的是镜像损坏、分区不匹配，停下，走路径 B。

```sh
sysupgrade -F /tmp/openwrt-qualcommax-ipq50xx-cmcc_rax3000q-squashfs-sysupgrade.bin
```

`-F` 跳过版本检查。**不要**加 `-n`（保留配置）以外的花活；首次建议不保留配置。

### 路径 B：U-Boot 刷（路径 A 失败或设备起不来时）

1. 电脑网卡设 `192.168.1.8`，接 **LAN1**；
2. 按住 reset 上电进 U-Boot Web（[hzyitc U-Boot](https://github.com/hzyitc/openwrt-redmi-ax3000/issues/73#issuecomment-2259591683)）；
3. 先刷 initramfs 镜像 → 启动后进系统；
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

## 4. 若内存是 256 MB

镜像默认按 512 MB 配（`NSS_MEM_PROFILE_MEDIUM` + `ATH11K_MEM_PROFILE_1G`）。
若 `free -m` 显示约 240 MB，在 `configs/ipq50xx-nss.config` 改成：

```
CONFIG_NSS_MEM_PROFILE_LOW=y
CONFIG_ATH11K_MEM_PROFILE_256M=y
```

并删掉 `CONFIG_NSS_MEM_PROFILE_MEDIUM` / `CONFIG_ATH11K_MEM_PROFILE_1G`，重新出包。

## 5. 回滚

### 回滚到 21.02（软件层）

仓库保留了 legacy 工作流（`Build OpenWrt 21.02 (legacy)`，手动触发）+ 原 `.config`。
跑一次即可拿到 21.02 镜像，再 sysupgrade 回去。

### 设备起不来（硬件层）

U-Boot Web（192.168.1.8 / LAN1）可以刷任何镜像，包括回滚包。
只要 U-Boot 还在，设备不算变砖；**不要**去动 U-Boot 分区。

## 6. 出问题时请回传

```sh
nss-check > /tmp/nss-check.txt
logread > /tmp/logread.txt
dmesg > /tmp/dmesg.txt
cat /etc/openwrt_release
```

四份文件贴回来即可定位：`nss-check` 看平面状态，`dmesg` 看 ath11k/BDF/caldata 报错，
`logread` 看 `nss` 服务时序，`openwrt_release` 确认版本。
