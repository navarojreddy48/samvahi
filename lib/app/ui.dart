import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../core/common/day.dart';
import '../core/money/paise.dart';
import '../l10n/app_localizations.dart';
import 'colors.dart';
import 'state.dart';
import 'theme.dart';

extension AppContext on BuildContext {
  AppLocalizations get t => AppLocalizations.of(this);
  AppColors get colors => AppColors.of(this);
  TextTheme get text => Theme.of(this).textTheme;
  void say(String message) => ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  /// A short message with Undo, for what was just saved, deleted or removed. It names no one and no amount.
  void sayUndo(String message, Future<void> Function() undo) => undoSayer()(message, undo);

  /// The same, taken before a change is made: the change may remove the widget this context belongs to.
  void Function(String message, Future<void> Function() undo) undoSayer() {
    final messenger = ScaffoldMessenger.of(this), label = t.undo, failed = t.undoFailed;
    return (message, undo) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(message),
        persist: false, // With an action it would otherwise stay until dismissed.
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: label,
          onPressed: () async {
            try {
              await undo();
            } on Object {
              // Refused by a rule, or the records were closed meanwhile.
              messenger.showSnackBar(SnackBar(content: Text(failed)));
            }
          },
        ),
      ));
  }
}

String showDay(String day, DateTime now) => showDate(dateOf(day), now);
String showDate(DateTime d, DateTime now) => DateFormat(d.year == now.year ? 'd MMM' : 'd MMM yyyy', 'en_IN').format(d);
String showTime(DateTime d) => DateFormat('h:mm a', 'en_IN').format(d);

/// An amount for use inside a sentence. Follows the hide setting, so messages can't reveal it (FR-06).
String moneyText(WidgetRef ref, int paise) => ref.watch(prefsProvider.select((p) => p.hidden)) ? hiddenMoney : formatRupees(paise);
const hiddenMoney = '₹ ••••';

enum Tone {
  neutral,
  confirmed,
  toYou,
  fromYou,
  pending,
  error;

  Color color(AppColors c) => switch (this) {
    neutral => c.neutral,
    confirmed => c.confirmed,
    toYou => c.toYou,
    fromYou => c.fromYou,
    pending => c.pending,
    error => c.error,
  };
  Color soft(AppColors c) => switch (this) {
    neutral => c.neutralSoft,
    confirmed => c.confirmedSoft,
    toYou => c.toYouSoft,
    fromYou => c.fromYouSoft,
    pending => c.pendingSoft,
    error => c.errorSoft,
  };
}

/// The only widget that draws an amount. Hidden amounts are also hidden from screen readers.
class Amount extends ConsumerWidget {
  const Amount(this.paise, {super.key, this.tone, this.style, this.struck = false});
  final int paise;
  final Tone? tone;
  final TextStyle? style;

  /// For removed entries. The words beside it also say so.
  final bool struck;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(prefsProvider.select((p) => p.hidden));
    return Text(
      hidden ? hiddenMoney : formatRupees(paise),
      semanticsLabel: hidden ? context.t.amountHidden : null,
      style: (style ?? context.text.titleMedium!).copyWith(color: tone?.color(context.colors), decoration: struck ? TextDecoration.lineThrough : null),
    );
  }
}

/// Shows parts of a total. While amounts are hidden, every strip looks the same, so its shape says nothing.
class BalanceStrip extends ConsumerWidget {
  const BalanceStrip(this.parts, {super.key});
  final List<(int, Tone)> parts;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(prefsProvider.select((p) => p.hidden)), total = parts.fold(0, (a, p) => a + p.$1), c = context.colors;
    final shown = hidden || total == 0 ? [(1, c.outlineSoft)] : [for (final (v, t) in parts) if (v > 0) ((v * 1000 ~/ total).clamp(20, 1000), t.color(c))];
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.m),
        child: Row(
          spacing: 3,
          children: [
            for (final (flex, color) in shown)
              Expanded(
                flex: flex,
                child: Container(height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999))),
              ),
          ],
        ),
      ),
    );
  }
}

/// A word with an icon. Color is never the only sign.
class Tag extends StatelessWidget {
  const Tag(this.icon, this.label, {super.key, this.tone = Tone.neutral});
  final IconData icon;
  final String label;
  final Tone tone;

