import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/config/app_env.dart';
import '../../../core/db/powersync_db.dart';
import '../../../core/utils/formatters.dart';

class WorkspaceRepository {
  String _randomToken([int length = 24]) {
    const chars =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final rand = Random.secure();
    return List.generate(length, (_) => chars[rand.nextInt(chars.length)])
        .join();
  }

  /// Creates a new Project Workspace (uses Supabase RPC when online, local SQLite in offline demo).
  Future<String> createProjectWorkspace({
    required String name,
    required String color,
    required String userId,
    required String displayName,
    required bool isOfflineDemo,
  }) async {
    if (!isOfflineDemo && AppEnv.hasSupabaseConfig) {
      final result = await Supabase.instance.client.rpc(
        'create_project_workspace',
        params: {'p_name': name.trim(), 'p_color': color},
      );
      return result.toString();
    }

    final wsId = generateId();
    final now = DateTime.now().toUtc().toIso8601String();
    await db.execute(
      '''INSERT INTO workspaces (id, name, type, color, owner_id, created_at, updated_at)
         VALUES (?, ?, 'project', ?, ?, ?, ?)''',
      [wsId, name.trim(), color, userId, now, now],
    );
    await db.execute(
      '''INSERT INTO workspace_members (id, workspace_id, user_id, role, display_name, joined_at)
         VALUES (?, ?, ?, 'owner', ?, ?)''',
      [generateId(), wsId, userId, displayName, now],
    );
    return wsId;
  }

  /// Creates a 7-day invite token link for a Project Workspace (Owner only).
  Future<String> createInviteToken({
    required String workspaceId,
    required String invitedBy,
    String role = 'editor',
    String? email,
  }) async {
    if (!AppEnv.hasSupabaseConfig) {
      throw Exception('Undangan tim membutuhkan koneksi Supabase.');
    }
    final token = _randomToken();
    final expiresAt =
        DateTime.now().toUtc().add(const Duration(days: 7)).toIso8601String();

    await Supabase.instance.client.from('workspace_invites').insert({
      'workspace_id': workspaceId,
      'token': token,
      'email': (email != null && email.trim().isNotEmpty) ? email.trim() : null,
      'role': role,
      'invited_by': invitedBy,
      'expires_at': expiresAt,
    });

    return 'dailyuse://invite/$token';
  }

  /// Accepts an invite link or raw token via secure Supabase RPC.
  Future<String> acceptInvite(String input) async {
    if (!AppEnv.hasSupabaseConfig) {
      throw Exception('Menerima undangan membutuhkan koneksi Supabase.');
    }
    final token = input.trim().replaceFirst('dailyuse://invite/', '');
    final result = await Supabase.instance.client.rpc(
      'accept_workspace_invite',
      params: {'p_token': token},
    );
    return result.toString();
  }

  Future<void> updateMemberRole({
    required String workspaceId,
    required String userId,
    required String role,
  }) async {
    if (!AppEnv.hasSupabaseConfig) return;
    await Supabase.instance.client
        .from('workspace_members')
        .update({'role': role})
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);
  }

  Future<void> removeMember({
    required String workspaceId,
    required String userId,
  }) async {
    if (!AppEnv.hasSupabaseConfig) return;
    await Supabase.instance.client
        .from('workspace_members')
        .delete()
        .eq('workspace_id', workspaceId)
        .eq('user_id', userId);
  }
}

final workspaceRepositoryProvider =
    Provider<WorkspaceRepository>((_) => WorkspaceRepository());
