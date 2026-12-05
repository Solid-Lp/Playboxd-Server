import 'package:flutter/material.dart';

import 'user_avatar.dart';

class ReviewCard extends StatelessWidget {
  final String game;

  final String review;

  final String user;

  final String rating;

  // Cor do avatar de quem escreveu (null = inicial no estilo padrão)
  final String? avatarColor;

  final VoidCallback? onTap;

  // Toque no avatar ou no nome: abre o perfil de quem escreveu
  final VoidCallback? onUserTap;

  // Menu "⋮" (denunciar / bloquear); null esconde o botão (ex.: a própria review)
  final VoidCallback? onMoreTap;

  const ReviewCard({
    super.key,

    required this.game,

    required this.review,

    required this.user,

    required this.rating,

    this.avatarColor,

    this.onTap,

    this.onUserTap,

    this.onMoreTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
      width: 300,

      margin: const EdgeInsets.only(right: 18),

      padding: const EdgeInsets.all(20),

      decoration: BoxDecoration(
        color: const Color(0xFF111827),

        borderRadius: BorderRadius.circular(24),

        border: Border.all(color: Colors.white10),
      ),

      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,

        children: [
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: onUserTap ?? onTap,
                  child: Row(
                    children: [
                      UserAvatar(username: user, colorKey: avatarColor),

                      const SizedBox(width: 12),

                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,

                          children: [
                            Text(
                              user,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),

                            Text(
                              '⭐ $rating',

                              style: TextStyle(color: Colors.white.withOpacity(0.7)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              if (onMoreTap != null)
                IconButton(
                  onPressed: onMoreTap,
                  tooltip: 'Denunciar ou bloquear',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  icon: Icon(
                    Icons.more_vert,
                    color: Colors.white.withValues(alpha: 0.6),
                    size: 20,
                  ),
                ),
            ],
          ),

          const SizedBox(height: 20),

          Text(
            game,

            maxLines: 1,

            overflow: TextOverflow.ellipsis,

            style: const TextStyle(
              color: Colors.white,

              fontSize: 20,

              fontWeight: FontWeight.bold,
            ),
          ),

          const SizedBox(height: 12),

          Expanded(
            child: ClipRect(
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Colors.transparent],
                  stops: [0.75, 1.0],
                ).createShader(bounds),

                blendMode: BlendMode.dstIn,

                child: Text(
                  review,

                  overflow: TextOverflow.clip,

                  style: TextStyle(
                    color: Colors.white.withOpacity(0.75),

                    height: 1.5,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