  static Tag private(BuildContext c) => Tag(Icons.lock_outline, c.t.labelPrivate);
  static Tag local(BuildContext c) => Tag(Icons.phone_android, c.t.labelLocal);
  static Tag mine(BuildContext c) => Tag(Icons.edit_outlined, c.t.labelMine);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(color: tone.soft(context.colors), borderRadius: BorderRadius.circular(999)),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Icon(icon, size: 16, color: tone.color(context.colors)),
        Flexible(child: Text(label, style: context.text.labelMedium!.copyWith(color: tone.color(context.colors)))),
      ],
    ),
  );
}

class Tags extends StatelessWidget {
  const Tags(this.tags, {super.key});
  final List<Widget> tags;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.only(top: Space.s), child: Wrap(spacing: 6, runSpacing: 6, children: tags));
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(Space.l), child: child));
}

/// A frosted, see-through surface with a light edge. Solid when the person asks for less transparency or more contrast.
class Glass extends ConsumerWidget {
  const Glass({super.key, required this.child, this.radius = BorderRadius.zero, this.shadow = false, this.bar = false});
  final Widget child;
  final BorderRadius radius;
  final bool shadow;

  /// A bar across the top has a line under it only.
  final bool bar;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.colors, solid = ref.watch(prefsProvider.select((p) => p.solid)) || MediaQuery.highContrastOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final edge = BorderSide(color: dark ? Colors.white.withValues(alpha: .14) : c.outlineSoft, width: 1);
    final surface = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: bar ? null : radius,
        color: c.glass.withValues(alpha: solid ? 1 : .84),
        border: bar ? Border(bottom: edge) : Border.fromBorderSide(edge),
      ),
      child: child,
    );
    final clipped = ClipRRect(borderRadius: bar ? BorderRadius.zero : radius, child: solid ? surface : BackdropFilter(filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24), child: surface));
    if (!shadow) return clipped;
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: [BoxShadow(color: Theme.of(context).colorScheme.shadow, blurRadius: 24, offset: const Offset(0, 8))]),
      child: clipped,
    );
  }
}

/// The soft wash of colour behind a page, which the frosted surfaces pick up.
class Backdrop extends StatelessWidget {
  const Backdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return AnnotatedRegion(
      value: barStyle(Theme.of(context).brightness),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: c.background,
          gradient: LinearGradient(begin: Alignment.topCenter, end: const Alignment(0, -.2), colors: [Color.alphaBlend(c.highlight.withValues(alpha: .16), c.background), c.background]),
        ),
        child: child,
      ),
    );
  }
}

/// Sinks a little while pressed. Still when motion is turned down.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child});
  final Widget child;
  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  bool _down = false;
  void _set(bool down) {
    if (mounted && down != _down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(scale: _down && !still ? .97 : 1, duration: still ? Duration.zero : const Duration(milliseconds: 120), curve: Curves.easeOut, child: widget.child),
    );
  }
}

/// An icon on a rounded, slightly raised square.
class IconTile extends StatelessWidget {
  const IconTile({super.key, this.icon, this.initial, this.tone = Tone.neutral, this.size = 40});
  final IconData? icon;
  final String? initial;
  final Tone tone;
  final double size;
  @override
  Widget build(BuildContext context) {
    final c = context.colors, soft = tone.soft(c);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * .3),
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color.alphaBlend(Colors.white.withValues(alpha: .1), soft), soft]),
        border: Border.all(color: tone.color(c).withValues(alpha: .18), width: 1),
      ),
      child: icon != null ? Icon(icon, size: size * .52, color: tone.color(c)) : Text(initial!, textScaler: TextScaler.noScaling, style: context.text.labelLarge!.copyWith(color: tone.color(c))),
    );
  }
}

/// Rows in one card, with lines between them.
class RowCard extends StatelessWidget {
  const RowCard(this.rows, {super.key});
  final List<Widget> rows;
  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(indent: r is InfoRow && (r.icon != null || r.initials != null) ? Space.l + 40 + Space.m : Space.l),
          r,
        ],
      ],
    ),
  );
}

