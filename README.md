# losfer-wrt-gittools

> OpenWrt / ImmortalWrt 的 **GitHub 访问异常处理工具**：一个单页管理界面 + 一个定时守护进程。
> 用 DoH 找到 GitHub 的真实 IP，验证后写进 `/etc/hosts`，让路由器和所有连它 WiFi 的设备都能正常访问 GitHub。

```
DoH 取真实 IP  →  TLS 证书校验 + 握手测速优选  →  写 /etc/hosts 托管块  →  reload dnsmasq
```

## 特性

- **单页管理界面**：一个自包含 HTML（内联 CSS/JS、零外部依赖），挂在 LuCI 菜单「服务 → Git 工具」。
- **定时检测**：procd 守护进程，默认 **1 小时**；页面可改 15 分钟 ~ 7 天，改完下一轮立即生效。
- **三重判定**：`ping`（ICMP，仅参考）+ `HTTPS/TLS`（主要依据，内置 3 次重试抗抖动）+ `curl` 打你的 GitHub 主页做终检。
- **多源 DoH**：阿里 / 腾讯 / Google / Cloudflare / DoH.pub，直接打 IP，不依赖本机 DNS；按来源阶梯式尝试。
- **IP 优选**：候选 IP 逐个做真实 TLS 握手，**证书必须通过 GitHub 校验**，污染的 IP 直接丢弃；取握手最快者。
- **自愈**：任一域名判定异常 → 强制重新优选 → 写回 hosts → 复检；新候选全失败时**保留旧记录**，绝不把还能用的条目删掉。
- **兜底 IP 池**：DoH 全挂时用内置种子池（GitHub / Fastly 网段）继续尝试。
- **幂等写入**：只动 `# BEGIN losfer-gittools` ~ `# END losfer-gittools` 之间，重复执行不重写、无变化不 reload。
- **一键还原**：删掉托管块即恢复原 hosts（IP 记录保留，可一键重写）。
- **可选 DNS 强劫持**：独立 nft 表把局域网 53 端口重定向回路由器，防止设备自带 DNS 绕过；带语法预检 + 自检 + 自动回滚。
- **鉴权走 LuCI**：页面与 API 都在 `/cgi-bin/luci/...` 下，复用 LuCI 登录态与 ACL，没有自造鉴权。
- **纯 shell 实现**：busybox ash，核心逻辑无 Lua/Python 依赖（Lua 仅用于 LuCI 路由）。

## 工作原理

1. **取 IP**：向 DoH 服务器（用 IP 直连，绕开本机 DNS）查询各 GitHub 域名的 A 记录。
2. **验 IP**：对每个候选执行
   `curl --resolve <域名>:443:<IP> https://<域名>/`，
   TLS 必须通过该域名的证书校验 → 假 IP / 被劫持 IP 无法通过；同时测握手耗时。
3. **选 IP**：取握手最快的通过者，写入 `/etc/gittools/state.conf`。
4. **写 hosts**：重写 `/etc/hosts` 托管块 → `reload dnsmasq` → 局域网内所有走这台路由器的设备立刻跟随。
5. **循环**：每 `interval` 秒重跑；异常即换 IP 并复检。

## 安装

### 方式一：ipk（推荐，已实机 opkg 验证）

从 [Release](../../releases) 或 Actions 产物下载 ipk：

```sh
scp gittools_*.ipk luci-app-gittools_*.ipk root@192.168.1.1:/tmp/
ssh root@192.168.1.1
opkg install /tmp/gittools_*.ipk /tmp/luci-app-gittools_*.ipk
```

自己打 ipk（无需 SDK，几秒出包）：

```sh
./build-ipk.sh          # OpenWrt 24.10+（opkg 2024+，tar.gz 格式，已实测）
./build-ipk.sh --ar     # 23.05 及更早的 ar 格式（未实机验证，谨慎使用）
```

### 方式二：手工安装（免编译，已验证）

```sh
scp -r losfer-wrt-gittools root@192.168.1.1:/tmp/
ssh root@192.168.1.1 'sh /tmp/losfer-wrt-gittools/install.sh'
```

卸载：`sh /tmp/losfer-wrt-gittools/install.sh uninstall`

### 方式三：用 OpenWrt SDK 编译（可选）

```sh
# 以 24.10.4 x86_64 SDK 为例（产物是 all 架构，任何平台都能装）
BASE=https://downloads.openwrt.org/releases/24.10.4/targets/x86/64/
wget $BASE$(curl -s $BASE | grep -oE 'openwrt-sdk-[^"]*Linux-x86_64\.tar\.zst' | head -1)
tar -xf openwrt-sdk-*.tar.zst && cd openwrt-sdk-*

echo "src-link gittools $(pwd)/../losfer-wrt-gittools" >> feeds.conf.default
./scripts/feeds update -a && ./scripts/feeds install gittools luci-app-gittools
make defconfig
make package/gittools/compile V=s
make package/luci-app-gittools/compile V=s
ls bin/packages/*/gittools/*.ipk
```

依赖：`curl`、`ca-bundle`、`dnsmasq`；LuCI 端需要 `luci-base` + `luci-compat` + `luci-lua-runtime`。

## 使用

- 管理页：LuCI → **服务 → Git 工具**
  直链：`http://192.168.1.1/cgi-bin/luci/admin/services/gittools`（需已登录 LuCI）
