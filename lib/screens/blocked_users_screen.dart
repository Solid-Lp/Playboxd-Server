import 'package:flutter/material.dart';

import '../services/app_settings.dart';
import '../services/moderation_service.dart';
import '../services/review_events.dart';
import '../widgets/user_avatar.dart';

// Configurações → Usuários bloqueados: lista e desbloqueio
class BlockedUsersScreen extends StatefulWidget {
  const BlockedUsersScreen({super.key});

  @override
  State<BlockedUsersScreen> createState() => _BlockedUsersScreenState();
}

class _BlockedUsersScreenState extends State<BlockedUsersScreen> {
  final _settings = AppSettings();

  List<Map<String, dynamic>>? _blocks;
  bool _loading = true;
  bool _failed = false;
  final Set<int> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final blocks = await ModerationService.listBlocks();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (blocks != null) {
        _blocks = blocks;
        _failed = false;
      } else {
        _failed = _blocks == null;
      }
    });
  }

  Future<void> _unblock(Map<String, dynamic> user) async {
    final id = user['id'] as int;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _busy.add(id));

    final result = await ModerationService.unblockUser(id);
    if (!mounted) return;

    setState(() {
      _busy.remove(id);
      if (result.ok) _blocks?.removeWhere((b) => b['id'] == id);
    });
    messenger.showSnackBar(
      SnackBar(content: Text(result.ok ? '${user['username']} foi desbloqueado.' : result.message)),
    );
    if (result.ok) ReviewEvents().changed();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        return MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(_settings.fontScale)),
          child: Scaffold(
            backgroundColor: _settings.bgColor,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Icon(Icons.arrow_back, color: _settings.textColor, size: 24),
                        ),
                        const SizedBox(width: 16),
                        Text(
                          'Usuários bloqueados',
                          style: TextStyle(
                            color: _settings.accentColor,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      color: _settings.accentColor,
                      backgroundColor: _settings.cardColor,
                      onRefresh: _load,
                      child: _buildContent(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildContent() {
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: _settings.accentColor));
    }

    final blocks = _blocks ?? [];
    if (_failed || blocks.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(20),
        children: [
          const SizedBox(height: 40),
          Icon(
            _failed ? Icons.wifi_off : Icons.check_circle_outline,
            color: _settings.textColor.withValues(alpha: 0.3),
            size: 48,
          ),
          const SizedBox(height: 12),
          Text(
            _failed
                ? 'Não foi possível carregar. Puxe para tentar de novo.'
                : 'Você não bloqueou ninguém.',
            textAlign: TextAlign.center,
            style: TextStyle(color: _settings.mutedColor, fontSize: 15),
          ),
        ],
      );
    }

    return ListView.separated(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      itemCount: blocks.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final user = blocks[index];
        final busy = _busy.contains(user['id']);
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: _settings.cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _settings.borderColor),
          ),
          child: Row(
            children: [
              UserAvatar(
                username: (user['username'] ?? '').toString(),
                colorKey: user['avatar_color']?.toString(),
                size: 40,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  (user['username'] ?? '').toString(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _settings.textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _settings.accentColor),
                    )
                  : TextButton(
                      onPressed: () => _unblock(user),
                      child: Text(
                        'Desbloquear',
                        style: TextStyle(color: _settings.accentColor, fontWeight: FontWeight.bold),
                      ),
                    ),
            ],
          ),
        );
      },
    );
  }
}
