import 'package:flutter/material.dart';

import '../../presentation/common/app_spacing.dart';

/// Dos o tres cifras de resumen (Entradas · Salidas · Saldo), repartidas a lo
/// ancho. Si con la letra grande no caben juntas, bajan al renglón siguiente:
/// un monto nunca se corta.
class FilaCifras extends StatelessWidget {
  const FilaCifras({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: Wrap(
          alignment: WrapAlignment.spaceAround,
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: children,
        ),
      );
}
