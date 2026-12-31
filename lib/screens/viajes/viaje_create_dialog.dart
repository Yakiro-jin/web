import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/cooperative.dart';
import '../../models/route.dart';
import '../../models/system_user.dart';
import '../../models/transport_unit.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import '../../services/api_service.dart';
import '../../utils/responsive.dart';

/// Diálogo para la creación de un nuevo viaje.
/// Obtiene los usuarios de la cooperativa actual a través de /usuarios/Obtener-usuarios-cooperativa/:cooperativa,
/// permite seleccionar el conductor mostrando su nombre, username y cédula,
/// filtra las rutas y vehículos de la cooperativa actual,
/// y crea el viaje con las coordenadas iniciales de Nueva Esparta (La Asunción).
class ViajeCreateDialog extends StatefulWidget {
  final Cooperative cooperative;
  final String? initialVehiculoPlaca;

  const ViajeCreateDialog({
    super.key,
    required this.cooperative,
    this.initialVehiculoPlaca,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Cooperative cooperative,
    String? initialVehiculoPlaca,
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ViajeCreateDialog(
        cooperative: cooperative,
        initialVehiculoPlaca: initialVehiculoPlaca,
      ),
    );
  }

  @override
  State<ViajeCreateDialog> createState() => _ViajeCreateDialogState();
}

class _ViajeCreateDialogState extends State<ViajeCreateDialog> {
  bool _isLoadingUsers = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  List<SystemUser> _coopUsers = [];
  SystemUser? _selectedUser;

  TransportRoute? _selectedRoute;
  TransportUnit? _selectedUnit;

  // Capital de Nueva Esparta (La Asunción, Margarita, Venezuela)
  static const double _defaultLatitude = 11.0333;
  static const double _defaultLongitude = -63.8617;

  @override
  void initState() {
    super.initState();
    _loadCooperativeUsers();
    // Sincronizar los viajes activos para conocer conductores y unidades ocupados.
    context.read<DataProvider>().refreshViajes(widget.cooperative.name);
  }

  /// Indica si un usuario (conductor) está asignado a un viaje en curso.
  bool _isUserOccupied(DataProvider dp, String username) {
    final target = username.trim().toLowerCase();
    if (target.isEmpty) return false;
    return dp.activeViajes.any((v) {
      final byUsername = v.username.trim().toLowerCase();
      final byNested =
          (v.usuarioUsername ?? '').trim().toLowerCase();
      return byUsername == target || byNested == target;
    });
  }

  /// Indica si una unidad (placa) está asignada a un viaje en curso.
  bool _isUnitOccupied(DataProvider dp, String plate) {
    final target = plate.trim().toUpperCase();
    if (target.isEmpty) return false;
    return dp.activeViajes.any((v) {
      final byId = v.idVehiculo.trim().toUpperCase();
      final byNested = (v.vehiculoPlaca ?? '').trim().toUpperCase();
      return byId == target || byNested == target;
    });
  }

  bool _belongsToCurrentCooperative(SystemUser user) {
    final coopId = user.cooperativaId.trim().toLowerCase();
    if (coopId.isEmpty) return true; // proviene de la consulta por cooperativa
    return coopId == widget.cooperative.id.trim().toLowerCase() ||
        coopId == widget.cooperative.name.trim().toLowerCase();
  }

  /// Solo los usuarios con rol Conductor pueden seleccionarse para un viaje.
  /// La comparación ignora mayúsculas/minúsculas porque el backend puede
  /// devolver valores como "conductor" o "Conductor".
  static bool _isDriverRole(SystemUser user) {
    return user.rol.trim().toLowerCase() == 'conductor';
  }

