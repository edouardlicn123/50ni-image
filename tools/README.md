# tools —— 抓包脱敏与回放 fixture 工具

Python 3（标准库，无第三方依赖）编写，负责把真实抓包变成可入库的 JSONL 回放 fixture：

```
captures/*.pcap(ng)  ──redact.py──►  x.redacted.pcap  ──pcap2fixture.py──►  x.jsonl
   （原始抓包，不入库）                 （脱敏，仍不入库）                      （入库，供 dart test 回放）
```

| 文件 | 作用 |
|---|---|
| `redact.py` | 等长脱敏抓包（MAC / GUID / 名称 / 序列号 / 文本隐私 / 字面量），输出经典 pcap |
| `pcap2fixture.py` | 重组 TCP → 拆 PTP/IP 包 → 输出 JSONL fixture；写入前做残留校验 |
| `pcapio.py` | pcap / pcapng 读写、链路层与 IPv4/TCP 解析、TCP 重组（被上面两个脚本复用） |
| `ptpip.py` | PTP/IP 包格式、包类型/操作码/响应码/事件码数值表、DeviceInfo 序列号定位 |
| `synth_capture.py` | 生成**合成**握手抓包，供离线自测与复现 `synthetic_handshake.jsonl` |
| `test_tools.py` | 单元测试（23 个用例），`python3 -m unittest discover -s tools` |

fixture 的 JSONL 字段定义见 [devdocs/design/01-fixture-format.md](../devdocs/design/01-fixture-format.md)。

## 典型流程

```bash
# 1) 原始抓包放 captures/（已在 .gitignore）
# 2) 脱敏：输出仍是 pcap，只用于本地检查/转换，同样不要入库
python3 tools/redact.py captures/handshake.pcapng -o captures/handshake.redacted.pcap

# 3) 转 fixture（残留校验不过会拒绝写出）
python3 tools/pcap2fixture.py captures/handshake.redacted.pcap \
    --name handshake -o packages/protocol_replay/test/fixtures/handshake.jsonl
```

常用选项（各脚本 `--help` 可看完整说明）：

- `redact.py`：`--mask-literal TEXT`（可重复，追加要脱敏的字面量，ASCII 与 UTF-16LE 都处理）、`--port`（默认 15740）、`--quiet`。
- `pcap2fixture.py`：`--name`（fixture 名）、`--max-data-bytes N`（`Data`/`EndData` 载荷截断上限，默认 256，`0` 为不截断）、`--synthetic`（标记合成数据）、`--allow-sensitive`（残留校验不通过也写，不推荐）。
- `synth_capture.py`：`OUTPUT.pcap`。

### 复现仓库里的合成 fixture

```bash
python3 tools/synth_capture.py /tmp/synthetic_handshake.pcap
python3 tools/redact.py /tmp/synthetic_handshake.pcap -o /tmp/synthetic_handshake.redacted.pcap
python3 tools/pcap2fixture.py /tmp/synthetic_handshake.redacted.pcap --synthetic \
    --name synthetic_handshake \
    -o packages/protocol_replay/test/fixtures/synthetic_handshake.jsonl
```

## 脱敏规则（全部**等长替换**，TCP 序号与 PTP/IP 分帧保持有效）

| 类别 | 位置 | 替换为 |
|---|---|---|
| 链路层 MAC | Ethernet / SLL / SLL2 头 | 全 0 |
| 配对方 GUID | PTP/IP type 1（客户端）、type 2（相机） | 固定占位 GUID `00000000-0000-0000-0000-000000000001` / `...0002` |
| FriendlyName | type 1 / type 2 的 UTF-16LE 名称 | `client` / `camera` 开头，其余补 `x`（保持原字符数） |
| 序列号 | GetDeviceInfo (0x1001) 响应 `DeviceInfo.SerialNumber` | 每个字符换成 `x`（保持长度） |
| 文本 MAC | 任意 TCP 载荷里的 ASCII / UTF-16LE MAC | `00:00:00:00:00:00` |
| 文本 UUID | 任意 TCP 载荷里的 ASCII / UTF-16LE UUID | 全 0 UUID |
| XML 隐私标签 | `<X_SerialNumber>`、`<X_MacAddress>`、`<friendlyName>`、`UDN`、`SSID`、`password` 等 | 值逐字符换成 `x`（空白保留） |
| 家目录用户名 | `/home/<user>`、`/Users/<user>`、`C:\Users\<user>` | 用户名换成 `x` |
| 字面量 | `--mask-literal` 给定文本（ASCII 与 UTF-16LE） | 逐字符换成 `x` |

处理方式是**先按 TCP 方向重组整条流再脱敏**，所以跨 TCP 分段的字段（如 PTP/IP 包被拆成多段）也能正确处理；脱敏后会在每个 TCP 载荷上跑残留扫描，发现疑似敏感内容会打印并返回退出码 2。

注意：

- 脱敏后 TCP 校验和不再匹配（载荷被等长改写），Wireshark 默认关闭校验和验证，不影响打开与回放。
- 若 GetDeviceInfo 响应不符合标准 `DeviceInfo` 布局，脚本会给出 warning 且**不会**自动掩盖序列号 —— 此时用 `--mask-literal <序列号>` 补上。
- `pcap2fixture.py` 对未脱敏的抓包会拒绝写出（检查 init GUID、FriendlyName、DeviceInfo 序列号与文本模式），这是防误用的第二道闸。
- 原始抓包只留在 `captures/`（`.gitignore`），只提交 `packages/protocol_replay/test/fixtures/` 下的 JSONL。

## 测试

```bash
python3 -m unittest discover -s tools      # 23 个用例，约 1 秒，离线
```
