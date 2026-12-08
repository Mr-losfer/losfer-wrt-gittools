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
		/www/gittools/index.html /www/cgi-bin/gittools \
		/usr/share/luci/menu.d/luci-app-gittools.json \
		/www/luci-static/resources/view/gittools/overview.js \
		/usr/share/nftables.d/ruleset-post/95-gittools.nft
	rmdir /www/gittools /www/luci-static/resources/view/gittools 2>/dev/null || true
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
mkdir -p /usr/sbin /etc/init.d /etc/config /etc/uci-defaults \
	/www/gittools /www/cgi-bin /usr/share/luci/menu.d \
	/www/luci-static/resources/view/gittools
cp -f "$SRC/usr/sbin/gittools"                     /usr/sbin/gittools
cp -f "$SRC/etc/init.d/gittools"                   /etc/init.d/gittools
cp -f "$SRC/etc/config/gittools"                   /etc/config/gittools
cp -f "$SRC/etc/uci-defaults/95-luci-app-gittools" /etc/uci-defaults/95-luci-app-gittools
cp -f "$SRC/www/gittools/index.html"               /www/gittools/index.html
cp -f "$SRC/www/cgi-bin/gittools"                  /www/cgi-bin/gittools
cp -f "$SRC/usr/share/luci/menu.d/luci-app-gittools.json" /usr/share/luci/menu.d/luci-app-gittools.json
cp -f "$SRC/www/luci-static/resources/view/gittools/overview.js" \
	/www/luci-static/resources/view/gittools/overview.js
chmod 755 /usr/sbin/gittools /etc/init.d/gittools /www/cgi-bin/gittools /etc/uci-defaults/95-luci-app-gittools
chmod 644 /etc/config/gittools /www/gittools/index.html /usr/share/luci/menu.d/luci-app-gittools.json \
	/www/luci-static/resources/view/gittools/overview.js

echo "→ 首次检测（会写入 hosts 托管块）"
/usr/sbin/gittools check || true

echo "→ 启用并启动服务"
/etc/init.d/gittools enable
/etc/init.d/gittools restart

echo
echo "完成。管理页： http://$(uci -q get network.lan.ipaddr || echo 192.168.1.1)/gittools/"
echo "命令行： gittools status | gittools check | gittools diag"
