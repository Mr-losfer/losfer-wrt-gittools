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
  DEPENDS:=+gittools +luci-base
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
endef

define Package/luci-app-gittools/install
	$(INSTALL_DIR) $(1)/www/gittools
	$(INSTALL_DATA) ./files/www/gittools/index.html $(1)/www/gittools/index.html
	$(INSTALL_DIR) $(1)/www/cgi-bin
	$(INSTALL_BIN) ./files/www/cgi-bin/gittools $(1)/www/cgi-bin/gittools
	$(INSTALL_DIR) $(1)/usr/share/luci/menu.d
	$(INSTALL_DATA) ./files/usr/share/luci/menu.d/luci-app-gittools.json $(1)/usr/share/luci/menu.d/luci-app-gittools.json
	$(INSTALL_DIR) $(1)/www/luci-static/resources/view/gittools
	$(INSTALL_DATA) ./files/www/luci-static/resources/view/gittools/overview.js $(1)/www/luci-static/resources/view/gittools/overview.js
endef

define Package/luci-app-gittools/postinst
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || {
	rm -rf /var/run/gittools/lock
	/etc/init.d/gittools enable 2>/dev/null
	/etc/init.d/gittools restart 2>/dev/null
}
exit 0
endef

define Package/luci-app-gittools/prerm
#!/bin/sh
[ -n "$${IPKG_INSTROOT}" ] || /etc/init.d/gittools stop 2>/dev/null
exit 0
endef

$(eval $(call BuildPackage,gittools))
$(eval $(call BuildPackage,luci-app-gittools))
