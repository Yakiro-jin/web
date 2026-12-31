import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/cooperative.dart';
import '../models/route.dart';
import '../models/transport_unit.dart';
import '../models/driver.dart';
import '../models/viaje.dart';
import '../models/punto_control.dart';
import '../services/api_service.dart';

class DataProvider with ChangeNotifier {
  List<Cooperative> _cooperatives = [];
  List<TransportRoute> _routes = [];
  List<TransportUnit> _units = [];
  List<Driver> _drivers = [];
  List<Viaje> _viajes = [];
  List<Viaje> _viajesActivos = [];
  String? _currentCooperativeForViajes;
  List<PuntoControl> _puntosControl = [];
  bool _isLoading = false;
  Timer? _viajesPollingTimer;
  DateTime? _lastViajesUpdate;

  List<Cooperative> get cooperatives => _cooperatives;
  List<TransportRoute> get routes => _routes;
  List<TransportUnit> get units => _units;
  List<Driver> get drivers => _drivers;
  List<Viaje> get viajes => _viajes;
  List<Viaje> get viajesActivos => _viajesActivos;
  String? get currentCooperativeForViajes => _currentCooperativeForViajes;
  List<PuntoControl> get puntosControl => _puntosControl;
  bool get isLoading => _isLoading;
  /// Marca de tiempo local de la última respuesta exitosa del polling/API de
  /// viajes (GPS de unidades activas).
  DateTime? get lastViajesUpdate => _lastViajesUpdate;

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

    // 4. Load drivers (personas) from API
    await refreshDrivers();

    try {
      // Load route and driver assignments cache if any
      await _applyLocalUnitAssignments();
    } catch (e) {
      debugPrint('Error loading cached local data: $e');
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
          _lastViajesUpdate = DateTime.now();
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
      _lastViajesUpdate = DateTime.now();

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
      _lastViajesUpdate = DateTime.now();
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

  /// Recarga las personas (drivers) desde el API, recuperando la cooperativa
  /// asociada desde las asignaciones locales y la caché de SharedPreferences.
  Future<void> refreshDrivers() async {
    try {
      final apiPersonas = await ApiService.getPersonas();
      final prefs = await SharedPreferences.getInstance();

      final mappingsJson =
          prefs.getString('persona_cooperative_mappings') ?? '{}';
      final Map<String, dynamic> mappings = jsonDecode(mappingsJson);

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

        // Si no hay mapeo, usar la primera cooperativa como respaldo.
        if ((coopId == null || coopId.isEmpty) && _cooperatives.isNotEmpty) {
          coopId = _cooperatives.first.id;
        }

        if (coopId != null && coopId.isNotEmpty) {
          return driver.copyWith(cooperativeId: coopId);
        }
        return driver;
      }).toList();

      await _saveLocalCache();
      notifyListeners();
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
  }

  /// Asocia localmente una persona a una cooperativa (se guarda en caché).
  Future<void> setDriverCooperative(String driverId, String cooperativeId) async {
    if (driverId.trim().isEmpty || cooperativeId.trim().isEmpty) return;
    final index = _drivers.indexWhere((d) => d.id == driverId);
    if (index != -1 && _drivers[index].cooperativeId != cooperativeId) {
      _drivers[index] = _drivers[index].copyWith(cooperativeId: cooperativeId);
      await _saveLocalCache();
      notifyListeners();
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
    // Solo se consideran unidades activas: aquellas con un viaje en curso
    // (sin fecha_final) asociado a esta ruta.
    final targetRoute = routeId.trim().toLowerCase();
    final activePlatesForRoute = activeViajes
        .where((v) {
          final idRuta = v.idRuta.trim().toLowerCase();
          final rutaNumero = (v.rutaNumero ?? '').trim().toLowerCase();
          return idRuta == targetRoute || rutaNumero == targetRoute;
        })
        .map((v) => (v.idVehiculo.isNotEmpty
                ? v.idVehiculo
                : (v.vehiculoPlaca ?? ''))
            .trim()
            .toUpperCase())
        .where((plate) => plate.isNotEmpty)
        .toSet();

    return _units
        .where((u) => activePlatesForRoute.contains(u.plate.trim().toUpperCase()))
        .toList();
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

  /// Devuelve el viaje activo (sin fecha final) de una unidad por su placa.
  Viaje? getActiveViajeForUnit(String placa) {
    final viaje = getViajeByVehiculo(placa);
    if (viaje == null || viaje.fechaFinal != null) return null;
    return viaje;
  }

  /// Todos los viajes (activos y finalizados) asociados a una cooperativa,
  /// determinados por las placas de sus unidades o los IDs de sus rutas.
  List<Viaje> viajesForCooperative(String cooperativeId) {
    final plates = _units
        .where((u) => u.cooperativeId == cooperativeId)
        .map((u) => u.plate.trim().toUpperCase())
        .toSet();
    final routes = _routes
        .where((r) => r.cooperativeId == cooperativeId)
        .expand((r) => [r.id.trim().toUpperCase()])
        .toSet();

    final byId = <int, Viaje>{};
    for (final v in [..._viajes, ..._viajesActivos]) {
      byId[v.idViaje] = v;
    }

    return byId.values.where((v) {
      final plate = (v.vehiculoPlaca ?? v.idVehiculo).trim().toUpperCase();
      final route = (v.rutaNumero ?? v.idRuta).trim().toUpperCase();
      return plates.contains(plate) || routes.contains(route);
    }).toList();
  }

  /// Viajes activos (sin fecha final) de una cooperativa.
  List<Viaje> activeViajesForCooperative(String cooperativeId) {
    return viajesForCooperative(cooperativeId)
        .where((v) => v.fechaFinal == null)
        .toList();
  }

  /// Rutas que utilizan una parada determinada (por nombre o por ID de control).
  List<TransportRoute> getRoutesForParada(int paradaId, String nombre) {
    final targetName = nombre.trim().toLowerCase();
    return _routes.where((route) {
      if (targetName.isNotEmpty &&
          route.stops.any((s) => s.name.trim().toLowerCase() == targetName)) {
        return true;
      }
      if (route.stops.any((s) => s.id == paradaId)) return true;
      // Si la ruta no tiene stops cargados, usar la lista de IDs de paradas.
      if (route.stops.isEmpty && route.paradas.contains(paradaId)) return true;
      return false;
    }).toList();
  }

  String getCooperativeName(String cooperativeId) {
    for (final coop in _cooperatives) {
      if (coop.id == cooperativeId) return coop.name;
    }
    return cooperativeId;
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
