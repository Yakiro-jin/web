import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../models/punto_control.dart';
import '../../providers/data_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/responsive.dart';
import '../../widgets/section_header_card.dart';
import 'parada_form_dialog.dart';

/// Pestaña o módulo dedicado a la gestión de Paradas (Puntos de Control).
/// Muestra la lista de paradas registradas, búsqueda, mapa de visualización,
/// botón para crear nuevas paradas y acción de eliminación con advertencia de seguridad.
class ParadasTab extends StatefulWidget {
  const ParadasTab({super.key});

  @override
  State<ParadasTab> createState() => _ParadasTabState();
}

class _ParadasTabState extends State<ParadasTab> {
  String _searchQuery = '';
  PuntoControl? _selectedPunto;
  late final MapController _mapController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    await context.read<DataProvider>().refreshPuntosControl();
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  static const LatLng _referenceCenter = LatLng(11.0333, -63.8617);

  double _distanceFromReference(PuntoControl punto) {
    return const Distance().as(
      LengthUnit.Meter,
      _referenceCenter,
      LatLng(punto.lactitud, punto.longitud),
    );
  }

  Future<void> _copyCoordinates(
      BuildContext context, PuntoControl punto) async {
    await Clipboard.setData(
      ClipboardData(
        text: formatCoordinates(punto.lactitud, punto.longitud),
      ),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Coordenadas de "${punto.nombre}" copiadas'),
        backgroundColor: Colors.green.shade700,
      ),
    );
  }

  String _routeNamesFor(DataProvider dp, PuntoControl punto) {
    final routes = dp.getRoutesForParada(punto.id, punto.nombre);
    if (routes.isEmpty) return 'Sin rutas asignadas';
    return routes.map((r) => r.name).join(', ');
  }

  List<PuntoControl> _getFilteredPuntos(List<PuntoControl> puntos) {
    if (_searchQuery.trim().isEmpty) return puntos;
    final query = _searchQuery.trim().toLowerCase();
    return puntos.where((p) {
      final matchNombre = p.nombre.toLowerCase().contains(query);
      final matchDesc = p.descripcion.toLowerCase().contains(query);
      final matchUbicacion = p.ubicacion.toLowerCase().contains(query);
      return matchNombre || matchDesc || matchUbicacion;
    }).toList();
  }

  void _showDeleteWarningDialog(BuildContext context, PuntoControl punto) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: responsiveDialogInset(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.warning_amber_rounded, color: Colors.red.shade700, size: 28),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Advertencia de Seguridad',
                style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '¿Está seguro de que desea eliminar la parada "${punto.nombre}"?',
              style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade300),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: Colors.amber.shade900, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Esta acción eliminará el punto de control de la base de datos de manera permanente. Si alguna ruta utiliza esta parada como origen o punto de referencia, podría verse afectada.',
                      style: TextStyle(color: Colors.amber.shade900, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '• Nombre: ${punto.nombre}\n• Ubicación: ${punto.ubicacion}\n• Coordenadas: ${punto.lactitud.toStringAsFixed(4)}, ${punto.longitud.toStringAsFixed(4)}',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.4),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton.icon(
            onPressed: () async {
              Navigator.of(ctx).pop();
              try {
                final dp = context.read<DataProvider>();
                await dp.deletePuntoControl(punto.nombre);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Parada "${punto.nombre}" eliminada correctamente'),
                      backgroundColor: Colors.green.shade700,
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Error al eliminar la parada: $e'),
                      backgroundColor: Colors.red,
                    ),
                  );
                }
              }
            },
            icon: const Icon(Icons.delete_forever, size: 18),
            label: const Text('Sí, Eliminar'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final allPuntos = dp.puntosControl;
    final puntos = _getFilteredPuntos(allPuntos);
    final isDesktop = MediaQuery.of(context).size.width > 900;

    // Centro inicial del mapa (La Asunción, Margarita, Nueva Esparta)
    LatLng center = const LatLng(11.0333, -63.8617);
    if (_selectedPunto != null) {
      center = LatLng(_selectedPunto!.lactitud, _selectedPunto!.longitud);
    } else if (puntos.isNotEmpty) {
      center = LatLng(puntos.first.lactitud, puntos.first.longitud);
    }

    final markers = puntos.map((p) {
      final isSelected = _selectedPunto?.nombre == p.nombre;
      return Marker(
        point: LatLng(p.lactitud, p.longitud),
        width: 44,
        height: 44,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _selectedPunto = p;
            });
            _mapController.move(LatLng(p.lactitud, p.longitud), 15.0);
          },
          child: Container(
            decoration: BoxDecoration(
              color: isSelected ? Colors.deepPurple.shade700 : Colors.white,
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected ? Colors.white : Colors.deepPurple.shade700,
                width: 2.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              Icons.place,
              color: isSelected ? Colors.white : Colors.deepPurple.shade700,
              size: 24,
            ),
          ),
        ),
      );
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra superior con título, contador y botón crear
        SectionHeaderCard(
          title: 'Puntos de Control / Paradas',
          badgeText: '${puntos.length} registradas',
          badgeColor: Colors.deepPurple.shade800,
          subtitle:
              'Administra las paradas y terminales disponibles para las rutas de transporte',
          icon: Icons.place_outlined,
          color: Colors.deepPurple.shade700,
          isRefreshing: _isLoading,
          onRefresh: () => _fetchData(),
          refreshTooltip: 'Actualizar lista',
          trailing: ElevatedButton.icon(
            onPressed: () async {
              final created = await ParadaFormDialog.show(context);
              if (created != null && mounted) {
                setState(() {
                  _selectedPunto = created;
                });
                _mapController.move(
                  LatLng(created.lactitud, created.longitud),
                  14.0,
                );
              }
            },
            icon: const Icon(Icons.add_location_alt, size: 18),
            label: Text(
              'Nueva Parada',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.deepPurple.shade700,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              elevation: 0,
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Buscar parada por nombre, descripción o ubicación...',
            hintStyle: GoogleFonts.poppins(
              fontSize: 13,
              color: Colors.grey.shade400,
            ),
            prefixIcon: const Icon(Icons.search, size: 20),
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(
                color: Colors.deepPurple.shade700,
                width: 1.5,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Cuerpo con lista y mapa interactivo
        Expanded(
          child: _isLoading && allPuntos.isEmpty
              ? const Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      CircularProgressIndicator(color: Colors.deepPurple),
                      SizedBox(height: 16),
                      Text('Cargando paradas...'),
                    ],
                  ),
                )
              : puntos.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(24),
                            decoration: BoxDecoration(
                              color: Colors.deepPurple.shade50,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.place_outlined, size: 56, color: Colors.deepPurple.shade300),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay paradas registradas',
                            style: GoogleFonts.poppins(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey.shade700,
                            ),
                          ),
                      const SizedBox(height: 6),
                      Text(
                        'Registra la primera parada marcando su ubicación en el mapa interactivo',
                        style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey.shade500),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () => ParadaFormDialog.show(context),
                        icon: const Icon(Icons.add_location_alt),
                        label: const Text('Crear Primera Parada'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.deepPurple.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                )
              : isDesktop
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Lista a la izquierda
                        Expanded(
                          flex: 5,
                          child: _buildPuntosList(dp, puntos),
                        ),
                        const SizedBox(width: 12),
                        // Mapa a la derecha
                        Expanded(
                          flex: 5,
                          child: _buildMapSection(center, markers),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 210,
                          child: _buildMapSection(center, markers),
                        ),
                        const SizedBox(height: 12),
                        Expanded(
                          child: _buildPuntosList(dp, puntos),
                        ),
                      ],
                    ),
        ),
      ],
    );
  }

  Widget _buildPuntosList(DataProvider dp, List<PuntoControl> puntos) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ListView.separated(
          itemCount: puntos.length,
          padding: const EdgeInsets.only(bottom: 80),
          separatorBuilder: (ctx, i) => const Divider(height: 1),
          itemBuilder: (ctx, i) {
            final punto = puntos[i];
            final isSelected = _selectedPunto?.nombre == punto.nombre;

            return ListTile(
              selected: isSelected,
              selectedTileColor: Colors.deepPurple.shade50,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              leading: CircleAvatar(
                backgroundColor: isSelected ? Colors.deepPurple.shade700 : Colors.deepPurple.shade100,
                radius: 20,
                child: Icon(
                  Icons.place,
                  color: isSelected ? Colors.white : Colors.deepPurple.shade800,
                  size: 22,
                ),
              ),
              title: Text(
                punto.nombre,
                style: GoogleFonts.poppins(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: const Color(0xFF1A1F2B),
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(Icons.location_city_outlined, size: 14, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          punto.ubicacion,
                          style: TextStyle(fontSize: 12, color: Colors.grey.shade700, fontWeight: FontWeight.w500),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.description_outlined, size: 14, color: Colors.grey.shade500),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          punto.descripcion,
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(Icons.route_outlined, size: 14, color: Colors.green.shade700),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          _routeNamesFor(dp, punto),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.green.shade800,
                            fontWeight: FontWeight.w500,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${formatCoordinates(punto.lactitud, punto.longitud)} · a ${formatDistance(_distanceFromReference(punto))} de La Asunción',
                          style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500, fontFamily: 'monospace'),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      InkWell(
                        onTap: () => _copyCoordinates(context, punto),
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: Icon(Icons.copy_rounded,
                              size: 14, color: Colors.deepPurple.shade400),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              onTap: () {
                setState(() {
                  _selectedPunto = punto;
                });
                _mapController.move(LatLng(punto.lactitud, punto.longitud), 15.0);
              },
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: Icon(Icons.copy_rounded,
                        color: Colors.deepPurple.shade300, size: 19),
                    tooltip: 'Copiar coordenadas',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _copyCoordinates(context, punto),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.red, size: 20),
                    tooltip: 'Eliminar parada',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _showDeleteWarningDialog(context, punto),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMapSection(LatLng center, List<Marker> markers) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: center,
                initialZoom: 13.0,
                minZoom: 4.0,
                maxZoom: 19.0,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.tesis.admin',
                ),
                MarkerLayer(markers: markers),
              ],
            ),
            if (_selectedPunto != null)
              Positioned(
                bottom: 12,
                left: 12,
                right: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.15),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.pin_drop, color: Colors.deepPurple.shade700, size: 22),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _selectedPunto!.nombre,
                              style: GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            if (_selectedPunto!.ubicacion.trim().isNotEmpty)
                              Text(
                                _selectedPunto!.ubicacion,
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            if (_selectedPunto!.descripcion.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                _selectedPunto!.descripcion,
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade700),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                            const SizedBox(height: 4),
                            Text(
                              _routeNamesFor(
                                  context.read<DataProvider>(), _selectedPunto!),
                              style: TextStyle(
                                fontSize: 10.5,
                                color: Colors.green.shade800,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${formatCoordinates(_selectedPunto!.lactitud, _selectedPunto!.longitud)} · a ${formatDistance(_distanceFromReference(_selectedPunto!))} de La Asunción',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.grey.shade600,
                                      fontFamily: 'monospace',
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                InkWell(
                                  onTap: () =>
                                      _copyCoordinates(context, _selectedPunto!),
                                  borderRadius: BorderRadius.circular(6),
                                  child: Padding(
                                    padding: const EdgeInsets.all(3),
                                    child: Icon(Icons.copy_rounded,
                                        size: 15,
                                        color: Colors.deepPurple.shade400),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        visualDensity: VisualDensity.compact,
                        onPressed: () => setState(() => _selectedPunto = null),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
