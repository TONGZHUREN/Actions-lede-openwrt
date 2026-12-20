#!/bin/bash
# 构建前自定义：默认管理地址、默认 WiFi 名称、默认主题、主路由出厂配置
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

echo "==> 默认管理地址改为 192.168.2.1（主路由）"
gen="package/base-files/files/bin/config_generate"
if [ ! -f "$gen" ]; then
  echo "错误：找不到 $gen"
  exit 1
fi
sed -i 's/ipaddr:-"192\.168\.1\.1"/ipaddr:-"192.168.2.1"/' "$gen"
if grep -q 'ipaddr:-"192\.168\.2\.1"' "$gen"; then
  echo "    OK"
else
  echo "错误：config_generate 里的默认 IP 没替换成功，上游写法可能变了"
  grep -n 'ipaddr:-' "$gen" || true
  exit 1
fi

echo "==> 默认 WiFi 名称改为 LEDE"
wifi_changed=0
for f in package/kernel/mac80211/files/lib/wifi/mac80211.sh \
         package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh; do
  [ -f "$f" ] || continue
  # 新版（wifi-scripts 风格）：ssid 回落到 "LEDE"
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="LEDE"/' "$f"
  # 老版：set wireless.default_${dev}.ssid='LEDE'
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'LEDE'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "错误：没找到 mac80211.sh，WiFi 默认名无法修改"
  exit 1
fi
if ! grep -rq 'LEDE' package/kernel/mac80211/files/lib/wifi/ 2>/dev/null; then
  echo "警告：没在 mac80211.sh 里找到 LEDE 字样，可能上游改成了 board.json 下发，请检查日志"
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

echo "==> 写入 B70 主路由出厂配置（192.168.2.1，拨号 + DHCP + 无线 LEDE）"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/97-main-router <<'EOF'
# ============ B70 主路由出厂配置 ============
# 拓扑：光猫桥接 → B70 的 WAN 口（PPPoE 或者 DHCP，看运营商）
#       B70 = 192.168.2.1（拨号 + DHCP + 无线 LEDE）
# 从旁路由固件升级过来的也适用：这个脚本会覆盖旧的 10.10.10.x 配置、重新打开无线

# --- 1. LAN：静态 192.168.2.1，不再指向上游网关（自己就是网关）---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='192.168.2.1'
uci -q set network.lan.netmask='255.255.255.0'
uci -q delete network.lan.gateway 2>/dev/null || true
uci -q delete network.lan.dns 2>/dev/null || true
uci -q set network.lan.peerdns='1'
uci -q delete network.lan.ipv6 2>/dev/null || true
uci -q set network.lan.force_link='1'

# --- 2. WAN：默认 DHCP（光猫拨号/NAT 模式）。PPPoE 就在后台把协议改成 pppoe 填账号 ---
uci -q set network.wan.proto='dhcp'
uci -q delete network.wan.disabled 2>/dev/null || true
uci -q set network.wan.peerdns='1'
# wan6 只在模板里已经存在时才动，避免凭空造出一个没有 device 的空接口
if uci -q get network.wan6 >/dev/null 2>&1; then
  uci -q set network.wan6.proto='dhcpv6'
fi

# --- 3. 本机发 DHCP：客户端网关/DNS 都是 192.168.2.1 ---
uci -q set dhcp.lan.ignore='0'
uci -q set dhcp.lan.start='100'
uci -q set dhcp.lan.limit='150'
uci -q set dhcp.lan.leasetime='12h'
uci -q delete dhcp.lan.dhcp_option 2>/dev/null || true
uci -q set dhcp.lan.dhcpv6='server'
uci -q set dhcp.lan.ra='server'
uci -q set dhcp.lan.ndp='disabled'
# 关键：maindhcp 必须为 0。
# 镜像里装的是 odhcpd-ipv6only（只做 IPv6），而 dnsmasq 的启动逻辑是：
#   odhcpd 已启用 且 dhcp.odhcpd.maindhcp > 0  ->  DNSMASQ_DHCP_VER=0（dnsmasq 完全不下发 DHCP）
# 于是 LAN 上一个 DHCPv4 服务器都没有，插网线 / 连 WiFi 都拿不到 IP。
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='server'
uci -q set dhcp.odhcpd.dhcpv6='server'

# --- 4. 防火墙：WAN 侧 NAT + MSS 修正，LAN 侧不做 NAT ---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='0'
uci -q set firewall.@zone[0].mtu_fix='0'
uci -q set firewall.@zone[1].masquerade='1'
uci -q set firewall.@zone[1].mtu_fix='1'

uci -q commit network
uci -q commit dhcp
uci -q commit firewall

# --- 5. 打开无线（从旁路由版升级上来时，射频可能还是 disabled 状态）---
# 只动配置里真实存在的 radioX，别凭空造出 radio2 这种空 section（会让 wifi 配置出错）
for r in $(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\(radio[0-9][0-9]*\)=.*/\1/p'); do
  uci -q set wireless.$r.disabled='0'
done
for i in $(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\(default_[A-Za-z0-9_]*\)=.*/\1/p'); do
  uci -q set wireless.$i.disabled='0'
  uci -q set wireless.$i.ssid='LEDE'
done
uci -q commit wireless || true

exit 0
EOF
chmod +x files/etc/uci-defaults/97-main-router
echo "    已写入 97-main-router（192.168.2.1、WAN DHCP、DHCP 池 .100-.249、WAN 侧 NAT、无线开启 SSID=LEDE）"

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

# fwupdate（OTA 自动更新）：B70 编进固件，且出厂即 enabled=1（国内直连，拉不到就等下周）
echo "==> 安装 fwupdate（OTA 自动更新，出厂已开启）"
if [ -f integration/fwupdate/install.sh ]; then
  bash integration/fwupdate/install.sh 'lede-hiwifi-hc5962-' '12 4 * * 6' 1 || echo "    警告：fwupdate 安装失败，跳过"
else
  echo "    跳过：integration/fwupdate 不存在"
fi

echo "==> diy.sh 完成"
