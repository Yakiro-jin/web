import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../models/driver.dart';
import '../../../models/licencia.dart';
import '../../../models/system_user.dart';
import '../../../utils/formatters.dart';
import 'user_style.dart';

/// Tarjeta que resume la información de un usuario del sistema.
class UserCard extends StatelessWidget {
  final SystemUser user;
  final String? cooperativeName;
  final Licencia? licencia;
  final Driver? driver;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const UserCard({
    super.key,
    required this.user,
    this.cooperativeName,
    this.licencia,
    this.driver,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  bool get _isConductor =>
      user.rol.trim().toLowerCase() == 'conductor';

  @override
  Widget build(BuildContext context) {
    final roleStyle = userRoleStyle(user.rol);
    final roleLabel = user.rol.trim().isEmpty ? 'Sin rol' : user.rol.trim();
    final cedula = user.cedula.trim();
    final correo = user.correo.trim();
    final coop = (cooperativeName ?? '').trim();
    final telefono = (driver?.phone ?? '').trim();
    final edad = driver?.age ?? 0;

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildAvatar(),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          user.displayName,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1A1F2B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 1),
                        Text(
                          '@${user.username}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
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
                  PopupMenuButton<String>(
                    tooltip: 'Opciones',
                    padding: EdgeInsets.zero,
                    icon: Icon(
                      Icons.more_vert_rounded,
                      size: 20,
                      color: Colors.grey.shade500,
                    ),
                    onSelected: (value) {
                      if (value == 'view') onTap();
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'view',
                        child: Row(
                          children: [
                            Icon(Icons.visibility_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Ver detalles'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'edit',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 18),
                            SizedBox(width: 8),
                            Text('Editar'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline_rounded,
                                size: 18, color: Colors.red),
                            SizedBox(width: 8),
                            Text('Eliminar',
                                style: TextStyle(color: Colors.red)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Divider(height: 1, color: Colors.grey.shade200),
              const SizedBox(height: 10),
              Row(
                children: [
                  UserBadge(
                    label: roleLabel,
                    icon: roleStyle.icon,
                    foreground: roleStyle.foreground,
                    background: roleStyle.background,
                  ),
                  if (coop.isNotEmpty) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: UserBadge(
                        label: coop,
                        icon: Icons.business_rounded,
                        foreground: Colors.blue.shade700,
                        background: Colors.blue.shade50,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (cedula.isNotEmpty)
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.badge_outlined,
                              size: 13, color: Colors.grey.shade500),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              cedula,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: Colors.grey.shade600,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              _buildInfoRow(
                icon: Icons.email_outlined,
                text: correo.isNotEmpty ? correo : 'Sin correo registrado',
                muted: correo.isEmpty,
              ),
              const SizedBox(height: 4),
              _buildInfoRow(
                icon: Icons.badge_rounded,
                text: cedula.isNotEmpty ? 'Cédula: $cedula' : 'Sin cédula registrada',
                muted: cedula.isEmpty,
              ),
              if (telefono.isNotEmpty || edad > 0) ...[
                const SizedBox(height: 4),
                _buildInfoRow(
                  icon: Icons.phone_outlined,
                  text: [
                    if (telefono.isNotEmpty) telefono,
                    if (edad > 0) formatAge(edad),
                  ].join(' · '),
                ),
              ],
              if (_isConductor) ...[
                const SizedBox(height: 8),
                _buildLicenseBlock(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLicenseBlock() {
    final style = licenseStateStyle(licencia);
    final stateLabel = licenseStateLabel(licencia);
    final hasLicense = licencia != null;

    final details = <String>[];
    if (hasLicense) {
      final numero = licencia!.licencia.trim();
      final tipo = licencia!.tipoLicencia.trim();
      final expiry = parseFlexibleDate(licencia!.fechav);
      if (numero.isNotEmpty) details.add('N.º $numero');
      if (tipo.isNotEmpty) details.add('Tipo $tipo');
      details.add(
        expiry != null
            ? 'Vence ${formatDate(expiry)}'
            : 'Sin vencimiento',
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: style.background.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: style.foreground.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(style.icon, size: 16, color: style.foreground),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Licencia de conducir',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.grey.shade700,
                        ),
                      ),
                    ),
                    Text(
                      stateLabel,
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: style.foreground,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  hasLicense
                      ? details.join(' · ')
                      : 'Sin licencia registrada',
                  style: GoogleFonts.poppins(
                    fontSize: 11.5,
                    color: hasLicense
                        ? const Color(0xFF1A1F2B)
                        : Colors.grey.shade500,
                    fontStyle: hasLicense
                        ? FontStyle.normal
                        : FontStyle.italic,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar() {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        user.initials,
        style: GoogleFonts.poppins(
          fontSize: 15,
          fontWeight: FontWeight.w700,
          color: Colors.teal.shade800,
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String text,
    bool muted = false,
  }) {
    return Row(
      children: [
        Icon(icon, size: 15, color: Colors.grey.shade500),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: muted ? Colors.grey.shade400 : Colors.grey.shade700,
              fontStyle: muted ? FontStyle.italic : FontStyle.normal,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
