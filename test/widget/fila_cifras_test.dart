import 'package:constructorpro/core/theme/app_theme.dart';
import 'package:constructorpro/presentation/common/fila_cifras.dart';
import 'package:constructorpro/presentation/common/money_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final escala in [1.0, 2.0]) {
    testWidgets('las tres cifras se leen completas con letra x$escala',
        (t) async {
      t.view.physicalSize = const Size(360, 740);
      t.view.devicePixelRatio = 1;
      t.platformDispatcher.textScaleFactorTestValue = escala;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);

      await t.pumpWidget(MaterialApp(
        theme: AppTheme.light,
        home: const Scaffold(
          body: FilaCifras(children: [
            MoneyText(180000),
            MoneyText(134914),
            MoneyText(45086),
          ]),
        ),
      ));

      for (final m in [r'$180,000.00', r'$134,914.00', r'$45,086.00']) {
        final p = t.renderObject<RenderParagraph>(find.text(m));
        final izquierda = p.localToGlobal(Offset.zero).dx;
        expect(p.size.width,
            greaterThanOrEqualTo(p.getMaxIntrinsicWidth(double.infinity) - 1));
        expect(izquierda, greaterThanOrEqualTo(0));
        expect(izquierda + p.size.width, lessThanOrEqualTo(360));
      }
      expect(t.takeException(), isNull);
    });
  }
}
