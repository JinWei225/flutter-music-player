import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../breakpoints.dart';
import '../sleeve.dart';
import '../theme.dart';
import 'command_prompt.dart';
import 'player/transport_buttons.dart';
import 'sleeve_widgets.dart';

/// True where the shell uses the phone layout. Pages ask this rather than
/// measuring themselves, since on desktop they sit beside a sidebar and can
/// be narrow too.
bool isPhoneLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width < kCompactBreakpoint;

/// The top of a phone page: its big title, then round glass buttons for
/// play-by-name, an optional page control (the sort menu) and the theme.
/// The sidebar carries search and the theme everywhere else.
class PhoneHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const PhoneHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final s = SleeveColors.of(context);
    final theme = context.watch<ThemeController>();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 12, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: PageTitle(title: title, subtitle: subtitle, compact: true),
          ),
          RoundIconButton(
            tooltip: 'Play by name',
            icon: Icons.search_rounded,
            size: 44,
            iconSize: 22,
            color: s.text,
            background: s.hover,
            onPressed: () => CommandSheet.show(context),
          ),
          if (trailing != null) ...[const SizedBox(width: 6), trailing!],
          const SizedBox(width: 6),
          RoundIconButton(
            tooltip: theme.isDark ? 'Light mode' : 'Dark mode',
            icon: theme.isDark
                ? Icons.light_mode_rounded
                : Icons.dark_mode_rounded,
            size: 44,
            iconSize: 20,
            color: s.text,
            background: s.hover,
            onPressed: theme.toggle,
          ),
        ],
      ),
    );
  }
}
