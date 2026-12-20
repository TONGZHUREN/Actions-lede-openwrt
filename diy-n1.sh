#!/bin/bash
# N1 旁路由版构建前自定义：管理地址、WiFi 名、默认主题、旁路由开机配置
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

echo "==> 默认管理地址改为 10.10.10.120（旁路由，主路由是 10.10.10.1）"
gen="package/base-files/files/bin/config_generate"
if [ ! -f "$gen" ]; then
  echo "错误：找不到 $gen"
  exit 1
fi
sed -i 's/ipaddr:-"192\.168\.1\.1"/ipaddr:-"10.10.10.120"/' "$gen"
if grep -q 'ipaddr:-"10\.10\.10\.120"' "$gen"; then
  echo "    OK"
else
  echo "错误：config_generate 里的默认 IP 没替换成功，上游写法可能变了"
  grep -n 'ipaddr:-' "$gen" || true
  exit 1
fi

echo "==> N1 不编译无线：从设备定义里剔除 brcmfmac 驱动与 wpad"
mk="target/linux/amlogic/image/mesongx.mk"
if [ ! -f "$mk" ]; then
  echo "错误：找不到 $mk"
  exit 1
fi
# 上游定义：
#   DEVICE_VENDOR / DEVICE_MODEL / SOC := meson-gxl-s905d
#   UBOOT_DEVICE_NAME := phicomm-n1
#   DEVICE_PACKAGES := kmod-phy-realtek kmod-brcmfmac \
#       brcmfmac-firmware-43455-sdio-phicomm-n1 wpad-openssl
#
# 整块重写成只保留有线 PHY。注意必须保留 SOC 和 DEVICE_MODEL：
#   mesongx.mk 的默认规则是 DEVICE_DTS = $$(SOC)-$(subst _,-,$(1))，
#   少了 SOC 就会去编 "-phicomm-n1.dts"（不存在），报
#   cc1: fatal error: .../arch/arm64/boot/dts/amlogic/-phicomm-n1.dts，
#   整个 target/linux 阶段失败。这里干脆把 DEVICE_DTS 写死，不再依赖 SOC。
blk=$(mktemp)
cat >"$blk" <<'BLKEOF'
define Device/phicomm_n1
	DEVICE_VENDOR := Phicomm
	DEVICE_MODEL := N1
	SOC := meson-gxl-s905d
	DEVICE_DTS := meson-gxl-s905d-phicomm-n1
	UBOOT_DEVICE_NAME := phicomm-n1
	DEVICE_PACKAGES := kmod-phy-realtek
endef
BLKEOF

# 1) 删掉原块（define Device/phicomm_n1 … endef）
# 2) 在紧跟其后的 TARGET_DEVICES += phicomm_n1 之前插回新块（用 awk，保证 tab 是真的 tab）
awk -v blk="$blk" '
  /^define Device\/phicomm_n1$/ { skip=1; next }
  skip && /^endef$/            { skip=0; next }
  skip                         { next }
  /^TARGET_DEVICES \+= phicomm_n1$/ {
    while ((getline line < blk) > 0) print line
    close(blk)
  }
  { print }
' "$mk" >"$mk.new" && mv "$mk.new" "$mk"
rm -f "$blk"

if grep -A8 '^define Device/phicomm_n1$' "$mk" | grep -qE 'brcmfmac|wpad'; then
  echo "错误：设备定义里还有无线包，替换失败"
  grep -A8 '^define Device/phicomm_n1$' "$mk" || true
  exit 1
fi
if ! grep -A8 '^define Device/phicomm_n1$' "$mk" | grep -q 'DEVICE_DTS := meson-gxl-s905d-phicomm-n1'; then
  echo "错误：DEVICE_DTS 没写进去，N1 会再次编到不存在的 -phicomm-n1.dts"
  grep -A8 '^define Device/phicomm_n1$' "$mk" || true
  exit 1
fi
if [ "$(grep -c '^TARGET_DEVICES += phicomm_n1$' "$mk")" != "1" ]; then
  echo "错误：TARGET_DEVICES += phicomm_n1 出现了不止一次（设备会被重复构建）"
  grep -n 'TARGET_DEVICES += phicomm_n1' "$mk" || true
  exit 1
fi
echo "    OK：phicomm_n1 只剩 kmod-phy-realtek，DEVICE_DTS 写死为 meson-gxl-s905d-phicomm-n1"
echo "    （configs/n1.config 里另有 is not set 兜底）"

echo "==> 默认主题设为 Argon"
theme_dir="$(find feeds package -maxdepth 4 -type d -name luci-theme-argon 2>/dev/null | head -n1 || true)"
if [ -z "$theme_dir" ]; then
  echo "错误：没找到 luci-theme-argon 目录，确认 packages.list 里有这个包且 feeds 已安装"
  exit 1
