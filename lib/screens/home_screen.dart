import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../widgets/cover_image.dart';
import '../services/api_service.dart';
import '../services/app_settings.dart';
import '../services/current_user.dart';
import '../services/moderation_service.dart';
import '../services/review_events.dart';
import '../widgets/review_actions.dart';
import '../widgets/user_avatar.dart';

import '../widgets/game_grid_card.dart';
import '../widgets/game_horizontal_card.dart';
import '../widgets/refresh_error.dart';
import '../widgets/review_card.dart';
import '../widgets/section_title.dart';

import 'game_details_screen.dart';
import 'public_profile_screen.dart';
import 'search_screen.dart';
import 'top_rated_screen.dart';

class MainScreen extends StatefulWidget {
  final VoidCallback? onProfileTap;

  const MainScreen({super.key, this.onProfileTap});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  List popularGames = [];
  List newReleases = [];
  List popularReviews = [];
  List topRated = [];
  // Cartaz do topo: lançamento recente mais aguardado (rota /featured-game)
  Map<String, dynamic>? featuredGame;

  bool loading = true;
  // Servidor grátis do Render "dorme": avisa quando demora e permite tentar de novo
  bool slowServer = false;
  bool loadFailed = false;
  Timer? _slowTimer;
  final _settings = AppSettings();

  // Tempo máximo esperando o servidor acordar
  static const _requestTimeout = Duration(seconds: 75);

  @override
  void initState() {
    super.initState();
    fetchData();
    // Review nova/editada/apagada: atualiza Top Rated e Popular Reviews em segundo plano
    ReviewEvents().addListener(_onReviewsChanged);
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    ReviewEvents().removeListener(_onReviewsChanged);
    super.dispose();
  }

  // Botão "Tentar novamente" da tela de erro
  void _retry() {
    setState(() {
      loading = true;
      loadFailed = false;
      slowServer = false;
    });
    fetchData();
  }

  void _onReviewsChanged() => fetchData();

  // Também usado pelo "puxar para atualizar": se algo falhar, mantém o que já estava na tela
  Future<void> fetchData({bool showErrors = false}) async {
    // No primeiro carregamento, depois de 8 s mostra que o servidor está acordando
    if (loading) {
      _slowTimer?.cancel();
      _slowTimer = Timer(const Duration(seconds: 8), () {
        if (mounted && loading) setState(() => slowServer = true);
      });
    }
    try {
      // Com o token, o servidor esconde as reviews de usuários bloqueados
      final authHeaders = await ModerationService.authHeaders();
      final responses = await Future.wait([
        http.get(Uri.parse('${ApiService.baseUrl}/popular-games')),
        http.get(Uri.parse('${ApiService.baseUrl}/new-releases')),
        http.get(Uri.parse('${ApiService.baseUrl}/reviews/popular'), headers: authHeaders),
        http.get(Uri.parse('${ApiService.baseUrl}/top-rated')),
        http.get(Uri.parse('${ApiService.baseUrl}/featured-game')),
      ]).timeout(_requestTimeout);

      final popularData = jsonDecode(responses[0].body);
      final releasesData = jsonDecode(responses[1].body);
      final reviewsData = jsonDecode(responses[2].body);
      final topRatedData = jsonDecode(responses[3].body);
      // Destaque é opcional: se falhar, o cartaz usa o primeiro dos populares
      Map<String, dynamic>? featuredData;
      try {
        featuredData = jsonDecode(responses[4].body);
      } catch (_) {}

      if (popularData['success'] != true) {
        debugPrint('Erro em /popular-games: ${popularData['error']}');
      }
      if (releasesData['success'] != true) {
        debugPrint('Erro em /new-releases: ${releasesData['error']}');
      }

      if (!mounted) return;
      setState(() {
        if (popularData['success'] == true) popularGames = popularData['data'] ?? [];
        if (releasesData['success'] == true) newReleases = releasesData['data'] ?? [];
        if (reviewsData['success'] == true) popularReviews = reviewsData['data'] ?? [];
        if (topRatedData['success'] == true) topRated = topRatedData['data'] ?? [];
        if (featuredData?['success'] == true && featuredData?['data'] is Map) {
          featuredGame = Map<String, dynamic>.from(featuredData!['data']);
        }
        loading = false;
        slowServer = false;
        loadFailed = popularGames.isEmpty && newReleases.isEmpty;
      });
      _slowTimer?.cancel();
    } catch (e) {
      debugPrint('Erro ao buscar dados da Home: $e');
      _slowTimer?.cancel();
      if (!mounted) return;
      setState(() {
        loading = false;
        slowServer = false;
        // Sem nada para mostrar: troca a rodinha pela tela de "Tentar novamente"
        loadFailed = popularGames.isEmpty && newReleases.isEmpty;
      });
      if (showErrors) showRefreshError(context);
    }
  }

