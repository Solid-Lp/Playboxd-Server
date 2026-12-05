import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../services/api_service.dart';
import '../services/app_settings.dart';
import '../services/current_user.dart';
import '../services/moderation_service.dart';
import '../services/review_events.dart';
import '../services/session_store.dart';
import '../widgets/cover_image.dart';
import '../widgets/refresh_error.dart';
import '../widgets/review_actions.dart';
import '../widgets/user_avatar.dart';
import 'game_details_screen.dart';
import 'my_reviews_screen.dart';

// Perfil de um jogador como os outros veem: avatar, biblioteca e reviews.
// Aberto ao tocar no avatar de uma review (inclusive na própria).
class PublicProfileScreen extends StatefulWidget {
  final int userId;
  // Nome e cor vindos da review: aparecem na hora, enquanto o resto carrega
  final String? username;
  final String? avatarColor;

  const PublicProfileScreen({
    super.key,
    required this.userId,
    this.username,
    this.avatarColor,
  });

  @override
  State<PublicProfileScreen> createState() => _PublicProfileScreenState();
}

class _PublicProfileScreenState extends State<PublicProfileScreen> {
  static const _reviewsLimit = 5;
  static const _tabs = ['Playing', 'Completed', 'Dropped'];
  static const _statuses = ['playing', 'completed', 'dropped'];
  static const _months = ['jan', 'fev', 'mar', 'abr', 'mai', 'jun', 'jul', 'ago', 'set', 'out', 'nov', 'dez'];

  final _settings = AppSettings();

  Map<String, dynamic>? _profile;
  bool _loading = true;
  String? _error;
  int _selectedTab = 0;

  @override
  void initState() {
    super.initState();
    _load();
    ReviewEvents().addListener(_onReviewsChanged);
  }

  @override
  void dispose() {
    ReviewEvents().removeListener(_onReviewsChanged);
    super.dispose();
  }

  void _onReviewsChanged() => _load();