fi
echo "    找到主题：$theme_dir"

# 1) 把默认值直接写进 luci-base 的出厂配置，比首次启动脚本更早、更可靠
luci_cfg="feeds/luci/modules/luci-base/root/etc/config/luci"
if [ ! -f "$luci_cfg" ]; then
  luci_cfg="$(grep -rl 'luci-static/bootstrap' feeds/luci/modules/luci-base/root/etc/config/ 2>/dev/null | head -n1 || true)"
fi
if [ -n "$luci_cfg" ] && [ -f "$luci_cfg" ]; then
  sed -i 's|/luci-static/bootstrap|/luci-static/argon|g' "$luci_cfg"
  if grep -q '/luci-static/argon' "$luci_cfg"; then
    echo "    出厂配置已指向 argon：$luci_cfg"
  else
    echo "错误：$luci_cfg 里没有 luci-static/bootstrap，上游写法变了"
    exit 1
  fi
else
  echo "    警告：没找到 luci-base 的出厂 luci 配置，只能靠首次启动脚本兜底"
fi

# 2) 首次启动再强制一次
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'EOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
EOF
chmod +x files/etc/uci-defaults/99-default-theme
echo "    bootstrap 保留为兜底主题"

echo "==> 写入 N1 旁路由开机配置"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/98-bypass-router <<'EOF'
# ============ N1 旁路由出厂配置 ============
# 拓扑：主路由 = 10.10.10.1（拨号 + DHCP），N1 = 10.10.10.120（全局走它）
# 客户端要让全部流量走 N1：在主路由 DHCP 里把「网关」和「DNS」都发 10.10.10.120

# --- 1. LAN：静态 IP，网关和 DNS 都指向主路由 ---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='10.10.10.120'
uci -q set network.lan.netmask='255.255.255.0'
uci -q set network.lan.gateway='10.10.10.1'
uci -q set network.lan.dns='10.10.10.1'
uci -q set network.lan.peerdns='0'
uci -q set network.lan.force_link='1'
# 关掉 IPv6，避免客户端从主路由拿到 v6 地址后绕过代理
uci -q set network.lan.ipv6='0'
uci -q delete network.lan.ip6assign 2>/dev/null || true
uci -q delete network.lan.ip6hint 2>/dev/null || true

# --- 2. WAN 停用：旁路由没有出口，避免自己从主路由再拿一条默认路由 ---
uci -q set network.wan.proto='none'
uci -q set network.wan.disabled='1'
uci -q delete network.wan6 2>/dev/null || true

# --- 3. 本机不跑 DHCP / RA，绝不和主路由抢地址 ---
uci -q set dhcp.lan.ignore='1'
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.ndp='disabled'
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='disabled'
uci -q set dhcp.odhcpd.dhcpv6='disabled'

# --- 4. LAN 开 NAT：客户端把网关指到 .120 时回程才通（旁路由必备）---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='1'
uci -q set firewall.@zone[0].mtu_fix='1'

uci -q commit network
uci -q commit dhcp
uci -q commit firewall
exit 0
EOF
chmod +x files/etc/uci-defaults/98-bypass-router
echo "    已写入 98-bypass-router（10.10.10.120、网关/DNS 10.10.10.1、停 WAN、关 DHCP/RA/IPv6、LAN 开 NAT）"

echo "==> 默认 root 密码设为 password"
PWHASH='$1$Z8lede$1ZtnTheMVirBTUg0mzo6l/'   # MD5 crypt of "password"
shadow="package/base-files/files/etc/shadow"
if [ -f "$shadow" ]; then
  sed -i "s|^root:[^:]*:|root:${PWHASH}:|" "$shadow"
  echo "    已写入 $shadow"
else
  echo "    警告：$shadow 不存在，只靠首次启动脚本兜底"
fi
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/98-root-password <<'PWDEOF'
# 统一 root 密码 = password（MD5 crypt），从旧固件保留配置升级也会被覆盖
if [ -f /etc/shadow ]; then
  sed -i 's|^root:[^:]*:|root:$1$Z8lede$1ZtnTheMVirBTUg0mzo6l/:|' /etc/shadow
fi
exit 0
PWDEOF
chmod +x files/etc/uci-defaults/98-root-password
echo "    已写入 files/etc/uci-defaults/98-root-password"

# fwupdate（OTA 自动更新）暂时不编进固件 —— 要启用就把下面 6 行行首的 "# " 去掉
# echo "==> 安装 fwupdate（OTA 自动更新，默认关闭备用）"
# if [ -f integration/fwupdate/install.sh ]; then
#   bash integration/fwupdate/install.sh 'lede-phicomm-n1-' '02 4 * * 6' || echo "    警告：fwupdate 安装失败，跳过"
# else
#   echo "    跳过：integration/fwupdate 不存在"
# fi

echo "==> diy-n1.sh 完成"
