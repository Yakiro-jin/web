import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../../models/cooperative.dart';
import '../../models/transport_unit.dart';
import '../../models/viaje.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import '../../widgets/transport_unit_card.dart';
import 'transport_unit_form_screen.dart';

/// Pestaña dedicada a la gestión de Buses (unidades de transporte) de una
/// cooperativa. Muestra estadísticas, búsqueda, filtros por estado y las
/// tarjetas de cada bus con su conductor y ruta asignados.
class BusesTab extends StatefulWidget {
  final Cooperative cooperative;

  const BusesTab({
    super.key,
    required this.cooperative,
  });

  @override
  State<BusesTab> createState() => _BusesTabState();
}

class _BusesTabState extends State<BusesTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'Todos';
  bool _isRefreshing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    try {
      await context.read<DataProvider>().refreshUnits();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Buses actualizados')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudieron actualizar los buses'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  /// El conductor y la ruta asignados a un bus se derivan del viaje activo,
  /// ya que la asignación se gestiona en el módulo de Viajes.
  String? _resolveDriverName(DataProvider dp, Viaje? activeViaje) {
    if (activeViaje == null) return null;
    final username = (activeViaje.usuarioUsername ?? activeViaje.username).trim();
    if (username.isEmpty) return null;

    final users = context.read<UsersProvider>().usersForCooperative(
      widget.cooperative.id,
      cooperativeName: widget.cooperative.name,
    );
    for (final user in users) {
      if (user.username.toLowerCase() == username.toLowerCase()) {
        final fullName = '${user.nombre} ${user.apellido}'.trim();
        return fullName.isNotEmpty ? fullName : user.username;
      }
    }
    return username;
  }

  String? _resolveRouteName(DataProvider dp, Viaje? activeViaje) {
    if (activeViaje == null) return null;
    final tripRouteName = (activeViaje.rutaNombre ?? '').trim();
    if (tripRouteName.isNotEmpty) return tripRouteName;

    final routeId = (activeViaje.rutaNumero ?? activeViaje.idRuta).trim();
    if (routeId.isEmpty) return null;
    for (final route in dp.routes) {
      if (route.id == routeId) return route.name;
    }
    return routeId;
  }

  List<_BusEntry> _buildEntries(DataProvider dp, List<TransportUnit> units) {
    return units.map((unit) {
      final viaje = dp.getViajeByVehiculo(unit.plate);
      final activeViaje =
          viaje != null && viaje.fechaFinal == null ? viaje : null;
      return _BusEntry(
        unit: unit,
        driverName: _resolveDriverName(dp, activeViaje),
        routeName: _resolveRouteName(dp, activeViaje),
        isOnTrip: activeViaje != null,
      );
    }).toList();
  }

  List<_BusEntry> _applyFilters(List<_BusEntry> entries) {
    final query = _searchQuery.trim().toLowerCase();
    return entries.where((entry) {
      if (_statusFilter == 'En viaje' && !entry.isOnTrip) return false;
      if (_statusFilter == 'Disponibles' && entry.isOnTrip) return false;

      if (query.isEmpty) return true;
      final unit = entry.unit;
      final haystack = [
        unit.plate,
        unit.model,
        unit.color,
        unit.yearOfManufacture,
        entry.driverName ?? '',
        entry.routeName ?? '',
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  Future<void> _confirmDelete(
    DataProvider dp,
    TransportUnit unit,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_outline_rounded,
                  color: Colors.red.shade700, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Eliminar bus',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ),
          ],
        ),
        content: Text(
          '¿Está seguro de eliminar la unidad "${unit.plate}"? '
          'Esta acción no se puede deshacer.',
          style: GoogleFonts.poppins(fontSize: 14),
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
              elevation: 0,
            ),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      await dp.deleteTransportUnit(unit.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Bus ${unit.plate} eliminado')),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo eliminar el bus'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'Todos';
    });
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final units = dp.getUnitsByCooperative(widget.cooperative.id);
    final entries = _buildEntries(dp, units);
    final filteredEntries = _applyFilters(entries);

    final onTripCount = entries.where((e) => e.isOnTrip).length;
    final availableCount = entries.length - onTripCount;
    final isDesktop = MediaQuery.of(context).size.width > 900;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(units.length, onTripCount),
        if (units.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildStatsRow(entries.length, onTripCount, availableCount),
          const SizedBox(height: 12),
          _buildSearchAndFilters(),
        ],
        const SizedBox(height: 12),
        Expanded(
          child: units.isEmpty
              ? _buildEmptyState()
              : filteredEntries.isEmpty
                  ? _buildNoResultsState()
                  : isDesktop
                      ? _buildGridView(dp, filteredEntries)
                      : _buildListView(dp, filteredEntries),
        ),
      ],
    );
  }

  Widget _buildHeader(int total, int onTrip) {
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Colors.grey.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.orange.shade700.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.directions_bus_outlined,
                color: Colors.orange.shade700,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Buses',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1F2B),
                    ),
                  ),
                  Text(
                    total == 0
                        ? 'Sin buses registrados en la cooperativa'
                        : '$total ${total == 1 ? 'bus registrado' : 'buses registrados'} · $onTrip en viaje',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      color: Colors.grey.shade600,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _isRefreshing ? null : _refresh,
              icon: _isRefreshing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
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
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatsRow(int total, int onTrip, int available) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildStatChip(
          icon: Icons.directions_bus_rounded,
          label: 'Total',
          value: total,
          color: Colors.orange.shade800,
          background: Colors.orange.shade50,
        ),
        _buildStatChip(
          icon: Icons.navigation_rounded,
          label: 'En viaje',
          value: onTrip,
          color: Colors.blue.shade700,
          background: Colors.blue.shade50,
        ),
        _buildStatChip(
          icon: Icons.check_circle_rounded,
          label: 'Disponibles',
          value: available,
          color: Colors.green.shade700,
          background: Colors.green.shade50,
        ),
      ],
    );
  }

  Widget _buildStatChip({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
    required Color background,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(
            '$value',
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: color,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          decoration: InputDecoration(
            hintText: 'Buscar por placa, modelo, color, conductor o ruta...',
            hintStyle: GoogleFonts.poppins(
              fontSize: 13,
              color: Colors.grey.shade500,
            ),
            prefixIcon: Icon(Icons.search_rounded,
                size: 20, color: Colors.grey.shade500),
            suffixIcon: _searchQuery.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar búsqueda',
                    icon: Icon(Icons.close_rounded,
                        size: 18, color: Colors.grey.shade500),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  ),
            isDense: true,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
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
              borderSide: BorderSide(color: Colors.orange.shade700, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: ['Todos', 'En viaje', 'Disponibles'].map((filter) {
            final selected = _statusFilter == filter;
            return ChoiceChip(
              label: Text(
                filter,
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                  color: selected
                      ? Colors.orange.shade900
                      : Colors.grey.shade700,
                ),
              ),
              selected: selected,
              onSelected: (_) => setState(() => _statusFilter = filter),
              selectedColor: Colors.orange.shade100,
              backgroundColor: Colors.white,
              showCheckmark: false,
              side: BorderSide(
                color: selected
                    ? Colors.orange.shade400
                    : Colors.grey.shade300,
              ),
              visualDensity: VisualDensity.compact,
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.directions_bus_outlined,
              size: 64,
              color: Colors.orange.shade300,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No hay buses registrados',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Registra un bus con el botón "Nuevo Bus" y asígnale conductor y ruta.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResultsState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.search_off_rounded,
              size: 56, color: Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            'No se encontraron buses',
            style: GoogleFonts.poppins(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Prueba con otro término de búsqueda o filtro.',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: _clearFilters,
            icon: const Icon(Icons.filter_alt_off_rounded, size: 18),
            label: const Text('Limpiar filtros'),
          ),
        ],
      ),
    );
  }

  Widget _buildUnitCard(DataProvider dp, _BusEntry entry) {
    return TransportUnitCard(
      unit: entry.unit,
      driverName: entry.driverName,
      routeName: entry.routeName,
      isOnTrip: entry.isOnTrip,
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (context) => TransportUnitFormScreen(
              cooperativeId: widget.cooperative.id,
              unit: entry.unit,
            ),
          ),
        );
      },
      onDelete: () => _confirmDelete(dp, entry.unit),
    );
  }

  Widget _buildGridView(DataProvider dp, List<_BusEntry> entries) {
    return GridView.builder(
      padding: const EdgeInsets.only(top: 4, bottom: 88),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 440,
        mainAxisSpacing: 16,
        crossAxisSpacing: 16,
        mainAxisExtent: 176,
      ),
      itemCount: entries.length,
      itemBuilder: (context, index) => _buildUnitCard(dp, entries[index]),
    );
  }

  Widget _buildListView(DataProvider dp, List<_BusEntry> entries) {
    return ListView.separated(
      padding: const EdgeInsets.only(top: 4, bottom: 88),
      itemCount: entries.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildUnitCard(dp, entries[index]),
    );
  }
}

class _BusEntry {
  final TransportUnit unit;
  final String? driverName;
  final String? routeName;
  final bool isOnTrip;

  _BusEntry({
    required this.unit,
    required this.driverName,
    required this.routeName,
    required this.isOnTrip,
  });
}
