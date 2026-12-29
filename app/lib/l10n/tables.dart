/// App-owned translation tables injected into phonekit's [L10n] engine.
///
/// Keys are the Chinese source strings used in code; missing entries fall back
/// to the source text. Extend this map as screens are added (M2+).
const Map<String, Map<String, String>> kTranslationTables = {
  'zh': {},
  'en': {
    '连接相机': 'Connect camera',
    '尚未连接': 'Not connected',
    '正在探测相机…': 'Probing camera…',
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
  },
};
