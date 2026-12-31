import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/cooperative.dart';
import '../../models/transport_unit.dart';
import '../../models/viaje.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/responsive.dart';
import '../../widgets/section_header_card.dart';
import 'viaje_create_dialog.dart';

/// Pestaña que lista los viajes de la cooperativa y permite iniciar nuevos viajes.
class ViajesTab extends StatefulWidget {
  final Cooperative cooperative;
  final VoidCallback? onSwitchToDashboard;

  const ViajesTab({
    super.key,
    required this.cooperative,
    this.onSwitchToDashboard,
  });

  @override
  State<ViajesTab> createState() => _ViajesTabState();
}

class _ViajesTabState extends State<ViajesTab> {
  String _searchQuery = '';
  String _selectedStatusFilter = 'Todos'; // 'Todos', 'En curso', 'Finalizados'

  List<Viaje> _getCooperativeViajes(DataProvider dp) {
    final coopViajes = dp.viajesForCooperative(widget.cooperative.id);

    return coopViajes.where((v) {
      final vPlate = (v.vehiculoPlaca ?? v.idVehiculo).toUpperCase();
      final vRoute = (v.rutaNumero ?? v.idRuta).toUpperCase();

      // 1. Filtro por estado
      final isEnCurso = v.fechaFinal == null;
      if (_selectedStatusFilter == 'En curso' && !isEnCurso) return false;
      if (_selectedStatusFilter == 'Finalizados' && isEnCurso) return false;

      // 2. Filtro por búsqueda
      if (_searchQuery.trim().isNotEmpty) {
        final query = _searchQuery.trim().toLowerCase();
        final matchPlate = vPlate.toLowerCase().contains(query);
        final matchRoute = vRoute.toLowerCase().contains(query) ||
            (v.rutaNombre != null && v.rutaNombre!.toLowerCase().contains(query));
        final matchUser = v.username.toLowerCase().contains(query) ||
            (v.usuarioUsername != null && v.usuarioUsername!.toLowerCase().contains(query));
        final matchId = v.idViaje.toString().contains(query);
        return matchPlate || matchRoute || matchUser || matchId;
      }

      return true;
    }).toList()
      ..sort((a, b) => b.fechaInicio.compareTo(a.fechaInicio));
  }

  TransportUnit? _findUnit(DataProvider dp, Viaje viaje) {
    final plate = (viaje.vehiculoPlaca ?? viaje.idVehiculo).trim().toUpperCase();
    if (plate.isEmpty) return null;
    for (final unit in dp.units) {
      if (unit.plate.trim().toUpperCase() == plate ||
          unit.id.trim().toUpperCase() == plate) {
        return unit;
      }
    }
    return null;
  }

  String _resolveDriverName(UsersProvider usersProvider, Viaje viaje) {
    final username =
        (viaje.usuarioUsername ?? viaje.username).trim();
    if (username.isEmpty) return 'No asignado';
    final users = usersProvider.usersForCooperative(
      widget.cooperative.id,
      cooperativeName: widget.cooperative.name,
    );
    for (final user in users) {
      if (user.username.trim().toLowerCase() == username.toLowerCase()) {
        final full = '${user.nombre} ${user.apellido}'.trim();
        return full.isNotEmpty ? '$full (@${user.username})' : user.username;
      }
    }
    return username;
  }

