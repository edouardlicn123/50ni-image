import 'package:flutter/material.dart';
import 'package:phonekit/phonekit.dart';

/// Static help content — the body of the "常见问题" destination of the app
/// shell.
///
/// This page is deliberately dumb: no network calls, no platform channels,
/// no controller. The tutorial is a condensed copy of
/// `devdocs/design/06-faq-and-wifi-stability-guide.md` §4 — keep both in sync.
class FaqEntry {
  const FaqEntry({
    required this.title,
    required this.summary,
    required this.sections,
  });

  final String title;
  final String summary;
  final List<FaqSection> sections;
}

class FaqSection {
  const FaqSection(this.heading, this.paragraphs);

  /// Null renders no sub-heading.
  final String? heading;
  final List<String> paragraphs;
}

const List<FaqEntry> kFaqEntries = <FaqEntry>[
  FaqEntry(
    title: '为什么手机总会自动切回家里 Wi-Fi？',
    summary: '荣耀智能选网会抢走相机热点，按下面的步骤让系统没得选',
    sections: <FaqSection>[
      FaqSection('现象', <String>[
        '连上相机热点后取景正常，过约 2 分钟突然断开；系统弹出「要与50ni-image搭配使用的设备」确认框，没人点就超时，取景失败。',
      ]),
      FaqSection('原因', <String>[
        '不是相机关了热点，也不是密码或协议出错，而是荣耀/华为系 ROM 的智能选网把没有互联网能力的相机热点判为低分网络，自动切回已保存、能上网的家里 Wi-Fi。',
        '真机证据：系统日志出现「CMD_START_CONNECT nid=8」后紧跟「locally_generated=1」的断开，再连回家里 Wi-Fi；「HwAutoConnectManager → WifiNetworkSelector: netId=8 → connectFromUser=false」说明不是用户或 App 发起的切换。App 重抢时系统曾短暂连回相机，但 230 毫秒后又切走。',
        '相机热点在切走后仍在扫描结果里（信号强），DHCP 租约 86400 秒，不是租约到期。',
      ]),
      FaqSection('按推荐顺序操作', <String>[
        '第 1 步（机制上最有效，待实测）：设置 → WLAN，点开已保存的家里 Wi-Fi，选「取消保存」或关闭「自动连接」；拍摄时也可以直接关掉路由器。ROM 只在有候选网络时才发起自动连接，去掉高分候选就没东西可选。只影响这一个网络，拍完可一键恢复。',
        '第 2 步（已实测：单独做不够，但建议先检查）：WLAN 页关掉「网络加速」，「更多 WLAN 设置」里关掉「WLAN+」。本机这两项都已关闭，仍然切网，说明还有另一套服务在工作。',
        '第 3 步（效果待验证）：更多 WLAN 设置 → 接入点优先级设定，把相机的「DIRECT-xxxx:ILCE-7C」调到最高、家里 Wi-Fi 调低。本机曾把相机热点从 1 调到 10，但那轮复测手机全程连在家里 Wi-Fi 上、根本没连过相机，所以这一步是否有效还没有结论。',
        '第 4 步（未实测，有副作用）：更多 WLAN 设置 → 设置网络连接方法，把「自动连接」改成「手动连接」。理论上能阻止自动切网，但全机连任何 Wi-Fi 都要手动，建议只在拍摄时用、拍完改回。',
        '第 5 步（可选）：开飞行模式后再手动打开 Wi-Fi，可砍掉「Wi-Fi 切到蜂窝数据」那条路；但对本机实测的「Wi-Fi 切到另一个 Wi-Fi」没用，别指望它单独奏效。',
      ]),
      FaqSection('已知做不到的事', <String>[
        'App 不能替你改上面这些系统设置：优先级界面与「设置网络连接方法」没有公开 API，底层 ROM 开关需要系统签名权限。',
        'App 内的自动恢复已实测：等不到系统自己回连、「已存网络静默回连」被系统拒绝，最后只能弹确认框；所以系统设置这步不能省。',
        '弹出确认框时请点「连接」；放着不管必然超时。',
      ]),
      FaqSection('怎么验证改好了', <String>[
        '1. 相机开机并开启「连接至智能手机 / 电脑」的热点；',
        '2. 在 App 里连上相机，进入取景；',
        '3. 保持 5 分钟不操作，看状态条是否仍为「握手成功 / connected」、取景是否持续；',
        '4. 若中途又弹确认框，说明还有候选网络在抢，回到第 1 步把家里 Wi-Fi 彻底移出自动连接；',
        '5. 拍完把家里 Wi-Fi 重新连回，或把「手动连接」改回「自动连接」。',
      ]),
    ],
  ),
  FaqEntry(
    title: '「要与50ni-image搭配使用的设备」是什么？',
    summary: '系统网络的授权确认框，不是本 App 的对话框',
    sections: <FaqSection>[
      FaqSection(null, <String>[
        '这是 Android 系统在 App 请求连接指定 Wi-Fi 网络时弹出的授权确认框，不是本 App 自己画的。',
        '首次连接出现一次是正常流程，点「连接」即可，系统会按「App + 热点」记住这次批准。',
        '切走之后再次出现，说明 App 正在重新抢回相机热点；点「连接」能拉回链路，但荣耀 ROM 可能立刻又切走，根治仍要看上一条教程。',
        '一直不点会等到超时，状态条报「相机网络已断开」；这时按上一条教程处理，再回 App 点「连接」。',
      ]),
    ],
  ),
];

/// Read-only FAQ screen hosted as the "常见问题" destination of the app
/// shell.
class FaqPage extends StatelessWidget {
  const FaqPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: <Widget>[
        for (final FaqEntry entry in kFaqEntries)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ExpansionTile(
              key: ValueKey<String>(entry.title),
              title: Text(tr(entry.title), style: theme.textTheme.titleMedium),
              subtitle:
                  Text(tr(entry.summary), style: theme.textTheme.bodySmall),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: <Widget>[
                for (final FaqSection section in entry.sections) ...<Widget>[
                  if (section.heading != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 4),
                      child: Text(
                        tr(section.heading!),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                  for (final String paragraph in section.paragraphs)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: SelectableText(
                        paragraph,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
