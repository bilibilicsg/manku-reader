import 'package:flutter/material.dart';

import '../data/repository.dart';
import '../design/design.dart';
import 'comic_cover.dart';

/// 通用漫画卡片：3:4 封面 + 双行标题 + 可选副标题（最新章节/进度）。
///
/// 用在横滑列表或网格里；父级需给出有界高度（网格单元或 SizedBox）。
/// 封面用 [ComicCover]，自带线路解析与失败回退。
class ComicCard extends StatelessWidget {
  const ComicCard({
    super.key,
    required this.title,
    this.cover = '',
    this.repository,
    this.lineId = 0,
    this.subtitle,
    this.onTap,
    this.badge,
    this.width,
  });

  final String title;
  final String cover;
  final ComicRepository? repository;
  final int lineId;
  final String? subtitle;
  final VoidCallback? onTap;

  /// 封面右下角的角标（如「更新到第 12 话」）。
  final String? badge;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final card = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Expanded(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: MankuRadius.card,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.35 : 0.07,
                  ),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                ComicCover(
                  url: cover,
                  repository: repository,
                  lineId: lineId,
                  borderRadius: MankuRadius.card,
                  fit: BoxFit.cover,
                ),
                if (badge != null && badge!.isNotEmpty)
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(8, 12, 8, 6),
                      decoration: const BoxDecoration(
                        borderRadius: BorderRadius.vertical(
                          bottom: Radius.circular(MankuRadius.md),
                        ),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Colors.black54],
                        ),
                      ),
                      child: Text(
                        badge!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 7),
        Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13,
            height: 1.25,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
        if (subtitle != null && subtitle!.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );

    return SizedBox(
      width: width,
      child: InkWell(
        onTap: onTap,
        borderRadius: MankuRadius.card,
        child: card,
      ),
    );
  }
}
