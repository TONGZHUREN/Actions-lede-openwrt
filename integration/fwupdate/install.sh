#!/bin/sh
# ============================================================================
# 把 fwupdate（OTA 自动更新，备用状态）装进固件
# 由各 diy*.sh 在 make defconfig 之前调用：
#     bash integration/fwupdate/install.sh '<tag 前缀>' '<cron 时间>'
# 例如：bash integration/fwupdate/install.sh 'lede-phicomm-e1-' '52 4 * * 6'
# ============================================================================
set -e

MATCH="$1"
CRON="${2:-17 4 * * 6}"

if [ -z "$MATCH" ]; then
  echo "用法：install.sh <tag 前缀> [cron 时间]"
  exit 1
fi
if [ ! -f integration/fwupdate/fw-autoupdate ] || [ ! -f integration/fwupdate/99-fwupdate ]; then
  echo "跳过 fwupdate：integration/fwupdate 下缺文件"
  exit 1
fi

mkdir -p files/usr/bin files/etc/uci-defaults
cp integration/fwupdate/fw-autoupdate files/usr/bin/fw-autoupdate
chmod 0755 files/usr/bin/fw-autoupdate

sed -e "s|__MATCH__|$MATCH|g" -e "s|__CRON__|$CRON|g" \
    integration/fwupdate/99-fwupdate > files/etc/uci-defaults/99-fwupdate
chmod 0755 files/etc/uci-defaults/99-fwupdate

echo "    fwupdate 已装入：match=$MATCH，cron=\"$CRON\"，默认 enabled=0（备用）"