  Future<void> _showViajeDetailsDialog(
      BuildContext context, Viaje viaje) async {
    final dp = context.read<DataProvider>();
    final up = context.read<UsersProvider>();
    final unit = _findUnit(dp, viaje);
    final placa = (viaje.vehiculoPlaca ?? viaje.idVehiculo).trim();
    final conductor = _resolveDriverName(up, viaje);
    final rutaNombre = (viaje.rutaNombre ?? '').trim();
    final rutaId = (viaje.rutaNumero ?? viaje.idRuta).trim();
    final isEnCurso = viaje.fechaFinal == null;
    final duration = (viaje.fechaFinal ?? DateTime.now())
        .difference(viaje.fechaInicio);

    Widget row(IconData icon, String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: Colors.grey.shade500),
            const SizedBox(width: 8),
            SizedBox(
              width: 110,
              child: Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  color: Colors.grey.shade600,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Expanded(
              child: Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF1A1F2B),
                ),
              ),
            ),
          ],
        ),
      );
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final isMobile = MediaQuery.sizeOf(ctx).width <= 600;
        return Dialog(
          insetPadding: responsiveDialogInset(ctx),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: Colors.white,
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 520,
              maxHeight: responsiveDialogHeight(ctx, desktopMax: 620),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 18, 8, 18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        Colors.orange.shade700,
                        Colors.orange.shade500
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.directions_bus,
                          color: Colors.white, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              placa.isNotEmpty ? placa : 'Sin placa',
                              style: GoogleFonts.poppins(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Viaje #${viaje.idViaje} · ${isEnCurso ? "En curso" : "Finalizado"}',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.9),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Cerrar',
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      isMobile ? 16 : 22,
                      16,
                      isMobile ? 16 : 22,
                      8,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DATOS DEL BUS',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: Colors.orange.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        row(Icons.confirmation_number_outlined, 'Placa',
                            placa.isNotEmpty ? placa : 'No registrada'),
                        row(Icons.directions_bus_outlined, 'Modelo',
                            unit != null && unit.model.trim().isNotEmpty
                                ? unit.model.trim()
                                : 'No registrado'),
                        row(Icons.palette_outlined, 'Color',
                            unit != null && unit.color.trim().isNotEmpty
                                ? unit.color.trim()
                                : 'No registrado'),
                        row(Icons.event_outlined, 'Año',
                            unit != null &&
                                    unit.yearOfManufacture.trim().isNotEmpty
                                ? unit.yearOfManufacture.trim()
                                : 'No registrado'),
                        row(Icons.business_outlined, 'Cooperativa',
                            widget.cooperative.name),
                        const SizedBox(height: 12),
                        Text(
                          'DATOS DEL VIAJE',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: Colors.orange.shade800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        row(
                          Icons.route_outlined,
                          'Ruta',
                          rutaNombre.isNotEmpty
                              ? '$rutaNombre${rutaId.isNotEmpty ? " (#$rutaId)" : ""}'
                              : (rutaId.isNotEmpty ? '#$rutaId' : 'No asignada'),
                        ),
                        row(Icons.person_outline, 'Conductor', conductor),
                        row(Icons.access_time, 'Inicio',
                            formatDateTime(viaje.fechaInicio)),
                        row(Icons.stop_circle_outlined, 'Fin',
                            isEnCurso
                                ? 'En curso'
                                : formatDateTime(viaje.fechaFinal)),
                        row(Icons.timer_outlined, 'Duración',
                            formatDuration(duration)),
                        row(
                          Icons.location_on_outlined,
                          'Última posición',
                          formatCoordinates(viaje.lactitud, viaje.longitud),
                        ),
                        row(
                          Icons.warning_amber_rounded,
                          'Incidencia',
                          viaje.incidenciaId != null
                              ? '#${viaje.incidenciaId}'
                              : 'Sin incidencia',
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(
                    isMobile ? 16 : 22,
                    8,
                    isMobile ? 16 : 22,
                    16,
                  ),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange.shade700,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('Cerrar',
                          style: GoogleFonts.poppins(
                              fontWeight: FontWeight.w600)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _showFinalizarViajeDialog(
      BuildContext context, Viaje viaje) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: responsiveDialogInset(ctx),
        title: Text(
          'Finalizar Viaje #${viaje.idViaje}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Text(
          '¿Desea marcar el viaje del vehículo "${viaje.vehiculoPlaca ?? viaje.idVehiculo}" como finalizado?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange.shade800,
              foregroundColor: Colors.white,
            ),
            child: const Text('Finalizar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final dp = context.read<DataProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await dp.updateViaje(
        viaje.idViaje,
        fechaFinal: DateTime.now(),
      );
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Viaje finalizado correctamente'),
          backgroundColor: Colors.blue,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: const Text(
            'No se pudo finalizar el viaje. Verifica la conexión con el servidor.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<void> _showDeleteViajeDialog(
      BuildContext context, Viaje viaje) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: responsiveDialogInset(ctx),
        title: Text(
          'Eliminar Viaje #${viaje.idViaje}',
          style: GoogleFonts.poppins(fontWeight: FontWeight.bold),
        ),
        content: Text(
          '¿Está seguro de eliminar el registro del viaje #${viaje.idViaje}? Esta acción no se puede deshacer.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;

    final dp = context.read<DataProvider>();
    final messenger = ScaffoldMessenger.of(context);
    try {
      await dp.deleteViaje(viaje.idViaje);
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Viaje eliminado'),
          backgroundColor: Colors.red,
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo eliminar el viaje. Verifica la conexión con el servidor.',
          ),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final viajes = _getCooperativeViajes(dp);
    final isDesktop = MediaQuery.of(context).size.width > 900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header card
        SectionHeaderCard(
          title: 'Gestión de Viajes',
          badgeText: '${viajes.length} totales',
          badgeColor: Colors.orange.shade800,
          subtitle: 'Cooperativa: ${widget.cooperative.name}',
          icon: Icons.commute,
          color: Colors.orange.shade800,
          isRefreshing: false,
          onRefresh: () => dp.refreshViajes(),
          refreshTooltip: 'Actualizar lista',
          trailing: ElevatedButton.icon(
            onPressed: () {
              ViajeCreateDialog.show(
                context,
                cooperative: widget.cooperative,
              );
            },
            icon: const Icon(Icons.add, size: 18),
            label: Text(
              'Crear Viaje',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.green.shade700,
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
        // Barra de búsqueda y filtros
        LayoutBuilder(
          builder: (context, constraints) {
            final stacked = constraints.maxWidth < 440;
            final searchField = TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Buscar por placa, conductor, ruta o ID...',
                hintStyle: GoogleFonts.poppins(
                  fontSize: 13,
                  color: Colors.grey.shade400,
                ),
                prefixIcon: const Icon(Icons.search, size: 20),
                filled: true,
                fillColor: Colors.grey.shade50,
                contentPadding:
                    const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: BorderSide(color: Colors.grey.shade200),
                ),
              ),
            );
            final filterDropdown = Container(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: Colors.grey.shade50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _selectedStatusFilter,
                  isExpanded: stacked,
                  items: const [
                    DropdownMenuItem(
                      value: 'Todos',
                      child: Text('Todos los viajes'),
                    ),
                    DropdownMenuItem(
                      value: 'En curso',
                      child: Text('Solo En Curso'),
                    ),
                    DropdownMenuItem(
                      value: 'Finalizados',
                      child: Text('Solo Finalizados'),
                    ),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedStatusFilter = val);
                    }
                  },
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    color: Colors.grey.shade800,
                  ),
                ),
              ),
            );

            if (stacked) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  searchField,
                  const SizedBox(height: 8),
                  filterDropdown,
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: searchField),
                const SizedBox(width: 12),
                filterDropdown,
              ],
            );
          },
        ),

        const SizedBox(height: 12),

        // Listado de viajes
        Expanded(
          child: viajes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.orange.shade50,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.navigation_outlined, size: 56, color: Colors.orange.shade300),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No hay viajes registrados',
                        style: GoogleFonts.poppins(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.grey.shade700),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Presiona "Crear Viaje" para asignar un conductor y vehículo e iniciar una ruta',
                        style: GoogleFonts.poppins(fontSize: 13, color: Colors.grey.shade500),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: () {
                          ViajeCreateDialog.show(
                            context,
                            cooperative: widget.cooperative,
                          );
                        },
                        icon: const Icon(Icons.add),
                        label: const Text('Iniciar Primer Viaje'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green.shade700,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ],
                  ),
                )
              : isDesktop
                  ? GridView.builder(
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 520,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent: 340,
                      ),
                      itemCount: viajes.length,
                      itemBuilder: (ctx, i) =>
                          _buildViajeCard(context, viajes[i], fillHeight: true),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.only(top: 4, bottom: 88),
                      itemCount: viajes.length,
                      itemBuilder: (ctx, i) =>
                          _buildViajeCard(context, viajes[i]),
                    ),
        ),
      ],
    );
  }

  Widget _buildViajeCard(
    BuildContext context,
    Viaje viaje, {
    bool fillHeight = false,
  }) {
    final isEnCurso = viaje.fechaFinal == null;
    final placa = viaje.vehiculoPlaca ?? viaje.idVehiculo;
    final conductor = viaje.usuarioUsername ?? viaje.username;
    final rutaNombre = (viaje.rutaNombre ?? '').trim();
    final rutaId = (viaje.rutaNumero ?? viaje.idRuta).trim();
    final ruta = rutaNombre.isNotEmpty
        ? '$rutaNombre${rutaId.isNotEmpty ? " (#$rutaId)" : ""}'
        : (rutaId.isNotEmpty ? 'Ruta #$rutaId' : '');
    final fechaInicioStr = formatDateTime(viaje.fechaInicio);
    final duration = (viaje.fechaFinal ?? DateTime.now())
        .difference(viaje.fechaInicio);

    return Card(
      elevation: 1,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isEnCurso ? Colors.orange.shade200 : Colors.grey.shade200,
          width: isEnCurso ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: () => _showViajeDetailsDialog(context, viaje),
        child: Padding(
        padding: const EdgeInsets.all(14.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header card
            Row(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: isEnCurso ? Colors.orange.shade100 : Colors.grey.shade200,
                  child: Icon(
                    Icons.directions_bus,
                    size: 20,
                    color: isEnCurso ? Colors.orange.shade800 : Colors.grey.shade600,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        placa.isNotEmpty ? placa : 'Sin Placa',
                        style: GoogleFonts.poppins(
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                          color: const Color(0xFF1A1F2B),
                        ),
                      ),
                      Text(
                        'Viaje #${viaje.idViaje}',
                        style: GoogleFonts.poppins(fontSize: 11, color: Colors.grey.shade600),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isEnCurso ? Colors.green.shade50 : Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isEnCurso ? Colors.green.shade300 : Colors.grey.shade300,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isEnCurso ? Colors.green.shade600 : Colors.grey.shade600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        isEnCurso ? 'En Curso' : 'Finalizado',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isEnCurso ? Colors.green.shade800 : Colors.grey.shade700,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 16),
            // Detalles del viaje
            _buildInfoRow(Icons.person_outline, 'Conductor:', conductor.isNotEmpty ? conductor : 'No asignado'),
            const SizedBox(height: 4),
            _buildInfoRow(Icons.route_outlined, 'Ruta:', ruta.isNotEmpty ? ruta : 'No asignada'),
            const SizedBox(height: 4),
            _buildInfoRow(Icons.business_outlined, 'Cooperativa:', widget.cooperative.name),
            const SizedBox(height: 4),
            _buildInfoRow(Icons.access_time, 'Inicio:', fechaInicioStr),
            const SizedBox(height: 4),
            _buildInfoRow(
              Icons.timer_outlined,
              isEnCurso ? 'En curso:' : 'Duración:',
              formatDuration(duration),
            ),
            const SizedBox(height: 4),
            if (viaje.incidenciaId != null) ...[
              _buildInfoRow(
                Icons.warning_amber_rounded,
                'Incidencia:',
                '#${viaje.incidenciaId}',
                color: Colors.red.shade700,
              ),
              const SizedBox(height: 4),
            ],
            _buildInfoRow(
              Icons.location_on_outlined,
              'Posición:',
              formatCoordinates(viaje.lactitud, viaje.longitud),
            ),
            if (fillHeight) const Spacer() else const SizedBox(height: 8),
            // Acciones
            Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 4,
              children: [
                if (isEnCurso) ...[
                  OutlinedButton.icon(
                    onPressed: () => _showFinalizarViajeDialog(context, viaje),
                    icon: const Icon(Icons.stop_circle_outlined, size: 16),
                    label: const Text('Finalizar'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange.shade800,
                      side: BorderSide(color: Colors.orange.shade400),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      textStyle: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                IconButton(
                  icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
                  tooltip: 'Eliminar viaje',
                  onPressed: () => _showDeleteViajeDialog(context, viaje),
                ),
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value,
      {Color? color}) {
    return Row(
      children: [
        Icon(icon, size: 15, color: Colors.grey.shade500),
        const SizedBox(width: 6),
        Text(
          label,
          style: GoogleFonts.poppins(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.poppins(fontSize: 12, fontWeight: FontWeight.w600, color: color ?? const Color(0xFF1A1F2B)),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

