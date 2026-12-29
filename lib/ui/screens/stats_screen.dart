import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../theme.dart';

/// The Statistics tab: a placeholder for now.
class StatsScreen extends StatelessWidget {
  const StatsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l.navStats)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.insights_outlined,
              size: 64,
              color: NikkiColors.textDim,
            ),
            const SizedBox(height: 16),
            Text(
              l.comingSoon,
              style: const TextStyle(color: NikkiColors.textDim, fontSize: 16),
            ),
          ],
        ),
      ),
    );
  }
}