/// One row: icon or initials, words, and an amount. The amount moves below the words when text is large.
class InfoRow extends StatelessWidget {
  const InfoRow({super.key, this.icon, this.initials, this.tone = Tone.neutral, required this.title, this.subtitle, this.trailing, this.tags = const [], this.onTap});
  final IconData? icon;
  final String? initials;
  final Tone tone;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> tags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.colors, big = MediaQuery.textScalerOf(context).scale(16) > 21, i = initials;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: context.text.titleSmall),
        if (subtitle != null) Text(subtitle!, style: context.text.bodySmall),
        if (tags.isNotEmpty) Tags(tags),
        if (big && trailing != null) Padding(padding: const EdgeInsets.only(top: 4), child: trailing),
      ],
    );
    final row = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 68),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: Space.m),
        child: Row(
          spacing: Space.m,
          children: [
            if (icon != null || i != null)
              ExcludeSemantics(child: IconTile(icon: icon, initial: i?.trim().characters.take(1).toString().toUpperCase(), tone: tone)),
            Expanded(child: words),
            if (!big && trailing != null) trailing!,
            if (onTap != null && trailing == null) Icon(Icons.arrow_forward_ios_rounded, size: 16, color: c.outline),
          ],
        ),
      ),
    );
    return onTap == null ? MergeSemantics(child: row) : Pressable(child: MergeSemantics(child: Semantics(button: true, child: InkWell(onTap: onTap, child: row))));
  }
}

class SwitchRow extends StatelessWidget {
  const SwitchRow({super.key, required this.title, this.subtitle, required this.value, required this.onChanged});
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: Text(title, style: context.text.titleSmall),
    subtitle: subtitle == null ? null : Text(subtitle!, style: context.text.bodySmall),
    value: value,
    onChanged: onChanged,
    contentPadding: const EdgeInsets.symmetric(horizontal: Space.l, vertical: 4),
  );
}

/// An explanation with an icon and heading.
class Note extends StatelessWidget {
  const Note(this.tone, this.icon, this.title, this.body, {super.key, this.action, this.onAction});
  final Tone tone;
  final IconData icon;
  final String title, body;
  final String? action;
  final VoidCallback? onAction;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.l),
    decoration: BoxDecoration(color: tone.soft(context.colors), borderRadius: BorderRadius.circular(Radii.card), border: Border.all(color: tone.color(context.colors).withValues(alpha: .2), width: 1)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: Space.m,
      children: [
        ExcludeSemantics(child: Icon(icon, color: tone.color(context.colors))),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: context.text.titleSmall),
              Text(body, style: context.text.bodyMedium),
              if (action != null) TextButton(onPressed: onAction, style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: tone.color(context.colors)), child: Text(action!)),
            ],
          ),
        ),
      ],
    ),
  );
}

class Heading extends StatelessWidget {
  const Heading(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.l, left: 6),
    child: Align(alignment: Alignment.centerLeft, child: Semantics(header: true, container: true, child: Text(text, style: context.text.titleLarge))),
  );
}

class Soft extends StatelessWidget {
  const Soft(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(text, style: context.text.bodySmall));
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.icon, this.title, this.body, {super.key});
  final IconData icon;
  final String title, body;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: Space.l),
    child: Column(
      spacing: Space.s,
      children: [
        ExcludeSemantics(child: IconTile(icon: icon, tone: Tone.confirmed, size: 76)),
        const SizedBox(height: Space.s),
        Semantics(header: true, child: Text(title, style: context.text.titleLarge, textAlign: TextAlign.center)),
        Text(body, style: context.text.bodySmall, textAlign: TextAlign.center),
      ],
    ),
  );
}

/// Hides or shows every amount in the app.
class HideButton extends ConsumerWidget {
  const HideButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hidden = ref.watch(prefsProvider.select((p) => p.hidden));
    return IconButton(
      tooltip: hidden ? context.t.showAmounts : context.t.hideAmounts,
      icon: Icon(hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined),
      onPressed: () => ref.read(prefsProvider.notifier).set('hidden', !hidden),
    );
  }
}

/// A screen: title, scrolling content, and buttons that stay in reach. With large text the buttons scroll too.
class AppPage extends StatelessWidget {
  const AppPage({super.key, this.title, this.subtitle, this.actions = const [], required this.children, this.buttons = const [], this.close = false, this.back = true, this.secure = false, this.floating});
  final String? title, subtitle;
  final List<Widget> actions, children, buttons;
  final bool close, back, secure;
  final Widget? floating;

