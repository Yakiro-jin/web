import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import '../../models/cooperative.dart';
import '../../models/route.dart';
import '../../models/transport_unit.dart';
import '../../models/viaje.dart';

import '../../providers/auth_provider.dart';
import '../../providers/data_provider.dart';
import '../../providers/users_provider.dart';
import '../../utils/formatters.dart';
import '../../utils/responsive.dart';
import '../../widgets/route_card.dart';
import '../../widgets/section_header_card.dart';
import '../routes/route_form_screen.dart';
import '../routes/route_detail_screen.dart';
import '../users/user_form_screen.dart';
import '../users/users_tab.dart';
import 'cooperative_form_screen.dart';
import '../units/buses_tab.dart';
import '../units/transport_unit_form_screen.dart';
import '../viajes/viajes_tab.dart';
import '../viajes/viaje_create_dialog.dart';
import '../routes/paradas_tab.dart';
import '../routes/parada_form_dialog.dart';

/// Pantalla principal del panel administrativo.
/// Esta vista centraliza la gestión de cooperativas, rutas, buses, conductores y usuarios,
/// además de mostrar un dashboard con viajes activos en un mapa.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

/// Estado de la pantalla principal.
/// Mantiene el control de la pestaña activa, la cooperativa seleccionada y la lógica
/// de los diálogos, filtros y widgets dinámicos utilizados en la interfaz.
class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  TabController? _tabController;
  String? _selectedCooperativeId;
  String? _selectedFilterRouteId;
  int _activeTabIndex = 0;
  LatLng? _mapCenterOverride;
  bool _isRefreshingRoutes = false;

  /// Inicializa el estado base de la pantalla antes de construir la UI.
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _activeTabIndex == 0) {
        final dp = context.read<DataProvider>();
        final coop = dp.cooperatives.firstWhere(
          (c) => c.id == _selectedCooperativeId,
          orElse: () => dp.cooperatives.isNotEmpty
              ? dp.cooperatives.first
              : Cooperative(
                  id: '',
                  name: '',
                  description: '',
                  location: '',
                  schedule: '',
                  createdAt: DateTime.now(),
                ),
        );
        final coopParam = coop.name.isNotEmpty ? coop.name : coop.id;
        dp.startViajesPolling(coopParam.isNotEmpty ? coopParam : null);
      }
    });
  }

  void _onTabChanged(int newIndex) {
    if (_activeTabIndex != newIndex) {
      setState(() {
        _activeTabIndex = newIndex;
        if (_tabController != null && _tabController!.index != newIndex) {
          _tabController!.index = newIndex;
        }
      });
      final dp = context.read<DataProvider>();
      if (newIndex == 0) {
        final coop = dp.cooperatives.firstWhere(
          (c) => c.id == _selectedCooperativeId,
          orElse: () => dp.cooperatives.isNotEmpty
              ? dp.cooperatives.first
              : Cooperative(
                  id: '',
                  name: '',
                  description: '',
                  location: '',
                  schedule: '',
                  createdAt: DateTime.now(),
                ),
        );
        final coopParam = coop.name.isNotEmpty ? coop.name : coop.id;
        dp.startViajesPolling(coopParam.isNotEmpty ? coopParam : null);
      } else {
        dp.stopViajesPolling();
      }
      if (newIndex == 5) {
        dp.refreshPuntosControl();
      }
    }
  }

  /// Crea y configura el controlador de pestañas cuando la pantalla lo necesita.
  /// Este controlador permite cambiar entre los distintos módulos del panel y sincronizar
  /// el estado visual con el índice de la pestaña seleccionada.
  void _initTabController() {
    if (_tabController == null) {
      _tabController = TabController(length: 6, vsync: this);
      _tabController!.addListener(() {
        if (!mounted) return;
        if (!_tabController!.indexIsChanging &&
            _tabController!.index != _activeTabIndex) {
          _onTabChanged(_tabController!.index);
        }
      });
    }
  }

  /// Libera el controlador de pestañas y los recursos asociados al salir de la pantalla.
  @override
  void dispose() {
    context.read<DataProvider>().stopViajesPolling();
    _tabController?.dispose();
    super.dispose();
  }

  /// Recarga las rutas desde el API y muestra el resultado al usuario.
  Future<void> _refreshRoutes() async {
    if (_isRefreshingRoutes) return;
    setState(() => _isRefreshingRoutes = true);
    try {
      await context.read<DataProvider>().refreshRoutes();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Rutas actualizadas')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudieron actualizar las rutas'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isRefreshingRoutes = false);
    }
  }

  /// Encabezado reutilizable para las secciones con botón de actualizar.
  Widget _buildSectionHeader({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool isRefreshing,
    required VoidCallback onRefresh,
  }) {
    return SectionHeaderCard(
      title: title,
      subtitle: subtitle,
      icon: icon,
      color: color,
      isRefreshing: isRefreshing,
      onRefresh: onRefresh,
      refreshTooltip: 'Actualizar rutas',
    );
  }

  /// Muestra un cuadro de confirmación antes de borrar una cooperativa.
  /// El mensaje incluye el nombre de la entidad y advierte que también se eliminarán
  /// rutas, buses y conductores asociados a esa cooperativa.
  void _showDeleteCooperativeDialog(
      BuildContext context, Cooperative cooperative) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        insetPadding: responsiveDialogInset(ctx),
        title: const Text('Confirmar eliminación'),
        content: Text(
            '¿Está seguro de eliminar la cooperativa "${cooperative.name}"? Esto también eliminará todas sus rutas, buses y conductores.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () {
              context.read<DataProvider>().deleteCooperative(cooperative.id);
              Navigator.of(ctx).pop();
              setState(() {
                _selectedCooperativeId = null;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Cooperativa eliminada')),
              );
            },
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }

  /// Abre un diálogo para cambiar la cooperativa activa.
  /// Muestra la lista disponible y permite seleccionar otra entidad, actualizando el
  /// filtro y el contexto de los datos mostrados en la pantalla.
  void _showCooperativeSelectionDialog(
      BuildContext context, DataProvider dataProvider) {
    if (!context.read<AuthProvider>().isSuperadmin) return;
    final cooperatives = dataProvider.cooperatives;
    final usersProvider = context.read<UsersProvider>();

    showDialog(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          insetPadding: responsiveDialogInset(ctx),
          title: Text(
            'Seleccionar Cooperativa',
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
              child: ListView.builder(
              shrinkWrap: true,
              itemCount: cooperatives.length,
              itemBuilder: (context, index) {
                final coop = cooperatives[index];
                final isSelected = coop.id == _selectedCooperativeId;
                final rif = formatRif(coop.id);
                final units = dataProvider
                    .getUnitsByCooperative(coop.id)
                    .length;
                final coopUsers = usersProvider.usersForCooperative(
                  coop.id,
                  cooperativeName: coop.name,
                );
                final drivers = coopUsers
                    .where((u) => u.rol.trim().toLowerCase() == 'conductor')
                    .length;
                final activeTrips = dataProvider
                    .activeViajesForCooperative(coop.id)
                    .length;
                final details = <String>[
                  if (rif.isNotEmpty) 'RIF $rif',
                  if (coop.location.trim().isNotEmpty) coop.location.trim(),
                  if (coop.schedule.trim().isNotEmpty) coop.schedule.trim(),
                ].join(' · ');

                return ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                  leading: CircleAvatar(
                    backgroundColor: isSelected
                        ? Colors.green.shade100
                        : Colors.grey.shade100,
                    child: Icon(
                      Icons.business,
                      color: isSelected
                          ? Colors.green.shade800
                          : Colors.grey.shade700,
                    ),
                  ),
                  title: Text(
                    coop.name,
                    style: GoogleFonts.poppins(
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (details.isNotEmpty)
                        Text(
                          details,
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            color: Colors.grey.shade600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 2,
                        children: [
                          _buildMiniCount(Icons.directions_bus_rounded,
                              '$units buses', Colors.orange.shade800),
                          _buildMiniCount(Icons.person_outline_rounded,
                              '$drivers conductores', Colors.indigo.shade700),
                          _buildMiniCount(Icons.people_alt_rounded,
                              '${coopUsers.length} usuarios',
                              Colors.teal.shade800),
                          _buildMiniCount(Icons.navigation_rounded,
                              '$activeTrips en viaje', Colors.blue.shade700),
                        ],
                      ),
                    ],
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  onTap: () {
                    final coopParam =
                        coop.name.isNotEmpty ? coop.name : coop.id;
                    setState(() {
                      _selectedCooperativeId = coop.id;
                      _selectedFilterRouteId = null;
                      _mapCenterOverride = null;
                    });
                    if (_activeTabIndex == 0) {
                      context
                          .read<DataProvider>()
                          .startViajesPolling(coopParam);
                    }
                    Navigator.pop(ctx);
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

  Widget _buildMiniCount(IconData icon, String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 12, color: color),
        const SizedBox(width: 3),
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 10.5,
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  /// Diálogo informativo con los datos completos y conteos de la cooperativa.
  void _showCooperativeDetailsDialog(
      BuildContext context, Cooperative cooperative) {
    final dp = context.read<DataProvider>();
    final up = context.read<UsersProvider>();
    final isSuperadmin = context.read<AuthProvider>().isSuperadmin;

    final units = dp.getUnitsByCooperative(cooperative.id).length;
    final coopUsers = up.usersForCooperative(
      cooperative.id,
      cooperativeName: cooperative.name,
    );
    final usersCount = coopUsers.length;
    final driversCount = coopUsers
        .where((u) => u.rol.trim().toLowerCase() == 'conductor')
        .length;
    final coopTrips = dp.activeViajesForCooperative(cooperative.id).length;
    final activeTrips = (cooperative.id == _selectedCooperativeId &&
            dp.viajesActivos.length > coopTrips)
        ? dp.viajesActivos.length
        : coopTrips;
    final routesCount = dp.getRoutesByCooperative(cooperative.id).length;
    final rif = formatRif(cooperative.id);

    Widget infoRow(IconData icon, String label, String value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 17, color: Colors.grey.shade500),
            const SizedBox(width: 8),
            SizedBox(
              width: 96,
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

    Widget statBox(String label, int value, IconData icon, Color color) {
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 18, color: color),
              const SizedBox(height: 4),
              Text(
                '$value',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: color,
                ),
              ),
              Text(
                label,
                textAlign: TextAlign.center,
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  color: Colors.grey.shade700,
                ),
              ),
            ],
          ),
        ),
      );
    }

    showDialog<void>(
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
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xFF1A1F2B), Color(0xFF2C3550)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.business_rounded,
                          color: Colors.white, size: 26),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              cooperative.name,
                              style: GoogleFonts.poppins(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'Información de la cooperativa',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.8),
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
                        infoRow(Icons.badge_outlined, 'RIF',
                            rif.isNotEmpty ? rif : 'No registrado'),
                        infoRow(
                            Icons.description_outlined,
                            'Descripción',
                            cooperative.description.trim().isNotEmpty
                                ? cooperative.description.trim()
                                : 'Sin descripción'),
                        infoRow(
                            Icons.location_on_outlined,
                            'Ubicación',
                            cooperative.location.trim().isNotEmpty
                                ? cooperative.location.trim()
                                : 'No registrada'),
                        infoRow(
                            Icons.schedule_rounded,
                            'Horario',
                            cooperative.schedule.trim().isNotEmpty
                                ? cooperative.schedule.trim()
                                : 'No registrado'),
                        infoRow(
                            Icons.event_outlined,
                            'Creada',
                            formatDate(cooperative.createdAt)),
                        const SizedBox(height: 14),
                        Text(
                          'RESUMEN',
                          style: GoogleFonts.poppins(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1,
                            color: Colors.grey.shade500,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            statBox('Rutas', routesCount, Icons.route_rounded,
                                Colors.teal.shade700),
                            const SizedBox(width: 8),
                            statBox('Unidades', units,
                                Icons.directions_bus_rounded,
                                Colors.orange.shade800),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            statBox('Conductores', driversCount,
                                Icons.person_outline_rounded,
                                Colors.indigo.shade700),
                            const SizedBox(width: 8),
                            statBox('Usuarios', usersCount,
                                Icons.people_alt_rounded,
                                Colors.green.shade700),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            statBox('Viajes activos', activeTrips,
                                Icons.navigation_rounded,
                                Colors.blue.shade700),
                            const SizedBox(width: 8),
                            const Expanded(child: SizedBox.shrink()),
                          ],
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
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (isSuperadmin)
                        TextButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (context) => CooperativeFormScreen(
                                  cooperative: cooperative,
                                ),
                              ),
                            );
                          },
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Editar'),
                        ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1A1F2B),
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
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }



  /// Construye la interfaz principal del panel administrativo.
  /// El flujo incluye estados de carga, pantallas vacías, selección de cooperativa y
  /// la renderización de las pestañas según el tamaño de pantalla.
  /// Aquí se deciden qué vistas mostrar según la cooperativa activa, si hay datos
  /// disponibles y si el panel se está visualizando en escritorio o móvil.
  @override
  Widget build(BuildContext context) {
    return Consumer<DataProvider>(
      builder: (context, dataProvider, child) {
        final auth = context.watch<AuthProvider>();
        final isSuperadmin = auth.isSuperadmin;
        final allCooperatives = dataProvider.cooperatives;

        // Un Admin queda fijado a su cooperativa asignada; solo Superadmin
        // puede ver y cambiar entre todas las cooperativas.
        List<Cooperative> cooperatives;
        if (isSuperadmin) {
          cooperatives = allCooperatives;
        } else {
          final adminCoopId =
              (auth.currentUser?.cooperativaId ?? '').trim().toLowerCase();
          Cooperative? adminCoop;
          if (adminCoopId.isNotEmpty) {
            for (final coop in allCooperatives) {
              if (coop.id.trim().toLowerCase() == adminCoopId ||
                  coop.name.trim().toLowerCase() == adminCoopId) {
                adminCoop = coop;
                break;
              }
            }
          }
          adminCoop ??=
              allCooperatives.isNotEmpty ? allCooperatives.first : null;
          cooperatives = adminCoop != null ? [adminCoop] : <Cooperative>[];
        }

        // Carga inicial de usuarios cuando los datos base ya están disponibles.
        if (!dataProvider.isLoading && cooperatives.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            final usersProvider = context.read<UsersProvider>();
            if (!usersProvider.hasLoaded &&
                !usersProvider.isLoading &&
                usersProvider.error == null) {
              usersProvider.refresh(
                cooperatives: cooperatives,
                drivers: dataProvider.drivers,
              );
            }
          });
        }

        if (dataProvider.isLoading && cooperatives.isEmpty) {
          return const Scaffold(
            backgroundColor: Colors.white,
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    color: Colors.orange,
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Cargando panel de control...',
                    style: TextStyle(
                      color: Colors.grey,
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        if (cooperatives.isEmpty) {
          return Scaffold(
            backgroundColor: Colors.white,
            appBar: AppBar(
              title: Text(
                'Panel de Control',
                style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600, fontSize: 18),
              ),
              elevation: 0,
              backgroundColor: const Color(0xFF1A1F2B),
              foregroundColor: Colors.white,
              actions: [
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  tooltip: 'Opciones',
                  onSelected: (value) async {
                    if (value == 'add') {
                      final newId = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                          builder: (context) => const CooperativeFormScreen(),
                        ),
                      );
                      if (newId != null && mounted) {
                        setState(() {
                          _selectedCooperativeId = newId;
                          _selectedFilterRouteId = null;
                        });
                      }
                    } else if (value == 'logout') {
                      context.read<AuthProvider>().logout();
                    }
                  },
                  itemBuilder: (context) => [
                    if (isSuperadmin)
                      const PopupMenuItem(
                        value: 'add',
                        child: Row(
                          children: [
                            Icon(Icons.add_business_rounded),
                            SizedBox(width: 8),
                            Text('Agregar cooperativa'),
                          ],
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'logout',
                      child: Row(
                        children: [
                          Icon(Icons.logout_rounded),
                          SizedBox(width: 8),
                          Text('Cerrar sesión'),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
              ],
            ),
            body: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(32),
                      decoration: BoxDecoration(
                        color: Colors.grey.shade100,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.business_outlined,
                        size: 64,
                        color: Colors.grey.shade400,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'No hay cooperativas',
                      style: GoogleFonts.poppins(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      isSuperadmin
                          ? 'Registra una cooperativa para comenzar a gestionar rutas, unidades y conductores.'
                          : 'Tu usuario no tiene una cooperativa asignada. Contacta a un Superadmin.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                    const SizedBox(height: 24),
                    if (isSuperadmin)
                      ElevatedButton.icon(
                        onPressed: () async {
                          final newId = await Navigator.of(context).push<String>(
                            MaterialPageRoute(
                              builder: (context) =>
                                  const CooperativeFormScreen(),
                            ),
                          );
                          if (newId != null && mounted) {
                            setState(() {
                              _selectedCooperativeId = newId;
                              _selectedFilterRouteId = null;
                            });
                          }
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1A1F2B),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                              horizontal: 24, vertical: 16),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.add_business_rounded),
                        label: Text('Crear Cooperativa',
                            style: GoogleFonts.poppins(
                                fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
            ),
          );
        }

        if (!isSuperadmin && cooperatives.isNotEmpty) {
          // El Admin siempre queda fijado a su propia cooperativa.
          _selectedCooperativeId = cooperatives.first.id;
        }
        _selectedCooperativeId ??= cooperatives.first.id;

        final matching =
            cooperatives.where((c) => c.id == _selectedCooperativeId);
        Cooperative activeCooperative;
        if (matching.isNotEmpty) {
          activeCooperative = matching.first;
        } else {
          activeCooperative = cooperatives.first;
          _selectedCooperativeId = activeCooperative.id;
        }

        _initTabController();

        final isDesktop = MediaQuery.of(context).size.width > 900;

        if (isDesktop) {
          return Scaffold(
            backgroundColor: Colors.grey.shade50,
            appBar: AppBar(
              title: Row(
                children: [
                  const Icon(Icons.directions_bus,
                      color: Colors.white, size: 28),
                  const SizedBox(width: 12),
                  Text(
                    'Panel Administrativo - ${activeCooperative.name}',
                    style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              elevation: 0,
              backgroundColor: const Color(0xFF1A1F2B),
              foregroundColor: Colors.white,
              actions: [
                if (isSuperadmin)
                  TextButton.icon(
                    onPressed: () =>
                        _showCooperativeSelectionDialog(context, dataProvider),
                    icon: const Icon(Icons.swap_horiz_rounded,
                        color: Colors.white),
                    label: Text('Cambiar Cooperativa',
                        style: GoogleFonts.poppins(color: Colors.white)),
                  ),
                if (isSuperadmin)
                  TextButton.icon(
                    onPressed: () async {
                      final newId = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                          builder: (context) => const CooperativeFormScreen(),
                        ),
                      );
                      if (newId != null && mounted) {
                        setState(() {
                          _selectedCooperativeId = newId;
                          _selectedFilterRouteId = null;
                        });
                      }
                    },
                    icon: const Icon(Icons.add_business_rounded,
                        color: Colors.white),
                    label: Text('Nueva Cooperativa',
                        style: GoogleFonts.poppins(color: Colors.white)),
                  ),
                if (isSuperadmin)
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (context) => CooperativeFormScreen(
                              cooperative: activeCooperative),
                        ),
                      );
                    },
                    icon: const Icon(Icons.edit_rounded, color: Colors.white),
                    label: Text('Editar Actual',
                        style: GoogleFonts.poppins(color: Colors.white)),
                  ),
                IconButton(
                  icon: const Icon(Icons.info_outline_rounded),
                  tooltip: 'Información de la cooperativa',
                  onPressed: () =>
                      _showCooperativeDetailsDialog(context, activeCooperative),
                ),
                IconButton(
                  icon: const Icon(Icons.logout_rounded),
                  tooltip: 'Cerrar Sesión',
                  onPressed: () => context.read<AuthProvider>().logout(),
                ),
                const SizedBox(width: 16),
              ],
            ),
            body: Row(
              children: [
                NavigationRail(
                  selectedIndex: _activeTabIndex,
                  onDestinationSelected: (int index) {
                    _onTabChanged(index);
                  },
                  labelType: NavigationRailLabelType.all,
                  backgroundColor: const Color(0xFF1A1F2B),
                  unselectedLabelTextStyle: GoogleFonts.poppins(
                      color: Colors.grey.shade400, fontSize: 12),
                  selectedLabelTextStyle: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 12),
                  unselectedIconTheme:
                      IconThemeData(color: Colors.grey.shade400),
                  selectedIconTheme: const IconThemeData(color: Colors.white),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      label: Text('Dashboard'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.route_outlined),
                      label: Text('Rutas'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.directions_bus_outlined),
                      label: Text('Buses'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.person_outline),
                      label: Text('Usuarios'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.commute_outlined),
                      label: Text('Viajes'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.place_outlined),
                      label: Text('Paradas'),
                    ),
                  ],
                ),
                const VerticalDivider(thickness: 1, width: 1),
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1100),
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: IndexedStack(
                          index: _activeTabIndex,
                          children: [
                            _buildDashboardTab(dataProvider, activeCooperative),
                            _buildRoutesTab(dataProvider, activeCooperative),
                            BusesTab(cooperative: activeCooperative),
                            UsersTab(cooperative: activeCooperative),
                            ViajesTab(
                              cooperative: activeCooperative,
                              onSwitchToDashboard: () => _onTabChanged(0),
                            ),
                            const ParadasTab(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            floatingActionButton: _buildFAB(activeCooperative),
          );
        }

        return Scaffold(
          backgroundColor: Colors.grey.shade50,
          resizeToAvoidBottomInset: false,
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _tabTitle(_activeTabIndex),
                  style: GoogleFonts.poppins(
                    fontWeight: FontWeight.w600,
                    fontSize: 17,
                  ),
                ),
                Text(
                  activeCooperative.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: Colors.white.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            toolbarHeight: 62,
            elevation: 0,
            backgroundColor: const Color(0xFF1A1F2B),
            foregroundColor: Colors.white,
            actions: [
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert),
                tooltip: 'Opciones',
                onSelected: (value) {
                  if (value == 'info') {
                    _showCooperativeDetailsDialog(context, activeCooperative);
                  } else if (value == 'change') {
                    _showCooperativeSelectionDialog(context, dataProvider);
                  } else if (value == 'add') {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => const CooperativeFormScreen(),
                      ),
                    );
                  } else if (value == 'edit') {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (context) => CooperativeFormScreen(
                            cooperative: activeCooperative),
                      ),
                    );
                  } else if (value == 'delete') {
                    _showDeleteCooperativeDialog(context, activeCooperative);
                  } else if (value == 'logout') {
                    context.read<AuthProvider>().logout();
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(
                    value: 'info',
                    child: Row(
                      children: [
                        Icon(Icons.info_outline_rounded),
                        SizedBox(width: 8),
                        Text('Información de la cooperativa'),
                      ],
                    ),
                  ),
                  if (isSuperadmin) ...[
                    const PopupMenuItem(
                      value: 'change',
                      child: Row(
                        children: [
                          Icon(Icons.swap_horiz_rounded),
                          SizedBox(width: 8),
                          Text('Cambiar cooperativa'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'add',
                      child: Row(
                        children: [
                          Icon(Icons.add_business_rounded),
                          SizedBox(width: 8),
                          Text('Agregar nueva cooperativa'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'edit',
                      child: Row(
                        children: [
                          Icon(Icons.edit_rounded),
                          SizedBox(width: 8),
                          Text('Editar cooperativa actual'),
                        ],
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Row(
                        children: [
                          Icon(Icons.delete_rounded, color: Colors.red),
                          SizedBox(width: 8),
                          Text('Eliminar cooperativa actual',
                              style: TextStyle(color: Colors.red)),
                        ],
                      ),
                    ),
                    const PopupMenuDivider(),
                  ],
                  const PopupMenuItem(
                    value: 'logout',
                    child: Row(
                      children: [
                        Icon(Icons.logout_rounded),
                        SizedBox(width: 8),
                        Text('Cerrar sesión'),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          drawer: _buildMobileDrawer(
            activeCooperative,
            isSuperadmin: isSuperadmin,
          ),
          body: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
              child: IndexedStack(
                index: _activeTabIndex,
                children: [
                  _buildDashboardTab(dataProvider, activeCooperative),
                  _buildRoutesTab(dataProvider, activeCooperative),
                  BusesTab(cooperative: activeCooperative),
                  UsersTab(cooperative: activeCooperative),
                  ViajesTab(
                    cooperative: activeCooperative,
                    onSwitchToDashboard: () => _onTabChanged(0),
                  ),
                  const ParadasTab(),
                ],
              ),
            ),
          ),
          floatingActionButton: _buildFAB(activeCooperative),
        );
      },
    );
  }

  static const List<String> _mobileTabTitles = [
    'Dashboard',
    'Rutas',
    'Buses',
    'Usuarios',
    'Viajes',
    'Paradas',
  ];

  static const List<IconData> _mobileTabIcons = [
    Icons.dashboard_outlined,
    Icons.route_outlined,
    Icons.directions_bus_outlined,
    Icons.person_outline,
    Icons.commute_outlined,
    Icons.place_outlined,
  ];

  String _tabTitle(int index) {
    if (index < 0 || index >= _mobileTabTitles.length) return 'Dashboard';
    return _mobileTabTitles[index];
  }

  /// Menú lateral móvil con las seis secciones y las acciones de cooperativa.
  Widget _buildMobileDrawer(
    Cooperative cooperative, {
    required bool isSuperadmin,
  }) {
    return Drawer(
      backgroundColor: Colors.white,
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 20),
              decoration: const BoxDecoration(
                color: Color(0xFF1A1F2B),
                borderRadius: BorderRadius.only(
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.directions_bus_rounded,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Panel Administrativo',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    cooperative.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 17,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    cooperative.location,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      color: Colors.white70,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (var i = 0; i < _mobileTabTitles.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      child: ListTile(
                        selected: _activeTabIndex == i,
                        selectedTileColor: Colors.teal.shade50,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: Icon(
                          _mobileTabIcons[i],
                          color: _activeTabIndex == i
                              ? Colors.teal.shade800
                              : Colors.grey.shade600,
                        ),
                        title: Text(
                          _mobileTabTitles[i],
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: _activeTabIndex == i
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: _activeTabIndex == i
                                ? Colors.teal.shade900
                                : const Color(0xFF1A1F2B),
                          ),
                        ),
                        trailing: _activeTabIndex == i
                            ? Icon(Icons.chevron_right_rounded,
                                color: Colors.teal.shade700)
                            : null,
                        onTap: () {
                          Navigator.of(context).pop();
                          _onTabChanged(i);
                        },
                      ),
                    ),
                  if (isSuperadmin) ...[
                    const Padding(
                      padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
                      child: Divider(height: 1),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
                      child: Text(
                        'COOPERATIVA',
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.swap_horiz_rounded),
                      title: Text(
                        'Cambiar cooperativa',
                        style: GoogleFonts.poppins(fontSize: 14),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        _showCooperativeSelectionDialog(
                          context,
                          context.read<DataProvider>(),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.add_business_rounded),
                      title: Text(
                        'Nueva cooperativa',
                        style: GoogleFonts.poppins(fontSize: 14),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) =>
                                const CooperativeFormScreen(),
                          ),
                        );
                      },
                    ),
                    ListTile(
                      leading: const Icon(Icons.edit_rounded),
                      title: Text(
                        'Editar cooperativa actual',
                        style: GoogleFonts.poppins(fontSize: 14),
                      ),
                      onTap: () {
                        Navigator.of(context).pop();
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (context) => CooperativeFormScreen(
                              cooperative: cooperative,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  const Padding(
                    padding: EdgeInsets.fromLTRB(20, 8, 20, 4),
                    child: Divider(height: 1),
                  ),
                  ListTile(
                    leading: Icon(Icons.logout_rounded, color: Colors.red.shade600),
                    title: Text(
                      'Cerrar sesión',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
                        color: Colors.red.shade600,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      context.read<AuthProvider>().logout();
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Construye la vista de rutas con su cabecera y botón de actualizar.
  Widget _buildRoutesTab(DataProvider dataProvider, Cooperative cooperative) {
    final routes = dataProvider.getRoutesByCooperative(cooperative.id);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionHeader(
          title: 'Rutas',
          subtitle:
              '${routes.length} ${routes.length == 1 ? 'ruta' : 'rutas'} en la cooperativa',
          icon: Icons.route_outlined,
          color: Colors.green.shade700,
          isRefreshing: _isRefreshingRoutes,
          onRefresh: _refreshRoutes,
        ),
        const SizedBox(height: 12),
        Expanded(
          child: _buildRoutesContent(dataProvider, cooperative),
        ),
      ],
    );
  }

  /// Construye el contenido (lista/vacío) de las rutas de la cooperativa.
  /// Obtiene las rutas asociadas, verifica si hay contenido y muestra tarjetas con la
  /// información relevante y la posibilidad de editar cada ruta.
  Widget _buildRoutesContent(
      DataProvider dataProvider, Cooperative cooperative) {
    final routes = dataProvider.getRoutesByCooperative(cooperative.id);
    final isDesktop = MediaQuery.of(context).size.width > 900;

    if (routes.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.green.shade50,
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.route_outlined,
                  size: 64, color: Colors.green.shade300),
            ),
            const SizedBox(height: 24),
            Text('No hay rutas registradas',
                style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: Colors.grey.shade700)),
            const SizedBox(height: 8),
            Text('Comienza agregando una nueva ruta',
                style: GoogleFonts.poppins(
                    fontSize: 14, color: Colors.grey.shade500)),
          ],
        ),
      );
    }

    if (isDesktop) {
      return GridView.builder(
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 460,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          mainAxisExtent: 250,
        ),
        itemCount: routes.length,
        padding: const EdgeInsets.all(16),
        itemBuilder: (context, index) {
          final route = routes[index];
          final unitCount = dataProvider.getUnitCountForRoute(route.id);
          final routeUnits = dataProvider.getUnitsByRoute(route.id);
          return RouteCard(
            route: route,
            unitCount: unitCount,
            assignedUnits: routeUnits,
            cooperativeName: cooperative.name,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => RouteDetailScreen(
                    route: route,
                  ),
                ),
              );
            },
            onEdit: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => RouteFormScreen(
                    cooperativeId: cooperative.id,
                    route: route,
                  ),
                ),
              );
            },
          );
        },
      );
    }

    return ListView.separated(
      itemCount: routes.length,
      padding: const EdgeInsets.only(top: 4, bottom: 88),
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final route = routes[index];
        final unitCount = dataProvider.getUnitCountForRoute(route.id);
        final routeUnits = dataProvider.getUnitsByRoute(route.id);

        return RouteCard(
          route: route,
          unitCount: unitCount,
          assignedUnits: routeUnits,
          cooperativeName: cooperative.name,
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => RouteDetailScreen(
                  route: route,
                ),
              ),
            );
          },
          onEdit: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) => RouteFormScreen(
                  cooperativeId: cooperative.id,
                  route: route,
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// Define el botón flotante según la pestaña activa.
  /// Cada pestaña tiene un acción distinta: crear rutas, buses, conductores o usuarios.
  Widget? _buildFAB(Cooperative cooperative) {
    if (_activeTabIndex == 0) {
      return null;
    } else if (_activeTabIndex == 1) {
      return FloatingActionButton.extended(
        key: const ValueKey('fab_route'),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) =>
                  RouteFormScreen(cooperativeId: cooperative.id),
            ),
          );
        },
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nueva Ruta'),
      );
    } else if (_activeTabIndex == 2) {
      return FloatingActionButton.extended(
        key: const ValueKey('fab_bus'),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) =>
                  TransportUnitFormScreen(cooperativeId: cooperative.id),
            ),
          );
        },
        backgroundColor: Colors.orange.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.directions_bus),
        label: const Text('Nuevo Bus'),
      );
    } else if (_activeTabIndex == 3) {
      return FloatingActionButton.extended(
        key: const ValueKey('fab_system_user'),
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => UserFormScreen(cooperative: cooperative),
            ),
          );
        },
        backgroundColor: Colors.teal.shade800,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nuevo Usuario'),
      );
    } else if (_activeTabIndex == 4) {
      return FloatingActionButton.extended(
        key: const ValueKey('fab_viaje'),
        onPressed: () {
          ViajeCreateDialog.show(
            context,
            cooperative: cooperative,
          );
        },
        backgroundColor: Colors.green.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Nuevo Viaje'),
      );
    } else if (_activeTabIndex == 5) {
      return FloatingActionButton.extended(
        key: const ValueKey('fab_parada'),
        onPressed: () {
          ParadaFormDialog.show(context);
        },
        backgroundColor: Colors.deepPurple.shade700,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_location_alt),
        label: const Text('Nueva Parada'),
      );
    }
    return null;
  }

  /// Abre una hoja inferior con los detalles de un viaje activo.
  /// Se usa para mostrar información del viaje, ruta asignada, conductor, coordenadas y estado.
  void _showViajeBottomSheet(
    BuildContext context,
    Viaje viaje,
    TransportRoute? ruta, {
    Cooperative? cooperative,
  }) {
    final dp = context.read<DataProvider>();
    final up = context.read<UsersProvider>();
    final rutaNombre = (viaje.rutaNombre ?? ruta?.name ?? '').trim();
    final rutaId = (viaje.rutaNumero ?? viaje.idRuta).trim();
    final rutaLabel = rutaNombre.isNotEmpty
        ? '$rutaNombre${rutaId.isNotEmpty ? " (#$rutaId)" : ""}'
        : (rutaId.isNotEmpty ? 'Ruta #$rutaId' : 'Sin asignar');
    final placaBus = (viaje.vehiculoPlaca ?? viaje.idVehiculo).trim();
    final username = (viaje.usuarioUsername ?? viaje.username).trim();
    String conductor = username.isNotEmpty ? username : 'No registrado';
    if (username.isNotEmpty && cooperative != null) {
      final users = up.usersForCooperative(
        cooperative.id,
        cooperativeName: cooperative.name,
      );
      for (final u in users) {
        if (u.username.trim().toLowerCase() == username.toLowerCase()) {
          final full = '${u.nombre} ${u.apellido}'.trim();
          if (full.isNotEmpty) conductor = '$full (@${u.username})';
          break;
        }
      }
    }
    TransportUnit? unit;
    for (final u in dp.units) {
      if (u.plate.trim().toUpperCase() == placaBus.toUpperCase() ||
          u.id.trim().toUpperCase() == placaBus.toUpperCase()) {
        unit = u;
        break;
      }
    }
    final busDetails = [
      if (unit != null && unit.model.trim().isNotEmpty) unit.model.trim(),
      if (unit != null && unit.color.trim().isNotEmpty) unit.color.trim(),
      if (unit != null && unit.yearOfManufacture.trim().isNotEmpty)
        unit.yearOfManufacture.trim(),
    ].join(' · ');
    final coopName = (cooperative?.name ?? '').trim();
    final inicio = formatDateTime(viaje.fechaInicio);
    final duracion = (viaje.fechaFinal ?? DateTime.now())
        .difference(viaje.fechaInicio);
    final lat = viaje.lactitud.toStringAsFixed(6);
    final lng = viaje.longitud.toStringAsFixed(6);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Handle bar
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(Icons.directions_bus,
                        color: Colors.orange.shade700, size: 28),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          placaBus.isNotEmpty ? placaBus : 'Sin placa',
                          style: GoogleFonts.poppins(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                        Text(
                          'Viaje #${viaje.idViaje}',
                          style: GoogleFonts.poppins(
                            fontSize: 13,
                            color: Colors.orange.shade700,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.green.shade100,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: Colors.green.shade600,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'En viaje',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: Colors.green.shade800,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              const Divider(height: 1),
              const SizedBox(height: 16),
              // Detalles
              _buildDetailRow(Icons.route_outlined, 'Ruta', rutaLabel),
              _buildDetailRow(Icons.person_outline, 'Conductor', conductor),
              if (coopName.isNotEmpty)
                _buildDetailRow(
                    Icons.business_outlined, 'Cooperativa', coopName),
              _buildDetailRow(
                  Icons.access_time_outlined, 'Inicio de viaje', inicio),
              _buildDetailRow(Icons.timer_outlined, 'Duración',
                  formatDuration(duracion)),
              if (busDetails.isNotEmpty)
                _buildDetailRow(
                    Icons.directions_bus_outlined, 'Bus', busDetails),
              _buildDetailRow(
                  Icons.warning_amber_rounded,
                  'Incidencia',
                  viaje.incidenciaId != null
                      ? '#${viaje.incidenciaId}'
                      : 'Sin incidencia'),
              _buildDetailRow(Icons.location_on_outlined, 'Latitud', lat),
              _buildDetailRow(Icons.location_on_outlined, 'Longitud', lng),
              const SizedBox(height: 20),
              // Botón cerrar
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange.shade700,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                    elevation: 0,
                  ),
                  child: Text('Cerrar',
                      style: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
          ),
          ),
        );
      },
    );
  }

  /// Crea una fila reutilizable para mostrar atributos en la hoja de detalle del viaje.
  /// Sirve para presentar la información de forma consistente y ordenada.
  Widget _buildDetailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: Colors.grey.shade500),
          const SizedBox(width: 10),
          Text(
            '$label:',
            style: GoogleFonts.poppins(
              fontSize: 13,
              color: Colors.grey.shade600,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: const Color(0xFF1A1F2B),
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// Construye el tablero principal con el mapa y la lista de unidades activas.
  /// Filtra los viajes por cooperativa y por ruta, genera los marcadores del mapa y
  /// permite interactuar con cada unidad para ver más información.
  Widget _buildDashboardTab(
      DataProvider dataProvider, Cooperative cooperative) {
    final routes = dataProvider.getRoutesByCooperative(cooperative.id);
    final coopParam =
        cooperative.name.isNotEmpty ? cooperative.name : cooperative.id;

    // Asegura que el polling de viajes activos esté sincronizado con la cooperativa actual
    if (dataProvider.currentCooperativeForViajes != coopParam) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _activeTabIndex == 0) {
          dataProvider.startViajesPolling(coopParam);
        }
      });
    }

    // Usar los viajes activos obtenidos desde /viajes/Obtener-viajes-activos/:cooperativa
    final viajesActivos = dataProvider.viajesActivos.isNotEmpty
        ? dataProvider.viajesActivos
        : dataProvider.getViajesActivos();

    // Filtrar por ruta seleccionada si corresponde y ordenar por inicio reciente.
    // Se copia la lista porque el provider puede exponer listas inmutables.
    final viajesMostrados = (_selectedFilterRouteId == null
            ? List<Viaje>.of(viajesActivos)
            : viajesActivos.where((v) {
                final targetRuta =
                    v.idRuta.isNotEmpty ? v.idRuta : v.rutaNumero;
                return targetRuta == _selectedFilterRouteId;
              }).toList())
      ..sort((a, b) => b.fechaInicio.compareTo(a.fechaInicio));

    // --- KPIs y alertas derivados de los datos existentes ---
    final usersProvider = context.watch<UsersProvider>();
    final units = dataProvider.getUnitsByCooperative(cooperative.id);
    final coopUsers = usersProvider.usersForCooperative(
      cooperative.id,
      cooperativeName: cooperative.name,
    );

    final unitPlates = units
        .map((u) => u.plate.trim().toUpperCase())
        .where((p) => p.isNotEmpty)
        .toSet();
    final activePlates = viajesActivos
        .map((v) => (v.vehiculoPlaca ?? v.idVehiculo).trim().toUpperCase())
        .where((p) => p.isNotEmpty)
        .toSet();
    final busesEnViaje = unitPlates.isEmpty
        ? activePlates.length
        : unitPlates.intersection(activePlates).length;
    final busesDisponibles = units.isEmpty
        ? 0
        : (units.length > busesEnViaje ? units.length - busesEnViaje : 0);
    final conductoresActivos = coopUsers
        .where((u) =>
            u.status && u.rol.trim().toLowerCase() == 'conductor')
        .length;
    final licenciasVencidas = coopUsers.where((u) {
      final lic = usersProvider.licenciaForUser(u);
      return lic != null && licenseStateFor(lic) == LicenseState.expired;
    }).length;
    final busesSinAsignacion = units.where((u) {
      if (activePlates.contains(u.plate.trim().toUpperCase())) return false;
      return (u.routeId ?? '').trim().isEmpty ||
          (u.driverId ?? '').trim().isEmpty;
    }).length;
    const prolongedThreshold = Duration(hours: 8);
    final viajesProlongados = viajesActivos
        .where((v) =>
            DateTime.now().difference(v.fechaInicio) > prolongedThreshold)
        .length;

    String resolveConductor(String rawUsername) {
      final target = rawUsername.trim().toLowerCase();
      if (target.isEmpty) return 'Sin conductor';
      for (final user in coopUsers) {
        if (user.username.trim().toLowerCase() == target) {
          final full = '${user.nombre} ${user.apellido}'.trim();
          return full.isNotEmpty ? full : user.username;
        }
      }
      return rawUsername.trim();
    }

    // Marcadores: buses en viaje activo con coordenadas reales del viaje
    final markers = viajesMostrados.map((viaje) {
      final pos = LatLng(viaje.lactitud, viaje.longitud);

      // Datos adicionales de la ruta
      TransportRoute? unitRoute;
      try {
        unitRoute = routes.firstWhere(
            (r) => r.id == viaje.idRuta || r.id == viaje.rutaNumero);
      } catch (_) {}

      return Marker(
        point: pos,
        width: 48,
        height: 48,
        child: GestureDetector(
          onTap: () => _showViajeBottomSheet(
            context,
            viaje,
            unitRoute,
            cooperative: cooperative,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.orange.shade700, width: 2.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.25),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            padding: const EdgeInsets.all(4),
            child: Icon(
              Icons.directions_bus,
              color: Colors.orange.shade800,
              size: 26,
            ),
          ),
        ),
      );
    }).toList();

    // Centro del mapa con prioridad a _mapCenterOverride si está definido
    LatLng center = _mapCenterOverride ?? const LatLng(10.4806, -66.9036);
    if (_mapCenterOverride == null) {
      if (_selectedFilterRouteId != null) {
        try {
          final selectedRoute =
              routes.firstWhere((r) => r.id == _selectedFilterRouteId);
          if (selectedRoute.stops.isNotEmpty) {
            center = LatLng(selectedRoute.stops.first.latitude,
                selectedRoute.stops.first.longitude);
          }
        } catch (_) {}
      } else if (viajesMostrados.isNotEmpty) {
        center = LatLng(
            viajesMostrados.first.lactitud, viajesMostrados.first.longitud);
      } else if (routes.isNotEmpty) {
        for (final r in routes) {
          if (r.stops.isNotEmpty) {
            center = LatLng(r.stops.first.latitude, r.stops.first.longitude);
            break;
          }
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, headerConstraints) {
            final stackedHeader = headerConstraints.maxWidth < 560;
            final gpsUpdate = dataProvider.lastViajesUpdate;
            final titleAndBadge = Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Monitoreo de Unidades',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Badge: buses en viaje activo
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: viajesMostrados.isNotEmpty
                              ? Colors.orange.shade100
                              : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${viajesMostrados.length} en viaje',
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: viajesMostrados.isNotEmpty
                                ? Colors.orange.shade800
                                : Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Icon(
                        Icons.gps_fixed_rounded,
                        size: 12,
                        color: gpsUpdate != null
                            ? Colors.green.shade600
                            : Colors.grey.shade400,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          gpsUpdate != null
                              ? 'GPS actualizado ${formatTime(gpsUpdate)} (${formatRelativeTime(gpsUpdate)})'
                              : 'GPS sin actualizar',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 10.5,
                            color: Colors.grey.shade600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
            final refreshButton = IconButton(
              icon: const Icon(Icons.refresh_rounded),
              tooltip: 'Actualizar viajes',
              color: Colors.grey.shade600,
              onPressed: () {
                dataProvider.fetchViajesActivosPorCooperativa(coopParam);
                setState(() {
                  _mapCenterOverride = null;
                });
              },
            );
            final routeDropdown = DropdownButton<String>(
              value: _selectedFilterRouteId,
              isExpanded: stackedHeader,
              hint: Text('Filtrar por Ruta',
                  style: GoogleFonts.poppins(fontSize: 14)),
              underline: const SizedBox(),
              icon: const Icon(Icons.filter_alt_outlined),
              style: GoogleFonts.poppins(
                  color: Colors.grey.shade800, fontSize: 14),
              items: [
                const DropdownMenuItem<String>(
                  value: null,
                  child: Text('Todas las Rutas'),
                ),
                ...routes.map((r) {
                  return DropdownMenuItem<String>(
                    value: r.id,
                    child: Text(
                      r.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }),
              ],
              onChanged: (val) {
                setState(() {
                  _selectedFilterRouteId = val;
                  _mapCenterOverride = null;
                });
              },
            );

            return Card(
              elevation: 0,
              margin: EdgeInsets.zero,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: stackedHeader ? 12.0 : 16.0,
                  vertical: stackedHeader ? 8.0 : 12.0,
                ),
                child: stackedHeader
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              titleAndBadge,
                              refreshButton,
                            ],
                          ),
                          const SizedBox(height: 4),
                          routeDropdown,
                        ],
                      )
                    : Row(
                        children: [
                          titleAndBadge,
                          refreshButton,
                          routeDropdown,
                        ],
                      ),
              ),
            );
          },
        ),
        const SizedBox(height: 10),
        _buildKpiRow([
          _KpiData(Icons.navigation_rounded, '$busesEnViaje',
              'Buses en viaje', Colors.blue.shade700, Colors.blue.shade50),
          _KpiData(Icons.check_circle_rounded, '$busesDisponibles',
              'Disponibles', Colors.green.shade700, Colors.green.shade50),
          _KpiData(Icons.commute_rounded, '${viajesActivos.length}',
              'Viajes activos', Colors.orange.shade800, Colors.orange.shade50),
          _KpiData(Icons.route_rounded, '${routes.length}', 'Rutas',
              Colors.teal.shade700, Colors.teal.shade50),
          _KpiData(Icons.person_rounded, '$conductoresActivos',
              'Conductores activos', Colors.indigo.shade700, Colors.indigo.shade50),
        ]),
        const SizedBox(height: 8),
        _buildAlertsRow([
          if (licenciasVencidas > 0)
            _AlertData(
              Icons.error_rounded,
              '$licenciasVencidas ${licenciasVencidas == 1 ? "licencia vencida" : "licencias vencidas"}',
              Colors.red.shade700,
              Colors.red.shade50,
            ),
          if (busesSinAsignacion > 0)
            _AlertData(
              Icons.warning_amber_rounded,
              '$busesSinAsignacion ${busesSinAsignacion == 1 ? "bus sin ruta o conductor" : "buses sin ruta o conductor"}',
              Colors.amber.shade800,
              Colors.amber.shade50,
            ),
          if (viajesProlongados > 0)
            _AlertData(
              Icons.timer_rounded,
              '$viajesProlongados ${viajesProlongados == 1 ? "viaje prolongado (+8 h)" : "viajes prolongados (+8 h)"}',
              Colors.deepOrange.shade700,
              Colors.deepOrange.shade50,
            ),
        ], hasAlerts: licenciasVencidas > 0 ||
            busesSinAsignacion > 0 ||
            viajesProlongados > 0),
        const SizedBox(height: 10),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isSmallOrMediumMobile = constraints.maxWidth < 768;

              final unitsListWidget = Card(
                elevation: 0,
                margin: EdgeInsets.zero,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        color: Colors.grey.shade50,
                        child: Text(
                          'Unidades Activas (${viajesMostrados.length})',
                          style: GoogleFonts.poppins(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: const Color(0xFF1A1F2B),
                          ),
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: viajesMostrados.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(16.0),
                                  child: Text(
                                    'Sin viajes activos',
                                    style: GoogleFonts.poppins(
                                      color: Colors.grey.shade500,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.separated(
                                itemCount: viajesMostrados.length,
                                separatorBuilder: (context, index) =>
                                    const Divider(height: 1),
                                itemBuilder: (context, index) {
                                  final viaje = viajesMostrados[index];
                                  final placaBus =
                                      viaje.vehiculoPlaca ?? viaje.idVehiculo;

                                  TransportRoute? r;
                                  try {
                                    r = routes.firstWhere((route) =>
                                        route.id == viaje.idRuta ||
                                        route.id == viaje.rutaNumero);
                                  } catch (_) {}
                                  final rName = viaje.rutaNombre ??
                                      r?.name ??
                                      'Ruta #${viaje.idRuta}';
                                  final conductor = resolveConductor(
                                      viaje.usuarioUsername ?? viaje.username);
                                  final duracion = DateTime.now()
                                      .difference(viaje.fechaInicio);
                                  final esProlongado =
                                      duracion > prolongedThreshold;

                                  final isFocused =
                                      _mapCenterOverride != null &&
                                          _mapCenterOverride!.latitude ==
                                              viaje.lactitud &&
                                          _mapCenterOverride!.longitude ==
                                              viaje.longitud;

                                  return ListTile(
                                    dense: true,
                                    selected: isFocused,
                                    selectedTileColor: Colors.orange.shade50,
                                    leading: CircleAvatar(
                                      radius: 14,
                                      backgroundColor: isFocused
                                          ? Colors.orange.shade700
                                          : Colors.orange.shade100,
                                      child: Icon(
                                        Icons.directions_bus,
                                        size: 14,
                                        color: isFocused
                                            ? Colors.white
                                            : Colors.orange.shade800,
                                      ),
                                    ),
                                    title: Text(
                                      placaBus.isNotEmpty
                                          ? placaBus
                                          : 'Sin placa',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 13,
                                        color: const Color(0xFF1A1F2B),
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          rName,
                                          style: GoogleFonts.poppins(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          '$conductor · ${formatDuration(duracion)}',
                                          style: GoogleFonts.poppins(
                                            fontSize: 10.5,
                                            color: esProlongado
                                                ? Colors.deepOrange.shade700
                                                : Colors.grey.shade600,
                                            fontWeight: esProlongado
                                                ? FontWeight.w600
                                                : FontWeight.normal,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                    trailing: Icon(
                                      esProlongado
                                          ? Icons.timer_rounded
                                          : Icons.gps_fixed,
                                      size: 16,
                                      color: esProlongado
                                          ? Colors.deepOrange.shade600
                                          : Colors.grey,
                                    ),
                                    onTap: () {
                                      setState(() {
                                        _mapCenterOverride = LatLng(
                                            viaje.lactitud, viaje.longitud);
                                      });
                                      _showViajeBottomSheet(
                                          context, viaje, r,
                                          cooperative: cooperative);
                                    },
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              );

              final mapWidget = ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: viajesMostrados.isEmpty
                      ? Stack(
                          children: [
                            DashboardMap(
                              center: center,
                              markers: const [],
                            ),
                            Center(
                              child: Container(
                                margin: const EdgeInsets.all(24),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 24, vertical: 18),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.1),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.directions_bus_outlined,
                                        size: 48,
                                        color: Colors.grey.shade400),
                                    const SizedBox(height: 12),
                                    Text(
                                      'No hay buses en viaje activo',
                                      style: GoogleFonts.poppins(
                                        fontWeight: FontWeight.w600,
                                        fontSize: 15,
                                        color: Colors.grey.shade700,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Asigna una unidad a una ruta para iniciar un viaje',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.poppins(
                                          fontSize: 12,
                                          color: Colors.grey.shade500),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        )
                      : DashboardMap(
                          center: center,
                          markers: markers,
                        ),
                ),
              );

              if (isSmallOrMediumMobile) {
                return Column(
                  children: [
                    Expanded(flex: 6, child: mapWidget),
                    const SizedBox(height: 12),
                    Expanded(flex: 4, child: unitsListWidget),
                  ],
                );
              }

              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(flex: 3, child: unitsListWidget),
                  const SizedBox(width: 12),
                  Expanded(flex: 7, child: mapWidget),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildKpiRow(List<_KpiData> items) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: items[i].background,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(items[i].icon, size: 16, color: items[i].color),
                  ),
                  const SizedBox(width: 8),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        items[i].value,
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF1A1F2B),
                          height: 1.1,
                        ),
                      ),
                      Text(
                        items[i].label,
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAlertsRow(List<_AlertData> alerts, {required bool hasAlerts}) {
    if (!hasAlerts) {
      return Row(
        children: [
          Icon(Icons.verified_rounded, size: 15, color: Colors.green.shade600),
          const SizedBox(width: 6),
          Text(
            'Sin alertas operativas',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: Colors.green.shade700,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < alerts.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: alerts[i].background,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: alerts[i].color.withValues(alpha: 0.25),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(alerts[i].icon, size: 14, color: alerts[i].color),
                  const SizedBox(width: 5),
                  Text(
                    alerts[i].label,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: alerts[i].color,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _KpiData {
  final IconData icon;
  final String value;
  final String label;
  final Color color;
  final Color background;

  const _KpiData(this.icon, this.value, this.label, this.color,
      this.background);
}

class _AlertData {
  final IconData icon;
  final String label;
  final Color color;
  final Color background;

  const _AlertData(this.icon, this.label, this.color, this.background);
}

/// Widget reutilizable que muestra un mapa interactivo con marcadores.
/// Se encarga de renderizar el mapa usando Flutter Map y de mover la vista al centro indicado.
class DashboardMap extends StatefulWidget {
  final LatLng center;
  final List<Marker> markers;

  const DashboardMap({
    super.key,
    required this.center,
    required this.markers,
  });

  @override
  State<DashboardMap> createState() => _DashboardMapState();
}

/// Estado interno del mapa.
/// Mantiene el controlador del mapa y actualiza la vista cuando cambia el centro.
class _DashboardMapState extends State<DashboardMap> {
  late final MapController _mapController;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
  }

  /// Reacciona a cambios en el centro del mapa.
  /// Cuando la posición objetivo cambia, la vista se desplaza para mostrarla.
  @override
  void didUpdateWidget(covariant DashboardMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.center != widget.center && mounted) {
      _mapController.move(widget.center, _mapController.camera.zoom);
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: widget.center,
        initialZoom: 12.0,
        minZoom: 12.0,
        maxZoom: 20.0,
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.tesis.admin',
          tileProvider: NetworkTileProvider(),
          keepBuffer:
              3, // Mantiene en memoria los mosaicos de hasta 3 niveles de zoom/posición anteriores
          panBuffer:
              2, // Suaviza la carga de imágenes en las esquinas al arrastrar
        ),
        MarkerLayer(
          markers: widget.markers,
        ),
      ],
    );
  }
}
