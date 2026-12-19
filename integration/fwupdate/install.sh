#!/bin/sh
# ============================================================================
# 把 fwupdate（OTA 自动更新）装进固件
# 由各 diy*.sh 在 make defconfig 之前调用：
#     bash integration/fwupdate/install.sh '<tag 前缀>' '<cron 时间>' [0|1]
#   第 3 个参数 = 出厂是否自动开启：0 备用（默认）、1 直接开自动更新
# 例如：bash integration/fwupdate/install.sh 'lede-hiwifi-hc5962-' '12 4 * * 6' 1
# ============================================================================
set -e

MATCH="$1"
CRON="${2:-17 4 * * 6}"
ENABLED="${3:-0}"

if [ -z "$MATCH" ]; then
  echo "用法：install.sh <tag 前缀> [cron 时间] [enabled 0|1]"
  exit 1
fi
case "$ENABLED" in
  0|1) ;;
  *) echo "第 3 个参数只能是 0 或 1"; exit 1 ;;
esac
if [ ! -f integration/fwupdate/fw-autoupdate ] || [ ! -f integration/fwupdate/99-fwupdate ]; then
  echo "跳过 fwupdate：integration/fwupdate 下缺文件"
  exit 1
fi

mkdir -p files/usr/bin files/etc/uci-defaults
cp integration/fwupdate/fw-autoupdate files/usr/bin/fw-autoupdate
chmod 0755 files/usr/bin/fw-autoupdate

sed -e "s|__MATCH__|$MATCH|g" -e "s|__CRON__|$CRON|g" -e "s|__ENABLED__|$ENABLED|g" \
    integration/fwupdate/99-fwupdate > files/etc/uci-defaults/99-fwupdate
chmod 0755 files/etc/uci-defaults/99-fwupdate

if [ "$ENABLED" = "1" ]; then
  echo "    fwupdate 已装入：match=$MATCH，cron=\"$CRON\"，出厂 enabled=1（自动更新已开启）"
else
  echo "    fwupdate 已装入：match=$MATCH，cron=\"$CRON\"，出厂 enabled=0（备用）"
fi
