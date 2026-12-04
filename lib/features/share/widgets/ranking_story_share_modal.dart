import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/config/web_urls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/instagram_share_helper.dart';
import '../../../shared/widgets/wh_alert.dart';
import '../../../shared/widgets/wh_button.dart';
import '../../rankings/models/ranking_stack.dart';
import 'ranking_story_card.dart';

/// Interactive 9:16 Instagram Story modal for sharing a single Ranking Stack
/// as either a numbered Leaderboard or a Poster Collage.
class RankingStoryShareModal extends StatefulWidget {
  final RankingStack stack;
  final List<RankedItem> items;
  final String? ownerDisplayName;
  final String? ownerUsername;
  final String? ownerAvatarUrl;

  const RankingStoryShareModal({
    super.key,
    required this.stack,
    required this.items,
    this.ownerDisplayName,
    this.ownerUsername,
    this.ownerAvatarUrl,
  });

  static Future<void> show(
    BuildContext context, {
    required RankingStack stack,
    List<RankedItem>? items,
    String? ownerDisplayName,
    String? ownerUsername,
    String? ownerAvatarUrl,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => RankingStoryShareModal(
        stack: stack,
        items: items ?? stack.items,
        ownerDisplayName: ownerDisplayName,
        ownerUsername: ownerUsername,
        ownerAvatarUrl: ownerAvatarUrl,
      ),
    );
  }

  @override
  State<RankingStoryShareModal> createState() => _RankingStoryShareModalState();
}

class _RankingStoryShareModalState extends State<RankingStoryShareModal> {
  final GlobalKey _repaintBoundaryKey = GlobalKey();
  RankingShareStyle _style = RankingShareStyle.leaderboard;
  bool _isGenerating = false;

  String get _shareUrl {
    if (widget.stack.userId.isNotEmpty) {
      return WebUrls.userRankings(widget.stack.userId, stackId: widget.stack.id);
    }
    return WebUrls.rankingStack(widget.stack.id);
  }

  String get _shareText => buildRankingLeaderboardShareText(
        stackName: widget.stack.name,
        items: widget.items,
        shareUrl: _shareUrl,
        ownerDisplayName: widget.ownerDisplayName,
        ownerUsername: widget.ownerUsername,
      );

