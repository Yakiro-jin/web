import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/route.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/responsive.dart';
import '../../widgets/transport_unit_card.dart';
import '../units/transport_unit_form_screen.dart';
import 'route_form_screen.dart';

/// Pantalla de detalle de una ruta de transporte.
/// Muestra información general de la ruta, un mapa con su recorrido, las paradas
/// registradas y la lista de unidades asociadas para facilitar su administración.
class RouteDetailScreen extends StatefulWidget {
  final TransportRoute route;

  const RouteDetailScreen({super.key, required this.route});

  @override
  State<RouteDetailScreen> createState() => _RouteDetailScreenState();
}

class _RouteDetailScreenState extends State<RouteDetailScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  /// Abre un diálogo para asignar una unidad disponible a la ruta actual.
  /// Solo muestra aquellas unidades que todavía no pertenecen a esta ruta.
  void _showAssignUnitDialog(BuildContext context, DataProvider dataProvider) {
    final allUnits =
        dataProvider.getUnitsByCooperative(widget.route.cooperativeId);
    final assignableUnits =
        allUnits.where((u) => u.routeId != widget.route.id).toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding: responsiveDialogInset(ctx),
          title: Text(
            'Asignar Unidad a Ruta',
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: responsiveDialogHeight(ctx, desktopMax: 460),
              ),
              child: assignableUnits.isEmpty
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.bus_alert_rounded,
                          size: 48, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        'No hay otras unidades en la cooperativa para asignar.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(color: Colors.grey.shade600),
                      ),
                    ],
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: assignableUnits.length,
                    itemBuilder: (context, index) {
                      final unit = assignableUnits[index];
                      final currentRouteName = unit.routeId != null
                          ? dataProvider.routes
                              .firstWhere(
                                (r) => r.id == unit.routeId,
                                orElse: () => widget.route, // fallback
                              )
                              .name
                          : 'Ninguna';

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.orange.shade100,
                          child: Icon(Icons.directions_bus,
                              color: Colors.orange.shade800),
                        ),
                        title: Text('Unidad ${unit.unitNumber}',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600)),
                        subtitle: Text(
                            'Placa: ${unit.plate}\nRuta actual: $currentRouteName'),
                        onTap: () {
                          dataProvider.assignRouteToUnit(
                              unit.id, widget.route.id);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Unidad ${unit.unitNumber} asignada a la ruta')),
                          );
                        },
                      );
                    },
                  ),
              ),
            ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cerrar'),
            ),
          ],
        );
      },
    );
  }

  /// Construye la vista principal de la ruta con dos pestañas.
  /// La primera muestra los detalles y el recorrido en un mapa, mientras que la segunda
  /// presenta las unidades actualmente asignadas a la ruta.
  @override
  Widget build(BuildContext context) {
    final dataProvider = context.watch<DataProvider>();
    final currentRoute = dataProvider.routes.firstWhere(
      (r) => r.id == widget.route.id,
      orElse: () => widget.route,
    );

    // Resolve stops: either from route.stops or looking up route.paradas in dataProvider.puntosControl
    List<RouteStop> stops = List.from(currentRoute.stops);
    if (stops.isEmpty && currentRoute.paradas.isNotEmpty) {
      final puntoMap = {for (var p in dataProvider.puntosControl) p.id: p};
      for (final pid in currentRoute.paradas) {
        final p = puntoMap[pid];
        if (p != null) {
          stops.add(RouteStop(
            id: p.id,
            name: p.nombre,
            latitude: p.lactitud,
            longitude: p.longitud,
            description: p.descripcion,
            location: p.ubicacion,
          ));
        }
      }
    }

    final center = stops.isNotEmpty
        ? LatLng(stops.first.latitude, stops.first.longitude)
        : const LatLng(11.0333, -63.8617); // La Asunción, Margarita

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          currentRoute.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            tooltip: 'Editar Ruta',
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => RouteFormScreen(
                    cooperativeId: currentRoute.cooperativeId,
                    route: currentRoute,
                  ),
                ),
              );
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          indicatorWeight: 3,
          labelStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          tabs: const [
            Tab(text: 'DETALLES', icon: Icon(Icons.info_outline)),
            Tab(text: 'UNIDADES', icon: Icon(Icons.directions_bus)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Details and Map
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildInfoCard(currentRoute, stops),
                _buildMapSection(center, stops),
                _buildStopsList(stops),
                const SizedBox(height: 80),
              ],
            ),
          ),

          // Tab 2: Units List
          _buildUnitsTab(context),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          _showAssignUnitDialog(context, context.read<DataProvider>());
        },
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Asignar Unidad'),
      ),
    );
  }

  Widget _buildInfoCard(TransportRoute currentRoute, List<RouteStop> stops) {
    final originName = stops.isNotEmpty ? stops.first.name : (currentRoute.origin.isNotEmpty ? currentRoute.origin : 'No definida');
    final destName = stops.length > 1
        ? stops.last.name
        : (currentRoute.destination.isNotEmpty ? currentRoute.destination : 'Mismo origen / circular');
    final coopName =
        context.read<DataProvider>().getCooperativeName(currentRoute.cooperativeId);

    return Card(
      margin: const EdgeInsets.all(16),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.green.shade50,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.green.shade200),
                      ),
                      child: Text(
                        'Número: ${currentRoute.id}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          color: Colors.green.shade800,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ),
                ),
                if (currentRoute.fare > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.blue.shade50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.blue.shade200),
                    ),
                    child: Text(
                      'Tarifa: Bs. ${currentRoute.fare}',
                      style: GoogleFonts.poppins(
                        fontWeight: FontWeight.bold,
                        color: Colors.blue.shade800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (currentRoute.description.isNotEmpty) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  currentRoute.description,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    color: Colors.grey.shade700,
                  ),
                ),
              ),
            ],
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Divider(),
            ),
            _buildDetailItem(Icons.location_on, 'Origen', originName,
                Colors.green.shade700),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Divider(),
            ),
            _buildDetailItem(Icons.flag, 'Destino', destName,
                Colors.red.shade700),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Divider(),
            ),
            _buildDetailItem(
              Icons.format_list_numbered,
              'Total de Paradas',
              '${stops.length} ${stops.length == 1 ? "parada" : "paradas"}',
              Colors.orange.shade700,
            ),
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12.0),
              child: Divider(),
            ),
            _buildDetailItem(
              Icons.business_outlined,
              'Cooperativa',
              coopName.isNotEmpty ? coopName : 'No especificada',
              Colors.blue.shade700,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailItem(
      IconData icon, String label, String value, Color color) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: TextStyle(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500)),
              Text(value,
                  style: GoogleFonts.poppins(
                      fontSize: 16, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMapSection(LatLng center, List<RouteStop> stops) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  'Recorrido de la Ruta en Mapa',
                  style: GoogleFonts.poppins(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
              if (stops.isNotEmpty)
                Text(
                  '${stops.length} marcadores',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    color: Colors.green.shade700,
                    fontWeight: FontWeight.w500,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Container(
              height: MediaQuery.sizeOf(context).width <= 600 ? 220 : 320,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.grey.shade300),
              ),
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: stops.isNotEmpty ? 13.0 : 11.0,
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.tesis.admin',
                  ),
                  if (stops.length > 1)
                    PolylineLayer(
                      polylines: [
                        Polyline(
                          points: stops
                              .map((s) => LatLng(s.latitude, s.longitude))
                              .toList(),
                          color: Colors.green.shade700,
                          strokeWidth: 4.0,
                        ),
                      ],
                    ),
                  MarkerLayer(
                    markers: stops.asMap().entries.map((entry) {
                      final index = entry.key;
                      final stop = entry.value;
                      final isFirst = index == 0;
                      final isLast = index == stops.length - 1 && stops.length > 1;

                      return Marker(
                        point: LatLng(stop.latitude, stop.longitude),
                        width: 90,
                        height: 70,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: const [
                                  BoxShadow(
                                    blurRadius: 3,
                                    color: Colors.black26,
                                  ),
                                ],
                              ),
                              child: Text(
                                '${index + 1}. ${stop.name}',
                                style: GoogleFonts.poppins(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.grey.shade900,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Icon(
                              isFirst
                                  ? Icons.location_on
                                  : (isLast ? Icons.flag : Icons.pin_drop),
                              color: isFirst
                                  ? Colors.green.shade700
                                  : (isLast ? Colors.red.shade700 : Colors.orange.shade700),
                              size: 32,
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStopsList(List<RouteStop> stops) {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Paradas (${stops.length})',
            style:
                GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 12),
          if (stops.isEmpty)
            Text('No hay paradas registradas para esta ruta.',
                style: TextStyle(color: Colors.grey.shade600))
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: stops.length,
              itemBuilder: (context, index) {
                final stop = stops[index];
                return IntrinsicHeight(
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: index == 0
                                  ? Colors.green
                                  : (index == stops.length - 1
                                      ? Colors.red
                                      : Colors.orange),
                              shape: BoxShape.circle,
                            ),
                          ),
                          if (index != stops.length - 1)
                            Expanded(
                              child: Container(
                                width: 2,
                                color: Colors.grey.shade300,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16.0),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(stop.name,
                                  style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 15)),
                              Text(
                                '${stop.latitude.toStringAsFixed(6)}, ${stop.longitude.toStringAsFixed(6)}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildUnitsTab(BuildContext context) {
    return Consumer2<DataProvider, UsersProvider>(
      builder: (context, dataProvider, usersProvider, child) {
        final units = dataProvider.getUnitsByRoute(widget.route.id);
        final coop = dataProvider.getCooperativeName(widget.route.cooperativeId);
        final coopUsers = usersProvider.usersForCooperative(
          widget.route.cooperativeId,
          cooperativeName: coop,
        );

        String? resolveDriver(String username) {
          final target = username.trim().toLowerCase();
          if (target.isEmpty) return null;
          for (final user in coopUsers) {
            if (user.username.trim().toLowerCase() == target) {
              final full = '${user.nombre} ${user.apellido}'.trim();
              return full.isNotEmpty ? full : user.username;
            }
          }
          return username;
        }

        if (units.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.directions_bus_outlined,
                    size: 80, color: Colors.grey.shade300),
                const SizedBox(height: 16),
                Text(
                  'No hay unidades asignadas',
                  style: GoogleFonts.poppins(
                      fontSize: 18,
                      color: Colors.grey.shade600,
                      fontWeight: FontWeight.w500),
                ),
                Text('Asigna una unidad con el botón +',
                    style: TextStyle(color: Colors.grey.shade500)),
              ],
            ),
          );
        }

        return ListView.builder(
          itemCount: units.length,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          itemBuilder: (context, index) {
            final unit = units[index];
            final activeViaje = dataProvider.getActiveViajeForUnit(unit.plate);
            final driverUsername =
                activeViaje?.usuarioUsername ?? activeViaje?.username ?? '';
            final driverName = resolveDriver(driverUsername);
            final routeName = (activeViaje?.rutaNombre ?? '').trim().isNotEmpty
                ? activeViaje!.rutaNombre!.trim()
                : widget.route.name;

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: TransportUnitCard(
                unit: unit,
                driverName: driverName,
                routeName: routeName,
                cooperativeName: coop,
                isOnTrip: activeViaje != null,
                tripStartedAt: activeViaje?.fechaInicio,
                lastPositionAt: dataProvider.lastViajesUpdate,
                lastPositionText: activeViaje != null
                    ? formatCoordinates(
                        activeViaje.lactitud, activeViaje.longitud)
                    : null,
                showAssignmentInfo: true,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => TransportUnitFormScreen(
                        cooperativeId: widget.route.cooperativeId,
                        unit: unit,
                      ),
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}
