import 'package:flutter/material.dart';

/// Puntos de corte y utilidades compartidas para adaptar la interfaz a móvil.
class AppBreakpoints {
  static const double mobile = 600;
  static const double tablet = 900;
  static const double maxContentWidth = 1100;

  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width <= mobile;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width > tablet;
}

/// Padding exterior recomendado para diálogos en móvil y escritorio.
EdgeInsets responsiveDialogInset(BuildContext context) {
  if (AppBreakpoints.isMobile(context)) {
    return const EdgeInsets.symmetric(horizontal: 12, vertical: 20);
  }
  return const EdgeInsets.symmetric(horizontal: 40, vertical: 24);
}

/// Altura máxima segura para un diálogo, evitando que se salga del viewport
/// en pantallas pequeñas o con el teclado abierto.
double responsiveDialogHeight(
  BuildContext context, {
  double desktopMax = 720,
}) {
  final size = MediaQuery.sizeOf(context);
  final isMobile = size.width <= AppBreakpoints.mobile;
  final available = isMobile ? size.height * 0.9 : size.height * 0.88;
  final limit = available < desktopMax ? available : desktopMax;
  return limit < 280 ? 280 : limit;
}

/// Ancho máximo seguro para el contenido de un diálogo.
double responsiveDialogWidth(
  BuildContext context, {
  double desktopMax = 560,
}) {
  final width = MediaQuery.sizeOf(context).width;
  if (width <= AppBreakpoints.mobile) {
    return width - 24;
  }
  return width - 80 < desktopMax ? width - 80 : desktopMax;
}

/// Padding de página consistente: compacto en móvil y amplio en escritorio.
EdgeInsets responsivePagePadding(BuildContext context) {
  return AppBreakpoints.isMobile(context)
      ? const EdgeInsets.all(12)
      : const EdgeInsets.all(16);
}
