import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import '../../models/route.dart';
import '../../models/punto_control.dart';
import '../../models/transport_unit.dart';
import '../../providers/data_provider.dart';
import '../../utils/responsive.dart';

/// Formulario para crear o editar una ruta de transporte.
/// Permite definir información básica, seleccionar paradas existentes
/// de la lista /puntos-control/punto-controles/todas,
/// y enviar el payload con:
/// {
///   "numero_ruta": "...",
///   "nombre": "...",
///   "descripcion": "...",
///   "tarifa": 1500,
///   "cooperativa_id": "...",
///   "origen_id": paradas.first (ID de control de la parada de origen),
///   "paradas": [3, 4, 5]
/// }
class RouteFormScreen extends StatefulWidget {
  final String cooperativeId;
  final TransportRoute? route;

  const RouteFormScreen({
    super.key,
    required this.cooperativeId,
    this.route,
  });

  @override
  State<RouteFormScreen> createState() => _RouteFormScreenState();
}

class _RouteFormScreenState extends State<RouteFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _idController;
  late TextEditingController _nameController;
  late TextEditingController _descriptionController;
  late TextEditingController _fareController;

  // Paradas seleccionadas para esta ruta en orden secuencial
  final List<PuntoControl> _selectedPuntos = [];
  bool _isLoading = false;
  final MapController _mapController = MapController();
  LatLng _mapCenter = const LatLng(11.0333, -63.8617); // La Asunción, Margarita
  LatLng? _currentPosition;

  bool get isEditing => widget.route != null;

  @override
  void initState() {
    super.initState();
    _idController = TextEditingController(text: widget.route?.id ?? '');
    _nameController = TextEditingController(text: widget.route?.name ?? '');
    _descriptionController =
        TextEditingController(text: widget.route?.description ?? '');
    _fareController =
        TextEditingController(text: widget.route?.fare.toString() ?? '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initializeStops();
    });
    _getCurrentLocation();
  }

  void _initializeStops() {
    final dp = context.read<DataProvider>();
    if (widget.route != null) {
      final puntoMap = {for (var p in dp.puntosControl) p.id: p};

      // Si la ruta trae paradas como lista de IDs
      if (widget.route!.paradas.isNotEmpty) {
        for (final id in widget.route!.paradas) {
          final p = puntoMap[id];
          if (p != null) {
            _selectedPuntos.add(p);
          } else {
            // Fallback con datos de route.stops si existe
            final matchStop = widget.route!.stops.firstWhere(
              (s) => s.id == id,
              orElse: () => RouteStop(
                id: id,
                name: 'Parada $id',
                latitude: 11.0333,
                longitude: -63.8617,
              ),
            );
            _selectedPuntos.add(PuntoControl(
              id: id,
              nombre: matchStop.name,
              descripcion: matchStop.description ?? '',
              ubicacion: matchStop.location ?? '',
              lactitud: matchStop.latitude,
              longitud: matchStop.longitude,
            ));
          }
        }
      } else if (widget.route!.stops.isNotEmpty) {
        for (final s in widget.route!.stops) {
          _selectedPuntos.add(PuntoControl(
            id: s.id ?? 0,
            nombre: s.name,
            descripcion: s.description ?? '',
            ubicacion: s.location ?? '',
            lactitud: s.latitude,
            longitud: s.longitude,
          ));
        }
      }

      if (_selectedPuntos.isNotEmpty) {
        _mapCenter = LatLng(
          _selectedPuntos.first.lactitud,
          _selectedPuntos.first.longitud,
        );
        _mapController.move(_mapCenter, 13.0);
      }
      setState(() {});
    }
  }

  /// Intenta obtener la ubicación actual del dispositivo para centrar el mapa.
  Future<void> _getCurrentLocation() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return;

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) return;
    }

    if (permission == LocationPermission.deniedForever) return;

    try {
      final position = await Geolocator.getCurrentPosition();
      final latLng = LatLng(position.latitude, position.longitude);
      setState(() {
        _currentPosition = latLng;
        if (widget.route == null && _selectedPuntos.isEmpty) {
          _mapCenter = latLng;
          _mapController.move(latLng, 13.0);
        }
      });
    } catch (e) {
      debugPrint('Error getting location: $e');
    }
  }

  @override
  void dispose() {
    _idController.dispose();
    _nameController.dispose();
    _descriptionController.dispose();
    _fareController.dispose();
    super.dispose();
  }

  /// Diálogo para seleccionar paradas existentes de la lista de puntos de control
  void _showSelectExistingStopDialog() {
    final dp = context.read<DataProvider>();
    final available = dp.puntosControl;

    showDialog(
      context: context,
      builder: (ctx) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final filtered = available.where((p) {
              if (searchQuery.isEmpty) return true;
              final q = searchQuery.toLowerCase();
              return p.nombre.toLowerCase().contains(q) ||
                  p.descripcion.toLowerCase().contains(q) ||
                  p.ubicacion.toLowerCase().contains(q);
            }).toList();

            return AlertDialog(
              insetPadding: responsiveDialogInset(ctx),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              title: Row(
                children: [
                  Icon(Icons.checklist_rtl_rounded, color: Colors.green.shade700),
                  const SizedBox(width: 8),
                  Text(
                    'Seleccionar Parada',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
              content: SizedBox(
                width: double.maxFinite,
                height: responsiveDialogHeight(ctx, desktopMax: 450),
                child: Column(
                  children: [
                    TextField(
                      decoration: InputDecoration(
                        hintText: 'Buscar por nombre o ubicación...',
                        prefixIcon: const Icon(Icons.search),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        isDense: true,
                      ),
                      onChanged: (val) {
                        setModalState(() => searchQuery = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: filtered.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.location_off,
                                      size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No se encontraron paradas',
                                    style: TextStyle(color: Colors.grey.shade600),
                                  ),
                                ],
                              ),
                            )
                          : ListView.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, index) {
                                final punto = filtered[index];
                                final isAlreadyAdded = _selectedPuntos
                                    .any((p) => p.id == punto.id);

                                return ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: isAlreadyAdded
                                        ? Colors.green.shade100
                                        : Colors.grey.shade100,
                                    child: Icon(
                                      isAlreadyAdded
                                          ? Icons.check
                                          : Icons.location_on,
                                      color: isAlreadyAdded
                                          ? Colors.green.shade800
                                          : Colors.grey.shade700,
                                      size: 20,
                                    ),
                                  ),
                                  title: Text(
                                    punto.nombre,
                                    style: GoogleFonts.poppins(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  subtitle: Text(
                                    'ID: ${punto.id} • ${punto.ubicacion.isNotEmpty ? punto.ubicacion : punto.descripcion}',
                                    style: const TextStyle(fontSize: 12),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  trailing: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isAlreadyAdded
                                          ? Colors.grey.shade300
                                          : Colors.green.shade700,
                                      foregroundColor: isAlreadyAdded
                                          ? Colors.grey.shade700
                                          : Colors.white,
                                      elevation: 0,
                                      visualDensity: VisualDensity.compact,
                                    ),
                                    onPressed: isAlreadyAdded
                                        ? null
                                        : () {
                                            setState(() {
                                              _selectedPuntos.add(punto);
                                              _mapCenter = LatLng(
                                                punto.lactitud,
                                                punto.longitud,
                                              );
                                              _mapController.move(_mapCenter, 14.0);
                                            });
                                            Navigator.pop(ctx);
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                    'Parada "${punto.nombre}" agregada a la ruta'),
                                                backgroundColor:
                                                    Colors.green.shade700,
                                              ),
                                            );
                                          },
                                    child: Text(
                                        isAlreadyAdded ? 'Agregada' : 'Agregar'),
                                  ),
                                );
                              },
                            ),
                    ),
                  ],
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
      },
    );
  }

  /// Guarda la ruta y sus paradas después de validar el formulario.
  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedPuntos.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'Debes seleccionar al menos una parada para la ruta.'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    final dataProvider = context.read<DataProvider>();
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final fare = int.parse(_fareController.text.trim());

    // Generar arreglo de IDs de paradas
    final List<int> paradaIds = _selectedPuntos.map((p) => p.id).toList();
    // origen_id corresponde al ID de control de la primera parada (origen)
    final int origenId = paradaIds.first;

    // Convertir a RouteStop para la estructura visual
    final List<RouteStop> stops = _selectedPuntos
        .map((p) => RouteStop(
              id: p.id,
              name: p.nombre,
              latitude: p.lactitud,
              longitude: p.longitud,
              description: p.descripcion,
              location: p.ubicacion,
            ))
        .toList();

    try {
      if (widget.route == null) {
        await dataProvider.addRoute(
          id: _idController.text.trim(),
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          fare: fare,
          cooperativeId: widget.cooperativeId,
          originId: origenId,
          paradas: paradaIds,
          stops: stops,
        );
      } else {
        await dataProvider.updateRoute(
          id: widget.route!.id,
          name: _nameController.text.trim(),
          description: _descriptionController.text.trim(),
          fare: fare,
          cooperativeId: widget.cooperativeId,
          originId: origenId,
          paradas: paradaIds,
          stops: stops,
        );
      }

      if (!mounted) return;

      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(widget.route == null
              ? 'Ruta creada exitosamente'
              : 'Ruta actualizada exitosamente'),
          backgroundColor: Colors.green.shade800,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Error al guardar ruta: $e'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  /// Muestra una confirmación antes de eliminar una ruta.
  void _showDeleteRouteDialog(BuildContext context, DataProvider dataProvider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: responsiveDialogInset(ctx),
        title: Text('Confirmar eliminación',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content: Text(
            '¿Está seguro de eliminar la ruta "${widget.route!.name}"? Sus unidades dejarán de estar asignadas a esta ruta.'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              dataProvider.deleteRoute(widget.route!.id);
              Navigator.of(ctx).pop(); // pop dialog
              Navigator.of(context).pop(); // pop RouteFormScreen
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Ruta eliminada')),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              elevation: 0,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  /// Abre un diálogo para asignar una unidad disponible a la ruta actual.
  void _showAssignUnitDialog(BuildContext context, DataProvider dataProvider) {
    final allUnits = dataProvider.getUnitsByCooperative(widget.cooperativeId);
    final assignableUnits =
        allUnits.where((u) => u.routeId != widget.route?.id).toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding: responsiveDialogInset(ctx),
          title: Text(
            'Asignar Unidad a la Ruta',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: assignableUnits.isEmpty
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.directions_bus_filled_outlined,
                          size: 48, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        'No hay unidades disponibles para asignar.',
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
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: Colors.orange.shade100,
                          child: Icon(Icons.directions_bus,
                              color: Colors.orange.shade800),
                        ),
                        title: Text(
                          'Unidad ${unit.unitNumber}',
                          style:
                              GoogleFonts.poppins(fontWeight: FontWeight.w500),
                        ),
                        subtitle: Text('Placa: ${unit.plate}'),
                        onTap: () {
                          dataProvider.assignRouteToUnit(
                              unit.id, widget.route!.id);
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

  @override
  Widget build(BuildContext context) {
    final dataProvider = context.watch<DataProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isEditing ? 'Editar Ruta' : 'Nueva Ruta',
          style: GoogleFonts.poppins(
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF1A1F2B),
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: _isLoading ? null : _handleSave,
            icon: const Icon(Icons.check, color: Colors.white),
            label: Text(
              'Guardar',
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              color: Colors.green.shade700,
              height: 10,
            ),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    _buildSectionTitle(
                        'Información General', Icons.info_outline),
                    const SizedBox(height: 12),
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: Colors.grey.shade200),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          children: [
                            _buildTextField(
                              controller: _idController,
                              label: 'Número de Ruta (Ej: RUTA-100)',
                              icon: Icons.numbers,
                              enabled: !isEditing,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _nameController,
                              label: 'Nombre de la Ruta',
                              icon: Icons.route,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _descriptionController,
                              label: 'Descripción de la Ruta',
                              icon: Icons.description_outlined,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _fareController,
                              label: 'Tarifa (Ej: 1500)',
                              icon: Icons.attach_money,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            // Indicador de origen_id automático basado en la primera parada
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: Colors.blue.shade200),
                              ),
                              child: Row(
                                children: [
                                  Icon(Icons.info_outline,
                                      color: Colors.blue.shade700),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          _selectedPuntos.isEmpty
                                              ? 'origen_id: se calcula con la primera parada'
                                              : 'origen_id (parada de origen): ${_selectedPuntos.first.id} - ${_selectedPuntos.first.nombre}',
                                          style: GoogleFonts.poppins(
                                            fontWeight: FontWeight.bold,
                                            color: Colors.blue.shade900,
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          'Paradas seleccionadas: [${_selectedPuntos.map((p) => p.id).join(', ')}]',
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.blue.shade800,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _buildSectionTitle(
                            'Paradas de la Ruta (${_selectedPuntos.length})',
                            Icons.location_on),
                        ElevatedButton.icon(
                          onPressed: _showSelectExistingStopDialog,
                          icon: const Icon(Icons.playlist_add, size: 18),
                          label: const Text('Elegir Paradas'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.blue.shade700,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Selecciona paradas registradas usando el botón "Elegir Paradas".',
                      style:
                          TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        height: MediaQuery.sizeOf(context).width <= 600
                            ? 220
                            : 320,
                        decoration: BoxDecoration(
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _mapCenter,
                                initialZoom: 13.0,
                                // El mapa solo muestra las paradas seleccionadas (sin crear nuevas al tocar)
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.tesis.admin',
                                ),
                                if (_selectedPuntos.length > 1)
                                  PolylineLayer(
                                    polylines: [
                                      Polyline(
                                        points: _selectedPuntos
                                            .map((p) => LatLng(
                                                p.lactitud, p.longitud))
                                            .toList(),
                                        color: Colors.green.shade700,
                                        strokeWidth: 4.0,
                                      ),
                                    ],
                                  ),
                                MarkerLayer(
                                  markers: [
                                    if (_currentPosition != null)
                                      Marker(
                                        point: _currentPosition!,
                                        width: 40,
                                        height: 40,
                                        child: Container(
                                          decoration: BoxDecoration(
                                            color: Colors.blue
                                                .withValues(alpha: 0.3),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                                color: Colors.blue, width: 2),
                                          ),
                                          child: const Center(
                                            child: Icon(Icons.my_location,
                                                color: Colors.blue, size: 20),
                                          ),
                                        ),
                                      ),
                                    ..._selectedPuntos.asMap().entries.map((entry) {
                                      final index = entry.key;
                                      final punto = entry.value;
                                      return Marker(
                                        point: LatLng(
                                            punto.lactitud, punto.longitud),
                                        width: 90,
                                        height: 70,
                                        child: Column(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      horizontal: 5,
                                                      vertical: 2),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                                boxShadow: const [
                                                  BoxShadow(
                                                      blurRadius: 3,
                                                      color: Colors.black26)
                                                ],
                                              ),
                                              child: Text(
                                                '${index + 1}. ${punto.nombre}',
                                                style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight:
                                                        FontWeight.bold),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Icon(
                                              index == 0
                                                  ? Icons.location_on
                                                  : (index ==
                                                          _selectedPuntos.length - 1
                                                      ? Icons.flag
                                                      : Icons.pin_drop),
                                              color: index == 0
                                                  ? Colors.green.shade700
                                                  : (index ==
                                                          _selectedPuntos.length - 1
                                                      ? Colors.red.shade700
                                                      : Colors.orange.shade700),
                                              size: 32,
                                            ),
                                          ],
                                        ),
                                      );
                                    }),
                                  ],
                                ),
                              ],
                            ),
                            Positioned(
                              right: 12,
                              bottom: 12,
                              child: FloatingActionButton.small(
                                onPressed: _getCurrentLocation,
                                backgroundColor: Colors.white,
                                foregroundColor: Colors.blue.shade700,
                                child: const Icon(Icons.my_location),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (_selectedPuntos.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(32),
                        decoration: BoxDecoration(
                          color: Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            Icon(Icons.add_location_alt_outlined,
                                size: 48, color: Colors.grey.shade400),
                            const SizedBox(height: 8),
                            Text('Aún no has agregado paradas a esta ruta',
                                style: TextStyle(color: Colors.grey.shade500)),
                            const SizedBox(height: 8),
                            ElevatedButton.icon(
                              onPressed: _showSelectExistingStopDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Elegir de paradas guardadas'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: Colors.green.shade700,
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _selectedPuntos.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final punto = _selectedPuntos[index];
                          return Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: Colors.grey.shade200),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 10, 8, 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      CircleAvatar(
                                        radius: 16,
                                        backgroundColor: index == 0
                                            ? Colors.green.shade100
                                            : (index ==
                                                    _selectedPuntos.length - 1
                                                ? Colors.red.shade100
                                                : Colors.orange.shade100),
                                        child: Text('${index + 1}',
                                            style: TextStyle(
                                                fontSize: 13,
                                                color: index == 0
                                                    ? Colors.green.shade800
                                                    : (index ==
                                                            _selectedPuntos
                                                                    .length -
                                                                1
                                                        ? Colors.red.shade800
                                                        : Colors.orange
                                                            .shade800),
                                                fontWeight: FontWeight.bold)),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              children: [
                                                Expanded(
                                                  child: Text(punto.nombre,
                                                      maxLines: 1,
                                                      overflow: TextOverflow
                                                          .ellipsis,
                                                      style: GoogleFonts.poppins(
                                                          fontWeight:
                                                              FontWeight.w600)),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                      horizontal: 6,
                                                      vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: Colors.grey.shade100,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            4),
                                                  ),
                                                  child: Text(
                                                    'ID: ${punto.id}',
                                                    style: TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            Colors.grey.shade700,
                                                        fontWeight:
                                                            FontWeight.w500),
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '${punto.ubicacion.isNotEmpty ? "${punto.ubicacion} • " : ""}${punto.lactitud.toStringAsFixed(4)}, ${punto.longitud.toStringAsFixed(4)}',
                                              style:
                                                  const TextStyle(fontSize: 12),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.end,
                                    children: [
                                      if (index > 0)
                                        IconButton(
                                          icon: const Icon(Icons.arrow_upward,
                                              size: 18),
                                          tooltip: 'Subir',
                                          visualDensity:
                                              VisualDensity.compact,
                                          onPressed: () {
                                            setState(() {
                                              final item = _selectedPuntos
                                                  .removeAt(index);
                                              _selectedPuntos.insert(
                                                  index - 1, item);
                                            });
                                          },
                                        ),
                                      if (index < _selectedPuntos.length - 1)
                                        IconButton(
                                          icon: const Icon(
                                              Icons.arrow_downward,
                                              size: 18),
                                          tooltip: 'Bajar',
                                          visualDensity:
                                              VisualDensity.compact,
                                          onPressed: () {
                                            setState(() {
                                              final item = _selectedPuntos
                                                  .removeAt(index);
                                              _selectedPuntos.insert(
                                                  index + 1, item);
                                            });
                                          },
                                        ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_outline,
                                            color: Colors.red),
                                        tooltip: 'Eliminar parada',
                                        visualDensity: VisualDensity.compact,
                                        onPressed: () {
                                          setState(() {
                                            _selectedPuntos.removeAt(index);
                                          });
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    if (isEditing) ...[
                      const SizedBox(height: 24),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          _buildSectionTitle('Unidades Asignadas',
                              Icons.directions_bus_outlined),
                          TextButton.icon(
                            onPressed: () =>
                                _showAssignUnitDialog(context, dataProvider),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Asignar'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Builder(
                        builder: (context) {
                          final List<TransportUnit> routeUnits =
                              dataProvider.getUnitsByRoute(widget.route!.id);
                          if (routeUnits.isEmpty) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(24),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.directions_bus_outlined,
                                      size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 8),
                                  Text(
                                    'No hay unidades asignadas a esta ruta',
                                    style: TextStyle(
                                        color: Colors.grey.shade500,
                                        fontSize: 13),
                                  ),
                                ],
                              ),
                            );
                          }
                          return ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: routeUnits.length,
                            separatorBuilder: (context, index) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final unit = routeUnits[index];
                              return Card(
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(color: Colors.grey.shade200),
                                ),
                                child: ListTile(
                                  leading: CircleAvatar(
                                    backgroundColor: Colors.orange.shade100,
                                    child: Icon(Icons.directions_bus,
                                        color: Colors.orange.shade800),
                                  ),
                                  title: Text(
                                    'Unidad ${unit.unitNumber}',
                                    style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w500),
                                  ),
                                  subtitle: Text('Placa: ${unit.plate}'),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.link_off,
                                        color: Colors.red),
                                    tooltip: 'Desasignar',
                                    onPressed: () {
                                      showDialog(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          insetPadding:
                                              responsiveDialogInset(ctx),
                                          title: Text('Confirmar desasignación',
                                              style: GoogleFonts.poppins(
                                                  fontWeight: FontWeight.bold)),
                                          content: Text(
                                              '¿Está seguro de quitar la unidad "${unit.unitNumber}" de esta ruta?'),
                                          shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(16)),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(ctx).pop(),
                                              child: const Text('Cancelar'),
                                            ),
                                            ElevatedButton(
                                              onPressed: () {
                                                dataProvider.unassignRouteFromUnit(
                                                    unit.id);
                                                Navigator.of(ctx).pop();
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                      content: Text(
                                                          'Unidad desasignada')),
                                                );
                                              },
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: Colors.red,
                                                foregroundColor: Colors.white,
                                                elevation: 0,
                                              ),
                                              child:
                                                  const Text('Desasignar'),
                                            ),
                                          ],
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 24),
                      OutlinedButton.icon(
                        onPressed: () =>
                            _showDeleteRouteDialog(context, dataProvider),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Eliminar Ruta'),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 18),
                          minimumSize: const Size(double.infinity, 0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ],
                    const SizedBox(height: 32),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: Colors.green.shade700, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: GoogleFonts.poppins(
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Colors.grey.shade800,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool enabled = true,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 22, color: Colors.green.shade700),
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
          borderSide: BorderSide(color: Colors.green.shade700, width: 2),
        ),
        disabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.grey.shade200),
        ),
        filled: true,
        fillColor: enabled ? Colors.white : Colors.grey.shade100,
      ),
    );
  }
}
