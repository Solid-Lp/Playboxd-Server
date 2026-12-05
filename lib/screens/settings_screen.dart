import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_service.dart';
import '../services/session_store.dart';

import '../services/app_settings.dart';
import '../services/current_user.dart';
import '../widgets/user_avatar.dart';
import 'blocked_users_screen.dart';
import 'choose_avatar_screen.dart';
import 'choose_username_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _settings = AppSettings();
  bool _savingVisibility = false;

  // Liga/desliga o perfil público no servidor; se falhar, a chave volta como estava
  Future<void> _setProfilePublic(bool value) async {
    if (_savingVisibility) return;
    final previous = CurrentUser().profilePublic;
    setState(() => _savingVisibility = true);
    await CurrentUser().setProfilePublic(value);
    try {
      final token = await SessionStore.getToken();
      final res = await http.patch(
        Uri.parse('${ApiService.baseUrl}/profile/visibility'),
        headers: {
          'Authorization': 'Bearer $token',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'profile_public': value}),
      );
      final data = jsonDecode(res.body);
      if (data['success'] != true) throw Exception(data['message'] ?? 'Erro');
    } catch (e) {
      debugPrint('Erro ao mudar visibilidade do perfil: $e');
      await CurrentUser().setProfilePublic(previous);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Não foi possível mudar a visibilidade. Tente novamente.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _savingVisibility = false);
    }
  }

  String _username = '';

  @override
  void initState() {
    super.initState();
    _loadUsername();
  }

  Future<void> _loadUsername() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) setState(() => _username = prefs.getString('username') ?? '');
  }

  Future<void> _editUsername() async {
    final newName = await Navigator.push<String>(
      context,
      MaterialPageRoute(
        builder: (_) => ChooseUsernameScreen(
          initialUsername: _username,
          onboarding: false,
        ),
      ),
    );
    if (newName != null && mounted) setState(() => _username = newName);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final bg = _settings.bgColor;
        final card = _settings.cardColor;
        final text = _settings.textColor;
        final muted = _settings.mutedColor;
        final border = _settings.borderColor;
        final accent = _settings.accentColor;

        return Scaffold(
          backgroundColor: bg,
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [

                // Header
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                  child: Row(
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Icon(Icons.arrow_back, color: text, size: 24),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        'Configurações',
                        style: TextStyle(
                          color: accent,
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [

                        // Seção Conta
                        Text(
                          'CONTA',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),

                        const SizedBox(height: 12),

                        _buildUsernameTile(
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                          accentColor: accent,
                        ),

                        const SizedBox(height: 12),

                        _buildAvatarTile(
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                        ),

                        const SizedBox(height: 12),

                        ListenableBuilder(
                          listenable: CurrentUser(),
                          builder: (context, _) => _buildToggleTile(
                            icon: Icons.public,
                            title: 'Perfil público',
                            subtitle: 'Outros jogadores podem ver sua biblioteca e suas reviews no seu perfil. '
                                'Suas reviews continuam aparecendo na página de cada jogo.',
                            value: CurrentUser().profilePublic,
                            onChanged: _setProfilePublic,
                            cardColor: card,
                            textColor: text,
                            mutedColor: muted,
                            borderColor: border,
                            accentColor: accent,
                          ),
                        ),

                        const SizedBox(height: 12),

                        _buildBlockedUsersTile(
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                          accentColor: accent,
                        ),

                        const SizedBox(height: 32),

                        // Seção Acessibilidade
                        Text(
                          'ACESSIBILIDADE',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),

                        const SizedBox(height: 12),

                        // Alto Contraste
                        _buildToggleTile(
                          icon: Icons.contrast,
                          title: 'Alto Contraste',
                          subtitle: 'Fundo branco com texto escuro para melhor leitura',
                          value: _settings.highContrast,
                          onChanged: _settings.setHighContrast,
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                          accentColor: accent,
                        ),

                        const SizedBox(height: 12),

                        // Tamanho de Fonte
                        _buildFontScaleTile(
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                          accentColor: accent,
                        ),

                        const SizedBox(height: 32),

                        // Preview
                        Text(
                          'PRÉVIA',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),

                        const SizedBox(height: 12),

                        _buildPreview(
                          cardColor: card,
                          textColor: text,
                          mutedColor: muted,
                          borderColor: border,
                          accentColor: accent,
                        ),

                        const SizedBox(height: 32),

                        // Seção Sobre (a Google Play exige a política acessível no app)
                        Text(
                          'SOBRE',
                          style: TextStyle(
                            color: accent,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.5,
                          ),
                        ),

                        const SizedBox(height: 12),

                        for (final link in _aboutLinks) ...[
                          _buildLinkTile(
                            icon: link.$1,
                            title: link.$2,
                            subtitle: link.$3,
                            url: link.$4,
                            cardColor: card,
                            textColor: text,
                            mutedColor: muted,
                            borderColor: border,
                            accentColor: accent,
                          ),
                          const SizedBox(height: 12),
                        ],

                        // Crédito exigido pelos termos da IGDB
                        Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 8),
                          child: Text(
                            'Informações, capas e notas dos jogos fornecidas pela IGDB.com. '
                            'Nomes e marcas pertencem aos seus respectivos donos.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: muted, fontSize: 12, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildUsernameTile({
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    return GestureDetector(
      onTap: _editUsername,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.person_outline, color: accentColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nome de usuário',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _username,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: mutedColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: mutedColor),
          ],
        ),
      ),
    );
  }

  // (ícone, título, legenda, endereço)
  static const _aboutLinks = [
    (Icons.description_outlined, 'Termos de Uso', 'Regras da comunidade e da sua conta', '${ApiService.baseUrl}/terms'),
    (Icons.privacy_tip_outlined, 'Política de Privacidade', 'Quais dados usamos e por quê', '${ApiService.baseUrl}/privacy'),
    (Icons.child_care_outlined, 'Segurança infantil', 'Nossos padrões e como denunciar', '${ApiService.baseUrl}/child-safety'),
    (Icons.sports_esports_outlined, 'Dados dos jogos: IGDB', 'Base de dados de jogos usada pelo app', 'https://www.igdb.com'),
  ];

  Future<void> _openLink(String url) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (!ok) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Não foi possível abrir o link.')),
      );
    }
  }

  Widget _buildLinkTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required String url,
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    return GestureDetector(
      onTap: () => _openLink(url),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: accentColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: textColor, fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 3),
                  Text(subtitle, style: TextStyle(color: mutedColor, fontSize: 12)),
                ],
              ),
            ),
            Icon(Icons.open_in_new, color: mutedColor, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _buildBlockedUsersTile({
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const BlockedUsersScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.block, color: accentColor, size: 20),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Usuários bloqueados',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Veja quem você bloqueou e desbloqueie',
                    style: TextStyle(color: mutedColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: mutedColor),
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarTile({
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
  }) {
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const ChooseAvatarScreen()),
      ),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          children: [
            ListenableBuilder(
              listenable: CurrentUser(),
              builder: (context, _) => UserAvatar(
                username: _username,
                colorKey: CurrentUser().avatarColor,
                size: 40,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Avatar',
                    style: TextStyle(
                      color: textColor,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Inicial do nome ou uma cor',
                    style: TextStyle(color: mutedColor, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: mutedColor),
          ],
        ),
      ),
    );
  }

  Widget _buildToggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required Function(bool) onChanged,
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: accentColor.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accentColor, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: mutedColor,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: accentColor,
          ),
        ],
      ),
    );
  }

  Widget _buildFontScaleTile({
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    final scale = _settings.fontScale;
    String scaleLabel = 'Normal';
    if (scale <= 0.85) scaleLabel = 'Pequeno';
    else if (scale >= 1.3) scaleLabel = 'Grande';
    else if (scale >= 1.15) scaleLabel = 'Médio+';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(Icons.text_fields, color: accentColor, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Tamanho da Fonte',
                      style: TextStyle(
                        color: textColor,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      scaleLabel,
                      style: TextStyle(color: mutedColor, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Text('A', style: TextStyle(color: mutedColor, fontSize: 12)),
              Expanded(
                child: Slider(
                  value: scale,
                  min: 0.85,
                  max: 1.3,
                  divisions: 3,
                  activeColor: accentColor,
                  inactiveColor: accentColor.withOpacity(0.2),
                  onChanged: (v) => _settings.setFontScale(
                    [0.85, 1.0, 1.15, 1.3].reduce(
                      (a, b) => (a - v).abs() < (b - v).abs() ? a : b,
                    ),
                  ),
                ),
              ),
              Text('A', style: TextStyle(color: textColor, fontSize: 18, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreview({
    required Color cardColor,
    required Color textColor,
    required Color mutedColor,
    required Color borderColor,
    required Color accentColor,
  }) {
    final scale = _settings.fontScale;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'PLAYBOXD',
            style: TextStyle(
              color: accentColor,
              fontSize: 22 * scale,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Exemplo de título de jogo',
            style: TextStyle(
              color: textColor,
              fontSize: 16 * scale,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Texto de descrição e informações secundárias do aplicativo.',
            style: TextStyle(
              color: mutedColor,
              fontSize: 13 * scale,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: accentColor,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              'BOTÃO DE EXEMPLO',
              style: TextStyle(
                color: _settings.accentTextColor,
                fontSize: 13 * scale,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ],
      ),
    );
  }
}