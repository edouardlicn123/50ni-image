# 05 · 设备属性系统与数据集

> 状态：草案 v1（2026-12-29）
> 依据：ISO 15740 / MTP 公开规范；官方 App 协议行为观察；A7C 参考机固件 2.02 抓包 `reference-2026-11`（协议细节待实测复核）。
> 索引：[README.md](README.md)

## 1. 读取：`SDIO_GetAllExtDevicePropInfo (0x9209)`

- 参数：`[0]` 全量读取；`[1]` 增量读取（`0xC203` 事件后刷新变更项，见 [06](06-events-and-controls.md)）。
- DataIn 响应：**8 字节数据集头 + 按顺序拼接的若干条属性记录**（全 LE）：

```
+0   u32   recordCount          记录条数
+4   u32   reserved             2.03 实测恒为 0
+8   ...   记录 1、记录 2 …
```

> 实测（ILCE-7C 固件 2.03，2026-12-29）：`[0]` 全量 DataIn 3626 字节 = 头 `[97, 0]` + 97 条记录，记录数必须与 `recordCount` 一致，解析完恰好耗尽。外部参考报告曾描述为「无总计数」，与 2.03 实测不符，以实测为准。`[1]` 增量刷新**同样带 8 字节头**：实测首次调用返回 2805 字节 = 头 `[89, 0]` + 89 条（只含变化/相关项），无变化时返回 8 字节 = 头 `[0, 0]`、0 条记录（客户端按同格式解析）。

每条记录结构如下：

```
+0   u16   EnumDevicePropCode
+2   u16   EnumDataType
+4   u8    EnumGetSet          （见 §3）
+5   u8    EnumIsEnable        （见 §3）
+6   DefaultValue              \ 按 DataType 读取；STR 时为 PTPString
+..  CurrentValue              /  （字符串：u8 字符数 n + 2n 字节 UTF-16LE；此时数值字段为 -1）
+..  u8    EnumFormFlag        （见 §3）
       0 None        ：记录结束
       1 Range       ：Min, Max, StepSize（各按 DataType）
       2 Enumeration ：u16 setCount + setCount × value（可设值）
                       + u16 getSetCount + getSetCount × value（可取值）
```

- 解析时按 `EnumDataType` 决定每个值的字节宽度；`0xFFFF`（STR）读 PTPString；数组类型为 `u32` 元素个数 + 逐个元素值。
- 当前实现按上述布局解析 FormFlag：`None` 无附加数据；`Range` 读 3 个同类型值（Min/Max/Step）；`Enumeration` 读两组 `u16` 计数 + 同类型值（可设值 / 可取值）。`DateTime`、`FixedLengthArray`、`RegularExpression`、`ByteArray`、`Undefined`、`LongString` 目前按「仅 FormFlag 字节、无附加载荷」保留，实际布局**待实测**确认（2.03 全量 dump 只出现 `0/1/2`，其余未出现）。
- 未知 `EnumFormFlag`、截断记录或非法枚举值按协议格式错误处理（**待实测**：若真机返回额外尾部字段，再按 fixture 补宽容解析）。
- 客户端缓存为 `属性码 → 属性记录` 映射（`DevicePropertySet`）；收到事件后只刷新映射中变化的条目。

## 2. 写入：`SDIO_SetExtDevicePropValue (0x9205)`

- `params = [devicePropCode]`；`DataOut` 载荷为按 `EnumDataType` 编码的 LE 值字节（字符串为 PTPString）。
- 写入前后应参考属性记录的 `EnumGetSet`（是否可写）与 `EnumIsEnable`（当前是否可用），不可写/不可用时 UI 应禁用。
- 写入成功后属性可能通过 `0xC203` 事件异步刷新；客户端应以事件后的 `0x9209 [1]` 结果为准，不要仅凭请求成功改本地 UI。

## 3. 枚举定义

### 3.1 EnumDataType（属性值类型）

| 值 | 类型 | 值 | 类型 |
|---|---|---|---|
| 1 | INT8 | 6 | UINT32 |
| 2 | UINT8 | 7 | INT64 |
| 3 | INT16 | 8 | UINT64 |
| 4 | UINT16 | 9 | INT128 |
| 5 | INT32 | 10 | UINT128 |
| 0x4001..0x400A | AINT8..AUINT128（数组） | 0xFFFF | STR |

（`0 = Undefined`）

### 3.2 EnumGetSet / EnumIsEnable / EnumControlType

