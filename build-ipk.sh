#!/bin/sh
# ---------------------------------------------------------------------------
# 直接组 ipk（无需 OpenWrt SDK / 交叉编译）
# 本包是 Arch:all 的纯脚本包，ipk 只是「一个 tar.gz 里套 control + data」，
# 自己打更快更稳，也便于复现。
#   ./build-ipk.sh          -> tar.gz 格式 ipk（OpenWrt 24.10+ / opkg 2024+）
#   ./build-ipk.sh --ar     -> ar 格式 ipk（OpenWrt 23.05 及更早的 opkg）
#
# 说明：24.10 的 opkg 只接受 tar.gz 格式（成员 ./debian-binary 等），
#       ar 格式会被判为 "Malformed package file"；更老的 opkg 只认 ar。
#       两种格式都用官方 24.10.4 包实测过。
# ---------------------------------------------------------------------------
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
VER=$(sed -n 's/^PKG_VERSION:=//p' "$HERE/Makefile")
REL=$(sed -n 's/^PKG_RELEASE:=//p' "$HERE/Makefile")
IPK_FMT="tar"
[ "${1:-}" = "--ar" ] && IPK_FMT="ar"
OUT="${OUT_DIR:-$HERE/dist}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

# ipk 就是 ar 归档。注意：成员名必须是「空格填充」（和 dpkg 一致），
# GNU ar 会写成 "name/" 形式，opkg 会因此认不出 debian-binary 而报 Malformed package file。
ar_create() { # ar_create <输出> <成员文件...>
	out="$1"; shift
	command -v python3 >/dev/null 2>&1 || { echo "需要 python3 来打 ipk"; return 1; }
	python3 - "$out" "$@" <<'PYEOF'
import os, sys, time
out, files = sys.argv[1], sys.argv[2:]
now = int(time.time())

def member(name, data):
    hdr = "%-16s%-12d%-6d%-6d%-8o%-10d`\n" % (name, now, 0, 0, 0o100644, len(data))
    pad = b"\n" if len(data) % 2 else b""
    return hdr.encode() + data + pad

buf = b"!<arch>\n"
for f in files:
    buf += member(os.path.basename(f), open(f, "rb").read())
open(out, "wb").write(buf)
PYEOF
}

rm -rf "$OUT"
mkdir -p "$OUT"

# build_ipk <包名> <依赖> <描述> <数据根目录> [postinst] [prerm] [conffiles]
build_ipk() {
	pkg="$1"; deps="$2"; desc="$3"; src="$4"
	postinst="${5:-}"; prerm="${6:-}"; conffiles="${7:-}"
	d="$WORK/$pkg"
	mkdir -p "$d/data" "$d/control"

	( cd "$src" && tar -cf - . ) | ( cd "$d/data" && tar -xf - )
	size=$(du -sk "$d/data" | awk '{print $1}')

	cat >"$d/control/control" <<EOC
Package: $pkg
Version: $VER-$REL
Depends: $deps
Architecture: all
Section: utils
Priority: optional
Maintainer: Mr-losfer <https://github.com/Mr-losfer>
Source: https://github.com/Mr-losfer/losfer-wrt-gittools
License: MIT
Installed-Size: $size
Description: $desc
EOC
	[ -n "$postinst" ] && [ -f "$postinst" ] && cp "$postinst" "$d/control/postinst" && chmod 755 "$d/control/postinst"
	[ -n "$prerm" ] && [ -f "$prerm" ] && cp "$prerm" "$d/control/prerm" && chmod 755 "$d/control/prerm"
	[ -n "$conffiles" ] && [ -f "$conffiles" ] && cp "$conffiles" "$d/control/conffiles"

	( cd "$d/control" && tar --owner=0 --group=0 --numeric-owner -czf ../control.tar.gz . )
	( cd "$d/data" && tar --owner=0 --group=0 --numeric-owner -czf ../data.tar.gz . )
	printf '2.0\n' >"$d/debian-binary"

	if [ "$IPK_FMT" = "ar" ]; then
		( cd "$d" && ar_create "$OUT/${pkg}_${VER}-${REL}_all.ipk" debian-binary control.tar.gz data.tar.gz )
	else
		( cd "$d" && tar --owner=0 --group=0 --numeric-owner -czf \
			"$OUT/${pkg}_${VER}-${REL}_all.ipk" ./debian-binary ./control.tar.gz ./data.tar.gz )
	fi
	echo "  -> dist/${pkg}_${VER}-${REL}_all.ipk [${IPK_FMT}]  ($(du -k "$OUT/${pkg}_${VER}-${REL}_all.ipk" | awk '{print $1}') KB)"
}

# 1) 核心包
mkdir -p "$WORK/src-core"
cp -a "$HERE/files/usr" "$HERE/files/etc" "$WORK/src-core/"
rm -rf "$WORK/src-core/usr/lib/lua" "$WORK/src-core/usr/share/luci"   # 属于 luci 包
rm -rf "$WORK/src-core/www"
echo "构建 gittools …"
build_ipk gittools "libc, curl, ca-bundle" \
	"GitHub 访问异常处理工具（DoH 优选 IP + hosts 修复 + 定时守护）" \
	"$WORK/src-core" "" "" "$HERE/packaging/gittools.conffiles"

# 2) LuCI 包
mkdir -p "$WORK/src-luci/usr/lib/lua/luci/controller" "$WORK/src-luci/www/gittools"
cp "$HERE/files/usr/lib/lua/luci/controller/gittools.lua" "$WORK/src-luci/usr/lib/lua/luci/controller/"
cp "$HERE/files/www/gittools/index.html" "$WORK/src-luci/www/gittools/"
echo "构建 luci-app-gittools …"
build_ipk luci-app-gittools "gittools, luci-base, luci-compat, luci-lua-runtime" \
	"LuCI 管理页（单页界面）for gittools" \
	"$WORK/src-luci" \
	"$HERE/packaging/luci-app-gittools.postinst" "$HERE/packaging/luci-app-gittools.prerm" ""

echo
echo "完成，产物在 dist/："
ls -l "$OUT"
