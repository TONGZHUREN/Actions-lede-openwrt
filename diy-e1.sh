#!/bin/bash
# ============================================================================
# 斐讯 E1（K2 硬件）【AP 模式】构建前自定义
#   - 管理地址 10.10.10.120，和主路由 10.10.10.1 同网段
#   - 不做路由：删掉 WAN，LAN 当交换口，DHCP 服务关闭（由主路由发地址）
#   - 无线：SSID `14*105`，密码 `1478963250`，WPA2-PSK(CCMP)，2.4G + 5G 都开
#   - root 密码 password（和其他几台统一）
# 由 workflow 的 "DIY script" 步骤在 make defconfig 之前执行
# ============================================================================
set -e

echo "==> 默认管理地址改为 10.10.10.120（AP 模式）"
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

echo "==> 删掉带强制 select 的包（ssr-plus 会把 iptables-mod-* 硬拉回来）"
# kconfig 的坑：某个符号的依赖（depends on PACKAGE_luci-app-ssr-plus）不满足时，符号变"不可见"，
# 而**不可见符号会强制取 default y**，它身上的 select PACKAGE_iptables-mod-tproxy / -extra 照样生效。
# 于是 iptables 本体被我们关了，这两个包却留在编译列表里，装包阶段 apk 直接报
#   ERROR: unable to select packages: iptables (no such package)
# 在 .config 里写 "# CONFIG_PACKAGE_xxx is not set" 压不住（试过了，两轮都炸在这），
# 只能把带 select 的包从源码树里拿掉。
n=0
for d in $(find feeds package -maxdepth 5 -name 'luci-app-ssr-plus' 2>/dev/null); do
  echo "    删除 $d"
  rm -rf "$d"
  n=$((n + 1))
done
[ "$n" -gt 0 ] && echo "    共处理 $n 处（含 package/feeds 里的软链）" || echo "    没找到，可能上游改名了，继续"

# 双保险：源码树里只要还有别的地方 select 这两个包，就把那行删掉
for f in $(grep -rl 'select PACKAGE_iptables-mod-tproxy' feeds package 2>/dev/null || true); do
  echo "    $f 仍在 select iptables-mod-tproxy，删掉该行及其 -extra 行"
  sed -i '/select PACKAGE_iptables-mod-tproxy/d; /select PACKAGE_iptables-mod-extra/d' "$f"
done

echo "==> 从 DEFAULT_PACKAGES.router 里摘掉 iptables-mod-tproxy / iptables-mod-extra"
# 上游 include/target.mk 把这俩写死在 DEFAULT_PACKAGES.router 里，会变成 CONFIG_DEFAULT_* 符号，
# 而 PACKAGE_* 又是 "default y if DEFAULT_*" —— 所以 .config 里写 is not set 同样压不住，
# iptables 本体关掉后它们仍然进装包列表，装包阶段就报
#   ERROR: unable to select packages: iptables (no such package), required by: iptables-mod-extra-...[iptables]
# 只能从源头把这两项从默认包里摘掉。
tmk="include/target.mk"
if [ ! -f "$tmk" ]; then
  echo "错误：找不到 $tmk"
  exit 1
fi
if grep -q 'iptables-mod-tproxy' "$tmk"; then
  sed -i -E 's/[[:space:]]*iptables-mod-tproxy[[:space:]]+iptables-mod-extra//' "$tmk"
  sed -i -E 's/[[:space:]]+iptables-mod-(tproxy|extra)([[:space:]]|$)/\2/g' "$tmk"
  echo "    已清理，当前该行："
  grep -n 'DEFAULT_PACKAGES.router' -A3 "$tmk" | sed 's/^/      /'
else
  echo "    上游已经没有这两项了，跳过"
fi
if grep -q 'iptables-mod-tproxy' "$tmk" || grep -q 'iptables-mod-extra' "$tmk"; then
  echo "错误：DEFAULT_PACKAGES 里的 iptables-mod-* 没摘干净"
  exit 1
fi
echo "    OK"

echo "==> 包管理器从 apk-openssl 换成 apk-mbedtls（省掉 ~2MB 的 libopenssl3）"
# 8MB flash 最关键的一刀：include/target.mk 里 DEFAULT_PACKAGES 写死 apk-openssl，
# 它依赖 libopenssl（压缩后 2,037,059 字节，全镜像最大单项）。同一份 Makefile 里有
# apk-mbedtls 变体（DEPENDS +libmbedtls，libmbedtls21 本来就在），换过去直接省 2MB。
if grep -q 'apk-openssl' "$tmk"; then
  sed -i 's/apk-openssl/apk-mbedtls/g' "$tmk"
  echo "    已替换，当前该行："
  grep -n 'DEFAULT_PACKAGES+=' "$tmk" | head -n3 | sed 's/^/      /'
