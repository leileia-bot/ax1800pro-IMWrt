# 修改与维护记录

本文件集中记录 `ax1800pro-IMWrt` 的组件清理、构建排障与已知踩坑；当前固件说明、构建入口与刷机方式见 [README.md](README.md)，迁移备忘见 [Docs/upstream-migration-notes.md](Docs/upstream-migration-notes.md)。

## 组件清理记录

已移除、不再编进固件的：MaoFan 四件套、`luci-theme-argon`、`luci-app-daede` / `daed`、`luci-app-openclash`、`luci-compat`、DaeStudio 代理栈（`daed-next` / `luci-app-daed-next` / `daestudio-runtime` / `dae`）。

## 已知项与踩过的坑

- **apk 数据库锁**：`ERROR: Unable to lock database: Resource temporarily unavailable` 通常是另一个 apk 进程在跑（LuCI 软件包页刷新也占锁）。先 `ps w | grep "[a]pk"` 确认；确实卡死才 `kill` + `rm -f /lib/apk/db/lock`，正常情况等它跑完即可。
- **zip 包解包**：`PKG_UNPACK` 必须带文件路径（`unzip -o -q $(DL_DIR)/$(PKG_SOURCE) -d $(PKG_BUILD_DIR)`）；只写 `-d` 会让 unzip 无输入、报 Usage 退 10。
- **本地包与 feed 同名**：`immortalwrt/luci` 自带 `luci-theme-argon`、`luci-app-openclash` 等，`feeds install -a` 会在 `package/feeds/luci/` 建同名链接；workflow 在拷入本地包前按包名清理，否则 duplicate package。
- **Makefile 打包**：recipe 里避免 shell `for` / `while` 循环变量（`$$f`），用逐文件显式 `INSTALL_BIN` / `CP`；历史上循环变量落空导致 rpcd 文件缺失。
- **内核槽硬阻断**：内核超 12M 槽实测失败即阻断发版，不自动裁功能。
- **持久 overlay**：无独立 `rootfs_data` 分区时 fstools 在 rootfs 尾部建 loop 镜像兜底，默认 f2fs，需要 `kmod-loop` + `kmod-fs-f2fs` + `f2fs-tools`；缺任一环 overlay 降级 tmpfs，装包重启即丢。
- **NoWiFi 空栈**：保留 `cfg80211` / `mac80211` 是为 LuCI 网络页的 iwinfo 链；不产生无线设备，`wpad-openssl` 剔除但保留 `hostapd-common`。
- **基线浮动**：跟随 immortalwrt master，内核大版本与包名可能变；`generic/config-6.*` 缺失或提供者不全时编译会显式报错退出。
- **统一 WiFi 默认值**：`wifi-default` 首启无线落参对齐 iNextOS 官方，5G CN 信道 157 HE80、2.4G CN 信道 6 HE20，并统一 AP 为 WPA2-PSK 密码 `12345678`。
- **自动编译时间**：`QCA-ALL` 定时构建统一为每月 1 日 08:00（北京时间，cron `0 0 1 * *`），替换原每周一 08:00；手动触发保留。
