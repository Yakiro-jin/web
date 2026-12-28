import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cooperative.dart';
import '../models/route.dart';
import '../models/transport_unit.dart';
import '../models/driver.dart';
import '../models/system_user.dart';
import '../models/viaje.dart';
import '../models/punto_control.dart';
import '../services/api_service.dart';

class DataProvider with ChangeNotifier {
  List<Cooperative> _cooperatives = [];
  List<TransportRoute> _routes = [];
  List<TransportUnit> _units = [];
  List<Driver> _drivers = [];
  List<SystemUser> _systemUsers = [];
  List<Viaje> _viajes = [];
  List<Viaje> _viajesActivos = [];
  String? _currentCooperativeForViajes;
  List<PuntoControl> _puntosControl = [];
  bool _isLoading = false;
  Timer? _viajesPollingTimer;

  List<Cooperative> get cooperatives => _cooperatives;
  List<TransportRoute> get routes => _routes;
  List<TransportUnit> get units => _units;
  List<Driver> get drivers => _drivers;
  List<SystemUser> get systemUsers => _systemUsers;
  List<Viaje> get viajes => _viajes;
  List<Viaje> get viajesActivos => _viajesActivos;
  String? get currentCooperativeForViajes => _currentCooperativeForViajes;
  List<PuntoControl> get puntosControl => _puntosControl;
  bool get isLoading => _isLoading;

  DataProvider() {
    _loadData();
  }

  @override
  void dispose() {
    _viajesPollingTimer?.cancel();
    super.dispose();
  }

  // Load data from API and SharedPreferences (for drivers & assignments)
  Future<void> _loadData() async {
    _isLoading = true;
    notifyListeners();

    try {
      // 1. Load cooperatives from API
      _cooperatives = await ApiService.getCooperativas();
    } catch (e) {
      debugPrint('Error loading cooperatives from API: $e');
    }

    try {
      // 2. Load routes from API
      _routes = await ApiService.getRoutes();
    } catch (e) {
      debugPrint('Error loading routes from API: $e');
    }

    try {
      // 3. Load vehicles from API
      _units = await ApiService.getVehiculos();
    } catch (e) {
      debugPrint('Error loading vehicles from API: $e');
    }

    try {
      // 4. Load drivers (personas) from API
      final apiPersonas = await ApiService.getPersonas();
      final prefs = await SharedPreferences.getInstance();
      
      // Load mappings from SharedPreferences
      final mappingsJson = prefs.getString('persona_cooperative_mappings') ?? '{}';
      final Map<String, dynamic> mappings = jsonDecode(mappingsJson);

      // Load cached drivers to retrieve their cooperativeId
      final driversJson = prefs.getString('drivers') ?? '[]';
      final List<dynamic> localDriversList = jsonDecode(driversJson);
      final Map<String, String> localDriverCoops = {};
      for (final json in localDriversList) {
        try {
          final d = Driver.fromJson(json as Map<String, dynamic>);
          if (d.cooperativeId.isNotEmpty) {
            localDriverCoops[d.id] = d.cooperativeId;
          }
        } catch (_) {}
      }

      _drivers = apiPersonas.map((driver) {
        String? coopId = mappings[driver.id]?.toString();
        coopId ??= localDriverCoops[driver.id];

        // Fallback: If no cooperative mapping exists, default to the first cooperative
        if ((coopId == null || coopId.isEmpty) && _cooperatives.isNotEmpty) {
          coopId = _cooperatives.first.id;
        }

        if (coopId != null && coopId.isNotEmpty) {
          return driver.copyWith(cooperativeId: coopId);
        }
        return driver;
      }).toList();

      // Proactively sync mappings back to SharedPreferences cache
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error loading drivers from API: $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        final driversJson = prefs.getString('drivers') ?? '[]';
        final driversList = jsonDecode(driversJson) as List;
        _drivers = driversList
            .map((json) => Driver.fromJson(json as Map<String, dynamic>))
            .toList();
      } catch (err) {
        debugPrint('Error loading cached local drivers: $err');
      }
    }

    try {
      // Load route and driver assignments cache if any
      await _applyLocalUnitAssignments();
    } catch (e) {
      debugPrint('Error loading cached local data: $e');
    }

    try {
      // 5. Load and enrich system users from API
      await refreshUsuarios();
    } catch (e) {
      debugPrint('Error loading system users from API: $e');
      // Fallback to cached data
      try {
        final prefs = await SharedPreferences.getInstance();
        final usersJson = prefs.getString('system_users') ?? '[]';
        final List<dynamic> usersList = jsonDecode(usersJson);
        _systemUsers = usersList.map((json) => SystemUser.fromJson(json as Map<String, dynamic>)).toList();
      } catch (err) {
        debugPrint('Error loading cached system users: $err');
      }
    }

