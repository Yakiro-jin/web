import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user.dart';
import '../services/api_service.dart';

class AuthProvider with ChangeNotifier {
  User? _currentUser;
  bool _isLoading = false;

  User? get currentUser => _currentUser;
  bool get isLoading => _isLoading;
  bool get isAuthenticated => _currentUser != null;

  AuthProvider() {
    _loadSession();
  }

  Future<void> _loadSession() async {
    _isLoading = true;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      final rememberMe = prefs.getBool('remember_me') ?? false;

      if (rememberMe) {
        final userJson = prefs.getString('current_user');
        if (userJson != null) {
          final userMap = jsonDecode(userJson) as Map<String, dynamic>;
          _currentUser = User.fromJson(userMap);
          // Restore the token for API calls
          ApiService.setToken(_currentUser!.token);
        }
      } else {
        // Clear session from storage if rememberMe is false
        await prefs.remove('current_user');
      }
    } catch (e) {
      debugPrint('Error loading session: $e');
    }

    _isLoading = false;
    notifyListeners();
  }

  Future<bool> login(String username, String password, bool rememberMe) async {
    _isLoading = true;
    notifyListeners();

    try {
      // Call the API endpoint POST /auth/login
      final responseData = await ApiService.login(username, password);

      // Parse the response: { "message": "...", "control": { "user": "...", "token": "..." } }
      final control = responseData['control'] as Map<String, dynamic>?;
      if (control == null) {
        _isLoading = false;
        notifyListeners();
        return false;
      }

      final token = control['token'] as String?;
      final user = control['user'] as String?;

      if (token == null || token.isEmpty) {
        _isLoading = false;
        notifyListeners();
        return false;
      }

      // Set the token for future API calls
      ApiService.setToken(token);

      _currentUser = User(
        username: user ?? username,
        token: token,
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('remember_me', rememberMe);
      if (rememberMe) {
        await prefs.setString('current_user', jsonEncode(_currentUser!.toJson()));
      } else {
        await prefs.remove('current_user');
      }

      _isLoading = false;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Error during login: $e');
      _isLoading = false;
      notifyListeners();
      return false;
    }
  }

  Future<void> logout() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('current_user');
      await prefs.setBool('remember_me', false);
      ApiService.setToken(null);
      _currentUser = null;
      notifyListeners();
    } catch (e) {
      debugPrint('Error during logout: $e');
    }
  }
}
