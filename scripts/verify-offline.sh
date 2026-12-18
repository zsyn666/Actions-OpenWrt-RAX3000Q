#!/bin/bash
#
# Offline verification of everything in this repo that can be checked without
# a Linux build host or GitHub access. Run from anywhere:
#
#   bash scripts/verify-offline.sh
#
# It checks: workflow YAML parses, image scripts are valid POSIX shell, the
# ipq-wifi registration edit works, the .config layering produces what the
# build expects, and the NSS runtime discovery + symbol regex behave.
#
set -u
cd "$(dirname "$0")/.."
root=$PWD
fail=0
ok()   { echo "  OK    $*"; }
bad()  { echo "  FAIL  $*"; fail=1; }
note() { echo "  note  $*"; }

echo "== 1. workflow YAML =="
pypy=""
for c in python3 python; do
  if "$c" -c 'import yaml' 2>/dev/null; then pypy=$c; break; fi
done
for f in .github/workflows/*.yml; do
  if [ -z "$pypy" ]; then
    note "no python with pyyaml, skipped: $f"
  elif "$pypy" -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1]))' "$f" 2>/dev/null; then
    ok "$f"
  else
    bad "$f does not parse"
  fi
done

echo
echo "== 2. image scripts are valid shell =="
for f in \
  files/etc/hotplug.d/firmware/12-ath11k-caldata-rax3000q \
  files/etc/uci-defaults/30-luci-theme \
  files/etc/uci-defaults/31-luci-zh-cn \
  files/etc/uci-defaults/32-leds \
  files/etc/uci-defaults/40-nss-defaults \
  files/usr/sbin/nss-check ; do
  if bash -n "$f" 2>/dev/null; then ok "$(basename "$f")"; else bad "$(basename "$f")"; fi
done

echo
echo "== 3. board data present and non-trivial =="
for f in board-data/cmcc_rax3000q/board-cmcc_rax3000q.*; do
  sz=$(wc -c < "$f")
  if [ "$sz" -gt 100000 ]; then ok "$(basename "$f") ${sz}B"; else bad "$(basename "$f") only ${sz}B"; fi
done

echo
echo "== 4. ipq-wifi ALLWIFIBOARDS insert (as CI does it) =="
tmp=$(mktemp -d)
printf 'ALLWIFIBOARDS:= \\\n\t8devices_kiwi \\\n\tcmcc_rm2-6 \\\n\nALLWIFIPACKAGES:=$(foreach BOARD,$(ALLWIFIBOARDS),ipq-wifi-$(BOARD))\n' > "$tmp/Makefile"
perl -0pi -e 's/^ALLWIFIBOARDS:=[ \t]*\\\n/ALLWIFIBOARDS:= \\\n\tcmcc_rax3000q \\\n/m' "$tmp/Makefile"
grep -q 'cmcc_rax3000q' "$tmp/Makefile" && ok "board registered" || bad "board not registered"

echo
echo "== 5. .config layering =="
printf 'CONFIG_TARGET_x=y\nCONFIG_PACKAGE_nss-firmware=y\nCONFIG_PACKAGE_ATH_DEBUG=y\nCONFIG_PACKAGE_sqm-scripts=y\nCONFIG_PACKAGE_tc-full=y\nCONFIG_PACKAGE_ip-full=y\nCONFIG_PACKAGE_iperf3=y\nCONFIG_PACKAGE_dumpimage=y\nCONFIG_AUTOREMOVE=y\nCONFIG_NSS_DRV_VLAN_ENABLE=y\n' > "$tmp/common.config"
grep -Ev '^CONFIG_TARGET_|^# CONFIG_TARGET_|^CONFIG_PACKAGE_sqm-scripts|^CONFIG_PACKAGE_tc-full|^CONFIG_PACKAGE_ip-full|^CONFIG_PACKAGE_iperf3|^CONFIG_PACKAGE_dumpimage|^CONFIG_PACKAGE_ATH_DEBUG|^CONFIG_AUTOREMOVE' \
  "$tmp/common.config" > "$tmp/base.config"
cat "$tmp/base.config" configs/ipq50xx-nss.config > "$tmp/.config"
grep -q 'DEVICE_cmcc_rax3000q=y' "$tmp/.config" && ok "device symbol present" || bad "device symbol missing"
grep -q 'TARGET_x\|MULTI_PROFILE' "$tmp/.config" && bad "target/profile lines leaked through" || ok "target/profile filtered"
grep -q 'sqm-scripts\|ATH_DEBUG\|PACKAGE_iperf3\|PACKAGE_dumpimage' "$tmp/.config" && bad "extras leaked through" || ok "SQM/debug extras filtered"
grep -q 'NSS_DRV_VLAN_ENABLE=y' "$tmp/.config" && ok "NSS knobs inherited" || bad "NSS knobs lost"

echo
echo "== 6. NSS runtime discovery + symbol regex =="
mkdir -p "$tmp/package/nss/nss-tools" "$tmp/package/feeds/nss/qca-nss-drv"
cat > "$tmp/package/nss/nss-tools/Makefile" <<'EOF'
PKG_NAME:=nss-tools
define Package/nss-tools
  DEPENDS:=@BROKEN
endef
define Package/nss-tools-dwmac
  DEPENDS:=@(TARGET_qualcommax_ipq50xx) +kmod-qca-nss-drv
endef
EOF
discovered=$(
  cd "$tmp" && grep -rhoE '^define Package/nss-tools[a-z0-9-]*' \
    package/nss/*/Makefile package/feeds/nss/*/Makefile 2>/dev/null \
  | sed 's|define Package/||' | sort -u
)
echo "  candidates: $(echo $discovered | tr '\n' ' ')"
echo "$discovered" | grep -qx 'nss-tools-dwmac' && ok "discovers nss-tools-dwmac" || bad "discovery failed"
echo "$discovered" | grep -qx 'nss-tools' && ok "sees the ipq807x variant too (not picked)" || true
for v in nss-tools-dwmac nss-tools nss-tools-edma; do
  echo "CONFIG_PACKAGE_${v}=y" | grep -qE '^CONFIG_PACKAGE_nss-tools[a-z0-9-]*=y' \
    && ok "regex accepts $v" || bad "regex rejects $v"
done
echo "CONFIG_PACKAGE_nss-firmware=y" | grep -qE '^CONFIG_PACKAGE_nss-tools[a-z0-9-]*=y' \
  && bad "regex wrongly accepts nss-firmware" || ok "regex rejects nss-firmware"

rm -rf "$tmp"
echo
[ "$fail" = 0 ] && echo "RESULT: all checks passed" || echo "RESULT: FAILURES above"
exit $fail