  Future<void> _shareToStory() async {
    if (_isGenerating) return;

    setState(() => _isGenerating = true);
    HapticFeedback.mediumImpact();

    try {
      // Wait for end of frame in case the user just switched Leaderboard <-> Collage
      await WidgetsBinding.instance.endOfFrame;

      final boundary = _repaintBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;

      if (boundary == null) {
        await Share.share(_shareText, subject: 'WatchersHive: ${widget.stack.name}');
        return;
      }

      // 360x640 * 3.0 = exact 1080x1920 9:16 Instagram Story PNG
      final ui.Image image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);

      if (byteData == null) {
        await Share.share(_shareText, subject: 'WatchersHive: ${widget.stack.name}');
        return;
      }

      final pngBytes = byteData.buffer.asUint8List();
      final tempDir = await getTemporaryDirectory();
      final slug = widget.stack.name
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
          .replaceAll(RegExp(r'^-|-$'), '');
      final safeSlug = slug.isEmpty ? 'stack' : slug;
      final filePath =
          '${tempDir.path}/watchershive_ranking_${safeSlug}_${DateTime.now().millisecondsSinceEpoch}.png';
      final file = File(filePath);
      await file.writeAsBytes(pngBytes, flush: true);

      // Copy link to clipboard so the user can paste into Instagram's Link Sticker
      await Clipboard.setData(ClipboardData(text: _shareUrl));

      if (!mounted) return;

      var sharedDirectly = false;
      if (Platform.isIOS) {
        final hasInstagram = await InstagramShareHelper.isInstagramInstalled();
        if (hasInstagram) {
          sharedDirectly = await InstagramShareHelper.shareToStoriesOnIos(
            pngBytes: pngBytes,
            contentUrl: _shareUrl,
          );
        }
      }

      if (!sharedDirectly) {
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        final originRect = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;

        await Share.shareXFiles(
          [XFile(file.path, mimeType: 'image/png', name: 'watchershive_${safeSlug}_${_style.name}.png')],
          text: Platform.isIOS ? null : _shareText,
          subject: 'WatchersHive: ${widget.stack.name}',
          sharePositionOrigin: originRect,
        );
      }

      if (mounted) {
        WHAlert.showSuccess(
          context,
          sharedDirectly
              ? 'Opening Instagram Stories! Link copied to clipboard 📋'
              : 'Link copied! In Instagram Stories, tap Sticker 🔗 -> LINK to paste your leaderboard link.',
        );
      }
    } catch (e) {
      debugPrint('[RankingStoryShareModal] Share error: $e');
      if (mounted) {
        await Share.share(_shareText, subject: 'WatchersHive: ${widget.stack.name}');
      }
    } finally {
      if (mounted) {
        setState(() => _isGenerating = false);
      }
    }
  }

  void _copyLink() {
    Clipboard.setData(ClipboardData(text: _shareUrl));
    HapticFeedback.lightImpact();
    if (mounted) {
      WHAlert.showSuccess(context, 'Stack leaderboard link copied to clipboard! 📋');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.93),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 12, bottom: 6),
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.textPrimary.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.emoji_events_rounded, color: AppColors.primaryDark, size: 18),
                          SizedBox(width: 6),
                          Text(
                            'Share Stack to Story',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${widget.stack.name} • ${widget.items.length} ranked ${widget.items.length == 1 ? 'title' : 'titles'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),

          // Style switcher (Leaderboard vs Collage)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _buildStyleTab(
                      style: RankingShareStyle.leaderboard,
                      icon: Icons.leaderboard_rounded,
                      label: 'Leaderboard',
                    ),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: _buildStyleTab(
                      style: RankingShareStyle.collage,
                      icon: Icons.grid_view_rounded,
                      label: 'Collage',
                    ),
                  ),
                ],
              ),
            ),
          ),

          if (!widget.stack.isPublic)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.45)),
                ),
                child: const Text(
                  'Private stack: you can still share the image; toggle Public Visibility so others can open your link.',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF92400E),
                  ),
                ),
              ),
            ),

          const Divider(height: 1, color: AppColors.border),

          // Live 9:16 Card Preview (exact 360x640 -> 1080x1920 at 3x pixelRatio)
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Center(
                child: SizedBox(
                  height: (screenHeight * 0.47).clamp(320.0, 540.0),
                  child: AspectRatio(
                    aspectRatio: 9 / 16,
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 360,
                        height: 640,
                        child: RepaintBoundary(
                          key: _repaintBoundaryKey,
                          child: RankingStoryCard(
                            stack: widget.stack,
                            items: widget.items,
                            style: _style,
                            ownerDisplayName: widget.ownerDisplayName,
                            ownerUsername: widget.ownerUsername,
                            ownerAvatarUrl: widget.ownerAvatarUrl,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Actions
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  WHButton(
                    label: _isGenerating ? 'Preparing Story Card...' : 'Share to Instagram / Stories',
                    isLoading: _isGenerating,
                    onPressed: _shareToStory,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          onPressed: _copyLink,
                          icon: const Icon(Icons.link_rounded, size: 18, color: AppColors.primaryDark),
                          label: const Text(
                            'Copy Link',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border, width: 1.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            Share.share(_shareText, subject: 'WatchersHive: ${widget.stack.name}');
                          },
                          icon: const Icon(Icons.format_list_numbered_rounded, size: 18, color: AppColors.primaryDark),
                          label: const Text(
                            'Share Text',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStyleTab({
    required RankingShareStyle style,
    required IconData icon,
    required String label,
  }) {
    final isSelected = _style == style;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _style = style);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isSelected ? const Color(0xFF262626) : AppColors.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 12.5,
                fontWeight: FontWeight.w900,
                color: isSelected ? const Color(0xFF262626) : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
