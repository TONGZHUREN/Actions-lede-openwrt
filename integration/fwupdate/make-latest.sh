#!/bin/sh
# ============================================================================
# make-latest.sh —— 在自建镜像机上生成 fw-autoupdate 认的 latest.txt
#
# 用法：
#   make-latest.sh <固件目录> <tag 前缀> <对外访问前缀>
# 例：
#   make-latest.sh /mnt/fw lede-hiwifi-hc5962- https://nas.local/fw
#
# 生成结果（写到 <固件目录>/latest.txt）：
#   tag=lede-hiwifi-hc5962-20261220
#   url=https://nas.local/fw/lede-hiwifi-hc5962-20261220-squashfs-sysupgrade.bin
#   sha256=xxxx...
#
# 路由器上只要配了：
#   uci set fwupdate.main.manifest='https://nas.local/fw/latest.txt'
# 那么在 GitHub 拉不到时就会走这里，字节数、sha256 都校验过才刷。
# ============================================================================
set -e

DIR="$1"
PREFIX="$2"
BASE="$3"

[ -n "$DIR" ] && [ -n "$PREFIX" ] && [ -n "$BASE" ] || {
  echo "用法：$0 <固件目录> <tag 前缀> <对外访问前缀>" >&2
  exit 1
}
[ -d "$DIR" ] || { echo "目录不存在：$DIR" >&2; exit 1; }
BASE=${BASE%/}

# 找最新的 sysupgrade 产物（没有就退一步用 .bin）
NEW=$(ls -t "$DIR"/*sysupgrade*.bin "$DIR"/*sysupgrade*.img.gz "$DIR"/*sysupgrade*.itb 2>/dev/null | head -n1)
[ -n "$NEW" ] || NEW=$(ls -t "$DIR"/*.bin 2>/dev/null | head -n1)
[ -n "$NEW" ] || { echo "$DIR 里没有固件文件" >&2; exit 1; }

BN=$(basename "$NEW")
STAMP=$(date -r "$NEW" '+%Y%m%d' 2>/dev/null || date '+%Y%m%d')
SHA=$(sha256sum "$NEW" | awk '{print $1}')

{
  echo "tag=$PREFIX$STAMP"
  echo "url=$BASE/$BN"
  echo "sha256=$SHA"
} >"$DIR/latest.txt"

echo "已生成 $DIR/latest.txt"
cat "$DIR/latest.txt"
