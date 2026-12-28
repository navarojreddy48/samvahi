import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/state.dart';
import '../../app/ui.dart';
import '../../core/common/day.dart';
import '../../core/security/device.dart';
import '../../l10n/app_localizations.dart';
import 'reports.dart';
import 'table_files.dart';

typedef Settlement = ({String? group, String from, String to, int paise});

/// The bottom part of a shared file: the fewest payments that would clear what is owed. An empty row starts a new part.
List<List<String>> settleRows(AppLocalizations t, List<Settlement> ways) {
  final grouped = ways.any((w) => w.group != null);
  return [
    const [],
    if (ways.isEmpty)
      [t.settleNothing]
    else ...[
      [if (grouped) t.group, t.settleWho, t.settleTo, t.csvAmount],
      for (final w in ways) [if (grouped) w.group ?? '', w.from, w.to, csvAmount(w.paise)],
      const [],
      [t.suggestionNotPaid],
    ],
  ];
}

enum _Way { pdf, excel, savePdf, saveExcel, saveCsv }

/// Offers [rows] as a PDF or Excel file, to send to someone or to keep. The first row is the heading.
Future<void> shareTable(BuildContext context, WidgetRef ref, {required String title, required String file, required Future<List<List<String>>> Function() rows}) async {
  final t = context.t, messenger = ScaffoldMessenger.of(context);
  final way = await showSheet<_Way>(
    context,
    title: t.shareReport,
    children: (c) => [
      RowCard([
        InfoRow(icon: Icons.picture_as_pdf_outlined, title: t.sharePdf, onTap: () => Navigator.pop(c, _Way.pdf)),
        InfoRow(icon: Icons.table_chart_outlined, title: t.shareExcel, onTap: () => Navigator.pop(c, _Way.excel)),
        InfoRow(icon: Icons.download_outlined, title: t.savePdf, onTap: () => Navigator.pop(c, _Way.savePdf)),
        InfoRow(icon: Icons.download_outlined, title: t.saveExcel, onTap: () => Navigator.pop(c, _Way.saveExcel)),
        InfoRow(icon: Icons.download_outlined, title: t.exportCsv, onTap: () => Navigator.pop(c, _Way.saveCsv)),
      ]),
    ],
  );
  if (way == null || !context.mounted) return;
  if (!await askSheet(context, title: t.shareReport, body: t.exportWarning, yes: t.exportAnyway, no: t.cancel)) return;
  final device = ref.read(deviceProvider), vault = ref.read(vaultProvider.notifier), today = dayOf(ref.read(clockProvider)());
  final send = way == _Way.pdf || way == _Way.excel;
  final kind = switch (way) { _Way.pdf || _Way.savePdf => 'pdf', _Way.excel || _Way.saveExcel => 'xlsx', _Way.saveCsv => 'csv' };
  File? out;
  var result = FileResult.failed;
  try {
    final table = await rows();
    final folder = await vault.workFolder();
    out = File(p.join(folder.path, 'samvahi-$file-$today.$kind'));
    out.writeAsBytesSync(
      switch (kind) {
        'pdf' => await pdfOf(title, today, table, regular: await rootBundle.load('assets/fonts/roboto-regular.ttf'), medium: await rootBundle.load('assets/fonts/roboto-medium.ttf')),
        'xlsx' => xlsxOf(table),
        _ => utf8.encode(csvOf(table)),
      },
      flush: true,
    );
    result = send ? await device.share(out.path) : await device.saveFile(out.path, p.basename(out.path));
  } on Exception {
    result = FileResult.failed;
  } finally {
    // The unencrypted copy inside the app is never left behind.
    if (out != null && out.existsSync()) out.deleteSync();
  }
  // The phone's own share sheet shows what happened.
  if (result == FileResult.cancelled || (send && result == FileResult.done)) return;
  messenger.showSnackBar(SnackBar(content: Text(result == FileResult.done ? t.exported : t.exportFailed)));
}

/// The share icon for a page's top bar.
class ShareButton extends ConsumerWidget {
  const ShareButton({super.key, required this.title, required this.file, required this.rows});
  final String title, file;
  final Future<List<List<String>>> Function() rows;
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      IconButton(tooltip: context.t.shareReport, icon: const Icon(Icons.ios_share), onPressed: () => shareTable(context, ref, title: title, file: file, rows: rows));
}
