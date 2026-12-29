import 'package:flutter_test/flutter_test.dart';
import 'package:nikki/organizer/organizer.dart';

void main() {
  final t0 = DateTime.utc(2026, 1, 1);
  final t1 = DateTime.utc(2026, 1, 2);

  Organizer withPersonal(String name, {DateTime? now}) =>
      Organizer.empty.addPersonalTag(name: name, now: now ?? t0);

  test('theme ids are fixed', () {
    expect(ThemeTag.values.map((t) => t.id), [
      'lavoro',
      'salute',
      'famiglia',
      'crescita_personale',
      'sonno',
      'amicizia',
      'amore',
      'stress',
    ]);
    for (final theme in ThemeTag.values) {
      expect(ThemeTag.fromId(theme.id), theme);
    }
    expect(ThemeTag.fromId('crescitaPersonale'), isNull);
    expect(ThemeTag.fromId(''), isNull);
  });

  test('visible tags are auto and added minus removed', () {
    final tags = NoteTags(
      auto: {'lavoro', 'stress'},
      added: {'salute'},
      removed: {'stress'},
    );
    expect(tags.visible, {'lavoro', 'salute'});
    expect(() => tags.auto.add('amore'), throwsUnsupportedError);
    expect(() => tags.added.add('amore'), throwsUnsupportedError);
    expect(() => tags.removed.add('amore'), throwsUnsupportedError);
    expect(Organizer.empty.visibleTags('n1'), isEmpty);
  });

  test('setAutoTags replaces auto and accepts only theme ids', () {
    final a = Organizer.empty.setAutoTags('n1', {'lavoro', 'stress'});
    final b = a.setAutoTags('n1', {'sonno'});
    expect(a.visibleTags('n1'), {'lavoro', 'stress'});
    expect(b.visibleTags('n1'), {'sonno'});
    expect(() => b.noteTags.remove('n1'), throwsUnsupportedError);
    final o = withPersonal('Uni');
    expect(
      () => o.setAutoTags('n1', {o.personalTags.single.id}),
      throwsArgumentError,
    );
    expect(() => o.setAutoTags('n1', {'nope'}), throwsArgumentError);
  });

  test('empty entries are dropped', () {
    final o = Organizer.empty.setAutoTags('n1', {'lavoro'});
    expect(o.setAutoTags('n1', {}).noteTags, isEmpty);
    expect(Organizer.empty.setAutoTags('n1', {}).noteTags, isEmpty);
    final uni = withPersonal('Uni');
    final id = uni.personalTags.single.id;
    expect(uni.addTag(['n1'], id).removeTag(['n1'], id).noteTags, isEmpty);
  });

  test('a removed auto tag stays hidden when the model reassigns it', () {
    var o = Organizer.empty.setAutoTags('n1', {'lavoro', 'stress'}).removeTag([
      'n1',
    ], 'stress');
    expect(o.visibleTags('n1'), {'lavoro'});
    o = o.setAutoTags('n1', {}).setAutoTags('n1', {'stress'});
    expect(o.visibleTags('n1'), isEmpty);
    expect(o.noteTags['n1']!.removed, {'stress'});
  });

  test('an added tag survives a model change', () {
    final o = Organizer.empty
        .addTag(['n1'], 'amore')
        .setAutoTags('n1', {'lavoro'})
        .setAutoTags('n1', {});
    expect(o.visibleTags('n1'), {'amore'});
  });

  test('adding a removed tag clears the removal', () {
    final o = Organizer.empty
        .setAutoTags('n1', {'sonno'})
        .removeTag(['n1'], 'sonno')
        .addTag(['n1'], 'sonno');
    expect(o.noteTags['n1']!.added, {'sonno'});
    expect(o.noteTags['n1']!.removed, isEmpty);
    expect(o.visibleTags('n1'), {'sonno'});
  });

  test('a removed theme stays removed even if it was never auto', () {
    final o = Organizer.empty
        .addTag(['n1'], 'amore')
        .removeTag(['n1'], 'amore')
        .setAutoTags('n1', {'amore'});
    expect(o.visibleTags('n1'), isEmpty);
    expect(o.noteTags['n1']!.added, isEmpty);
    expect(o.noteTags['n1']!.removed, {'amore'});
  });

  test('removing a personal tag records no removal', () {
    var o = withPersonal('Uni');
    final id = o.personalTags.single.id;
    o = o.addTag(['n1'], id).addTag(['n1'], 'sonno').removeTag(['n1'], id);
    expect(o.noteTags['n1']!.added, {'sonno'});
    expect(o.noteTags['n1']!.removed, isEmpty);
  });

  test('addTag and removeTag work on several notes', () {
    var o = withPersonal('Uni').setAutoTags('n2', {'lavoro'});
    final id = o.personalTags.single.id;
    o = o.addTag(['n1', 'n2'], id);
    expect(o.visibleTags('n1'), {id});
    expect(o.visibleTags('n2'), {id, 'lavoro'});
    o = o.removeTag(['n1', 'n2'], 'lavoro');
    expect(o.visibleTags('n2'), {id});
    expect(o.noteTags['n1']!.removed, isEmpty);
    expect(o.noteTags['n2']!.removed, {'lavoro'});
  });

  test('removeTag leaves notes that do not show the theme untouched', () {
    final o = Organizer.empty
        .setAutoTags('auto', {'lavoro'})
        .addTag(['added'], 'lavoro')
        .addTag(['other'], 'amore')
        .removeTag(['auto', 'added', 'other', 'none'], 'lavoro');
    expect(o.noteTags.keys, unorderedEquals(['auto', 'added', 'other']));
    expect(o.noteTags['auto']!.removed, {'lavoro'});
    expect(o.noteTags['added']!.removed, {'lavoro'});
    expect(o.noteTags['other']!.removed, isEmpty);
    expect(o.noteTags['other']!.added, {'amore'});
  });

  test('addTag ignores an unknown key', () {
    expect(Organizer.empty.addTag(['n1'], 'nope').noteTags, isEmpty);
  });

  test('addPersonalTag trims, assigns ids and orders by createdAt', () {
    final o = withPersonal(
      '  Università  ',
      now: t1,
    ).addPersonalTag(name: 'Orto', now: t0);
    expect(o.personalTags.map((t) => t.name), ['Orto', 'Università']);
    expect(o.personalTags.map((t) => t.id).toSet(), hasLength(2));
    expect(o.personalTags.first.createdAt, t0);
    expect(() => o.personalTags.clear(), throwsUnsupportedError);
  });

  test('personal tag names: blank, too long and duplicates are rejected', () {
    final o = withPersonal('Uni').addPersonalTag(name: 'Orto', now: t1);
    final orto = o.personalTags.last.id;
    for (final name in ['', '   ', 'x' * 31, 'UNI', '  uni ']) {
      expect(() => o.addPersonalTag(name: name), throwsArgumentError);
      expect(() => o.renamePersonalTag(orto, name), throwsArgumentError);
    }
    expect(personalTagNameMaxLength, 30);
    expect(withPersonal(' ${'x' * 30} ').personalTags, hasLength(1));
  });

  test('renamePersonalTag renames only the target', () {
    final o = withPersonal('Uni').addPersonalTag(name: 'Orto', now: t1);
    final uni = o.personalTags.first;
    final r = o.renamePersonalTag(uni.id, ' UNI ');
    expect(r.personalTags.map((t) => t.name), ['UNI', 'Orto']);
    expect(r.personalTags.first.id, uni.id);
    expect(r.personalTags.first.createdAt, uni.createdAt);
    expect(
      o.renamePersonalTag('missing', 'Mare').personalTags.map((t) => t.name),
      ['Uni', 'Orto'],
    );
  });

  test('deletePersonalTag clears it everywhere', () {
    var o = withPersonal('Uni');
    final id = o.personalTags.single.id;
    o = o.addTag(['n1', 'n2'], id).addTag(['n2'], 'amore').setAutoTags('n3', {
      'lavoro',
    });
    final d = o.deletePersonalTag(id);
    expect(d.personalTags, isEmpty);
    expect(d.noteTags.keys, unorderedEquals(['n2', 'n3']));
    expect(d.visibleTags('n2'), {'amore'});
    expect(d.visibleTags('n3'), {'lavoro'});
  });

  test('pruned drops tags of notes that are not live', () {
    final o = withPersonal('Uni')
        .setAutoTags('n1', {'lavoro'})
        .addTag(['unreadable', 'gone'], 'amore');
    // Unreadable notes are part of the live ids.
    final p = o.pruned({'n1', 'unreadable'});
    expect(p.noteTags.keys, unorderedEquals(['n1', 'unreadable']));
    expect(p.personalTags, hasLength(1));
  });

  test('other operations keep the tags', () {
    final o = withPersonal('Uni')
        .setAutoTags('n1', {'lavoro'})
        .setFavorite(['n1'], true)
        .addAlbum(name: 'Viaggi', emoji: '🌊', color: 0)
        .touched(t1);
    expect(o.personalTags, hasLength(1));
    expect(o.visibleTags('n1'), {'lavoro'});
  });
}