  Future<void> _load({bool showErrors = false}) async {
    try {
      final token = await SessionStore.getToken();
      final res = await http.get(
        Uri.parse('${ApiService.baseUrl}/users/${widget.userId}/profile'),
        headers: {'Authorization': 'Bearer $token'},
      );
      final data = jsonDecode(res.body);
      if (!mounted) return;
      setState(() {
        if (data['success'] == true) {
          _profile = Map<String, dynamic>.from(data['data']);
          _error = null;
        } else if (_profile == null) {
          _error = data['message'] ?? 'Não foi possível abrir este perfil.';
        }
        _loading = false;
      });
    } catch (e) {
      debugPrint('Erro ao carregar perfil público: $e');
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (_profile == null) _error = 'Não foi possível abrir este perfil.';
      });
      if (showErrors) showRefreshError(context);
    }
  }

  String get _username => _profile?['username'] ?? widget.username ?? '';
  String? get _avatarColor =>
      _profile != null ? _profile!['avatar_color'] : widget.avatarColor;
  bool get _isMe => _profile?['is_me'] == true || CurrentUser().id == widget.userId;
  bool get _isPublic => _profile?['profile_public'] != false;
  // Você bloqueou este jogador: o servidor manda só nome e avatar
  bool get _blocked => _profile?['blocked'] == true;

  Future<void> _block() async {
    await confirmAndBlock(context, userId: widget.userId, username: _username);
  }

  Future<void> _unblock() async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await ModerationService.unblockUser(widget.userId);
    messenger.showSnackBar(
      SnackBar(content: Text(result.ok ? '$_username foi desbloqueado.' : result.message)),
    );
    // Recarrega este perfil e as listas de reviews
    if (result.ok) ReviewEvents().changed();
  }
  // Perfil privado de outra pessoa: o servidor não manda biblioteca nem reviews
  bool get _hidden => _profile != null && _profile!['library'] == null;

  List<Map<String, dynamic>> _list(String key) =>
      List<Map<String, dynamic>>.from(_profile?[key] ?? []);

  String _memberSince() {
    final date = DateTime.tryParse(_profile?['created_at']?.toString() ?? '');
    if (date == null) return '';
    return 'Membro desde ${_months[date.month - 1]}/${date.year}';
  }

  void _openGame(Map<String, dynamic> item) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => GameDetailsScreen(
          game: {
            'id': item['game_id'],
            'name': item['game_name'] ?? '',
            'rating': 0,
          },
          imageUrl: (item['cover_url'] ?? '').toString(),
        ),
      ),
    );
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
              child: RefreshIndicator(
                color: _settings.accentColor,
                backgroundColor: _settings.cardColor,
                onRefresh: () => _load(showErrors: true),
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildTopBar(),
                      _buildHeader(),
                      const SizedBox(height: 24),
                      ..._buildBody(),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: Icon(Icons.arrow_back, color: _settings.textColor, size: 24),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              _isMe ? 'Seu perfil público' : 'Perfil',
              style: TextStyle(
                color: _settings.accentColor,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          if (_profile != null && !_isMe)
            PopupMenuButton<String>(
              tooltip: 'Mais opções',
              color: _settings.cardColor,
              icon: Icon(Icons.more_vert, color: _settings.textColor),
              onSelected: (value) {
                if (value == 'report') {
                  showUserReportSheet(
                    context,
                    userId: widget.userId,
                    username: _username,
                    offerBlock: !_blocked,
                  );
                } else if (value == 'block') {
                  _block();
                } else {
                  _unblock();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'report',
                  child: Row(
                    children: [
                      Icon(Icons.flag_outlined, size: 18, color: _settings.textColor),
                      const SizedBox(width: 10),
                      Text('Denunciar $_username', style: TextStyle(color: _settings.textColor)),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: _blocked ? 'unblock' : 'block',
                  child: Row(
                    children: [
                      Icon(
                        _blocked ? Icons.lock_open : Icons.block,
                        size: 18,
                        color: _blocked ? _settings.textColor : const Color(0xFFFF4A4A),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        _blocked ? 'Desbloquear $_username' : 'Bloquear $_username',
                        style: TextStyle(
                          color: _blocked ? _settings.textColor : const Color(0xFFFF4A4A),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildHeader() {
    final text = _settings.textColor;
    return Center(
      child: Column(
        children: [
          UserAvatar(username: _username, colorKey: _avatarColor, size: 100),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              _username,
              textAlign: TextAlign.center,
              style: TextStyle(color: text, fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
          if (_memberSince().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_memberSince(), style: TextStyle(color: _settings.mutedColor, fontSize: 13)),
          ],
          // Aviso para o próprio usuário quando o perfil está privado
          if (_isMe && !_isPublic) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 14, color: _settings.mutedColor),
                const SizedBox(width: 6),
                Text(
                  'Privado: só você vê sua biblioteca',
                  style: TextStyle(color: _settings.mutedColor, fontSize: 12),
                ),
              ],
            ),
          ],
          if (_profile?['stats'] != null) ...[
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _statItem('${_profile!['stats']['games']}', 'JOGOS'),
                Container(
                  width: 1,
                  height: 36,
                  margin: const EdgeInsets.symmetric(horizontal: 36),
                  color: _settings.borderColor,
                ),
                _statItem('${_profile!['stats']['reviews']}', 'REVIEWS'),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _statItem(String value, String label) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(color: _settings.textColor, fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: _settings.textColor.withValues(alpha: 0.4),
            fontSize: 11,
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  List<Widget> _buildBody() {
    if (_loading && _profile == null) {
      return [
        Padding(
          padding: const EdgeInsets.only(top: 40),
          child: Center(child: CircularProgressIndicator(color: _settings.accentColor)),
        ),
      ];
    }
    if (_error != null && _profile == null) {
      return [_message(Icons.error_outline, _error!)];
    }
    if (_blocked) {
      return [
        _message(Icons.block, 'Você bloqueou $_username. Vocês não veem as reviews e o perfil um do outro.'),
        Center(
          child: TextButton.icon(
            onPressed: _unblock,
            icon: Icon(Icons.lock_open, color: _settings.accentColor),
            label: Text(
              'Desbloquear',
              style: TextStyle(color: _settings.accentColor, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ];
    }
    if (_hidden) {
      return [_message(Icons.lock_outline, 'Este perfil é privado')];
    }
    return [
      _buildLibrary(),
      const SizedBox(height: 32),
      _buildReviews(),
    ];
  }

  Widget _message(IconData icon, String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(28),
        decoration: BoxDecoration(
          color: _settings.cardColor,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: [
            Icon(icon, color: _settings.textColor.withValues(alpha: 0.3), size: 40),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: _settings.textColor.withValues(alpha: 0.6), fontSize: 15),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Text(
        title,
        style: TextStyle(color: _settings.textColor, fontSize: 20, fontWeight: FontWeight.bold),
      ),
    );
  }

  Widget _buildLibrary() {
    final status = _statuses[_selectedTab];
    final games = _list('library').where((g) => (g['status'] ?? 'playing') == status).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionTitle('Biblioteca'),
        const SizedBox(height: 14),
        _buildTabs(),
        const SizedBox(height: 16),
        if (games.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Nenhum jogo aqui.',
              style: TextStyle(color: _settings.textColor.withValues(alpha: 0.4), fontSize: 14),
            ),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: games.length,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 0.7,
            ),
            itemBuilder: (context, index) => _coverTile(games[index]),
          ),
      ],
    );
  }

  Widget _buildTabs() {
    final counts = _statuses
        .map((s) => _list('library').where((g) => (g['status'] ?? 'playing') == s).length)
        .toList();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: List.generate(_tabs.length, (i) {
          final active = _selectedTab == i;
          final color = active ? _settings.accentColor : _settings.mutedColor;
          return Flexible(
            child: GestureDetector(
              onTap: () => setState(() => _selectedTab = i),
              child: Container(
                margin: const EdgeInsets.only(right: 20),
                padding: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: active ? _settings.accentColor : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  '${_tabs[i]} (${counts[i]})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 14, fontWeight: FontWeight.w500),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _coverTile(Map<String, dynamic> game) {
    final cover = (game['cover_url'] ?? '').toString();
    return GestureDetector(
      onTap: () => _openGame(game),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: cover.isEmpty
            ? Container(
                color: _settings.cardColor,
                alignment: Alignment.center,
                padding: const EdgeInsets.all(8),
                child: Text(
                  game['game_name'] ?? '',
                  textAlign: TextAlign.center,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _settings.textColor, fontSize: 12),
                ),
              )
            : CoverImage(imageUrl: cover, fit: BoxFit.cover),
      ),
    );
  }

  Widget _buildReviews() {
    final reviews = _list('reviews');
    final title = _isMe ? 'Suas reviews' : 'Reviews de $_username';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Reviews',
                  style: TextStyle(color: _settings.textColor, fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              if (reviews.length > _reviewsLimit)
                GestureDetector(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => MyReviewsScreen(reviews: reviews, title: title),
                    ),
                  ),
                  child: Text(
                    'View All (${reviews.length})',
                    style: TextStyle(
                      color: _settings.accentColor,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        if (reviews.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Text(
              'Nenhuma review ainda.',
              style: TextStyle(color: _settings.textColor.withValues(alpha: 0.4), fontSize: 14),
            ),
          )
        else
          ...reviews
              .take(_reviewsLimit)
              .map((r) => buildMyReviewCard(context, r, _settings)),
      ],
    );
  }
}
