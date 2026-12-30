import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../models/cooperative.dart';
import '../models/route.dart';
import '../models/transport_unit.dart';
import '../models/driver.dart';
import '../models/viaje.dart';
import '../models/system_user.dart';
import '../models/punto_control.dart';
import '../models/licencia.dart';


class ApiService {
  static final http.Client _client = http.Client();
  static String? _token;

  static void setToken(String? token) {
    _token = token;
  }

  static Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (_token != null) 'Authorization': 'Bearer $_token',
      };

  // --- AUTH ENDPOINTS ---

  /// POST /auth/login
  static Future<Map<String, dynamic>> login(String username, String password) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/auth/login');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'username': username,
      'password': password,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      }, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body) as Map<String, dynamic>;
        return decoded;
      } else {
        throw Exception('Login failed: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error during login: $e');
      rethrow;
    }
  }

  // --- COOPERATIVE ENDPOINTS ---

  static Future<List<Cooperative>> getCooperativas() async {
    final url =
        Uri.parse('${ApiConfig.baseUrl}/cooperativa/cooperativas/todas');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((json) => Cooperative.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load cooperatives: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting cooperatives: $e');
      rethrow;
    }
  }

  static Future<Cooperative> createCooperativa(Cooperative cooperative) async {
    final url =
        Uri.parse('${ApiConfig.baseUrl}/cooperativa/cooperativas/crear');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'rif_cooperativa': cooperative.id,
      'nombre': cooperative.name,
      'descripcion': cooperative.description,
      'ubicacion': cooperative.location,
      'horario': cooperative.schedule,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Cooperative.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to create cooperative: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error creating cooperative: $e');
      rethrow;
    }
  }

  static Future<Cooperative> updateCooperativa(Cooperative cooperative) async {
    final url =
        Uri.parse('${ApiConfig.baseUrl}/cooperativa/cooperativas/actualizar');
    debugPrint('PATCH: $url');
    final body = jsonEncode({
      'rif_cooperativa': cooperative.id,
      'nombre': cooperative.name,
      'descripcion': cooperative.description,
      'ubicacion': cooperative.location,
      'horario': cooperative.schedule,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        return Cooperative.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to update cooperative: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error updating cooperative: $e');
      rethrow;
    }
  }

  static Future<void> deleteCooperativa(String rif) async {
    final url =
        Uri.parse('${ApiConfig.baseUrl}/cooperativa/cooperativas/eliminar');
    debugPrint('DELETE: $url');
    final body = jsonEncode({'rif_cooperativa': rif});
    debugPrint('Body: $body');
    try {
      final response = await _client.delete(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete cooperative: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error deleting cooperative: $e');
      rethrow;
    }
  }

  // --- ROUTE (DESTINO) ENDPOINTS ---

  static Future<List<TransportRoute>> getRoutes() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/rutas/destino/obtener');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((json) => TransportRoute.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load routes: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting routes: $e');
      rethrow;
    }
  }

  static Future<TransportRoute> createRoute(TransportRoute route) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/rutas/destino/crear');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'numero_ruta': route.id,
      'nombre': route.name,
      'descripcion': route.description,
      'tarifa': route.fare,
      'cooperativa_id': route.cooperativeId,
      'origen_id': route.paradas.isNotEmpty ? route.paradas.first : (route.originId ?? 0),
      'paradas': route.paradas,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        return TransportRoute.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to create route: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error creating route: $e');
      rethrow;
    }
  }

  static Future<TransportRoute> updateRoute(TransportRoute route) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/rutas/destino/actualizar');
    debugPrint('PATCH: $url');
    final body = jsonEncode({
      'numero_ruta': route.id,
      'nombre': route.name,
      'descripcion': route.description,
      'tarifa': route.fare,
      'cooperativa_id': route.cooperativeId,
      'origen_id': route.paradas.isNotEmpty ? route.paradas.first : (route.originId ?? 0),
      'paradas': route.paradas,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        return TransportRoute.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to update route: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error updating route: $e');
      rethrow;
    }
  }

  /// GET /rutas/destino/paradas/:numero_ruta
  /// Obtiene las paradas asociadas a una ruta específica.
  static Future<Map<String, dynamic>> getRouteParadas(String numeroRuta) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/rutas/destino/paradas/$numeroRuta');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}');
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      } else {
        throw Exception('Failed to load route paradas: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting route paradas for $numeroRuta: $e');
      rethrow;
    }
  }

  // --- PUNTOS DE CONTROL ENDPOINTS ---

  /// GET /puntos-control/punto-controles/todas
  static Future<List<PuntoControl>> getPuntosControl() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/puntos-control/punto-controles/todas');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map) {
          for (final entry in decoded.entries) {
            final key = entry.key.toString().toLowerCase();
            if ((key == 'control' || key == 'data' || key == 'puntos' || key == 'puntos_control' || key == 'result' || key == 'items') && entry.value is List) {
              list = entry.value as List;
              break;
            }
          }
          if (list.isEmpty && decoded.values.any((v) => v is List)) {
            list = decoded.values.firstWhere((v) => v is List) as List;
          }
        }
        final result = <PuntoControl>[];
        for (final item in list) {
          try {
            if (item is Map) {
              result.add(PuntoControl.fromJson(Map<String, dynamic>.from(item)));
            }
          } catch (e) {
            debugPrint('Error parsing punto control item: $e, item: $item');
          }
        }
        return result;
      } else {
        throw Exception('Failed to load puntos de control: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting puntos de control: $e');
      rethrow;
    }
  }

  /// POST /puntos-control/punto-controles/crear
  static Future<PuntoControl> createPuntoControl({
    required String nombre,
    required String descripcion,
    required String ubicacion,
    required double lactitud,
    required double longitud,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/puntos-control/punto-controles/crear');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'nombre': nombre,
      'descripcion': descripcion,
      'ubicacion': ubicacion,
      'lactitud': lactitud.toStringAsFixed(6),
      'longitud': longitud.toStringAsFixed(6),
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          if (decoded.containsKey('Control') && decoded['Control'] is Map) {
            return PuntoControl.fromJson(Map<String, dynamic>.from(decoded['Control'] as Map));
          }
          if (decoded.containsKey('control') && decoded['control'] is Map) {
            return PuntoControl.fromJson(Map<String, dynamic>.from(decoded['control'] as Map));
          }
        }
        return PuntoControl.fromJson(Map<String, dynamic>.from(decoded as Map));
      } else {
        throw Exception('Failed to create punto de control: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error creating punto control: $e');
      rethrow;
    }
  }

  /// DELETE /puntos-control/punto-controles/eliminar/:nombre
  static Future<void> deletePuntoControl(String nombre) async {
    final encodedNombre = Uri.encodeComponent(nombre);
    final url = Uri.parse('${ApiConfig.baseUrl}/puntos-control/punto-controles/eliminar/$encodedNombre');
    debugPrint('DELETE: $url');
    try {
      final response = await _client.delete(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete punto de control: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error deleting punto control: $e');
      rethrow;
    }
  }

  static Future<void> deleteRoute(String numeroRuta) async {
    // Endpoints log says: /rutas/destino/eliminar is POST
    final url = Uri.parse('${ApiConfig.baseUrl}/rutas/destino/eliminar');
    debugPrint('POST (DELETE): $url');
    final body = jsonEncode({'numero_ruta': numeroRuta});
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 &&
          response.statusCode != 201 &&
          response.statusCode != 204) {
        throw Exception('Failed to delete route: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error deleting route: $e');
      rethrow;
    }
  }

  // --- VEHICLE (VEHICULO) ENDPOINTS ---

  static Future<List<TransportUnit>> getVehiculos() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/vehiculos/vehiculo/todos');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final List<dynamic> list = jsonDecode(response.body);
        return list.map((json) => TransportUnit.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load vehicles: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting vehicles: $e');
      rethrow;
    }
  }

  static Future<TransportUnit> registerVehiculo(TransportUnit unit) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/vehiculos/vehiculo/registrar');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'placa': unit.plate,
      'modelo': unit.model,
      'color': unit.color,
      'anofabricacion': unit.yearOfManufacture,
      'cooperativa_id': unit.cooperativeId,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        return TransportUnit.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to register vehicle: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error registering vehicle: $e');
      rethrow;
    }
  }

  static Future<TransportUnit> updateVehiculo(TransportUnit unit) async {
    final url = Uri.parse(
        '${ApiConfig.baseUrl}/vehiculos/vehiculo/actualizar/${unit.plate}');
    debugPrint('PATCH: $url');
    final body = jsonEncode({
      'modelo': unit.model,
      'color': unit.color,
      'anofabricacion': unit.yearOfManufacture,
      'cooperativa_id': unit.cooperativeId,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        final data = decoded is Map<String, dynamic> && decoded['vehiculo'] is Map
            ? Map<String, dynamic>.from(decoded['vehiculo'] as Map)
            : decoded as Map<String, dynamic>;
        final updated = TransportUnit.fromJson(data);
        return updated.cooperativeId.isEmpty
            ? updated.copyWith(cooperativeId: unit.cooperativeId)
            : updated;
      } else {
        throw Exception('Failed to update vehicle: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error updating vehicle: $e');
      rethrow;
    }
  }

  static Future<void> deleteVehiculo(String placa) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/vehiculos/vehiculo/eliminar');
    debugPrint('DELETE: $url');
    final body = jsonEncode({'placa': placa});
    debugPrint('Body: $body');
    try {
      final response = await _client.delete(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete vehicle: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error deleting vehicle: $e');
      rethrow;
    }
  }

  // --- PERSONAS (DRIVER) ENDPOINTS ---

  static Future<List<Driver>> getPersonas() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/personas/Todos');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map) {
          if (decoded.containsKey('data') && decoded['data'] is List) {
            list = decoded['data'];
          } else if (decoded.containsKey('personas') &&
              decoded['personas'] is List) {
            list = decoded['personas'];
          } else if (decoded.containsKey('result') &&
              decoded['result'] is List) {
            list = decoded['result'];
          }
        }
        return list.map((json) => Driver.fromJson(json)).toList();
      } else {
        throw Exception('Failed to load personas: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting personas: $e');
      rethrow;
    }
  }

  static Future<Driver> registerPersona(Driver driver) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/personas/Registrar');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'cedula': driver.id,
      'nombre': driver.name,
      'apellido': driver.lastName,
      'email': driver.email,
      'telefono': driver.phone,
      'edad': driver.age,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        return Driver.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to register persona: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error registering persona: $e');
      rethrow;
    }
  }

  static Future<Driver> updatePersona(Driver driver) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/personas/Update/${driver.id}');
    debugPrint('PATCH: $url');
    final body = jsonEncode({
      'nombre': driver.name,
      'apellido': driver.lastName,
      'email': driver.email,
      'telefono': driver.phone,
      'edad': driver.age,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        return Driver.fromJson(jsonDecode(response.body));
      } else {
        throw Exception('Failed to update persona: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error updating persona: $e');
      rethrow;
    }
  }

  static Future<void> deletePersona(String cedula) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/personas/Delete/$cedula');
    debugPrint('DELETE: $url');
    try {
      final response = await _client.delete(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete persona: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error deleting persona: $e');
      rethrow;
    }
  }

  // --- VIAJES ENDPOINTS ---

  /// POST /viajes/Crear-Viaje
  static Future<Viaje> createViaje({
    required DateTime fechaInicio,
    DateTime? fechaFinal,
    required double lactitud,
    required double longitud,
    required String username,
    required String idVehiculo,
    required String idRuta,
    int? incidenciaId,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/viajes/Crear-Viaje');
    debugPrint('POST: $url');
    final Map<String, dynamic> bodyMap = {
      'fecha_inicio': fechaInicio.toIso8601String(),
      'fecha_final': fechaFinal?.toIso8601String(),
      'lactitud': lactitud,
      'longitud': longitud,
      'username': username,
      'id_vehiculo': idVehiculo,
      'id_ruta': idRuta,
      'incidencia_id': incidenciaId,
    };
    final body = jsonEncode(bodyMap);
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded.containsKey('control')) {
          return Viaje.fromJson(Map<String, dynamic>.from(decoded['control'] as Map));
        }
        return Viaje.fromJson(
            decoded as Map<String, dynamic>);
      } else {
        throw Exception('Failed to create viaje: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error creating viaje: $e');
      rethrow;
    }
  }

  /// GET /viajes/Obtener-viajes-activos/:cooperativa
  static Future<List<Viaje>> getViajesActivosPorCooperativa(
      String cooperativa) async {
    final encoded = Uri.encodeComponent(cooperativa);
    final url = Uri.parse(
        '${ApiConfig.baseUrl}/viajes/Obtener-viajes-activos/$encoded');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map) {
          if (decoded['control'] is List) {
            list = decoded['control'] as List;
          } else if (decoded['viajes'] is List) {
            list = decoded['viajes'] as List;
          } else if (decoded['data'] is List) {
            list = decoded['data'] as List;
          }
        }
        return list
            .map((j) => Viaje.fromJson(j as Map<String, dynamic>))
            .toList();
      } else {
        throw Exception(
            'Failed to load active viajes for cooperativa $cooperativa: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting active viajes for cooperativa $cooperativa: $e');
      rethrow;
    }
  }

  /// GET /viajes/Obtener-Viaje — devuelve viajes
  static Future<List<Viaje>> getViajes() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/viajes/Obtener-Viaje');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map && decoded.containsKey('control')) {
          final control = decoded['control'];
          if (control is List) {
            list = control;
          }
        }
        return list
            .map((j) => Viaje.fromJson(j as Map<String, dynamic>))
            .toList();
      } else {
        throw Exception('Failed to load viajes: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting viajes: $e');
      rethrow;
    }
  }

  /// GET /viajes/Obtener-viaje-Id/:id
  static Future<Viaje> getViajeById(int id) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/viajes/Obtener-viaje-Id/$id');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        Map<String, dynamic> data;
        if (decoded is Map && decoded.containsKey('control')) {
          data = decoded['control'] as Map<String, dynamic>;
        } else {
          data = decoded as Map<String, dynamic>;
        }
        return Viaje.fromJson(data);
      } else {
        throw Exception('Failed to get viaje $id: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error getting viaje by id: $e');
      rethrow;
    }
  }

  /// DELETE /viajes/Elimnar-viaje/:id
  static Future<void> deleteViaje(int id) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/viajes/Elimnar-viaje/$id');
    debugPrint('DELETE: $url');
    try {
      final response = await _client.delete(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete viaje $id: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error deleting viaje: $e');
      rethrow;
    }
  }

  /// PATCH /viajes/Actualizar-viaje/:id
  static Future<Viaje> updateViaje(
    int id, {
    DateTime? fechaInicio,
    DateTime? fechaFinal,
    double? lactitud,
    double? longitud,
    int? idUser,
    String? idVehiculo,
    String? idRuta,
    int? incidenciaId,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/viajes/Actualizar-viaje/$id');
    debugPrint('PATCH: $url');
    final Map<String, dynamic> bodyMap = {};
    if (fechaInicio != null) {
      bodyMap['fecha_inicio'] = fechaInicio.toIso8601String();
    }
    if (fechaFinal != null) {
      bodyMap['fecha_final'] = fechaFinal.toIso8601String();
    }
    if (lactitud != null) bodyMap['lactitud'] = lactitud;
    if (longitud != null) bodyMap['longitud'] = longitud;
    if (idUser != null) bodyMap['id_user'] = idUser;
    if (idVehiculo != null) bodyMap['id_vehiculo'] = idVehiculo;
    if (idRuta != null) bodyMap['id_ruta'] = idRuta;
    // Solo enviar incidencia_id cuando se especifica, para no borrar la
    // incidencia existente al actualizar otros campos (p. ej. finalizar).
    if (incidenciaId != null) bodyMap['incidencia_id'] = incidenciaId;
    final body = jsonEncode(bodyMap);
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        Map<String, dynamic> data;
        if (decoded is Map && decoded.containsKey('control')) {
          data = decoded['control'] as Map<String, dynamic>;
        } else {
          data = decoded as Map<String, dynamic>;
        }
        return Viaje.fromJson(data);
      } else {
        throw Exception('Failed to update viaje $id: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error updating viaje: $e');
      rethrow;
    }
  }

  // --- USUARIOS ENDPOINTS ---

  static Future<List<SystemUser>> getAllUsuarios() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Obtener-usuario');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map && decoded.containsKey('control')) {
          final control = decoded['control'];
          if (control is List) {
            list = control;
          }
        }
        return list.map((json) => SystemUser.fromJson(Map<String, dynamic>.from(json as Map))).toList();
      }
      return [];
    } catch (e) {
      debugPrint('Error getting all usuarios: $e');
      return [];
    }
  }

  static Future<List<SystemUser>> getUsuariosPorCooperativa(String cooperativa) async {
    final encodedCoop = Uri.encodeComponent(cooperativa);
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Obtener-usuarios-cooperativa/$encodedCoop');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map && decoded.containsKey('control')) {
          final control = decoded['control'];
          if (control is List) {
            list = control;
          }
        }
        return list.map((json) => SystemUser.fromJson(Map<String, dynamic>.from(json as Map))).toList();
      } else if (response.statusCode == 404) {
        return [];
      }
      throw Exception('Failed to load usuarios de cooperativa: ${response.statusCode}');
    } catch (e) {
      debugPrint('Error getting usuarios por cooperativa: $e');
      rethrow;
    }
  }

  static Future<SystemUser?> getUsuarioByUsername(String username) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Obtener-usuario-username/$username');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) {
          if (decoded.containsKey('control')) {
            final control = decoded['control'];
            if (control is Map) {
              return SystemUser.fromJson(Map<String, dynamic>.from(control));
            } else if (control is List && control.isNotEmpty) {
              return SystemUser.fromJson(Map<String, dynamic>.from(control.first as Map));
            }
          }
          return SystemUser.fromJson(Map<String, dynamic>.from(decoded));
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error getting usuario by username: $e');
      return null;
    }
  }

  static Future<SystemUser> createUsuario(SystemUser user) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Crear-usuario');
    debugPrint('POST: $url');
    try {
      final body = jsonEncode({
        'username': user.username,
        'contrasena': user.password,
        'rol': user.rol,
        'status': user.status,
        'cedula_id': user.cedula,
        'cooperativa_id': user.cooperativaId,
      });
      debugPrint('Body: $body');
      final response = await _client.post(
        url,
        headers: _headers,
        body: body,
      );
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 201 || response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded.containsKey('control')) {
          return SystemUser.fromJson(decoded['control']);
        }
        return user;
      }
      throw Exception('Failed to create usuario: ${response.body}');
    } catch (e) {
      debugPrint('Error creating usuario: $e');
      rethrow;
    }
  }

  static Future<SystemUser> updateUsuario(SystemUser user) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Actualizar-usuario/${user.username}');
    debugPrint('PATCH: $url');
    try {
      final body = jsonEncode({
        'rol': user.rol,
        'status': user.status,
        if (user.password.isNotEmpty) 'contrasena': user.password,
      });
      debugPrint('Body: $body');
      final response = await _client.patch(
        url,
        headers: _headers,
        body: body,
      );
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded.containsKey('control')) {
          return SystemUser.fromJson(decoded['control']);
        }
        return user;
      }
      throw Exception('Failed to update usuario: ${response.body}');
    } catch (e) {
      debugPrint('Error updating usuario: $e');
      rethrow;
    }
  }

  // --- LICENCIAS ENDPOINTS ---

  static Future<List<Licencia>> getLicencias() async {
    final url = Uri.parse('${ApiConfig.baseUrl}/licencias/Obtener-Licencias');
    debugPrint('GET: $url');
    try {
      final response = await _client.get(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        List<dynamic> list = [];
        if (decoded is List) {
          list = decoded;
        } else if (decoded is Map && decoded['control'] is List) {
          list = decoded['control'] as List;
        }
        return list
            .map((e) => Licencia.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
      throw Exception('Failed to load licencias: ${response.statusCode} - ${response.body}');
    } catch (e) {
      debugPrint('Error getting licencias: $e');
      rethrow;
    }
  }

  static Future<Licencia> createLicencia({
    required String licencia,
    required String fechav,
    required String tipoLicencia,
    required String username,
  }) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/licencias/Crear-Licencia');
    debugPrint('POST: $url');
    final body = jsonEncode({
      'licencia': licencia,
      'fechav': fechav,
      'tipo_licencia': tipoLicencia,
      'username': username,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.post(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200 || response.statusCode == 201) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['control'] is Map) {
          return Licencia.fromJson(
              Map<String, dynamic>.from(decoded['control'] as Map));
        }
        return Licencia(
          licencia: licencia,
          fechav: fechav,
          tipoLicencia: tipoLicencia,
          username: username,
        );
      }
      throw Exception('Failed to create licencia: ${response.statusCode} - ${response.body}');
    } catch (e) {
      debugPrint('Error creating licencia: $e');
      rethrow;
    }
  }

  static Future<Licencia> updateLicencia(
    String id, {
    String? fechav,
    String? tipoLicencia,
    String? username,
  }) async {
    final url = Uri.parse(
        '${ApiConfig.baseUrl}/licencias/Actualizar-Licencia/${Uri.encodeComponent(id)}');
    debugPrint('PATCH: $url');
    final body = jsonEncode({
      if (fechav != null) 'fechav': fechav,
      if (tipoLicencia != null) 'tipo_licencia': tipoLicencia,
      if (username != null) 'username': username,
    });
    debugPrint('Body: $body');
    try {
      final response = await _client.patch(url, headers: _headers, body: body);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map && decoded['control'] is Map) {
          final parsed = Licencia.fromJson(
              Map<String, dynamic>.from(decoded['control'] as Map));
          return parsed.username.isEmpty
              ? Licencia(
                  licencia: parsed.licencia.isNotEmpty ? parsed.licencia : id,
                  fechav: fechav ?? parsed.fechav,
                  tipoLicencia: tipoLicencia ?? parsed.tipoLicencia,
                  username: username ?? '',
                )
              : parsed;
        }
        return Licencia(
          licencia: id,
          fechav: fechav ?? '',
          tipoLicencia: tipoLicencia ?? '',
          username: username ?? '',
        );
      }
      throw Exception('Failed to update licencia: ${response.statusCode} - ${response.body}');
    } catch (e) {
      debugPrint('Error updating licencia: $e');
      rethrow;
    }
  }

  static Future<void> deleteLicencia(String id) async {
    final url = Uri.parse(
        '${ApiConfig.baseUrl}/licencias/Eliminar-Licencia/${Uri.encodeComponent(id)}');
    debugPrint('DELETE: $url');
    try {
      final response = await _client.delete(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200 && response.statusCode != 204) {
        throw Exception('Failed to delete licencia: ${response.statusCode} - ${response.body}');
      }
    } catch (e) {
      debugPrint('Error deleting licencia: $e');
      rethrow;
    }
  }

  static Future<void> deleteUsuario(String username) async {
    final url = Uri.parse('${ApiConfig.baseUrl}/usuarios/Eliminar-usuario/$username');
    debugPrint('DELETE: $url');
    try {
      final response = await _client.delete(url, headers: _headers);
      debugPrint('Status: ${response.statusCode}, Body: ${response.body}');
      if (response.statusCode != 200) {
        throw Exception('Failed to delete usuario: ${response.body}');
      }
    } catch (e) {
      debugPrint('Error deleting usuario: $e');
      rethrow;
    }
  }
}
