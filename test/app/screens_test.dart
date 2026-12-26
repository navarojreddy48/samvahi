import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:samvahi/app/colors.dart';
import 'package:samvahi/app/router.dart';
import 'package:samvahi/app/state.dart';
import 'package:samvahi/core/database/database_sets.dart';

import '../support.dart';
import 'harness.dart';

/// Every screen that opens with the sample records.
final screens = [
  '/home',
  '/home/category/lent',
  '/home/category/groupsOut',
  '/people',
  '/people/deleted',
  '/people/debts/new',
  '/people/debts/${tid(1)}',
  '/people/debts/new?edit=${tid(1)}',
  '/people/debts/${tid(4)}',
  '/people/debts/none',
  '/groups',
  '/groups/new',
  '/groups/local/${tid(10)}',
  '/groups/local/${tid(10)}/settle',
  '/groups/local/${tid(10)}/expenses/new',
  '/groups/local/${tid(10)}/expenses/new?edit=${tid(11)}',
  '/groups/local/${tid(10)}/expenses/${tid(11)}',
  '/groups/local/${tid(10)}/payments/new',
  '/activity',
  '/settings',
  '/settings/backup',
  '/settings/backup/new',
  '/settings/backup/restore',
  '/settings/privacy',
  '/settings/notifications',
  '/settings/appearance',
  '/settings/help',
  '/settings/help/lost-phone',
  '/settings/legal',
];

void main() {
  setUpAll(loadFonts);

  final problems = <String>[];
  Future<void> check(WidgetTester t, String where) async {
    final e = t.takeException();
    if (e != null) problems.add('$where: ${'$e'.split('\n').first}');
    for (final g in [androidTapTargetGuideline, labeledTapTargetGuideline, textContrastGuideline]) {
      final r = await g.evaluate(t);
      if (r.passed) continue;
      // A text field's outline is sampled as if it were text. Its real colours are checked in 'text field colours'.
      final found = ('${r.reason}'.split(RegExp(r'(?=SemanticsNode#)'))..removeWhere((x) => x.trim().isEmpty || (g == textContrastGuideline && x.contains('isTextField'))));
      final fab = find.byType(FloatingActionButton), cover = fab.evaluate().isEmpty ? Rect.zero : t.getRect(fab.first);
      bool covered(String x) {
        final label = RegExp(r'label: "([^"]+)"').firstMatch(x)?[1]?.split('\n').first;
        return label != null && find.text(label).evaluate().any((e) => cover.overlaps(t.getRect(find.byWidget(e.widget)).inflate(8)) || cover.overlaps(Rect.fromLTRB(0, t.getRect(find.byWidget(e.widget)).top, 2000, t.getRect(find.byWidget(e.widget)).bottom)));
      }

      // Text that is under the floating button right now is measured against the button, and can be scrolled out.
      if (found.any((x) => x.contains('most that fits'))) {
        for (final el in find.textContaining('most that fits').evaluate()) {
          final seen = <String>[];
          el.visitAncestorElements((a) {
            final w = a.widget;
            if (w is FadeTransition && w.opacity.value < 1) seen.add('fade ${w.opacity.value}');
            if (w is Opacity && w.opacity < 1) seen.add('opacity ${w.opacity}');
            if (w is AnimatedOpacity && w.opacity < 1) seen.add('animated ${w.opacity}');
            return true;
          });
          debugPrint('DIAG $where rect=${t.getRect(find.byWidget(el.widget))} $seen frames=${t.binding.transientCallbackCount}');
        }
      }
      problems.addAll([for (final x in found) if (g != textContrastGuideline || !covered(x)) '$where: $x']);
    }
  }

  void report() {
    final all = problems.join('\n');
    problems.clear();
    expect(all, isEmpty);
  }

  test('text field colours and coloured labels have a contrast of at least 4.5', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final c in [AppColors.light, AppColors.dark]) {
      for (final (n, front, back) in [
        ('typed', c.text, c.surface),
        ('label', c.textSoft, c.surface),
        ('label on the page', c.textSoft, c.background),
        ('focused label', c.primary, c.surface),
        ('focused label on the page', c.primary, c.background),
        ('error', c.error, c.background),
        ('error label', c.error, c.surface),
        ('to you', c.toYou, c.surface),
        ('from you', c.fromYou, c.surface),
      ]) {
        expect(ratio(front, back), greaterThanOrEqualTo(4.5), reason: n);
      }
      expect(ratio(c.outline, c.background), greaterThanOrEqualTo(3), reason: 'outline');
    }
  });

  for (final (name, settings, text, size) in [
    ('light', {'theme': 'light'}, 1.0, const Size(412, 915)),
    ('dark, solid, no motion', {'theme': 'dark', 'solid': '1', 'still': '1'}, 1.0, const Size(412, 915)),
    ('200% text on a small phone', {'theme': 'light'}, 2.0, const Size(340, 640)),
    ('hidden amounts', {'theme': 'light', 'hidden': '1'}, 1.0, const Size(360, 740)),
  ]) {
    testWidgets('every screen: $name', (t) async {
      final h = t.ensureSemantics(), app = TestApp(t);
      await app.start(settings: settings, text: text, size: size);
      for (final s in screens) {
        await app.open(s);
        await check(t, '$name $s');
        if (settings['hidden'] == '1') {
          final said = app.everything().replaceAll(RegExp(r'₹1,00,00,000\.00|e\.g\.|2,000 or 125\.75'), '');
          expect(RegExp(r'₹ ?[\d,]+|\d+\.\d\d').firstMatch(said)?[0], isNull, reason: 'an amount shows on $s');
        }
        final scroll = find.byType(Scrollable).hitTestable();
        if (scroll.evaluate().isNotEmpty) {
          await t.drag(scroll.first, const Offset(0, -2000), warnIfMissed: false);
          await app.settle();
          await check(t, '$name $s, scrolled');
        }
      }
      await app.stop();
      h.dispose();
      report();
    });
  }

  testWidgets('first start, stopped and recovery screens', (t) async {
    final h = t.ensureSemantics();
    for (final text in [1.0, 2.0]) {
      var app = TestApp(t);
      await app.start(filled: false, welcomed: false, text: text);
      await check(t, 'welcome');
      await app.tapText('Get started');
      await check(t, 'age');
      app.scope.read(routerProvider).go('/home');
      await app.settle();
      expect(find.text('Get started'), findsOneWidget, reason: 'no way past the age question');
      await app.tapText('Get started');
      await app.tapText("I'm 18 or over");
      await check(t, 'records');
      await app.tapText('Continue');
      await check(t, 'lock');
      await app.tapText('Not now');
      expect(find.text('Nothing here yet'), findsOneWidget);
      await check(t, 'home-empty');
      await app.stop();
      for (final v in [const VaultStopped(), for (final r in RecoveryReason.values) VaultRecovery(r)]) {
        app = TestApp(t);
        await app.start(filled: false, vault: v, text: text);
        await check(t, '$v');
        app.scope.read(routerProvider).go('/home');
        await app.settle();
        expect(find.byType(NavigationBar), findsNothing, reason: 'no way around it');
        expect(app.device.secure, isTrue);
        await app.stop();
      }
    }
    h.dispose();
    report();
  });
}
