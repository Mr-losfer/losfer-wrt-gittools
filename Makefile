# losfer-wrt-gittools - OpenWrt / ImmortalWrt 软件包
include $(TOPDIR)/rules.mk

PKG_NAME:=gittools
PKG_VERSION:=1.0.0
PKG_RELEASE:=1
PKG_LICENSE:=MIT
PKG_MAINTAINER:=Mr-losfer <https://github.com/Mr-losfer>
PKGARCH:=all

include $(INCLUDE_DIR)/package.mk

define Package/gittools
  SECTION:=utils
  CATEGORY:=Utilities
  TITLE:=GitHub 访问异常处理工具（hosts 修复 + 定时守护）
  URL:=https://github.com/Mr-losfer/losfer-wrt-gittools
  DEPENDS:=+curl +ca-bundle
endef

define Package/gittools/description
 通过 DoH 获取 GitHub 各域名的真实 IP，用 TLS 证书校验 + 握手测速优选，
 写入 /etc/hosts 托管块并 reload dnsmasq，让路由器与所有局域网设备都能正常访问 GitHub。
 支持定时检测（默认 1 小时）、curl 主页自检、可选 DNS 强劫持。
endef

define Package/luci-app-gittools
  SECTION:=luci
  CATEGORY:=LuCI
  SUBMENU:=3. Applications
  TITLE:=LuCI support for gittools
  URL:=https://github.com/Mr-losfer/losfer-wrt-gittools
  DEPENDS:=+gittools +luci-base +luci-compat +luci-lua-runtime
endef

define Package/luci-app-gittools/description
 为 gittools 提供单页管理界面（/gittools/）与 LuCI 菜单入口。
endef

define Build/Compile
endef

define Package/gittools/conffiles
/etc/config/gittools
endef

define Package/gittools/install
	$(INSTALL_DIR) $(1)/usr/sbin
	$(INSTALL_BIN) ./files/usr/sbin/gittools $(1)/usr/sbin/gittools
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) ./files/etc/init.d/gittools $(1)/etc/init.d/gittools
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) ./files/etc/config/gittools $(1)/etc/config/gittools
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) ./files/etc/uci-defaults/95-luci-app-gittools $(1)/etc/uci-defaults/95-luci-app-gittools
	$(INSTALL_DIR) $(1)/etc/hotplug.d/iface
	$(INSTALL_BIN) ./files/etc/hotplug.d/iface/95-gittools $(1)/etc/hotplug.d/iface/95-gittools
endef

define Package/luci-app-gittools/install
	$(INSTALL_DIR) $(1)/www/gittools
	$(INSTALL_DATA) ./files/www/gittools/index.html $(1)/www/gittools/index.html
	$(INSTALL_DIR) $(1)/usr/lib/lua/luci/controller
	$(INSTALL_DATA) ./files/usr/lib/lua/luci/controller/gittools.lua $(1)/usr/lib/lua/luci/controller/gittools.lua
endef

define Package/luci-app-gittools/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -rf /var/run/gittools/lock /tmp/luci-indexcache* /tmp/luci-modulecache
	/etc/init.d/gittools enable 2>/dev/null
	/etc/init.d/gittools restart 2>/dev/null
}
exit 0
endef

define Package/luci-app-gittools/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	/etc/init.d/gittools stop 2>/dev/null
	rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache
}
exit 0
endef

$(eval $(call BuildPackage,gittools))
$(eval $(call BuildPackage,luci-app-gittools))