  @override
  Widget build(BuildContext context) {
    final big = MediaQuery.textScalerOf(context).scale(16) > 21;
    final bar = [for (final b in buttons) SizedBox(width: double.infinity, child: b)];
    // The first screens have a large title that scrolls with the page; screens opened from them have a small centred one.
    final large = title != null && !back;
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      appBar: title == null
          ? null
          : AppBar(
              automaticallyImplyLeading: false,
              leading: !back
                  ? null
                  : close
                  ? CloseButton(onPressed: () => Navigator.maybePop(context))
                  : const BackButton(),
              toolbarHeight: MediaQuery.textScalerOf(context).scale(56).clamp(56, 110),
              // The first screens have no bar to see: only their buttons sit above the large title.
              flexibleSpace: large ? null : const Glass(bar: true, child: SizedBox.expand()),
              title: large
                  ? null
                  : Column(
                      children: [
                        Text(title!, textAlign: TextAlign.center, maxLines: subtitle == null ? 2 : 1, overflow: TextOverflow.ellipsis),
                        if (subtitle != null) Text(subtitle!, style: context.text.labelMedium!.copyWith(color: context.colors.textSoft), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ],
                    ),
              actions: actions,
            ),
      floatingActionButton: floating == null
          ? null
          : Builder(
              // The tab bar overlaps the page so that it can be translucent. This keeps the button above it.
              builder: (_) => Padding(padding: EdgeInsets.only(bottom: (MediaQuery.paddingOf(context).bottom - MediaQuery.viewPaddingOf(context).bottom).clamp(0, 200)), child: floating),
            ),
      bottomNavigationBar: bar.isEmpty || big
          ? null
          : SafeArea(
              child: Padding(
                padding: EdgeInsets.fromLTRB(Space.l, Space.s, Space.l, Space.l + MediaQuery.viewInsetsOf(context).bottom),
                child: Column(mainAxisSize: MainAxisSize.min, spacing: Space.s, children: bar),
              ),
            ),
      body: Builder(
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(Space.l, title == null ? MediaQuery.paddingOf(context).top + Space.xl : (large ? 0 : Space.s), Space.l, MediaQuery.paddingOf(context).bottom + (floating == null ? Space.xl : 96)),
          children: [
            if (large)
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, Space.l),
                child: Semantics(header: true, child: Text(title!, style: context.text.displaySmall)),
              ),
            for (final c in children) Padding(padding: const EdgeInsets.only(bottom: Space.m), child: c),
            if (big)
              for (final b in bar) Padding(padding: const EdgeInsets.only(top: Space.s), child: b),
          ],
        ),
      ),
    );
    final washed = Backdrop(child: page);
    return secure ? SecurePage(child: washed) : washed;
  }
}

/// Blocks screenshots while it is open.
class SecurePage extends ConsumerStatefulWidget {
  const SecurePage({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<SecurePage> createState() => _SecurePageState();
}

class _SecurePageState extends ConsumerState<SecurePage> {
  late final _pages = ref.read(securePagesProvider.notifier);
  @override
  void initState() {
    super.initState();
    Future.microtask(_pages.enter);
  }

  @override
  void dispose() {
    Future.microtask(_pages.leave);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Opens a sheet. Its content scrolls, moves above the keyboard, and works with large text.
Future<T?> showSheet<T>(BuildContext context, {required String title, required List<Widget> Function(BuildContext) children, List<Widget> Function(BuildContext)? buttons}) =>
    showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      builder: (context) => SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Space.xl, 0, Space.xl, Space.xl + MediaQuery.viewInsetsOf(context).bottom + MediaQuery.paddingOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: Space.m,
          children: [Semantics(header: true, child: Text(title, style: context.text.titleLarge)), ...children(context), ...?buttons?.call(context)],
        ),
      ),
    );

/// A yes or no question. Returns true only when the first button is pressed.
Future<bool> askSheet(BuildContext context, {required String title, required String body, required String yes, String? no, bool danger = false, List<Widget> extra = const []}) async =>
    await showSheet<bool>(
      context,
      title: title,
      children: (c) => [Text(body, style: c.text.bodyLarge), ...extra],
      buttons: (c) => [
        FilledButton(style: danger ? dangerStyle(c) : null, onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        OutlinedButton(onPressed: () => Navigator.pop(c, false), child: Text(no ?? c.t.cancel)),
      ],
    ) ??
    false;

ButtonStyle dangerStyle(BuildContext c) => FilledButton.styleFrom(backgroundColor: c.colors.error, foregroundColor: Theme.of(c).colorScheme.onError);

/// Reads an amount that the user types. What is being typed stays visible even when amounts are hidden.
class AmountField extends StatelessWidget {
  const AmountField(this.controller, {super.key, this.error, this.helper, this.onChanged, this.autofocus = false});
  final TextEditingController controller;
  final String? error, helper;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  /// What a typed sum comes to, or null for a plain or unfinished amount.
  static String? _sum(String text) {
    if (!text.contains(RegExp(r'[+\-−]'))) return null;
    try {
      return '= ${formatRupees(parseRupees(text))}';
    } on RuleRefused {
      return null;
    }
  }

  void _type(String sign) {
    final text = controller.text + sign;
    controller.value = TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length));
    onChanged?.call(text);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: controller,
    builder: (context, value, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.xs, children: [TextField(
      controller: controller,
      autofocus: autofocus,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      enableSuggestions: false,
      autocorrect: false,
      style: context.text.headlineSmall,
      decoration: InputDecoration(
        labelText: context.t.amount,
        prefixText: '₹ ',
        helperText: _sum(value.text) ?? helper,
        errorText: error,
      ),
    ),
      // The number keyboard has no plus or minus on many phones.
      Wrap(
        alignment: WrapAlignment.end,
        spacing: Space.s,
        children: [
          for (final (sign, name) in [('+', context.t.addNumber), ('−', context.t.takeAway)])
            OutlinedButton(onPressed: () => _type(sign), child: Text(sign, semanticsLabel: name)),
        ],
      ),
    ]),
  );
}

