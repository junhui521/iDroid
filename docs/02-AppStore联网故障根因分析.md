# App Store / 联网故障根因分析文档

## 1. 复现分类

### 场景 A：全部应用断网

- Safari、第三方 App、App Store 均无法联网。
- 优先检查：en0 接口、Android 活动网络、DNS resolver、本地 53 端口、seccomp/socket 转发、来宾路由。

### 场景 B：仅 App Store 断网

- Safari 可打开网页，第三方 App 可联网，但 App Store 转圈、登录失败、下载失败。
- 优先检查：Apple 账号服务专属域名、TLS 证书链、Network.framework/XPC、来宾时间、账号会话、App Store 所依赖的 system service 状态。

## 2. 现有日志特征

上游 `network_check.h` 只检查：

1. `en0` 是否有 IPv4 地址；
2. `getaddrinfo("example.com.")` 是否解析成功；
3. `https://example.com/` HEAD 请求是否到达 HTTP/TLS 阶段。

错误码：

| 字符 | 含义 |
| --- | --- |
| `+` | 阶段成功 |
| `-` | 阶段失败 |
| `H` | HTTP 状态非 2xx/3xx |
| `S` | TLS 安全连接失败 |
| `T` | 超时 |
| `D` | DNS 解析失败，HTTPS 阶段继续等待 |

局限：该检查不能证明 App Store 或 Apple 账号服务可用。需要补 App Store 阶段探针与域名分组日志。

## 3. 根因假设与源码落点

| 根因类别 | 可能表现 | 源码落点 | 处理方式 |
| --- | --- | --- | --- |
| en0 未就绪 | 网络检查第一阶段 `-`，来宾看不到接口 | `guest/dns/idroid-dns.c`、`kernel/bsd_if.cpp`、网络链路 | 核对 Android 网络是否发布到来宾接口；记录接口地址/路由。 |
| DNS 超时或解析失败 | `example.com` 解析 `-`/`D`/`T`；App Store 域名同样失败 | `guest/dns/idroid-dns.c`、`kernel/bsd_net.cpp` | 记录查询名、类型、耗时、错误码；并发处理慢查询；不伪造地址。 |
| TCP 连接异常 | DNS 成功但连接超时/拒绝 | `kernel/bsd_net.cpp`、socket 转发链路 | 记录目标地址、端口、connect 耗时、错误码；区分不可路由与本地拦截。 |
| TLS 证书链异常 | TLS `S`；Safari 同样失败 | 来宾 TLS 栈、证书安装、时间同步 | 核对系统时间、CA 链；不关闭证书校验。 |
| App Store 专属服务异常 | 普通网页正常，App Store 登录/下载卡住 | Apple 账号 XPC、Network.framework、账号会话 | 抓来宾进程名、目标域名、阶段、TLS 错误；补齐缺失 trap/XPC 路径。 |
| seccomp/系统调用拦截 | 特定 socket/ioctl/epoll 调用被拦截 | `kernel/` seccomp 与系统调用表 | 保留拦截日志；按真实 syscall 补映射，不靠放宽全部过滤。 |

## 4. 建议诊断补点

1. 每个 DNS 查询记录：域名、类型、Android resolver 返回地址、错误码、耗时。
2. 每个 TCP 连接记录：地址、端口、connect 结果、耗时。
3. TLS 错误记录：阶段（握手/证书/主机名/会话）、NSError 域、错误码、是否系统时间异常。
4. App Store 分组探针：区分连接 App Store 页面、账号登录、购买/下载三个阶段。
5. 保留原始日志；不记录账号密码、Cookie、令牌、密钥。

## 5. 专项链路定位

### 5.1 socket 转发

- 检查来宾 `socket()`/`connect()`/`bind()`/`getsockname()`/`shutdown()`/`close()` 是否在 `kernel/bsd_net.cpp` 及对应 socket trap 中被正确转发到 Linux fd。
- 记录 socket 类型、协议、地址族、目标端口、非阻塞标志、错误码与耗时。
- 复现顺序：先普通网页，再 App Store；若普通网页 TCP 也失败，优先查 socket 转发与路由；若仅 App Store 失败，优先查账号服务/XPC/TLS。

