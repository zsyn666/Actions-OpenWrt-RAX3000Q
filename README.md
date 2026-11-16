# Actions-OpenWrt-RAX3000Q

CMCC RAX3000Q（IPQ5018 + QCN6122）固件构建，GitHub Actions 出包。

**目标**：默认开启 Wi-Fi NSS 与 NAT NSS、最精简固件、主题使用
[luci-theme-7dollar](https://github.com/itsmaiGe/luci-theme-7dollar)、
仅包含上游默认软件包，不集成第三方插件。

## 当前构建（`Build RAX3000Q NSS`）

| 项目 | 值 |
|---|---|
| 源码 | [kuncy7/openwrt-nss-edma](https://github.com/kuncy7/openwrt-nss-edma) @ `c3po-tag-8021q` |
| 版本 | OpenWrt **SNAPSHOT**（main 主线；`include/version.mk` 里 `VERSION_NUMBER` 默认 `SNAPSHOT`，非编号发布分支） |
| 内核 | Linux 6.18，`qualcommax/ipq50xx`，apk 包管理 |
| NSS 数据面 | `nss-tools-dwmac` + `qca-nss-drv` + `qca-nss-ecm`（NAT 卸载） |
| NSS 无线 | `MAC80211_NSS_SUPPORT` + `ATH11K_NSS_SUPPORT`（Wi-Fi 卸载，默认 `wifi_offload=1`） |
| 固件版本 | NSS FW `12.5-210-MP` |
| 主题 | `luci-theme-7dollar`（默认） |
| 配置种子 | `configs/ipq50xx-nss.config` |

工作流：`.github/workflows/build-nss.yml`（手动 / 每周二 / `repository_dispatch`）。

### 配置层叠方式

`.config` 不是手写的一份，而是两层拼接后再 `make defconfig`：

1. **NSS 开关层**：直接取基线树自带的已验证 CI 配置 `.github/ci/ipq50xx/common.config`，
   过滤掉它的 target/profile 选择与 SQM、`ip-full`、`iperf3`、`dumpimage`、`ATH_DEBUG` 等附加项。
   → 上游改包名或新增 NSS 符号时自动继承，不会静默丢失卸载能力。
2. **覆盖层**：`configs/ipq50xx-nss.config`，只负责设备、精简包集与主题。

CI 随后会硬校验一批关键符号（`nss-tools-dwmac`、`nss-firmware`、`MAC80211_NSS_SUPPORT`、
`ATH11K_NSS_SUPPORT`、`NSS_DRV_WIFIOFFLOAD_ENABLE`、`kmod-qca-nss-drv-pppoe`、
`ipq-wifi-cmcc_rax3000q`、`ath11k-firmware-ipq5018-qcn6122`、`luci-theme-7dollar`），
任何一个被 `defconfig` 丢弃都会直接失败并打印诊断信息。

runner 默认 `ubuntu-24.04`，可在手动触发时用 `runner` 输入改成 `ubuntu-26.04`（上游 CI 用的是后者）。

### 两种运行模式

手动触发时的 `mode` 输入：

| 模式 | 行为 | 耗时 |
|---|---|---|
| `full`（默认） | 完整编译并发布 release | 1~2 小时 |
| `config` | 只跑到 `make defconfig` + 关键符号校验，把结果写进 job summary，不编译 | 5~10 分钟 |

先用 `config` 模式确认配置层没问题，再跑 `full`，可以省掉大量无效等待。

另外两个防猜测设计：

- **NSS 运行时包名不硬编码**：构建时从 `package/feeds/nss/nss-tools*` 实际发现（当前为 `nss-tools-dwmac`），
  校验时用 `^CONFIG_PACKAGE_nss-tools[a-z0-9-]*=y` 匹配任意变体。
- **主题直接放进 `package/`**：不依赖 `feeds install -a` 去发现"在 `feeds update` 之后才出现"的目录。

### 符号核对（离线，对真实上游树）

把基线树（`c3po-tag-8021q`）、NSS feed（`ipq50xx-rebase`）、LuCI（`master`）稀疏克隆到本地后，
逐一核对种子里 32 个符号的定义位置，结论：

- 全部有定义（`nss-tools-dwmac` 在树内 `package/nss/nss-tools/Makefile`；
  `nss-firmware`/`qca-nss-drv` 系列在 feed；`ath11k-firmware-ipq5018-qcn6122` 在树内 `package/firmware/`）。
- **PPPoE 需要两个开关**：`CONFIG_NSS_DRV_PPPOE_ENABLE`（编译进驱动，默认 `n`）
  + `CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe`（连接管理器）。后者带 `+@NSS_DRV_PPPOE_ENABLE`，
  不开前者时**包根本不可选、defconfig 会静默丢弃**，表现为"能连上但永不卸载、日志无提示"。
  基线树自带的 CI 配置只设了后者 —— 本仓库两个都设。
- `nss-tools-dwmac` 硬依赖 `+ip-full`，所以 `ip-full` 无法从"最精简"里去掉（依赖解析会加回来）。
- `luci` 是 LuCI collection 包（`LUCI_BASENAME:=luci`），自带 `luci-app-package-manager`。
- **BDF 安装路径已按真实 Makefile 核对**：`ipq-wifi-install-ath11-one-to` 把
  `board-*.ipq5018` → `/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin`、
  `board-*.qcn6122` → `/lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin`，与 caldata 脚本路径一致；
  `generate-ipq-wifi-package` 生成 `ipq-wifi-cmcc_rax3000q`。
- **主题兼容性**：7Dollar 带 `ucode/template`，`luci.mk` 因此要求 `ucode >= 2026.02.27`；
  树内 ucode 是 `2026-10-28`，满足。

### 离线自检

改动工作流或配置后可先本地复核（不需要 Linux 构建机）：

```bash
bash scripts/verify-offline.sh
```

覆盖：workflow YAML 可解析、4 个镜像脚本 `bash -n`、BDF 文件完整、`ALLWIFIBOARDS` 插入逻辑、
`.config` 层叠结果（设备符号/过滤项/NSS 开关继承）、NSS 运行时包发现与符号正则。

### 相对上游补的板级支持

该上游树已带 `cmcc_rax3000q` 的 DTS 与 `02_network`，但缺以下三项，由本仓库在构建时补上：

1. **ath11k BDF**：`board-data/cmcc_rax3000q/board-cmcc_rax3000q.{ipq5018,qcn6122}`
   在构建时复制进 `package/firmware/ipq-wifi/files/` 并注册到 `ALLWIFIBOARDS`，
   生成 `ipq-wifi-cmcc_rax3000q` 包（上游 qca-wireless 仓库尚未收录本机型）。
2. **caldata 提取**：`files/etc/hotplug.d/firmware/12-ath11k-caldata-rax3000q`
   补上上游 `11-ath11k-caldata` 缺失的本机型分支，偏移沿用 QSDK 5.4 移植：
   2.4G `0x1000`、5G(QCN6122) `0x26800`，长度 `0x20000`，来源 ART 分区。
3. **板级设备树适配**：`patches/0001-ipq5018-rax3000q-adapt-dt-to-this-tree.patch`。
   上游树把 `ipq5018-qcn6122.dtsi` 换成了单 PD 版本，而 `ipq5018-rax3000q.dts`
   还是上游原样（引用 `q6_wcss_pd1/pd2`），**DTB 根本编译不过**：
   `ERROR (phandle_references): Reference to non-existent node or label "q6_wcss_pd1"`
   → `ERROR: target/linux failed to build.`。该 patch 把它改成与本树其它板一致的
   单根 PD + 用户 PD 模型，并补上 NSS 节点与 256 MB 档位的 Q6 内存布局
   （详见 `patches/README.md`）。工作流在编译前会先单独编译这张 DTB 做预检。

### 刷机

**产物**：`-squashfs-factory.ubi`（现有 hzyitc U-Boot 网页刷机用）、
`-squashfs-sysupgrade.bin`（已在跑 OpenWrt 时升级用）、`-initramfs-uImage.itb`
（RAM 启动/救砖），外加 `sha256sums` 与 `.manifest`。工作流出包后会校验这三类镜像
都存在、大小没超 `IMAGE_SIZE`（59392k）。
完整的刷机 / 自检 / 回滚步骤见 **[docs/FLASH.md](docs/FLASH.md)**，下面是最短路径。

首次从其他 OpenWrt 迁移：

1. 先在 U-Boot（[hzyitc U-Boot](https://github.com/hzyitc/openwrt-redmi-ax3000/issues/73#issuecomment-2259591683)）
   下刷入 `*factory.ubi`（或任一 `*initramfs*` 镜像），或先刷回旧版 21.02 固件；
2. 启动后 `sysupgrade` 刷入本 release 的 `openwrt-qualcommax-ipq50xx-cmcc_rax3000q-squashfs-sysupgrade.bin`；
3. 跨大版本升级若被拒绝，先 `sysupgrade -T` 确认只有版本检查告警，再 `sysupgrade -F` 一次。

### 刷完自检

```sh
nss-check
```

关键几项：

```sh
ls /etc/rc.d | grep -i nss            # 应有 S19nss
ls /etc/modules.d/ath11k*             # 必须为空（否则 Wi-Fi 走在主机路径）
grep -c dsa_port_from_netdev /lib/modules/$(uname -r)/ecm.ko   # 1 = ECM 已打 DSA 补丁
logread -e nss | tail -20             # 结尾应为 "NSS wired plane + ECM up"
```

### 已知风险

- 上游 `cmcc_rax3000q` 未被其 CI 覆盖（其 release 分组里没有本机型），本仓库是首个验证者。
- 内存档位按 256 MB（`NSS_MEM_PROFILE_LOW` + `ATH11K_MEM_PROFILE_256M`，实机
  `free -m` 约 240 MB）配置，工作流会硬校验这两个 choice 没被 `defconfig` 改回去。
- 设备树把两个 radio 都打开了（上游原样是关的）。若实机 5G 起不来，先看
  `logread -e ath11k`：`user PD 2` 起不来说明复位 GPIO（27）与实机不符；
  `segment outside memory range` 说明 Q6 内存布局要调（对照
  `ipq5018-magic-mp02.dtsi`，同一参考设计）。
- 上游为个人维护的活跃分支，建议跑通后把 `REPO_BRANCH` 固定到具体 release tag 对应的 commit。

## 旧构建（`Build OpenWrt 21.02 (legacy)`）

OpenWrt 21.02 + QSDK 5.4 内核（[kkstone/immortalwrt-ipq50xx](https://github.com/kkstone/immortalwrt-ipq50xx)），
保留仅作回滚。该线无更新版本，且 LuCI 为 Lua 版，**无法使用 7Dollar 主题**。

## 致谢

- [kuncy7/openwrt-nss-edma](https://github.com/kuncy7/openwrt-nss-edma) — 当前基线
- [kkstone/immortalwrt-ipq50xx](https://github.com/kkstone/immortalwrt-ipq50xx) — 21.02 基线、BDF 与 caldata 偏移
- [itsmaiGe/luci-theme-7dollar](https://github.com/itsmaiGe/luci-theme-7dollar) — 主题
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) — 工作流骨架

## License

[MIT](LICENSE) © P3TERX