class WordsField extends StatelessWidget {
  const WordsField(this.controller, this.label, {super.key, this.helper, this.error, this.max = maxName, this.lines = 1, this.onChanged});
  final TextEditingController controller;
  final String label;
  final String? helper, error;
  final int max, lines;
  final ValueChanged<String>? onChanged;
  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    maxLength: max,
    maxLines: lines,
    onChanged: onChanged,
    enableSuggestions: false, // Names and notes aren't offered to the keyboard for learning.
    textCapitalization: TextCapitalization.sentences,
    decoration: InputDecoration(labelText: label, helperText: helper, errorText: error, counterText: ''),
  );
}

class DayField extends ConsumerWidget {
  const DayField({super.key, required this.label, required this.day, required this.onPicked, this.first, this.future = false, this.onClear, this.error, this.compact = false});
  final bool compact;
  final String label;
  final String? day, first, error;
  final bool future;
  final ValueChanged<String> onPicked;
  final VoidCallback? onClear;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider)(), last = future ? DateTime(now.year + 30) : now, start = first == null ? DateTime(2000) : dateOf(first!);
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () async {
            var from = day == null ? now : dateOf(day!);
            if (from.isBefore(start)) from = start;
            if (from.isAfter(last)) from = last;
            final d = await showDatePicker(context: context, initialDate: from, firstDate: start, lastDate: last);
            if (d != null) onPicked(dayOf(d));
          },
          child: InputDecorator(
            isEmpty: day == null,
            decoration: InputDecoration(
              labelText: label,
              errorText: error,
              prefixIcon: compact ? null : const Icon(Icons.calendar_today_outlined),
              suffixIcon: onClear == null || day == null ? null : IconButton(tooltip: context.t.clear, icon: const Icon(Icons.close), onPressed: onClear),
            ),
            child: day == null ? null : Text(showDay(day!, DateTime(0))),
          ),
        ),
      ),
    );
  }
}

/// A day with its time of day, when one was kept.
String showWhen(String day, String? time, DateTime now) =>
    time == null ? showDay(day, now) : '${showDay(day, now)}, ${showTime(DateTime.parse('${day}T$time'))}';

class TimeField extends StatelessWidget {
  const TimeField({super.key, required this.time, required this.onPicked, this.compact = false});
  final bool compact;
  final String? time;
  final ValueChanged<String> onPicked;
  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () async {
          final from = time == null ? TimeOfDay.now() : TimeOfDay.fromDateTime(DateTime.parse('2000-01-01T$time'));
          final picked = await showTimePicker(context: context, initialTime: from);
          if (picked != null) onPicked(clockOf(DateTime(2000, 1, 1, picked.hour, picked.minute)));
        },
        child: InputDecorator(
          isEmpty: false,
          decoration: InputDecoration(labelText: context.t.timeLabel, prefixIcon: compact ? null : const Icon(Icons.schedule_outlined)),
          child: Text(time == null ? context.t.timeNotSet : showTime(DateTime.parse('2000-01-01T$time'))),
        ),
      ),
    ),
  );
}