### 5.2 seccomp / 系统调用拦截

- 核对来宾网络线程允许的 syscall：`socket`、`connect`、`bind`、`listen`、`epoll`、`poll`、`sendto`、`recvfrom`、`getsockopt`、`setsockopt`、`ioctl`、`close`。
- 若日志出现 SIGSYS、EPERM 或目标 fd 被拒绝，记录被拦截 syscall、参数摘要与进程线程名。
- 修复原则：只补真实需要的 trap/参数映射，不放宽成全部网络调用放行。

### 5.3 证书链路与系统时间

- TLS 失败分为：TCP 通但握手失败、证书链校验失败、主机名不匹配、会话恢复失败、系统时间导致证书未生效/过期。
- 工程中不关闭证书校验；不伪造系统时间。诊断时记录来宾时间、Android 时间、证书校验阶段和错误码。
- 若 Safari 与 App Store 同时出现 TLS 错误，优先检查 CA/时间/来宾证书存储；若仅 App Store 失败，优先检查账号服务连接与会话 XPC。

### 5.4 IPv6 / SVCB / HTTPS 查询

- 现有 DNS 兼容策略：无 IPv6 出口时对 AAAA、SVCB、HTTPS 查询返回空 NOERROR，不伪造 IPv6 地址。
- 需避免把“空 AAAA”误判为“网络不可用”；客户端应继续使用 A 记录。
- 诊断记录查询类型、响应码、返回记录数、耗时；若客户端只尝试 IPv6 或优先 HTTPS/SVCB 异常分支，再记录对应行为。

### 5.5 代理生效逻辑

- 检查来宾读取的 HTTP/HTTPS 代理是否来自 Android/Wi-Fi 代理配置；代理地址、端口、认证状态需在日志中脱敏。
- 普通网页走代理但 App Store 不走，可能是 App Store 使用系统专属连接路径；若普通网页与 App Store 均绕过代理，优先查代理配置发布与 Network.framework 读取。
- 代理认证信息、账号密码不得写入日志。

### 5.6 全局断网与仅 App Store 异常对照表

| 观察项 | 全局断网倾向 | 仅 App Store 异常倾向 |
| --- | --- | --- |
| Safari/第三方 App | 同样失败 | 可正常联网 |
| DNS 阶段 | 多域名解析失败 | App Store 域名可能解析成功 |
| TCP 阶段 | 多目标连接失败/超时 | 普通目标成功，Apple 账号/商店服务卡住 |
| TLS 阶段 | 多站点证书/握手错误 | 商店或账号服务阶段报错 |
| 代理 | 代理未发布或 socket 绕过 | 代理对普通 App 生效，商店路径未走代理 |
| 源码定位 | en0、路由、DNS、socket 转发、seccomp | 账号 XPC、Network.framework、会话服务、证书/时间、商店服务路由 |

## 6. 回归验证用例

## 7. 回归验证用例

| 用例 | 步骤 | 通过标准 |
| --- | --- | --- |
| Safari 基础联网 | 打开 `https://example.com/` | DNS/TCP/TLS 成功，页面可显示。 |
| 第三方 App 联网 | 打开一个非加密常见 App 或网页 | 不因 DNS/TLS 补丁破坏原有联网。 |
| App Store 页面 | 进入 App Store 浏览页面 | 页面不永久转圈；失败阶段明确。 |
| App Store 登录 | 进入账号登录流程 | 能区分网络失败、TLS 失败、账号服务失败。 |
| DNS 兼容性 | 触发 AAAA/SVCB/HTTPS 查询 | 无 IPv6 时返回空 NOERROR，不伪造地址。 |
| 切网 | Wi-Fi 与移动数据切换后重启来宾 | 网络重新发布，无长期死锁。 |

## 6. 不可绕过边界

- 不绕过 Apple 账号验证、设备信任、Secure Enclave、DRM。
- 不关闭 HTTPS 证书校验。
- 不把未加密 IPA 的安装问题与 App Store 下载问题混为一谈。
