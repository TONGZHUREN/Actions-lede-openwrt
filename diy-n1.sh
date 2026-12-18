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

echo "==> 默认 WiFi 名称改为 PCDN-N1"
wifi_changed=0
for f in package/kernel/mac80211/files/lib/wifi/mac80211.sh \
         package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh; do
  [ -f "$f" ] || continue
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="PCDN-N1"/' "$f"
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'PCDN-N1'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "警告：没找到 mac80211.sh，WiFi 默认名保持上游默认（N1 的 BCM43455 需要 brcmfmac 固件）"
fi

echo "==> 默认主题设为 Argon"
theme_dir="$(find feeds -maxdepth 4 -type d -name luci-theme-argon 2>/dev/null | head -n1 || true)"
if [ -n "$theme_dir" ]; then
  echo "    找到主题：$theme_dir"
  if [ -f feeds/luci/collections/luci/Makefile ]; then
    sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile
  fi
  mkdir -p files/etc/uci-defaults
  cat > files/etc/uci-defaults/99-default-theme <<'EOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
EOF
  chmod +x files/etc/uci-defaults/99-default-theme
else
  echo "警告：feeds 里没有 luci-theme-argon，跳过默认主题设置"
fi

echo "==> 写入旁路由开机配置"
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/98-bypass-router <<'EOF'
# 旁路由：网关/DNS 指向主路由，本机不跑 DHCP，避免和主路由抢地址
uci -q set network.lan.gateway='192.168.2.1'
uci -q set network.lan.dns='192.168.2.1'
uci -q set network.lan.peerdns='0'
uci -q set dhcp.lan.ignore='1'
uci -q commit network
uci -q commit dhcp
exit 0
EOF
chmod +x files/etc/uci-defaults/98-bypass-router
echo "    已写入 98-bypass-router（网关 192.168.2.1、关闭 DHCP）"

echo "==> diy-n1.sh 完成"
