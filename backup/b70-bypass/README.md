# 极路由 B70 旁路由版（备用方案，不参与定时编译）

这套配置放在 `backup/b70-bypass/`，**不会自动编译**（没有 `schedule`，`.yml` 也没放进 `.github/workflows/`）。想用的时候手动跑一次即可。

## 出厂设置

| 项目 | 值 |
|---|---|
| 角色 | 旁路由（只做网关 + DNS，不拨号） |
| 管理地址 | `10.10.10.110`（静态） |
| 上游网关 / DNS | `10.10.10.1` |
| WAN | **删除** `wan` / `wan6` 接口，所有网口当 LAN，**网线插 LAN 口** |
| DHCP | B70 自己发，池 `10.10.10.150`–`10.10.10.249`，`force=1` |
| 下发网关 | `10.10.10.110`（DHCP option 3 强制） |
| 下发 DNS | `10.10.10.110`（DHCP option 6 强制） |
| 防火墙 | LAN 侧 `masquerade` + `mtu_fix`（同口进出，客户端源地址统一成 `10.10.10.110`） |
| 无线 | **关闭**（radio0/1/2 全 `disabled=1`，`/etc/init.d/wireless disable`） |
| 登录 | 用户名 `root`，**密码为空**，直接回车进 |
| 主题 | Argon |
| 插件 | 和主路由版一致：PassWall、SSR-Plus、mwan3、ttyd、ddns、upnp、Argon + 配置页 |

## 文件清单

| 文件 | 用途 |
|---|---|
| `lede.config` | 目标平台（ramips/mt7621/hiwifi_hc5962）+ LuCI 中文 + Argon + USB 存储 |
| `packages.list` | 要装的插件（和 `configs/packages.list` 同样的 10 个） |
| `b70-disable.list` | 强制关掉上游默认塞的插件（FTP、KMS、网络唤醒等） |
| `diy.sh` | 构建前改默认 IP、默认主题，写 `96-bypass-router` / `98-root-empty` 出厂脚本 |
| `workflow.template.yml` | 可直接用的 Actions 工作流（只有 `workflow_dispatch`，无定时） |

## 怎么编

**方式一：GitHub Actions 手动跑**

把 `workflow.template.yml` 复制到 `.github/workflows/build-lede-b70-bypass.yml`，提交后到 Actions → `Build LEDE (HiWiFi B70 旁路由·备用)` → Run workflow。产物 tag 形如 `lede-b70-bypass-2026.12.20-1`，和主路由版 Release 分开，不会互相覆盖。

**方式二：本地编译**

```bash
cp backup/b70-bypass/lede.config .config
sed -e 's/#.*//' backup/b70-bypass/packages.list | grep -v '^$' \
  | while read p; do echo "CONFIG_PACKAGE_$p=y" >> .config; done
bash backup/b70-bypass/diy.sh
make defconfig
make -j$(nproc)
```

## 插上网线就能用（默认行为）

1. 主路由（`10.10.10.1`）正常拨号，B70 用**网线插 LAN 口**，WAN 口空着。
2. 浏览器进 `http://10.10.10.110`，用 `root` + 空密码登录。
3. 客户端断开重连 WiFi/网线，重新拿一次租约。拿到的网关和 DNS 都是 `10.10.10.110`，**流量就全部先过 B70**。
4. 到 PassWall / SSR-Plus 里加节点，模式选「主开关 + TCP/UDP 透明代理」，DNS 用「ChinaDNS-NG」或「pdnsd」都行。

验证是否真的走旁路由：客户端上 `tracert 8.8.8.8`（第一跳应是 `10.10.10.110`），或 `nslookup baidu.com`（Server 应是 `10.10.10.110`）。

**注意**：这套是「B70 自己发 DHCP 并强制下发网关」，会和主路由的 DHCP 抢应答，谁的 offer 先到客户端就用谁。如果不想抢，用下面的方案 B。

### 方案 B：不抢 DHCP（主路由下发网关）

想彻底避免双 DHCP，登录 B70 执行：

```bash
uci set dhcp.lan.ignore='1'
uci delete dhcp.lan.dhcp_option
uci commit dhcp
/etc/init.d/dnsmasq restart
```

然后到**主路由**的 DHCP 设置里，把「网关」和「DNS」都填 `10.10.10.110`，客户端重新拿租约即可。

## 和主路由版互刷

- 旁路由版 **和主路由版互刷都要清配置**（LuCI：系统 → 备份/升级 → 不保留配置；Breed 刷 factory.bin 本身就是全清）。
- 只想改回主路由地址而不重刷：登录 B70 执行 `uci set network.lan.ipaddr='192.168.2.1'; uci set network.lan.gateway=''; uci commit network; reboot`，然后删掉 `/etc/uci-defaults/96-bypass-router`，否则下次升级又会被改回 `10.10.10.110`。
- 想恢复正常（带无线、有 WAN 拨号）的那个版本，直接刷 `lede-hiwifi-hc5962-*` 的 Release。

## 安全提醒

密码为空意味着**同一网段任何人都能进后台**。这台是备用机、平时不通电的话问题不大；一旦长期挂网上，刷完请立刻到 系统 → 管理权 设置密码，并把 `diy.sh` 里的空密码段落改成写死一个哈希。
