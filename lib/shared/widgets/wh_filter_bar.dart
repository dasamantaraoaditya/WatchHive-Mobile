import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import 'shared_widgets.dart' show WHAvatar;
import 'wh_bee_loader.dart';

class WHSortOption {
  final String value;
  final String label;

  const WHSortOption({
    required this.value,
    required this.label,
  });
}

class WHTypeFilterOption {
  final String? value;
  final String label;
  final IconData? icon;

  const WHTypeFilterOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

class WHSuggestorOption {
  final String id;
  final String username;
  final String? displayName;
  final String? profilePictureUrl;
  final int count;
  final int totalCount;
  final bool isFollowing;
  final bool isFriend;

  const WHSuggestorOption({
    required this.id,
    required this.username,
    this.displayName,
    this.profilePictureUrl,
    this.count = 0,
    this.totalCount = 0,
    this.isFollowing = false,
    this.isFriend = true,
  });
}

class WHFilterBar extends StatefulWidget {
  final String search;
  final ValueChanged<String>? onSearchChanged;
  final String placeholder;
  final String sortBy;
  final List<WHSortOption> sortOptions;
  final ValueChanged<String> onSortChanged;
  final String? typeFilter;
  final ValueChanged<String?>? onTypeFilterChanged;
  final List<WHTypeFilterOption>? typeOptions;
  final String? suggestedByFilter;
  final ValueChanged<String?>? onSuggestedByFilterChanged;
  final List<WHSuggestorOption> suggestorOptions;
  final bool isSuggestorsLoading;
  final int? count;
  final String countLabel;
  final bool isLoading;

  const WHFilterBar({
    super.key,
    this.search = '',
    this.onSearchChanged,
    this.placeholder = 'Search items...',
    required this.sortBy,
    required this.sortOptions,
    required this.onSortChanged,
    this.typeFilter,
    this.onTypeFilterChanged,
    this.typeOptions,
    this.suggestedByFilter,
    this.onSuggestedByFilterChanged,
    this.suggestorOptions = const [],
    this.isSuggestorsLoading = false,
    this.count,
    this.countLabel = 'items',
    this.isLoading = false,
  });

