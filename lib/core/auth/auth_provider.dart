import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_env.dart';
import '../db/powersync_db.dart';

class AuthSessionState {
  final String? userId;
  final String? email;
  final String displayName;
  final bool isOfflineDemo;
  final bool isLoading;
  final String? error;

  const AuthSessionState({
    this.userId,
    this.email,
    this.displayName = 'Pengguna',
    this.isOfflineDemo = false,
    this.isLoading = false,
    this.error,
  });

  bool get isSignedIn => userId != null;

  AuthSessionState copyWith({
    String? userId,
    String? email,
    String? displayName,
    bool? isOfflineDemo,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) {
    return AuthSessionState(
      userId: userId ?? this.userId,
      email: email ?? this.email,
      displayName: displayName ?? this.displayName,
      isOfflineDemo: isOfflineDemo ?? this.isOfflineDemo,
      isLoading: isLoading ?? this.isLoading,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

class AuthController extends Notifier<AuthSessionState> {
  @override
  AuthSessionState build() {
    if (AppEnv.hasSupabaseConfig) {
      final user = Supabase.instance.client.auth.currentUser;
      if (user != null) {
        final name = (user.userMetadata?['full_name'] as String?) ??
            user.email?.split('@').first ??
            'Pengguna';
        return AuthSessionState(
          userId: user.id,
          email: user.email,
          displayName: name,
        );
      }
    }
    return const AuthSessionState();
  }

  /// Enters Offline Local Mode using SQLite directly (ideal before `.env` is configured).
  Future<void> enterOfflineLocalMode({String name = 'Abdul Fathir'}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      await ensureLocalSeedData(kOfflineLocalUserId, displayName: name);
      state = AuthSessionState(
        userId: kOfflineLocalUserId,
        email: 'lokal@offline.app',
        displayName: name,
        isOfflineDemo: true,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> signInWithEmail(String email, String password) async {
    if (!AppEnv.hasSupabaseConfig) {
      state = state.copyWith(
        error: 'Supabase belum dikonfigurasi di .env. Gunakan Mode Offline Lokal untuk mencoba.',
      );
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await Supabase.instance.client.auth.signInWithPassword(
        email: email.trim(),
        password: password,
      );
      final user = res.user!;
      final name = (user.userMetadata?['full_name'] as String?) ??
          user.email?.split('@').first ??
          'Pengguna';
      if (AppEnv.hasPowerSyncConfig) {
        await db.disconnectAndClear();
        await connectPowerSyncIfReady();
      } else {
        await ensureLocalSeedData(user.id, displayName: name);
      }
      state = AuthSessionState(
        userId: user.id,
        email: user.email,
        displayName: name,
      );
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> signUpWithEmail(String name, String email, String password) async {
    if (!AppEnv.hasSupabaseConfig) {
      state = state.copyWith(
        error: 'Supabase belum dikonfigurasi di .env. Gunakan Mode Offline Lokal untuk mencoba.',
      );
      return;
    }
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final res = await Supabase.instance.client.auth.signUp(
        email: email.trim(),
        password: password,
        data: {'full_name': name.trim()},
      );
      final user = res.user;
      if (user != null) {
        if (AppEnv.hasPowerSyncConfig) {
          await db.disconnectAndClear();
          await connectPowerSyncIfReady();
        } else {
          await ensureLocalSeedData(user.id, displayName: name.trim());
        }
        state = AuthSessionState(
          userId: user.id,
          email: user.email,
          displayName: name.trim(),
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          error: 'Periksa email Anda untuk verifikasi akun.',
        );
      }
    } on AuthException catch (e) {
      state = state.copyWith(isLoading: false, error: e.message);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> signOut() async {
    if (AppEnv.hasSupabaseConfig && !state.isOfflineDemo) {
      await db.disconnectAndClear();
      await Supabase.instance.client.auth.signOut();
    }
    state = const AuthSessionState();
  }
}

final authProvider = NotifierProvider<AuthController, AuthSessionState>(
  AuthController.new,
);

/// Currently active workspace ID (defaults to user's Personal Workspace).
class ActiveWorkspaceController extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String workspaceId) => state = workspaceId;
}

final activeWorkspaceIdProvider =
    NotifierProvider<ActiveWorkspaceController, String?>(
  ActiveWorkspaceController.new,
);