  String getImage(dynamic game) {
    if (game['cover'] == null) return '';
    return 'https:${game['cover']['url']}'.replaceAll('t_thumb', 't_1080p');
  }

  Future<void> _openVLibras() async {
    final appUri = Uri.parse('vlibras://');
    final webUri = Uri.parse('https://vlibras.gov.br/');
    if (await canLaunchUrl(appUri)) {
      await launchUrl(appUri);
    } else {
      await launchUrl(webUri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _settings,
      builder: (context, _) {
        final text = _settings.textColor;
        final muted = _settings.mutedColor;
        final accent = _settings.accentColor;
        final card = _settings.cardColor;
        final border = _settings.borderColor;

        if (loading) return _buildLoading(text, accent);
        if (loadFailed) return _buildLoadError(text, accent);

        return SafeArea(
              child: RefreshIndicator(
                color: accent,
                backgroundColor: card,
                onRefresh: () => fetchData(showErrors: true),
                child: SingleChildScrollView(
                // Permite puxar mesmo quando o conteúdo cabe na tela
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    buildHeader(text, accent),
                    const SizedBox(height: 20),

                    buildHeroBanner(text, accent, card, border),
                    const SizedBox(height: 32),

                    SectionTitle(title: 'NEW RELEASES', color: text),
                    const SizedBox(height: 16),
                    buildNewReleases(),
                    const SizedBox(height: 32),

                    SectionTitle(title: 'POPULAR REVIEWS', color: text),
                    const SizedBox(height: 16),
                    buildPopularReviews(muted, card, border),
                    const SizedBox(height: 32),

                    buildTopRatedHeader(text, accent),
                    const SizedBox(height: 16),
                    buildTopRated(text, muted, accent, card, border),
                    const SizedBox(height: 32),

                    SectionTitle(title: 'POPULAR GAMES', color: text),
                    const SizedBox(height: 16),
                    buildPopularGames(),
                    const SizedBox(height: 40),
                  ],
                ),
                ),
              ),
            );
      },
    );
  }

  Widget _buildLoading(Color text, Color accent) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: accent),
            if (slowServer) ...[
              const SizedBox(height: 24),
              Text(
                'O servidor está acordando...',
                textAlign: TextAlign.center,
                style: TextStyle(color: text, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Isso pode levar até 1 minuto na primeira vez.',
                textAlign: TextAlign.center,
                style: TextStyle(color: text.withValues(alpha: 0.6), fontSize: 14),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLoadError(Color text, Color accent) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.wifi_off_rounded, size: 56, color: text.withValues(alpha: 0.4)),
            const SizedBox(height: 16),
            Text(
              'Não foi possível carregar os jogos',
              textAlign: TextAlign.center,
              style: TextStyle(color: text, fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Verifique sua conexão e tente de novo.',
              textAlign: TextAlign.center,
              style: TextStyle(color: text.withValues(alpha: 0.6), fontSize: 14),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: _retry,
              icon: const Icon(Icons.refresh),
              label: const Text('TENTAR NOVAMENTE', style: TextStyle(fontWeight: FontWeight.bold)),
              style: ElevatedButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: _settings.accentTextColor,
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget buildHeader(Color text, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'PLAYBOXD',
            style: TextStyle(
              color: accent,
              fontSize: 30,
              fontWeight: FontWeight.bold,
              letterSpacing: 1,
            ),
          ),
          Row(
            children: [
              GestureDetector(
                onTap: _openVLibras,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: accent.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.sign_language, color: accent, size: 18),
                      const SizedBox(width: 6),
                      Text(
                        'LIBRAS',
                        style: TextStyle(
                          color: accent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              IconButton(
                onPressed: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SearchScreen()),
                  );
                },
                icon: Icon(Icons.search, color: text),
              ),
              GestureDetector(
                onTap: widget.onProfileTap,
                child: ListenableBuilder(
                  listenable: CurrentUser(),
                  builder: (context, _) => UserAvatar(
                    username: CurrentUser().username,
                    colorKey: CurrentUser().avatarColor,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget buildTopRatedHeader(Color text, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'TOP RATED BY COMMUNITY',
            style: TextStyle(
              color: text,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
          GestureDetector(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const TopRatedScreen()),
              );
            },
            child: Row(
              children: [
                Text(
                  'Ver todos',
                  style: TextStyle(
                    color: accent,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.arrow_forward, color: accent, size: 16),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget buildHeroBanner(Color text, Color accent, Color card, Color border) {
    // Lançamento em destaque; sem ele, o jogo mais bem avaliado dos populares
    final game = featuredGame ?? (popularGames.isNotEmpty ? popularGames.first : null);
    if (game == null) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => GameDetailsScreen(
              game: game,
              imageUrl: getImage(game),
            ),
          ),
        ),
        child: ClipRRect(
        borderRadius: BorderRadius.circular(30),
        // Capa por baixo do degradê (CoverImage também funciona no navegador)
        child: Stack(
          children: [
            Positioned.fill(
              child: CoverImage(imageUrl: getImage(game), fit: BoxFit.cover),
            ),
          Container(
            constraints: const BoxConstraints(minHeight: 520),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Colors.black.withOpacity(0.95),
                  Colors.black.withOpacity(0.15),
                ],
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    game['name'] ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 38,
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 14),

                  Text(
                    game['summary'] ?? '',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: text.withOpacity(0.8),
                      height: 1.5,
                      fontSize: 15,
                    ),
                  ),
                ],
              ),
            ),
          ),
          ],
        ),
      ),
      ),
    );
  }

  Widget buildNewReleases() {
    return SizedBox(
      height: 260,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: newReleases.length,
        itemBuilder: (context, index) {
          final game = newReleases[index];
          return GameHorizontalCard(game: game, imageUrl: getImage(game));
        },
      ),
    );
  }

  Widget buildPopularReviews(Color muted, Color card, Color border) {
    if (popularReviews.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Text(
            'Nenhuma review ainda.',
            style: TextStyle(color: muted.withOpacity(0.6), fontSize: 14),
          ),
        ),
      );
    }

    return SizedBox(
      height: 210,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        itemCount: popularReviews.length,
        itemBuilder: (context, index) {
          final review = popularReviews[index];
          return ReviewCard(
            game: review['game_name'] ?? '',
            review: review['review_text'] ?? '',
            user: review['username'] ?? '',
            rating: (review['rating'] ?? '0').toString(),
            avatarColor: review['avatar_color']?.toString(),
            onMoreTap: review['user_id'] is int && !CurrentUser().isMine(review)
                ? () => showReviewActions(
                      context,
                      reviewId: review['id'] is int ? review['id'] : null,
                      userId: review['user_id'],
                      username: (review['username'] ?? '').toString(),
                    )
                : null,
            onUserTap: review['user_id'] is int
                ? () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PublicProfileScreen(
                          userId: review['user_id'],
                          username: review['username']?.toString(),
                          avatarColor: review['avatar_color']?.toString(),
                        ),
                      ),
                    )
                : null,
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GameDetailsScreen(
                  game: {
                    'id': review['game_id'],
                    'name': review['game_name'] ?? '',
                    'rating': 0,
                  },
                  imageUrl: (review['cover_url'] ?? '').toString(),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget buildTopRated(
    Color text,
    Color muted,
    Color accent,
    Color card,
    Color border,
  ) {
    if (topRated.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: border),
          ),
          child: Text(
            'Nenhum jogo avaliado ainda.',
            style: TextStyle(color: muted.withOpacity(0.6), fontSize: 14),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: List.generate(topRated.length > 5 ? 5 : topRated.length, (
          index,
        ) {
          final game = topRated[index];
          final avgRating = double.tryParse(game['avg_rating'].toString()) ?? 0;
          final reviewCount = game['review_count'] ?? 0;
          final coverUrl = game['cover_url'] ?? '';

          return GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GameDetailsScreen(
                  game: {
                    'id': game['game_id'],
                    'name': game['game_name'] ?? '',
                    'rating': 0,
                  },
                  imageUrl: coverUrl.toString(),
                ),
              ),
            ),
            child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: card,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: border),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '#${index + 1}',
                    style: TextStyle(
                      color: index == 0 ? accent : muted,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child:
                      coverUrl.isNotEmpty
                          ? CoverImage(
                            imageUrl: coverUrl,
                            width: 48,
                            height: 60,
                            fit: BoxFit.cover,
                            errorWidget:
                                (_, __, ___) => _coverPlaceholder(card, muted),
                          )
                          : _coverPlaceholder(card, muted),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        game['game_name'] ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: text,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$reviewCount ${reviewCount == 1 ? 'review' : 'reviews'}',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF39FF14).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFF39FF14).withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.star,
                        color: Color(0xFF39FF14),
                        size: 14,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        avgRating.toStringAsFixed(1),
                        style: const TextStyle(
                          color: Color(0xFF39FF14),
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            ),
          );
        }),
      ),
    );
  }

  Widget _coverPlaceholder(Color card, Color muted) {
    return Container(
      width: 48,
      height: 60,
      color: card,
      child: Icon(
        Icons.videogame_asset_outlined,
        color: muted.withOpacity(0.9),
        size: 20,
      ),
    );
  }

  Widget buildPopularGames() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: GridView.builder(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        itemCount: popularGames.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: 0.72,
        ),
        itemBuilder: (context, index) {
          final game = popularGames[index];
          return GameGridCard(game: game, imageUrl: getImage(game));
        },
      ),
    );
  }
}
