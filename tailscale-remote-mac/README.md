# Tailscale + macOS Screen Sharing

这套文件面向两台 macOS 12+ 的 Mac。

- 当前这台电脑是主控机，运行 `ROLE=controller`
- 另一台电脑是被控机，运行 `ROLE=controlled`

## 先说结论

Tailscale 可以把两台 Mac 放进同一个虚拟局域网，然后用被控机的 Tailscale IP 或 MagicDNS 名称发起 macOS 屏幕共享。

但有一个必须明确的边界：

- Tailscale 官方文档明确说明，macOS 上它和其他 VPN 并存通常需要 workaround，常见冲突点是第三方 VPN 的防火墙、On Demand、以及 `100.64.0.0/10` 地址冲突。
- Apple 官方文档明确说明，从 macOS 12.1 开始，`kickstart` 不能单独把 Screen Sharing 完整开启到“可控制”状态。

所以本方案能做到：

- Tailscale 安装、升级、入网自动化
- 主控机通过 Tailscale IP 直接发起屏幕共享
- 为被控机提供自动化预配置和完整排障

但仍保留一个必须手动确认的动作：

- 在被控机的 `System Settings > General > Sharing` 中打开 `Remote Management` 或 `Screen Sharing`

## 使用前准备

1. 在 Tailscale 管理台生成两个 auth key，建议都用 one-off key。
2. 如果你的 tailnet 开启了 device approval，建议给被控机使用 `pre-approved` key。
3. 如果长期挂 VPN 的是被控机，优先在那个 VPN 客户端里开启 split tunnel，把下面网段排除出去：
   - `100.64.0.0/10`
   - `fd7a:115c:a1e0::/48`
4. 在任何一侧都不要同时让多个 VPN 应用打开 `On Demand`。

## 主控机执行

```bash
cd /Users/zhangkaixiong/Documents/codex/tailscale-remote-mac
chmod +x ./*.sh
ROLE=controller TAILSCALE_HOSTNAME=mac-controller ./install_and_join_tailnet.sh
```

脚本会提示输入这台主控机的 auth key。

## 被控机执行

```bash
cd /Users/zhangkaixiong/Documents/codex/tailscale-remote-mac
chmod +x ./*.sh
ROLE=controlled TAILSCALE_HOSTNAME=mac-controlled ./install_and_join_tailnet.sh
./prepare_controlled_mac_screen_sharing.sh
```

之后在被控机完成最后一步手动确认：

1. `System Settings > General > Sharing`
2. 打开 `Remote Management` 或 `Screen Sharing`
3. 把允许控制的 macOS 用户加入访问列表

## 发起连接

先在主控机确认被控机的 Tailscale 地址：

```bash
/Applications/Tailscale.app/Contents/MacOS/Tailscale status
```

然后直接发起屏幕共享：

```bash
./connect_to_controlled_mac.sh 100.x.y.z
```

也可以直接用 MagicDNS 名称：

```bash
./connect_to_controlled_mac.sh mac-controlled
```

## 推荐的 VPN 兼容策略

如果你要实现“不受原 VPN 干扰”的稳定远控，优先级如下：

1. 最优方案：长期挂 VPN 的那台 Mac 在该 VPN 客户端启用 split tunnel，放行 Tailscale 地址段。
2. 次优方案：关闭第三方 VPN 的 kill switch / firewall lock / block local network 之类功能。
3. 避免方案：不要让 Tailscale 使用 exit node，因为官方说明 exit node 模式下只能保留一套更传统的全流量 VPN 路由思路，更容易和其他 VPN 冲突。

## 高频问题排查

### 1. 安装成功但 Tailscale 连不上

检查：

```bash
/Applications/Tailscale.app/Contents/MacOS/Tailscale status
systemextensionsctl list | grep -i tailscale || true
```

如果有系统扩展或 VPN 配置批准弹窗，先在系统设置里批准。

### 2. 连上 tailnet 了，但 `tailscale ping` 不通

主控机执行：

```bash
/Applications/Tailscale.app/Contents/MacOS/Tailscale ping <被控机IP或名字>
```

如果失败，优先排查：

- 被控机是否还在线
- 第三方 VPN 是否启用了 kill switch 或强制防火墙
- 第三方 VPN 是否占用了 `100.64.0.0/10`
- 任一侧是否开启了 VPN On Demand，导致另一个 VPN 被自动踢下线

### 3. `tailscale ping` 通，但屏幕共享不通

在被控机执行：

```bash
sudo lsof -nP -iTCP:5900 -sTCP:LISTEN
```

如果没有监听：

- 说明 `Remote Management` / `Screen Sharing` 没有真正启用
- 回到系统设置里重新勾选一次

如果有监听但仍打不开：

- 检查被控机共享设置里允许访问的用户
- 检查是否开启了 Shields Up
- 检查第三方安全软件是否拦截 `ARDAgent` 或 `screensharingd`

### 4. 长期挂 VPN 后，Tailscale 时好时坏

优先做这几件事：

1. 在第三方 VPN 里配置 split tunnel，排除 Tailscale 网段
2. 关闭 Tailscale 和第三方 VPN 任一方的 `On Demand`
3. 不要在这两台 Mac 上启用 Tailscale exit node
4. 保持两台 Mac 都使用 Tailscale stable 版本

### 5. 被控机可以观察但不能控制

这是 Apple 的已知行为边界。

- `kickstart` 在较新的 macOS 上只能做到部分启用
- 真正的控制权限要在系统共享设置中再次确认

## 官方依据

- Tailscale macOS 安装文档：推荐使用 standalone variant  
  <https://tailscale.com/docs/install/mac>
- Tailscale 关于和其他 VPN 并存的 FAQ  
  <https://tailscale.com/docs/reference/faq/other-vpns>
- Tailscale VPN On Demand 文档  
  <https://tailscale.com/docs/features/client/ios-vpn-on-demand>
- Tailscale auth key 文档  
  <https://tailscale.com/docs/features/access-control/auth-keys>
- Apple Remote Desktop 文档，说明 macOS 12.1+ 不能仅靠 kickstart 完整开启 Screen Sharing 控制  
  <https://support.apple.com/guide/remote-desktop/enable-remote-management-apd8b1c65bd/mac>
