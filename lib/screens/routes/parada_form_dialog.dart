import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../../models/punto_control.dart';
import '../../providers/data_provider.dart';
import '../../utils/responsive.dart';

/// Diálogo o pantalla modal para crear una nueva parada (Punto de Control).
/// Permite ingresar:
/// - Nombre de la parada
/// - Ubicación por descripción (municipio, calle, pueblo, etc.)
/// - Descripción detallada
/// - Coordenadas (latitud y longitud) marcando manualmente el punto en un mapa interactivo.
/// La vista del mapa inicia en la ubicación actual (si está disponible) o por defecto en La Asunción, Margarita, Nueva Esparta.
class ParadaFormDialog extends StatefulWidget {
  final LatLng? initialPosition;

  const ParadaFormDialog({
    super.key,
    this.initialPosition,
  });

  static Future<PuntoControl?> show(BuildContext context, {LatLng? initialPosition}) {
    return showDialog<PuntoControl>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ParadaFormDialog(initialPosition: initialPosition),
    );
  }

  @override
  State<ParadaFormDialog> createState() => _ParadaFormDialogState();
}

class _ParadaFormDialogState extends State<ParadaFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final MapController _mapController;

  // Municipios del Estado Nueva Esparta con sus capitales
  static const List<String> _municipios = [
    'Antolín del Campo - Plaza de Paraguachí',
    'Arismendi - La Asunción',
    'Antonio Díaz - San Juan Bautista',
    'García - El Valle del Espíritu Santo',
    'Gómez - Santa Ana',
    'Maneiro - Pampatar',
    'Marcano - Juan Griego',
    'Mariño - Porlamar',
    'Península de Macanao - Boca de Río',
    'Tubores - Punta de Piedras',
    'Villalba - San Pedro de Coche',
  ];
  String? _selectedMunicipio;
  int _formVersion = 0;

  // Capital de Nueva Esparta (La Asunción, Margarita, Venezuela) como punto inicial
  static const LatLng _laAsuncionPosition = LatLng(11.0333, -63.8617);

  LatLng _selectedPosition = _laAsuncionPosition;
  bool _isLocating = false;
  bool _isSubmitting = false;
  String? _errorMessage;
  String? _successMessage;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    if (widget.initialPosition != null) {
      _selectedPosition = widget.initialPosition!;
    }
    _nameController = TextEditingController();
    _descriptionController = TextEditingController();

    // Intentar obtener la ubicación actual si no se proveyó una posición previa
    if (widget.initialPosition == null) {
      _determineCurrentPosition();
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    _nameController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  /// Intenta obtener la ubicación actual del usuario mediante GPS/navegador.
  /// Si no es posible o el usuario deniega permisos, mantiene la posición en La Asunción, Nueva Esparta.
  Future<void> _determineCurrentPosition() async {
    setState(() => _isLocating = true);

    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() => _isLocating = false);
        return;
      }

      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          setState(() => _isLocating = false);
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() => _isLocating = false);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 5),
        ),
      );

      if (!mounted) return;
      final currentLatLng = LatLng(position.latitude, position.longitude);
      setState(() {
        _selectedPosition = currentLatLng;
        _isLocating = false;
      });
      _mapController.move(currentLatLng, 14.0);
    } catch (e) {
      debugPrint('No se pudo obtener la ubicación actual, manteniendo La Asunción: $e');
      if (mounted) {
        setState(() => _isLocating = false);
      }
    }
  }

  void _moveToLaAsuncion() {
    setState(() {
      _selectedPosition = _laAsuncionPosition;
    });
    _mapController.move(_laAsuncionPosition, 14.0);
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final dp = context.read<DataProvider>();
      final createdPunto = await dp.addPuntoControl(
        nombre: _nameController.text.trim(),
        descripcion: _descriptionController.text.trim(),
        ubicacion: _selectedMunicipio ?? '',
        lactitud: _selectedPosition.latitude,
        longitud: _selectedPosition.longitude,
      );

      if (!mounted) return;
      _nameController.clear();
      _descriptionController.clear();
      _formKey.currentState?.reset();
      setState(() {
        _selectedMunicipio = null;
        _formVersion++;
        _isSubmitting = false;
        _errorMessage = null;
        _successMessage =
            'Parada "${createdPunto.nombre}" creada exitosamente. Puedes seguir creando paradas.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorMessage = 'Error al crear la parada: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDesktop = MediaQuery.of(context).size.width > 800;
    final isMobile = MediaQuery.sizeOf(context).width <= 600;

    return Dialog(
      insetPadding: responsiveDialogInset(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isDesktop ? 900 : 500,
          maxHeight: responsiveDialogHeight(context, desktopMax: 700),
        ),
        child: Padding(
          padding: EdgeInsets.all(isMobile ? 16.0 : 24.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.deepPurple.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.place, color: Colors.deepPurple.shade700, size: 26),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Crear Nueva Parada',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                        Text(
                          'Ubicación inicial: La Asunción, Nueva Esparta o tu posición actual',
                          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 24),

              if (_successMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.green.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_outline,
                          color: Colors.green.shade700, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _successMessage!,
                          style: TextStyle(
                              color: Colors.green.shade800, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.red.shade50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.red.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: Colors.red.shade800, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],

              Expanded(
                child: isDesktop ? _buildDesktopLayout() : _buildMobileLayout(),
              ),

              const SizedBox(height: 16),
              const Divider(height: 1),
              const SizedBox(height: 16),

              // Botones de acción
              Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  TextButton(
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                    child: Text('Cancelar', style: GoogleFonts.poppins(color: Colors.grey.shade700)),
                  ),
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _submit,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.save),
                    label: Text(
                      _isSubmitting ? 'Guardando...' : 'Crear Parada',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.deepPurple.shade700,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0,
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

  Widget _buildDesktopLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Formulario a la izquierda
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            child: _buildFormFields(),
          ),
        ),
        const SizedBox(width: 20),
        // Mapa a la derecha
        Expanded(
          flex: 6,
          child: _buildMapPicker(),
        ),
      ],
    );
  }

  Widget _buildMobileLayout() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildFormFields(),
          const SizedBox(height: 16),
          SizedBox(
            height: 280,
            child: _buildMapPicker(),
          ),
        ],
      ),
    );
  }

  Widget _buildFormFields() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Nombre de la parada
          Text(
            'Nombre de la Parada',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _nameController,
            decoration: InputDecoration(
              hintText: 'Ej: Oeste, Terminal Central, Plaza Bolívar',
              prefixIcon: const Icon(Icons.label_outline, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'El nombre es obligatorio';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Municipio (lista seleccionable)
          Text(
            'Municipio',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 6),
          DropdownButtonFormField<String>(
            key: ValueKey('municipio_$_formVersion'),
            initialValue: _selectedMunicipio,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: 'Seleccione un municipio',
              prefixIcon: const Icon(Icons.location_city_outlined, size: 20),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            items: _municipios.map((municipio) {
              return DropdownMenuItem<String>(
                value: municipio,
                child: Text(
                  municipio,
                  style: const TextStyle(fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }).toList(),
            onChanged: (value) {
              setState(() => _selectedMunicipio = value);
            },
            validator: (value) =>
                value == null ? 'Seleccione un municipio' : null,
          ),
          const SizedBox(height: 16),

          // Descripción de la parada
          Text(
            'Descripción Detallada',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 6),
          TextFormField(
            controller: _descriptionController,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'Ej: Cerca de la plaza central, parada techada',
              prefixIcon: const Padding(
                padding: EdgeInsets.only(bottom: 24),
                child: Icon(Icons.description_outlined, size: 20),
              ),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            ),
            validator: (value) {
              if (value == null || value.trim().isEmpty) {
                return 'La descripción es obligatoria';
              }
              return null;
            },
          ),
          const SizedBox(height: 16),

          // Coordenadas seleccionadas
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.gps_fixed, size: 16, color: Colors.deepPurple.shade700),
                    const SizedBox(width: 6),
                    Text(
                      'PUNTO GEOGRÁFICO SELECCIONADO',
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.deepPurple.shade900,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Latitud: ${_selectedPosition.latitude.toStringAsFixed(6)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                Text(
                  'Longitud: ${_selectedPosition.longitude.toStringAsFixed(6)}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '💡 Toca cualquier punto del mapa para cambiar las coordenadas.',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMapPicker() {
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(color: Colors.grey.shade300),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _selectedPosition,
                initialZoom: 13.5,
                minZoom: 4.0,
                maxZoom: 19.0,
                onTap: (tapPosition, point) {
                  setState(() {
                    _selectedPosition = point;
                  });
                },
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.tesis.admin',
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selectedPosition,
                      width: 48,
                      height: 48,
                      child: const Icon(
                        Icons.location_on,
                        color: Colors.red,
                        size: 44,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            // Botones de acceso rápido arriba a la derecha
            Positioned(
              top: 10,
              right: 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  // Botón mi ubicación
                  ElevatedButton.icon(
                    onPressed: _isLocating ? null : _determineCurrentPosition,
                    icon: _isLocating
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.deepPurple),
                          )
                        : const Icon(Icons.my_location, size: 16),
                    label: Text(
                      _isLocating ? 'Obteniendo GPS...' : 'Mi Ubicación',
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.deepPurple.shade800,
                      elevation: 3,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                  const SizedBox(height: 6),
                  // Botón La Asunción
                  ElevatedButton.icon(
                    onPressed: _moveToLaAsuncion,
                    icon: const Icon(Icons.near_me, size: 16),
                    label: Text(
                      'La Asunción (Margarita)',
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: Colors.teal.shade800,
                      elevation: 3,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ],
              ),
            ),
            // Indicador en la parte inferior
            Positioned(
              bottom: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.92),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.1),
                      blurRadius: 4,
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.touch_app, size: 16, color: Colors.deepPurple),
                    const SizedBox(width: 4),
                    Text(
                      'Toca el mapa para mover la parada',
                      style: GoogleFonts.poppins(fontSize: 11, fontWeight: FontWeight.w600),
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
