#!/bin/bash
#
# Copyright (c) 2019-2020 P3TERX <https://p3terx.com>
#
# This is free software, licensed under the MIT License.
# See /LICENSE for more information.
#
# https://github.com/P3TERX/Actions-OpenWrt
# File name: diy-part2.sh
# Description: OpenWrt DIY script part 2 (After Update feeds)
#

# 修改 LAN 管理地址为 192.168.50.1
if [ -f package/base-files/files/bin/config_generate ]; then
    sed -i -E 's/192\.168\.(100|1)\.1\b/192.168.50.1/g' package/base-files/files/bin/config_generate
    if ! grep -q '192\.168\.50\.1' package/base-files/files/bin/config_generate; then
        echo "ERROR: 未在 config_generate 中找到可替换的默认 LAN IP" >&2
        exit 1
    fi
else
    echo "ERROR: package/base-files/files/bin/config_generate 不存在" >&2
    exit 1
fi

# 自定义版本号和发行版描述，替换上游旧版本号/LEDE 字样
BUILD_SIGN="EagleFlight build $(TZ=UTC-8 date '+%Y.%m.%d') @ iStore"
echo "BUILD_SIGN=${BUILD_SIGN}"

# 构建期直接修改 base-files 模板；VERSION_SED 只替换 %D/%V/%R 等占位符，不会覆盖这里的字面量
if [ -f package/base-files/files/etc/openwrt_release ]; then
    sed -i "s|^DISTRIB_REVISION=.*|DISTRIB_REVISION='${BUILD_SIGN}'|" package/base-files/files/etc/openwrt_release
    sed -i "s|^DISTRIB_DESCRIPTION=.*|DISTRIB_DESCRIPTION='${BUILD_SIGN}'|" package/base-files/files/etc/openwrt_release
fi

# LuCI「系统」页的固件版本来自 ubus system board 的 release.description，
# procd 从 /usr/lib/os-release 读取 OPENWRT_RELEASE，因此这里必须同步改写该模板，
# 否则页面仍显示上游 iStoreOS 版本串。
OS_RELEASE_TPL="package/base-files/files/usr/lib/os-release"
if [ -f "$OS_RELEASE_TPL" ]; then
    sed -i "s|^PRETTY_NAME=.*|PRETTY_NAME=\"${BUILD_SIGN}\"|" "$OS_RELEASE_TPL"
    sed -i "s|^OPENWRT_RELEASE=.*|OPENWRT_RELEASE=\"${BUILD_SIGN}\"|" "$OS_RELEASE_TPL"
    if ! grep -qF "${BUILD_SIGN}" "$OS_RELEASE_TPL"; then
        echo "ERROR: os-release 版本标识写入失败" >&2
        exit 1
    fi
else
    echo "WARN: $OS_RELEASE_TPL 不存在，跳过构建期 os-release 改写" >&2
fi

# SSH 登录横幅中的版本行也同步显示自定义名称
if [ -f package/base-files/files/etc/banner ]; then
    sed -i "s|^ %D %V, %C$| ${BUILD_SIGN}|" package/base-files/files/etc/banner
fi

# 首次开机脚本兜底：防止 iStoreOS/Lean 初始化脚本重新生成旧版本信息
CUSTOM_RELEASE_SCRIPT="files/etc/uci-defaults/99-custom-release"
if [ -f "$CUSTOM_RELEASE_SCRIPT" ]; then
    sed -i "s|__EAGLE_FLIGHT_BUILD_SIGN__|${BUILD_SIGN}|g" "$CUSTOM_RELEASE_SCRIPT"
    chmod +x "$CUSTOM_RELEASE_SCRIPT"
else
    echo "ERROR: $CUSTOM_RELEASE_SCRIPT 不存在" >&2
    exit 1
fi

# 兼容旧版 Lean default-settings：若存在，则把其中的版本改写命令替换为自定义 BUILD_SIGN
ZZZ_DEFAULT_SETTINGS="package/lean/default-settings/files/zzz-default-settings"
if [ -f "$ZZZ_DEFAULT_SETTINGS" ]; then
    sed -i "/DISTRIB_REVISION/c\\sed -i \"s/DISTRIB_REVISION='[^']*'/DISTRIB_REVISION='${BUILD_SIGN}'/g\" /etc/openwrt_release" "$ZZZ_DEFAULT_SETTINGS"
    sed -i "/DISTRIB_DESCRIPTION/c\\sed -i \"s/DISTRIB_DESCRIPTION='[^']*'/DISTRIB_DESCRIPTION='${BUILD_SIGN}'/g\" /etc/openwrt_release" "$ZZZ_DEFAULT_SETTINGS"
