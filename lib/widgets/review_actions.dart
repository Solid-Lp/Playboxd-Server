import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../services/moderation_service.dart';
import '../services/review_events.dart';

// Menu "⋮" das reviews de outros jogadores: denunciar a review ou bloquear
// quem escreveu. Depois de bloquear, avisa as telas para recarregar.
Future<void> showReviewActions(
  BuildContext context, {
  required int? reviewId,
  required int userId,
  required String username,
}) async {
  final settings = AppSettings();

  final action = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: settings.cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (reviewId != null)
              ListTile(
                leading: Icon(Icons.flag_outlined, color: settings.textColor),
                title: Text('Denunciar review', style: TextStyle(color: settings.textColor)),
                subtitle: Text(
                  'Conteúdo ofensivo, assédio, spam ou spoiler',
                  style: TextStyle(color: settings.mutedColor, fontSize: 12),
                ),
                onTap: () => Navigator.pop(sheetContext, 'report'),
              ),
            ListTile(
              leading: const Icon(Icons.block, color: Color(0xFFFF4A4A)),
              title: Text(
                'Bloquear $username',
                style: const TextStyle(color: Color(0xFFFF4A4A)),
              ),
              subtitle: Text(
                'Vocês deixam de ver as reviews e o perfil um do outro',
                style: TextStyle(color: settings.mutedColor, fontSize: 12),
              ),
              onTap: () => Navigator.pop(sheetContext, 'block'),
            ),
          ],
        ),
      ),
    ),
  );

  if (!context.mounted || action == null) return;

  if (action == 'report' && reviewId != null) {
    await showReportSheet(context, reviewId: reviewId, userId: userId, username: username);
  } else if (action == 'block') {
    await confirmAndBlock(context, userId: userId, username: username);
  }
}

// Escolha do motivo + detalhes opcionais
Future<void> showReportSheet(
  BuildContext context, {
  required int reviewId,
  required int userId,
  required String username,
}) async {
  final settings = AppSettings();
  final messenger = ScaffoldMessenger.of(context);

  final result = await showModalBottomSheet<ModerationResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: settings.cardColor,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _ReportSheet(reviewId: reviewId),
  );

  if (result == null || !context.mounted) return;

  if (result.hidden) ReviewEvents().changed();

  messenger.showSnackBar(
    SnackBar(
      content: Text(result.message),
      action: result.ok
          ? SnackBarAction(
              label: 'Bloquear',
              onPressed: () {
                if (context.mounted) {
                  confirmAndBlock(context, userId: userId, username: username);
                }
              },
            )
          : null,
    ),
  );
}

class _ReportSheet extends StatefulWidget {
  final int reviewId;

  const _ReportSheet({required this.reviewId});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  final _settings = AppSettings();
  final _details = TextEditingController();
  String? _reason;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_reason == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });

    final result = await ModerationService.reportReview(
      widget.reviewId,
      _reason!,
      _details.text.trim(),
    );
    if (!mounted) return;

    // "Já denunciou" também fecha a tela: não há o que corrigir
    if (result.ok || result.message.contains('já denunciou')) {
      Navigator.pop(context, result);
    } else {
      setState(() {
        _sending = false;
        _error = result.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = _settings.textColor;
    final muted = _settings.mutedColor;
    final accent = _settings.accentColor;

    return Padding(
      // Sobe junto com o teclado
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Denunciar review',
                style: TextStyle(color: text, fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 6),
              Text(
                'Quem escreveu não fica sabendo quem denunciou. A moderação analisa todas as denúncias.',
                style: TextStyle(color: muted, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 12),
              RadioGroup<String>(
                groupValue: _reason,
                onChanged: (v) {
                  if (!_sending) setState(() => _reason = v);
                },
                child: Column(
                  children: ModerationService.reportReasons.entries
                      .map(
                        (e) => RadioListTile<String>(
                          value: e.key,
                          activeColor: accent,
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(e.value, style: TextStyle(color: text, fontSize: 15)),
                        ),
                      )
                      .toList(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _details,
                enabled: !_sending,
                maxLength: 500,
                maxLines: 3,
                minLines: 1,
                style: TextStyle(color: text),
                decoration: InputDecoration(
                  hintText: 'Detalhes (opcional)',
                  hintStyle: TextStyle(color: muted),
                  counterStyle: TextStyle(color: muted),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: _settings.borderColor),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: BorderSide(color: accent),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 4),
                Text(_error!, style: const TextStyle(color: Color(0xFFFF4A4A), fontSize: 13)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _reason == null || _sending ? null : _send,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.black,
                    disabledBackgroundColor: accent.withValues(alpha: 0.3),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: _sending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                        )
                      : const Text(
                          'Enviar denúncia',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// Confirma e bloqueia. Retorna true se bloqueou.
Future<bool> confirmAndBlock(
  BuildContext context, {
  required int userId,
  required String username,
}) async {
  final settings = AppSettings();
  final messenger = ScaffoldMessenger.of(context);

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      backgroundColor: settings.cardColor,
      title: Text('Bloquear $username?', style: TextStyle(color: settings.textColor)),
      content: Text(
        'Vocês deixam de ver as reviews e o perfil um do outro. '
        '$username não é avisado. Você pode desbloquear em Configurações → Usuários bloqueados.',
        style: TextStyle(color: settings.mutedColor, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: Text('Cancelar', style: TextStyle(color: settings.mutedColor)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text(
            'Bloquear',
            style: TextStyle(color: Color(0xFFFF4A4A), fontWeight: FontWeight.bold),
          ),
        ),
      ],
    ),
  );

  if (confirmed != true) return false;

  final result = await ModerationService.blockUser(userId);
  messenger.showSnackBar(
    SnackBar(content: Text(result.ok ? '$username foi bloqueado.' : result.message)),
  );
  if (result.ok) ReviewEvents().changed();
  return result.ok;
}