  Future<void> _loadCooperativeUsers() async {
    setState(() {
      _isLoadingUsers = true;
      _errorMessage = null;
    });

    try {
      // 1. Obtener los usuarios de la cooperativa a través del endpoint
      final fetched =
          await ApiService.getUsuariosPorCooperativa(widget.cooperative.name);
      final users = fetched
          .where(_belongsToCurrentCooperative)
          .where(_isDriverRole)
          .toList();

      // Si la lista vino vacía desde el endpoint por nombre, intentar con el DataProvider
      List<SystemUser> finalUsers = users;
      if (finalUsers.isEmpty && mounted) {
        finalUsers = context
            .read<UsersProvider>()
            .usersForCooperative(
              widget.cooperative.id,
              cooperativeName: widget.cooperative.name,
            )
            .where(_isDriverRole)
            .toList();
      }

      if (mounted) {
        setState(() {
          _coopUsers = finalUsers;
          _isLoadingUsers = false;
        });

        // Preseleccionar vehículo si fue proporcionado y está disponible
        final dp = context.read<DataProvider>();
        if (widget.initialVehiculoPlaca != null) {
          final units = _getFilteredUnits(dp);
          final match = units
              .where((u) =>
                  u.plate == widget.initialVehiculoPlaca &&
                  !_isUnitOccupied(dp, u.plate))
              .toList();
          if (match.isNotEmpty) {
            setState(() {
              _selectedUnit = match.first;
              if (_selectedUnit?.routeId != null) {
                final routes = _getFilteredRoutes(dp);
                final rMatch = routes
                    .where((r) => r.id == _selectedUnit!.routeId)
                    .toList();
                if (rMatch.isNotEmpty) {
                  _selectedRoute = rMatch.first;
                }
              }
            });
          }
        }
      }
    } catch (e) {
      if (mounted) {
        // Fallback a los usuarios cacheados en UsersProvider
        final fallbackUsers = context
            .read<UsersProvider>()
            .usersForCooperative(
              widget.cooperative.id,
              cooperativeName: widget.cooperative.name,
            )
            .where(_isDriverRole)
            .toList();

        setState(() {
          _coopUsers = fallbackUsers;
          _isLoadingUsers = false;
        });
      }
    }
  }

  List<TransportRoute> _getFilteredRoutes(DataProvider dp) {
    return dp.routes.where((r) {
      final matchesCoop = r.cooperativeId.toLowerCase() == widget.cooperative.id.toLowerCase() ||
          r.cooperativeId.toLowerCase() == widget.cooperative.name.toLowerCase();
      return matchesCoop;
    }).toList();
  }

  List<TransportUnit> _getFilteredUnits(DataProvider dp) {
    return dp.units.where((u) {
      return u.cooperativeId.toLowerCase() == widget.cooperative.id.toLowerCase() ||
          u.cooperativeId.toLowerCase() == widget.cooperative.name.toLowerCase();
    }).toList();
  }

