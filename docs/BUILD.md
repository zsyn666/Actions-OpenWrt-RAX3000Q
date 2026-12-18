# RAX3000Q 板级适配与配置校验

## 配置层叠方式

`.config` 不是手写的一份，而是两层拼接后再 `make defconfig`：

1. **NSS 开关层**：直接取基线树自带的已验证 CI 配置 `.github/ci/ipq50xx/common.config`，
   过滤掉它的 target/profile 选择与 SQM、`ip-full`、`iperf3`、`dumpimage`、`ATH_DEBUG` 等附加项。
   → 上游改包名或新增 NSS 符号时自动继承，不会静默丢失卸载能力。
2. **覆盖层**：`configs/ipq50xx-nss.config`，只负责设备、精简包集与主题。

CI 随后会硬校验一批关键符号（`nss-tools-dwmac`、`nss-firmware`、`MAC80211_NSS_SUPPORT`、
`ATH11K_NSS_SUPPORT`、`NSS_DRV_WIFIOFFLOAD_ENABLE`、`kmod-qca-nss-drv-pppoe`、
`ipq-wifi-cmcc_rax3000q`、`ath11k-firmware-ipq5018-qcn6122`、`luci-theme-7dollar`），
任何一个被 `defconfig` 丢弃都会直接失败并打印诊断信息。

构建时还有两项检查。

- **NSS 运行时包名不硬编码**：构建时从 `package/feeds/nss/nss-tools*` 实际发现（当前为 `nss-tools-dwmac`），
  校验时用 `^CONFIG_PACKAGE_nss-tools[a-z0-9-]*=y` 匹配任意变体。
- **主题直接放进 `package/`**：不依赖 `feeds install -a` 去发现"在 `feeds update` 之后才出现"的目录。

## 符号核对（离线，对真实上游树）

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

## 离线自检

改动工作流或配置后可先本地复核（不需要 Linux 构建机）：

```bash
bash scripts/verify-offline.sh
```

覆盖：workflow YAML 可解析、4 个镜像脚本 `bash -n`、BDF 文件完整、`ALLWIFIBOARDS` 插入逻辑、
`.config` 层叠结果（设备符号/过滤项/NSS 开关继承）、NSS 运行时包发现与符号正则。

## 相对上游补的板级支持

该上游树已带 `cmcc_rax3000q` 的 DTS 与 `02_network`，但缺以下三项，由本仓库在构建时补上：

1. **ath11k BDF**：`board-data/cmcc_rax3000q/board-cmcc_rax3000q.{ipq5018,qcn6122}`
   在构建时复制进 `package/firmware/ipq-wifi/files/` 并注册到 `ALLWIFIBOARDS`，
   生成 `ipq-wifi-cmcc_rax3000q` 包（上游 qca-wireless 仓库尚未收录本机型）。
   同一份板级数据以多个 board name 注册：6.18 内核按
   `bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=CMCC-RAX3000Q` 查找，
   同时保留旧 QSDK 使用的 `qmi-board-id=36/96` 名称；缺少 255 名称时 ath11k
   会报 `failed to fetch board data ... qmi-board-id=255` 且两个 radio 都不出现。
2. **caldata 提取**：`files/etc/hotplug.d/firmware/12-ath11k-caldata-rax3000q`
   补上上游 `11-ath11k-caldata` 缺失的本机型分支，偏移沿用 QSDK 5.4 移植：
   2.4G `0x1000`、5G(QCN6122) `0x26800`，长度 `0x20000`，来源 ART 分区。
3. **板级设备树适配**：`patches/0001-ipq5018-rax3000q-adapt-dt-to-this-tree.patch`。
   上游树把 `ipq5018-qcn6122.dtsi` 换成了单 PD 版本，而 `ipq5018-rax3000q.dts`
   还是上游原样（引用 `q6_wcss_pd1/pd2`），**DTB 根本编译不过**：
   `ERROR (phandle_references): Reference to non-existent node or label "q6_wcss_pd1"`
   → `ERROR: target/linux failed to build.`。该 patch 把它改成与本树其它板一致的
   单根 PD + 用户 PD 模型，并补上 NSS 节点与 256 MB 档位的 Q6 内存布局
   （详见 [补丁说明](../patches/README.md)）。构建目录已有内核源码时，工作流会预检 DTB。全新运行器会跳过这一步。

## 刷完自检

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

## 已知风险

- 本机使用 256 MB 内存。NSS 使用 `NSS_MEM_PROFILE_LOW`，ath11k 在运行时选择内存档位。
- 上游设备树已移除固定的 `nand-ecc-strength`。构建时检查该属性没有被重新写入，并从上游 6.18 补丁集引入 Dosilicon SPI NAND 驱动支持。请先用 RAM 镜像验证闪存识别情况。
- 设备树把两个 radio 都打开了（上游原样是关的）。若实机 5G 起不来，先看
  `logread -e ath11k`：`user PD 2` 起不来说明复位 GPIO（27）与实机不符；
  `segment outside memory range` 说明 Q6 内存布局要调（对照
  `ipq5018-magic-mp02.dtsi`，同一参考设计）。
- 上游为个人维护的活跃分支，建议跑通后把 `REPO_BRANCH` 固定到具体 release tag 对应的 commit。
