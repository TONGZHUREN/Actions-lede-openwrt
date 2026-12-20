# 根据 Lean 的LEDE源码自动化编译K2P N1 极路由B70 歌华链固件

# 每周日早上6点自动开始编译

<!-- STATUS:START -->
### 编译进度看板

> 自动刷新，每 10 分钟一次（最近更新 **2026-12-20 17:37** 北京时间）。🟢 成功　🔴 失败／取消　🟡 编译中／排队　⚪ 还没开始
> 百分比 = 本次运行里**已完成的构建步骤 ÷ 总步骤**，编译过程中会实时往上走；点机型名直达那次运行的日志。

| 设备 | 状态 | 进度 | 最近一次 | 耗时 |
|---|---|---|---|---|
| [极路由 B70](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50608453039) | 🟡 编译中 | `█░░░░░░░░░` 12% | 12-20 17:36 | 已跑 0 分钟 |
| [斐讯 N1](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50570646100) | 🟢 成功 | `██████████` 100% | 12-20 10:30 | 177 分钟 |
| [歌华链 GHL-R-001](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50555987629) | 🟢 成功 | `██████████` 100% | 12-20 07:51 | 64 分钟 |
| [斐讯 K2P](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50557407909) | 🟢 成功 | `██████████` 100% | 12-20 08:06 | 66 分钟 |
| [Cudy TR3000](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50558801526) | 🟢 成功 | `██████████` 100% | 12-20 08:21 | 80 分钟 |
| [斐讯 E1](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/50603085028) | 🟡 编译中 | `██████░░░░` 61% | 12-20 16:40 | 已跑 56 分钟 |

<!-- STATUS:END -->



## 广告位置！！

1. 源代码中绝不含任何后门和可以监控或者劫持你的 HTTPS 的闭源软件， SSL 安全是互联网最后的壁垒，安全干净才是固件应该做到的。

