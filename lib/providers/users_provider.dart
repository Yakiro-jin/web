import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/cooperative.dart';
import '../models/driver.dart';
import '../models/licencia.dart';
import '../models/system_user.dart';
import '../services/api_service.dart';

/// Provider dedicado a la gestión de usuarios del sistema.
///
/// Encapsula las consultas (por cooperativa + detalle por username), el
/// enriquecimiento con datos locales y las operaciones de alta, edición y
/// eliminación. Respeta los endpoints y payloads actuales del backend.
class UsersProvider with ChangeNotifier {
  static const String _cacheKey = 'system_users';
  static const String _licenciasCacheKey = 'licencias_cache';

  /// Roles conocidos por username para aquellos casos en los que el backend no
  /// los devuelve en los endpoints de consulta. Las claves se comparan en
  /// minúsculas. Puede ampliarse sin tocar el backend.
  static const Map<String, String> _roleFallbacks = <String, String>{};

  List<SystemUser> _users = [];
  List<Cooperative> _cooperatives = [];
  List<Driver> _drivers = [];
  List<Licencia> _licencias = [];

  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _error;
  Future<void>? _refreshFuture;

  List<SystemUser> get users => List.unmodifiable(_users);
  List<Licencia> get licencias => List.unmodifiable(_licencias);
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String? get error => _error;

  /// Licencia asociada a un username (comparación sin distinguir mayúsculas).
  Licencia? licenciaForUser(SystemUser user) {
    final target = user.username.trim().toLowerCase();
    if (target.isEmpty) return null;
    for (final licencia in _licencias) {
      if (licencia.username.trim().toLowerCase() == target) return licencia;
    }
    return null;
  }

  /// Recarga solo el listado de licencias (útil tras crear/editar un
  /// conductor) sin volver a consultar todos los usuarios.
  Future<void> refreshLicencias() async {
    await _loadLicencias();
    notifyListeners();
  }

  /// Recarga los usuarios desde el API.
  ///
  /// [cooperatives] y [drivers] se usan para consultar los usuarios de cada
  /// cooperativa y para completar datos que el backend pudiera omitir.
  Future<void> refresh({
    required List<Cooperative> cooperatives,
    required List<Driver> drivers,
  }) {
    _cooperatives = List<Cooperative>.of(cooperatives);
    _drivers = List<Driver>.of(drivers);

    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;

    final future = _doRefresh();
    _refreshFuture = future;
    future.whenComplete(() {
      if (identical(_refreshFuture, future)) {
        _refreshFuture = null;
      }
    });
    return future;
  }

