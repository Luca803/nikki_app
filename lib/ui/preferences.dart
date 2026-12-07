import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../vault/secret_store.dart';
import 'services.dart';

/// Secret-store keys of the display preferences (stored as enum names).
const languagePrefKey = 'nikki.pref.language';
const dateFormatPrefKey = 'nikki.pref.date_format';
const homeViewPrefKey = 'nikki.pref.home_view';

enum AppLanguage { system, italian, english }

enum DateFormatChoice {
  dmy('dd/MM/yyyy'),
  mdy('MM/dd/yyyy'),
  ymd('yyyy-MM-dd');

  const DateFormatChoice(this.pattern);

  final String pattern;
}

enum HomeView { days, reading }

/// How the app looks and reads, as chosen by the user.
class DisplayPrefs {
  const DisplayPrefs({
    this.language = AppLanguage.system,
    this.dateFormat = DateFormatChoice.dmy,
    this.homeView = HomeView.days,
  });

  final AppLanguage language;
  final DateFormatChoice dateFormat;
  final HomeView homeView;

  DisplayPrefs copyWith({
    AppLanguage? language,
    DateFormatChoice? dateFormat,
    HomeView? homeView,
  }) => DisplayPrefs(
    language: language ?? this.language,
    dateFormat: dateFormat ?? this.dateFormat,
    homeView: homeView ?? this.homeView,
  );
}

T _byName<T extends Enum>(List<T> values, String? name, T fallback) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  return fallback;
}

/// Reads the stored preferences. Missing or unknown values and a failing
/// store give the defaults; never throws.
Future<DisplayPrefs> loadDisplayPrefs(SecretStore secrets) async {
  Future<String?> read(String key) async {
    try {
      return await secrets.read(key);
    } catch (_) {
      return null;
    }
  }

  return DisplayPrefs(
    language: _byName(
      AppLanguage.values,
      await read(languagePrefKey),
      AppLanguage.system,
    ),
    dateFormat: _byName(
      DateFormatChoice.values,
      await read(dateFormatPrefKey),
      DateFormatChoice.dmy,
    ),
    homeView: _byName(
      HomeView.values,
      await read(homeViewPrefKey),
      HomeView.days,
    ),
  );
}

/// The preferences loaded before the first frame. Overridden in `main`.
final initialDisplayPrefsProvider = Provider<DisplayPrefs>(
  (ref) => const DisplayPrefs(),
);

class DisplayPrefsController extends Notifier<DisplayPrefs> {
  @override
  DisplayPrefs build() => ref.read(initialDisplayPrefsProvider);

  Future<void> setLanguage(AppLanguage v) {
    state = state.copyWith(language: v);
    return _write(languagePrefKey, v.name);
  }

  Future<void> setDateFormat(DateFormatChoice v) {
    state = state.copyWith(dateFormat: v);
    return _write(dateFormatPrefKey, v.name);
  }

  Future<void> setHomeView(HomeView v) {
    state = state.copyWith(homeView: v);
    return _write(homeViewPrefKey, v.name);
  }

  // The in-memory value stays even if the write fails.
  Future<void> _write(String key, String value) =>
      ref.read(appServicesProvider).secrets.write(key, value);
}

final displayPrefsProvider =
    NotifierProvider<DisplayPrefsController, DisplayPrefs>(
      DisplayPrefsController.new,
    );
