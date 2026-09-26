import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/transport_unit.dart';
import '../../models/driver.dart';
import '../../models/route.dart';
import '../../providers/data_provider.dart';


/// Formulario para crear o editar una unidad de transporte.
/// Permite registrar la placa, el modelo, el color, el año de fabricación y luego
/// gestionar la asignación de choferes y rutas desde la misma pantalla.
class TransportUnitFormScreen extends StatefulWidget {
  final String cooperativeId;
  final TransportUnit? unit;

  const TransportUnitFormScreen({
    super.key,
    required this.cooperativeId,
    this.unit,
  });

  @override
  State<TransportUnitFormScreen> createState() =>
      _TransportUnitFormScreenState();
}

class _TransportUnitFormScreenState extends State<TransportUnitFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _plateController;
  late TextEditingController _modelController;
  late TextEditingController _colorController;
  late TextEditingController _yearController;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _plateController = TextEditingController(text: widget.unit?.plate ?? '');
    _modelController = TextEditingController(text: widget.unit?.model ?? '');
    _colorController = TextEditingController(text: widget.unit?.color ?? '');

    String initialYear = '';
    if (widget.unit != null && widget.unit!.yearOfManufacture.isNotEmpty) {
      try {
        final parsed = DateTime.parse(widget.unit!.yearOfManufacture);
        initialYear = parsed.year.toString();
      } catch (_) {
        initialYear = widget.unit!.yearOfManufacture;
      }
    }
    _yearController = TextEditingController(text: initialYear);
  }

  @override
  void dispose() {
    _plateController.dispose();
    _modelController.dispose();
    _colorController.dispose();
    _yearController.dispose();
    super.dispose();
  }

  /// Guarda los datos de la unidad de transporte tras validar el formulario.
  /// Si la unidad es nueva, la crea; si ya existe, la actualiza conservando sus asignaciones.
  Future<void> _handleSave() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    final dataProvider = context.read<DataProvider>();

    // Format year as ISO date string: YYYY-01-01T00:00:00.000Z
    final yearVal = _yearController.text.trim();
    final isoDateStr = '$yearVal-01-01T00:00:00.000Z';

    if (widget.unit == null) {
      // Create new
      await dataProvider.addTransportUnit(
        plate: _plateController.text.trim(),
        model: _modelController.text.trim(),
        color: _colorController.text.trim(),
        yearOfManufacture: isoDateStr,
        cooperativeId: widget.cooperativeId,
      );
    } else {
      // Update existing
      await dataProvider.updateTransportUnit(
        id: widget.unit!.id,
        model: _modelController.text.trim(),
        color: _colorController.text.trim(),
        yearOfManufacture: isoDateStr,
        cooperativeId: widget.cooperativeId,
        routeId: widget.unit!.routeId,
        driverId: widget.unit!.driverId,
      );
    }

    if (!mounted) return;

    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(widget.unit == null
            ? 'Unidad creada exitosamente'
            : 'Unidad actualizada exitosamente'),
      ),
    );
  }

  /// Muestra un diálogo de confirmación antes de eliminar la unidad.
  /// Se encarga de informar al usuario del impacto de esta acción y luego
  /// delega la eliminación al provider correspondiente.
  void _showDeleteUnitDialog(BuildContext context, DataProvider dataProvider) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Confirmar eliminación',
            style: GoogleFonts.poppins(fontWeight: FontWeight.bold)),
        content:
            Text('¿Está seguro de eliminar la unidad "${widget.unit!.plate}"?'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () {
              dataProvider.deleteTransportUnit(widget.unit!.id);
              Navigator.of(ctx).pop(); // Cierra el diálogo
              Navigator.of(context).pop(); // Cierra el formulario de edición
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Unidad eliminada')),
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

  /// Muestra un diálogo con los choferes registrados en la cooperativa actual.
  /// Permite seleccionar uno y asignarlo a la unidad de transporte desde la misma vista.
  void _showDriverSelectionDialog(
      BuildContext context, DataProvider dataProvider) {
    final cooperative = dataProvider.cooperatives.firstWhere((c) => c.id == widget.cooperativeId);
    final choferes = dataProvider.systemUsers.where((u) {
      bool belongsToCoop = false;
      if (u.cooperativaId.isNotEmpty) {
        if (u.cooperativaId.toLowerCase() == cooperative.id.toLowerCase() ||
            u.cooperativaId.toLowerCase() == cooperative.name.toLowerCase()) {
          belongsToCoop = true;
        }
      }
      if (!belongsToCoop && u.cedula.isNotEmpty) {
        final personas = dataProvider.drivers.where((d) => d.id == u.cedula).toList();
        if (personas.isNotEmpty) {
          belongsToCoop = personas.first.cooperativeId == cooperative.id;
        }
      }
      return belongsToCoop && u.rol.toLowerCase() == 'chofer';
    }).toList();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'Asignar Chofer a Unidad ${widget.unit!.plate}',
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: choferes.isEmpty
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_off_rounded,
                          size: 48, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        'No hay usuarios con rol "chofer" en esta cooperativa.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(color: Colors.grey.shade600),
                      ),
                    ],
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: choferes.length,
                    itemBuilder: (context, index) {
                      final chofer = choferes[index];

                      // Buscamos la versión más actualizada de la unidad desde el dataProvider reactivo
                      final currentUnitState = dataProvider.units.firstWhere(
                        (u) => u.id == widget.unit!.id,
                        orElse: () => widget.unit!,
                      );
                      // Since we store SystemUser.id or SystemUser.username, let's use id. 
                      // (Wait, driverId in unit currently expects id of driver. Let's use SystemUser id for now)
                      final isCurrent = currentUnitState.driverId == chofer.id;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isCurrent
                              ? Colors.green.shade100
                              : Colors.grey.shade100,
                          child: Icon(
                            Icons.person,
                            color: isCurrent
                                ? Colors.green.shade800
                                : Colors.grey.shade700,
                          ),
                        ),
                        title: Text(
                          chofer.nombre.isNotEmpty ? '${chofer.nombre} ${chofer.apellido}' : chofer.username,
                          style: GoogleFonts.poppins(
                            fontWeight:
                                isCurrent ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        subtitle: Text(chofer.correo.isNotEmpty ? chofer.correo : 'Sin correo'),
                        trailing: isCurrent
                            ? const Icon(Icons.check_circle,
                                color: Colors.green)
                            : null,
                        onTap: () {
                          // Asignamos el chofer (SystemUser.id) a la unidad
                          dataProvider.assignDriverToUnit(
                              widget.unit!.id, chofer.id);
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Usuario chofer asignado')),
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

  /// Muestra un diálogo con las rutas disponibles para la cooperativa.
  /// Esto permite asignar una ruta a la unidad y, además, iniciar el seguimiento del viaje.
  void _showRouteSelectionDialog(
      BuildContext context, DataProvider dataProvider) {
    final routes = dataProvider.getRoutesByCooperative(widget.cooperativeId);

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(
            'Asignar Ruta a Unidad ${widget.unit!.plate}',
            style:
                GoogleFonts.poppins(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          content: SizedBox(
            width: double.maxFinite,
            child: routes.isEmpty
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.route_outlined,
                          size: 48, color: Colors.grey),
                      const SizedBox(height: 16),
                      Text(
                        'No hay rutas registradas en esta cooperativa.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.poppins(color: Colors.grey.shade600),
                      ),
                    ],
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: routes.length,
                    itemBuilder: (context, index) {
                      final route = routes[index];

                      final currentUnitState = dataProvider.units.firstWhere(
                        (u) => u.id == widget.unit!.id,
                        orElse: () => widget.unit!,
                      );
                      final isCurrent = currentUnitState.routeId == route.id;

                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: isCurrent
                              ? Colors.green.shade100
                              : Colors.grey.shade100,
                          child: Icon(
                            Icons.route,
                            color: isCurrent
                                ? Colors.green.shade800
                                : Colors.grey.shade700,
                          ),
                        ),
                        title: Text(
                          route.name,
                          style: GoogleFonts.poppins(
                            fontWeight:
                                isCurrent ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        subtitle:
                            Text('${route.origin} → ${route.destination}'),
                        trailing: isCurrent
                            ? const Icon(Icons.check_circle,
                                color: Colors.green)
                            : null,
                        onTap: () async {
                          dataProvider.assignRouteToUnit(
                              widget.unit!.id, route.id);

                          if (!ctx.mounted || !context.mounted) return;
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                                content: Text(
                                    'Unidad asignada a ruta')),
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

  /// Construye la vista completa de la unidad de transporte.
  /// Incluye sus datos principales, la gestión de chofer asignado y la ruta relacionada,
  /// ofreciendo una experiencia centralizada para administrar el vehículo.
  @override
  Widget build(BuildContext context) {
    // Obtenemos DataProvider de forma reactiva para actualizar la UI en cambios de asignación o borrado
    final dataProvider = Provider.of<DataProvider>(context);
    final isEditing = widget.unit != null;

    return Scaffold(
      backgroundColor: Colors.grey.shade50,
      appBar: AppBar(
        title: Text(
          isEditing ? 'Editar Unidad' : 'Nueva Unidad',
          style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
        ),
        elevation: 0,
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(color: Colors.orange.shade700, height: 10),
            Padding(
              padding: const EdgeInsets.all(16.0),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildSectionTitle(
                        'Detalles del Vehículo', Icons.directions_bus),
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
                              controller: _plateController,
                              label: 'Placa',
                              icon: Icons.badge,
                              enabled: !isEditing,
                              capitalization: TextCapitalization.characters,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _modelController,
                              label: 'Modelo (Ej: Toyota HiAce)',
                              icon: Icons.directions_car,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _colorController,
                              label: 'Color',
                              icon: Icons.color_lens_outlined,
                              validator: (v) =>
                                  v?.isEmpty ?? true ? 'Campo requerido' : null,
                            ),
                            const SizedBox(height: 16),
                            _buildTextField(
                              controller: _yearController,
                              label: 'Año de Fabricación (Ej: 2020)',
                              icon: Icons.calendar_today,
                              keyboardType: TextInputType.number,
                              formatters: [
                                FilteringTextInputFormatter.digitsOnly
                              ],
                              validator: (v) {
                                if (v == null || v.isEmpty) {
                                  return 'Campo requerido';
                                }
                                final n = int.tryParse(v);
                                if (n == null ||
                                    n < 1900 ||
                                    n > DateTime.now().year + 1) {
                                  return 'Ingrese un año válido';
                                }
                                return null;
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    // Si estamos editando un bus/unidad existente, mostramos la sección para gestionar su chofer
                    if (isEditing) ...[
                      const SizedBox(height: 24),
                      // Fila de cabecera para la sección de Chofer Asignado
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSectionTitle(
                              'Chofer Asignado', Icons.person_outline),
                          // Botón para asignar un chofer abriendo el diálogo de selección
                          TextButton.icon(
                            onPressed: () => _showDriverSelectionDialog(
                                context, dataProvider),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('Asignar'),
                            style: TextButton.styleFrom(
                              foregroundColor: Colors.orange.shade800,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Builder reactivo para consultar el estado del chofer asignado a esta unidad
                      Builder(
                        builder: (context) {
                          // Obtenemos el estado actual del bus desde la lista reactiva de unidades en el DataProvider
                          final currentUnit = dataProvider.units.firstWhere(
                            (u) => u.id == widget.unit!.id,
                            orElse: () => widget.unit!,
                          );

                          // Si no hay un chofer asignado, mostramos una advertencia visual bonita
                          if (currentUnit.driverId == null ||
                              currentUnit.driverId!.isEmpty) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.person_off_outlined,
                                      size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Sin chofer asignado',
                                    style: TextStyle(
                                        color: Colors.red.shade400,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            );
                          }

                          // Si hay un chofer, buscamos sus detalles en la lista de choferes del provider
                          final driver = dataProvider.drivers.firstWhere(
                            (d) => d.id == currentUnit.driverId,
                            orElse: () => Driver(
                              id: currentUnit.driverId!,
                              name: 'Chofer',
                              lastName: 'No Encontrado',
                              email: '',
                              phone: '',
                              age: 0,
                              cooperativeId: widget.cooperativeId,
                              createdAt: DateTime.now(),
                            ),
                          );

                          // Mostramos la tarjeta del chofer asignado con opción de quitarlo
                          return Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: Colors.grey.shade200),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.green.shade100,
                                child: Icon(Icons.person,
                                    color: Colors.green.shade800),
                              ),
                              title: Text(
                                '${driver.name} ${driver.lastName}',
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w500),
                              ),
                              subtitle: Text('Telf: ${driver.phone}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.person_remove,
                                    color: Colors.red),
                                tooltip: 'Quitar Chofer',
                                onPressed: () {
                                  // Diálogo de confirmación antes de desasignar al chofer del bus
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('Confirmar desasignación',
                                          style: GoogleFonts.poppins(
                                              fontWeight: FontWeight.bold)),
                                      content: Text(
                                          '¿Está seguro de quitar al chofer "${driver.name}" de esta unidad?'),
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
                                            // Desasignamos al chofer pasando null como driverId
                                            dataProvider.assignDriverToUnit(
                                                widget.unit!.id, null);
                                            Navigator.of(ctx).pop();
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                  content: Text(
                                                      'Chofer desasignado de la unidad')),
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.red,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                          ),
                                          child: const Text('Quitar'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                      // --- SECCIÓN RUTA ASIGNADA ---
                      const SizedBox(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _buildSectionTitle(
                              'Ruta Asignada', Icons.route_outlined),
                          TextButton.icon(
                            onPressed: () => _showRouteSelectionDialog(
                                context, dataProvider),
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
                          final currentUnit = dataProvider.units.firstWhere(
                            (u) => u.id == widget.unit!.id,
                            orElse: () => widget.unit!,
                          );

                          if (currentUnit.routeId == null ||
                              currentUnit.routeId!.isEmpty) {
                            return Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                children: [
                                  Icon(Icons.route_outlined,
                                      size: 40, color: Colors.grey.shade400),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Sin ruta asignada',
                                    style: TextStyle(
                                        color: Colors.red.shade400,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            );
                          }

                          // Buscar detalles de la ruta asignada
                          final route = dataProvider.routes.firstWhere(
                            (r) => r.id == currentUnit.routeId,
                            orElse: () => TransportRoute(
                              id: currentUnit.routeId!,
                              name: 'Ruta No Encontrada',
                              description: '',
                              fare: 0,
                              origin: '',
                              destination: '',
                              cooperativeId: widget.cooperativeId,
                              stops: [],
                              createdAt: DateTime.now(),
                            ),
                          );

                          return Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(color: Colors.grey.shade200),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: Colors.orange.shade100,
                                child: Icon(Icons.route,
                                    color: Colors.orange.shade800),
                              ),
                              title: Text(
                                route.name,
                                style: GoogleFonts.poppins(
                                    fontWeight: FontWeight.w500),
                              ),
                              subtitle: Text(
                                  '${route.origin} → ${route.destination}'),
                              trailing: IconButton(
                                icon: const Icon(Icons.link_off,
                                    color: Colors.red),
                                tooltip: 'Quitar Ruta',
                                onPressed: () {
                                  showDialog(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('Confirmar desasignación',
                                          style: GoogleFonts.poppins(
                                              fontWeight: FontWeight.bold)),
                                      content: Text(
                                          '¿Está seguro de quitar la ruta "${route.name}" de esta unidad?'),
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
                                            dataProvider.assignRouteToUnit(
                                                widget.unit!.id, null);
                                            Navigator.of(ctx).pop();
                                            ScaffoldMessenger.of(context)
                                                .showSnackBar(
                                              const SnackBar(
                                                  content: Text(
                                                      'Ruta desasignada de la unidad')),
                                            );
                                          },
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: Colors.red,
                                            foregroundColor: Colors.white,
                                            elevation: 0,
                                          ),
                                          child: const Text('Quitar'),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                    const SizedBox(height: 32),
                    // New Create Viaje button
                    if (isEditing)
                      Consumer<DataProvider>(
                        builder: (context, dp, _) {
                          final currentUnitState = dp.units.firstWhere(
                            (u) => u.id == widget.unit!.id,
                            orElse: () => widget.unit!,
                          );
                          
                          final hasDriverAndRoute = currentUnitState.driverId != null && 
                                                    currentUnitState.routeId != null;

                          if (!hasDriverAndRoute) return const SizedBox.shrink();

                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              ElevatedButton.icon(
                                icon: const Icon(Icons.play_circle_fill),
                                label: const Text('Iniciar Nuevo Viaje'),
                                onPressed: () async {
                                  final route = dp.routes.firstWhere(
                                    (r) => r.id == currentUnitState.routeId,
                                    orElse: () => TransportRoute(id: '', name: '', description: '', fare: 0, origin: '', destination: '', cooperativeId: '', stops: [], createdAt: DateTime.now()),
                                  );
                                  
                                  final ahora = DateTime.now();
                                  final fechaFinalPrueba = ahora.add(const Duration(days: 36159));
                                  double lat = 10.4806;
                                  double lng = -66.9036;
                                  if (route.stops.isNotEmpty) {
                                    lat = route.stops.first.latitude;
                                    lng = route.stops.first.longitude;
                                  }

                                  // user_id is the chofer id (SystemUser.id) stored in driverId
                                  int userId = int.tryParse(currentUnitState.driverId!) ?? 1;

                                  try {
                                    await dp.createViaje(
                                      fechaInicio: ahora,
                                      fechaFinal: fechaFinalPrueba,
                                      lactitud: lat,
                                      longitud: lng,
                                      idVehiculo: currentUnitState.plate,
                                      idRuta: currentUnitState.routeId!,
                                      idUser: userId,
                                      incidenciaId: null,
                                    );

                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(content: Text('Viaje creado exitosamente', style: TextStyle(color: Colors.white)), backgroundColor: Colors.green),
                                    );
                                  } catch (e) {
                                    if (!context.mounted) return;
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(content: Text('Error al crear el viaje: $e', style: const TextStyle(color: Colors.white)), backgroundColor: Colors.red),
                                    );
                                  }
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green.shade600,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 18),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                  ),
                                  elevation: 2,
                                ),
                              ),
                              const SizedBox(height: 16),
                            ],
                          );
                        }
                      ),
                    // Botón principal para Guardar/Actualizar los detalles del bus
                    ElevatedButton(
                      onPressed: _isLoading ? null : _handleSave,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade700,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 2,
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white))
                          : Text(
                              isEditing ? 'Actualizar Unidad' : 'Crear Unidad',
                              style: GoogleFonts.poppins(
                                  fontSize: 16, fontWeight: FontWeight.w600),
                            ),
                    ),
                    // Si estamos editando, mostramos el botón Eliminar en rojo al final de toda la pantalla
                    if (isEditing) ...[
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _isLoading
                            ? null
                            : () =>
                                _showDeleteUnitDialog(context, dataProvider),
                        icon: const Icon(Icons.delete_outline),
                        label: Text(
                          'Eliminar Unidad',
                          style: GoogleFonts.poppins(
                              fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        style: ElevatedButton.styleFrom(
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
        Icon(icon, color: Colors.orange.shade700, size: 20),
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
    TextInputType? keyboardType,
    List<TextInputFormatter>? formatters,
    TextCapitalization capitalization = TextCapitalization.none,
  }) {
    return TextFormField(
      controller: controller,
      validator: validator,
      keyboardType: keyboardType,
      inputFormatters: formatters,
      textCapitalization: capitalization,
      enabled: enabled,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 22, color: Colors.orange.shade700),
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
          borderSide: BorderSide(color: Colors.orange.shade700, width: 2),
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
