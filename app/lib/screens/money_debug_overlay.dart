import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../money/money_logic.dart';
import '../money/money_watcher.dart';
import '../theme/ain_theme.dart';

/// شاشة التشخيص المؤقتة فوق الكاميرا (قرار 29): **نسخة debug بس**، وبتتشال قبل التسليم.
/// مربع كل ورقة وفئتها وثقتها ومتوسطها، وسبب السكوت، ووقت كل جزء، وCPU ولا GPU.
/// كله من الذاكرة: مفيش صور بتتحفظ ومفيش حاجة بتتكتب في السجل.
/// الضغط على الكاميرا بيعدّي من تحتها (الإعادة شغالة)، ما عدا زرار CPU/GPU.
class MoneyDebugOverlay extends StatelessWidget {
  const MoneyDebugOverlay({super.key, required this.money});

  final MoneyWatcher money;

  @override
  Widget build(BuildContext context) {
    final s = AppStrings.of(context);
    final d = money.diagnostics;
    return ListenableBuilder(
      listenable: d,
      builder: (context, _) {
        final classes = money.logic.settings.classes;
        final needed = money.logic.settings.averageFrames;
        final lines = <String>[
          s.diagTimes(_ms(d.prepare), _ms(d.model), _ms(d.logic), _ms(d.speech), _ms(d.frameGap)),
          s.diagBackend(d.usingGpu ? 'GPU' : 'CPU', '${money.logic.settings.threads}'),
          if (d.gpuFailed) s.diagGpuFailed,
          s.diagQuiet(_quiet(s, d.quiet)),
          for (final b in d.bills)
            s.diagBill(
              '${b.id}',
              b.classIndex < classes.length ? classes[b.classIndex].id : '?',
              b.seenNow ? b.confidence.toStringAsFixed(2) : '-',
              b.average?.toStringAsFixed(2) ?? '-',
              '${b.frames}',
              '$needed',
            ),
        ];
        return Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: CustomPaint(key: const Key('debug-boxes'), painter: _BoxesPainter(d.bills)),
                ),
              ),
            ),
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                key: const Key('debug-panel'),
                width: double.infinity,
                color: AinColors.overlay,
                padding: const EdgeInsets.all(8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    IgnorePointer(
                      child: Semantics(
                        container: true,
                        label: s.diagTitle,
                        excludeSemantics: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.diagTitle, style: AinText.debug.copyWith(color: AinColors.primary)),
                            for (final line in lines) Text(line, style: AinText.debug.copyWith(color: AinColors.text)),
                          ],
                        ),
                      ),
                    ),
                    OutlinedButton(
                      key: const Key('debug-gpu'),
                      onPressed: d.switching ? null : money.switchBackend,
                      child: Text(
                        d.usingGpu ? s.diagUseCpu : s.diagTryGpu,
                        style: AinText.debug.copyWith(color: AinColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _ms(Duration? d) => d == null ? '-' : '${d.inMilliseconds}';

  static String _quiet(AppStrings s, MoneyQuiet q) => switch (q) {
    MoneyQuiet.spoke => s.diagQuietSpoke,
    MoneyQuiet.noBills => s.diagQuietNoBills,
    MoneyQuiet.notMoney => s.diagQuietNotMoney,
    MoneyQuiet.collecting => s.diagQuietCollecting,
    MoneyQuiet.settling => s.diagQuietSettling,
    MoneyQuiet.alreadySaid => s.diagQuietAlreadySaid,
    MoneyQuiet.cooldown => s.diagQuietCooldown,
    MoneyQuiet.unsureHold => s.diagQuietUnsureHold,
    MoneyQuiet.unsureRepeat => s.diagQuietUnsureRepeat,
  };
}

/// مربع كل ورقة على الكاميرا ورقمها. العرض مالي المساحة كلها، فالمربع (من 0 لـ 1) بيتضرب في مقاسها.
class _BoxesPainter extends CustomPainter {
  _BoxesPainter(this.bills);

  final List<BillView> bills;

  @override
  void paint(Canvas canvas, Size size) {
    for (final b in bills) {
      final color = switch (b.state) {
        BillState.confident => AinColors.primary,
        BillState.unsure => AinColors.textSecondary,
        BillState.collecting || BillState.notMoney => AinColors.text,
      };
      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = b.seenNow ? 3 : 1
        ..color = color;
      final rect = Rect.fromLTRB(
        b.box.left * size.width,
        b.box.top * size.height,
        b.box.right * size.width,
        b.box.bottom * size.height,
      );
      canvas.drawRect(rect, paint);
      final label = TextPainter(
        text: TextSpan(
          text: '#${b.id} ${b.average?.toStringAsFixed(2) ?? '…'}',
          style: AinText.debug.copyWith(color: color, backgroundColor: AinColors.overlay),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      label.paint(canvas, rect.topLeft);
    }
  }

  @override
  bool shouldRepaint(_BoxesPainter old) => old.bills != bills;
}
