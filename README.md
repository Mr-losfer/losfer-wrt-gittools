# losfer-wrt-gittools

> 给 OpenWrt / ImmortalWrt 用的 **GitHub 访问异常处理工具** —— 一个管理页 + 一个定时守护进程，
> 用 DoH 找到 GitHub 的真实 IP，验证后写进 `/etc/hosts`，让整台路由器和所有连它 WiFi 的设备都能正常访问 GitHub。

```
DoH 取真实 IP  →  TLS 证书校验 + 握手测速优选  →  写 /etc/hosts 托管块  →  reload dnsmasq
```

---

## 特性

- **单页管理界面** `/gittools/`：单 HTML 文件、内联 CSS/JS、无外部依赖，离线也能打开；LuCI 左侧菜单有入口。
- **定时检测**：procd 守护进程，默认 **1 小时** 一轮，页面里可改（15 分钟 ~ 7 天），改完下一轮立刻生效。
- **三重判定**：`ping`（ICMP，参考）+ `TLS/HTTPS`（判定主要依据）+ `curl` 打你自己的 GitHub 主页做终检。
- **多源 DoH**：阿里 / 腾讯 / Google / Cloudflare / DoH.pub，按顺序阶梯式尝试，一个通了就够。
- **IP 优选**：候选 IP 逐个做真实 TLS 握手，**证书必须能过 GitHub 的校验**，所以被污染的 IP 会被直接丢掉；再按握手延迟取最快。
- **幂等写入**：`/etc/hosts` 里只动 `# BEGIN losfer-gittools` ~ `# END losfer-gittools` 之间，重复执行不会重复写、无变化不 reload。
- **一键还原**：删掉托管块即恢复原始 hosts。
- **可选 DNS 强劫持**：把局域网 53 端口重定向到路由器（fw4/nftables），防止设备自带 DNS 绕过；带语法预检和自检回滚。
- **纯 shell**：busybox ash，无 Lua/Python 依赖，重启不会丢配置。

## 工作原理

1. **取 IP**：直接向 DoH 服务器（用 IP 地址访问，绕开本机 DNS）查询 `github.com`、`api.github.com`、`codeload.github.com`、`raw.githubusercontent.com` 等域名的 A 记录。
2. **验 IP**：对每个候选 IP 执行
   `curl --resolve <域名>:443:<IP> https://<域名>/`，
   TLS 必须通过 `github.com` 的证书校验 → 假 IP / 被劫持 IP 无法通过；同时测量握手耗时。
3. **选 IP**：取握手最快且能通过校验的那个，记录到 `/etc/gittools/state.conf`。
4. **写 hosts**：重写 `/etc/hosts` 托管块 → `reload dnsmasq` → 局域网内所有走这台路由器的设备立刻按新解析走。
5. **检测循环**：每隔 `interval` 秒重跑一遍；任一域名 HTTPS 探测失败（含 3 次重试）→ 判定异常 → 自动重新优选。

## 安装

### 方式一：ipk（推荐）

到 GitHub Actions 里下载构建产物，或者从 Release 下载，然后：

```sh
scp *.ipk root@192.168.1.1:/tmp/
ssh root@192.168.1.1
opkg install /tmp/gittools_*.ipk /tmp/luci-app-gittools_*.ipk
```

### 方式二：手工安装（不用编译）

```sh
scp -r losfer-wrt-gittools root@192.168.1.1:/tmp/
ssh root@192.168.1.1 'sh /tmp/losfer-wrt-gittools/install.sh'
```

卸载：`sh /tmp/losfer-wrt-gittools/install.sh uninstall`

### 方式三：自己编译

```sh
# 准备 OpenWrt SDK（以 24.10.4 x86_64 为例，产物是 all 架构，任何平台都能装）
wget https://downloads.openwrt.org/releases/24.10.4/targets/x86/64/$(curl -s \
  https://downloads.openwrt.org/releases/24.10.4/targets/x86/64/ | grep -oE 'openwrt-sdk-[^"]*Linux-x86_64\.tar\.zst' | head -1)
tar -xf openwrt-sdk-*.tar.zst && cd openwrt-sdk-*

echo "src-link gittools $(pwd)/../losfer-wrt-gittools" >> feeds.conf.default
./scripts/feeds update -a && ./scripts/feeds install gittools luci-app-gittools
make defconfig
make package/gittools/compile V=s
make package/luci-app-gittools/compile V=s
ls bin/packages/*/gittools/*.ipk
```

依赖：`curl`、`ca-bundle`、`dnsmasq`（fw4 系统才会有 DNS 劫持选项）。

## 使用

