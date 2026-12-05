import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/config/web_urls.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_handler.dart';
import '../../../core/utils/instagram_share_helper.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../models/year_review.dart';
import 'year_review_share_card.dart';

/// Shows a bottom sheet allowing users to pick a Year-End Review card slide
/// and export format (Instagram Story 9:16 or Post 4:5), then share to
/// Instagram Stories, native share sheet, or copy the shareable web link.
Future<void> showYearReviewShareSheet(
  BuildContext context, {
  required YearReviewData review,
  YearReviewCardKind initialKind = YearReviewCardKind.overview,
  YearReviewExportFormat initialFormat = YearReviewExportFormat.story,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => YearReviewShareSheet(
      review: review,
      initialKind: initialKind,
      initialFormat: initialFormat,
    ),
  );
}

class YearReviewShareSheet extends StatefulWidget {
  final YearReviewData review;
  final YearReviewCardKind initialKind;
  final YearReviewExportFormat initialFormat;

  const YearReviewShareSheet({
    super.key,
    required this.review,
    this.initialKind = YearReviewCardKind.overview,
    this.initialFormat = YearReviewExportFormat.story,
  });

  @override
  State<YearReviewShareSheet> createState() => _YearReviewShareSheetState();
}

class _YearReviewShareSheetState extends State<YearReviewShareSheet> {
  final GlobalKey _repaintKey = GlobalKey();
  late YearReviewCardKind _kind;
  late YearReviewExportFormat _format;
  bool _isSharing = false;
  bool _isInstagramAvailable = false;

  @override
  void initState() {
    super.initState();
    _kind = widget.initialKind;
    _format = widget.initialFormat;
    _checkInstagram();
  }

  Future<void> _checkInstagram() async {
    final available = await InstagramShareHelper.isInstagramInstalled();
    if (mounted) {
      setState(() => _isInstagramAvailable = available);
    }
  }

  String get _shareUrl => WebUrls.yearReview(
        widget.review.year,
        widget.review.user.username,
        token: widget.review.shareToken,
      );

  Future<Uint8List?> _capturePngBytes() async {
    await WidgetsBinding.instance.endOfFrame;
    final boundary = _repaintKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return null;
    final image = await boundary.toImage(pixelRatio: 3.0);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return byteData?.buffer.asUint8List();
  }

  Future<void> _shareToInstagramStory() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final prevFormat = _format;
      if (_format != YearReviewExportFormat.story) {
        setState(() => _format = YearReviewExportFormat.story);
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }

      final bytes = await _capturePngBytes();
      if (bytes == null) {
        throw Exception('Could not render review card image.');
      }

      if (Platform.isIOS && _isInstagramAvailable) {
        await Clipboard.setData(ClipboardData(text: _shareUrl));
        final launched = await InstagramShareHelper.shareToStoriesOnIos(
          pngBytes: bytes,
          contentUrl: _shareUrl,
        );
        if (launched && mounted) {
          WHAlert.showSuccess(
            context,
            'Opened Instagram Stories! Share link also copied to clipboard.',
          );
          return;
        }
      }

      await _shareImageFile(bytes);
      if (mounted && prevFormat != _format) {
        setState(() => _format = prevFormat);
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(e, action: 'Failed to share story card'),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _sharePostOrGeneral() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final bytes = await _capturePngBytes();
      if (bytes == null) {
        throw Exception('Could not render review card image.');
      }
      await _shareImageFile(bytes);
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(e, action: 'Failed to share review card'),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareImageFile(Uint8List bytes) async {
    final box = context.findRenderObject() as RenderBox?;
    final dir = await getTemporaryDirectory();
    final formatSlug = _format == YearReviewExportFormat.story ? 'story' : 'post';
    final file = File(
      '${dir.path}/watchhive_rewind_${widget.review.year}_${_kind.name}_$formatSlug.png',
    );
    await file.writeAsBytes(bytes, flush: true);

    await Clipboard.setData(ClipboardData(text: _shareUrl));
    final shareText =
        'Check out my ${widget.review.year} Year-End Review on WatchersHive! $_shareUrl';

    await Share.shareXFiles(
      [XFile(file.path, mimeType: 'image/png')],
      // Keep text null on iOS so Instagram & image extensions stay available in UIActivityViewController
      text: Platform.isIOS ? null : shareText,
      subject: '${widget.review.year} WatchersHive Rewind',
      sharePositionOrigin: box != null ? box.localToGlobal(Offset.zero) & box.size : null,
    );
  }

  Future<void> _copyLink() async {
    await Clipboard.setData(ClipboardData(text: _shareUrl));
    if (mounted) {
      WHAlert.showSuccess(context, 'Shareable Year-End Review link copied!');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;

    return Container(
      constraints: BoxConstraints(maxHeight: screenHeight * 0.92),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Share Year-End Review',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: AppColors.textPrimary),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              // Format Toggle: Instagram Story (9:16) vs Social Post (4:5)
              Row(
                children: [
                  Expanded(
                    child: _FormatChip(
                      label: 'Instagram Story (9:16)',
                      icon: Icons.amp_stories_outlined,
                      selected: _format == YearReviewExportFormat.story,
                      onTap: () => setState(() => _format = YearReviewExportFormat.story),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _FormatChip(
                      label: 'Post Card (4:5)',
                      icon: Icons.crop_portrait_rounded,
                      selected: _format == YearReviewExportFormat.post,
                      onTap: () => setState(() => _format = YearReviewExportFormat.post),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // Card Picker
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: YearReviewCardKind.values.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final item = YearReviewCardKind.values[index];
                    final selected = item == _kind;
                    return ChoiceChip(
                      label: Text(item.shortTitle),
                      selected: selected,
                      onSelected: (_) => setState(() => _kind = item),
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.surface,
                      side: BorderSide(
                        color: selected ? AppColors.primaryDark : AppColors.border,
                      ),
                      labelStyle: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              // Preview Container wrapped in RepaintBoundary
              Flexible(
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: _format == YearReviewExportFormat.story ? 265 : 310,
                      maxHeight: screenHeight * 0.46,
                    ),
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: SizedBox(
                        width: 340,
                        child: RepaintBoundary(
                          key: _repaintKey,
                          child: YearReviewShareCard(
                            review: widget.review,
                            kind: _kind,
                            format: _format,
                            showQrFooter: true,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // Action Buttons (Golden Contrast Rule adhered strictly)
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: ElevatedButton.icon(
                      onPressed: _isSharing ? null : _shareToInstagramStory,
                      icon: _isSharing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.textPrimary,
                              ),
                            )
                          : const Icon(Icons.camera_alt_outlined, size: 18),
                      label: Text(
                        _isInstagramAvailable ? 'Instagram Story' : 'Share Story',
                        overflow: TextOverflow.ellipsis,
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textPrimary,
                        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: _isSharing ? null : _sharePostOrGeneral,
                      icon: const Icon(Icons.ios_share_rounded, size: 18),
                      label: const Text('Share Image', overflow: TextOverflow.ellipsis),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        backgroundColor: AppColors.surface,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: TextButton.icon(
                  onPressed: _copyLink,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: const Text('Copy Shareable Slideshow Link'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    backgroundColor: AppColors.surfaceElevated,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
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

class _FormatChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _FormatChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppColors.primaryDark : AppColors.border,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: AppColors.textPrimary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
