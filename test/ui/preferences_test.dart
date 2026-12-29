import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/ai/ai_service.dart';
import 'package:nikki/ui/preferences.dart';
import 'package:nikki/ui/services.dart';
import 'package:nikki/vault/secret_store.dart';

import 'flow_helpers.dart';

class _FailingStore extends MemorySecretStore {
  @override
  Future<void> write(String key, String value) async =>
      throw StateError('write failed');

  @override
  Future<String?> read(String key) async => throw StateError('read failed');
}

Future<ProviderContainer> _container(
  SecretStore secrets, {
  DisplayPrefs? initial,
}) async {
  final root = await Directory.systemTemp.createTemp('nikki_prefs_');
  addTearDown(() => root.delete(recursive: true));
  final mem = AppServices.inMemory(root: root, kdf: testKdf);
  final services = AppServices(
    root: mem.root,
    secrets: secrets,
    vault: mem.vault,
    notes: mem.notes,
    organizer: mem.organizer,
    backup: mem.backup,
    scheduler: mem.scheduler,
    sftp: mem.sftp,
    connectBackend: mem.connectBackend,
  );
  final c = ProviderContainer(
    overrides: [
      appServicesProvider.overrideWithValue(services),
      if (initial != null)
        initialDisplayPrefsProvider.overrideWithValue(initial),
    ],
  );
  addTearDown(c.dispose);
  return c;
}

void main() {
  test('patterns', () {
    expect(DateFormatChoice.dmy.pattern, 'dd/MM/yyyy');
    expect(DateFormatChoice.mdy.pattern, 'MM/dd/yyyy');
    expect(DateFormatChoice.ymd.pattern, 'yyyy-MM-dd');
  });

  test('defaults when nothing is stored', () async {
    final p = await loadDisplayPrefs(MemorySecretStore());
    expect(p.language, AppLanguage.system);
    expect(p.dateFormat, DateFormatChoice.dmy);
    expect(p.homeView, HomeView.days);
  });

  test('round-trip through the store and the initial provider', () async {
    final store = MemorySecretStore();
    final c = await _container(store);
    final n = c.read(displayPrefsProvider.notifier);
    await n.setLanguage(AppLanguage.italian);
    await n.setDateFormat(DateFormatChoice.ymd);
    await n.setHomeView(HomeView.reading);
    expect(c.read(displayPrefsProvider).language, AppLanguage.italian);

    final loaded = await loadDisplayPrefs(store);
    expect(loaded.language, AppLanguage.italian);
    expect(loaded.dateFormat, DateFormatChoice.ymd);
    expect(loaded.homeView, HomeView.reading);

    final c2 = await _container(store, initial: loaded);
    expect(c2.read(displayPrefsProvider).homeView, HomeView.reading);
  });

  test('unknown stored values fall back to defaults', () async {
    final store = MemorySecretStore();
    await store.write(languagePrefKey, 'klingon');
    await store.write(dateFormatPrefKey, '');
    await store.write(homeViewPrefKey, 'reading');
    final p = await loadDisplayPrefs(store);
    expect(p.language, AppLanguage.system);
    expect(p.dateFormat, DateFormatChoice.dmy);
    expect(p.homeView, HomeView.reading);
  });

  test('a failing read gives defaults', () async {
    final p = await loadDisplayPrefs(_FailingStore());
    expect(p.language, AppLanguage.system);
  });

  test('a failed write keeps the in-memory value', () async {
    final c = await _container(_FailingStore());
    final n = c.read(displayPrefsProvider.notifier);
    await expectLater(n.setLanguage(AppLanguage.english), throwsStateError);
    expect(c.read(displayPrefsProvider).language, AppLanguage.english);
  });

  group('smart search prefs', () {
    test('defaults: off, Wi-Fi only, no failures', () async {
      final p = await SecretAiPrefsStore(MemorySecretStore()).load();
      expect(p.enabled, isFalse);
      expect(p.wifiOnly, isTrue);
      expect(p.failures, 0);
    });

    test('round-trip', () async {
      final secrets = MemorySecretStore();
      await SecretAiPrefsStore(
        secrets,
      ).save(const AiPrefs(enabled: true, wifiOnly: false, failures: 2));
      final p = await SecretAiPrefsStore(secrets).load();
      expect(p.enabled, isTrue);
      expect(p.wifiOnly, isFalse);
      expect(p.failures, 2);
    });

    test('unknown values and a failing store give the defaults', () async {
      final secrets = MemorySecretStore();
      await secrets.write(smartSearchEnabledPrefKey, 'yes');
      await secrets.write(smartSearchFailuresPrefKey, '-3');
      final p = await SecretAiPrefsStore(secrets).load();
      expect(p.enabled, isFalse);
      expect(p.failures, 0);
      final f = await SecretAiPrefsStore(_FailingStore()).load();
      expect(f.enabled, isFalse);
    });
  });
}
