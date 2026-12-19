#!/bin/bash
# ============================================================================
# 极路由 B70（HC5962）【旁路由·备用方案】构建前自定义
#   - 管理地址 10.10.10.110，上游网关/DNS 10.10.10.1
#   - 无线关闭（射频 disabled，hostapd 不启动）
#   - root 密码为空（登录直接回车）
#   - B70 自己发 DHCP，强制把网关和 DNS 都发成 10.10.10.110
#     → 插上网线、客户端重新拿一次租约，流量就全部走这台旁路由
#
# 本目录不参与定时编译；要用时把 workflow.template.yml 复制成
# .github/workflows/build-lede-b70-bypass.yml 手动 Run workflow。
# ============================================================================
set -e

echo "==> 默认管理地址改为 10.10.10.110（旁路由）"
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

echo "==> 默认主题设为 Argon"
theme_dir="$(find feeds package -maxdepth 4 -type d -name luci-theme-argon 2>/dev/null | head -n1 || true)"
if [ -z "$theme_dir" ]; then
  echo "错误：没找到 luci-theme-argon 目录，确认 packages.list 里有这个包且 feeds 已安装"
  exit 1
fi
echo "    找到主题：$theme_dir"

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
fi

mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'THEMEEOF'
uci -q set luci.main.mediaurlbase='/luci-static/argon'
uci -q commit luci
exit 0
THEMEEOF
chmod +x files/etc/uci-defaults/99-default-theme
echo "    已写入 files/etc/uci-defaults/99-default-theme"

echo "==> 写入 B70 旁路由出厂配置（10.10.10.110、无 WAN、自带 DHCP、无线关、LAN 侧 NAT）"
cat > files/etc/uci-defaults/96-bypass-router <<'BYPASSEOF'
# ============ B70 旁路由出厂配置 ============
# 拓扑：主路由 10.10.10.1（拨号） ── 交换机 ── B70 LAN 口
#       B70 = 10.10.10.110，只当网关 + DNS，网线插 LAN 口（WAN 口留着别插）
# 客户端：DHCP 拿到的网关和 DNS 都是 10.10.10.110 → 流量先过 B70 再由它转发出去

# --- 1. 删掉 WAN / WAN6，所有网口当 LAN 用 ---
uci -q delete network.wan 2>/dev/null || true
uci -q delete network.wan6 2>/dev/null || true

# --- 2. LAN：静态 10.10.10.110，默认路由和 DNS 指向上游 ---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='10.10.10.110'
uci -q set network.lan.netmask='255.255.255.0'
uci -q set network.lan.gateway='10.10.10.1'
uci -q set network.lan.dns='10.10.10.1'
uci -q set network.lan.peerdns='0'
uci -q set network.lan.delegate='0'
uci -q set network.lan.force_link='1'
uci -q delete network.lan.ip6assign 2>/dev/null || true
uci -q delete network.lan.ip6ifaceid 2>/dev/null || true

# --- 3. B70 自己发 DHCP，强制下发网关/DNS = 自己 → 流量全部走旁路由 ---
uci -q set dhcp.lan.ignore='0'
uci -q set dhcp.lan.start='150'
uci -q set dhcp.lan.limit='100'
uci -q set dhcp.lan.leasetime='12h'
uci -q set dhcp.lan.force='1'
uci -q delete dhcp.lan.dhcp_option 2>/dev/null || true
uci -q add_list dhcp.lan.dhcp_option='3,10.10.10.110'
uci -q add_list dhcp.lan.dhcp_option='6,10.10.10.110'
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.ndp='disabled'

# --- 4. 关掉 IPv6 通告，别跟主路由抢 RA ---
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='disabled'
uci -q set dhcp.odhcpd.dhcpv6='disabled'

# --- 5. dnsmasq 上游指向主路由（PassWall 接管后自己会改 server）---
uci -q set dhcp.@dnsmasq[0].noresolv='0'
uci -q delete dhcp.@dnsmasq[0].server 2>/dev/null || true
uci -q add_list dhcp.@dnsmasq[0].server='10.10.10.1'
uci -q set dhcp.@dnsmasq[0].domainneeded='1'
uci -q set dhcp.@dnsmasq[0].boguspriv='1'

# --- 6. 防火墙：LAN 侧开 NAT + MSS 修正（同口进出，客户端源地址统一成 10.10.10.110）---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='1'
uci -q set firewall.@zone[0].mtu_fix='1'
if uci -q get firewall.@zone[1] >/dev/null 2>&1; then
  uci -q set firewall.@zone[1].masquerade='0'
  uci -q set firewall.@zone[1].mtu_fix='0'
fi

# --- 7. 关闭无线：射频和自动生成的 SSID 都 disable ---
for r in radio0 radio1 radio2; do
  uci -q set wireless.$r.disabled='1'
done
for i in $(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\(default_[A-Za-z0-9_]*\)=.*/\1/p'); do
  uci -q set wireless.$i.disabled='1'
done
uci -q commit wireless 2>/dev/null || true

uci -q commit network
uci -q commit dhcp
uci -q commit firewall

# 顺手把无线服务设成开机不启动，双保险
/etc/init.d/wireless disable 2>/dev/null || true
exit 0
BYPASSEOF
chmod +x files/etc/uci-defaults/96-bypass-router
echo "    已写入 96-bypass-router"

echo "==> root 密码置空（旁路由备用固件：登录直接回车）"
shadow="package/base-files/files/etc/shadow"
if [ -f "$shadow" ]; then
  sed -i 's|^root:[^:]*:|root::|' "$shadow"
  if grep -q '^root::' "$shadow"; then
    echo "    OK：$shadow 里 root 密码字段为空"
  else
    echo "    警告：$shadow 里 root 行格式和预期不同，请查看："
    grep -n '^root:' "$shadow" || true
  fi
else
  echo "    警告：$shadow 不存在，只靠首次启动脚本兜底"
fi

cat > files/etc/uci-defaults/98-root-empty <<'EMPTYEOF'
# 旁路由备用固件：root 密码保持为空（保留配置升级也会被清空）
if [ -f /etc/shadow ]; then
  sed -i 's|^root:[^:]*:|root::|' /etc/shadow
fi
exit 0
EMPTYEOF
chmod +x files/etc/uci-defaults/98-root-empty
echo "    已写入 files/etc/uci-defaults/98-root-empty"

echo "==> diy.sh（旁路由版）完成"
