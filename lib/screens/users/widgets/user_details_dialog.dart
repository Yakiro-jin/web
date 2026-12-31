import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/driver.dart';
import '../../../models/licencia.dart';
import '../../../models/system_user.dart';
import '../../../utils/formatters.dart';
import '../../../utils/responsive.dart';
import 'user_style.dart';

/// Diálogo con el detalle completo de un usuario del sistema.
///
/// Devuelve `true` si el usuario eligió editar; `false`/`null` si cerró.
Future<bool?> showUserDetailsDialog(
  BuildContext context, {
  required SystemUser user,
  String? cooperativeName,
  Licencia? licencia,
  Driver? driver,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => _UserDetailsDialog(
      user: user,
      cooperativeName: cooperativeName,
      licencia: licencia,
      driver: driver,
    ),
  );
}

class _UserDetailsDialog extends StatelessWidget {
  final SystemUser user;
  final String? cooperativeName;
  final Licencia? licencia;
  final Driver? driver;

  const _UserDetailsDialog({
    required this.user,
    this.cooperativeName,
    this.licencia,
    this.driver,
  });

  @override
  Widget build(BuildContext context) {
    final roleStyle = userRoleStyle(user.rol);
    final roleLabel = user.rol.trim().isEmpty ? 'Sin rol' : user.rol.trim();
    final nombreCompleto = user.fullName;
    final displayName = nombreCompleto.isNotEmpty ? nombreCompleto : user.username;
    final cooperativa = (cooperativeName ?? '').trim().isNotEmpty
        ? cooperativeName!.trim()
        : user.cooperativaId.trim();
    final isConductor = user.rol.trim().toLowerCase() == 'conductor';
    final licenseStyle = licenseStateStyle(licencia);
    final telefono = (driver?.phone ?? '').trim();
    final edad = driver?.age ?? 0;

    final isMobile = MediaQuery.sizeOf(context).width <= 600;
    return Dialog(
      insetPadding: responsiveDialogInset(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: Colors.white,
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 500,
          maxHeight: responsiveDialogHeight(context, desktopMax: 620),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cabecera
            Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 12, 20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [Colors.teal.shade700, Colors.teal.shade500],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      user.initials,
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName.isEmpty ? 'Usuario' : displayName,
                          style: GoogleFonts.poppins(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '@${user.username}',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.85),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  isMobile ? 16 : 24,
                  20,
                  isMobile ? 16 : 24,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        UserBadge(
                          label: roleLabel,
                          icon: roleStyle.icon,
                          foreground: roleStyle.foreground,
                          background: roleStyle.background,
                        ),
                        UserBadge(
                          label: user.status ? 'Activo' : 'Inactivo',
                          icon: user.status
                              ? Icons.check_circle_rounded
                              : Icons.block_rounded,
                          foreground: user.status
                              ? Colors.green.shade700
                              : Colors.red.shade700,
                          background: user.status
                              ? Colors.green.shade50
                              : Colors.red.shade50,
                        ),
                        if (cooperativa.isNotEmpty)
                          UserBadge(
                            label: cooperativa,
                            icon: Icons.business_rounded,
                            foreground: Colors.blue.shade700,
                            background: Colors.blue.shade50,
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _buildSectionTitle('INFORMACIÓN DEL USUARIO'),
                    const SizedBox(height: 8),
                    _buildDetailRow(Icons.account_circle_outlined,
                        'Usuario', user.username),
                    _buildDetailRow(Icons.badge_outlined, 'ID de usuario',
                        user.id.isNotEmpty ? user.id : 'No disponible'),
                    _buildDetailRow(Icons.admin_panel_settings_outlined, 'Rol',
                        roleLabel),
                    _buildDetailRow(Icons.toggle_on_outlined, 'Estado',
                        user.status ? 'Activo' : 'Inactivo'),
                    const SizedBox(height: 16),
                    _buildSectionTitle('INFORMACIÓN PERSONAL'),
                    const SizedBox(height: 8),
                    _buildDetailRow(Icons.person_outline, 'Nombre',
                        user.nombre.isNotEmpty ? user.nombre : 'No especificado'),
                    _buildDetailRow(
                        Icons.person_outline,
                        'Apellido',
                        user.apellido.isNotEmpty
                            ? user.apellido
                            : 'No especificado'),
                    _buildDetailRow(
                        Icons.credit_card_outlined,
                        'Cédula',
                        user.cedula.isNotEmpty ? user.cedula : 'No registrada'),
                    _buildDetailRow(
                        Icons.email_outlined,
                        'Correo',
                        user.correo.isNotEmpty
                            ? user.correo
                            : 'No registrado'),
                    _buildDetailRow(
                        Icons.business_outlined,
                        'Cooperativa',
                        cooperativa.isNotEmpty
                            ? cooperativa
                            : 'No especificada'),
                    _buildDetailRow(
                        Icons.phone_outlined,
                        'Teléfono',
                        telefono.isNotEmpty ? telefono : 'No registrado'),
                    _buildDetailRow(
                        Icons.cake_outlined,
                        'Edad',
                        edad > 0 ? formatAge(edad) : 'No registrada'),
                    if (isConductor || licencia != null) ...[
                      const SizedBox(height: 16),
                      _buildSectionTitle('LICENCIA DE CONDUCIR'),
                      const SizedBox(height: 8),
                      _buildLicenseCard(licenseStyle),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                isMobile ? 16 : 24,
                8,
                isMobile ? 16 : 24,
                20,
              ),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    child: Text(
                      'Cerrar',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                  ),
                  ElevatedButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.teal.shade700,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: Text(
                      'Editar usuario',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLicenseCard(UserRoleStyle style) {
    final stateLabel = licenseStateLabel(licencia);
    final hasLicense = licencia != null;
    final expiry = hasLicense ? parseFlexibleDate(licencia!.fechav) : null;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: style.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: style.foreground.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(style.icon, size: 18, color: style.foreground),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  hasLicense ? 'Licencia registrada' : 'Sin licencia registrada',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1A1F2B),
                  ),
                ),
              ),
              UserBadge(
                label: stateLabel,
                icon: style.icon,
                foreground: style.foreground,
                background: style.background,
              ),
            ],
          ),
          if (hasLicense) ...[
            const SizedBox(height: 8),
            _buildDetailRow(
                Icons.badge_outlined,
                'Número',
                licencia!.licencia.trim().isNotEmpty
                    ? licencia!.licencia.trim()
                    : 'No registrado'),
            _buildDetailRow(
                Icons.category_outlined,
                'Tipo',
                licencia!.tipoLicencia.trim().isNotEmpty
                    ? licencia!.tipoLicencia.trim()
                    : 'No registrado'),
            _buildDetailRow(
                Icons.event_outlined,
                'Vencimiento',
                expiry != null ? formatDate(expiry) : 'No registrado'),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.poppins(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.0,
        color: Colors.teal.shade700,
      ),
    );
  }

  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 17, color: Colors.grey.shade500),
          const SizedBox(width: 8),
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: Colors.grey.shade600,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1A1F2B),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
