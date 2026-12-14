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

# 启用 OpenClash；其依赖和中文翻译由 OpenClash Makefile/构建系统自动处理
cat >> .config <<'EOF'
CONFIG_PACKAGE_luci-app-openclash=y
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