  Future<void> _doRefresh() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final baseUsers = await _fetchBaseUsers();
      await _loadLicencias();
      final enriched = await _enrich(baseUsers);
      _users = enriched;
      _hasLoaded = true;
      _error = null;
      await _saveCache();
    } catch (e) {
      debugPrint('UsersProvider: error al cargar usuarios: $e');
      _error = 'No se pudieron cargar los usuarios. Verifica la conexión.';
      if (_users.isEmpty) {
        _users = await _loadCache();
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Devuelve únicamente los usuarios que pertenecen a la cooperativa indicada
  /// (por RIF o por nombre). Si el usuario no trae cooperativa asignada, se
  /// infiere a partir de la persona (driver) asociada a su cédula.
  List<SystemUser> usersForCooperative(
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

    return _users.where((u) {
      if (u.cooperativaId.trim().isNotEmpty) {
        return matchesCoop(u.cooperativaId);
      }
      if (u.cedula.isNotEmpty) {
        for (final driver in _drivers) {
          if (driver.id == u.cedula) {
            return matchesCoop(driver.cooperativeId);
          }
        }
      }
      return false;
    }).toList();
  }

  /// Crea una persona (opcionalmente) y su usuario del sistema.
  ///
  /// Si la persona no existe se registra primero; si luego falla la creación
  /// del usuario se intenta revertir el alta de la persona para no dejar
  /// registros huérfanos. Si la persona ya existía se actualizan sus datos con
  /// el API existente (`/personas/Update/:cedula`).
  Future<SystemUser> createUserWithPerson({
    required SystemUser user,
    required Driver persona,
    required bool personAlreadyExists,
    List<Cooperative>? cooperatives,
    List<Driver>? drivers,
  }) async {
    if (cooperatives != null) _cooperatives = List<Cooperative>.of(cooperatives);
    if (drivers != null) _drivers = List<Driver>.of(drivers);

    var createdPersona = false;
    try {
      if (personAlreadyExists) {
        await ApiService.updatePersona(persona);
      } else {
        await ApiService.registerPersona(persona);
        createdPersona = true;
      }
      await ApiService.createUsuario(user);
    } catch (e) {
      if (createdPersona) {
        try {
          await ApiService.deletePersona(persona.id);
        } catch (rollbackError) {
          debugPrint(
              'UsersProvider: no se pudo revertir la persona ${persona.id}: $rollbackError');
        }
      }
      rethrow;
    }

    await _refreshAfterMutation();

    // Preservar datos capturados en el formulario si el API no los devolvió.
    final index = _users.indexWhere(
        (u) => u.username.toLowerCase() == user.username.toLowerCase());
    if (index != -1) {
      final current = _users[index];
      _users[index] = current.copyWith(
        id: current.id.isNotEmpty ? current.id : user.id,
        nombre: current.nombre.isNotEmpty ? current.nombre : user.nombre,
        apellido: current.apellido.isNotEmpty ? current.apellido : user.apellido,
        cedula: current.cedula.isNotEmpty ? current.cedula : user.cedula,
        correo: current.correo.isNotEmpty ? current.correo : user.correo,
        cooperativaId: current.cooperativaId.isNotEmpty
            ? current.cooperativaId
            : user.cooperativaId,
        rol: current.rol.isNotEmpty ? current.rol : user.rol,
      );
      await _saveCache();
      notifyListeners();
      return _users[index];
    }
    return user;
  }

  /// Actualiza rol, estado y ocasionalmente contraseña del usuario.
  /// Si [SystemUser.password] está vacío, el backend no cambia la contraseña.
  Future<void> updateUser(SystemUser user) async {
    await ApiService.updateUsuario(user);

    final index = _users.indexWhere(
        (u) => u.username.toLowerCase() == user.username.toLowerCase());
    if (index != -1) {
      final current = _users[index];
      _users[index] = current.copyWith(
        id: current.id.isNotEmpty ? current.id : user.id,
        nombre: user.nombre.isNotEmpty ? user.nombre : current.nombre,
        apellido: user.apellido.isNotEmpty ? user.apellido : current.apellido,
        correo: user.correo.isNotEmpty ? user.correo : current.correo,
        rol: user.rol,
        status: user.status,
        password: user.password.isNotEmpty ? user.password : current.password,
      );
      notifyListeners();
    }

    // Guardar el rol/estado localmente antes de refrescar, porque el backend
    // no devuelve el rol en los GET y se recupera desde la caché local.
    await _saveCache();
    await _refreshAfterMutation();
  }

  /// Elimina un usuario por su username (identificador usado por el API).
  Future<void> deleteUser(SystemUser user) async {
    final username = user.username.trim();
    if (username.isEmpty) {
      throw Exception('El usuario no tiene username y no se puede eliminar');
    }

    await ApiService.deleteUsuario(username);
    _users.removeWhere(
        (u) => u.username.toLowerCase() == username.toLowerCase());
    await _saveCache();
    notifyListeners();

    await _refreshAfterMutation();
  }

  /// Consulta un usuario puntual por username (para vistas de detalle).
  Future<SystemUser?> fetchByUsername(String username) {
    return ApiService.getUsuarioByUsername(username);
  }

  // --- Internals ---

  /// Espera a que termine cualquier recarga en curso y luego refresca de nuevo.
  Future<void> _refreshAfterMutation() async {
    final pending = _refreshFuture;
    if (pending != null) {
      try {
        await pending;
      } catch (_) {}
    }
    await refresh(cooperatives: _cooperatives, drivers: _drivers);
  }

  Future<List<SystemUser>> _fetchBaseUsers() async {
    final unique = <String, SystemUser>{};

    if (_cooperatives.isEmpty) {
      // Fallback: endpoint general de usuarios si aún no hay cooperativas.
      final all = await ApiService.getAllUsuarios();
      for (final user in all) {
        unique[_userKey(user)] = user;
      }
      return unique.values.toList();
    }

    var anySuccess = false;
    final batches = await Future.wait(
      _cooperatives.map((coop) async {
        try {
          final fetched = await ApiService.getUsuariosPorCooperativa(coop.name);
          anySuccess = true;
          return fetched
              .map((u) => u.cooperativaId.isEmpty
                  ? u.copyWith(cooperativaId: coop.id)
                  : u)
              .toList();
        } catch (e) {
          debugPrint(
              'UsersProvider: error al consultar usuarios de ${coop.name}: $e');
          return <SystemUser>[];
        }
      }),
    );

    if (!anySuccess) {
      throw Exception('No se pudo consultar ninguna cooperativa');
    }

    for (final batch in batches) {
      for (final user in batch) {
        unique[_userKey(user)] = user;
      }
    }
    return unique.values.toList();
  }

  Future<List<SystemUser>> _enrich(List<SystemUser> baseUsers) async {
    if (baseUsers.isEmpty) return const [];

    final prefs = await SharedPreferences.getInstance();
    final localUsersMap = <String, SystemUser>{};
    try {
      final usersJson = prefs.getString(_cacheKey) ?? '[]';
      final List<dynamic> localList = jsonDecode(usersJson);
      for (final json in localList) {
        try {
          final u = SystemUser.fromJson(json as Map<String, dynamic>);
          if (u.username.isNotEmpty) {
            localUsersMap[u.username.toLowerCase()] = u;
          }
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('UsersProvider: error leyendo caché local: $e');
    }

    // Peticiones de detalle en paralelo con concurrencia limitada.
    final detailed = await _mapWithConcurrency<SystemUser, SystemUser>(
      baseUsers,
      6,
      (u) async {
        if (u.username.trim().isEmpty) return u;
        final needsDetail = u.cedula.isEmpty ||
            u.cooperativaId.isEmpty ||
            u.nombre.isEmpty ||
            u.apellido.isEmpty ||
            u.correo.isEmpty;
        if (!needsDetail) return u;
        try {
          final detail = await ApiService.getUsuarioByUsername(u.username);
          if (detail == null) return u;
          return detail.copyWith(
            id: detail.id.isNotEmpty ? detail.id : u.id,
            cedula: detail.cedula.isNotEmpty ? detail.cedula : u.cedula,
            cooperativaId: detail.cooperativaId.isNotEmpty
                ? detail.cooperativaId
                : u.cooperativaId,
            nombre: detail.nombre.isNotEmpty ? detail.nombre : u.nombre,
            apellido: detail.apellido.isNotEmpty ? detail.apellido : u.apellido,
            correo: detail.correo.isNotEmpty ? detail.correo : u.correo,
            rol: detail.rol.isNotEmpty ? detail.rol : u.rol,
            status: detail.status,
          );
        } catch (e) {
          debugPrint(
              'UsersProvider: error al obtener detalle de ${u.username}: $e');
          return u;
        }
      },
    );

    final enriched = <SystemUser>[];
    for (var user in detailed) {
      final usernameKey = user.username.trim().toLowerCase();

      if (user.cedula.isEmpty ||
          user.cooperativaId.isEmpty ||
          user.nombre.isEmpty ||
          user.apellido.isEmpty ||
          user.correo.isEmpty ||
          user.rol.isEmpty) {
        final local = localUsersMap[usernameKey];
        if (local != null) {
          user = user.copyWith(
            cedula: user.cedula.isNotEmpty ? user.cedula : local.cedula,
            cooperativaId: user.cooperativaId.isNotEmpty
                ? user.cooperativaId
                : local.cooperativaId,
            nombre: user.nombre.isNotEmpty ? user.nombre : local.nombre,
            apellido: user.apellido.isNotEmpty ? user.apellido : local.apellido,
            correo: user.correo.isNotEmpty ? user.correo : local.correo,
            rol: user.rol.isNotEmpty ? user.rol : local.rol,
          );
        }
      }

      // Si el backend sigue sin devolver el rol, aplicar el rol conocido.
      if (user.rol.isEmpty) {
        final fallbackRole = _roleFallbacks[usernameKey];
        if (fallbackRole != null && fallbackRole.isNotEmpty) {
          user = user.copyWith(rol: fallbackRole);
        }
      }

      if (user.cedula.isNotEmpty) {
        for (final driver in _drivers) {
          if (driver.id == user.cedula) {
            user = user.copyWith(
              nombre: user.nombre.isNotEmpty ? user.nombre : driver.name,
              apellido:
                  user.apellido.isNotEmpty ? user.apellido : driver.lastName,
              correo: user.correo.isNotEmpty ? user.correo : driver.email,
              cooperativaId: user.cooperativaId.isNotEmpty
                  ? user.cooperativaId
                  : driver.cooperativeId,
            );
            break;
          }
        }
      }
      enriched.add(user);
    }
    return enriched;
  }

  /// Carga las licencias desde el API; ante un fallo conserva las previas o
  /// recupera la última copia en caché local.
  Future<void> _loadLicencias() async {
    try {
      final fetched = await ApiService.getLicencias();
      _licencias = fetched;
      await _saveLicenciasCache();
    } catch (e) {
      debugPrint('UsersProvider: error al cargar licencias: $e');
      if (_licencias.isEmpty) {
        _licencias = await _loadLicenciasCache();
      }
    }
  }

  Future<List<Licencia>> _loadLicenciasCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_licenciasCacheKey) ?? '[]';
      final List<dynamic> list = jsonDecode(raw);
      return list
          .whereType<Map>()
          .map((json) => Licencia.fromJson(Map<String, dynamic>.from(json)))
          .toList();
    } catch (e) {
      debugPrint('UsersProvider: error al leer caché de licencias: $e');
      return [];
    }
  }

  Future<void> _saveLicenciasCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _licenciasCacheKey,
        jsonEncode(_licencias
            .map((l) => {
                  'licencia': l.licencia,
                  'fechav': l.fechav,
                  'tipo_licencia': l.tipoLicencia,
                  'username': l.username,
                })
            .toList()),
      );
    } catch (e) {
      debugPrint('UsersProvider: error al guardar caché de licencias: $e');
    }
  }

  Future<List<SystemUser>> _loadCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final usersJson = prefs.getString(_cacheKey) ?? '[]';
      final List<dynamic> list = jsonDecode(usersJson);
      return list
          .map((json) => SystemUser.fromJson(json as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('UsersProvider: error al leer caché: $e');
      return [];
    }
  }

  Future<void> _saveCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _cacheKey,
        jsonEncode(_users.map((u) => u.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('UsersProvider: error al guardar caché: $e');
    }
  }

  String _userKey(SystemUser user) {
    final username = user.username.trim().toLowerCase();
    if (username.isNotEmpty) return 'u:$username';
    return 'id:${user.id}';
  }

  Future<List<R>> _mapWithConcurrency<T, R>(
    List<T> items,
    int limit,
    Future<R> Function(T item) action,
  ) async {
    if (items.isEmpty) return const [];
    final results = List<R?>.filled(items.length, null);
    var nextIndex = 0;
    final workerCount = limit < items.length ? limit : items.length;

    Future<void> worker() async {
      while (true) {
        if (nextIndex >= items.length) return;
        final index = nextIndex++;
        results[index] = await action(items[index]);
      }
    }

    await Future.wait(List.generate(workerCount, (_) => worker()));
    return results.cast<R>();
  }
}
