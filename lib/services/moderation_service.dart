import 'dart:convert';

import 'package:http/http.dart' as http;

import 'api_service.dart';
import 'session_store.dart';

// Resposta das ações de denúncia e bloqueio
class ModerationResult {
  final bool ok;
  final String message;
  // Denúncia: a review ficou oculta (atingiu o limite de denúncias)
  final bool hidden;

  const ModerationResult(this.ok, this.message, {this.hidden = false});
}

// Denúncia de reviews e bloqueio de usuários (exigidos pela Google Play
// para apps com conteúdo publicado por usuários)
class ModerationService {
  static const reportReasons = {
    'offensive': 'Ofensivo ou discriminatório',
    'harassment': 'Assédio ou ameaça',
    'sexual': 'Conteúdo sexual',
    'spam': 'Spam ou propaganda',
    'spoiler': 'Spoiler sem aviso',
    'other': 'Outro motivo',
  };

  static const userReportReasons = {
    'offensive_name': 'Nome de usuário ofensivo',
    'impersonation': 'Se passando por outra pessoa',
    'harassment': 'Assédio ou ameaça',
    'spam': 'Spam ou conta falsa',
    'other': 'Outro motivo',
  };

  static const _networkError = 'Sem conexão com o servidor. Tente novamente.';

  // Cabeçalhos com o token, quando houver. As rotas públicas de reviews
  // usam o token para esconder os usuários bloqueados.
  static Future<Map<String, String>> authHeaders() async {
    final token = await SessionStore.getToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Future<ModerationResult> _send(
    String method,
    String path, {
    Map<String, dynamic>? body,
    required String fallback,
  }) async {
    try {
      final uri = Uri.parse('${ApiService.baseUrl}$path');
      final headers = await authHeaders();
      final encoded = body == null ? null : jsonEncode(body);
      final res = method == 'DELETE'
          ? await http.delete(uri, headers: headers)
          : await http.post(uri, headers: headers, body: encoded);
      final data = jsonDecode(res.body);
      final ok = data['success'] == true;
      return ModerationResult(
        ok,
        (data['message'] ?? fallback).toString(),
        hidden: data['hidden'] == true,
      );
    } catch (_) {
      return const ModerationResult(false, _networkError);
    }
  }

  static Future<ModerationResult> reportReview(int reviewId, String reason, String details) {
    return _send(
      'POST',
      '/reviews/$reviewId/report',
      body: {'reason': reason, 'details': details},
      fallback: 'Não foi possível enviar a denúncia.',
    );
  }

  static Future<ModerationResult> reportUser(int userId, String reason, String details) {
    return _send(
      'POST',
      '/users/$userId/report',
      body: {'reason': reason, 'details': details},
      fallback: 'Não foi possível enviar a denúncia.',
    );
  }

  static Future<ModerationResult> blockUser(int userId) {
    return _send('POST', '/users/$userId/block', fallback: 'Não foi possível bloquear.');
  }

  static Future<ModerationResult> unblockUser(int userId) {
    return _send('DELETE', '/users/$userId/block', fallback: 'Não foi possível desbloquear.');
  }

  // null quando não foi possível carregar
  static Future<List<Map<String, dynamic>>?> listBlocks() async {
    try {
      final res = await http.get(
        Uri.parse('${ApiService.baseUrl}/blocks'),
        headers: await authHeaders(),
      );
      final data = jsonDecode(res.body);
      if (data['success'] != true) return null;
      return List<Map<String, dynamic>>.from(data['data']);
    } catch (_) {
      return null;
    }
  }
}
