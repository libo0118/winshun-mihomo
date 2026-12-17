# Win顺 Mihomo 自适应代理插件（`libo0118.mihomo`）

基于 **C++20 / Qt 6.12 QML** 与 **Mihomo Meta (`v1.19.35`)** 构建的 Win顺 原生自适应代理插件。内嵌 FlClash（Material 3 Expressive Bento）风格控制面板，能够感知当前物理网络与上游旁路由拓扑，在 **L1 / L2 / L3** 三级策略间自动切换，并与 **EasyTier 异地组网**安全共存不冲突。

## L1 / L2 / L3 三级智能自适应原理

插件通过 Windows `GetAdaptersAddresses` + `GetIpForwardTable2` 过滤虚拟网卡（`et_*` / `Mihomo` / `Wintun` 等），并经由物理网卡 `IP_UNICAST_IF` 定向探测预设旁路由锚点（默认预置 `192.168.10.252` 与 `192.168.6.252`）：

| 层级 | 网络场景 | 自适应行为 |
| :--- | :--- | :--- |
| **L1 透明旁路由待机** | 默认网关本身即为可达旁路由（或命中信任网关 MAC / Wi-Fi SSID 白名单） | 本机 Mihomo 停止并清理代理，流量由旁路由网关透明接管，零重复封装 |
| **L2 同网段旁路由接力** | 默认网关是主路由（如 `192.168.10.1`），但同物理子网直连可达旁路由（如 `192.168.10.252:7890`） | 默认推荐 **轻量 TUN 接力**（本机仅拉起轻量 TUN 将流量经内网转交旁路由，全进程/终端/Antigravity 无感代理）；亦可选 **纯系统代理** 或 **内网待机** |
| **L3 本机全量接管** | 手机热点、车间或外部网络，物理子网内无可用旁路由 | 自动读取当前激活订阅配置，合并安全 TUN / DNS / 放行规则后拉起本机 Mihomo 核心 |

> 支持三态手动覆写（**自动自适应** / **强制本机 TUN** / **强制待机**），并在网络变化时自动去抖重评与可选刷新 Windows DNS 缓存。

## EasyTier 双 TUN 共存与防冲突机制

- **防 EasyTier 绕回误判**：L2 判定严格要求 `sameSubnet && proxyReachable`。即使处于外网时可通过 EasyTier 隧道连通公司/家中旁路由端口，因物理子网不匹配也不会误判为 L2 局域网直连，确保准确进入 L3。
- **物理网卡定向探测**：所有旁路由端口与网关探测均绑定物理网卡 `ifIndex`（`IP_UNICAST_IF`），绕过虚拟 TUN 路由干扰。
- **自动路由与进程放行**：在 L2 接力与 L3 合并配置中内置 `excludeCidrs`（`10.66.66.0/24`、`10.88.88.0/24`、`10.89.89.0/24`、内网 RFC1918 网段）、`bypassProcesses`（`EasyTierPlugin.exe`、`easytier-core.exe`、`WinShun*.exe`）及 `fake-ip-filter`（`*.lan`、`*.local`、`*.siasunagv.cn` 等）。

## FlClash 风格界面特性

- **仪表盘（Bento 布局）**：状态 Hero 卡片与花瓣波浪启停按钮、实时上传/下载平滑面积曲线图、Rule/Global/Direct 三段式模式条、系统代理与 TUN 快捷开关、内网 IP、波浪订阅流量进度条、服务连通性（Antigravity/GitHub/旁路由）与双进程内存占用卡。
- **代理节点**：横向分组选项卡、一键组测速、响应式延迟色块卡片网格与单节点测速。
- **配置订阅**：远程订阅拉取（自动解析 `Subscription-Userinfo` 用量与到期时间）、本地 YAML 导入、模板新建与内嵌编辑器。
- **智能自适应与实时连接**：L1 → L2 → L3 可视化链路状态卡、锚点与信任 MAC/SSID 管理、连接筛选/断开及实时核心日志流。

## 关键字与快捷操作

在 Win顺 搜索框中输入 `px`、`mihomo`、`proxy`、`clash`、`代理` 或 `科学上网` 加空格：

- **留空**：展示当前 L1/L2/L3 自适应状态、快速切换出站模式（Rule / Global / Direct）、覆写策略、刷新 DNS 缓存及打开控制面板。
- **输入筛选词**：如 `px rule`、`px tun`、`px 待机` 或节点名关键词，即时过滤匹配操作或代理节点。
- **快捷键**：
  - `Enter`：执行当前选中操作或切换节点
  - `Shift+Enter`：打开独立 QML 控制面板

## 权限与运行契约

本插件运行在 `"sandbox": "normal"` 模式下，申请权限如下：

1. **`ui` / `system:settings`**：呈现独立 QML 控制面板，读写系统代理设置并同步宿主 `appearance` 明暗/圆角主题。
2. **`elevated`**：创建 Windows Wintun 虚拟网卡与系统路由表（仅待机或系统代理模式无需 TUN）。
3. **`processes`**：通过 Windows Job Object 托管 `mihomo.exe` 子进程，插件退出时自动清理绝不残留孤儿进程。
4. **`network` / `network:listen` / `notifications`**：本地控制器通信、订阅下载、物理网卡探测及状态通知。
5. **共享 Qt 6.12 契约**：声明 `"qt": "host"` 与 `"qtVersion": "6.12.0"`，`.wsplugin` 安装包仅含 `MihomoPlugin.exe`、`mihomo.exe`、`wintun.dll` 及清单文档（共 8 个顶层文件），不包含任何 `Qt6*.dll`、`qt.conf`、`platforms/` 或外部 `qml/` 文件。最低兼容 Win顺版本：`0.25.0`。

## CI 构建与本地安装

`.github/workflows/build.yml` 在 `windows-2022` 上自动执行清单校验、Qt 6.12.0 SDK 安装、`mihomo.exe` / `wintun.dll` 拉取校验、MSVC Release 编译与 `mihomo_tests.exe` 单元测试、真实 JSON-RPC + QML `offscreen` 端到端测试及纯净 `.wsplugin` 打包。

本地安装已构建的插件包：

```powershell
ws plugin install .\dist\libo0118.mihomo-0.1.0.wsplugin
ws plugin enable libo0118.mihomo
```

## 开源协议

基于 **MIT License** 开源，详见 [LICENSE](LICENSE)。
