#!/bin/bash
# 构建前自定义：默认管理地址、默认 WiFi 名称、默认主题
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

echo "==> 默认管理地址改为 192.168.2.1"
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

echo "==> 默认 WiFi 名称改为 PCDN"
wifi_changed=0
for f in package/kernel/mac80211/files/lib/wifi/mac80211.sh \
         package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh; do
  [ -f "$f" ] || continue
  # 新版（wifi-scripts 风格）：ssid 回落到 "LEDE"
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="PCDN"/' "$f"
  # 老版：set wireless.default_${dev}.ssid='LEDE'
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'PCDN'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "错误：没找到 mac80211.sh，WiFi 默认名无法修改"
  exit 1
fi
if ! grep -rq 'PCDN' package/kernel/mac80211/files/lib/wifi/ 2>/dev/null; then
  echo "警告：没在 mac80211.sh 里找到 PCDN 字样，可能上游改成了 board.json 下发，请检查日志"
fi

echo "==> 默认主题设为 Argon"
theme_dir="$(find feeds -maxdepth 4 -type d -name luci-theme-argon 2>/dev/null | head -n1 || true)"
if [ -n "$theme_dir" ]; then
  echo "    找到主题：$theme_dir"
  # luci 集合默认依赖 bootstrap 的话，换成 argon
  if [ -f feeds/luci/collections/luci/Makefile ]; then
    sed -i 's/luci-theme-bootstrap/luci-theme-argon/g' feeds/luci/collections/luci/Makefile
  fi
  # 首次启动强制 luci 使用 argon 静态资源
  mkdir -p files/etc/uci-defaults
  cat > files/etc/uci-defaults/99-default-theme <<'EOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
EOF
  chmod +x files/etc/uci-defaults/99-default-theme
  echo "    已写入 files/etc/uci-defaults/99-default-theme"
else
  echo "警告：feeds 里没有 luci-theme-argon，跳过默认主题设置（检查 packages.list 是否包含该包）"
fi

echo "==> diy.sh 完成"