- 管理页：`http://192.168.1.1/gittools/`（LuCI 菜单 → 服务 → **Git 工具**）
- 首次打开会自动做一轮检测并写入 hosts。

### 命令行

| 命令 | 作用 |
| --- | --- |
| `gittools check` | 立即检测（异常时按 `auto_repair` 自动修复） |
| `gittools repair [域名]` | 强制重新解析并写入最优 IP |
| `gittools apply` | 用已有记录重写 hosts 并 reload dnsmasq |
| `gittools restore` | 删除托管块，恢复原始 hosts |
| `gittools test` | 只测 curl 目标 |
| `gittools status` / `gittools json` | 文本 / JSON 状态 |
| `gittools log [行数]` | 最近日志（JSON） |
| `gittools hijack on\|off` | 开关 DNS 劫持 |
| `gittools diag` | 环境自检 |

### 配置项（`/etc/config/gittools`）

| 选项 | 默认 | 说明 |
| --- | --- | --- |
| `enabled` | `1` | 定时检测总开关 |
| `interval` | `3600` | 检测间隔（秒，60 ~ 604800） |
| `curl_target` | `https://github.com/Mr-losfer` | 终检地址，换成你的 GitHub 主页 |
| `domains` | 6 个 GitHub 域名 | 空格分隔，需要托管哪些域名 |
| `sources` | `ali tencent google` | DoH 来源：`ali` / `tencent` / `google` / `cf` / `dohpub` |
| `hijack` | `0` | 强制局域网 DNS 走路由器（fw4 才有） |
| `icmp_check` | `1` | 是否 ping（仅展示，不参与判定） |
| `auto_repair` | `1` | 检测异常时是否自动换 IP |
| `curl_timeout` | `6` | 单次探测超时（秒） |

## 常见问题

**为什么判定用 HTTPS 而不是 ping？**
国内链路上 `github.com` 的 ICMP 经常被整段丢弃，但网页其实能开。只按 ping 判定会误报，进而每次都白折腾。所以 ping 只做展示，判定以 TLS/HTTPS 是否真的能通为准（内部带 3 次重试，抵抗偶发 RST）。

**为什么每轮检测偶尔会看到"异常"但马上又恢复正常？**
GitHub 在国内链路本身抖动明显（同一 IP 连续探测会随机出现 `SSL connect error` / `recv failure`）。工具已经用 3 次重试兜底，仍失败才判定异常并换 IP。

**手机/电脑自带 DoH 怎么办？**
Chrome、Firefox、iOS/Android 打开"安全 DNS"时会绕过路由器解析，`/etc/hosts` 对它们无效。要么在设备上关掉安全 DNS，要么打开管理页里的 **强制局域网 DNS**（把 53 端口劫持回路由器）。注意：劫持只覆盖 53 端口的明文 DNS，设备用 DoH/DoT 仍然能绕过。

**还原会不会把我的 hosts 弄乱？**
不会。工具只碰自己的标记块，`gittools restore` 只是把这一段删掉，其余内容原样保留。原始 hosts 另有备份在 `/etc/gittools/hosts.orig`。

**会不会拖慢开机？**
不会。`/etc/init.d/gittools` 启动时只做 `prepare`（按已保存记录补回 hosts），真正的网络探测在后台守护进程里做。

**日志在哪？**
`/tmp/log/gittools.log`（自动轮转，上限约 256KB）。管理页底部能直接看。

## 安全说明

- `/cgi-bin/gittools` 会改 DNS 和防火墙，因此**所有接口都要求有效的 LuCI 会话 Cookie**（`sysauth*`），未登录一律 403。
- 需要临时免登录调试时：`touch /etc/gittools/noauth`（用完记得删）。
- 工具从不下载/执行远端脚本，只做 DoH 查询和 HTTPS 探测。
- 本仓库不含任何令牌或凭据。

## 目录结构

```
├── Makefile                                  # 两个包：gittools / luci-app-gittools
├── install.sh                                # 手工安装/卸载脚本
├── .github/workflows/build.yml               # 自动构建 ipk（23.05 / 24.10）
└── files/
    ├── etc/config/gittools                   # UCI 配置
    ├── etc/init.d/gittools                   # procd 服务
    ├── etc/uci-defaults/95-luci-app-gittools # 安装后初始化
    ├── usr/sbin/gittools                     # 核心逻辑（ash）
    ├── usr/share/luci/menu.d/luci-app-gittools.json
    └── www/
        ├── gittools/index.html               # 单页管理界面
        ├── cgi-bin/gittools                  # JSON API
        └── luci-static/resources/view/gittools/overview.js
```

## License

MIT
