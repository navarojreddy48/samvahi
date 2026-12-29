import 'package:barcode/barcode.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'state.dart';
import 'theme.dart';
import 'ui.dart';

/// What a Samvahi QR code holds: the kind of code ('p' a person, 'a' a shared account, 'g' a group), then the code.
String qrData(String kind, String code) => 'samvahi:$kind:$code';

/// The code in what was scanned, or null when it is some other QR code.
String? codeInQr(String scanned, String kind) => scanned.startsWith('samvahi:$kind:') ? scanned.substring('samvahi:$kind:'.length) : null;

/// Black on white in both themes, so any camera reads it.
class QrView extends StatelessWidget {
  const QrView(this.data, {super.key});
  final String data;
  @override
  Widget build(BuildContext context) => Center(
    child: Semantics(
      label: context.t.qrCode,
      image: true,
      child: Container(
        color: const Color(0xFFFFFFFF),
        padding: const EdgeInsets.all(Space.l),
        child: SizedBox.square(dimension: 200, child: CustomPaint(painter: _QrPainter(data))),
      ),
    ),
  );
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.data);
  final String data;
  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = const Color(0xFF000000);
    for (final e in Barcode.qrCode().make(data, width: size.width, height: size.height)) {
      // A hair wider, so that no seam shows between neighbouring squares.
      if (e is BarcodeBar && e.black) canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width + 0.3, e.height + 0.3), ink);
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}

/// Opens the phone's QR scanner. [found] is given the code, [problem] what to say when there is none.
class ScanButton extends ConsumerWidget {
  const ScanButton(this.kind, {super.key, required this.found, required this.problem});
  final String kind;
  final void Function(String code) found;
  final void Function(String message) problem;
  @override
  Widget build(BuildContext context, WidgetRef ref) => OutlinedButton.icon(
    icon: const Icon(Icons.qr_code_scanner),
    label: Text(context.t.scanQr),
    onPressed: () async {
      final t = context.t, scanned = await ref.read(deviceProvider).scanCode();
      if (scanned == null || !context.mounted) return; // Closed without scanning.
      final code = codeInQr(scanned, kind);
      if (code == null) {
        problem(scanned.isEmpty ? t.scanFailed : t.notThatQr);
      } else {
        found(code);
      }
    },
  );
}
