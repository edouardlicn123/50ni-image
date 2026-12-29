# 抓包与实机验证操作手册（B6）

> 目标：一次坐定，完成 **B1**（固件版本）、**B3**（3 组抓包）以及 **B2**（4 项实机验证中可由抓包/界面回答的部分）。
> 预计 30–40 分钟；全程不需要写代码，只需按顺序执行命令与相机/手机操作。
> 完成后把结论回填到 `devdocs/PROGRESS.md` 与 `docs/A7C_CAPABILITY.md`（见 §8），并把生成的 fixture 入库存档。

---

## 1. 准备清单

| 项 | 要求 |
|---|---|
| 相机 | ILCE-7C（A7C），电量 ≥ 50%，卡内可读写（放 1–2 张测试照片/短视频更好） |
| 手机 | 已装官方 App（Imaging Edge Mobile），能正常连接相机；**关闭移动数据** |
| 笔记本 | Linux，有 Wi-Fi 网卡（能开热点）；已装 `tcpdump`（`which tcpdump`）；磁盘剩余 ≥ 1 GB |
| 仓库 | 在 `50ni-image` 根目录执行命令；确认 `captures/` 已被忽略：`git check-ignore captures/raw/x.pcapng` 应输出路径 |

先记下固件版本（**B1**）：相机菜单 → 设置 → 版本（各语言菜单文字略有差异），把版本号写进 `docs/A7C_CAPABILITY.md` §1 来源行与 `devdocs/PROGRESS.md` §3 B1。

> 说明：以下相机菜单路径以简体中文固件为例，英文固件对应 `Network → Smartphone Con.`、`Wi-Fi Settings → Access Point Set.` 等，以机身实际为准。

## 2. 组网（推荐：笔记本开热点）

抓包的关键是让**相机与手机经过笔记本的网卡**。推荐让笔记本当 AP，相机与手机都连它：

```bash
# 在笔记本上开 2.4GHz 热点（SSID/密码可自定）
nmcli device wifi hotspot ifname <wlan-iface> con-name 50ni-capture \
    ssid 50ni-capture password 50ni-capture-2026 band bg channel 6

# 确认热点已起来，并记下笔记本热点接口的 IP（一般为 10.42.0.1）
nmcli -f NAME,TYPE,DEVICE connection show --active
ip -4 addr show <wlan-iface>
```

1. **相机加入热点**：MENU → 网络 → Wi-Fi 设置 → 访问点连接 → 选择 `50ni-capture` → 输入密码。  
   连接成功后记下相机拿到的 IP（在笔记本上看邻居表）：
   ```bash
   ip neigh show dev <wlan-iface>
   # 复制 hotspot DHCP 租约也可：cat /var/lib/NetworkManager/dnsmasq-*.leases 2>/dev/null
   ```
   记为 `<cam-ip>`（后续命令替换它）。
2. **手机加入热点**：Wi-Fi 连 `50ni-capture`，**关闭移动数据**（避免 App 走蜂窝绕过抓包）。
3. **相机进入智能控制**：MENU → 网络 → 使用智能手机控制 → 开 / 连接（等待配对）。
4. **验证连通性**：手机先不要开 App；在笔记本 `ping <cam-ip>` 或 `ip neigh show dev <wlan-iface>` 确认相机在线。若相机和手机互相不可达，通常是热点开启了客户端隔离——改用 `hostapd` 或家用路由器（笔记本经有线/镜像端口抓包）。

**备选组网**：

- **方案 B（相机自建 AP，手机直连相机）**：相机做 AP 时笔记本无法监听到加密空口流量，**不可用**。
- **方案 C（PC Remote 模式）**：需要时可用同样的热点方式抓，但产物单独命名 `0x_pcremote.pcapng`，不要与智能控制的三组混淆。
- **方案 D（USB 直连）**：USB MTP 不走 TCP，本手册不覆盖。

## 3. 抓包前检查

```bash
mkdir -p captures/raw captures/redacted
git check-ignore -v captures/raw/          # 应显示 .gitignore 命中 captures/
tcpdump -D | head -5                       # 确认网卡名（如 wlan0）
df -h . | tail -1                          # 确认有空间
```

- 三段抓包**各开一个终端**，命令结构一致，只有输出文件名不同：

```bash
sudo tcpdump -i <wlan-iface> -s 0 -nn -w captures/raw/01_handshake.pcapng 'host <cam-ip>'
```

