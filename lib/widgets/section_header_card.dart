import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Cabecera de sección reutilizable (Rutas, Usuarios, Buses, Viajes, Paradas).
/// En pantallas estrechas apila la acción principal debajo del título y reduce
/// el botón de actualizar a un icono para evitar desbordes horizontales.
class SectionHeaderCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isRefreshing;
  final VoidCallback onRefresh;
  final String refreshTooltip;
  final Widget? trailing;
  final String? badgeText;
  final Color? badgeColor;

  const SectionHeaderCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isRefreshing,
    required this.onRefresh,
    this.refreshTooltip = 'Actualizar',
    this.trailing,
    this.badgeText,
    this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 560;
            final refreshIcon = isRefreshing
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: color,
                    ),
                  )
                : const Icon(Icons.refresh_rounded, size: 18);

            final iconBox = Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            );

            final titleBlock = Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                      ),
                      if (badgeText != null && badgeText!.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: (badgeColor ?? color)
                                .withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            badgeText!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: badgeColor ?? color,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            );

            final iconRefresh = IconButton(
              tooltip: refreshTooltip,
              onPressed: isRefreshing ? null : onRefresh,
              visualDensity: VisualDensity.compact,
              icon: refreshIcon,
            );

            final outlinedRefresh = OutlinedButton.icon(
              onPressed: isRefreshing ? null : onRefresh,
              icon: refreshIcon,
              label: Text(
                'Actualizar',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF1A1F2B),
                side: BorderSide(color: Colors.grey.shade300),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            );

            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      iconBox,
                      const SizedBox(width: 10),
                      titleBlock,
                      iconRefresh,
                    ],
                  ),
                  if (trailing != null) ...[
                    const SizedBox(height: 8),
                    SizedBox(width: double.infinity, child: trailing!),
                  ],
                ],
              );
            }

            return Row(
              children: [
                iconBox,
                const SizedBox(width: 12),
                titleBlock,
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing!,
                ],
                const SizedBox(width: 8),
                outlinedRefresh,
              ],
            );
          },
        ),
      ),
    );
  }
}