else
  echo "    上游已不是 apk-openssl，跳过"
fi
if grep -q 'apk-openssl' "$tmk"; then
  echo "错误：target.mk 里的 apk-openssl 没换成 apk-mbedtls"
  exit 1
fi
echo "    OK"

echo "==> 默认主题用 bootstrap（8MB flash 不放 Argon）"
luci_cfg="feeds/luci/modules/luci-base/root/etc/config/luci"
if [ ! -f "$luci_cfg" ]; then
  luci_cfg="$(grep -rl 'luci-static' feeds/luci/modules/luci-base/root/etc/config/ 2>/dev/null | head -n1 || true)"
fi
if [ -n "$luci_cfg" ] && [ -f "$luci_cfg" ]; then
  sed -i 's|/luci-static/argon|/luci-static/bootstrap|g; s|/luci-static/design|/luci-static/bootstrap|g' "$luci_cfg"
  echo "    已改为 bootstrap：$luci_cfg"
else
  echo "    警告：没找到 luci-base 的出厂 luci 配置，只靠下面的首次启动脚本兜底"
fi

mkdir -p files/etc/uci-defaults
cat > files/etc/uci-defaults/99-default-theme <<'THEMEEOF'
uci -q set luci.main.mediaurlbase='/luci-static/bootstrap'
uci -q commit luci
exit 0
THEMEEOF
chmod +x files/etc/uci-defaults/99-default-theme
echo "    已写入 files/etc/uci-defaults/99-default-theme"

echo "==> 写入 AP 模式出厂配置（10.10.10.120、无 WAN、关 DHCP、无线 14*105）"
cat > files/etc/uci-defaults/97-ap-mode <<'APEOF'
# ============ 斐讯 E1 AP 模式出厂配置 ============
# 拓扑：主路由 10.10.10.1（拨号 + DHCP）── 交换机/主路由 LAN ── E1 唯一的网口
# E1 只当 AP + 交换机用：同网段、不路由、不发 DHCP，客户端由主路由分配地址。
# 管理地址 10.10.10.120（主路由 DHCP 池 .200-.249，.120 不在池内，不会被租出去）

# --- 1. 删掉 WAN / WAN6，E1 只有一个口，全部当 LAN ---
uci -q delete network.wan 2>/dev/null || true
uci -q delete network.wan6 2>/dev/null || true

# --- 2. LAN：同网段静态地址，网关和 DNS 指主路由 ---
uci -q set network.lan.proto='static'
uci -q set network.lan.ipaddr='10.10.10.120'
uci -q set network.lan.netmask='255.255.255.0'
uci -q set network.lan.gateway='10.10.10.1'
uci -q set network.lan.dns='10.10.10.1'
uci -q set network.lan.peerdns='0'
uci -q set network.lan.delegate='0'
uci -q set network.lan.force_link='1'
uci -q delete network.lan.ip6assign 2>/dev/null || true
uci -q delete network.lan.ip6ifaceid 2>/dev/null || true

# --- 2.1 万一板子上唯一的网口被标成 WAN，把它也并进 br-lan，插哪个口都能用 ---
for d in $(uci -q show network 2>/dev/null | sed -n 's/^network\.\(@device\[[0-9]*\]\)=.*/\1/p'); do
  [ "$(uci -q get network.$d.name)" = "br-lan" ] || continue
  [ "$(uci -q get network.$d.type)" = "bridge" ] || continue
  ports=$(uci -q get network.$d.ports)
  [ -n "$ports" ] || continue
  case " $ports " in
    *" wan "*) ;;
    *) uci -q add_list network.$d.ports='wan'
       echo "    br-lan 补上 wan 口（E1 只有一个网口，哪个口都要当 LAN）" ;;
  esac
done

# --- 3. 关掉 DHCP 服务（地址由主路由发），IPv6 通告也关 ---
uci -q set dhcp.lan.ignore='1'
uci -q delete dhcp.lan.dhcp_option 2>/dev/null || true
uci -q set dhcp.lan.dhcpv6='disabled'
uci -q set dhcp.lan.ra='disabled'
uci -q set dhcp.lan.ndp='disabled'
uci -q set dhcp.odhcpd.maindhcp='0'
uci -q set dhcp.odhcpd.ra='disabled'
uci -q set dhcp.odhcpd.dhcpv6='disabled'