    try {
      // 5. Cargar viajes desde API
      if (_cooperatives.isNotEmpty) {
        final firstCoop = _cooperatives.first;
        final coopParam =
            firstCoop.name.isNotEmpty ? firstCoop.name : firstCoop.id;
        _currentCooperativeForViajes = coopParam;
        try {
          _viajesActivos =
              await ApiService.getViajesActivosPorCooperativa(coopParam);
        } catch (e) {
          debugPrint(
              'Error loading viajes activos por cooperativa $coopParam: $e');
        }
      }
      await _fetchViajesFromApi();
    } catch (e) {
      debugPrint('Error loading viajes from API: $e');
      _viajes = [];
    }

    try {
      // 6. Cargar puntos de control / paradas desde API
      _puntosControl = await ApiService.getPuntosControl();
    } catch (e) {
      debugPrint('Error loading puntos de control from API: $e');
      _puntosControl = [];
    }

    // Resolver paradas asociadas a las rutas desde el endpoint dedicado
    await _fetchRouteParadas();

    _isLoading = false;
    notifyListeners();
  }

  /// Obtiene las paradas de cada ruta usando GET /rutas/destino/paradas/:numero_ruta
  /// y actualiza cada ruta con sus stops, paradas IDs y total_paradas.
  Future<void> _fetchRouteParadas() async {
    for (int i = 0; i < _routes.length; i++) {
      try {
        final data = await ApiService.getRouteParadas(_routes[i].id);
        final List<dynamic> rawParadas = data['paradas'] ?? [];

        final List<RouteStop> stops = [];
        final List<int> paradaIds = [];

        for (final p in rawParadas) {
          final map = p as Map<String, dynamic>;
          final double lat = (map['latitud'] ?? map['lactitud'] ?? 0).toDouble();
          final double lng = (map['longitud'] ?? 0).toDouble();
          final String nombre = (map['nombre'] ?? '') as String;
          final String ubicacion = (map['ubicacion'] ?? '') as String;
          final int orden = (map['orden'] as num?)?.toInt() ?? 0;

          stops.add(RouteStop(
            id: orden,
            name: nombre,
            latitude: lat,
            longitude: lng,
            location: ubicacion,
          ));

          paradaIds.add(orden);
        }

        _routes[i] = _routes[i].copyWith(
          stops: stops,
          paradas: paradaIds,
          origin: stops.isNotEmpty ? stops.first.name : _routes[i].origin,
          destination: stops.length > 1 ? stops.last.name : _routes[i].destination,
        );
      } catch (e) {
        debugPrint('Error fetching paradas for route ${_routes[i].id}: $e');
      }
    }
  }

  void _resolveRouteStops() {
    if (_puntosControl.isEmpty) return;
    final puntoMap = {for (var p in _puntosControl) p.id: p};

    for (int i = 0; i < _routes.length; i++) {
      final r = _routes[i];
      if (r.stops.isEmpty && r.paradas.isNotEmpty) {
        final List<RouteStop> resolvedStops = [];
        for (final paradaId in r.paradas) {
          final p = puntoMap[paradaId];
          if (p != null) {
            resolvedStops.add(RouteStop(
              id: p.id,
              name: p.nombre,
              latitude: p.lactitud,
              longitude: p.longitud,
              description: p.descripcion,
              location: p.ubicacion,
            ));
          }
        }
        if (resolvedStops.isNotEmpty) {
          _routes[i] = r.copyWith(
            stops: resolvedStops,
            origin: resolvedStops.first.name,
            destination: resolvedStops.length > 1 ? resolvedStops.last.name : r.destination,
          );
        }
      }
    }
  }

  /// Inicia el polling de viajes cada 10 segundos (para cuando se está viendo el Dashboard).
  /// Si se pasa [cooperativa], consulta /viajes/Obtener-viajes-activos/:cooperativa.
  void startViajesPolling([String? cooperativa]) {
    _viajesPollingTimer?.cancel();
    if (cooperativa != null && cooperativa.isNotEmpty) {
      _currentCooperativeForViajes = cooperativa;
      fetchViajesActivosPorCooperativa(cooperativa);
      _viajesPollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        if (_currentCooperativeForViajes != null) {
          fetchViajesActivosPorCooperativa(_currentCooperativeForViajes!);
        }
      });
    } else {
      _fetchViajesFromApi();
      _viajesPollingTimer = Timer.periodic(const Duration(seconds: 10), (_) {
        _fetchViajesFromApi();
      });
    }
  }

  /// Detiene el polling de viajes (cuando se sale del Dashboard o de la pantalla).
  void stopViajesPolling() {
    _viajesPollingTimer?.cancel();
    _viajesPollingTimer = null;
  }

  /// Obtiene los viajes activos para una cooperativa específica usando /viajes/Obtener-viajes-activos/:cooperativa
  Future<void> fetchViajesActivosPorCooperativa(String cooperativa) async {
    if (cooperativa.trim().isEmpty) return;
    _currentCooperativeForViajes = cooperativa;
    try {
      final activos =
          await ApiService.getViajesActivosPorCooperativa(cooperativa);
      _viajesActivos = activos;

      // Sincronizar también con _viajes (actualizando o agregando los viajes activos)
      final updatedViajes = List<Viaje>.from(_viajes);
      for (final activo in activos) {
        final idx = updatedViajes.indexWhere((v) => v.idViaje == activo.idViaje);
        if (idx != -1) {
          updatedViajes[idx] = activo;
        } else {
          updatedViajes.add(activo);
        }
      }
      _viajes = updatedViajes;
      notifyListeners();
    } catch (e) {
      debugPrint(
          'Error fetching viajes activos para cooperativa $cooperativa: $e');
    }
  }

  /// Carga los viajes desde el API (lista básica + detalle en paralelo).
  /// NO persiste nada en SharedPreferences.
  Future<void> _fetchViajesFromApi() async {
    try {
      final basicViajes = await ApiService.getViajes();
      final detailedViajes = await Future.wait(
        basicViajes.map((v) async {
          try {
            return await ApiService.getViajeById(v.idViaje);
          } catch (e) {
            debugPrint('Error loading detail viaje ${v.idViaje}: $e');
            return v;
          }
        }),
      );
      _viajes = detailedViajes;
      notifyListeners();
    } catch (e) {
      debugPrint('Error fetching viajes from API: $e');
    }
  }

  /// Aplica las asignaciones locales guardadas (conductor/ruta) a las unidades
  /// actualmente cargadas en memoria.
  Future<void> _applyLocalUnitAssignments() async {
    final prefs = await SharedPreferences.getInstance();
    final assignmentsJson = prefs.getString('unit_assignments') ?? '{}';
    final Map<String, dynamic> assignments = jsonDecode(assignmentsJson);

    for (int i = 0; i < _units.length; i++) {
      final placa = _units[i].plate;
      if (assignments.containsKey(placa)) {
        final data = assignments[placa] as Map<String, dynamic>;
        _units[i] = _units[i].copyWith(
          driverId: data['driverId'] as String?,
          routeId: data['routeId'] as String?,
        );
      }
    }
  }

  // --- REFRESH HELPERS ---

  /// Recarga las rutas desde el API junto con sus paradas asociadas.
  Future<void> refreshRoutes() async {
    try {
      _routes = await ApiService.getRoutes();
      await _fetchRouteParadas();
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing routes: $e');
      rethrow;
    }
  }

  /// Recarga las unidades de transporte desde el API, conservando las
  /// asignaciones locales de conductor y ruta.
  Future<void> refreshUnits() async {
    try {
      _units = await ApiService.getVehiculos();
      await _applyLocalUnitAssignments();
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing units: $e');
      rethrow;
    }
  }

  // Save local assignments & drivers cache
  Future<void> _saveLocalCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();

      await prefs.setString(
        'drivers',
        jsonEncode(_drivers.map((d) => d.toJson()).toList()),
      );

      await prefs.setString(
        'system_users',
        jsonEncode(_systemUsers.map((u) => u.toJson()).toList()),
      );

      final Map<String, String> mappings = {};
      for (final driver in _drivers) {
        if (driver.cooperativeId.isNotEmpty) {
          mappings[driver.id] = driver.cooperativeId;
        }
      }
      await prefs.setString('persona_cooperative_mappings', jsonEncode(mappings));

      final Map<String, dynamic> assignments = {};
      for (final unit in _units) {
        assignments[unit.plate] = {
          'driverId': unit.driverId,
          'routeId': unit.routeId,
        };
      }
      await prefs.setString('unit_assignments', jsonEncode(assignments));
    } catch (e) {
      debugPrint('Error saving local cache: $e');
    }
  }

  // --- Cooperative CRUD ---

  Future<void> addCooperative({
    required String id,
    required String name,
    required String description,
    required String location,
    required String schedule,
  }) async {
    final cooperative = Cooperative(
      id: id,
      name: name,
      description: description,
      location: location,
      schedule: schedule,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final created = await ApiService.createCooperativa(cooperative);
      _cooperatives.add(created);
    } catch (e) {
      debugPrint('Error creating cooperative: $e');
      // local fallback if offline/failed
      _cooperatives.add(cooperative);
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> updateCooperative({
    required String id,
    required String name,
    required String description,
    required String location,
    required String schedule,
  }) async {
    final cooperative = Cooperative(
      id: id,
      name: name,
      description: description,
      location: location,
      schedule: schedule,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await ApiService.updateCooperativa(cooperative);
      final index = _cooperatives.indexWhere((c) => c.id == id);
      if (index != -1) {
        _cooperatives[index] = updated;
      }
    } catch (e) {
      debugPrint('Error updating cooperative: $e');
      // local fallback update
      final index = _cooperatives.indexWhere((c) => c.id == id);
      if (index != -1) {
        _cooperatives[index] = cooperative;
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> deleteCooperative(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      await ApiService.deleteCooperativa(id);
      _cooperatives.removeWhere((c) => c.id == id);
      _routes.removeWhere((r) => r.cooperativeId == id);
      _units.removeWhere((u) => u.cooperativeId == id);
      _drivers.removeWhere((d) => d.cooperativeId == id);
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error deleting cooperative: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  // --- Route CRUD ---

  Future<void> addRoute({
    required String id,
    required String name,
    required String description,
    required int fare,
    required String cooperativeId,
    int? originId,
    int? destinationId,
    List<int> paradas = const [],
    List<RouteStop> stops = const [],
  }) async {
    final route = TransportRoute(
      id: id,
      name: name,
      description: description,
      fare: fare,
      origin: stops.isNotEmpty ? stops.first.name : 'Parada',
      destination: stops.length > 1 ? stops.last.name : '',
      originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
      destinationId: destinationId,
      cooperativeId: cooperativeId,
      paradas: paradas,
      stops: stops,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final created = await ApiService.createRoute(route);
      // Traer paradas desde endpoint para tener datos completos y consistentes
      try {
        final data = await ApiService.getRouteParadas(created.id);
        final List<dynamic> rawParadas = data['paradas'] ?? [];
        final List<RouteStop> fetchedStops = [];
        final List<int> fetchedParadaIds = [];

        for (final p in rawParadas) {
          final map = p as Map<String, dynamic>;
          final double lat = (map['latitud'] ?? map['lactitud'] ?? 0).toDouble();
          final double lng = (map['longitud'] ?? 0).toDouble();
          final String nombre = (map['nombre'] ?? '') as String;
          final String ubicacion = (map['ubicacion'] ?? '') as String;
          final int orden = (map['orden'] as num?)?.toInt() ?? 0;

          fetchedStops.add(RouteStop(
            id: orden,
            name: nombre,
            latitude: lat,
            longitude: lng,
            location: ubicacion,
          ));
          fetchedParadaIds.add(orden);
        }

        _routes.add(created.copyWith(
          stops: fetchedStops.isNotEmpty ? fetchedStops : stops,
          paradas: fetchedParadaIds.isNotEmpty ? fetchedParadaIds : paradas,
          originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
          origin: fetchedStops.isNotEmpty ? fetchedStops.first.name : route.origin,
          destination: fetchedStops.length > 1 ? fetchedStops.last.name : route.destination,
        ));
      } catch (_) {
        _routes.add(created.copyWith(
          stops: stops,
          paradas: paradas,
          originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
        ));
      }
    } catch (e) {
      debugPrint('Error creating route: $e');
      _routes.add(route);
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> updateRoute({
    required String id,
    required String name,
    required String description,
    required int fare,
    required String cooperativeId,
    int? originId,
    int? destinationId,
    List<int> paradas = const [],
    List<RouteStop> stops = const [],
  }) async {
    final route = TransportRoute(
      id: id,
      name: name,
      description: description,
      fare: fare,
      origin: stops.isNotEmpty ? stops.first.name : 'Parada',
      destination: stops.length > 1 ? stops.last.name : '',
      originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
      destinationId: destinationId,
      cooperativeId: cooperativeId,
      paradas: paradas,
      stops: stops,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await ApiService.updateRoute(route);
      TransportRoute routeToStore = updated.copyWith(
        stops: stops,
        paradas: paradas,
        originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
      );

      try {
        final data = await ApiService.getRouteParadas(updated.id);
        final List<dynamic> rawParadas = data['paradas'] ?? [];
        final List<RouteStop> fetchedStops = [];
        final List<int> fetchedParadaIds = [];

        for (final p in rawParadas) {
          final map = p as Map<String, dynamic>;
          final double lat = (map['latitud'] ?? map['lactitud'] ?? 0).toDouble();
          final double lng = (map['longitud'] ?? 0).toDouble();
          final String nombre = (map['nombre'] ?? '') as String;
          final String ubicacion = (map['ubicacion'] ?? '') as String;
          final int orden = (map['orden'] as num?)?.toInt() ?? 0;

          fetchedStops.add(RouteStop(
            id: orden,
            name: nombre,
            latitude: lat,
            longitude: lng,
            location: ubicacion,
          ));
          fetchedParadaIds.add(orden);
        }

        if (fetchedStops.isNotEmpty) {
          routeToStore = updated.copyWith(
            stops: fetchedStops,
            paradas: fetchedParadaIds,
            originId: paradas.isNotEmpty ? paradas.first : (originId ?? 0),
            origin: fetchedStops.first.name,
            destination: fetchedStops.length > 1 ? fetchedStops.last.name : route.destination,
          );
        }
      } catch (_) {}

      final index = _routes.indexWhere((r) => r.id == id);
      if (index != -1) {
        _routes[index] = routeToStore;
      }
    } catch (e) {
      debugPrint('Error updating route: $e');
      final index = _routes.indexWhere((r) => r.id == id);
      if (index != -1) {
        _routes[index] = route;
      }
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> deleteRoute(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      await ApiService.deleteRoute(id);
      _routes.removeWhere((r) => r.id == id);
      for (int i = 0; i < _units.length; i++) {
        if (_units[i].routeId == id) {
          _units[i] = _units[i].copyWith(routeId: null);
        }
      }
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error deleting route: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  List<TransportRoute> getRoutesByCooperative(String cooperativeId) {
    return _routes.where((r) => r.cooperativeId == cooperativeId).toList();
  }

  // --- Driver CRUD ---

  Future<void> addDriver({
    required String id,
    required String name,
    required String lastName,
    required String email,
    required String phone,
    required int age,
    required String cooperativeId,
  }) async {
    final driver = Driver(
      id: id,
      name: name,
      lastName: lastName,
      email: email,
      phone: phone,
      age: age,
      cooperativeId: cooperativeId,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final created = await ApiService.registerPersona(driver);
      final finalDriver = created.copyWith(
        id: created.id.isNotEmpty ? created.id : id,
        cooperativeId: cooperativeId,
      );
      _drivers.add(finalDriver);
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error registering driver/persona: $e');
      _drivers.add(driver);
      await _saveLocalCache();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> updateDriver({
    required String id,
    required String name,
    required String lastName,
    required String email,
    required String phone,
    required int age,
    required String cooperativeId,
  }) async {
    final driver = Driver(
      id: id,
      name: name,
      lastName: lastName,
      email: email,
      phone: phone,
      age: age,
      cooperativeId: cooperativeId,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await ApiService.updatePersona(driver);
      final finalDriver = updated.copyWith(
        id: updated.id.isNotEmpty ? updated.id : id,
        cooperativeId: cooperativeId,
      );
      final index = _drivers.indexWhere((d) => d.id == id);
      if (index != -1) {
        _drivers[index] = finalDriver;
      }
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error updating driver/persona: $e');
      final index = _drivers.indexWhere((d) => d.id == id);
      if (index != -1) {
        _drivers[index] = driver;
      }
      await _saveLocalCache();
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<void> deleteDriver(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      await ApiService.deletePersona(id);
      _drivers.removeWhere((d) => d.id == id);
      for (int i = 0; i < _units.length; i++) {
        if (_units[i].driverId == id) {
          _units[i] = _units[i].copyWith(driverId: null);
        }
      }
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error deleting driver/persona: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  List<Driver> getDriversByCooperative(String cooperativeId) {
    return _drivers.where((d) => d.cooperativeId == cooperativeId).toList();
  }

  // --- Transport Unit CRUD ---

  Future<void> addTransportUnit({
    required String plate,
    required String model,
    required String color,
    required String yearOfManufacture,
    required String cooperativeId,
  }) async {
    final unit = TransportUnit(
      id: plate,
      plate: plate,
      model: model,
      color: color,
      yearOfManufacture: yearOfManufacture,
      cooperativeId: cooperativeId,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final created = await ApiService.registerVehiculo(unit);
      _units.add(created.cooperativeId.isEmpty
          ? created.copyWith(cooperativeId: cooperativeId)
          : created);
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error registering vehicle: $e');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> updateTransportUnit({
    required String id,
    required String model,
    required String color,
    required String yearOfManufacture,
    required String cooperativeId,
    String? routeId,
    String? driverId,
  }) async {
    final existingIndex = _units.indexWhere((u) => u.id == id);
    final existing = existingIndex != -1 ? _units[existingIndex] : null;

    final unit = TransportUnit(
      id: id,
      plate: id,
      model: model,
      color: color,
      yearOfManufacture: yearOfManufacture,
      cooperativeId: cooperativeId,
      driverId: driverId ?? existing?.driverId,
      routeId: routeId ?? existing?.routeId,
      createdAt: DateTime.now(),
    );

    _isLoading = true;
    notifyListeners();

    try {
      final updated = await ApiService.updateVehiculo(unit);
      if (existingIndex != -1) {
        _units[existingIndex] = updated.copyWith(
          driverId: driverId ?? existing?.driverId,
          routeId: routeId ?? existing?.routeId,
        );
      }
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error updating vehicle: $e');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> assignDriverToUnit(String unitId, String? driverId) async {
    final index = _units.indexWhere((u) => u.id == unitId);
    if (index != -1) {
      _units[index] = driverId == null || driverId.isEmpty
          ? _units[index].copyWith(clearDriverId: true)
          : _units[index].copyWith(driverId: driverId);
      await _saveLocalCache();
      notifyListeners();
    }
  }

  Future<void> assignRouteToUnit(String unitId, String? routeId) async {
    final index = _units.indexWhere((u) => u.id == unitId);
    if (index != -1) {
      _units[index] = routeId == null || routeId.isEmpty
          ? _units[index].copyWith(clearRouteId: true)
          : _units[index].copyWith(routeId: routeId);
      await _saveLocalCache();
      notifyListeners();
    }
  }

  /// Desasigna la ruta de una unidad (pone routeId a null).
  Future<void> unassignRouteFromUnit(String unitId) async {
    final index = _units.indexWhere((u) => u.id == unitId);
    if (index != -1) {
      _units[index] = _units[index].copyWith(clearRouteId: true);
      await _saveLocalCache();
      notifyListeners();
    }
  }

  Future<void> deleteTransportUnit(String id) async {
    _isLoading = true;
    notifyListeners();

    try {
      await ApiService.deleteVehiculo(id);
      // Verificar contra el servidor que la unidad realmente se eliminó, ya
      // que algunos backends responden 200 sin borrar el registro.
      await refreshUnits();
      final stillExists = _units.any(
        (u) =>
            u.id == id ||
            u.plate.trim().toUpperCase() == id.trim().toUpperCase(),
      );
      if (stillExists) {
        throw Exception(
          'El servidor respondió correctamente pero la unidad sigue registrada.',
        );
      }
      await _saveLocalCache();
    } catch (e) {
      debugPrint('Error deleting vehicle: $e');
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  List<TransportUnit> getUnitsByRoute(String routeId) {
    // Obtener las placas de los vehículos que tienen un viaje activo para esta ruta
    final activePlatesForRoute = _viajes
        .where((v) => v.idRuta == routeId || v.rutaNumero == routeId)
        .map((v) => v.idVehiculo.isNotEmpty ? v.idVehiculo : (v.vehiculoPlaca ?? ''))
        .toSet();

    return _units.where((u) => activePlatesForRoute.contains(u.plate)).toList();
  }

  List<TransportUnit> getUnitsByCooperative(String cooperativeId) {
    return _units.where((u) => u.cooperativeId == cooperativeId).toList();
  }

  int getTotalRoutes() => _routes.length;
  int getTotalUnits() => _units.length;

  int getRouteCountForCooperative(String cooperativeId) {
    return _routes.where((r) => r.cooperativeId == cooperativeId).length;
  }

  int getUnitCountForRoute(String routeId) {
    return getUnitsByRoute(routeId).length;
  }

  // --- System User CRUD ---

  Future<void> addSystemUser(SystemUser user) async {
    try {
      await ApiService.createUsuario(user);
      await refreshUsuarios();
    } catch (e) {
      debugPrint('Error creating system user: $e');
      rethrow;
    }
  }

  Future<void> updateSystemUser(SystemUser user) async {
    try {
      await ApiService.updateUsuario(user);
      await refreshUsuarios();
    } catch (e) {
      debugPrint('Error updating system user: $e');
      rethrow;
    }
  }

  Future<void> deleteSystemUser(String id) async {
    try {
      final user = _systemUsers.firstWhere((u) => u.id == id);
      await ApiService.deleteUsuario(user.username);
      await refreshUsuarios();
    } catch (e) {
      debugPrint('Error deleting system user: $e');
      rethrow;
    }
  }

  /// Devuelve únicamente los usuarios del sistema que pertenecen a la
  /// cooperativa indicada (por RIF o nombre). Si el usuario no trae
  /// cooperativa asignada, se usa la cooperativa de su persona (driver).
  List<SystemUser> getSystemUsersByCooperative(
    String cooperativeId, {
    String? cooperativeName,
  }) {
    final targetId = cooperativeId.trim().toLowerCase();
    final targetName = (cooperativeName ?? '').trim().toLowerCase();

    bool matchesCoop(String value) {
      final v = value.trim().toLowerCase();
      if (v.isEmpty) return false;
      return v == targetId || (targetName.isNotEmpty && v == targetName);
    }

    return _systemUsers.where((u) {
      if (u.cooperativaId.trim().isNotEmpty) {
        return matchesCoop(u.cooperativaId);
      }
      // Si el API no devolvió la cooperativa, usar la de su persona asociada.
      if (u.cedula.isNotEmpty) {
        final matchingDrivers =
            _drivers.where((d) => d.id == u.cedula).toList();
        if (matchingDrivers.isNotEmpty) {
          return matchesCoop(matchingDrivers.first.cooperativeId);
        }
      }
      return false;
    }).toList();
  }

  Future<void> refreshUsuarios([String? cooperativa]) async {
    try {
      List<SystemUser> baseUsers = [];
      if (cooperativa != null && cooperativa.isNotEmpty) {
        try {
          final fetched =
              await ApiService.getUsuariosPorCooperativa(cooperativa);
          final matchingCoops = _cooperatives.where((c) =>
              c.id.toLowerCase() == cooperativa.toLowerCase() ||
              c.name.toLowerCase() == cooperativa.toLowerCase());
          final fallbackCoopId =
              matchingCoops.isNotEmpty ? matchingCoops.first.id : '';
          baseUsers = fetched.map((u) {
            if (u.cooperativaId.isEmpty && fallbackCoopId.isNotEmpty) {
              return u.copyWith(cooperativaId: fallbackCoopId);
            }
            return u;
          }).toList();
        } catch (e) {
          debugPrint('Error getting usuarios por cooperativa $cooperativa: $e');
        }
      } else {
        // Fetch for all cooperatives using their name
        for (final coop in _cooperatives) {
          try {
            final coopUsers =
                await ApiService.getUsuariosPorCooperativa(coop.name);
            // Si el API no incluye la cooperativa, asociarla a la que se consultó
            baseUsers.addAll(coopUsers.map((u) => u.cooperativaId.isEmpty
                ? u.copyWith(cooperativaId: coop.id)
                : u));
          } catch (e) {
            debugPrint('Error getting usuarios for ${coop.name}: $e');
          }
        }
      }
      
      // Deduplicate base users by username
      final Map<String, SystemUser> uniqueBaseUsers = {};
      for (final u in baseUsers) {
        uniqueBaseUsers[u.username] = u;
      }
      baseUsers = uniqueBaseUsers.values.toList();
      
      final List<SystemUser> enriched = [];

      final prefs = await SharedPreferences.getInstance();
      final usersJson = prefs.getString('system_users') ?? '[]';
      final List<dynamic> localUsersList = jsonDecode(usersJson);
      final Map<String, SystemUser> localUsersMap = {};
      for (final json in localUsersList) {
        try {
          final u = SystemUser.fromJson(json as Map<String, dynamic>);
          localUsersMap[u.username] = u;
        } catch (_) {}
      }

      for (final u in baseUsers) {
        SystemUser currentUser = u;
        if (u.username.isNotEmpty) {
          try {
            final detailed = await ApiService.getUsuarioByUsername(u.username);
            if (detailed != null) {
              currentUser = detailed.copyWith(
                cedula: detailed.cedula.isNotEmpty ? detailed.cedula : u.cedula,
                cooperativaId: detailed.cooperativaId.isNotEmpty ? detailed.cooperativaId : u.cooperativaId,
                nombre: detailed.nombre.isNotEmpty ? detailed.nombre : u.nombre,
                apellido: detailed.apellido.isNotEmpty ? detailed.apellido : u.apellido,
                correo: detailed.correo.isNotEmpty ? detailed.correo : u.correo,
                rol: detailed.rol.isNotEmpty ? detailed.rol : u.rol,
              );
            }
          } catch (e) {
            debugPrint('Error fetching username detail for ${u.username}: $e');
          }
        }

        // Recuperar cedula y cooperativaId de caché local si el API no los devolvió
        if (currentUser.cedula.isEmpty || currentUser.cooperativaId.isEmpty) {
          final local = localUsersMap[currentUser.username];
          if (local != null) {
            currentUser = currentUser.copyWith(
              cedula: currentUser.cedula.isNotEmpty ? currentUser.cedula : local.cedula,
              cooperativaId: currentUser.cooperativaId.isNotEmpty ? currentUser.cooperativaId : local.cooperativaId,
              nombre: currentUser.nombre.isNotEmpty ? currentUser.nombre : local.nombre,
              apellido: currentUser.apellido.isNotEmpty ? currentUser.apellido : local.apellido,
              correo: currentUser.correo.isNotEmpty ? currentUser.correo : local.correo,
            );
          }
        }

        // Si tenemos cédula, cruzar con la lista de _drivers para datos actualizados y cooperativa
        if (currentUser.cedula.isNotEmpty) {
          final matchingDriver = _drivers.where((d) => d.id == currentUser.cedula).toList();
          if (matchingDriver.isNotEmpty) {
            final driver = matchingDriver.first;
            currentUser = currentUser.copyWith(
              nombre: currentUser.nombre.isNotEmpty ? currentUser.nombre : driver.name,
              apellido: currentUser.apellido.isNotEmpty ? currentUser.apellido : driver.lastName,
              correo: currentUser.correo.isNotEmpty ? currentUser.correo : driver.email,
              cooperativaId: currentUser.cooperativaId.isNotEmpty ? currentUser.cooperativaId : driver.cooperativeId,
            );
          }
        }

        enriched.add(currentUser);
      }

      _systemUsers = enriched;
      await _saveLocalCache();
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing usuarios: $e');
    }
  }

  Future<SystemUser?> fetchUsuarioByUsername(String username) async {
    return await ApiService.getUsuarioByUsername(username);
  }


  // --- VIAJES CRUD ---

  /// Crea un viaje en el API. Después recarga la lista de viajes desde la BD.
  Future<Viaje?> createViaje({
    required DateTime fechaInicio,
    DateTime? fechaFinal,
    required double lactitud,
    required double longitud,
    required String idVehiculo,
    required String idRuta,
    required String username,
    int? incidenciaId,
  }) async {
    try {
      final viaje = await ApiService.createViaje(
        fechaInicio: fechaInicio,
        fechaFinal: fechaFinal,
        lactitud: lactitud,
        longitud: longitud,
        username: username,
        idVehiculo: idVehiculo,
        idRuta: idRuta,
        incidenciaId: incidenciaId,
      );
      // Recargar desde la BD para tener el estado real
      await _fetchViajesFromApi();
      if (_currentCooperativeForViajes != null) {
        await fetchViajesActivosPorCooperativa(_currentCooperativeForViajes!);
      }
      return viaje;
    } catch (e) {
      debugPrint('Error creating viaje: $e');
      return null;
    }
  }

  /// Elimina un viaje por ID y recarga desde la BD. Propaga errores.
  Future<void> deleteViaje(int id) async {
    try {
      await ApiService.deleteViaje(id);
      await _fetchViajesFromApi();
      if (_currentCooperativeForViajes != null) {
        await fetchViajesActivosPorCooperativa(_currentCooperativeForViajes!);
      }
    } catch (e) {
      debugPrint('Error deleting viaje: $e');
      rethrow;
    }
  }

  /// Actualiza un viaje por ID y recarga desde la BD. Propaga errores.
  Future<void> updateViaje(int id, {
    DateTime? fechaInicio,
    DateTime? fechaFinal,
    double? lactitud,
    double? longitud,
    int? idUser,
    String? idVehiculo,
    String? idRuta,
    int? incidenciaId,
  }) async {
    try {
      await ApiService.updateViaje(
        id,
        fechaInicio: fechaInicio,
        fechaFinal: fechaFinal,
        lactitud: lactitud,
        longitud: longitud,
        idUser: idUser,
        idVehiculo: idVehiculo,
        idRuta: idRuta,
        incidenciaId: incidenciaId,
      );
      await _fetchViajesFromApi();
      if (_currentCooperativeForViajes != null) {
        await fetchViajesActivosPorCooperativa(_currentCooperativeForViajes!);
      }
    } catch (e) {
      debugPrint('Error updating viaje: $e');
      rethrow;
    }
  }

  /// Recarga manual de viajes (delega al fetcher interno).
  Future<void> refreshViajes([String? cooperativa]) async {
    final coop = cooperativa ?? _currentCooperativeForViajes;
    if (coop != null && coop.isNotEmpty) {
      await fetchViajesActivosPorCooperativa(coop);
    }
    await _fetchViajesFromApi();
  }

  /// Devuelve los viajes activos directamente de la memoria (ya sincronizados con la BD).
  List<Viaje> getViajesActivos() {
    if (_viajesActivos.isNotEmpty) {
      return List.unmodifiable(_viajesActivos);
    }
    return List.unmodifiable(
        _viajes.where((v) => v.fechaFinal == null).toList());
  }

  /// Viajes actualmente en curso (sin fecha final), combinando la lista
  /// general y la lista de viajes activos sincronizada con el API.
  List<Viaje> get activeViajes {
    final byId = <int, Viaje>{};
    for (final viaje in [..._viajes, ..._viajesActivos]) {
      if (viaje.fechaFinal == null) {
        byId[viaje.idViaje] = viaje;
      }
    }
    return byId.values.toList();
  }

  /// Devuelve el viaje activo de un vehículo por su placa, si existe.
  Viaje? getViajeByVehiculo(String placa) {
    try {
      final upperPlaca = placa.trim().toUpperCase();
      bool matches(Viaje v) =>
          v.idVehiculo.trim().toUpperCase() == upperPlaca ||
          (v.vehiculoPlaca != null &&
              v.vehiculoPlaca!.trim().toUpperCase() == upperPlaca);

      final activos = activeViajes.where(matches).toList();
      if (activos.isNotEmpty) return activos.first;

      return _viajes.firstWhere(matches);
    } catch (_) {
      return null;
    }
  }

  // --- PUNTOS DE CONTROL / PARADAS CRUD ---

  /// Recarga puntos de control desde el API
  Future<void> refreshPuntosControl() async {
    try {
      _puntosControl = await ApiService.getPuntosControl();
      _resolveRouteStops();
      notifyListeners();
    } catch (e) {
      debugPrint('Error refreshing puntos de control: $e');
    }
  }

  /// Crea un nuevo punto de control / parada
  Future<PuntoControl> addPuntoControl({
    required String nombre,
    required String descripcion,
    required String ubicacion,
    required double lactitud,
    required double longitud,
  }) async {
    try {
      final punto = await ApiService.createPuntoControl(
        nombre: nombre,
        descripcion: descripcion,
        ubicacion: ubicacion,
        lactitud: lactitud,
        longitud: longitud,
      );
      await refreshPuntosControl();
      return punto;
    } catch (e) {
      debugPrint('Error adding punto de control: $e');
      rethrow;
    }
  }

  /// Elimina un punto de control / parada por su nombre
  Future<void> deletePuntoControl(String nombre) async {
    try {
      await ApiService.deletePuntoControl(nombre);
      await refreshPuntosControl();
    } catch (e) {
      debugPrint('Error deleting punto de control: $e');
      rethrow;
    }
  }
}
