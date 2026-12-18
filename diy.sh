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

echo "==> diy.sh 完成"
