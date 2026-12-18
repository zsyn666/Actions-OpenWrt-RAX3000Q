# Board device-tree patches

The base tree (`kuncy7/openwrt-nss-edma`) carries upstream OpenWrt's
`target/linux/qualcommax/dts/ipq5018-rax3000q.dts` unchanged, but it replaced
upstream's multi-PD `ipq5018-qcn6122.dtsi` with a single-PD one. The board DTS
was never adapted, so the tree **cannot build the board at all**:

```
ipq5018.dtsi:790.22-900.5: ERROR (phandle_references):
    /soc@0/wifi@c000000: Reference to non-existent node or label "q6_wcss_pd1"
ipq5018-qcn6122.dtsi:159.22-206.4: ERROR (phandle_references):
    /soc@0/wifi@b00a040: Reference to non-existent node or label "q6_wcss_pd2"
ERROR: Input tree has errors, aborting
make[4]: *** [Makefile:42: .../image-ipq5018-rax3000q.dtb] Error 2
   ERROR: target/linux failed to build.
```

`q6_wcss_pd1/pd2` only exist in upstream's multi-PD device trees. In this tree
there is one root PD (`&q6v5_wcss`, `qcom,ipq5018-wcss-sec-pil`) and ath11k
starts each radio as a *user PD* of it (mac80211 patches 911-925), which is why
every other ipq50xx board here says `qcom,rproc = <&q6v5_wcss>`
(`grep -c 'qcom,rproc = <&q6v5_wcss>' target/linux/qualcommax/dts/*` → 57).

`0001-ipq5018-rax3000q-adapt-dt-to-this-tree.patch` adapts the board DTS to
this tree, following the boards of the same class that upstream CI already
builds (`h3c_magic-rc3000-v3`, `ipq5018-magic-mp02.dtsi`: IPQ5018 + second
radio on PCIe1 as user PD 2, reset GPIO 27, 256 MB RAM):

| change | why |
|---|---|
| `#include "ipq5018-nss.dtsi"` | without it the DT has no `nss-common`/`nss@40000000` node, so `qca-nss-drv` never probes and the whole NSS plane (the point of this firmware) is dead |
| `q6_region_qcn6122_1` + `m3_dump_qcn6122_1` reserved-memory | ath11k looks these up **by name** on the wifi node (mac80211 patch 913), so `&wifi1` needs a real `q6-region`/`m3-dump`; layout is contiguous with the tree's ipq5018 carve-outs (0x4c400000…0x4e000000) |
| `&q6v5_wcss` `status = "okay"` | upstream ships it disabled |
| `&wifi` / `&wifi1` `status = "okay"` | upstream ships both radios disabled ("256M RAM is too small for ath11k") |
| `qcom,ath11k-fw-memory-mode = <2>` | low-memory firmware mode, as on every 256 MB board in this tree |
| `ieee80211-freq-limit` 2.4/5 GHz | the radio front ends of this board are 2.4 + 5 GHz only |
| `&wifi1` `memory-region`/`-names` | the second radio's user PD needs its own Q6 region; without it ath11k logs "unable to acquire memory-region" |
| `&nss_region` 8 MiB | 256 MB board; the tree default is 16 MiB |
| drop `qcom,bdf-addr`/`qcom,m3-dump-addr` | QSDK leftovers pointing at 0x4d100000, which is `m3-dump-ipq5018` in this tree's layout — the by-name memory-region lookup replaces them |

`0002-ipq5018-rax3000q-fix-led-functions.patch` corrects the two LED function
names to match the stock board: gpio19 (green) is the system LED and gpio17
(blue) is the internet/WAN LED. Upstream had them swapped (green:wan on gpio19,
blue:status on gpio17), so `board.d/01_leds` drove the system LED as WAN and
left the real WAN LED untouched. `files/etc/uci-defaults/32-leds` then sets
`green:status` to default-on and `blue:wan` to the netdev WAN trigger.

`0003-cfg80211-ignore-dfs-flag.patch` adds a qualcommax kernel patch
(`0999-cfg80211-ignore-dfs-flag.patch`) that drops the
`NL80211_RRF_DFS -> IEEE80211_CHAN_RADAR` mapping in
`map_regdom_flags()`. With HE160 on channel 36 the 160 MHz span covers the
DFS channels 52–64, so hostapd ran a 60 s CAC on every boot before the 5G
AP appeared. Without the radar flag both cfg80211 and the self-managed
ath11k regdomain treat those channels as ordinary ones and the AP comes
up immediately.

The NSS/ath11k memory profiles themselves are **not** in the DT: they come from
`CONFIG_NSS_MEM_PROFILE_LOW` + `CONFIG_ATH11K_MEM_PROFILE_256M` in
`configs/ipq50xx-nss.config`, which the workflow verifies survived `defconfig`.

Patches are applied by the "Adapt RAX3000Q device tree" step, which refuses to
continue if a patch no longer applies or if the result still references
`q6_wcss_pd*`. A "Device tree pre-flight" step then compiles just this DTB
before the multi-hour build, so a DT error fails in minutes with the real dtc
message instead of at the end of a full build.
