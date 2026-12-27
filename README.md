# Lean 的LEDE源码自动化编译K2P N1 极路由B70 歌华链固件

<!-- STATUS:START -->
### 编译进度看板

> 自动刷新，每 10 分钟一次（最近更新 **2026-12-27 10:15** 北京时间）。🟢 成功　🔴 失败／取消　🟡 编译中／排队　⚪ 还没开始
> 百分比 = 本次运行里**已完成的构建步骤 ÷ 总步骤**，编译过程中会实时往上走；点机型名直达那次运行的日志。

| 设备 | 状态 | 进度 | 最近一次 | 耗时 |
|---|---|---|---|---|
| [极路由 B70](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52037868550) | 🟡 编译中 | `██████░░░░` 67% | 12-27 09:26 | 已跑 49 分钟 |
| [斐讯 N1](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52038232342) | 🟡 编译中 | `██████░░░░` 67% | 12-27 09:29 | 已跑 46 分钟 |
| [歌华链 GHL-R-001](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52039872244) | 🟡 编译中 | `██████░░░░` 67% | 12-27 09:45 | 已跑 30 分钟 |
| [斐讯 K2P](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52040517757) | 🟡 编译中 | `██████░░░░` 67% | 12-27 09:51 | 已跑 24 分钟 |
| [Cudy TR3000](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52041230210) | 🟡 编译中 | `██████░░░░` 67% | 12-27 09:58 | 已跑 17 分钟 |
| [斐讯 E1](https://github.com/TONGZHUREN/Actions-lede-openwrt/actions/runs/52043044942) | 🟡 编译中 | `█░░░░░░░░░` 12% | 12-27 10:15 | 已跑 0 分钟 |

<!-- STATUS:END -->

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

## 文档

首页只放概览，细节都拆到下面这几个文件里（点标题直接看）：

| 文档 | 里面写了什么 |
|---|---|
| **[插件说明](./插件说明.md)** | 六台设备各自实际编进固件的插件、全部插件总览、候选插件清单（带体积量级） |
| **[编译说明](./编译说明.md)** | 放文件、插件怎么选、按分类打包、默认地址/WiFi/主题、刷机、固件自动更新（OTA）、排错 |
| **[插件清单](./插件清单.md)** | B70 单机的插件体积参考表（含依赖后的量级，加插件前先看这个） |
| **[更新说明](./更新说明.md)** | 每次配置改动的时间线，`YYYYMMDD-X.Y`，改了什么一眼能看到 |

---

定时编译：北京时间每周日 06:00 起每 10 分钟开一台（B70 → N1 → 歌华链 → K2P → TR3000 → E1），进度看最上面的看板。

---

## 广告位置！！

1. 源代码中绝不含任何后门和可以监控或者劫持你的 HTTPS 的闭源软件， SSL 安全是互联网最后的壁垒，安全干净才是固件应该做到的。

2. 想学习 OpenWrt 开发，但是摸不着门道？自学没毅力？基础太差？怕太难学不会？跟着佐大学 OpenWrt 开发入门培训班助你能学有所成
报名地址：[点击报名](http://forgotfun.org/2018/04/openwrt-training-2018.html "报名")