fi

# ZeroTier 守护进程来自官方源；LuCI 界面使用适配 OpenWrt 25.12/APK 的第三方 JS 版。
# linkease/istore-packages 中的旧包把 "1.3.0-1" 写入 PKG_VERSION，APK 打包会报
# "package version is invalid"。feeds install 后同名 feed 包优先级高于 package/ 下的
# 直接包，因此这里删除旧 feed 目录并整体替换，避免旧 Lua 文件残留。
ZEROTIER_LUCI_REPO="https://github.com/rabbitrogi/luci-app-zerotier.git"
ZEROTIER_LUCI_COMMIT="bc9a5ab954256e43d87701e3918736fed82df981"
ZEROTIER_LUCI_FEED_DIR="feeds/third_party/luci-app-zerotier"
ZEROTIER_LUCI_DIRECT_DIR="package/luci-app-zerotier"

rm -rf /tmp/luci-app-zerotier-src
git init /tmp/luci-app-zerotier-src
git -C /tmp/luci-app-zerotier-src remote add origin "$ZEROTIER_LUCI_REPO"
git -C /tmp/luci-app-zerotier-src fetch --depth 1 origin "$ZEROTIER_LUCI_COMMIT"
git -C /tmp/luci-app-zerotier-src checkout --detach FETCH_HEAD

rm -rf "$ZEROTIER_LUCI_FEED_DIR" "$ZEROTIER_LUCI_DIRECT_DIR"
mkdir -p "$(dirname "$ZEROTIER_LUCI_FEED_DIR")"
cp -a /tmp/luci-app-zerotier-src "$ZEROTIER_LUCI_FEED_DIR"
rm -rf /tmp/luci-app-zerotier-src

# feeds install 已创建 package/feeds/third_party/luci-app-zerotier 符号链接；
# 若当前工作流顺序变化导致链接缺失，则重新安装该 feed 包。
if [ ! -e "package/feeds/third_party/luci-app-zerotier/Makefile" ]; then
    ./scripts/feeds install -p third_party luci-app-zerotier
fi

if ! grep -q '^PKG_VERSION:=2\.2$' "$ZEROTIER_LUCI_FEED_DIR/Makefile"; then
    echo "ERROR: ZeroTier LuCI 源码替换失败，未找到预期的 PKG_VERSION=2.2" >&2
    exit 1
fi

# 取消易有云文件管理器（LinkEase）；保留 quickstart、unishare 等其他组件
./scripts/config --disable CONFIG_PACKAGE_linkease
./scripts/config --disable CONFIG_PACKAGE_luci-app-linkease
./scripts/config --disable CONFIG_PACKAGE_luci-i18n-linkease-zh-cn

# 启用 OpenClash、ZeroTier、Tailscale；中文翻译由对应 LuCI 包提供
cat >> .config <<'EOF'
CONFIG_PACKAGE_luci-app-openclash=y
CONFIG_PACKAGE_zerotier=y
CONFIG_PACKAGE_luci-app-zerotier=y
CONFIG_PACKAGE_luci-i18n-zerotier-zh-cn=y
CONFIG_PACKAGE_tailscale=y
CONFIG_PACKAGE_luci-app-tailscale-community=y
CONFIG_PACKAGE_luci-i18n-tailscale-community-zh-cn=y
CONFIG_PACKAGE_appfilter=y
CONFIG_PACKAGE_kmod-oaf=y
CONFIG_PACKAGE_luci-app-oaf=y
CONFIG_PACKAGE_luci-i18n-oaf-zh-cn=y
CONFIG_PACKAGE_sing-box=y
CONFIG_PACKAGE_luci-app-singgate=y
CONFIG_PACKAGE_luci-i18n-singgate-zh-cn=y
EOF

# 修改主机名字，把 iStore OS 修改你喜欢的就行（不能纯数字或者使用中文）
# sed -i 's/OpenWrt/iStore OS/g' package/base-files/files/bin/config_generate

# ttyd 自动登录
# sed -i "s?/bin/login?/usr/libexec/login.sh?g" ${GITHUB_WORKSPACE}/openwrt/package/feeds/packages/ttyd/files/ttyd.config

# 添加自定义软件包
# echo '
# CONFIG_PACKAGE_luci-app-mosdns=y
# CONFIG_PACKAGE_luci-app-adguardhome=y
# CONFIG_PACKAGE_luci-app-openclash=y
# ' >> .config