  @override
  State<WHFilterBar> createState() => _WHFilterBarState();
}

class _WHFilterBarState extends State<WHFilterBar> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.search);
  }

  @override
  void didUpdateWidget(covariant WHFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.search != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.search,
        selection: TextSelection.collapsed(offset: widget.search.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String _formatShortLabel(String label) {
    final lower = label.toLowerCase();
    if (lower.contains('recently logged') || lower.contains('recent log')) {
      return 'Recent Log';
    } else if (lower.contains('oldest logged')) {
      return 'Oldest Log';
    } else if (lower.contains('newly watched')) {
      return 'New Watch';
    } else if (lower.contains('recently watched') || lower.contains('recent watch')) {
      return 'Recent Watch';
    } else if (lower.contains('oldest watched')) {
      return 'Oldest Watch';
    } else if (lower.contains('newly added') || lower.contains('recently added') || lower.contains('newest')) {
      return 'Newly Added';
    } else if (lower.contains('oldest added')) {
      return 'Oldest Added';
    } else if (lower.contains('oldest')) {
      return 'Oldest';
    } else if (lower.contains('highest rated') || lower.contains('top rated')) {
      return 'Top Rated';
    } else if (lower.contains('lowest rated')) {
      return 'Lowest';
    } else if (lower.contains('recently suggested')) {
      return 'Recent';
    } else if (lower.contains('a-z') || lower.contains('a to z')) {
      return 'A to Z';
    } else if (lower.contains('z-a') || lower.contains('z to a')) {
      return 'Z to A';
    }
    return label;
  }

  void _showSortPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Material(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Row(
                  children: [
                    const Icon(Icons.sort_rounded, size: 20, color: AppColors.primary),
                    const SizedBox(width: 8),
                    const Text(
                      'SORT BY',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.0,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const Spacer(),
                    if (widget.count != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '${widget.count} ${widget.countLabel}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 8),
                ...widget.sortOptions.map((opt) {
                  final isSelected = opt.value == widget.sortBy;
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    title: Text(
                      opt.label,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 14,
                        fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                        color: isSelected ? AppColors.primaryDark : AppColors.textPrimary,
                      ),
                    ),
                    trailing: isSelected
                        ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20)
                        : null,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    tileColor: isSelected ? AppColors.primary.withValues(alpha: 0.08) : Colors.transparent,
                    onTap: () {
                      Navigator.pop(ctx);
                      if (!isSelected) {
                        widget.onSortChanged(opt.value);
                      }
                    },
                  );
                }),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showSuggestorPicker(BuildContext context) {
    String friendSearch = '';
    final totalInTab = widget.suggestorOptions.fold<int>(0, (sum, s) => sum + s.count);

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = friendSearch.trim().toLowerCase();
          final filteredFriends = q.isEmpty
              ? widget.suggestorOptions
              : widget.suggestorOptions
                  .where((u) =>
                      u.username.toLowerCase().contains(q) ||
                      (u.displayName?.toLowerCase().contains(q) ?? false))
                  .toList();

          return Material(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            clipBehavior: Clip.antiAlias,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.72,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 16, 12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Center(
                            child: Container(
                              width: 36,
                              height: 4,
                              margin: const EdgeInsets.only(bottom: 14),
                              decoration: BoxDecoration(
                                color: AppColors.border,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                          Row(
                            children: [
                              const Icon(Icons.recommend_rounded, size: 20, color: AppColors.primaryDark),
                              const SizedBox(width: 8),
                              const Text(
                                'SUGGESTED TO ME BY',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.9,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              if (widget.suggestedByFilter != null)
                                TextButton(
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    widget.onSuggestedByFilterChanged?.call(null);
                                  },
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.textPrimary,
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    'Clear',
                                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                                  ),
                                ),
                              IconButton(
                                icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.textSecondary),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => Navigator.pop(ctx),
                              ),
                            ],
                          ),
                          if (widget.suggestorOptions.length > 3) ...[
                            const SizedBox(height: 10),
                            Container(
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppColors.background,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.primary.withValues(alpha: 0.25)),
                              ),
                              child: TextField(
                                onChanged: (val) => setModalState(() => friendSearch = val),
                                style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary),
                                decoration: const InputDecoration(
                                  isDense: true,
                                  hintText: 'Find a friend...',
                                  hintStyle: TextStyle(fontSize: 12, color: AppColors.textMuted),
                                  prefixIcon: Icon(Icons.search_rounded, size: 17, color: AppColors.textMuted),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: AppColors.border),
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                            leading: const Icon(Icons.grid_view_rounded, size: 18, color: AppColors.textPrimary),
                            title: const Text(
                              'All Titles',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            trailing: widget.suggestedByFilter == null
                                ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20)
                                : null,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            tileColor: widget.suggestedByFilter == null
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : Colors.transparent,
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onSuggestedByFilterChanged?.call(null);
                            },
                          ),
                          ListTile(
                            dense: true,
                            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                            leading: const Icon(Icons.auto_awesome_rounded, size: 18, color: AppColors.primaryDark),
                            title: const Text(
                              'All Friend Suggestions',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (totalInTab > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      '$totalInTab',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w900,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                if (widget.suggestedByFilter == 'any') ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
                                ],
                              ],
                            ),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            tileColor: widget.suggestedByFilter == 'any'
                                ? AppColors.primary.withValues(alpha: 0.12)
                                : Colors.transparent,
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onSuggestedByFilterChanged?.call('any');
                            },
                          ),
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 8),
                            child: Divider(height: 1, color: AppColors.border),
                          ),
                          if (widget.isSuggestorsLoading && widget.suggestorOptions.isEmpty)
                            const Padding(
                              padding: EdgeInsets.all(20),
                              child: Center(
                                child: Text(
                                  'Loading friends...',
                                  style: TextStyle(fontSize: 13, color: AppColors.textMuted),
                                ),
                              ),
                            )
                          else if (filteredFriends.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Center(
                                child: Text(
                                  widget.suggestorOptions.isEmpty
                                      ? 'No friend suggestions recorded yet.'
                                      : 'No friends matching "$friendSearch"',
                                  style: const TextStyle(fontSize: 13, color: AppColors.textMuted),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          else
                            ...filteredFriends.map((friend) {
                              final isSelected = widget.suggestedByFilter == friend.id;
                              final displayName = (friend.displayName?.trim().isNotEmpty ?? false)
                                  ? friend.displayName!
                                  : friend.username;
                              return Opacity(
                                opacity: friend.count > 0 ? 1.0 : 0.65,
                                child: ListTile(
                                  dense: true,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                  leading: WHAvatar(
                                    imageUrl: friend.profilePictureUrl,
                                    name: displayName,
                                    radius: 17,
                                  ),
                                  title: Text(
                                    displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 13.5,
                                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  subtitle: Text(
                                    !friend.isFriend && friend.count > 0
                                        ? '@${friend.username} · Past suggestor'
                                        : '@${friend.username}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11.5,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: friend.count > 0
                                              ? AppColors.primary
                                              : AppColors.border.withValues(alpha: 0.5),
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          '${friend.count}',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w900,
                                            color: friend.count > 0
                                                ? AppColors.textPrimary
                                                : AppColors.textSecondary,
                                          ),
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(width: 6),
                                        const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20),
                                      ],
                                    ],
                                  ),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                  tileColor: isSelected
                                      ? AppColors.primary.withValues(alpha: 0.12)
                                      : Colors.transparent,
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    widget.onSuggestedByFilterChanged?.call(friend.id);
                                  },
                                ),
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentOption = widget.sortOptions.firstWhere(
      (opt) => opt.value == widget.sortBy,
      orElse: () => widget.sortOptions.isNotEmpty ? widget.sortOptions.first : const WHSortOption(value: '', label: 'Sort'),
    );
    final shortLabel = _formatShortLabel(currentOption.label);

    final typeOptions = widget.typeOptions ?? const [
      WHTypeFilterOption(value: null, label: 'All', icon: Icons.grid_view_rounded),
      WHTypeFilterOption(value: 'MOVIE', label: 'Movies', icon: Icons.movie_outlined),
      WHTypeFilterOption(value: 'TV_SHOW', label: 'TV Shows', icon: Icons.tv_rounded),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              // Search box
              if (widget.onSearchChanged != null)
                Expanded(
                  child: Container(
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                    ),
                    child: TextField(
                      controller: _controller,
                      onChanged: widget.onSearchChanged,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: widget.placeholder,
                        hintStyle: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          color: AppColors.textMuted,
                        ),
                        prefixIcon: widget.isLoading
                            ? const Center(
                                child: WHBeeSpinner(size: 14),
                              )
                            : const Icon(Icons.search_rounded, size: 18, color: AppColors.textMuted),
                        suffixIcon: widget.search.isNotEmpty
                            ? GestureDetector(
                                onTap: () => widget.onSearchChanged?.call(''),
                                child: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMuted),
                              )
                            : null,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                      ),
                    ),
                  ),
                ),

              const SizedBox(width: 8),

              // Sort selector pill
              Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => _showSortPicker(context),
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 42,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sort_rounded, size: 16, color: AppColors.primaryDark),
                        const SizedBox(width: 6),
                        Text(
                          shortLabel.toUpperCase(),
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                            color: AppColors.primaryDark,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.arrow_drop_down_rounded, size: 18, color: AppColors.primaryDark),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Type + Suggested By Filter Chips Row
          if (widget.onTypeFilterChanged != null || widget.onSuggestedByFilterChanged != null) ...[
            const SizedBox(height: 8),
            SizedBox(
              height: 34,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  if (widget.onTypeFilterChanged != null)
                    ...List.generate(typeOptions.length, (index) {
                      final opt = typeOptions[index];
                      final isSelected = widget.typeFilter == opt.value || (widget.typeFilter == null && opt.value == null);
                      return Padding(
                        padding: EdgeInsets.only(right: index < typeOptions.length - 1 ? 6 : 0),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => widget.onTypeFilterChanged?.call(opt.value),
                            borderRadius: BorderRadius.circular(10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: isSelected ? AppColors.primary : AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isSelected ? AppColors.primary : AppColors.border,
                                  width: 1,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppColors.primary.withValues(alpha: 0.25),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1.5),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (opt.icon != null) ...[
                                    Icon(
                                      opt.icon,
                                      size: 14,
                                      color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  Text(
                                    opt.label,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11.5,
                                      fontWeight: isSelected ? FontWeight.w900 : FontWeight.w600,
                                      color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  if (widget.onTypeFilterChanged != null && widget.onSuggestedByFilterChanged != null)
                    Container(
                      width: 1,
                      margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                      color: AppColors.border,
                    ),
                  if (widget.onSuggestedByFilterChanged != null)
                    Builder(
                      builder: (context) {
                        final activeId = widget.suggestedByFilter;
                        final isActive = activeId != null;
                        final selectedFriend = (isActive && activeId != 'any')
                            ? widget.suggestorOptions.where((u) => u.id == activeId).firstOrNull
                            : null;
                        final chipLabel = selectedFriend != null
                            ? 'From ${(selectedFriend.displayName?.trim().isNotEmpty ?? false) ? selectedFriend.displayName : "@${selectedFriend.username}"}'
                            : (activeId == 'any'
                                ? 'All Suggestions'
                                : (isActive ? 'Filtered Suggestor' : 'Suggested by'));

                        return Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () => _showSuggestorPicker(context),
                            borderRadius: BorderRadius.circular(10),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: EdgeInsets.fromLTRB(10, 6, isActive ? 6 : 8, 6),
                              decoration: BoxDecoration(
                                color: isActive ? AppColors.primary : AppColors.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isActive
                                      ? AppColors.primary
                                      : AppColors.primary.withValues(alpha: 0.4),
                                  width: 1,
                                ),
                                boxShadow: isActive
                                    ? [
                                        BoxShadow(
                                          color: AppColors.primary.withValues(alpha: 0.25),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1.5),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (selectedFriend != null) ...[
                                    WHAvatar(
                                      imageUrl: selectedFriend.profilePictureUrl,
                                      name: selectedFriend.displayName ?? selectedFriend.username,
                                      radius: 8.5,
                                    ),
                                    const SizedBox(width: 5),
                                  ] else ...[
                                    Icon(
                                      activeId == 'any' ? Icons.auto_awesome_rounded : Icons.recommend_outlined,
                                      size: 14,
                                      color: isActive ? AppColors.textPrimary : AppColors.primaryDark,
                                    ),
                                    const SizedBox(width: 5),
                                  ],
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 140),
                                    child: Text(
                                      chipLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 11.5,
                                        fontWeight: isActive ? FontWeight.w900 : FontWeight.w700,
                                        color: isActive ? AppColors.textPrimary : AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  if (isActive)
                                    GestureDetector(
                                      onTap: () => widget.onSuggestedByFilterChanged?.call(null),
                                      child: const Padding(
                                        padding: EdgeInsets.all(2),
                                        child: Icon(
                                          Icons.close_rounded,
                                          size: 14,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    )
                                  else
                                    const Icon(
                                      Icons.arrow_drop_down_rounded,
                                      size: 17,
                                      color: AppColors.primaryDark,
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
