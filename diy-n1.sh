#!/bin/bash
# N1 旁路由版构建前自定义：管理地址、WiFi 名、默认主题、旁路由开机配置
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

echo "==> 默认管理地址改为 192.168.2.2（旁路由，主路由 B70 是 .1）"
gen="package/base-files/files/bin/config_generate"
if [ ! -f "$gen" ]; then
  echo "错误：找不到 $gen"
  exit 1
fi
sed -i 's/ipaddr:-"192\.168\.1\.1"/ipaddr:-"192.168.2.2"/' "$gen"
if grep -q 'ipaddr:-"192\.168\.2\.2"' "$gen"; then
  echo "    OK"
else
  echo "错误：config_generate 里的默认 IP 没替换成功，上游写法可能变了"
  grep -n 'ipaddr:-' "$gen" || true
  exit 1
fi

echo "==> 默认 WiFi 名称改为 lede"
wifi_changed=0
for f in package/kernel/mac80211/files/lib/wifi/mac80211.sh \
         package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh; do
  [ -f "$f" ] || continue
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="lede"/' "$f"
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'lede'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "警告：没找到 mac80211.sh，WiFi 默认名保持上游默认（N1 的 BCM43455 需要 brcmfmac 固件）"
fi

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

echo "==> 写入旁路由开机配置"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/98-bypass-router <<'EOF'
# ============ N1 旁路由出厂配置 ============
# 拓扑：主路由 B70 = 192.168.2.1（拨号 + DHCP），N1 = 192.168.2.2（只做代理/分流）
# 客户端有两种用法：① 主路由 DHCP 里把网关/DNS 指到 .2；② 客户端手动改网关

# --- 1. 接口：静态 IP，网关和 DNS 都指向主路由 ---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='192.168.2.2'
uci -q set network.lan.netmask='255.255.255.0'
uci -q set network.lan.gateway='192.168.2.1'
uci -q set network.lan.dns='192.168.2.1'
uci -q set network.lan.peerdns='0'
uci -q set network.lan.force_link='1'
# 关掉 IPv6，避免客户端从主路由拿 v6 地址后绕过代理
uci -q set network.lan.ipv6='0'
uci -q delete network.lan.ip6assign 2>/dev/null || true
uci -q delete network.lan.ip6hint 2>/dev/null || true

# --- 2. 本机不跑任何 DHCP / RA，绝不和主路由抢地址 ---
uci -q set dhcp.lan.ignore='1'
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.ndp='disabled'
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='disabled'
uci -q set dhcp.odhcpd.dhcpv6='disabled'

# --- 3. LAN 上开 NAT：客户端网关指向 .2 时回程才通（旁路由必备）---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='1'
# 允许 LAN 侧访问 LuCI / SSH / DNS
uci -q set firewall.@zone[0].mtu_fix='1'

uci -q commit network
uci -q commit dhcp
uci -q commit firewall
exit 0
EOF
chmod +x files/etc/uci-defaults/98-bypass-router
echo "    已写入 98-bypass-router（.2 静态 IP、网关/DNS 指向 .1、关 DHCP/RA/IPv6、LAN 开 NAT）"

echo "==> diy-n1.sh 完成"
