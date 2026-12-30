import 'package:flutter/material.dart';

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
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: foreground,
            ),
          ),
        ],
      ),
    );
  }
}
