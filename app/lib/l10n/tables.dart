/// App-owned translation tables injected into phonekit's [L10n] engine.
///
/// Keys are the Chinese source strings used in code; missing entries fall back
/// to the source text. Extend this map as screens are added (M2+).
const Map<String, Map<String, String>> kTranslationTables = {
  'zh': {},
  'en': {
    '连接相机': 'Connect camera',
    '尚未连接': 'Not connected',
    'M0 工程骨架：连接、取景与浏览功能将在后续里程碑接入。':
        'M0 skeleton: connect, live view and gallery arrive in later milestones.',
  },
};
