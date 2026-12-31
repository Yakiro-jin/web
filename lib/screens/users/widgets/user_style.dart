import 'package:flutter/material.dart';

import '../../../models/licencia.dart';
import '../../../utils/formatters.dart';

/// Estilo visual asociado a un rol de usuario.
class UserRoleStyle {
  final Color foreground;
  final Color background;
  final IconData icon;

  const UserRoleStyle({
    required this.foreground,
    required this.background,
    required this.icon,
  });
}

/// Devuelve los colores e icono según el rol del usuario.
/// Los roles desconocidos usan una combinación neutra.
UserRoleStyle userRoleStyle(String rol) {
  switch (rol.trim().toLowerCase()) {
    case 'admin':
    case 'administrador':
      return UserRoleStyle(
        foreground: Colors.deepPurple.shade700,
        background: Colors.deepPurple.shade50,
        icon: Icons.admin_panel_settings_rounded,
      );
    case 'superadmin':
      return UserRoleStyle(
        foreground: Colors.indigo.shade700,
        background: Colors.indigo.shade50,
        icon: Icons.verified_user_rounded,
      );
    case 'conductor':
      return UserRoleStyle(
        foreground: Colors.orange.shade800,
        background: Colors.orange.shade50,
        icon: Icons.directions_bus_rounded,
      );
    default:
      return UserRoleStyle(
        foreground: Colors.teal.shade700,
        background: Colors.teal.shade50,
        icon: Icons.person_rounded,
      );
  }
}

/// Estilo visual según el estado de la licencia de conducir.
UserRoleStyle licenseStateStyle(Licencia? licencia) {
  switch (licenseStateFor(licencia)) {
    case LicenseState.expired:
      return UserRoleStyle(
        foreground: Colors.red.shade700,
        background: Colors.red.shade50,
        icon: Icons.error_rounded,
      );
    case LicenseState.expiringSoon:
      return UserRoleStyle(
        foreground: Colors.orange.shade800,
        background: Colors.orange.shade50,
        icon: Icons.warning_amber_rounded,
      );
    case LicenseState.valid:
      return UserRoleStyle(
        foreground: Colors.green.shade700,
        background: Colors.green.shade50,
        icon: Icons.verified_rounded,
      );
    case LicenseState.missing:
      return UserRoleStyle(
        foreground: Colors.grey.shade700,
        background: Colors.grey.shade100,
        icon: Icons.badge_outlined,
      );
  }
}

/// Construye una insignia (chip) reutilizable con icono y texto.
class UserBadge extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color foreground;
  final Color background;

  const UserBadge({
    super.key,
    required this.label,
    required this.icon,
    required this.foreground,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    final labelWidget = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        color: foreground,
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Si la insignia recibe un ancho acotado (p. ej. dentro de un
          // Flexible), el texto se recorta con elipsis; si el ancho es
          // ilimitado, se usa el texto tal cual sin flex inválido.
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: foreground),
              const SizedBox(width: 4),
              if (constraints.hasBoundedWidth)
                Flexible(child: labelWidget)
              else
                labelWidget,
            ],
          );
        },
      ),
    );
  }
}