/// A day and its time side by side, or one above the other when the text is very large. Give both fields compact.
class DayTimeRow extends StatelessWidget {
  const DayTimeRow(this.day, this.time, {super.key});
  final Widget day, time;
  @override
  Widget build(BuildContext context) => MediaQuery.textScalerOf(context).scale(10) > 13
      ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: Space.m, children: [day, time])
      : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: Space.s, children: [Expanded(flex: 3, child: day), Expanded(flex: 2, child: time)]);
}

/// Explains a refused rule in plain words. Limits follow the hide setting.
String ruleText(BuildContext context, WidgetRef ref, RuleRefused e) {
  final t = context.t, limit = e.limit == null ? '' : (ref.read(prefsProvider).hidden ? hiddenMoney : formatRupees(e.limit!));
  return switch (e.code) {
    RuleCode.amountInvalid => t.errAmountInvalid,
    RuleCode.amountTooSmall => t.errAmountSmall,
    RuleCode.amountTooLarge => t.errAmountLarge(formatRupees(maxEntry)),
    RuleCode.totalTooLarge => t.errTotalLarge,
    RuleCode.moreThanOwed => e.limit == 0 ? t.errNothingOwed : t.errMoreThanOwed(limit),
    RuleCode.belowRepaid => t.errBelowRepaid(limit),
    RuleCode.splitTooSmall => t.errSplitSmall,
    RuleCode.futureDate => t.errFutureDate,
    RuleCode.dueBeforeDate => t.errDueBefore,
    RuleCode.textRequired => t.errRequired,
    RuleCode.textTooLong => t.errTooLong,
    RuleCode.notAMember => t.errChoosePeople,
    RuleCode.samePerson => t.errSamePerson,
    RuleCode.duplicateName => t.errDuplicateName,
    RuleCode.outdated => t.errOutdated,
    RuleCode.reusedId || RuleCode.notFound => t.errNotFound,
  };
}

/// The user chose to go back to the form. Not an error.
class StayOnForm implements Exception {
  const StayOnForm();
}

/// Runs a save once, however often the button is pressed. Returns the refused rule, if any.
mixin SaveOnce<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  bool saving = false;
  RuleRefused? refused;

  Future<bool> save(Future<void> Function() body) async {
    if (saving) return false;
    setState(() {
      saving = true;
      refused = null;
    });
    try {
      await body();
      return true;
    } on RuleRefused catch (e) {
      if (mounted) setState(() => refused = e);
      return false;
    } on StayOnForm {
      return false;
    } on Exception {
      if (mounted) context.say(context.t.errStorage);
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  static const _amountCodes = {RuleCode.amountInvalid, RuleCode.amountTooSmall, RuleCode.amountTooLarge, RuleCode.totalTooLarge, RuleCode.moreThanOwed, RuleCode.belowRepaid, RuleCode.splitTooSmall};
  String? get amountError => refused != null && _amountCodes.contains(refused!.code) ? ruleText(context, ref, refused!) : null;
  String? errorFor(Set<RuleCode> codes) => refused != null && codes.contains(refused!.code) ? ruleText(context, ref, refused!) : null;
}

/// Shows a stream's value, or why it can't be shown.
class Loaded<T> extends StatelessWidget {
  const Loaded(this.value, this.builder, {super.key});
  final AsyncValue<T> value;
  final Widget Function(T) builder;
  @override
  Widget build(BuildContext context) => switch (value) {
    AsyncData(:final value) => builder(value),
    AsyncError() => Padding(padding: const EdgeInsets.all(Space.l), child: Note(Tone.error, Icons.error_outline, context.t.cantShow, context.t.cantShowBody)),
    _ => Center(child: Padding(padding: const EdgeInsets.all(48), child: CircularProgressIndicator(semanticsLabel: context.t.loading))),
  };
}

/// Two or three choices side by side, or stacked when text is large.
class Choice<T> extends StatelessWidget {
  const Choice({super.key, required this.value, required this.options, required this.onChanged});
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.s,
    runSpacing: 4,
    children: [for (final MapEntry(key: k, value: label) in options.entries) ChoiceChip(label: Text(label), selected: k == value, onSelected: (_) => onChanged(k))],
  );
}