# --- 4. dnsmasq 只做本机 DNS 转发，上游指主路由 ---
uci -q set dhcp.@dnsmasq[0].noresolv='0'
uci -q delete dhcp.@dnsmasq[0].server 2>/dev/null || true
uci -q add_list dhcp.@dnsmasq[0].server='10.10.10.1'

# --- 5. 防火墙：AP 模式不做 NAT，只留 LAN 全通 ---
uci -q set firewall.@zone[0].input='ACCEPT'
uci -q set firewall.@zone[0].output='ACCEPT'
uci -q set firewall.@zone[0].forward='ACCEPT'
uci -q set firewall.@zone[0].masquerade='0'
uci -q set firewall.@zone[0].mtu_fix='0'
if uci -q get firewall.@zone[1] >/dev/null 2>&1; then
  uci -q set firewall.@zone[1].masquerade='0'
  uci -q set firewall.@zone[1].mtu_fix='0'
fi

# --- 6. 无线：AP + 固定 SSID/密码（2.4G / 5G 都改）---
for r in radio0 radio1 radio2; do
  uci -q set wireless.$r.disabled='0'
  uci -q set wireless.$r.country='CN' 2>/dev/null || true
done

ifaces=$(uci -q show wireless 2>/dev/null | sed -n 's/^wireless\.\([A-Za-z0-9_]*\)=wifi-iface$/\1/p')
if [ -z "$ifaces" ]; then
  # 兜底：老配置里没有默认 SSID 时，按射频各建一个 AP
  for r in radio0 radio1; do
    uci -q get wireless.$r >/dev/null 2>&1 || continue
    uci -q set wireless.ap_$r=wifi-iface
    uci -q set wireless.ap_$r.device="$r"
    uci -q set wireless.ap_$r.mode='ap'
    uci -q set wireless.ap_$r.network='lan'
    ifaces="$ifaces ap_$r"
  done
fi
for i in $ifaces; do
  uci -q set wireless.$i.disabled='0'
  uci -q set wireless.$i.mode='ap'
  uci -q set wireless.$i.network='lan'
  uci -q set wireless.$i.ssid='14*105'
  uci -q set wireless.$i.encryption='psk2+ccmp'
  uci -q set wireless.$i.key='1478963250'
  uci -q set wireless.$i.wps_pushbutton='0'
  uci -q set wireless.$i.isolate='0'
done
uci -q commit wireless || true

uci -q commit network
uci -q commit dhcp
uci -q commit firewall

# --- 7. AP 模式用不到的服务关掉，省 RAM ---
/etc/init.d/odhcpd disable 2>/dev/null || true
/etc/init.d/firewall enable 2>/dev/null || true
exit 0
APEOF
chmod +x files/etc/uci-defaults/97-ap-mode
echo "    已写入 97-ap-mode（10.10.10.120、删 WAN、关 DHCP、SSID 14*105 / WPA2 密码 1478963250）"

echo "==> 校验：无线 SSID / 加密写在脚本里了"
if grep -q "ssid='14\*105'" files/etc/uci-defaults/97-ap-mode && \
   grep -q "key='1478963250'" files/etc/uci-defaults/97-ap-mode; then
  echo "    OK"
else
  echo "错误：97-ap-mode 里的 SSID / 密码没写对"
  exit 1
fi

echo "==> 默认 root 密码设为 password"
PWHASH='$1$Z8lede$1ZtnTheMVirBTUg0mzo6l/'   # MD5 crypt of "password"
shadow="package/base-files/files/etc/shadow"
if [ -f "$shadow" ]; then
  sed -i "s|^root:[^:]*:|root:${PWHASH}:|" "$shadow"
  echo "    已写入 $shadow"
else
  echo "    警告：$shadow 不存在，只靠首次启动脚本兜底"
fi
cat > files/etc/uci-defaults/98-root-password <<'PWDEOF'
# root 密码 = password（MD5 crypt），保留配置升级也会被覆盖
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
#   bash integration/fwupdate/install.sh 'lede-phicomm-e1-' '52 4 * * 6' || echo "    警告：fwupdate 安装失败，跳过"
# else
#   echo "    跳过：integration/fwupdate 不存在"
# fi

echo "==> diy-e1.sh 完成"
