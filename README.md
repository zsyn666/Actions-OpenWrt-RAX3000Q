# CMCC RAX3000Q OpenWrt NSS 固件构建

使用 GitHub Actions 从源码编译 **中国移动 RAX3000Q（IPQ5018）** 固件，基于 OpenWrt SNAPSHOT 和 Linux 6.18，默认启用 NSS 有线和无线加速。

[![固件构建](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/actions/workflows/build-nss.yml/badge.svg?branch=main)](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/actions/workflows/build-nss.yml)
![OpenWrt](https://img.shields.io/badge/OpenWrt-SNAPSHOT-blue)
![Device](https://img.shields.io/badge/Device-CMCC%20RAX3000Q-green)
![Target](https://img.shields.io/badge/Target-qualcommax%2Fipq50xx-orange)

## 简介

和 [360 T7](https://github.com/zsyn666/360T7_immortalwrt_25.12)、[KST WF3000A](https://github.com/zsyn666/KST-WF3000A_immortalwrt_25.12) 一样，保留上游默认软件包，使用 **7Dollar** 主题并默认简体中文，不额外集成第三方 LuCI 插件。

本机型使用 [kuncy7/openwrt-nss-edma](https://github.com/kuncy7/openwrt-nss-edma/tree/c3po-tag-8021q) 的 `c3po-tag-8021q` 分支。构建时补齐无线板级数据、校准脚本和设备树补丁，并针对不同 SPI NAND 调整 ECC 参数选择。

## 截图

实机运行 OpenWrt SNAPSHOT + NSS，中文 7Dollar 主题：

| 总览 | Wi-Fi | 运行状态 |
| --- | --- | --- |
| <img src="docs/screenshots/luci-overview.png" width="260"> | <img src="docs/screenshots/luci-wifi.png" width="260"> | <img src="docs/screenshots/luci-status.png" width="260"> |

## 硬件

| 项目 | 规格 |
| --- | --- |
| 机型 | 中国移动 RAX3000Q（`cmcc_rax3000q`） |
| SoC | Qualcomm IPQ5018 |
| 内存 | 256 MB，使用 NSS 低内存配置 |
| 无线 | IPQ5018 + QCN6122，ath11k |
| 网口 | 4 个千兆以太网口，QCA8337 DSA |

## 目录

| 路径 | 用途 |
| --- | --- |
| [.github/workflows/build-nss.yml](.github/workflows/build-nss.yml) | Linux 6.18 NSS 构建与发布 |
| [configs/ipq50xx-nss.config](configs/ipq50xx-nss.config) | 机型、软件包与主题配置 |
| [board-data/](board-data/) | ath11k 无线板级数据 |
| [patches/](patches/) | 设备树、无线和 NAND 适配 |
| [files/](files/) | 首次启动配置、校准脚本与 `nss-check` |
| [docs/BUILD.md](docs/BUILD.md) | 配置合并、板级适配、离线检查与已知问题 |

## 构建

打开 [Build RAX3000Q NSS](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/actions/workflows/build-nss.yml)，点击 **Run workflow**，选择 `main` 分支和 `mode`。首次修改配置时建议先跑 `config`。

| 模式 | 产物 | 下载位置 |
| --- | --- | --- |
| `config` | 运行 `make defconfig` 并校验机型、无线和 NSS 选项，导出 `.config` | 本次运行的 Artifacts |
| `initramfs` | RAM 启动镜像，不发布正式固件 | 本次运行的 Artifacts |
| `full`（默认） | 完整固件、软件包清单和校验文件 | [Releases](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/releases) |

工作流使用 GitHub 托管的 Ubuntu 24.04，每周二北京时间 16:00 定时完整构建。发布使用仓库自带的 `GITHUB_TOKEN`，无需配置个人令牌。

[旧版 21.02 工作流](.github/workflows/build-openwrt.yml) 使用 QSDK 5.4，仅供手动构建回滚版本，不支持 7Dollar 主题。

## 固件

**[下载最新版固件](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/releases/latest)** · [查看所有发行版](https://github.com/zsyn666/Actions-OpenWrt-RAX3000Q/releases)

手动或定时完成 `full` 构建后，工作流会自动创建或更新 `6.18-cmcc_rax3000q`，标记为 Latest，并核对本次上传的 5 个附件的 SHA-256。校验通过后，运行摘要会显示下载链接。首次完整构建成功前没有可下载的发行版。文件名前缀包含实际内核版本。

| 文件 | 用途 |
| --- | --- |
| `*-squashfs-factory.ubi` | 适用于明确支持该格式的 U-Boot 刷机界面 |
| `*-squashfs-sysupgrade.bin` | 已运行兼容 OpenWrt 系统时升级 |
| `*-initramfs-uImage.itb` | 从内存临时启动，适合先检查硬件兼容性 |
| `*.manifest` | 固件内的软件包和版本清单 |
| `sha256sums-cmcc_rax3000q` | SHA-256 校验清单 |

将同一版本的镜像和校验清单放在同一目录，在 Linux 下执行以下命令。确认所下载镜像显示 `OK`。

```bash
sha256sum --check --ignore-missing sha256sums-cmcc_rax3000q
```

## 刷机

**仅适用于 RAX3000Q。** 刷机前确认机型、分区布局、NAND 型号和引导程序，备份原厂分区及无线校准数据。跨版本迁移建议先从 RAM 启动测试。设备或分区校验失败时请停止刷写。

详细步骤见[刷机与回滚](docs/FLASH.md)。启动后访问 `192.168.1.1`，通过 SSH 运行 `nss-check`，检查 NSS、ECM 和无线卸载状态。

## 自定义

- **软件包**：编辑 [ipq50xx-nss.config](configs/ipq50xx-nss.config)，修改后用 `config` 模式检查最终配置。
- **默认设置**：修改 [files/etc/uci-defaults/](files/etc/uci-defaults/) 中对应的首次启动脚本。
- **源码与主题**：在 [build-nss.yml](.github/workflows/build-nss.yml) 中调整 `REPO_BRANCH` 或 `THEME_BRANCH`。更新上游后请重新核对补丁。

## 致谢

- [kuncy7/openwrt-nss-edma](https://github.com/kuncy7/openwrt-nss-edma) — 当前基线
- [kkstone/immortalwrt-ipq50xx](https://github.com/kkstone/immortalwrt-ipq50xx) — 21.02 基线、BDF 与 caldata 偏移
- [itsmaiGe/luci-theme-7dollar](https://github.com/itsmaiGe/luci-theme-7dollar) — 主题
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) — 工作流骨架

## 免责声明

本项目为第三方固件构建配置。构建成功不代表所有硬件批次都已实机验证，请先确认恢复方式并自行承担刷机风险。

## 许可证

[MIT](LICENSE) © P3TERX
