import 'package:flutter/material.dart';

/// One entry in the left icon rail. Order here defines the rail order.
///
/// The rail has two groups. The top one is where you work: Home, Chat,
/// Projects, Space, Apps, Automations. The foot holds what you check on or
/// configure: Extensions, then the Status dot and Settings, which `AppShell`
/// draws itself.
class NavSection {
  final String path;
  final String label;
  final IconData icon;

  /// Other route prefixes that light this item up — screens reached from it
  /// that keep a route of their own (a cowork team's board, workflow runs).
  final List<String> alsoActiveOn;
  const NavSection(this.path, this.label, this.icon,
      {this.alsoActiveOn = const []});

  bool isActive(String location) =>
      location.startsWith(path) || alsoActiveOn.any(location.startsWith);
}

const navSections = <NavSection>[
  NavSection('/dashboard', 'Home', Icons.home_outlined),
  NavSection('/chat', 'Chat', Icons.forum_outlined),
  // A project's folder, context and facts are what its sessions, boards and
  // teams share, so all three live under it.
  NavSection('/projects', 'Projects', Icons.folder_special_outlined,
      alsoActiveOn: ['/cowork']),
  NavSection('/space', 'Space', Icons.auto_stories_outlined),
  NavSection('/apps', 'Apps', Icons.apps_outlined),
  // Everything the daemon runs by itself. Not a moon or the "A" badge: those
  // are the Dark / System themes in Settings → Appearance.
  NavSection('/automations', 'Automations', Icons.pending_actions,
      alsoActiveOn: ['/workflow-runs']),
];

/// The foot of the rail, above the Status dot and Settings.
const navFooterSections = <NavSection>[
  NavSection('/extensions', 'Extensions', Icons.extension_outlined),
];

/// Settings is drawn last, under the Status dot.
const navSettings = NavSection('/settings', 'Settings', Icons.settings_outlined);
