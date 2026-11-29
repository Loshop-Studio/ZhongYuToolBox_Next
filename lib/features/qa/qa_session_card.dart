import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/storage/image_cache_manager.dart';
import '../../core/util/urls.dart';
import '../../data/models/quora.dart';
import '../../shared/widgets/user_avatar.dart';

/// 问答问题卡片：普通列表、收藏列表、图片搜索结果共用。
class QaSessionCard extends StatelessWidget {
  const QaSessionCard({
    super.key,
    required this.session,
    required this.onTap,
    this.collected,
    this.onToggleCollect,
    this.selecting = false,
    this.selected = false,
    this.onLongPress,
    this.onSecondaryTap,
  });

  final QuoraSession session;
  final VoidCallback onTap;

  /// 传入 onToggleCollect 时显示右上角收藏按钮。
  final bool? collected;
  final VoidCallback? onToggleCollect;

  /// 多选模式：右上角显示勾选标记，点击由调用方改成「切换选中」。
  final bool selecting;
  final bool selected;

  /// 移动端长按 / 桌面端右击卡片时切换多选。
  final VoidCallback? onLongPress;
  final VoidCallback? onSecondaryTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final showStar = !selecting && onToggleCollect != null;
    return Card(
      // MD3 未读态：卡片用稍高的 tonal surface，标题加粗 + 小圆点。
      // 多选选中态用 secondaryContainer + 主色描边区分。
      color: selected && selecting
          ? scheme.secondaryContainer
          : (session.unRead ? scheme.surfaceContainerHigh : null),
      shape: selecting
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected ? scheme.primary : Colors.transparent,
                width: 1.5,
              ),
            )
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        onSecondaryTap: onSecondaryTap,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 只有顶部一行给收藏按钮让位，摘要和封面仍占满整宽。
                  Padding(
                    padding: EdgeInsets.only(
                      right: showStar || selecting ? 36 : 0,
                    ),
                    child: Row(
                      children: [
                        UserAvatar(
                          name: session.askUserName,
                          photo: session.askUserPhoto,
                          radius: 14,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            session.askUserName.isEmpty
                                ? '匿名提问'
                                : session.askUserName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                        if (session.unRead)
                          Semantics(
                            label: '未读',
                            child: Icon(
                              Icons.circle,
                              size: 8,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        if (session.topicName.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              session.topicName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    session.summary.isEmpty ? '无标题' : session.summary,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: session.unRead ? FontWeight.w600 : null,
                    ),
                  ),
                  if (session.snapshot.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    // 封面跟随整张卡片进入会话，不在列表页触发图片查看。
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: imageDisplayUrl(
                          absoluteOssUrl(session.snapshot),
                        ),
                        cacheManager: ZyImageCacheManager.instance,
                        height: 100,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorWidget: (_, _, _) => const SizedBox.shrink(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (showStar)
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  tooltip: collected == true ? '取消收藏' : '收藏',
                  onPressed: onToggleCollect,
                  visualDensity: VisualDensity.compact,
                  constraints: const BoxConstraints.tightFor(
                    width: 36,
                    height: 36,
                  ),
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    collected == true ? Icons.star : Icons.star_border,
                    size: 20,
                    color: collected == true ? theme.colorScheme.primary : null,
                  ),
                ),
              ),
            if (selecting)
              Positioned(
                top: 8,
                right: 8,
                child: Icon(
                  selected ? Icons.check_circle : Icons.radio_button_unchecked,
                  size: 20,
                  color: selected ? scheme.primary : scheme.outlineVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
