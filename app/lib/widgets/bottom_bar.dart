import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../navigation/app_nav.dart';
import '../theme/ain_theme.dart';

/// الشريط الكبير اللي تحت: الرئيسية، تذكيراتي، الإعدادات (قرار 25).
class AinBottomBar extends StatelessWidget {
  const AinBottomBar({super.key, required this.current, required this.onSelect});

  final AinTab current;
  final ValueChanged<AinTab> onSelect;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    return Container(
      color: AinColors.surface,
      height: AinSizes.bottomBarHeight,
      child: Row(
        children: [
          for (final (tab, label, icon) in [
            (AinTab.home, s.tabHome, Icons.home_rounded),
            (AinTab.reminders, s.tabReminders, Icons.alarm_rounded),
            (AinTab.settings, s.tabSettings, Icons.settings_rounded),
          ])
            Expanded(
              child: _BarItem(
                key: Key('tab-${tab.name}'),
                label: label,
                icon: icon,
                selected: tab == current,
                onTap: () => onSelect(tab),
              ),
            ),
        ],
      ),
    );
  }
}

class _BarItem extends StatelessWidget {
  const _BarItem({super.key, required this.label, required this.icon, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? AinColors.primary : AinColors.textSecondary;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: AinSizes.iconBar, color: color),
            const SizedBox(height: 4),
            Text(label, style: AinText.bar.copyWith(color: color)),
            const SizedBox(height: 4),
            // خط تحت الحاجة المختارة (مش بالألوان بس).
            Container(height: 4, width: 40, color: selected ? AinColors.primary : null),
          ],
        ),
      ),
    );
  }
}
