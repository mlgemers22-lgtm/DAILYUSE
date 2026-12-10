import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Holds runtime environment configuration loaded from `.env` (if present).
/// If `.env` is missing or still contains placeholder values, the app gracefully
/// runs in Offline Local Mode so all SQLite features can be tested immediately.
class AppEnv {
  AppEnv._();

  static String supabaseUrl = '';
  static String supabaseAnonKey = '';
  static String powersyncUrl = '';

  static Future<void> load() async {
    try {
      await dotenv.load(fileName: '.env');
      supabaseUrl = (dotenv.env['SUPABASE_URL'] ?? '').trim();
      supabaseAnonKey = (dotenv.env['SUPABASE_ANON_KEY'] ?? '').trim();
      powersyncUrl = (dotenv.env['POWERSYNC_URL'] ?? '').trim();
    } catch (e) {
      debugPrint('[AppEnv] .env tidak ditemukan atau belum diisi: $e');
    }
  }

  static bool get hasSupabaseConfig =>
      supabaseUrl.startsWith('http') &&
      !supabaseUrl.contains('YOUR_PROJECT_REF') &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseAnonKey.contains('YOUR_SUPABASE_ANON_KEY');

  static bool get hasPowerSyncConfig =>
      powersyncUrl.startsWith('http') &&
      !powersyncUrl.contains('YOUR_INSTANCE');
}