> `host <cam-ip>` 只抓相机与手机/笔记本之间的流量（含 PTP/IP 15740、HTTP 64321）。抓到后 `Ctrl-C` 停止；终端会显示抓到多少包，非 0 才继续。

## 4. 三段抓包

### 4.1 `01_handshake.pcapng` —— 握手全序列（含配对观察）

1. 手机先**彻底关闭官方 App**（上滑杀掉），并忘记相机 Wi-Fi 重连一次。
2. 笔记本启动抓包：

   ```bash
   sudo tcpdump -i <wlan-iface> -s 0 -nn -w captures/raw/01_handshake.pcapng 'host <cam-ip>'
   ```

3. 相机处于「使用智能手机控制 → 开」等待连接状态；手机上打开官方 App → 添加/连接相机 → 选 `ILCE-7C`。
4. 观察并记录：相机屏幕是否弹出「允许/确认」提示？App 首次连接是否要输入相机屏幕上的确认码？等待取景画面出现。
5. 取景稳定 3 秒后，`Ctrl-C` 停抓包。
6. 检查文件非空：`tcpdump -nn -r captures/raw/01_handshake.pcapng 2>/dev/null | head -5`

> 若 App 之前已配对过、想观察「首次配对」：先在相机菜单删除该手机的配对信息/重置网络设置，再在手机系统设置里清除 App 数据后重试；**这会清掉旧配对**，确认可以接受再做。

### 4.2 `02_shoot.pcapng` —— 拍照 + 录像

1. 保持 App 已连接、取景可见；启动抓包：

   ```bash
   sudo tcpdump -i <wlan-iface> -s 0 -nn -w captures/raw/02_shoot.pcapng 'host <cam-ip>'
   ```

2. 手机 App 取景页：等 2 秒 → 按一次快门拍照 → 等 3 秒（让 PostView/属性刷新完成）。
3. 切到录像模式 → 开始录像 → 录 10 秒 → 停止录像 → 等 3 秒。
4. 再拍一张静帧（可选，用于对照），等 2 秒。
5. `Ctrl-C` 停抓包，检查非空。
6. 记录：当时的拍摄模式（M/A/S/P）、拍照/录像是否成功、相机屏幕显示是否与 App 一致。

### 4.3 `03_download.pcapng` —— 卡内浏览与下载

1. 确认卡内有：至少 1 张 JPEG（最好也有一张 ARW）与 1 段短视频（≥3 秒）。可先拍了再抓。
2. 启动抓包：

   ```bash
   sudo tcpdump -i <wlan-iface> -s 0 -nn -w captures/raw/03_download.pcapng 'host <cam-ip>'
   ```

3. 手机 App 进入「照片浏览/图库」：
   - 观察并记录：能否看到卡内列表？缩略图是否加载？能否按 照片/视频 过滤？能否看到 RAW 文件（或只显示 JPEG）？
   - 等列表稳定后，下载 1 张 JPEG（等下载完成）；
   - 若列表里有视频，再下载 1 段短视频（等完成）；
   - 若有 ARW，尝试下载一张并记录是否成功（或 App 是否把它转成 JPEG）。
4. 返回取景页等 2 秒，`Ctrl-C` 停抓包，检查非空。

> 三段抓完，`ls -lh captures/raw/` 应看到 3 个 `.pcapng` 文件。

## 5. 抓完处理：脱敏 → fixture

在仓库根目录执行（三个文件重复三次，下面以 `01_handshake` 为例）：

```bash
# 1) 脱敏（输出仍是 pcap，仅本地转换用，不入库）
python3 tools/redact.py captures/raw/01_handshake.pcapng \
    -o captures/redacted/01_handshake.redacted.pcap

# 2) 转 JSONL fixture（残留校验不通过会拒绝写出）
python3 tools/pcap2fixture.py captures/redacted/01_handshake.redacted.pcap \
    --name 01_handshake \
    -o packages/protocol_replay/test/fixtures/01_handshake.jsonl
```

对 `02_shoot`、`03_download` 重复以上两条命令（替换文件名）。检查：

```bash
wc -l packages/protocol_replay/test/fixtures/0*.jsonl
git status --short          # 应只出现 3 个新 fixture，不出现 captures/ 下任何文件
```

