import '../models/licencia.dart';

/// Utilidades de formato y cálculo derivadas en el frontend a partir de los
/// campos existentes en los modelos y providers.

/// Formatea una duración de forma compacta: `2d 3h`, `1h 25m`, `12 min`, `8 s`.
String formatDuration(Duration duration) {
  final safe = duration.isNegative ? Duration.zero : duration;
  if (safe.inDays > 0) {
    return '${safe.inDays}d ${safe.inHours % 24}h';
  }
  if (safe.inHours > 0) {
    final minutes = (safe.inMinutes % 60).toString().padLeft(2, '0');
    return '${safe.inHours}h ${minutes}m';
  }
  if (safe.inMinutes > 0) {
    return '${safe.inMinutes} min';
  }
  return '${safe.inSeconds} s';
}

/// Tiempo transcurrido relativo a [reference] (por defecto ahora).
String formatRelativeTime(DateTime? date, {DateTime? reference}) {
  if (date == null) return 'Sin datos';
  final now = reference ?? DateTime.now();
  final diff = now.difference(date.toLocal());
  if (diff.isNegative) return 'ahora mismo';
  if (diff.inSeconds < 60) return 'hace ${diff.inSeconds} s';
  if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'hace ${diff.inHours} h';
  return 'hace ${diff.inDays} d';
}

String _two(int value) => value.toString().padLeft(2, '0');

/// Fecha local en formato `dd/MM/yyyy`.
String formatDate(DateTime? date) {
  if (date == null) return 'No disponible';
  final local = date.toLocal();
  return '${_two(local.day)}/${_two(local.month)}/${local.year}';
}

/// Fecha y hora local en formato `dd/MM/yyyy HH:mm`.
String formatDateTime(DateTime? date) {
  if (date == null) return 'No disponible';
  final local = date.toLocal();
  return '${_two(local.day)}/${_two(local.month)}/${local.year} '
      '${_two(local.hour)}:${_two(local.minute)}';
}

/// Hora local en formato `HH:mm`.
String formatTime(DateTime? date) {
  if (date == null) return '--:--';
  final local = date.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Intenta interpretar fechas provenientes del backend en distintos formatos:
/// ISO (`2026-05-01T00:00:00`), `yyyy-MM-dd`, `dd/MM/yyyy` o `yyyy/MM/dd`.
DateTime? parseFlexibleDate(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return null;

  final iso = DateTime.tryParse(value);
  if (iso != null) return iso;

  final normalized = value.replaceAll('-', '/').split('T').first;
  final parts = normalized.split('/');
  if (parts.length == 3) {
    final a = int.tryParse(parts[0]);
    final b = int.tryParse(parts[1]);
    final c = int.tryParse(parts[2]);
    if (a != null && b != null && c != null) {
      if (a > 31) {
        // yyyy/MM/dd
        return DateTime(a, b, c);
      }
      // dd/MM/yyyy
      return DateTime(c, b, a);
    }
  }
  return null;
}

/// Formatea un RIF venezolano como `J-12345678-9`.
/// Si no cumple el patrón esperado se devuelve en mayúsculas tal cual.
String formatRif(String raw) {
  final value = raw.trim().toUpperCase().replaceAll(RegExp(r'\s+'), '');
  if (value.isEmpty) return '';
  if (RegExp(r'^[A-Z]-\d{8}-\d$').hasMatch(value)) return value;

  final compact = value.replaceAll('-', '');
  if (RegExp(r'^[A-Z]\d{9}$').hasMatch(compact)) {
    return '${compact[0]}-${compact.substring(1, 9)}-${compact[9]}';
  }
  if (RegExp(r'^[A-Z]\d{8}$').hasMatch(compact)) {
    return '${compact[0]}-${compact.substring(1)}';
  }
  return value;
}

enum LicenseState { missing, expired, expiringSoon, valid }

/// Evalúa el estado de una licencia comparando su vencimiento con [now].
LicenseState licenseStateFor(
  Licencia? licencia, {
  DateTime? now,
  int warningDays = 30,
}) {
  if (licencia == null) return LicenseState.missing;
  final expiry = parseFlexibleDate(licencia.fechav);
  if (expiry == null) return LicenseState.missing;

  final current = now ?? DateTime.now();
  final today = DateTime(current.year, current.month, current.day);
  final expiryDay = DateTime(expiry.year, expiry.month, expiry.day);
  if (expiryDay.isBefore(today)) return LicenseState.expired;
  if (expiryDay.difference(today).inDays <= warningDays) {
    return LicenseState.expiringSoon;
  }
  return LicenseState.valid;
}

String licenseStateLabel(Licencia? licencia, {DateTime? now}) {
  switch (licenseStateFor(licencia, now: now)) {
    case LicenseState.missing:
      return licencia == null ? 'Sin licencia' : 'Sin vencimiento';
    case LicenseState.expired:
      return 'Vencida';
    case LicenseState.expiringSoon:
      return 'Por vencer';
    case LicenseState.valid:
      return 'Vigente';
  }
}

/// Distancia aproximada en texto legible a partir de metros.
String formatDistance(double meters) {
  if (meters < 1000) return '${meters.round()} m';
  return '${(meters / 1000).toStringAsFixed(1)} km';
}

/// Formatea coordenadas para copiar/mostrar.
String formatCoordinates(double latitude, double longitude) {
  return '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}';
}

/// Convierte una duración en horas/minutos a etiqueta para incidencias.
String formatAge(int age) => age > 0 ? '$age años' : 'No registrado';
