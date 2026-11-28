import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Session storage.
///
/// Holds the JWT the API issued at sign-in. Persisted so a returning user is
/// not asked to sign in on every cold start.
///
/// A note on what this is and is not: the token is a bearer credential, so on
/// a rooted device or a compromised browser profile it can be read. That is
/// the normal trade-off for a mobile app session, and it is why the token has
/// a 30-day expiry server-side rather than living forever. It is *not* a
/// password — the password itself is never stored anywhere on the device.
class CvSession {
  static const _tokenKey = 'cv.token';
  static const _profileKey = 'cv.profile';

  static String? _token;
  static Map<String, dynamic>? _profile;

  /// The current bearer token, or null when signed out.
  static String? get token => _token;

  /// The cached profile of the signed-in user, if any.
  static Map<String, dynamic>? get cachedProfile => _profile;

  static bool get isSignedIn => _token != null && _token!.isNotEmpty;

  /// Load a persisted session. Safe to call before the first frame.
  static Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final token = prefs.getString(_tokenKey);
      if (token == null || token.isEmpty) return;
      _token = token;

      final raw = prefs.getString(_profileKey);
      if (raw != null) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) _profile = decoded;
      }
    } catch (_) {
      // A corrupt or unreadable store must not stop the app from starting;
      // the user simply lands on the sign-in screen.
      _token = null;
      _profile = null;
    }
  }

  static Future<void> save(String token, Map<String, dynamic> profile) async {
    _token = token;
    _profile = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_tokenKey, token);
      await prefs.setString(_profileKey, jsonEncode(profile));
    } catch (_) {
      // Persistence is a convenience; the in-memory session still works for
      // this run.
    }
  }

  static Future<void> updateProfile(Map<String, dynamic> profile) async {
    _profile = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_profileKey, jsonEncode(profile));
    } catch (_) {
      /* see save() */
    }
  }

  static Future<void> clear() async {
    _token = null;
    _profile = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
      await prefs.remove(_profileKey);
    } catch (_) {
      /* see save() */
    }
  }
}