- 若 `redact.py` 报残留或退出码 2：按提示用 `--mask-literal <序列号/其它>` 补掩码；把 `redact.py` 的输出摘要（`guid=… mac=…` 计数）贴进 `PROGRESS.md` §7。
- 若 `pcap2fixture.py` 报 `Data` 截断导致无法回放：加 `--max-data-bytes 0` 重新生成（文件会变大；仅对需要完整数据回放的 fixture 使用）。
- 脱敏后的 pcap 仍不要提交（`git status` 确认）。

## 6. 回填固件与抓包结果

| 步骤 | 写到哪里 | 写成什么 |
|---|---|---|
| B1 固件版本 | `docs/A7C_CAPABILITY.md` §1 来源行；`devdocs/PROGRESS.md` §3 B1 | 「用户本机：ILCE-7C 固件 x.xx（YYYY-MM-DD 实机）」 |
| B3 抓包 | `devdocs/PROGRESS.md` §2.1 M0-2 / M0-3、§7 末尾 | 3 个 fixture 已入库；各 fixture 的包数与脱敏摘要 |
| B2 结论 | `docs/A7C_CAPABILITY.md` §5；`devdocs/PROGRESS.md` §2.1 M0-1、§3 B2 | 见 §7 每项的「记录格式」 |

## 7. 4 项实机验证（B2）怎么做、记什么

### 7.1 配对入口（决定 R1 走向）

- **做什么**：在相机已删除该手机配对信息 / App 已清数据的条件下，用官方 App 重新连接一次相机（对应 `01_handshake` 抓包）。
- **观察**：
  - 相机屏幕是否有「允许/拒绝」「确认连接」或确认码提示？出现在哪一步（App 扫描到相机后？连接 Wi-Fi 后？）？
  - App 界面是否提示「首次连接需要确认」？
  - 连接成功还是失败（失败时相机/手机各显示什么）？
- **记录格式**：`固件 x.xx｜相机菜单：网络→使用智能手机控制→…｜弹窗：有/无（内容：…）｜是否需要 PIN：是/否｜结果：成功/失败｜备注`。
- **抓包辅助**：在 Wireshark 打开 `captures/raw/01_handshake.pcapng`，过滤 `tcp.port == 15740`，看首个包是 `InitCommandAck (type=2)` 还是 `InitFail (type=5)`（`reason` 值记下来）。若被拒，记下 `reason`。
- **注意**：用随机 GUID 主动发 `InitCommandRequest` 的验证需要发包客户端（M1 探测屏）；本阶段先记录官方 App 的配对交互与结果，把「随机 GUID 是否被拒/是否弹窗」标为待 M1 复核。

### 7.2 卡内容器枚举（决定 R2：浏览旧片与 RAW）

- **做什么**：`03_download` 抓包时在 App 图库里浏览并尝试下载。
- **观察**：
  - App 能列出卡内照片/视频吗？是否要先进「传输/导入」页面等待切换（`SetContentsTransferMode`）？
  - 列表里能看到 ARW 吗？下载 ARW 成功吗？下载下来的是原 ARW 还是 JPEG？
  - 视频能列出并下载吗？
- **抓包辅助**（Wireshark 过滤 `tcp.port == 15740`，看包类型/操作码）：
  - 是否出现 `SDIO_SetContentsTransferMode (0x9212)`？参数是什么？
  - 随后是否有 `GetStorageIDs (0x1004)` / `GetObjectHandles (0x1007)` / `GetObjectInfo (0x1008)`？
  - 下载用的操作码是 `GetPartialObject (0x101B)`、`SDIO_GetPartialLargeObject (0x9211)` 还是 `0x9219`？分片大小约多少？实际速度（MB/s）记下。
- **记录格式**：`可列出：是/否｜需切换模式：是/否｜可见格式：JPEG/ARW/MP4｜ARW 可下载：是/否（得到格式）｜下载操作码与分片｜速度 MB/s`。

### 7.3 删除（决定「删除」是功能还是不提供）

- **做什么**：
  1. 先在 App 图库/详情页找有没有「删除/垃圾桶」入口（预计没有；观察并记录）。
  2. 在 Wireshark 的 `03_download` 抓包里搜索 `0x100B`（`DeleteObject`）——确认官方 App 是否发过删除请求（预计没有）。
  3. **真正发包验证 `DeleteObject (0x100B)` 是否被相机接受，需要发包客户端；留到 M1 探测屏实现后执行**（会真删相机卡内文件，届时要先备份/用空卡）。
