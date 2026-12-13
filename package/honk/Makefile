#
# OpenWrt package: honk (https://github.com/daeuniverse/honk)
#
# 本仓库改自 daeuniverse/openwrt-packages 官方包（honk/），唯一差别是不在本地
# 交叉编译 Rust：直接用上游 release 的静态 musl full 发行物
# （honk-core-v<ver>-aarch64-unknown-linux-musl-full.tar.gz），零编译链依赖。
#
# 为什么用预编译：
#   上游源码编译需要 rust 1.100.0 + nightly（eBPF 对象）+ bpf-linker + BoringSSL/
#   SQLite 交叉编译，CI 上极易抽风；而 full 发行物已经带齐 clash-api、native-api
#   （含内嵌 doona/doona-lite 面板），体积 31MB 静态链接，运行期不需要 libstdcpp。
#
# 文件布局与官方包一致：
#   /usr/bin/honk-core                 主程序（静态 musl）
#   /etc/init.d/honk                   procd 服务（UCI: /etc/config/honk）
#   /etc/config/honk                   enabled / config_file / store / data_dir
#   /etc/honk/config.dae               最小可用配置（全部直连 + doona :9527）
#   /etc/honk/data/                    运行状态、state/honk.db、geodata 缓存（sysupgrade 保留）
#   /usr/share/honk/{geoip,geosite}.dat -> /usr/share/v2ray/*（geo 规则数据）
#
# This file is free software, licensed under the GNU General Public License v3
# or later.

PKG_DIR:=$(patsubst %/,%,$(dir $(abspath $(lastword $(MAKEFILE_LIST)))))

include $(TOPDIR)/rules.mk

PKG_NAME:=honk
# 包版本用 apk 口径：beta 预发布写 _beta7（上游包同样处理），带 "-beta.7" 会被 apk 解析成奇怪的东西
PKG_VERSION:=0.1.0_beta7
PKG_RELEASE:=1
# 上游 git tag 与发行物文件名保留原始写法
HONK_TAG:=v0.1.0-beta.7

# 上游 release 资产：arch-build = aarch64-unknown-linux-musl-full
PKG_SOURCE:=honk-core-$(HONK_TAG)-aarch64-unknown-linux-musl-full.tar.gz
PKG_SOURCE_URL:=https://github.com/daeuniverse/honk/releases/download/$(HONK_TAG)
PKG_HASH:=27f7ec240766f0147f309dcd46393bb8a20c7661140523a202574d89309e398d

PKG_LICENSE:=GPL-3.0-only
PKG_LICENSE_FILES:=LICENSE
PKG_MAINTAINER:=daeuniverse <dae@v2raya.org>
PKG_BUILD_DIR:=$(BUILD_DIR)/$(PKG_NAME)-$(PKG_VERSION)

include $(INCLUDE_DIR)/package.mk

# 发行物顶层目录名带 arch-build 后缀，与 PKG_BUILD_DIR 不同名，必须自己解压并剥掉一层。
PKG_UNPACK:=(cd $(PKG_BUILD_DIR) && $(TAR) -xzf $(DL_DIR)/$(PKG_SOURCE) --strip-components=1)

define Package/honk
  SECTION:=net
  CATEGORY:=Network
  SUBMENU:=Web Servers/Proxies
  TITLE:=eBPF transparent proxy engine (honk-core, Rust) with embedded doona UI
  URL:=https://github.com/daeuniverse/honk
  LICENSE:=GPL-3.0-only
  # 静态 musl full 发行物：不需要 libstdcpp，BTF 走 ImmortalWrt 内核自带（无 vmlinux-btf 包）。
  # 数据面：TC-bpf + veth/netkit 链路对 + daens netns；NFQUEUE 暂存 UDP 首包走
  #   nft queue 表达式 + nfnetlink_queue，故 kmod-nft-queue / kmod-nfnetlink-queue 必须 =y。
  # geo 数据：v2ray-geoip/geosite，本包在 /usr/share/honk 建软链接（honk 先查这里）。
  DEPENDS:=+kmod-veth +kmod-sched-core +kmod-sched-bpf +kmod-nft-core \
           +kmod-nft-queue +kmod-nfnetlink-queue +kmod-nf-conntrack \
           +v2ray-geoip +v2ray-geosite +jsonfilter