  Future<void> _handleCreateViaje() async {
    final dp = context.read<DataProvider>();
    if (_selectedUser == null) {
      setState(() => _errorMessage = 'Por favor selecciona un conductor');
      return;
    }
    if (_isUserOccupied(dp, _selectedUser!.username)) {
      setState(() => _errorMessage =
          'El conductor seleccionado ya tiene un viaje activo. Finaliza ese viaje antes de reutilizarlo.');
      return;
    }
    if (_selectedRoute == null) {
      setState(() => _errorMessage = 'Por favor selecciona una ruta');
      return;
    }
    if (_selectedUnit == null) {
      setState(() => _errorMessage = 'Por favor selecciona un vehículo');
      return;
    }
    if (_isUnitOccupied(dp, _selectedUnit!.plate)) {
      setState(() => _errorMessage =
          'La unidad seleccionada ya está asignada a un viaje activo. Finaliza ese viaje antes de reutilizarla.');
      return;
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final fechaInicio = DateTime.now();

      final viaje = await dp.createViaje(
        fechaInicio: fechaInicio,
        fechaFinal: null,
        lactitud: _defaultLatitude,
        longitud: _defaultLongitude,
        username: _selectedUser!.username,
        idVehiculo: _selectedUnit!.plate,
        idRuta: _selectedRoute!.id, // numero_ruta
        incidenciaId: null,
      );

      if (!mounted) return;

      if (viaje != null) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Viaje #${viaje.idViaje} iniciado exitosamente para el vehículo ${_selectedUnit!.plate}',
              style: const TextStyle(color: Colors.white),
            ),
            backgroundColor: Colors.green.shade700,
            duration: const Duration(seconds: 4),
          ),
        );
      } else {
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'No se pudo crear el viaje. Verifica la conexión o el servidor.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _errorMessage = 'Error al crear el viaje: $e';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final availableRoutes = _getFilteredRoutes(dp);
    final allUnits = _getFilteredUnits(dp);
    final availableUnits = allUnits
        .where((u) => !_isUnitOccupied(dp, u.plate))
        .toList();
    final availableUsers = _coopUsers
        .where((u) => !_isUserOccupied(dp, u.username))
        .toList();

    final validSelectedUser = _selectedUser != null &&
            availableUsers.any((u) => u.id == _selectedUser!.id)
        ? _selectedUser
        : null;
    final validSelectedUnit = _selectedUnit != null &&
            availableUnits.any((u) => u.id == _selectedUnit!.id)
        ? _selectedUnit
        : null;

    final isMobile = MediaQuery.sizeOf(context).width <= 600;
    return Dialog(
      insetPadding: responsiveDialogInset(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: responsiveDialogHeight(context, desktopMax: 720),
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
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(Icons.navigation_rounded, color: Colors.orange.shade800, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Crear Nuevo Viaje',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                        Text(
                          'Cooperativa: ${widget.cooperative.name}',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const Divider(height: 24),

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
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Selector de Usuario / Conductor
                      Text(
                        '1. Seleccionar Conductor',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: const Color(0xFF1A1F2B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (_isLoadingUsers)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12.0),
                          child: Center(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                                SizedBox(width: 10),
                                Text('Cargando usuarios de la cooperativa...', style: TextStyle(fontSize: 13)),
                              ],
                            ),
                          ),
                        )
                      else if (_coopUsers.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Text(
                            'No se encontraron conductores para esta cooperativa.',
                            style: TextStyle(fontSize: 13, color: Colors.brown),
                          ),
                        )
                      else if (availableUsers.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Text(
                            'Todos los conductores de esta cooperativa están en un viaje activo.',
                            style: TextStyle(fontSize: 13, color: Colors.brown),
                          ),
                        )
                      else ...[
                        DropdownButtonFormField<SystemUser>(
                          key: ValueKey('viaje_user_${validSelectedUser?.id ?? 'none'}'),
                          initialValue: validSelectedUser,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            prefixIcon: const Icon(Icons.person_outline),
                            hintText: 'Seleccione el conductor',
                          ),
                          items: availableUsers.map((user) {
                            final nombreDisplay = '${user.nombre} ${user.apellido}'.trim();
                            final label = nombreDisplay.isNotEmpty
                                ? '$nombreDisplay (@${user.username})'
                                : '@${user.username}';
                            final cedulaText = user.cedula.isNotEmpty ? ' - C.I. ${user.cedula}' : '';
                            return DropdownMenuItem<SystemUser>(
                              value: user,
                              child: Text(
                                '$label$cedulaText',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }).toList(),
                          onChanged: _isSubmitting ? null : (u) => setState(() => _selectedUser = u),
                        ),
                        if (availableUsers.length < _coopUsers.length)
                          Padding(
                            padding: const EdgeInsets.only(top: 6.0),
                            child: Text(
                              '${_coopUsers.length - availableUsers.length} conductor(es) no disponible(s) por estar en un viaje activo.',
                              style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
                            ),
                          ),
                      ],

                      if (validSelectedUser != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6.0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.green.shade50,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.check_circle_outline, size: 14, color: Colors.green.shade700),
                                const SizedBox(width: 6),
                                Text(
                                  'Conductor seleccionado: ${validSelectedUser.username}',
                                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.green.shade800),
                                ),
                              ],
                            ),
                          ),
                        ),

                      const SizedBox(height: 20),

                      // 2. Selector de Ruta
                      Text(
                        '2. Seleccionar Ruta',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: const Color(0xFF1A1F2B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (availableRoutes.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Text(
                            'No hay rutas registradas para esta cooperativa.',
                            style: TextStyle(fontSize: 13, color: Colors.brown),
                          ),
                        )
                      else
                        DropdownButtonFormField<TransportRoute>(
                          initialValue: _selectedRoute,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            prefixIcon: const Icon(Icons.route_outlined),
                            hintText: 'Seleccione la ruta',
                          ),
                          items: availableRoutes.map((route) {
                            return DropdownMenuItem<TransportRoute>(
                              value: route,
                              child: Text(
                                '${route.name} (${route.id})',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }).toList(),
                          onChanged: _isSubmitting ? null : (r) => setState(() => _selectedRoute = r),
                        ),

                      const SizedBox(height: 20),

                      // 3. Selector de Vehículo
                      Text(
                        '3. Seleccionar Vehículo (Unidad de Transporte)',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                          color: const Color(0xFF1A1F2B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      if (allUnits.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Text(
                            'No hay vehículos registrados para esta cooperativa.',
                            style: TextStyle(fontSize: 13, color: Colors.brown),
                          ),
                        )
                      else if (availableUnits.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.amber.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.amber.shade200),
                          ),
                          child: const Text(
                            'Todos los vehículos de esta cooperativa están en un viaje activo.',
                            style: TextStyle(fontSize: 13, color: Colors.brown),
                          ),
                        )
                      else ...[
                        DropdownButtonFormField<TransportUnit>(
                          key: ValueKey('viaje_unit_${validSelectedUnit?.id ?? 'none'}'),
                          initialValue: validSelectedUnit,
                          isExpanded: true,
                          decoration: InputDecoration(
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            prefixIcon: const Icon(Icons.directions_bus_outlined),
                            hintText: 'Seleccione el vehículo por placa',
                          ),
                          items: availableUnits.map((unit) {
                            return DropdownMenuItem<TransportUnit>(
                              value: unit,
                              child: Text(
                                '${unit.plate} - ${unit.model} (${unit.color})',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            );
                          }).toList(),
                          onChanged: _isSubmitting ? null : (u) => setState(() => _selectedUnit = u),
                        ),
                        if (availableUnits.length < allUnits.length)
                          Padding(
                            padding: const EdgeInsets.only(top: 6.0),
                            child: Text(
                              '${allUnits.length - availableUnits.length} vehículo(s) no disponible(s) por estar en un viaje activo.',
                              style: TextStyle(fontSize: 11, color: Colors.orange.shade800),
                            ),
                          ),
                      ],

                      const SizedBox(height: 20),

                      // 4. Parámetros Iniciales del Viaje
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
                            Text(
                              'PARÁMETROS INICIALES DEL VIAJE',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.8,
                                color: Colors.grey.shade700,
                              ),
                            ),
                            const SizedBox(height: 8),
                            _buildParamRow(Icons.access_time, 'Fecha de inicio:', 'Ahora (${DateTime.now().toString().substring(0, 16)})'),
                            _buildParamRow(Icons.timer_off_outlined, 'Fecha final:', 'null (Viaje en curso)'),
                            _buildParamRow(Icons.location_on_outlined, 'Ubicación inicial:', 'Nueva Esparta - La Asunción ($_defaultLatitude, $_defaultLongitude)'),
                            _buildParamRow(Icons.report_problem_outlined, 'Incidencia:', 'null'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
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
                    onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(false),
                    child: Text('Cancelar', style: GoogleFonts.poppins(color: Colors.grey.shade700)),
                  ),
                  ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _handleCreateViaje,
                    icon: _isSubmitting
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      _isSubmitting ? 'Iniciando Viaje...' : 'Iniciar Viaje',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.green.shade700,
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

  Widget _buildParamRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: Colors.grey.shade600),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: Colors.grey, fontWeight: FontWeight.w500),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1A1F2B)),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