- **记录格式**：`App 删除入口：无/有（位置）｜抓包出现 0x100B：否/是（响应码）｜发包验证：待 M1`。

### 7.4 录像键（决定 M4 的「按键 → 事件确认」闭环）

- **做什么**：`02_shoot` 抓包时录 10 秒视频；在 Wireshark 看录像起止前后的通信。
- **观察**：
  - 录像开始/停止时是否收到事件（`0xC203` 或其他 `0xC2xx`）？参数是什么？
  - 事件后是否紧跟 `SDIO_GetAllExtDevicePropInfo (0x9209)` 且 `Movie Recording State (0xD21D)` 值变化？
  - 停止录像后，视频文件是否出现在卡内列表（或可通过 `0xFFFFC001` 拉到最新视频）？
- **记录格式**：`录像开始事件：0x…（params）｜停止事件：0x…（params）｜0xD21D 变化：0→1→0 / 其他｜视频获取：卡内列表 / 0xFFFFC001 / 都不是`。

## 8. 回填清单（做完逐项勾）

- [ ] `docs/A7C_CAPABILITY.md` §1 来源行补上「用户本机固件版本」
- [ ] `docs/A7C_CAPABILITY.md` §5 四条下面各补一行「实测结论（YYYY-MM-DD）」
- [ ] `devdocs/PROGRESS.md` §3：B1、B2、B3 状态改为「已回复 / 已完成」，B6 改为「已完成」
- [ ] `devdocs/PROGRESS.md` §2.1：M0-1、M0-2 状态更新；M0-3 的「实测 fixture」补齐 3 个
- [ ] `devdocs/PROGRESS.md` §7 末尾追加一条流水（日期、抓包文件名与包数、验证结论、下一步）
- [ ] 提交：`feat(fixtures): 新增 3 组实测抓包 fixture 并回填实机验证结论`（只提交 JSONL 与文档，不提交 `captures/`）

## 9. 常见问题

| 现象 | 处理 |
|---|---|
| 抓不到任何包 | 确认 `-i` 网卡名（`tcpdump -D`）；确认相机实际连到的是笔记本热点（`ip neigh`）；热点若开了客户端隔离，换 `hostapd` 或家用路由器 + 镜像端口 |
| 抓包只有 ARP/ICMP | 手机走了蜂窝数据 → 关闭移动数据；或相机不在热点上（相机连了别的 Wi-Fi） |
| 相机无法加入笔记本热点 | 确认热点是 2.4GHz（`band bg`）且 WPA2；A7C 访问点连接较慢，重试一次；仍不行改用家用路由器方案 |
| `redact.py` 提示残留 | 按提示加 `--mask-literal`（如相机序列号、自定义名称）；不要用 `--allow-sensitive` 跳过 |
| 抓包文件太大 | 正常；只保留 3 个 `.pcapng`，`captures/` 不入库；转完 fixture 后 pcap 可自行归档或删除 |
| 相机长时间无操作自动关机/断开 | 相机设置里把自动关机时间调长，或每隔几分钟半按快门 |

## 10. 一页命令速查

```bash
# 0) 热点（笔记本）
nmcli device wifi hotspot ifname <iface> con-name 50ni-capture ssid 50ni-capture password 50ni-capture-2026 band bg channel 6
ip neigh show dev <iface>                       # 找 <cam-ip>

# 1-3) 三段抓包（每次另开终端，Ctrl-C 结束）
sudo tcpdump -i <iface> -s 0 -nn -w captures/raw/01_handshake.pcapng 'host <cam-ip>'
sudo tcpdump -i <iface> -s 0 -nn -w captures/raw/02_shoot.pcapng     'host <cam-ip>'
sudo tcpdump -i <iface> -s 0 -nn -w captures/raw/03_download.pcapng  'host <cam-ip>'

# 4) 脱敏 + fixture（对三个文件名各做一次）
python3 tools/redact.py captures/raw/01_handshake.pcapng -o captures/redacted/01_handshake.redacted.pcap
python3 tools/pcap2fixture.py captures/redacted/01_handshake.redacted.pcap \
    --name 01_handshake -o packages/protocol_replay/test/fixtures/01_handshake.jsonl

# 5) 验证与提交检查
python3 -m unittest discover -s tools
git status --short
```