endef

define Package/honk/description
 honk is an eBPF transparent proxy engine written in Rust: dae-compatible data
 plane, sing-box style outbound groups, Clash API. honk-core embeds its eBPF
 object and needs kernel BTF (ImmortalWrt kernel has it built in) plus TC-bpf,
 a veth link pair, and nftables NFQUEUE for ambiguous UDP first packets.
 This build ships the upstream static musl "full" release, which includes the
 Clash API, the native API on :9527 and the embedded doona dashboard.
endef

define Build/Prepare
	mkdir -p $(PKG_BUILD_DIR)
	$(PKG_UNPACK)
endef

define Build/Compile
	# 预编译发行物，无编译步骤
endef

define Package/honk/conffiles
/etc/config/honk
/etc/honk/config.dae
endef

# apk 会用包里未修改的默认配置覆盖用户从未编辑过的 conffile（默认无 enabled），
# 所以升级前把开机开关存到 /tmp，交给 files/honk.uci-defaults 还原。
define Package/honk/preinst
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] || exit 0
enabled="$$(uci -q get honk.config.enabled)"
[ -z "$$enabled" ] || echo "$$enabled" > /tmp/honk-autostart
exit 0
endef

# apk 在 default_postinst 之后执行本脚本；已启用则重启以换上新二进制。
define Package/honk/postinst
#!/bin/sh
[ -z "$${IPKG_INSTROOT}" ] || exit 0
case "$$(uci -q get honk.config.enabled)" in
1|on|true|yes|enabled) /etc/init.d/honk restart ;;
esac
exit 0
endef

define Package/honk/install
	$(INSTALL_DIR) $(1)/usr/bin
	$(INSTALL_BIN) $(PKG_BUILD_DIR)/honk-core $(1)/usr/bin/honk-core
	$(INSTALL_DIR) $(1)/usr/share/licenses/honk
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/LICENSE $(1)/usr/share/licenses/honk/LICENSE
	$(INSTALL_DIR) $(1)/usr/share/doc/honk
	$(INSTALL_DATA) $(PKG_BUILD_DIR)/README.md $(1)/usr/share/doc/honk/README.md
	$(INSTALL_DIR) $(1)/etc/init.d
	$(INSTALL_BIN) $(PKG_DIR)/files/honk.init $(1)/etc/init.d/honk
	$(INSTALL_DIR) $(1)/etc/config
	$(INSTALL_CONF) $(PKG_DIR)/files/honk.config $(1)/etc/config/honk
	$(INSTALL_DIR) $(1)/etc/uci-defaults
	$(INSTALL_BIN) $(PKG_DIR)/files/honk.uci-defaults $(1)/etc/uci-defaults/90-honk-autostart
	$(INSTALL_DIR) $(1)/etc/honk/data
	$(INSTALL_CONF) $(PKG_DIR)/files/config.dae $(1)/etc/honk/config.dae
	$(INSTALL_DIR) $(1)/lib/upgrade/keep.d
	printf '%s\n' '/etc/honk/data/' > $(1)/lib/upgrade/keep.d/honk
	# v2ray-geoip/geosite 把 dat 放在 /usr/share/v2ray；honk 的 find_dat 先查 /usr/share/honk
	$(INSTALL_DIR) $(1)/usr/share/honk
	$(LN) ../v2ray/geoip.dat $(1)/usr/share/honk/geoip.dat
	$(LN) ../v2ray/geosite.dat $(1)/usr/share/honk/geosite.dat
endef

$(eval $(call BuildPackage,honk))
