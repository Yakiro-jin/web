import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/transport_unit.dart';
import '../utils/formatters.dart';

/// Tarjeta que resume la información de una unidad de transporte (bus).
/// Muestra la placa, modelo, color, año, estado (en viaje/disponible),
/// la ruta y el conductor asignados, y permite abrir su edición o eliminarla.
class TransportUnitCard extends StatelessWidget {
  final TransportUnit unit;
  final String? driverName;
  final String? routeName;
  final String? cooperativeName;
  final DateTime? tripStartedAt;
  final DateTime? lastPositionAt;
  final String? lastPositionText;
  final bool isOnTrip;
  final bool showAssignmentInfo;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  const TransportUnitCard({
    super.key,
    required this.unit,
    this.driverName,
    this.routeName,
    this.cooperativeName,
    this.tripStartedAt,
    this.lastPositionAt,
    this.lastPositionText,
    this.isOnTrip = false,
    this.showAssignmentInfo = true,
    required this.onTap,
    this.onDelete,
  });

  String get _displayYear {
    final raw = unit.yearOfManufacture.trim();
    if (raw.isEmpty) return '';
    final parsed = DateTime.tryParse(raw);
    if (parsed != null) return parsed.year.toString();
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[
      unit.model.trim(),
      unit.color.trim(),
      if (_displayYear.isNotEmpty) _displayYear,
    ].where((part) => part.isNotEmpty).toList();
    final subtitle = subtitleParts.isEmpty
        ? 'Sin detalles registrados'
        : subtitleParts.join(' • ');

    final hasRoute = (routeName ?? '').trim().isNotEmpty;
    final hasDriver = (driverName ?? '').trim().isNotEmpty;
    final missingAssignment = !hasRoute || !hasDriver;
    final coop = (cooperativeName ?? '').trim();

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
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
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.directions_bus_rounded,
                      color: Colors.orange.shade700,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          unit.plate.trim().toUpperCase(),
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1A1F2B),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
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
                  const SizedBox(width: 8),
                  if (showAssignmentInfo &&
                      !isOnTrip &&
                      missingAssignment) ...[
                    Tooltip(
                      message: !hasDriver && !hasRoute
                          ? 'Sin conductor ni ruta asignados'
                          : (!hasDriver
                              ? 'Sin conductor asignado'
                              : 'Sin ruta asignada'),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: Colors.amber.shade50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: Colors.amber.shade300),
                        ),
                        child: Icon(
                          Icons.warning_amber_rounded,
                          size: 15,
                          color: Colors.amber.shade800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                  ],
                  _buildStatusBadge(),
                  if (onDelete != null)
                    IconButton(
                      tooltip: 'Eliminar bus',
                      onPressed: onDelete,
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 20,
                        color: Colors.red.shade400,
                      ),
                    ),
                ],
              ),
              if (showAssignmentInfo) ...[
                const SizedBox(height: 12),
                Divider(height: 1, color: Colors.grey.shade200),
                const SizedBox(height: 10),
                _buildInfoRow(
                  icon: Icons.route_rounded,
                  label: hasRoute ? routeName!.trim() : 'Sin ruta asignada',
                  missing: !hasRoute,
                  color: hasRoute ? Colors.orange.shade800 : Colors.red.shade400,
                ),
                const SizedBox(height: 6),
                _buildInfoRow(
                  icon: Icons.person_outline_rounded,
                  label: hasDriver
                      ? driverName!.trim()
                      : 'Sin conductor asignado',
                  missing: !hasDriver,
                  color: hasDriver ? Colors.grey.shade800 : Colors.red.shade400,
                ),
                if (isOnTrip && tripStartedAt != null) ...[
                  const SizedBox(height: 6),
                  _buildInfoRow(
                    icon: Icons.timer_outlined,
                    label:
                        'En viaje: ${formatDuration(DateTime.now().difference(tripStartedAt!))}',
                    missing: false,
                    color: Colors.blue.shade700,
                  ),
                ],
                if (isOnTrip && (lastPositionText ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  _buildInfoRow(
                    icon: Icons.gps_fixed_rounded,
                    label: lastPositionAt != null
                        ? '$lastPositionText · ${formatRelativeTime(lastPositionAt)}'
                        : lastPositionText!,
                    missing: false,
                    color: Colors.grey.shade700,
                  ),
                ],
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (coop.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.business_outlined,
                            size: 13, color: Colors.grey.shade500),
                        const SizedBox(width: 4),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 180),
                          child: Text(
                            coop,
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.event_outlined,
                          size: 13, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Text(
                        'Registrado: ${formatDate(unit.createdAt)}',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStatusBadge() {
    final bgColor =
        isOnTrip ? Colors.blue.shade50 : Colors.green.shade50;
    final fgColor =
        isOnTrip ? Colors.blue.shade700 : Colors.green.shade700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isOnTrip ? Icons.navigation_rounded : Icons.check_circle_rounded,
            size: 13,
            color: fgColor,
          ),
          const SizedBox(width: 4),
          Text(
            isOnTrip ? 'En viaje' : 'Disponible',
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: fgColor,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required bool missing,
    required Color color,
  }) {
    return Row(
      children: [
        Icon(
          icon,
          size: 16,
          color: missing ? Colors.grey.shade500 : Colors.grey.shade600,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: color,
              fontWeight: missing ? FontWeight.normal : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }
}
