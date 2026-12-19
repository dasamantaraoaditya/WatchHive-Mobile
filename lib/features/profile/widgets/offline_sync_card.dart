import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/offline_sync_manager.dart';
import '../../../core/services/offline_storage_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/error_handler.dart';
import '../../../shared/models/entry.dart';
import '../../../shared/widgets/wh_alert.dart';
import '../../../shared/widgets/wh_bee_loader.dart';
import '../../../shared/widgets/wh_skeleton.dart';
import '../../entries/providers/continue_watching_provider.dart';
import '../../entries/screens/add_entry_sheet.dart';
import '../../entries/screens/entries_screen.dart';
import '../../feed/providers/feed_provider.dart';

class OfflineSyncCard extends ConsumerStatefulWidget {
  final bool initiallyExpanded;
  const OfflineSyncCard({super.key, this.initiallyExpanded = false});

  @override
  ConsumerState<OfflineSyncCard> createState() => OfflineSyncCardState();
}

class OfflineSyncCardState extends ConsumerState<OfflineSyncCard> {
  late bool _isExpanded;
  bool _isQueueSheetOpen = false;

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initiallyExpanded;
  }

  /// Expands the Offline & Local Storage card and opens the Pending Sync Queue sheet.
  void expandAndOpenQueue() {
    if (!mounted) return;
    setState(() => _isExpanded = true);
    if (!_isQueueSheetOpen) {
      _showQueueSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final connectivity = ref.watch(connectivityServiceProvider);
    final syncState = ref.watch(offlineSyncManagerProvider);
    final isOnline = connectivity.isOnline;
    final isSyncing = syncState.status == SyncStatus.syncing;
    final hasSyncError = syncState.status == SyncStatus.error && syncState.pendingCount > 0;

    return Container(
      padding: _isExpanded
          ? const EdgeInsets.all(20)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: hasSyncError ? const Color(0xFFFCA5A5) : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (Tappable to expand / collapse)
          InkWell(
            onTap: () => setState(() => _isExpanded = !_isExpanded),
            borderRadius: BorderRadius.circular(16),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: hasSyncError
                        ? const Color(0xFFFEE2E2)
                        : (isOnline
                            ? AppColors.primary.withValues(alpha: 0.15)
                            : const Color(0xFFFEF3C7)),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    hasSyncError
                        ? Icons.sync_problem_rounded
                        : (isOnline ? Icons.cloud_sync_rounded : Icons.cloud_off_rounded),
                    size: 20,
                    color: hasSyncError
                        ? const Color(0xFFDC2626)
                        : (isOnline ? AppColors.primaryDark : const Color(0xFFB45309)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Offline & Local Storage',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hasSyncError
                            ? '${syncState.pendingCount} ${syncState.pendingCount == 1 ? 'entry needs' : 'entries need'} attention'
                            : (isOnline ? 'Online • Cache & Sync Active' : 'Offline Mode'),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: hasSyncError ? FontWeight.w700 : FontWeight.w400,
                          color: hasSyncError ? const Color(0xFFDC2626) : AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(right: 8),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: hasSyncError
                        ? const Color(0xFFDC2626)
                        : (isOnline ? const Color(0xFF10B981) : const Color(0xFFF59E0B)),
                  ),
                ),
                AnimatedRotation(
                  turns: _isExpanded ? 0.5 : 0.0,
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
          if (_isExpanded) ...[
            const SizedBox(height: 16),

            // Connection status pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceHighest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: isOnline ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      isOnline
                          ? 'Connected (${connectivity.connectionType})'
                          : 'Device is Offline',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isOnline ? AppColors.textPrimary : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                  Text(
                    isOnline ? 'Online' : 'Offline Mode',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: isOnline ? const Color(0xFF059669) : const Color(0xFFD97706),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Pending changes box
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: syncState.pendingCount > 0
                    ? const Color(0xFFFFFBEB)
                    : AppColors.surfaceHighest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: syncState.pendingCount > 0
                      ? const Color(0xFFFDE68A)
                      : AppColors.border,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        syncState.pendingCount > 0
                            ? Icons.hourglass_top_rounded
                            : Icons.check_circle_rounded,
                        size: 16,
                        color: syncState.pendingCount > 0
                            ? const Color(0xFFD97706)
                            : const Color(0xFF10B981),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          syncState.pendingCount > 0
                              ? '${syncState.pendingCount} ${syncState.pendingCount == 1 ? 'entry' : 'entries'} waiting to sync'
                              : 'All changes in sync with cloud',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    syncState.pendingCount > 0
                        ? 'Entries logged while offline or during a slow server wake-up are stored safely here. You can edit, retry, or delete them anytime.'
                        : 'Your library and feed entries are safely stored on device for offline access.',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),

            // Error alert banner if sync failed (always friendly copy)
            if (hasSyncError) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () => _showQueueSheet(context),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.error_outline_rounded, size: 18, color: Color(0xFFDC2626)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              syncState.pendingCount == 1
                                  ? 'One of your entries could not be synced because of an issue.'
                                  : '${syncState.pendingCount} entries could not be synced because of an issue.',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF991B1B),
                              ),
                            ),
                            const SizedBox(height: 6),
                            const Text(
                              'Review, edit, or delete pending entries →',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFDC2626),
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Action row
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: isSyncing
                        ? null
                        : () async {
                            if (!isOnline) {
                              WHAlert.showWarning(
                                context,
                                'Cannot sync while offline. Please connect to WiFi or cellular network.',
                              );
                              return;
                            }
                            await ref
                                .read(offlineSyncManagerProvider.notifier)
                                .syncPending();
                            ref.invalidate(entriesProvider(true));
                            ref.invalidate(entriesProvider(false));
                            if (context.mounted) {
                              final latest = ref.read(offlineSyncManagerProvider);
                              if (latest.status == SyncStatus.error && latest.pendingCount > 0) {
                                _showQueueSheet(context);
                              } else {
                                WHAlert.showSuccess(
                                  context,
                                  'Sync complete! Your local library is up to date.',
                                );
                              }
                            }
                          },
                    icon: isSyncing
                        ? const WHBeeSpinner(size: 16)
                        : const Icon(Icons.sync_rounded, size: 18),
                    label: Text(
                      isSyncing ? 'Syncing...' : 'Sync Now',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                if (syncState.pendingCount > 0) ...[
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Manage pending entries',
                    style: IconButton.styleFrom(
                      side: const BorderSide(color: AppColors.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => _showQueueSheet(context),
                    icon: const Icon(Icons.list_alt_rounded, size: 18, color: AppColors.textPrimary),
                  ),
                ],
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textPrimary,
                    side: const BorderSide(color: AppColors.border),
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  onPressed: () {
                    ref.invalidate(entriesProvider(true));
                    ref.invalidate(entriesProvider(false));
                    WHAlert.showInfo(context, 'Local cache refreshed!');
                  },
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text(
                    'Refresh',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (syncState.pendingCount > 0) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: hasSyncError ? const Color(0xFFB91C1C) : AppColors.textPrimary,
                    backgroundColor: hasSyncError ? const Color(0xFFFEF2F2) : AppColors.surfaceElevated,
                    side: BorderSide(
                      color: hasSyncError ? const Color(0xFFFECACA) : AppColors.border,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _showQueueSheet(context),
                  icon: const Icon(Icons.edit_note_rounded, size: 18),
                  label: Text(
                    'Review, Edit & Delete Pending (${syncState.pendingCount})',
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

  void _showQueueSheet(BuildContext context) {
    if (_isQueueSheetOpen) return;
    _isQueueSheetOpen = true;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _OfflineQueueSheet(ref: ref),
    ).whenComplete(() {
      if (mounted) {
        _isQueueSheetOpen = false;
      }
    });
  }
}

class _OfflineQueueSheet extends StatefulWidget {
  final WidgetRef ref;
  const _OfflineQueueSheet({required this.ref});

  @override
  State<_OfflineQueueSheet> createState() => _OfflineQueueSheetState();
}

class _OfflineQueueSheetState extends State<_OfflineQueueSheet> {
  List<SyncQueueItem> _items = [];
  bool _isLoading = true;
  String? _retryingQueueId;

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  Future<void> _loadItems() async {
    final storage = widget.ref.read(offlineStorageServiceProvider);
    final items = await storage.getPendingSyncActions();
    if (mounted) {
      setState(() {
        _items = items;
        _isLoading = false;
      });
    }
  }

  String _sanitizeQueueError(String rawError) {
    return AppErrorHandler.sanitize(
      rawError,
      defaultMessage:
          'This entry could not sync because of an issue. Try editing the details below or deleting it.',
    );
  }

  Entry _buildEditableEntry(SyncQueueItem item) {
    final payload = Map<String, dynamic>.from(item.payload);
    payload['id'] = item.entityId;
    payload['isPendingSync'] = true;
    payload['userId'] ??= 'me';
    return Entry.fromJson(payload);
  }

  Future<void> _editQueueItem(SyncQueueItem item) async {
    final draftEntry = _buildEditableEntry(item);
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddEntrySheet(
        editEntry: draftEntry,
        syncQueueId: item.queueId,
        onSuccess: () {
          _loadItems();
        },
      ),
    );
    await _loadItems();
  }

  Future<void> _retryQueueItem(SyncQueueItem item) async {
    setState(() => _retryingQueueId = item.queueId);
    final ok = await widget.ref.read(offlineSyncManagerProvider.notifier).syncSingleAction(
      item.queueId,
      onEntrySynced: (_, __) {
        widget.ref.read(entriesProvider(true).notifier).refresh();
        widget.ref.read(entriesProvider(false).notifier).refresh();
        widget.ref.read(continueWatchingProvider.notifier).refresh();
        widget.ref.read(feedProvider.notifier).refresh();
      },
    );
    if (mounted) {
      setState(() => _retryingQueueId = null);
      await _loadItems();
      if (mounted) {
        if (ok) {
          WHAlert.showSuccess(context, 'Entry synced successfully!');
        } else {
          WHAlert.showWarning(
            context,
            'Still unable to sync this entry. Try editing it or deleting it.',
          );
        }
      }
    }
  }

  Future<void> _confirmDiscardItem(SyncQueueItem item) async {
    final title = item.payload['title']?.toString() ?? 'this pending entry';
    final confirmed = await WHAlert.confirm(
      context,
      title: 'Delete Unsynced Entry',
      message: 'Remove "$title" from your offline queue? This cannot be undone.',
      confirmText: 'Delete',
      severity: WHAlertSeverity.danger,
      icon: Icons.delete_outline_rounded,
    );
    if (!confirmed || !mounted) return;
    await widget.ref
        .read(offlineSyncManagerProvider.notifier)
        .discardAction(item.queueId, entityId: item.entityId);
    if (item.entityId.startsWith('offline_')) {
      widget.ref.read(entriesProvider(true).notifier).removeEntry(item.entityId);
      widget.ref.read(entriesProvider(false).notifier).removeEntry(item.entityId);
    }
    await _loadItems();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.82,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Offline Pending Entries',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (_items.any((it) => it.lastError != null))
                TextButton(
                  onPressed: () async {
                    await widget.ref.read(offlineSyncManagerProvider.notifier).discardAllFailed();
                    widget.ref.read(entriesProvider(true).notifier).refresh();
                    widget.ref.read(entriesProvider(false).notifier).refresh();
                    await _loadItems();
                  },
                  child: const Text(
                    'Delete Failed',
                    style: TextStyle(color: Color(0xFFDC2626), fontSize: 12, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'These entries were saved locally when the connection or server was unavailable. Edit an entry to fix any details, retry syncing, or delete it.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 12,
              color: AppColors.textSecondary,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 14),
          if (_isLoading)
            const WHSkeleton(
              child: Column(
                children: [
                  WHSkeletonBox(width: double.infinity, height: 64, borderRadius: 12),
                  SizedBox(height: 8),
                  WHSkeletonBox(width: double.infinity, height: 64, borderRadius: 12),
                ],
              ),
            )
          else if (_items.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  'No pending offline actions! 🎉',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              ),
            )
          else
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (ctx, idx) {
                  final item = _items[idx];
                  final title = item.payload['title']?.toString().trim().isNotEmpty == true
                      ? item.payload['title'].toString().trim()
                      : 'Untitled Entry';
                  final rawType = item.payload['type']?.toString().toUpperCase();
                  final mediaLabel = rawType == 'TV_SHOW' ? 'TV Series' : 'Movie';
                  final ratingVal = item.payload['rating'];
                  final actionLabel = switch (item.action) {
                    'CREATE_ENTRY' => 'Unsynced Watch Log',
                    'UPDATE_ENTRY' => 'Unsynced Edit',
                    'DELETE_ENTRY' => 'Pending Delete',
                    'ADD_WATCHLIST_ITEM' => 'Add to Watchlist',
                    'REMOVE_WATCHLIST_ITEM' => 'Remove from Watchlist',
                    _ => item.action,
                  };
                  final canEdit = item.action == 'CREATE_ENTRY' || item.action == 'UPDATE_ENTRY';
                  final isRetrying = _retryingQueueId == item.queueId;

                  return Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: item.lastError != null ? const Color(0xFFFEF2F2) : AppColors.surfaceHighest,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: item.lastError != null ? const Color(0xFFFECACA) : AppColors.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        actionLabel,
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w800,
                                          color: item.lastError != null
                                              ? const Color(0xFFDC2626)
                                              : AppColors.primaryDark,
                                        ),
                                      ),
                                      if (canEdit) ...[
                                        const Text(' • ', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                                        Text(
                                          ratingVal != null ? '$mediaLabel • ★ $ratingVal' : mediaLabel,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    title,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        if (item.lastError != null && item.lastError!.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            _sanitizeQueueError(item.lastError!),
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11.5,
                              color: Color(0xFF991B1B),
                              height: 1.35,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            if (canEdit) ...[
                              Expanded(
                                child: OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    backgroundColor: AppColors.surface,
                                    side: const BorderSide(color: AppColors.border),
                                    padding: const EdgeInsets.symmetric(vertical: 8),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  onPressed: isRetrying ? null : () => _editQueueItem(item),
                                  icon: const Icon(Icons.edit_outlined, size: 15),
                                  label: const Text(
                                    'Edit',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                            ],
                            Expanded(
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: Colors.black,
                                  padding: const EdgeInsets.symmetric(vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: isRetrying ? null : () => _retryQueueItem(item),
                                icon: isRetrying
                                    ? const WHBeeSpinner(size: 14)
                                    : const Icon(Icons.sync_rounded, size: 15),
                                label: Text(
                                  isRetrying ? 'Syncing...' : 'Retry',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: AppColors.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                  side: const BorderSide(color: Color(0xFFFECACA)),
                                ),
                              ),
                              icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444), size: 18),
                              tooltip: 'Delete entry',
                              onPressed: isRetrying ? null : () => _confirmDiscardItem(item),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
