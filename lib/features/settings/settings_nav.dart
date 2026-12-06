import 'package:flutter/material.dart';

/// One entry in the Settings sidebar. Most show one section; a merged entry
/// (Providers, On-device, Voice) shows several as tabs. [leaves] are the
/// section keys `settingsSectionProvider` holds — unchanged from before the
/// merge, so every "open Settings → X" shortcut still lands on the right tab.
class SettingsItem {
  const SettingsItem(this.label, this.icon, this.leaves,
      {this.keywords = ''});

  final String label;
  final IconData icon;

  /// (section key, tab label). The first is where the entry opens.
  final List<(String, String)> leaves;

  /// Extra words the sidebar search matches (English, lower case).
  final String keywords;

  String get firstKey => leaves.first.$1;
  bool owns(String key) => leaves.any((l) => l.$1 == key);
}

/// The sidebar: (group heading, entries).
const settingsGroups = <(String, List<SettingsItem>)>[
  ('General', [
    SettingsItem('Appearance', Icons.palette_outlined, [('appearance', '')],
        keywords: 'theme dark light font language'),
    SettingsItem('General', Icons.tune, [('general', '')],
        keywords: 'network startup login launch'),
    SettingsItem('Your profile', Icons.account_circle_outlined,
        [('user-profile', '')],
        keywords: 'name about me'),
    SettingsItem('Updates', Icons.system_update_alt, [('updates', '')],
        keywords: 'version release upgrade'),
  ]),
  ('Models', [
    SettingsItem('Providers', Icons.smart_toy_outlined,
        [('signin', 'Sign-in'), ('llm', 'Models')],
        keywords: 'llm provider oauth api key anthropic openai gemini model'),
    SettingsItem('Embedding', Icons.scatter_plot_outlined, [('embedding', '')],
        keywords: 'vector search'),
    SettingsItem('On-device', Icons.developer_board_outlined,
        [('runtime', 'Runtime'), ('local-models', 'Local models')],
        keywords: 'runtime engine gguf mlx llama download local model'),
    SettingsItem('Voice', Icons.mic_none_outlined,
        [('whisper', 'Speech-to-Text'), ('tts', 'Text-to-Speech')],
        keywords: 'whisper speech tts voice audio'),
    SettingsItem('OCR', Icons.document_scanner_outlined, [('ocr', '')],
        keywords: 'scan image text'),
    SettingsItem('Decision (Laya)', Icons.alt_route, [('decision', '')],
        keywords: 'laya system one classifier'),
  ]),
  ('Agent', [
    SettingsItem('Agent profiles', Icons.badge_outlined, [('agents', '')],
        keywords: 'profile persona agent'),
    SettingsItem('Tool rules', Icons.rule_folder_outlined, [('rules', '')],
        keywords: 'permission allow deny bash mcp'),
    SettingsItem('Memory', Icons.account_tree_outlined, [('memory', '')],
        keywords: 'knowledge cognitive facts extraction'),
    SettingsItem('Browser', Icons.web_outlined, [('browser', '')],
        keywords: 'chrome extension pairing'),
    SettingsItem('Language servers', Icons.integration_instructions_outlined,
        [('lsp', '')],
        keywords: 'lsp code'),
  ]),
  ('Connections', [
    SettingsItem('Channels', Icons.forum_outlined, [('channels', '')],
        keywords: 'telegram feishu bot'),
    SettingsItem('SLink', Icons.lan_outlined, [('sen-link', '')],
        keywords: 'lan peer device sync'),
  ]),
];

/// The entry that shows section [key] (falls back to General).
SettingsItem settingsItemFor(String key) {
  for (final (_, items) in settingsGroups) {
    for (final i in items) {
      if (i.owns(key)) return i;
    }
  }
  return settingsGroups.first.$2[1];
}

/// Whether [item] matches the sidebar search [query]: its label, tab labels or
/// keywords, in English or as shown ([translate] gives the shown text).
bool settingsItemMatches(
    SettingsItem item, String query, String Function(String) translate) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  final words = <String>[
    item.label,
    translate(item.label),
    item.keywords,
    for (final (_, tab) in item.leaves)
      if (tab.isNotEmpty) ...[tab, translate(tab)],
  ];
  return words.any((w) => w.toLowerCase().contains(q));
}
