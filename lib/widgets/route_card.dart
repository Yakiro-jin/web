import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/route.dart';
import '../../models/transport_unit.dart';

class RouteCard extends StatelessWidget {
  final TransportRoute route;
  final int unitCount;
  final List<TransportUnit> assignedUnits;
  final VoidCallback onTap;
  final VoidCallback? onEdit;

  const RouteCard({
    super.key,
    required this.route,
    required this.unitCount,
    required this.assignedUnits,
    required this.onTap,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final int stopsCount = route.stops.isNotEmpty
        ? route.stops.length
        : (route.paradas.isNotEmpty ? route.paradas.length : (route.originId ?? 0));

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
          padding: const EdgeInsets.all(14.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Encabezado con Icono, Nombre de Ruta, ID y botón editar
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.route_rounded,
                      color: Colors.green.shade700,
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
                          route.name,
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.grey.shade900,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                route.id,
                                style: GoogleFonts.poppins(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.grey.shade700,
                                ),
                              ),
                            ),
                            if (route.fare > 0) ...[
                              const SizedBox(width: 6),
                              Text(
                                '•  Bs. ${route.fare}',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: Colors.green.shade800,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (onEdit != null)
                    IconButton(
                      icon: Icon(Icons.edit_outlined,
                          size: 19, color: Colors.grey.shade600),
                      tooltip: 'Editar ruta',
                      splashRadius: 20,
                      onPressed: onEdit,
                    ),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey.shade400,
                    size: 22,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Badges limpios: Cantidad de Unidades y Cantidad de Paradas
              Row(
                children: [
                  Expanded(
                    child: _buildMetricTile(
                      icon: Icons.directions_bus_rounded,
                      label: '$unitCount ${unitCount == 1 ? "unidad" : "unidades"}',
                      color: Colors.orange.shade800,
                      bgColor: Colors.orange.shade50,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildMetricTile(
                      icon: Icons.location_on_rounded,
                      label: '$stopsCount ${stopsCount == 1 ? "parada" : "paradas"}',
                      color: Colors.blue.shade800,
                      bgColor: Colors.blue.shade50,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricTile({
    required IconData icon,
    required String label,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