| 枚举 | 值 |
|---|---|
| EnumGetSet | `0 Get`、`1 GetSet`、`2 Undefined` |
| EnumIsEnable | `0 False`、`1 True`、`2 DispOnly`（仅显示）、`3 Undefined` |
| EnumControlType | `129 Button`、`130 Notch`、`131 Lock` |

### 3.3 EnumFormFlag（值域形式）

| 值 | 名称 | 含义 |
|---|---|---|
| 0 | None | 无额外数据 |
| 1 | Range | 最小值 / 最大值 / 步长 |
| 2 | Enumeration | 可选值列表（set 与 get-set 两组） |
| 3 | DateTime | 日期时间 |
| 4 | FixedLengthArray | 定长数组 |
| 5 | RegularExpression | 正则约束 |
| 6 | ByteArray | 字节数组 |
| 254 | Undefined | 未定义 |
| 255 | LongString | 长字符串 |

## 4. 关键属性码（参考表 139 行；本机 2.03 全量 dump 96–97 项）

完整 139 行参考表见 `packages/protocol` 的 `devicePropertyTable`（含 `0x0000 Undefined` 占位，共 138 个具体属性；由 `DevicePropCode` 提供同码常量；来源为官方枚举/参考机 2.02）。**本机 ILCE-7C 2.03 实测 `0x9209 [0]` 返回 96–97 项（随相机状态浮动）**：一次 3626B / 97 项（可写 31，81 项在参考表内，16 项在表外 `0xD268`、`0xD269`、`0xD26B`–`0xD270`、`0xD279`–`0xD280`，客户端回退显示 `Unknown(0x....)`；`GetSet=1` 48 项），另一次 3105B / 96 项（可写 30）；`0x0000` 未出现在真机 dump 中。能力判断以相机实际上报的属性集合与 8 字节头 `recordCount` 为准，**不要假设固定 139 项或固定 97 项**。V1 高频使用项：

### 4.1 拍摄与曝光

| 码 | 名称 | 码 | 名称 |
|---|---|---|---|
| `0x5005` | White Balance | `0xD20D` | Shutter Speed |
| `0x5007` | F-Number | `0xD203` | Image Size |
| `0x500A` | Focus Mode | `0xD21E` | ISO Sensitivity |
| `0x500E` | Exposure Program Mode | `0xD21D` | Movie Recording State |
| `0x5010` | Exposure Bias Compensation | `0xD223` | Date/Time Setting |
| `0x5013` | Still Capture Mode | `0xD200` | Flash Compensation |
| `0xD201` | Dynamic Range Optimizer | `0xD211` | Aspect Ratio |
| `0xD24C` | FocalPosition | `0xD20E` | Battery Level Indicator |

### 4.2 取景、回放与状态

| 码 | 名称 | 说明 |
|---|---|---|
| `0xD20E` | Battery Level Indicator | 电量 |
| `0xD215` | Shooting File Info | 待取文件状态：`bit15` 就绪，`bits0..14` 为待取文件数（RAW+JPEG 算 1 次拍摄产出 2 个文件）；`0` 空闲，非 0 且无 bit15 表示相机仍在处理 |
| `0xD221` | LiveView Status | 取景开关/可用状态 |
| `0xD278` | LiveView URL | HTTP LiveView 流地址 |
| `0xD295` | Contents Transfer Enable Status | 内容传输模式是否生效 |
| `0xD264` | Remote Control Restriction Status | 遥控受限状态 |
| `0xD25B..0xD260` | Zoom 系列状态 | 变焦相关 |
| `0xD235` | NearFarEnableStatus | 手动对焦可用状态（值 3 通常表示可用，待实测） |

> 未列全的条目以完整枚举表与实测属性 dump 为准；新增属性先在 `packages/device` 的 `A7cProfile` 登记。

## 5. 辅助：类型宽度解析

- `0x9209` 记录与 `0x9205` 写入共用同一 `EnumDataType` 宽度表；字符串按 PTPString 读写。
- 字节序小端；多字节数值直接按类型宽度读取并做符号扩展（`INT8..INT32`/`UINT8..UINT32` 对应 1/2/4 字节；`INT64`/`UINT64` 8 字节；`INT128`/`UINT128` 16 字节；数组元素同其标量类型）。
- `Enumeration` 的取值列表与 `Range` 的 Min/Max/Step 均使用该记录的 `EnumDataType` 编码，而不是固定 32 位。
- 处理大端/对齐时不要按结构体 padding 假设——数据集是紧邻拼接的字节流。
