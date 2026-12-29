import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../../models/cooperative.dart';
import '../../models/system_user.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import 'user_form_screen.dart';
import 'widgets/delete_user_dialog.dart';
import 'widgets/user_card.dart';
import 'widgets/user_details_dialog.dart';

/// Pestaña de gestión de usuarios del sistema para una cooperativa.
///
/// Incluye búsqueda, filtros por estado y rol, estadísticas rápidas, grilla
/// adaptable y acciones de ver detalle, editar y eliminar.
class UsersTab extends StatefulWidget {
  final Cooperative cooperative;

  const UsersTab({
    super.key,
    required this.cooperative,
  });

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _statusFilter = 'Todos';
  String _roleFilter = 'Todos';
  bool _isRefreshing = false;
  bool _autoLoadScheduled = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  /// Lanza la carga inicial de usuarios si aún no se ha realizado y el
  /// DataProvider ya terminó de cargar cooperativas y personas.
  void _scheduleAutoLoad(DataProvider dp, UsersProvider up) {
    if (dp.isLoading || dp.cooperatives.isEmpty) return;
    if (up.hasLoaded || up.isLoading || up.error != null) return;
    if (_autoLoadScheduled) return;
    _autoLoadScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      _autoLoadScheduled = false;
      final data = context.read<DataProvider>();
      final users = context.read<UsersProvider>();
      if (users.hasLoaded || users.isLoading || users.error != null) return;
      await users.refresh(
        cooperatives: data.cooperatives,
        drivers: data.drivers,
      );
    });
  }

  Future<void> _refresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    final dp = context.read<DataProvider>();
    final up = context.read<UsersProvider>();
    try {
      await up.refresh(
        cooperatives: dp.cooperatives,
        drivers: dp.drivers,
      );
      if (!mounted) return;
      if (up.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(up.error!),
            backgroundColor: Colors.red.shade600,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Usuarios actualizados')),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshing = false);
    }
  }

  void _clearFilters() {
    _searchController.clear();
    setState(() {
      _searchQuery = '';
      _statusFilter = 'Todos';
      _roleFilter = 'Todos';
    });
  }

  void _openCreate() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserFormScreen(cooperative: widget.cooperative),
      ),
    );
  }

  void _openEdit(SystemUser user) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => UserFormScreen(user: user),
      ),
    );
  }

  Future<void> _openDetails(SystemUser user) async {
    final edit = await showUserDetailsDialog(
      context,
      user: user,
      cooperativeName: widget.cooperative.name,
    );
    if (edit == true && mounted) {
      _openEdit(user);
    }
  }

  Future<void> _confirmDelete(SystemUser user) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => DeleteUserDialog(user: user),
    );
    if (confirmed != true || !mounted) return;

    final up = context.read<UsersProvider>();
    try {
      await up.deleteUser(user);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Usuario ${user.username} eliminado')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('No se pudo eliminar el usuario'),
          backgroundColor: Colors.red.shade600,
        ),
      );
    }
  }

  List<SystemUser> _applyFilters(List<SystemUser> users) {
    final query = _searchQuery.trim().toLowerCase();
    return users.where((user) {
      if (_statusFilter == 'Activos' && !user.status) return false;
      if (_statusFilter == 'Inactivos' && user.status) return false;
      if (_roleFilter != 'Todos' &&
          user.rol.trim().toLowerCase() != _roleFilter.toLowerCase()) {
        return false;
      }
      if (query.isEmpty) return true;

      final haystack = [
        user.username,
        user.nombre,
        user.apellido,
        user.fullName,
        user.cedula,
        user.correo,
        user.rol,
      ].join(' ').toLowerCase();
      return haystack.contains(query);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dp = context.watch<DataProvider>();
    final up = context.watch<UsersProvider>();
    _scheduleAutoLoad(dp, up);

    final users = up.usersForCooperative(
      widget.cooperative.id,
      cooperativeName: widget.cooperative.name,
    );
    final filtered = _applyFilters(users);

    final activos = users.where((u) => u.status).length;
    final inactivos = users.length - activos;

    final roles = users
        .map((u) => u.rol.trim())
        .where((r) => r.isNotEmpty)
        .toSet()
        .toList()
      ..sort();

    final isDesktop = MediaQuery.of(context).size.width > 900;
    final isInitialLoading = up.isLoading && !up.hasLoaded && users.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildHeader(users.length, activos),
        if (users.isNotEmpty) ...[
          const SizedBox(height: 12),
          _buildStatsRow(users.length, activos, inactivos),
          const SizedBox(height: 12),
          _buildSearchAndFilters(roles),
          if (up.error != null) ...[
            const SizedBox(height: 10),
            _buildErrorBanner(up.error!),
          ],
        ],
        const SizedBox(height: 12),
        Expanded(
          child: _buildBody(
            up: up,
            users: users,
            filtered: filtered,
            isInitialLoading: isInitialLoading,
            isDesktop: isDesktop,
          ),
        ),
      ],
    );
  }

  Widget _buildBody({
    required UsersProvider up,
    required List<SystemUser> users,
    required List<SystemUser> filtered,
    required bool isInitialLoading,
    required bool isDesktop,
  }) {
    if (isInitialLoading) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(color: Colors.teal),
            const SizedBox(height: 14),
            Text(
              'Cargando usuarios...',
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: Colors.grey.shade600,
              ),
            ),
          ],
        ),
      );
    }

    if (users.isEmpty) {
      if (up.error != null && !up.isLoading) {
        return _buildErrorState(up.error!);
      }
      return _buildEmptyState();
    }

    if (filtered.isEmpty) {
      return _buildNoResultsState();
    }

    if (isDesktop) {
      return GridView.builder(
        padding: const EdgeInsets.only(top: 4, bottom: 88),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 420,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          mainAxisExtent: 188,
        ),
        itemCount: filtered.length,
        itemBuilder: (context, index) => _buildUserCard(filtered[index]),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.only(top: 4, bottom: 88),
      itemCount: filtered.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) => _buildUserCard(filtered[index]),
    );
  }

  Widget _buildUserCard(SystemUser user) {
    return UserCard(
      user: user,
      onTap: () => _openDetails(user),
      onEdit: () => _openEdit(user),
      onDelete: () => _confirmDelete(user),
    );
  }

  Widget _buildHeader(int total, int activos) {
    final busy = _isRefreshing;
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
                color: Colors.teal.shade700.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.people_outline_rounded,
                color: Colors.teal.shade700,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Usuarios',
                    style: GoogleFonts.poppins(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF1A1F2B),
                    ),
                  ),
                  Text(
                    total == 0
                        ? 'Sin usuarios registrados en la cooperativa'
                        : '$total ${total == 1 ? 'usuario registrado' : 'usuarios registrados'} · $activos ${activos == 1 ? 'activo' : 'activos'}',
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
              onPressed: busy ? null : _refresh,
              icon: busy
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

  Widget _buildStatsRow(int total, int activos, int inactivos) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        _buildStatChip(
          icon: Icons.people_alt_rounded,
          label: 'Total',
          value: total,
          color: Colors.teal.shade800,
          background: Colors.teal.shade50,
        ),
        _buildStatChip(
          icon: Icons.check_circle_rounded,
          label: 'Activos',
          value: activos,
          color: Colors.green.shade700,
          background: Colors.green.shade50,
        ),
        _buildStatChip(
          icon: Icons.block_rounded,
          label: 'Inactivos',
          value: inactivos,
          color: Colors.red.shade700,
          background: Colors.red.shade50,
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

  Widget _buildSearchAndFilters(List<String> roles) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _searchQuery = value),
          decoration: InputDecoration(
            hintText: 'Buscar por nombre, usuario, cédula, correo o rol...',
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
              borderSide: BorderSide(color: Colors.teal.shade700, width: 1.5),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ...['Todos', 'Activos', 'Inactivos'].map((filter) {
              final selected = _statusFilter == filter;
              return ChoiceChip(
                label: Text(
                  filter,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
                    color: selected
                        ? Colors.teal.shade900
                        : Colors.grey.shade700,
                  ),
                ),
                selected: selected,
                onSelected: (_) => setState(() => _statusFilter = filter),
                selectedColor: Colors.teal.shade100,
                backgroundColor: Colors.white,
                showCheckmark: false,
                side: BorderSide(
                  color: selected
                      ? Colors.teal.shade400
                      : Colors.grey.shade300,
                ),
                visualDensity: VisualDensity.compact,
              );
            }),
            if (roles.isNotEmpty) ...[
              Container(
                width: 1,
                height: 22,
                color: Colors.grey.shade300,
                margin: const EdgeInsets.symmetric(horizontal: 2),
              ),
              ...['Todos', ...roles].map((role) {
                final selected = _roleFilter == role;
                return ChoiceChip(
                  label: Text(
                    role == 'Todos' ? 'Todos los roles' : role,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                      color: selected
                          ? Colors.deepPurple.shade700
                          : Colors.grey.shade700,
                    ),
                  ),
                  selected: selected,
                  onSelected: (_) => setState(() => _roleFilter = role),
                  selectedColor: Colors.deepPurple.shade50,
                  backgroundColor: Colors.white,
                  showCheckmark: false,
                  side: BorderSide(
                    color: selected
                        ? Colors.deepPurple.shade300
                        : Colors.grey.shade300,
                  ),
                  visualDensity: VisualDensity.compact,
                );
              }),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded,
              size: 18, color: Colors.red.shade700),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: Colors.red.shade800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(String message) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: Colors.red.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(Icons.cloud_off_rounded,
                size: 56, color: Colors.red.shade300),
          ),
          const SizedBox(height: 20),
          Text(
            'No se pudieron cargar los usuarios',
            style: GoogleFonts.poppins(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: Colors.grey.shade500,
              ),
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _refresh,
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.teal.shade700,
              foregroundColor: Colors.white,
              elevation: 0,
              padding:
                  const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: Text(
              'Reintentar',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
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
              color: Colors.teal.shade50,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.people_outline_rounded,
              size: 64,
              color: Colors.teal.shade300,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No hay usuarios en esta cooperativa',
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Colors.grey.shade700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Comienza agregando un nuevo usuario con el botón "Nuevo Usuario".',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 14,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _openCreate,
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.teal.shade800,
              side: BorderSide(color: Colors.teal.shade300),
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
            label: Text(
              'Crear usuario',
              style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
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
            'No se encontraron usuarios',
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
}
