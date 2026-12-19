import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/config/web_urls.dart';
import '../../../shared/models/user.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../../auth/providers/auth_provider.dart';
import '../repositories/user_repository.dart';
import '../widgets/follow_list_sheet.dart';
import '../widgets/compare_picker_modal.dart';
import '../widgets/data_management_card.dart';
import '../widgets/danger_zone_card.dart';
import '../widgets/offline_sync_card.dart';
import 'edit_profile_dialog.dart';
import '../widgets/avatar_viewer_dialog.dart';
import '../widgets/honey_badges_dialog.dart';
import '../widgets/legal_disclaimer_dialog.dart';
import '../widgets/add_friends_sheet.dart';
import '../../../core/utils/error_handler.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../notifications/repositories/push_repository.dart';
import '../../onboarding/widgets/watch_preferences_onboarding_dialog.dart';
import '../widgets/blocked_users_sheet.dart';
import '../../scanner/widgets/user_qr_dialog.dart';
import '../../onboarding/widgets/screen_guide_dialog.dart';
import '../../../core/services/app_update_service.dart';
import '../../../shared/widgets/app_update_dialog.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  final bool openOfflineSync;
  final String? offlineSyncNonce;

  const ProfileScreen({
    super.key,
    this.openOfflineSync = false,
    this.offlineSyncNonce,
  });

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final GlobalKey _dataManagementKey = GlobalKey();
  final GlobalKey _offlineSyncKey = GlobalKey();
  final GlobalKey<OfflineSyncCardState> _offlineSyncCardKey = GlobalKey<OfflineSyncCardState>();
  bool _isLoading = true;
  bool _isEditingBio = false;
  late final TextEditingController _bioTextController;
  bool _isSavingBio = false;
  bool _isUploadingAvatar = false;
  bool _isPrivacyExpanded = false;

  void _scrollToDataManagement() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _dataManagementKey.currentContext;
      if (ctx == null) return;

      final innerScrollable = Scrollable.maybeOf(ctx);
      if (innerScrollable == null) return;

      final renderBox = ctx.findRenderObject() as RenderBox?;
      final scrollableBox = innerScrollable.context.findRenderObject() as RenderBox?;

      if (renderBox != null && scrollableBox != null) {
        final relativeOffset = renderBox.localToGlobal(Offset.zero, ancestor: scrollableBox);
        final targetPixels = (innerScrollable.position.pixels + relativeOffset.dy - 150.0)
            .clamp(0.0, innerScrollable.position.maxScrollExtent);

        innerScrollable.position.animateTo(
          targetPixels,
          duration: const Duration(milliseconds: 600),
          curve: Curves.easeInOutCubic,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _bioTextController = TextEditingController();
    _loadProfileData();
    if (widget.openOfflineSync) {
      _openOfflineSyncSection();
    }
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.openOfflineSync &&
        (!oldWidget.openOfflineSync || widget.offlineSyncNonce != oldWidget.offlineSyncNonce)) {
      _openOfflineSyncSection();
    }
  }

  void _openOfflineSyncSection() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = _offlineSyncKey.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: 0.1,
          duration: const Duration(milliseconds: 450),
          curve: Curves.easeOutCubic,
        );
      }
      Future.delayed(const Duration(milliseconds: 220), () {
        if (mounted) {
          _offlineSyncCardKey.currentState?.expandAndOpenQueue();
        }
      });
    });
  }

  @override
  void dispose() {
    _bioTextController.dispose();
    super.dispose();
  }

  Future<void> _loadProfileData() async {
    setState(() => _isLoading = true);
    try {
      final userRepo = ref.read(userRepositoryProvider);
      final user = await userRepo.getCurrentUser();
      ref.read(authStateProvider.notifier).updateUser(user);
      _bioTextController.text = user.bio ?? '';

      final followStats = await userRepo.getFollowStats(user.id);
      final updatedUser = user.copyWith(
        followersCount: followStats.followersCount,
        followingCount: followStats.followingCount,
      );
      ref.read(authStateProvider.notifier).updateUser(updatedUser);

      if (mounted) setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _refreshFollowStats(String userId) async {
    try {
      final stats = await ref.read(userRepositoryProvider).getFollowStats(userId);
      final currentUser = ref.read(authStateProvider).value?.user;
      if (currentUser != null && mounted) {
        ref.read(authStateProvider.notifier).updateUser(
          currentUser.copyWith(
            followersCount: stats.followersCount,
            followingCount: stats.followingCount,
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _updatePrivacyField(String field, dynamic value) async {
    final user = ref.read(authStateProvider).value?.user;
    if (user == null) return;

    try {
      final repo = ref.read(userRepositoryProvider);
      final updatedUser = await repo.updateProfile(user.id, {field: value});
      ref.read(authStateProvider.notifier).updateUser(updatedUser);
      if (mounted) {
        WHAlert.showSuccess(
          context,
          'Setting updated! Tap "View Public Profile" to preview changes.',
        );
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Failed to update setting. Please try again.',
          ),
        );
      }
    }
  }

  Future<void> _pickAndUploadAvatar() async {
    final picker = ImagePicker();
    final image = await picker.pickImage(
      source: ImageSource.gallery,
      maxWidth: 800,
      maxHeight: 800,
      imageQuality: 85,
    );

    if (image == null) return;

    setState(() => _isUploadingAvatar = true);
    try {
      final updatedUser = await ref.read(userRepositoryProvider).uploadAvatar(image);
      ref.read(authStateProvider.notifier).updateUser(updatedUser);
      if (mounted) {
        WHAlert.showSuccess(context, 'Profile picture updated.');
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Failed to upload image. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  Future<void> _removeAvatar() async {
    final confirm = await WHAlert.confirm(
      context,
      title: 'Remove Profile Picture',
      message: 'Are you sure you want to remove your profile picture?',
      confirmText: 'Remove',
      severity: WHAlertSeverity.danger,
      icon: Icons.delete_outline_rounded,
    );

    if (!confirm) return;

    setState(() => _isUploadingAvatar = true);
    try {
      await ref.read(userRepositoryProvider).deleteAvatar();
      final user = ref.read(authStateProvider).value?.user;
      if (user != null) {
        final updatedUser = user.copyWith(clearProfilePicture: true);
        ref.read(authStateProvider.notifier).updateUser(updatedUser);
      }
      if (mounted) {
        WHAlert.showSuccess(context, 'Profile picture removed');
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Failed to remove image. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploadingAvatar = false);
    }
  }

  Future<void> _saveQuickBio() async {
    final user = ref.read(authStateProvider).value?.user;
    if (user == null) return;

    setState(() => _isSavingBio = true);
    try {
      final updated = await ref.read(userRepositoryProvider).updateProfile(
        user.id,
        {'bio': _bioTextController.text.trim()},
      );
      ref.read(authStateProvider.notifier).updateUser(updated);
      setState(() => _isEditingBio = false);
      if (mounted) {
        WHAlert.showSuccess(context, 'Bio updated! ✨');
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Failed to update bio. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSavingBio = false);
    }
  }

  void _handleInviteFriends(User user) {
    final profileUrl = WebUrls.userProfile(user.id, refUsername: user.username);
    final text = 'Check out my profile on WatchersHive:\n\n$profileUrl';
    Share.share(text, subject: 'Join me on WatchersHive');
  }

  Future<void> _checkForAppUpdate() async {
    final scaffoldMessenger = ScaffoldMessenger.of(context);
    scaffoldMessenger.hideCurrentSnackBar();
    scaffoldMessenger.showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            WHBeeSpinner(size: 16),
            SizedBox(width: 12),
            Text('Checking for app updates...', style: TextStyle(color: Colors.white, fontFamily: 'Inter')),
          ],
        ),
        backgroundColor: AppColors.textPrimary,
        duration: Duration(seconds: 2),
      ),
    );

    final updateService = ref.read(appUpdateServiceProvider);
    final info = await updateService.checkUpdate();

    if (!mounted) return;
    scaffoldMessenger.hideCurrentSnackBar();

    if (info != null && info.updateAvailable) {
      AppUpdateDialog.show(context, info: info, updateService: updateService);
    } else {
      scaffoldMessenger.showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: AppColors.success, size: 18),
              const SizedBox(width: 8),
              Text(
                'You are on the latest version (${info?.currentVersion.isNotEmpty == true ? 'v${info!.currentVersion}' : 'WatchersHive'})',
                style: const TextStyle(color: Colors.white, fontFamily: 'Inter'),
              ),
            ],
          ),
          backgroundColor: AppColors.textPrimary,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _confirmSignOut() async {
    final confirm = await WHAlert.confirm(
      context,
      title: 'Sign Out',
      message: 'Are you sure you want to sign out of WatchersHive?',
      confirmText: 'Sign Out',
      severity: WHAlertSeverity.danger,
      icon: Icons.logout_rounded,
    );

    if (confirm) {
      ref.read(authStateProvider.notifier).logout();
    }
  }




  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value?.user;

    if (user == null) {
      return const Scaffold(
        backgroundColor: AppColors.background,
        body: Center(
          child: Text('Session expired. Please log in again.', style: TextStyle(color: AppColors.textMuted)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppColors.background,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) {
          return [
            SliverAppBar(
              floating: false,
              pinned: true,
              elevation: 0,
              backgroundColor: AppColors.background,
              title: const WHBrandLogo(logoSize: 26, fontSize: 19),
              actions: [
                IconButton(
                  icon: const Icon(Icons.qr_code_2_rounded, color: AppColors.primary),
                  tooltip: 'My Hive Code',
                  onPressed: () => UserQrDialog.showForUser(context, user, isMe: true),
                ),
                IconButton(
                  icon: const Icon(Icons.help_outline_rounded, color: AppColors.textSecondary),
                  tooltip: 'About Profile & Stats',
                  onPressed: () => ScreenGuideDialog.show(
                    context,
                    ScreenGuideType.profile,
                    userId: user.id,
                  ),
                ),
              ],
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: _buildHeroCard(user),
              ),
            ),
          ];
        },
        body: _isLoading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: WHSkeleton(
                  child: Column(
                    children: [
                      WHSkeletonBox(height: 52, borderRadius: 12),
                      SizedBox(height: 12),
                      WHSkeletonBox(height: 52, borderRadius: 12),
                      SizedBox(height: 12),
                      WHSkeletonBox(height: 52, borderRadius: 12),
                    ],
                  ),
                ),
              )
            : _buildPrivacyAndSettingsTab(user),
      ),
    );
  }

  Future<void> _handlePushNotificationsSettings() async {
    final pushService = PushNotificationService.instance;
    final isGranted = await pushService.isPermissionGranted();

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        bool hasPermission = isGranted;
        bool isSending = false;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.notifications_active_rounded, color: AppColors.primary, size: 24),
                          SizedBox(width: 10),
                          Text(
                            'Push Notifications',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, color: AppColors.textMuted),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hasPermission ? Colors.green : Colors.amber,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            hasPermission
                                ? 'Notifications Active & Enabled'
                                : 'Permissions Not Yet Granted',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: hasPermission ? Colors.green : Colors.amber[700],
                            ),
                          ),
                        ),
                        if (!hasPermission)
                          TextButton(
                            onPressed: () async {
                              final granted = await pushService.requestPermission();
                              setModalState(() => hasPermission = granted);
                              if (granted) {
                                final token = await pushService.getOrFetchToken();
                                if (token != null && token.isNotEmpty) {
                                  await ref.read(pushRepositoryProvider).registerDeviceToken(token);
                                }
                              }
                            },
                            child: const Text('Enable', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              pushService.currentToken != null
                                  ? Icons.cloud_done_rounded
                                  : Icons.cloud_off_rounded,
                              size: 18,
                              color: pushService.currentToken != null ? Colors.green : Colors.amber,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                pushService.currentToken != null
                                    ? 'FCM Device Token Connected'
                                    : 'FCM Token Not Yet Obtained',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: pushService.currentToken != null
                                      ? Colors.green
                                      : Colors.amber[800],
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: isSending
                                  ? null
                                  : () async {
                                      setModalState(() => isSending = true);
                                      final token = await pushService.getOrFetchToken(forceRefresh: true);
                                      if (token != null && token.isNotEmpty) {
                                        final success = await ref.read(pushRepositoryProvider).registerDeviceToken(token);
                                        setModalState(() => isSending = false);
                                        if (ctx.mounted) {
                                          if (success) {
                                            WHAlert.showSuccess(ctx, 'Notifications enabled for this device.');
                                          } else {
                                            WHAlert.showError(ctx, 'Backend rejected device token registration.');
                                          }
                                        }
                                      } else {
                                        setModalState(() => isSending = false);
                                        if (ctx.mounted) {
                                          WHAlert.showError(
                                            ctx,
                                            'Failed to obtain FCM token: ${pushService.lastTokenError ?? "Unknown error"}',
                                          );
                                        }
                                      }
                                    },
                              child: const Text('Sync Token', style: TextStyle(fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                        if (pushService.lastTokenError != null && pushService.currentToken == null) ...[
                          const SizedBox(height: 6),
                          Text(
                            pushService.lastTokenError!,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.redAccent,
                              fontFamily: 'monospace',
                            ),
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Consumer(
                    builder: (context, ref, _) {
                      final currentUser = ref.watch(authStateProvider).value?.user;
                      final isAlertsOn = currentUser?.notifyFollowingActivity ?? true;
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.movie_outlined, size: 20, color: AppColors.primary),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    "Friends' Activity Alerts",
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    "Push alerts when following friends watch or log titles",
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Switch(
                              value: isAlertsOn,
                              activeThumbColor: AppColors.primary,
                              onChanged: (val) {
                                _updatePrivacyField('notifyFollowingActivity', val);
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Stay in the loop with instant alerts when friends like your reviews, reply to your comments, or suggest movies.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: isSending
                          ? null
                          : () async {
                              setModalState(() => isSending = true);
                              // Ensure permission and token first
                              if (!hasPermission) {
                                final granted = await pushService.requestPermission();
                                setModalState(() => hasPermission = granted);
                              }
                              final token = await pushService.getOrFetchToken();
                              if (token != null && token.isNotEmpty) {
                                await ref.read(pushRepositoryProvider).registerDeviceToken(token);
                              }

                              // Send local test banner
                              await pushService.showLocalNotification(
                                title: '🐝 WatchersHive Buzz',
                                body: 'Push notification system is alive and buzzing!',
                                data: {'type': 'LIKE'},
                              );
                              // Also dispatch backend push
                              final sent = await ref.read(pushRepositoryProvider).sendTestPush();
                              if (ctx.mounted) {
                                setModalState(() => isSending = false);
                                if (sent) {
                                  WHAlert.showSuccess(ctx, 'Test notification sent.');
                                } else {
                                  WHAlert.showError(ctx, 'Backend test push failed.');
                                }
                              }
                            },
                      icon: isSending
                          ? const WHBeeSpinner(size: 16)
                          : const Icon(Icons.send_to_mobile_rounded, size: 18),
                      label: Text(
                        isSending ? 'Sending...' : 'Send Test Notification',
                        style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildHeroCard(User user) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Soul Persona (Left) & Level Progression (Right)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: GestureDetector(
                  onTap: () => context.push('/mindlens'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4.5),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.stars_rounded, size: 14, color: AppColors.primaryDark),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'THE COLLECTOR',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: AppColors.primaryDark,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceHighest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'LVL ${user.level} · ${user.xp} XP',
                  style: const TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Middle: Avatar + Name + User info
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Avatar with interactive camera overlay
              Stack(
                children: [
                  GestureDetector(
                    onTap: () {
                      AvatarViewerDialog.show(
                        context,
                        imageUrl: user.profilePictureUrl,
                        name: user.name,
                        username: user.username,
                        onRemoveAvatar: _removeAvatar,
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.primary, width: 2),
                      ),
                      child: WHAvatar(
                        imageUrl: user.profilePictureUrl,
                        name: user.name,
                        radius: 36,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: GestureDetector(
                      onTap: _pickAndUploadAvatar,
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: const BoxDecoration(
                          color: AppColors.primary,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(color: Colors.black12, blurRadius: 4),
                          ],
                        ),
                        child: const Icon(Icons.photo_camera_rounded, size: 13, color: Colors.black),
                      ),
                    ),
                  ),
                  if (_isUploadingAvatar)
                    Positioned.fill(
                      child: ClipOval(
                        child: Container(
                          color: Colors.black45,
                          child: const Center(
                            child: WHSkeleton(
                              child: WHSkeletonBox(
                                width: 72,
                                height: 72,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 16),

              // Names
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.5,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '@${user.username}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    GestureDetector(
                      onTap: () {
                        EditProfileDialog.show(
                          context,
                          user: user,
                          onSaved: _loadProfileData,
                        );
                      },
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              size: 12,
                              color: (user.location != null && user.location!.trim().isNotEmpty)
                                  ? AppColors.textMuted
                                  : AppColors.primaryDark,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                (user.location != null && user.location!.trim().isNotEmpty)
                                    ? user.location!.trim()
                                    : 'Add location',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  fontWeight: (user.location != null && user.location!.trim().isNotEmpty)
                                      ? FontWeight.w500
                                      : FontWeight.w600,
                                  color: (user.location != null && user.location!.trim().isNotEmpty)
                                      ? AppColors.textMuted
                                      : AppColors.primaryDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Bio Section
          if (_isEditingBio)
            Column(
              children: [
                TextField(
                  controller: _bioTextController,
                  maxLines: 2,
                  maxLength: 500,
                  style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Write your cinematic bio...',
                    filled: true,
                    fillColor: AppColors.background,
                    contentPadding: const EdgeInsets.all(12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => setState(() => _isEditingBio = false),
                      child: const Text('Cancel', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.black,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      onPressed: _isSavingBio ? null : _saveQuickBio,
                      child: _isSavingBio
                          ? const WHBeeSpinner(size: 14)
                          : const Text('Save Bio', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            )
          else
            GestureDetector(
              onTap: () => setState(() => _isEditingBio = true),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  user.bio != null && user.bio!.trim().isNotEmpty
                      ? user.bio!.trim()
                      : 'Add a bio to express your cinematic taste... ✏️',
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: user.bio != null && user.bio!.trim().isNotEmpty ? AppColors.textPrimary : AppColors.textMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),

          // Cinephile Progression & Badges Tray (Responsive Wrap — zero overflow risk)
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Honey Badges Earned Pill
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => HoneyBadgesDialog.show(context, user),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.military_tech_rounded, size: 15, color: AppColors.primaryDark),
                        const SizedBox(width: 4),
                        Builder(
                          builder: (context) {
                            final count = HoneyBadgesDialog.getEarnedBadgesCount(user);
                            return Text(
                              '$count ${count == 1 ? "Badge" : "Badges"} Unlocked',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF2D2926),
                              ),
                            );
                          },
                        ),
                        const SizedBox(width: 3),
                        const Icon(Icons.chevron_right_rounded, size: 14, color: AppColors.primaryDark),
                      ],
                    ),
                  ),
                ),
              ),

              // Streak Pill
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => HoneyBadgesDialog.show(context, user),
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: user.watchStreak > 0
                          ? const Color(0xFFFFF7ED)
                          : AppColors.surfaceHighest,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: user.watchStreak > 0
                            ? const Color(0xFFFDBA74)
                            : AppColors.border,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          user.watchStreak > 0 ? '🔥' : '✨',
                          style: const TextStyle(fontSize: 11),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          user.watchStreak > 0
                              ? '${user.watchStreak}-Day Streak'
                              : 'Start Streak',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: user.watchStreak > 0
                                ? const Color(0xFF9A3412)
                                : AppColors.textSecondary,
                          ),
                        ),
                        if (user.watchStreak == 0) ...[
                          const SizedBox(width: 2),
                          const Icon(Icons.chevron_right_rounded, size: 13, color: AppColors.textMuted),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Interactive Stat Counters Row
          Row(
            children: [
              Expanded(
                child: _buildStatChip(
                  count: user.entriesCount,
                  label: 'Watches',
                  onTap: () => context.push('/profile/${user.id}'),
                  isPrimary: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatChip(
                  count: user.followersCount,
                  label: 'Followers',
                  onTap: () async {
                    await FollowListSheet.show(
                      context,
                      userId: user.id,
                      title: 'Followers',
                      isFollowers: true,
                    );
                    _refreshFollowStats(user.id);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildStatChip(
                  count: user.followingCount,
                  label: 'Following',
                  onTap: () async {
                    await FollowListSheet.show(
                      context,
                      userId: user.id,
                      title: 'Following',
                      isFollowers: false,
                    );
                    _refreshFollowStats(user.id);
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Action Buttons: Edit Profile, Public View, and Add Friends
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () {
                    EditProfileDialog.show(
                      context,
                      user: user,
                      onSaved: _loadProfileData,
                    );
                  },
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text(
                    'Edit Profile',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: const Color(0xFF2D2926),
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => context.push('/profile/${user.id}'),
                  icon: const Icon(Icons.remove_red_eye_outlined, size: 16),
                  label: const Text(
                    'Public View',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              // Add Friends Button right next to Public View
              Tooltip(
                message: 'Add Friends',
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => AddFriendsSheet.show(context, user: user),
                    borderRadius: BorderRadius.circular(14),
                    child: Container(
                      height: 44,
                      width: 44,
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.4),
                          width: 1.2,
                        ),
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.person_add_rounded,
                          color: AppColors.primary,
                          size: 20,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => context.push('/year-review?year=${DateTime.now().year}'),
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('Show Your Year-End Review'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textPrimary, // Golden Contrast Rule
                elevation: 0,
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatChip({
    required int count,
    required String label,
    required VoidCallback onTap,
    bool isPrimary = false,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isPrimary ? AppColors.primary.withValues(alpha: 0.08) : AppColors.background,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isPrimary ? AppColors.primary.withValues(alpha: 0.3) : AppColors.border,
          ),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: isPrimary ? AppColors.primaryDark : AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label.toUpperCase(),
              style: const TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyAndSettingsTab(User user) {
    final currentTier = user.privacyLevel.isNotEmpty
        ? user.privacyLevel
        : (user.isPrivate ? 'FOLLOWERS_ONLY' : 'PUBLIC');

    final tierLabel = currentTier == 'PRIVATE'
        ? 'Strictly Private • Content Hidden'
        : (currentTier == 'FOLLOWERS_ONLY' ? 'Followers Only' : 'Public Profile');

    final tierBadge = currentTier == 'PRIVATE'
        ? 'Private'
        : (currentTier == 'FOLLOWERS_ONLY' ? 'Followers' : 'Public');

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Privacy Card (Collapsible)
          Container(
            padding: _isPrivacyExpanded
                ? const EdgeInsets.all(20)
                : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                InkWell(
                  onTap: () => setState(() => _isPrivacyExpanded = !_isPrivacyExpanded),
                  borderRadius: BorderRadius.circular(16),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.lock_outline_rounded, size: 18, color: AppColors.primaryDark),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Privacy & Visibility',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              tierLabel,
                              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: currentTier == 'PRIVATE'
                              ? AppColors.surfaceHighest
                              : AppColors.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: currentTier == 'PRIVATE'
                                ? AppColors.border
                                : AppColors.primary.withValues(alpha: 0.3),
                          ),
                        ),
                        child: Text(
                          tierBadge,
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: currentTier == 'PRIVATE' ? AppColors.textMuted : AppColors.primaryDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      AnimatedRotation(
                        turns: _isPrivacyExpanded ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: const Icon(
                          Icons.keyboard_arrow_down_rounded,
                          color: AppColors.textMuted,
                          size: 24,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isPrivacyExpanded) ...[
                  const SizedBox(height: 18),

                  const Text(
                    'PROFILE VISIBILITY TIER',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.8,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 10),
                  _buildPrivacyTierChips(user),
                  const SizedBox(height: 20),

                  if (currentTier != 'PRIVATE') ...[
                    const Text(
                      'TAB VISIBILITY PERMISSIONS',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.8,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Toggle individual sections visible to visitors on your public profile:',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 12),

                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHighest.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          _buildSwitchTile(
                            icon: Icons.history_rounded,
                            title: 'Show Watch Entries',
                            subtitle: 'Display movies & shows you have watched',
                            value: user.showWatchEntries,
                            onChanged: (v) => _updatePrivacyField('showWatchEntries', v),
                          ),
                          const Divider(height: 1, color: AppColors.border),
                          _buildSwitchTile(
                            icon: Icons.visibility_outlined,
                            title: 'Currently Watching',
                            subtitle: 'Show what you are currently viewing',
                            value: user.showCurrentlyWatching,
                            onChanged: (v) => _updatePrivacyField('showCurrentlyWatching', v),
                          ),
                          const Divider(height: 1, color: AppColors.border),
                          _buildSwitchTile(
                            icon: Icons.list_alt_rounded,
                            title: 'Show Watchlist',
                            subtitle: 'Let visitors see your upcoming picks',
                            value: user.showWatchlist,
                            onChanged: (v) => _updatePrivacyField('showWatchlist', v),
                          ),
                          const Divider(height: 1, color: AppColors.border),
                          _buildSwitchTile(
                            icon: Icons.format_list_numbered_rounded,
                            title: 'Show Rankings & Stacks',
                            subtitle: 'Allow others to view your ranked stacks',
                            value: user.showRankings,
                            onChanged: (v) => _updatePrivacyField('showRankings', v),
                          ),
                        ],
                      ),
                    ),
                  ] else ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceHighest,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.shield_outlined, size: 20, color: AppColors.textMuted),
                          SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Your profile is set to Strictly Private. Other users cannot see your watch entries, lists, or rankings.',
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => BlockedUsersSheet.show(context),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: AppColors.error.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(Icons.block_rounded, size: 16, color: AppColors.error),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Blocked Accounts',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Review and unblock members you have blocked',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: AppColors.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Quick Navigation & Account Shortcuts
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                _buildActionTile(
                  icon: Icons.format_list_numbered_rounded,
                  title: 'Rankings & Cinematic Stacks',
                  subtitle: 'Manage your ranked movie lists',
                  onTap: () => context.push('/rankings'),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.compare_arrows_rounded,
                  title: 'Compare Taste with Friends',
                  subtitle: 'Inspect common taste and compatibility',
                  onTap: () => ComparePickerModal.show(context),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.person_add_outlined,
                  title: 'Invite Friends to WatchersHive',
                  subtitle: 'Share your personal invite link',
                  onTap: () => _handleInviteFriends(user),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.notifications_active_outlined,
                  title: 'Push Notifications',
                  subtitle: 'Manage activity alerts & test delivery',
                  onTap: _handlePushNotificationsSettings,
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.shield_outlined,
                  title: 'Privacy Policy & Terms',
                  subtitle: 'Data usage, MindLens metrics & rights',
                  onTap: () => context.push('/privacy-policy'),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.gavel_rounded,
                  title: 'Legal & Non-Commercial Disclaimer',
                  subtitle: 'Licenses, TMDb attribution & copyright terms',
                  onTap: () => LegalDisclaimerDialog.show(context),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.support_agent_rounded,
                  title: 'Help & Support',
                  subtitle: 'Report an issue, request features, or email support',
                  onTap: () => context.push('/support'),
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.system_update_rounded,
                  title: 'Check for Updates',
                  subtitle: 'Ensure you have the latest features and bug fixes',
                  onTap: _checkForAppUpdate,
                ),
                const Divider(height: 1, color: AppColors.border),
                _buildActionTile(
                  icon: Icons.tune_rounded,
                  title: 'Watch Preferences',
                  subtitle: 'Languages, favorite genres & streaming platforms',
                  onTap: () => WatchPreferencesOnboardingDialog.show(context, isEditing: true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Offline & Local Storage Management
          KeyedSubtree(
            key: _offlineSyncKey,
            child: OfflineSyncCard(
              key: _offlineSyncCardKey,
              initiallyExpanded: widget.openOfflineSync,
            ),
          ),
          const SizedBox(height: 16),

          // Data Management (Export & Import Hive Data)
          DataManagementCard(
            key: _dataManagementKey,
            onDataChanged: _loadProfileData,
          ),
          const SizedBox(height: 16),

          // Danger Zone: Account Deletion (Apple App Store Guideline 5.1.1(v) + Industry-Standard Safety)
          DangerZoneCard(
            onExportRequested: _scrollToDataManagement,
          ),
          const SizedBox(height: 24),

          // Sign Out Button (Last option at the very bottom)
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.border),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: _confirmSignOut,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout_rounded, size: 20, color: AppColors.textPrimary),
                      SizedBox(width: 10),
                      Text(
                        'Sign Out',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 60),
        ],
      ),
    );
  }

  Widget _buildPrivacyTierChips(User user) {
    final currentTier = user.privacyLevel.isNotEmpty
        ? user.privacyLevel
        : (user.isPrivate ? 'FOLLOWERS_ONLY' : 'PUBLIC');

    final tiers = [
      {'id': 'PUBLIC', 'label': 'Public', 'icon': Icons.public_rounded},
      {'id': 'FOLLOWERS_ONLY', 'label': 'Followers Only', 'icon': Icons.group_rounded},
      {'id': 'PRIVATE', 'label': 'Strictly Private', 'icon': Icons.lock_rounded},
    ];

    return Row(
      children: tiers.map((tier) {
        final isSelected = currentTier == tier['id'];
        return Expanded(
          child: GestureDetector(
            onTap: () => _updatePrivacyField('privacyLevel', tier['id']),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary.withValues(alpha: 0.15) : AppColors.surfaceHighest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? AppColors.primary : AppColors.border,
                  width: isSelected ? 1.5 : 1,
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    tier['icon'] as IconData,
                    size: 18,
                    color: isSelected ? AppColors.primaryDark : AppColors.textMuted,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    tier['label'] as String,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 10,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSwitchTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return SwitchListTile(
      secondary: Icon(icon, color: AppColors.primaryDark, size: 20),
      title: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      value: value,
      activeThumbColor: AppColors.primary,
      onChanged: onChanged,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
    );
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppColors.surfaceHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: AppColors.textPrimary, size: 18),
      ),
      title: Text(
        title,
        style: const TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.textPrimary,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
      ),
      trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppColors.textMuted),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    );
  }
}