- 首次安装会自检一轮并写入 hosts。

### 命令行

| 命令 | 作用 |
| --- | --- |
| `gittools check` | 立即检测（异常时按 `auto_repair` 自动修复） |
| `gittools repair [域名]` | 强制重新解析并写入最优 IP |
| `gittools apply` | 用已有记录重写 hosts 并 reload dnsmasq |
| `gittools restore` | 删除托管块，恢复原始 hosts（保留 IP 记录） |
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
| `domains` | 6 个 GitHub 域名 | 空格分隔 |
| `sources` | `ali tencent google` | DoH 来源：`ali` / `tencent` / `google` / `cf` / `dohpub` |
| `hijack` | `0` | 强制局域网 DNS 走路由器（独立 nft 表） |
| `icmp_check` | `1` | 是否 ping（仅展示） |
| `auto_repair` | `1` | 异常时自动换 IP |
| `curl_timeout` | `6` | 单次探测超时（秒） |

## 打包格式说明

- **24.10 / ImmortalWrt 24.10 的 opkg 只接受 tar.gz 格式 ipk**：外层是 gzip 的 tar，成员为
  `./debian-binary`、`./control.tar.gz`、`./data.tar.gz`。用传统 `ar` 打包会被判
  `Malformed package file`（本项目实测踩过，`build-ipk.sh` 默认用这个格式）。
- 23.05 及更早的 opkg 使用传统 ar 归档；如需请用 `./build-ipk.sh --ar`（未在 23.05 实机验证）。

## 实测环境与结果

在 **ImmortalWrt 24.10.4 / ramips-mt7621 (mipsel_24kc) / fw4 / dnsmasq-full 2.90 / curl 8.22** 上验证：

| 场景 | 结果 |
| --- | --- |
| 首次检测（6 域名） | 约 15s 完成，6/6 优选成功并写入 hosts |
| 定时检测（无变化） | 约 4s，跳过 hosts 重写与 dnsmasq reload |
| 固定 IP 被墙后 | 自动判定异常 → 换 IP → 复检通过（自愈成功） |
| 局域网 DNS 跟随 | 客户端 `nslookup github.com <任意 DNS>` 均得到托管 IP |
| DNS 强劫持 | 独立 nft 表生效，设备查 `8.8.8.8` 被拉回路由器；关闭后规则清零 |
| 未登录访问 | 页面/API 均被 LuCI 拦截（403 / 跳登录） |
| ipk 安装 | `opkg install` 两个包均成功，服务自动启用，用户配置与 hosts 托管块保留 |

## 常见问题

**为什么判定用 HTTPS 而不是 ping？**
国内链路上 `github.com` 的 ICMP 常被整段丢弃，但网页能开。只按 ping 判定会误报并白折腾。ping 仅展示，判定以 TLS/HTTPS 是否真的能通为准（3 次重试抗 RST 抖动）。

**为什么状态显示「部分异常」而不是「异常」？**
`raw.githubusercontent.com`、`objects.githubusercontent.com` 这类 Fastly 域名在部分线路是 **IP/SNI 级封锁**，换任何 IP 都连不上——这属于代理才能解决的问题，改 hosts 无解。工具会一直重试，但会把状态标为「部分异常」，不会假装全好。

**手机/电脑自带 DoH 怎么办？**
Chrome、Firefox、iOS/Android 开启「安全 DNS」后会绕过路由器解析，`/etc/hosts` 对它们无效。要么关掉设备的安全 DNS，要么打开管理页的 **强制局域网 DNS**（53 端口劫持）。注意 DoH/DoT 仍可绕过。

**还原会不会弄乱我的 hosts？**
不会。只删除自己的标记块，其余原样保留，原文件另备份在 `/etc/gittools/hosts.orig`。

**会不会拖慢开机？**
不会。服务启动只做 `prepare`（按已保存记录补回 hosts），探测在后台守护进程里做。

**日志在哪？**
`/tmp/log/gittools.log`，自动轮转（上限约 256KB），管理页底部可直接看。

## 安全说明

- 页面与 API 都挂在 `/cgi-bin/luci/...`，直接复用 LuCI 的登录态与 ACL；未登录访问会被拦截。
- 不下载、不执行任何远端脚本，只做 DoH 查询与 HTTPS 探测。
- DNS 劫持使用独立的 `table inet gittools`，加载前 `nft -c` 语法预检，失败自动回滚，不会破坏 fw4 自己的规则。
- 本仓库不含任何令牌或凭据。

## 目录结构

```
├── Makefile                                   # 两个包：gittools / luci-app-gittools
├── install.sh                                 # 手工安装 / 卸载
├── .github/workflows/build.yml                # 自动构建 ipk（23.05 / 24.10）
└── files/
    ├── etc/config/gittools                    # UCI 配置
    ├── etc/init.d/gittools                    # procd 服务
    ├── etc/uci-defaults/95-luci-app-gittools  # 安装后初始化
    ├── etc/hotplug.d/iface/95-gittools        # 接口 up 后补回劫持规则
    ├── usr/sbin/gittools                      # 核心逻辑（ash）
    ├── usr/lib/lua/luci/controller/gittools.lua  # LuCI 路由 + JSON API
    └── www/gittools/index.html                # 单页管理界面
```

## License

MIT
