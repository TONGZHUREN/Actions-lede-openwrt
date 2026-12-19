#!/bin/bash
# Cudy TR3000 构建前自定义：默认管理地址、默认 WiFi 名称、默认主题
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
set -e

# 默认 192.168.2.1：这台当主路由用（拨号 + DHCP + WiFi）。
# N1 是唯一的旁路由（10.10.10.120）；B70、歌华链、K2P 也都是 192.168.2.1，别同时接同一个网里。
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

echo "==> 默认 WiFi 名称改为 LEDE"
wifi_changed=0
for f in package/kernel/mac80211/files/lib/wifi/mac80211.sh \
         package/network/config/wifi-scripts/files/lib/wifi/mac80211.sh; do
  [ -f "$f" ] || continue
  sed -i -E 's/\|\|[[:space:]]*ssid="(LEDE|OpenWrt)"/|| ssid="LEDE"/' "$f"
  sed -i -E "s/(\.ssid=)'(LEDE|OpenWrt)'/\1'LEDE'/g" "$f"
  wifi_changed=1
  echo "    处理 $f"
done
if [ "$wifi_changed" = 0 ]; then
  echo "警告：没找到 mac80211.sh，WiFi 默认名保持上游默认"
fi

echo "==> 默认主题设为 Argon"
theme_dir="$(find feeds package -maxdepth 4 -type d -name luci-theme-argon 2>/dev/null | head -n1 || true)"
if [ -z "$theme_dir" ]; then
  echo "错误：没找到 luci-theme-argon 目录，确认 tr3000-packages.list 里有这个包"
  exit 1
fi
echo "    找到主题：$theme_dir"

# 1) 写进出厂配置，镜像一起来就是 Argon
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

# 2) 首次启动再强制一次（覆盖保留配置升级的情况）
mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'EOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
EOF
chmod +x files/etc/uci-defaults/99-default-theme
echo "    bootstrap 保留为兜底主题"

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
#   bash integration/fwupdate/install.sh 'lede-cudy-tr3000-' '42 4 * * 6' || echo "    警告：fwupdate 安装失败，跳过"
# else
#   echo "    跳过：integration/fwupdate 不存在"
# fi

echo "==> diy-tr3000.sh 完成"