2. 想学习 OpenWrt 开发，但是摸不着门道？自学没毅力？基础太差？怕太难学不会？跟着佐大学 OpenWrt 开发入门培训班助你能学有所成
报名地址：[点击报名](http://forgotfun.org/2018/04/openwrt-training-2018.html "报名")


---

## 六台设备一览

| 设备 | 工作流 | 设备配置 | 插件清单 | DIY 脚本 | 默认地址 | 无线 | 产物 | 镜像上限 |
|---|---|---|---|---|---|---|---|---|
| 极路由 B70（**主路由**） | `build-lede.yml` | `configs/lede.config` | `configs/packages.list` | `diy.sh` | `192.168.2.1`，自带 DHCP（池 `.100`-`.249`） | `LEDE` | `*factory.bin` / `*sysupgrade.bin` + 插件包 | 32768k |
| 斐讯 N1（**旁路由**） | `build-lede-n1.yml` | `configs/n1.config` | `configs/n1-packages.list` | `diy-n1.sh` | `10.10.10.120`，网关/DNS `10.10.10.1` | **不编译无线** | `*sysupgrade.img.gz` | 无（2GB rootfs） |
| 歌华链 GHL-R-001（**主路由**） | `build-lede-gehua.yml` | `configs/gehua.config` | `configs/gehua-packages.list` | `diy-gehua.sh` | `192.168.2.1`，自带 DHCP（池 `.100`-`.249`） | `LEDE` | `*sysupgrade.bin` | 32448k |
| 斐讯 K2P（**主路由**，精简） | `build-lede-k2p.yml` | `configs/k2p.config` | `configs/k2p-packages.list` | `diy-k2p.sh` | `192.168.2.1`，自带 DHCP（池 `.100`-`.249`） | `LEDE` | `*sysupgrade.bin` | 15744k |
| Cudy TR3000 v1（128MB） | `build-lede-tr3000.yml` | `configs/tr3000.config` | `configs/tr3000-packages.list` | `diy-tr3000.sh` | `192.168.2.1`（主路由） | `LEDE` | `*sysupgrade.bin` | 61440k（自设 60MB） |
| 斐讯 E1（**AP 模式**） | `build-lede-e1.yml` | `configs/e1.config` | `configs/e1-packages.list` | `diy-e1.sh` | `10.10.10.120`，同网段、关 DHCP（由主路由 `10.10.10.1` 分配） | `14*105` / `1478963250` | `*sysupgrade.bin`（K2 硬件通用） | 7872k |

六者的并发组、缓存键、Artifact 名分开，可同时触发。定时错峰：B70 06:07、N1 06:17、歌华链 06:27、K2P 06:37、TR3000 06:47、E1 06:57（北京时间，每周日，每台间隔 10 分钟；**故意避开整点**，因为 GitHub 的 schedule 在整点高负载时会被延迟甚至整批丢弃）。另有一条自愈兜底：看板工作流在周日 08:30–12:00 之间会检查"今天一台都没跑"的机器并自动补触发一次（幂等，不会重复）。

**B70 另有一套旁路由备用配置**（`10.10.10.110`、无线关闭、空密码、自带 DHCP 强制下发网关），放在 `backup/b70-bypass/`，**不参与定时编译**，要用时按该目录 README 手动跑一次即可。

> **地址规划**：除 N1（旁路由 `10.10.10.120`）外，B70 / 歌华链 / K2P / TR3000 全部是 **`192.168.2.1` 主路由**模式（WAN 拨号 + DHCP 池 `192.168.2.100`-`192.168.2.249` + 无线 `LEDE`）。地址统一意味着**不要把它们同时接进同一个二层网络**，换机器的时候只留一台在线。

**B70 主路由要点**：WAN 接光猫、默认 `proto=dhcp`（PPPoE 请在后台把协议改成 pppoe 并填账号）、LAN `192.168.2.1/24`、**自己发 DHCP**（池 `192.168.2.100`–`192.168.2.249`，租期 12h，下发的网关和 DNS 都是 `192.168.2.1`）、WAN 侧 `masquerade` + `mtu_fix`、LAN 侧不做 NAT、无线**开启**（SSID `LEDE`）。从旧旁路由版（`10.10.10.110`）升级不用清配置：`97-main-router` 会把地址改回来、删掉 LAN 上指向上游的网关和 DNS、并把射频从 `disabled` 重新打开。

**N1 旁路由要点**：`10.10.10.120`，网关/DNS 指向 `10.10.10.1`；同样停 WAN、关 DHCP/RA/IPv6、LAN 开 `masquerade`。**无线不编译**：`diy-n1.sh` 会把 `target/linux/amlogic/image/mesongx.mk` 里 `phicomm_n1` 的 `DEVICE_PACKAGES` 重写成只留 `kmod-phy-realtek`，剔掉 `kmod-brcmfmac`、`brcmfmac-firmware-43455-sdio-phicomm-n1`、`wpad-openssl`；`configs/n1.config` 里再用 `is not set` 兜一层。所以固件里没有 wireless 菜单、也没有 hostapd/wpad，省体积也少攻击面。**要让全网都走 N1**，在主路由 `10.10.10.1` 的 DHCP 设置里把「网关」和「DNS」都发 `10.10.10.120`，客户端重新拿一次租约即可；只改单机网关则是分流模式。

**斐讯 E1 说明**：E1 是无线扩展器（MT7620A + MT7612EN、64MB RAM、8MB flash、只有 1 个百兆网口），LEDE 里没有独立 target，硬件和斐讯 K2 一样，所以用 `phicomm_psg1218b`（K2 家族，镜像上限 7872k）编译，Breed 里刷 `sysupgrade.bin`。出厂即 **AP 模式**：`10.10.10.120` 同网段（主路由 `10.10.10.1`）、WAN 接口删除（唯一网口当 LAN）、DHCP 服务关闭（地址由主路由 `10.10.10.1` 分配）、无线 `14*105` / `1478963250`（WPA2-PSK/CCMP，2.4G 和 5G 同名同密）、主题用 bootstrap（8MB 放不下 Argon）、不装任何插件。地址 `.120` 不在主路由 DHCP 池（`.200`-`.249`）里，不会和租约撞车。**插上网线就能用**：不用动主路由，E1 起来就是一个同网段的 AP，WiFi 直接连 `14*105`。

## 当前各机插件（实际编进固件的）
### 全部插件总览（仓库里出现过的每一个包）

图例：**✓** 真正编进固件；**注释** 写在清单里但被 `#` 关掉（想启用就取消注释）；**关** 在 `configs/*-disable.list` 里被强制 `is not set`；**—** 该机清单里没出现。体积是含依赖后的压缩量级。

#### 主题与界面

| 包名 | 作用 | 量级 | B70 | N1 | 歌华链 | K2P | TR3000 |
|---|---|---|---|---|---|---|---|
| `luci-theme-argon` | 统一默认主题，五个 DIY 脚本都把 LuCI 默认指向它 | ~600KB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `luci-app-argon-config` | Argon 设置页（配色、模糊、圆角） | ~50KB | ✓ | ✓ | ✓ | — | ✓ |
| `luci-theme-bootstrap` | LuCI 兜底主题，随 `luci` 元包自动带 | ~400KB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `luci-theme-neobird` | 第三方主题（源码随工作流克隆进 `package/`） | ~500KB | 注释 | ✓ | 注释 | 注释 | 注释 |
| `luci-theme-netgear` | 第三方主题 | ~600KB | 注释 | ✓ | 注释 | 注释 | 注释 |
| `luci-theme-edge` | 第三方主题 | ~500KB | 注释 | ✓ | 注释 | 注释 | 注释 |
| `luci-theme-design` + `luci-app-design-config` | 上游默认设计主题 | ~1MB | 关 | — | 关 | 关 | 关 |

#### 代理与分流

| 包名 | 作用 | 量级 | B70 | N1 | 歌华链 | K2P | TR3000 |
|---|---|---|---|---|---|---|---|
| `luci-app-passwall` | PassWall 前端（本仓库主力代理方案） | 本体 ~1MB | ✓ | ✓ | ✓ | — | 注释 |
| `xray-core` | PassWall 带的代理内核，ssr-plus 复用同一份 | 压缩后 ~10MB | ✓ | ✓ | ✓ | 关 | 关 |
| `luci-app-ssr-plus` | ssr-plus 前端 | 本体 ~500KB | ✓ | — | 关 | 关 | 注释 |
| `luci-i18n-ssr-plus-zh-cn` | ssr-plus 中文语言包 | ~50KB | ✓ | — | 关 | 关 | 注释 |
| `luci-app-openclash` + `openclash` | OpenClash 前端（内核不打包，首次进页面在线更新） | 压缩后 ~7.75MB | 注释 | ✓ | 关 | 关 | ✓ |
| `luci-compat` | 老版 LuCI 兼容层，PassWall / OpenClash / ssr-plus 的界面依赖 | ~60KB | ✓ | ✓ | ✓ | — | ✓ |

#### 网络与运维

| 包名 | 作用 | 量级 | B70 | N1 | 歌华链 | K2P | TR3000 |
|---|---|---|---|---|---|---|---|
| `luci-app-mwan3` | 多 WAN 负载均衡 / 故障切换 | ~400KB | ✓ | — | ✓ | ✓ | ✓ |
| `luci-app-upnp` | UPnP / NAT-PMP 端口自动映射 | ~100KB | ✓ | — | ✓ | ✓ | ✓ |
| `luci-app-ddns` | 动态域名（DDNS） | ~300KB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `luci-app-ttyd` | 网页终端 | ~100KB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `luci-app-statistics` | 流量 / CPU 图表（collectd + rrdtool） | ~1MB | 注释 | ✓ | — | 注释 | 注释 |
| `luci-app-sqm` | 智能队列限速（SQM） | ~200KB | — | — | — | 注释 | 注释 |
| `luci-app-wol` + `wol` + `etherwake` | 网络唤醒 | ~100KB | 关 | 注释 | 关 | 关 | 关 |
| `luci-app-turboacc` | 软件流量分载，和透明代理容易打架 | ~200KB | 关 | — | 关 | 关 | 关 |
| `luci-app-nlbwmon` | 每设备带宽统计 | ~200KB | 关 | — | 关 | 关 | 关 |
| `luci-app-accesscontrol` | 上网时间控制 | ~100KB | 关 | — | 关 | 关 | 关 |
| `luci-app-arpbind` | IP/MAC 绑定 | ~50KB | 关 | — | 关 | 关 | 关 |
| `luci-app-autoreboot` | 定时重启 | ~50KB | 关 | — | 关 | 关 | 关 |
| `luci-app-filetransfer` | LuCI 内传文件 | ~100KB | 关 | — | 关 | 关 | 关 |

#### 存储与共享

| 包名 | 作用 | 量级 | B70 | N1 | 歌华链 | K2P | TR3000 |
|---|---|---|---|---|---|---|---|
| `kmod-usb3` / `kmod-usb-storage` / `kmod-fs-ext4` / `block-mount` | USB 3.0 + U 盘挂载四件套 | ~500KB | ✓ | — | ✓ | — | — |
| `luci-app-diskman` | 磁盘管理（连带 parted / e2fsprogs） | ~300KB | 注释 | 注释 | — | 注释 | 注释 |
| `luci-app-vsftpd` + `vsftpd` | FTP 服务器（按要求已去掉） | ~300KB | 关 | — | 关 | 关 | 关 |
| `luci-app-vlmcsd` + `vlmcsd` | KMS 激活服务器（按要求已去掉） | ~200KB | 关 | — | 关 | 关 | 关 |
| samba4 / ksmbd | 共享盘（讨论过，最终没加） | ~3MB | — | — | — | — | — |

#### 系统与基础

| 包名 | 作用 | 量级 | B70 | N1 | 歌华链 | K2P | TR3000 |
|---|---|---|---|---|---|---|---|
| `luci`（元包） | 自动带 `luci-mod-admin-full`、`luci-app-firewall`、`luci-proto-ppp`、`luci-theme-bootstrap`、`uhttpd` | ~5MB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `luci-i18n-base-zh-cn` | LuCI 中文界面，`CONFIG_LUCI_LANG_zh_Hans=y` 自动带 | ~300KB | ✓ | ✓ | ✓ | ✓ | ✓ |
| `u-boot-phicomm-n1` | N1 专用 U-Boot | ~200KB | — | ✓ | — | — | — |

**计数**：B70 10 个、N1 11 个、歌华链 8 个、K2P 5 个、TR3000 8 个（均为 `configs/*-packages.list` 里的有效行，不含自动依赖；基础 LuCI 由 `configs/*.config` 的 `CONFIG_PACKAGE_luci=y` 带进来）。


### B70（10 个）

| 插件 | 作用 |
|---|---|
| `luci-theme-argon` | 默认主题 |
| `luci-app-argon-config` | 主题设置 |
| `luci-compat` | 老版 LuCI 兼容层（PassWall/ssr-plus 依赖） |
| `luci-app-passwall` | PassWall 前端，随包带 xray-core |
| `luci-app-ssr-plus` | ssr-plus 前端，复用同一份 xray-core |
| `luci-i18n-ssr-plus-zh-cn` | ssr-plus 中文语言包 |
| `luci-app-mwan3` | 多 WAN 负载均衡 / 故障切换 |
| `luci-app-ttyd` | 网页终端 |
| `luci-app-ddns` | 动态域名 |
| `luci-app-upnp` | UPnP / NAT-PMP 端口映射 |

OpenClash 已整体移除（含 10.4MB 的 `GeoSite.dat` 与两套面板，压缩后约 7.75MB）。移除后 sysupgrade 从 31.91MB 降到 **22.86MB**。

### N1（11 个）

| 插件 | 作用 |
|---|---|
| `luci-theme-argon` / `luci-app-argon-config` | 主题与设置 |
| `luci-theme-neobird` / `luci-theme-netgear` / `luci-theme-edge` | 额外主题（默认仍是 Argon） |
| `luci-compat` | 兼容层 |
| `luci-app-openclash` | OpenClash 前端（核心不打包，页面里在线更新到 `/etc/openclash/core`） |
| `luci-app-passwall` | PassWall 前端 |
| `luci-app-ttyd` | 网页终端 |
| `luci-app-ddns` | 动态域名 |
| `luci-app-statistics` | 流量/CPU 图表（collectd） |

N1 是 2GB RAM / 8GB eMMC，rootfs 分区 2GB，空间不受限，所以主题和统计都留着。

### 歌华链 GHL-R-001（8 个）

`luci-theme-argon`、`luci-app-argon-config`、`luci-compat`、`luci-app-passwall`、`luci-app-mwan3`、`luci-app-ttyd`、`luci-app-ddns`、`luci-app-upnp`

（32MB flash / 512MB RAM，跑 PassWall 没压力，但不装 OpenClash。）

### K2P（5 个）

`luci-theme-argon`、`luci-app-ttyd`、`luci-app-upnp`、`luci-app-mwan3`、`luci-app-ddns`

16MB flash，镜像上限 15744k，只放 LuCI 中文 + 上面几个小插件；**PassWall / OpenClash 根本装不下**（光 xray 核心就超整个 flash）。

### Cudy TR3000 v1（8 个）

| 插件 | 作用 |
|---|---|
| `luci-theme-argon` / `luci-app-argon-config` | 主题与设置 |
| `luci-compat` | 兼容层 |
| `luci-app-openclash` | OpenClash 前端，Meta 内核**不打包**，首次进页面「内核更新」下载一次到 `/etc/openclash/core` |
| `luci-app-ttyd` | 网页终端 |
| `luci-app-upnp` | UPnP 端口映射 |
| `luci-app-mwan3` | 多 WAN 负载均衡 |
| `luci-app-ddns` | 动态域名 |

128MB NAND、ubi 64MB，工作流把 `sysupgrade.bin` 上限卡在 60MB。PassWall / ssr-plus / wol / diskman / sqm / statistics 都在 `configs/tr3000-packages.list` 里注释备着，取消注释即可加（`xray-core` 一并放开）。

## 插件候选清单（想加什么从这里挑）

体积是含依赖后的粗略量级：小 <500KB，中 0.5–2MB，大 2–8MB，很大 >8MB。「现在」列指 B70 的现状。

### 一、界面与外观

| 包名 | 作用 | 体积 | B70 现在 |
|---|---|---|---|
| `luci-theme-argon` | Argon 主题 | 小 | ✅ |
| `luci-app-argon-config` | 主题设置（背景、模糊、颜色） | 小 | ✅ |
| `luci-app-ttyd` | 网页终端 | 小 | ✅ |
| `luci-app-commands` | 自定义命令按钮 | 小 | — |
| `luci-app-filetransfer` | 网页上传/下载文件 | 小 | — |
| `luci-theme-neobird` / `netgear` / `edge` | 额外主题 | 各约 0.2–0.8MB | — |

### 二、网络与代理

| 包名 | 作用 | 体积 | B70 现在 |
|---|---|---|---|
| `luci-app-passwall` | PassWall 前端（拉 xray/sing-box/geodata） | 大 | ✅ |
| `luci-app-ssr-plus` | ssr-plus 前端 | 中 | ✅ |
| `luci-compat` | 老版 LuCI 兼容层 | 小 | ✅ |
| `luci-app-ddns` | 动态域名 | 小 | ✅ |
| `luci-app-upnp` | UPnP/NAT-PMP 端口映射 | 小 | ✅ |
| `luci-app-mwan3` | 多 WAN 负载均衡 / 故障切换 | 中 | ✅ |
| `luci-app-openclash` | Clash/mihomo 前端（核心另下） | 大 | ❌ 已移除 |
| `luci-app-wol` | 网络唤醒 | 小 | ❌ 已禁用 |
| `luci-app-sqm` | 智能队列，压 bufferbloat | 中 | — |
| `luci-app-syncdial` | 单线多拨（LEDE 特有） | 小 | — |
| `luci-app-turboacc` | 软件/硬件加速（SFE、BBR） | 小 | ❌ 已禁用（和透明代理易冲突） |
| `luci-app-wireguard` | WireGuard VPN | 中 | — |
| `luci-app-zerotier` | ZeroTier 虚拟局域网 | 中 | — |
| `luci-app-frpc` | 内网穿透客户端 | 中 | — |
| `luci-app-pppoe-server` | 当 PPPoE 服务器 | 小 | — |
| `luci-app-wifidog` | 微信/认证上网 | 中 | — |
| `luci-app-accesscontrol` | 按时间段限制上网 | 小 | ❌ 已禁用 |
| `luci-app-smartdns` | 本地 DNS 加速/分流 | 中 | — |
| `luci-app-adguardhome` | 去广告 DNS（二进制另下） | 大 | — |

### 三、存储与共享

| 包名 | 作用 | 体积 | B70 现在 |
|---|---|---|---|
| `luci-app-diskman` | 磁盘分区、格式化、挂载 | 小 | ❌ 已移除 |
| `luci-app-samba4` | SMB 共享 | 中 | ❌ 已禁用 |
| `luci-app-ksmbd` | 内核态 SMB，比 samba4 省内存 | 中 | — |
| `luci-app-hd-idle` | 硬盘无操作自动休眠 | 小 | — |
| `luci-app-nfs` | NFS 共享 | 小 | — |
| `luci-app-aria2` | 离线下载 | 中 | — |
| `luci-app-transmission` | BT 下载 | 中 | — |
| `luci-app-qbittorrent` | qBittorrent，比 transmission 重 | 大 | — |
| `luci-app-alist` | 挂载网盘（阿里/夸克等） | 大 | — |
| `luci-app-usb-printer` | USB 打印机共享 | 小 | — |

### 四、监控与运维

| 包名 | 作用 | 体积 | B70 现在 |
|---|---|---|---|
| `luci-app-statistics` | 流量/CPU/负载图表（collectd） | 中 | — |
| `luci-app-nlbwmon` | 按设备统计流量 | 中 | ❌ 已禁用 |
| `luci-app-netdata` | 实时监控面板 | 大 | — |
| `luci-app-cpu-status` | 状态栏 CPU 占用/温度 | 小 | — |
| `luci-app-temp-status` | 温度显示 | 小 | — |
| `luci-app-ramfree` | 一键释放内存 | 小 | — |
| `luci-app-autoreboot` | 定时重启 | 小 | ❌ 已禁用 |
| `luci-app-netspeedtest` | 内网/外网测速 | 中 | — |
| `luci-app-serverchan` | 推送通知到微信 | 中 | — |
| `luci-app-dockerman` | Docker 管理 | 很大 | — |
| `luci-app-vlmcsd` | KMS 激活服务 | 小 | ❌ 已禁用 |

**取舍建议**

1. 32MB 的 B70 里，PassWall 与 ssr-plus 共用同一份 xray-core，是性价比最高的组合；再加 OpenClash 必然超限。
2. `statistics` 和 `nlbwmon` 留一个就够，都要长期写盘，对 NAND 不友好。
3. MT7621 性能有限，`dockerman`、`netdata`、`alist`、`qBittorrent` 不建议上。
4. **已明确禁用**：FTP 服务器（`vsftpd`）、KMS（`vlmcsd`）、网络唤醒（`wol`/`etherwake`）、OpenClash、`turboacc`、`arpbind`、`autoreboot`、`design` 主题。这些写在 `configs/b70-disable.list`，构建时强制 `is not set`；只要某个包同时出现在 `packages.list` 里，就以 `packages.list` 为准。`xray-core` **不能**写进 disable 清单，否则和 PassWall 的 `INCLUDE_Xray` 冲突。

## 编译说明

### 放文件

Fork `coolsnowwolf/lede` 后，把本目录这些文件放进自己仓库根目录：

```
.github/workflows/build-lede.yml
.github/workflows/build-lede-n1.yml
.github/workflows/build-lede-gehua.yml
.github/workflows/build-lede-k2p.yml
configs/lede.config          configs/packages.list          configs/b70-disable.list
configs/n1.config            configs/n1-packages.list
configs/gehua.config         configs/gehua-packages.list    configs/gehua-disable.list
configs/k2p.config           configs/k2p-packages.list      configs/k2p-disable.list
feeds.conf.extra
diy.sh  diy-n1.sh  diy-gehua.sh  diy-k2p.sh
```

再去 `Settings → Actions → General → Workflow permissions` 选 **Read and write**，否则发不了 Release。

### 插件怎么选

两种方式，可叠加：

1. **固定的**：编辑对应 `packages.list`，一行一个包名，提交后每次编译自动带上；`#` 开头是注释。
2. **临时的**：Actions 页面 `Run workflow`，`packages` 输入框写逗号分隔的包名，只对这一次生效。

只写包名即可，脚本会转成 `CONFIG_PACKAGE_xxx=y`；也可直接写 `CONFIG_XXX=y`。编译完在运行摘要里能看到每个插件是「✓ 生效」还是「✗ 未生效」——未生效基本是 feed 里没这个包或依赖不满足。

`feeds.conf.extra` 的内容会被**插到 `feeds.conf.default` 最前面**，让第三方源里的同名包优先。当前启用两个源：OpenClash、PassWall。检测到 passwall 时还会先删掉基础源里的 `xray-core`、`sing-box`、`geodata` 和基础源的 `luci-app-passwall`，避免抢包。

**文件名必须叫 `feeds.conf.extra`，放在仓库根目录、和 `feeds.conf.default` 同级**；放别处或改名都不会生效（`Prepare feeds` 步骤日志里会打印「已合并 feeds.conf.extra」）。


### 插件按分类打包

B70 的工作流收产物时会把本次编出来的所有 `.ipk` **按用途分成 6 个包**，和固件放同一个 Release / Artifact，另外附一份 `packages-index.md` 说明每类里有几个包、多大：

| 分类 | 文件名 | 里面有什么 |
|---|---|---|
| 主题与界面 | `packages-hiwifi-hc5962-theme.tar.gz` | `luci-theme-*`、`luci-app-argon-config`、`luci-app-design-config` |
| 代理 | `packages-hiwifi-hc5962-proxy.tar.gz` | openclash / passwall / ssr-plus 前端 + `xray-core`、`sing-box`、`hysteria`、`shadowsocks-rust`、`chinadns-ng` 等内核 |
| 网络与路由 | `packages-hiwifi-hc5962-net.tar.gz` | `mwan3`、`upnp`、`ddns`、`sqm`、`nlbwmon`、`banip`、`adblock`、`wol` |
| 存储与共享 | `packages-hiwifi-hc5962-storage.tar.gz` | `samba4`、`ksmbd`、`nfs`、`diskman`、`block-mount`、`exfat`/`ntfs` 驱动 |
| 终端与运维 | `packages-hiwifi-hc5962-tools.tar.gz` | `ttyd`、`statistics` + `collectd`、`filetransfer`、`htop` |
| 内核与基础库 | `packages-hiwifi-hc5962-base.tar.gz` | 其余全部：`kmod-*`、`lib*`、`base-files`、`dnsmasq`、`busybox` 等 |

分类是按**包文件名**匹配的，所以同一功能的前端和内核会落到同一类里（比如 `luci-app-passwall` 和 `xray-core` 都在 proxy），装的时候不会漏依赖。

```sh
# 只装代理那一类
mkdir -p /tmp/pk && tar -xzf packages-hiwifi-hc5962-proxy.tar.gz -C /tmp/pk
scp -r /tmp/pk/bin root@192.168.2.1:/tmp/
ssh root@192.168.2.1 "opkg install --force-reinstall /tmp/bin/targets/*/*/packages/*.ipk"
```

用途：固件刷好之后想补装/换版本，不用重新编译整包；也可以拿单个 ipk 装到别的同架构（`ramips/mt7621`）机器上。注意 `base` 那类里是内核模块，跨内核版本装会失败，别乱拷。

### 默认地址 / WiFi / 主题

在各自的 DIY 脚本里改，workflow 会在 `make defconfig` **之前**执行：
| 项目 | B70（`diy.sh`） | N1（`diy-n1.sh`） | 歌华链（`diy-gehua.sh`） | K2P（`diy-k2p.sh`） | TR3000（`diy-tr3000.sh`） |
|---|---|---|---|---|---|
| 管理地址 | `192.168.2.1` | `10.10.10.120` | `192.168.2.1` | `192.168.2.1` | `192.168.2.1` |
| 网关 / DNS | 它自己就是网关 | `10.10.10.1` | 它自己就是网关 | 它自己就是网关 | 它自己就是网关 |
| 无线 | `LEDE` | 不编译（无无线包） | `LEDE` | `LEDE` | `LEDE` |
| 默认主题 | Argon | Argon | Argon | Argon | Argon |
| 默认密码 | `password` | `password` | `password` | `password` | `password` |
| 角色 | 主路由（拨号 + DHCP） | 旁路由（停 WAN、关 DHCP、LAN NAT、关 IPv6） | 主路由（拨号 + DHCP） | 主路由（拨号 + DHCP） | 主路由（拨号 + DHCP） |

脚本会校验替换是否真的命中（`config_generate` 里的默认 IP、`mac80211.sh` 里的 `ssid="LEDE"`），B70 版没命中就 `exit 1` 让构建失败——比默默编出一个 `192.168.1.1` 的固件好排查。

**默认密码**：五个 DIY 脚本都会把 `root` 的密码改成 `password`（MD5 crypt `$1$Z8lede$1ZtnTheMVirBTUg0mzo6l/`）——既直接改进镜像里的 `package/base-files/files/etc/shadow`（全新刷机立即可用），也写一份 `files/etc/uci-defaults/98-root-password`（保留配置升级时再覆盖一次）。注意这个密码是公开写在本仓库里的，刷完第一件事就是进 系统 → 管理权 改掉。

默认主题 Argon 靠两层保证：

1. **直接改 luci-base 的出厂配置**：把 `feeds/luci/modules/luci-base/root/etc/config/luci` 的 `luci-static/bootstrap` 换成 `luci-static/argon`，镜像一起来就是 Argon；改完 grep 校验，没命中就 `exit 1`。
2. **首次启动再兜一次**：`files/etc/uci-defaults/99-default-theme` 覆盖「保留配置升级」的情况。

`luci-theme-bootstrap` 保留作兜底（多占约 200KB）。要换默认主题，把 DIY 脚本里**两处** `argon` 都换成目标目录名。

### 额外主题（neobird / netgear / edge）

这三个不在 LEDE 基础源里，由 workflow 的 **Add extra themes** 步骤克隆进 `package/`，所以 `feeds.conf.extra` 不用加：

| 主题 | 仓库 | 说明 |
|---|---|---|
| `luci-theme-neobird` | `thinktip/luci-theme-neobird` | 移动端优化 |
| `luci-theme-netgear` | `tracemouse/luci-theme-netgear` | 网件蓝黑风格，脚本会自动提目录层级并修相对 `include` |
| `luci-theme-edge` | `kiddin9/luci-theme-edge` | 依赖 `curl` |

启用方式：在对应 `packages.list` 去掉 `#`。目前 N1 三个全开，B70 全关（32MB 撑不住）。

### 刷机

**B70**：`*factory.bin` 用于 Breed 整机刷写；已刷过本固件的用 `*sysupgrade.bin` 升级。B70 是 **NAND** 机型，别和仓库里的 `hiwifi_hc5962-spi-breed`（16M SPI 改硬件版）混用。刷完访问 `http://192.168.2.1`，WAN 接光猫、电脑插 LAN 口；要拨号就把 WAN 协议改成 PPPoE 填宽带账号。Release 里另有 `packages-hiwifi-hc5962.tar.gz`（全部 ipk）。

**N1**：产物是 `*sysupgrade.img.gz`，解压后用 balenaEtcher / Rufus 写 U 盘，U 盘插 **HDMI 那一侧**的 USB 口，上电从 U 盘启动，再写进 eMMC。第一次起就是旁路由：`http://10.10.10.120`，网关/DNS 指向 `10.10.10.1`，DHCP 已关闭；要让全网走它，去主路由 DHCP 把网关和 DNS 都改成 `10.10.10.120`。

**歌华链**：只产 `*sysupgrade.bin`（ramips 默认 `IMAGES := sysupgrade.bin`），Breed 直接刷；设备定义带 `-uboot-envtools`，不要走原厂 Web 升级页。

**K2P**：只产 `*sysupgrade.bin`，Breed 直接刷；新固件是 DSA 网络模型，接口名是 `wan`/`lan1`–`lan4`，脚本里别写死 `eth0.1/eth0.2`。

通用：刷前先 `sha256sum -c sha256sums`，全程别断电。

### 固件自动更新（fwupdate）

> **当前状态：只有 B70 编进了固件，而且出厂就是 `enabled=1`（自动更新已打开）**；其余五台的 `diy*.sh` 里那段调用仍是注释状态，编出来不含这个脚本。

原理：固件里放一个 `/usr/bin/fw-autoupdate`，开机后由一个 `99-fwupdate` 脚本生成 `/etc/config/fwupdate` 并加一条 cron。`enabled=1` 时按 cron 自动检查 + 升级，`0` 时脚本进去就退出。

| 项目 | 说明 |
|---|---|
| 程序 | `/usr/bin/fw-autoupdate` |
| 配置 | `/etc/config/fwupdate`（`enabled` / `repo` / `match` / `keep_config` / `action` / `mirror` / `dl_mirror` / `manifest`） |
| 版本标记 | `/etc/fw-version`（sysupgrade 默认保留 `/etc`，升级后不会丢） |
| 源记忆 | `/etc/fw-source`（上次成功的镜像源，下次优先用它） |
| 日志 | `/etc/fw-autoupdate.log` |
| 定时 | 每台错开的 cron 行，已在 `/etc/crontabs/root` 里 |
| 源 | 本仓库 GitHub Releases，按 tag 前缀认机型；可加自建备用网址 |

**B70 已经开好了**，不用再动；想手动干预：

```sh
# 只检查有没有新版，不刷
fw-autoupdate check

# 立刻刷最新一版（保留配置）
fw-autoupdate update

# 强制刷（无视版本标记，用于回滚或重刷同版本）
fw-autoupdate force

# 关掉自动更新 / 不保留配置干净刷
uci set fwupdate.main.enabled='0'; uci commit fwupdate
uci set fwupdate.main.keep_config='0'; uci commit fwupdate
```

**其他机型要启用**：把对应 `diy*.sh` 末尾那 6 行行首的 `# ` 去掉，再在 `install.sh` 那行末尾加上 `1`（出厂自动开启），重新编译刷入即可。

**机型对应关系**（`match` 已在编译时写死，正常不用改）

| 机型 | match（tag 前缀） | cron |
|---|---|---|
| B70 | `lede-hiwifi-hc5962-` | `12 4 * * 6` |
| N1 | `lede-phicomm-n1-` | `02 4 * * 6` |
| 歌华链 | `lede-gehua-ghl-r-001-` | `22 4 * * 6` |
| K2P | `lede-phicomm-k2p-` | `32 4 * * 6` |
| TR3000 | `lede-cudy-tr3000-` | `42 4 * * 6` |
| E1 | `lede-phicomm-e1-` | `52 4 * * 6` |

**行为细节**

- 第一次运行只把当前最新版记成基线（写 `/etc/fw-version`），**不会立刻重刷一遍同版本**；之后 tag 变了才动手。
- 下载完先 `sysupgrade -T` 校验板型，不匹配/文件坏直接放弃，不会把错型号的镜像刷进去。
- 会检查 `/tmp` 剩余内存（镜像大小的 2 倍），不够就不下，避免 64MB RAM 的 E1/K2P 撑爆。
- 有 `mkdir` 互斥锁，cron 和手动同时触发只会跑一个。
- 国内直连 `api.github.com`，**不走任何代理**（脚本里还把继承来的 `http_proxy` 等变量清掉了）。单次运行内部重试 3 次（间隔 10/20/30 秒），还拉不到就放弃，等下周的定时任务再试，不会连续骚扰。
- 匿名 API 限流 60 次/小时（按出口 IP），六台一天各一次完全够；**别把 cron 改成每小时**。
- 想彻底停掉：`uci set fwupdate.main.enabled='0'`（cron 行留着也无害，脚本进来就退出）。

#### 拉不到 GitHub 时走备用网址

GitHub 在国内偶发连不上，脚本支持三级回退，全在 `/etc/config/fwupdate` 里配，**留空就是原来的行为**：

| 配置项 | 作用 | 示例 |
|---|---|---|
| `mirror` | 备用 API 源，**空格分隔可按顺序试多个**；写成 `api.github.com` 的反代即可，脚本自己拼 `/repos/<repo>/releases` | `'https://gh-proxy.com/https://api.github.com'` |
| `dl_mirror` | 备用下载目录：把固件文件**按原文件名**放进去，GitHub 直链失败时改下 `<dl_mirror>/<文件名>` | `'https://nas.local/fw'` |
| `manifest` | 最后一道保险，完全不依赖 GitHub API：一个 `key=value` 文本，写死 tag / url / sha256 | `'https://nas.local/fw/latest.txt'` |

```sh
# 代理类镜像（gh-proxy / ghfast 这类反代）
uci set fwupdate.main.mirror='https://gh-proxy.com/https://api.github.com'

# 自建文件服务器（群晖/N1 上都行），把 sysupgrade.bin 按原名丢进去
uci set fwupdate.main.dl_mirror='https://nas.local/fw'

# 最稳的自建清单，GitHub 全挂也能刷
uci set fwupdate.main.manifest='https://nas.local/fw/latest.txt'
uci commit fwupdate

fw-autoupdate check   # 先看一眼走的哪个源
```

`latest.txt` 不用手写，镜像机上跑仓库里的 `integration/fwupdate/make-latest.sh` 就行：

```sh
sh make-latest.sh /mnt/fw lede-hiwifi-hc5962- https://nas.local/fw
# 生成：tag=lede-hiwifi-hc5962-20261220
#       url=https://nas.local/fw/lede-hiwifi-hc5962-20261220-squashfs-sysupgrade.bin
#       sha256=...
```

细则：

- 顺序是 **上次成功的源 → GitHub 官方 → `mirror` 里列的各源 → `manifest`**；谁成功就把谁记进 `/etc/fw-source`，下次先试它（省一次超时）。
- 列表是从镜像拿到的，说明官方多半也不通，下载时**先试镜像反代和 `dl_mirror`，官方直链排最后**。
- 清单里写了 `sha256=` 就会核对，和 `sysupgrade -T` 是两道独立的关；不符直接放弃，不动 `/etc/fw-version`。
- 小于 1MB 的响应一律当错误页丢掉（有的镜像 404 会返回 200 的 HTML）。
- 所有源都失败才退出 1，日志里每一步都写了试的哪个地址，`cat /etc/fw-autoupdate.log` 能直接看出是网络问题还是配置问题。

**前提**：仓库里必须真的有 Release（tag 存在但 Release 被删的话，脚本会报「没找到产物」然后退出，不会瞎刷）；用 `manifest` 时这条不适用。

### 排错

| 现象 | 原因 / 处理 |
|---|---|
| B70 报 `Image too big` / `sysupgrade.bin 超过 32768k` | 32MB 是硬上限，先砍主题，再考虑砍插件 |
| K2P `check-size` 失败 | 16MB 到极限，去掉新增插件；代理类根本放不下 |
| N1 构建在 `boot-combined-script` / `aml-img` 报找不到 u-boot overlay | 确认 `configs/n1.config` 里 `CONFIG_PACKAGE_u-boot-phicomm-n1=y` 生效 |
| 歌华链找不到 `factory.bin` | 正常，这台只有 `sysupgrade.bin` |
| 插件显示「✗ 未生效」 | feed 里没这个包或名字写错；第三方包确认已写进 `feeds.conf.extra` |
| 换主题后 LuCI 白屏 | SSH 执行 `uci set luci.main.mediaurlbase='/luci-static/argon'; uci commit luci; /etc/init.d/uhttpd restart`，再清浏览器缓存 |
| `Prepare feeds` 没看到「已合并 feeds.conf.extra」 | 文件名或位置不对，必须在仓库根目录 |
| **B70 刷完插网线 / 连 WiFi 都拿不到 IP，192.168.2.1 也进不去** | 镜像里是 `odhcpd-ipv6only`，只做 IPv6；而 `dhcp.odhcpd.maindhcp=1` 会让 dnsmasq 认为「DHCP 全归 odhcpd」从而**完全不下发 DHCPv4**（`dnsmasq.init` 里 `DNSMASQ_DHCP_VER=0`），LAN 上一个 DHCP 服务器都没有。已在 `diy.sh` 改成 `maindhcp=0`。**已经在用旧固件的救急办法**：电脑手动设静态 IP `192.168.2.10 / 255.255.255.0 / 网关 192.168.2.1`，进 LuCI 或 SSH 执行 `uci set dhcp.odhcpd.maindhcp=0; uci commit dhcp; /etc/init.d/dnsmasq restart`，再把电脑改回自动获取即可 |
| 定时任务没跑 | GitHub 的 cron 只认 UTC 且有排队延迟，**整点高峰会延迟甚至丢弃**；仓库连续 60 天无提交会自动暂停 schedule，推一次提交即恢复；fork 仓库的 schedule 默认也可能被禁（本仓库已确认是 active）。已做两重保险：cron 移到 6:07–6:57，加周日 08:30–12:00 的自愈补跑 |

### 注意

- 单次构建 **6 小时硬上限**。B70 / 歌华链一般 60–100 分钟；N1 是 aarch64，首次从零编工具链要 2–4 小时。
- 首次没有 `dl` 缓存，下载阶段 20–40 分钟。
- 私有仓库 runner 只有 2 核，建议 fork 成公开仓库跑。
- 发布环节用 REST API 建 release（带 3 次重试），上传走 `gh release upload --repo`；建 release 时**不传 `target_commitish`**——指向「已不是分支 tip 的历史提交」会 403。
- 本仓库只保留 4 个自建 workflow，上游按平台拆的那十几个已删除。

---

改配置的完整时间线（谁在哪天改了什么）见仓库根目录 [更新说明.md](./更新说明.md)：一天一个大版本、日期打头：20261218-1.x 是 12-18、20261219-2.x 是 12-19、20261220-3.x 是 12-20。
