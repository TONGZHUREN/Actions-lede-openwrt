#!/bin/bash
# 构建前自定义：默认管理地址、默认 WiFi 名称、默认主题
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

echo "==> 默认管理地址改为 10.10.10.110（旁路由；主路由占 10.10.10.1）"
gen="package/base-files/files/bin/config_generate"
if [ ! -f "$gen" ]; then
  echo "错误：找不到 $gen"
  exit 1
fi
sed -i 's/ipaddr:-"192\.168\.1\.1"/ipaddr:-"10.10.10.110"/' "$gen"
if grep -q 'ipaddr:-"10\.10\.10\.110"' "$gen"; then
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
  # 新版（wifi-scripts 风格）：ssid 回落到 "LEDE"
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="lede"/' "$f"
  # 老版：set wireless.default_${dev}.ssid='LEDE'
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'lede'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "错误：没找到 mac80211.sh，WiFi 默认名无法修改"
  exit 1
fi
if ! grep -rq 'lede' package/kernel/mac80211/files/lib/wifi/ 2>/dev/null; then
  echo "警告：没在 mac80211.sh 里找到 lede 字样，可能上游改成了 board.json 下发，请检查日志"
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
    grep -n 'mediaurlbase' "$luci_cfg" || true
    exit 1
  fi
else
  echo "    警告：没找到 luci-base 的出厂 luci 配置，只能靠下面的首次启动脚本兜底"
fi

# 2) 首次启动再强制一次，覆盖从旧固件保留配置升级的情况
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'EOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
EOF
chmod +x files/etc/uci-defaults/99-default-theme
echo "    已写入 files/etc/uci-defaults/99-default-theme"

# 3) 不再从 luci 集合里删掉 bootstrap：留着当兜底，argon 万一坏了还能切回去
echo "    bootstrap 保留为兜底主题（多占约 200KB）"

echo "==> 写入 B70 旁路由出厂配置 + 关闭无线"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/97-bypass-router <<'EOF'
# ============ B70 旁路由出厂配置 ============
# 拓扑：主路由 = 10.10.10.1（只拨号，DHCP 请关掉），B70 = 10.10.10.110（发 DHCP + 代理/分流，无线关闭）
# 网线插 B70 的 LAN 口（不要插 WAN 口：WAN 在这里被停用了）
# 客户端由 B70 发地址，网关/DNS 都是 10.10.10.110

# --- 1. LAN：静态 IP，网关和 DNS 都指向主路由 ---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='10.10.10.110'
uci -q set network.lan.netmask='255.255.255.0'
uci -q set network.lan.gateway='10.10.10.1'
uci -q set network.lan.dns='10.10.10.1'
uci -q set network.lan.peerdns='0'
uci -q set network.lan.force_link='1'
uci -q set network.lan.ipv6='0'
uci -q delete network.lan.ip6assign 2>/dev/null || true
uci -q delete network.lan.ip6hint 2>/dev/null || true

# --- 2. WAN 停用：旁路由没有出口，避免自己从主路由再拿一条默认路由 ---
uci -q set network.wan.proto='none'
uci -q set network.wan.disabled='1'
uci -q delete network.wan6 2>/dev/null || true

# --- 3. 本机自己发 DHCP，网关和 DNS 都指向自己 ---
# 客户端拿到 10.10.10.110 当网关/DNS，流量直接进 B70 做代理分流，不用动主路由
# 注意：主路由的 DHCP 必须关掉，或把地址池错开，否则两个 DHCP 抢着发地址
uci -q set dhcp.lan.ignore='0'
uci -q set dhcp.lan.start='100'
uci -q set dhcp.lan.limit='150'
uci -q set dhcp.lan.leasetime='12h'
uci -q set dhcp.lan.dhcp_option='3,10.10.10.110 6,10.10.10.110'
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.ndp='disabled'
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='disabled'
uci -q set dhcp.odhcpd.dhcpv6='disabled'

# --- 4. LAN 开 NAT：客户端把网关指到 .110 时回程才通（旁路由必备）---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='1'
uci -q set firewall.@zone[0].mtu_fix='1'

uci -q commit network
uci -q commit dhcp
uci -q commit firewall

# --- 5. 关闭无线：两个射频都不启动 ---
for r in radio0 radio1 radio2; do
  uci -q set wireless.$r.disabled='1'
done
for i in $(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\(default_[A-Za-z0-9_]*\)=.*/\1/p'); do
  uci -q set wireless.$i.disabled='1'
done
uci -q commit wireless || true

exit 0
EOF
chmod +x files/etc/uci-defaults/97-bypass-router
echo "    已写入 97-bypass-router（.110 静态 IP、网关/DNS 指向 .1、停 WAN、发 DHCP(100-249，网关DNS指自己)、LAN 开 NAT、关无线）"

echo "==> diy.sh 完成"
