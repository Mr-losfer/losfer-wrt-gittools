#!/bin/sh
# ---------------------------------------------------------------------------
# losfer-wrt-gittools 手工安装脚本（没有 ipk 时用：在路由器上直接执行）
#   安装：  sh install.sh
#   卸载：  sh install.sh uninstall
# ---------------------------------------------------------------------------
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SRC="$HERE/files"

need_root() { [ "$(id -u)" = "0" ] || { echo "请用 root 执行"; exit 1; }; }

uninstall_all() {
	/etc/init.d/gittools stop 2>/dev/null || true
	/etc/init.d/gittools disable 2>/dev/null || true
	[ -x /usr/sbin/gittools ] && /usr/sbin/gittools restore 2>/dev/null || true
	rm -f /usr/sbin/gittools /etc/init.d/gittools \
		/www/gittools/index.html \
		/usr/lib/lua/luci/controller/gittools.lua \
		/etc/hotplug.d/iface/95-gittools
	nft delete table inet gittools 2>/dev/null
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null
	rmdir /www/gittools 2>/dev/null || true
	rm -f /etc/gittools/state.conf /var/run/gittools/* 2>/dev/null || true
	echo "已卸载（/etc/config/gittools 与 /etc/hosts 备份保留，可手动删除）"
}

need_root
if [ "$1" = "uninstall" ] || [ "$1" = "remove" ]; then
	uninstall_all
	exit 0
fi
[ -d "$SRC" ] || { echo "找不到 files/ 目录，请在解压后的仓库根目录执行"; exit 1; }

echo "→ 安装文件到 /"
mkdir -p /usr/sbin /etc/init.d /etc/config /etc/uci-defaults /etc/hotplug.d/iface \
	/www/gittools /usr/lib/lua/luci/controller
cp -f "$SRC/usr/sbin/gittools"                     /usr/sbin/gittools
cp -f "$SRC/etc/init.d/gittools"                   /etc/init.d/gittools
cp -f "$SRC/etc/config/gittools"                   /etc/config/gittools
cp -f "$SRC/etc/uci-defaults/95-luci-app-gittools" /etc/uci-defaults/95-luci-app-gittools
cp -f "$SRC/etc/hotplug.d/iface/95-gittools"        /etc/hotplug.d/iface/95-gittools
cp -f "$SRC/www/gittools/index.html"               /www/gittools/index.html
cp -f "$SRC/usr/lib/lua/luci/controller/gittools.lua" /usr/lib/lua/luci/controller/gittools.lua
chmod 755 /usr/sbin/gittools /etc/init.d/gittools /etc/uci-defaults/95-luci-app-gittools /etc/hotplug.d/iface/95-gittools
chmod 644 /etc/config/gittools /www/gittools/index.html /usr/lib/lua/luci/controller/gittools.lua
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null

echo "→ 首次检测（会写入 hosts 托管块）"
/usr/sbin/gittools check || true

echo "→ 启用并启动服务"
/etc/init.d/gittools enable
/etc/init.d/gittools restart

echo
echo "完成。管理页： LuCI -> 服务 -> Git 工具（或直接 http://$(uci -q get network.lan.ipaddr || echo 192.168.1.1)/cgi-bin/luci/admin/services/gittools ）"
echo "命令行： gittools status | gittools check | gittools diag"
