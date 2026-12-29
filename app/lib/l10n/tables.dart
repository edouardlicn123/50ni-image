/// App-owned translation tables injected into phonekit's [L10n] engine.
///
/// Keys are the Chinese source strings used in code; missing entries fall back
/// to the source text. Extend this map as screens are added (M2+).
const Map<String, Map<String, String>> kTranslationTables = {
  'zh': {},
  'en': {
    '连接相机': 'Connect camera',
    '尚未连接': 'Not connected',
    '尚未探测': 'Not probed yet',
    '握手成功': 'Handshake succeeded',
    '握手失败': 'Handshake failed',
    '重新探测': 'Probe again',
    '探测日志': 'Probe log',
    '等待相机响应…': 'Waiting for the camera…',
    '暂无日志': 'No log yet',
    'PTP/IP，相机热点模式': 'PTP/IP, camera hotspot mode',
    '本机 GUID': 'Local GUID',
    '首次生成并保存': 'generated and saved',
    '已保存': 'saved',
    '当前阶段': 'Stage',
    '指定 Wi-Fi': 'Specify Wi-Fi',
    '连接相机 Wi-Fi': 'Connect to camera Wi-Fi',
    '热点名称（SSID）': 'Hotspot name (SSID)',
    '密码（可选）': 'Password (optional)',
    '连接 Wi-Fi': 'Connect Wi-Fi',
    '发现的相机': 'Discovered cameras',
    '正在发现相机…': 'Discovering cameras…',
    '暂无发现结果，可使用下方手动 IP': 'No cameras found; enter a manual IP below',
    '直连热点': 'Direct hotspot',
    'SSDP 发现': 'SSDP discovery',
    '手动输入': 'Manual entry',
    '手动连接': 'Manual connection',
    '相机 IP': 'Camera IP',
    '连接': 'Connect',
    '展开/收起': 'Expand / collapse',
  },
};
