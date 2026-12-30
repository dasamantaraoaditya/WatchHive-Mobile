import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:intl/intl.dart';
import '../../../core/api/api_endpoints.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/models/entry.dart';
import '../../../shared/models/models.dart';
import '../../../shared/models/user.dart';
import '../../../shared/widgets/shared_widgets.dart';
import '../repositories/entries_repository.dart';
import '../repositories/suggestions_repository.dart';
import '../repositories/watchlist_repository.dart';
import 'entries_screen.dart';
import '../providers/continue_watching_provider.dart';
import '../../feed/providers/feed_provider.dart';
import '../../../core/utils/error_handler.dart';
import '../../../core/utils/playback_time.dart';
import '../../profile/repositories/user_repository.dart';
import '../../search/repositories/search_repository.dart';
import '../widgets/platform_logo_badge.dart';
import '../widgets/post_log_success_dialog.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/offline_sync_manager.dart';
import '../../../core/services/offline_storage_service.dart';
import '../../auth/providers/auth_provider.dart';
import '../../profile/widgets/add_friends_sheet.dart';
import '../../profile/services/honey_badge_service.dart';

class _LocationPreset {
  final String label;
  final String value;
  final List<String> altValues;
  final Color color;

  const _LocationPreset({
    required this.label,
    required this.value,
    this.altValues = const [],
    required this.color,
  });
}

const _locationPresets = [
  _LocationPreset(label: 'Cinema', value: 'Cinema', color: Color(0xFFE53935)),
  _LocationPreset(label: 'Home', value: 'Home', color: Color(0xFFF39C12)),
  _LocationPreset(label: 'Netflix', value: 'Netflix', color: Color(0xFFE50914)),
  _LocationPreset(label: 'Hotstar', value: 'Disney+ Hotstar', altValues: ['Disney+', 'Hotstar'], color: Color(0xFF00A8E8)),
  _LocationPreset(label: 'Prime', value: 'Prime Video', altValues: ['Prime'], color: Color(0xFF00A8E8)),
  _LocationPreset(label: 'JioCinema', value: 'JioCinema', color: Color(0xFFD80064)),
  _LocationPreset(label: 'YouTube', value: 'YouTube', color: Color(0xFFFF0000)),
  _LocationPreset(label: 'Apple TV+', value: 'Apple TV+', color: Color(0xFFFFFFFF)),
  _LocationPreset(label: 'On the Go', value: 'On the Go', altValues: ['Mobile'], color: Color(0xFF00D2D3)),
];

const _quickTagPresets = [
  'Masterpiece',
  'MindBending',
  'ComfortWatch',
  'Cinematography',
  'WeekendBinge',
  'PlotTwist',
  'CultClassic',
];

class AddEntrySheet extends ConsumerStatefulWidget {
  final Entry? editEntry;
  final int? prefillTmdbId;
  final String? prefillType;
  final String? prefillTitle;
  final String? prefillPosterPath;
  final User? prefillSuggestor;
  final String? prefillSuggestedByUserId;
  final bool? prefillIsWatching;
  final int? prefillSeason;
  final String? syncQueueId;
  final VoidCallback? onSuccess;

  const AddEntrySheet({
    super.key,
    this.editEntry,
    this.prefillTmdbId,
    this.prefillType,
    this.prefillTitle,
    this.prefillPosterPath,
    this.prefillSuggestor,
    this.prefillSuggestedByUserId,
    this.prefillIsWatching,
    this.prefillSeason,
    this.syncQueueId,
    this.onSuccess,
  });

  /// Normalizes any prefill/raw media type variant ('movie', 'tv', 'TV_SHOW', etc.)
  /// to canonical backend enum values: 'MOVIE', 'TV_SHOW', or 'EPISODE'.
  static String normalizeEntryType(String? rawType) {
    final t = (rawType ?? '').trim().toUpperCase();
    if (t == 'TV' || t == 'TV_SHOW' || t == 'SERIES') return 'TV_SHOW';
    if (t == 'EPISODE') return 'EPISODE';
    return 'MOVIE';
  }

  @override
  ConsumerState<AddEntrySheet> createState() => _AddEntrySheetState();
}

class _AddEntrySheetState extends ConsumerState<AddEntrySheet> {
  final _scrollController = ScrollController();

  final _mediaKey = GlobalKey();
  final _scoreKey = GlobalKey();
  final _dateKey = GlobalKey();
  final _reviewKey = GlobalKey();
  final _locationKey = GlobalKey();
  final _suggestedByKey = GlobalKey();
  final _watchBuddiesKey = GlobalKey();
  final _tagsKey = GlobalKey();

  final _searchFocusNode = FocusNode();
  final _reviewFocusNode = FocusNode();
  final _locationFocusNode = FocusNode();
  final _suggestedByFocusNode = FocusNode();
  final _buddyFocusNode = FocusNode();
  final _tagFocusNode = FocusNode();

  Timer? _friendDebounce;
  Timer? _buddyDebounce;
  Timer? _mediaDebounce;

  final _titleController = TextEditingController();
  final _reviewController = TextEditingController();
  final _searchController = TextEditingController();
  final _suggestedByController = TextEditingController();
  final _buddyController = TextEditingController();
  final _locationController = TextEditingController();
  final _tagController = TextEditingController();

  int _tmdbId = 0;
  String _type = 'MOVIE';
  double _rating = 0.0;
  bool _isRewatch = false;
  bool _isWatching = false;
  bool _postToFeed = true;
  bool _isLoading = false;
  String _watchLocation = '';
  List<String> _tags = [];
  Set<int> _selectedSeasons = <int>{};
  int? get _currentSeason => _selectedSeasons.isNotEmpty ? (_selectedSeasons.toList()..sort()).last : null;
  int _progressHours = 0;
  int _progressMinutes = 0;
  int _progressRemSeconds = 0;

  List<int> get _availableSeasons {
    if (_mediaDetails != null) {
      if (_mediaDetails!['seasons'] is List) {
        final rawSeasons = _mediaDetails!['seasons'] as List;
        final list = rawSeasons
            .map((s) => s is Map ? s['season_number'] : null)
            .whereType<num>()
            .map((n) => n.toInt())
            .where((s) => s > 0)
            .toSet()
            .toList()
          ..sort();
        if (list.isNotEmpty) return list;
      }
      final numSeasons = (_mediaDetails!['number_of_seasons'] as num?)?.toInt();
      if (numSeasons != null && numSeasons > 0) {
        return List<int>.generate(numSeasons, (i) => i + 1);
      }
    }
    if (_selectedSeasons.isNotEmpty) {
      final list = _selectedSeasons.toList()..sort();
      final maxSeason = list.last;
      return List<int>.generate(maxSeason > 5 ? maxSeason : 5, (i) => i + 1);
    }
    return const [1, 2, 3, 4, 5];
  }
  DateTime _watchedDate = DateTime.now();
  DateTime? _startedAt;
  bool _hasStartedDate = false;
  bool _hasStartedTime = true;
  bool _hasWatchedDate = true;
  bool _hasWatchedTime = true;
  bool _hasWatchedBefore = false;
  Entry? _previousEntry;

  List<MediaResult> _searchResults = [];
  bool _isSearching = false;
  int _mediaSearchRequestId = 0;
  bool _showMediaPicker = false;
  MediaResult? _selectedMedia;
  Map<String, dynamic>? _mediaDetails;

  String? _suggestedByUserId;
  String? _suggestorUsername;
  String? _suggestorDisplayName;
  String? _suggestorAvatar;
  List<User> _friendResults = [];
  bool _isSearchingFriends = false;
  bool _showFriendPicker = false;
  List<User>? _cachedFollowers;

  List<User> _selectedWatchBuddies = [];
  List<User> _buddyResults = [];
  bool _isSearchingBuddies = false;
  bool _showBuddyPicker = false;
  List<User> _frequentBuddies = [];

  bool get isEditing => widget.editEntry != null;
  bool get _canChangeMedia =>
      !isEditing || widget.syncQueueId != null || widget.editEntry?.isPendingSync == true;
  bool _clearedMediaForReSelection = false;

  @override
  void initState() {
    super.initState();

    // Auto-scroll hooks so active fields are always smoothly positioned above the keyboard
    _searchFocusNode.addListener(() {
      if (_searchFocusNode.hasFocus) {
        _scrollToKey(_mediaKey, alignment: 0.0);
      }
    });

    _reviewFocusNode.addListener(() {
      if (_reviewFocusNode.hasFocus) {
        _scrollToKey(_reviewKey, alignment: 0.08);
      }
    });

    _locationFocusNode.addListener(() {
      if (_locationFocusNode.hasFocus) {
        _scrollToKey(_locationKey, alignment: 0.08);
      }
    });

    _suggestedByFocusNode.addListener(() {
      if (_suggestedByFocusNode.hasFocus) {
        if (!_showFriendPicker) {
          setState(() => _showFriendPicker = true);
        }
        if (_friendResults.isEmpty && !_isSearchingFriends) {
          _searchFriends('');
        }
        _scrollToKey(_suggestedByKey, alignment: 0.05);
      }
    });

    _buddyFocusNode.addListener(() {
      if (_buddyFocusNode.hasFocus) {
        if (!_showBuddyPicker) {
          setState(() => _showBuddyPicker = true);
        }
        if (_buddyResults.isEmpty && !_isSearchingBuddies) {
          _searchBuddies('');
        }
        _scrollToKey(_watchBuddiesKey, alignment: 0.05);
      }
    });

    _tagFocusNode.addListener(() {
      if (_tagFocusNode.hasFocus) {
        _scrollToKey(_tagsKey, alignment: 0.1);
      }
    });



    if (isEditing) {
      final e = widget.editEntry!;
      if (e.watchBuddies.isNotEmpty) {
        _selectedWatchBuddies = List<User>.from(e.watchBuddies);
      }
      _tmdbId = e.tmdbId;
      _titleController.text = e.title;
      _reviewController.text = e.review ?? '';
      _suggestedByUserId = e.suggestedByUserId ?? e.suggestedByUser?.id;
      _suggestorUsername = e.suggestedByUser?.username;
      _suggestorDisplayName = e.suggestedByUser?.displayName;
      _suggestorAvatar = e.suggestedByUser?.profilePictureUrl;
      _type = AddEntrySheet.normalizeEntryType(e.type);
      _rating = e.rating ?? 0.0;
      _isRewatch = e.isRewatch;
      _isWatching = widget.prefillIsWatching ?? e.isWatching;
      _postToFeed = e.postToFeed;
      _watchLocation = e.watchLocation ?? '';
      _locationController.text = _watchLocation;
      _tags = List<String>.from(e.tags);
      _selectedSeasons = <int>{
        if (e.seasons.isNotEmpty) ...e.seasons
        else if (e.currentSeason != null) e.currentSeason!
        else if (widget.prefillSeason != null) widget.prefillSeason!
      };
      _startedAt = e.startedAt?.toLocal() ??
          (e.isWatching && e.hasExactWatchDate ? e.watchedAt.toLocal() : null);
      _hasStartedDate = _startedAt != null;
      _hasStartedTime = _startedAt != null && (_startedAt!.hour != 0 || _startedAt!.minute != 0);
      if (e.progressSeconds != null && e.progressSeconds! > 0) {
        final hms = splitSecondsToHms(e.progressSeconds);
        _progressHours = hms.hours;
        _progressMinutes = hms.minutes;
        _progressRemSeconds = hms.seconds;
      }

      // Determine accurate watch date & time
      if (widget.prefillIsWatching == false && e.isWatching) {
        // User explicitly tapped "Mark as Completed" to complete a currently-watching entry
        _watchedDate = DateTime.now();
        _hasWatchedDate = true;
        _hasWatchedTime = true;
      } else if (!e.isWatching && e.completedAt != null) {
        // Already completed entry with completedAt timestamp
        _watchedDate = e.completedAt!.toLocal();
        _hasWatchedDate = true;
        _hasWatchedTime = (e.completedAt!.hour != 0 || e.completedAt!.minute != 0);
      } else if (e.hasExactWatchDate) {
        _watchedDate = e.watchedAt.toLocal();
        _hasWatchedDate = true;
        _hasWatchedTime = (e.watchedAt.hour != 0 || e.watchedAt.minute != 0);
      } else {
        _watchedDate = DateTime.now();
        _hasWatchedDate = false;
        _hasWatchedTime = false;
      }

      if (_watchedDate.isAfter(DateTime.now())) {
        _watchedDate = DateTime.now();
      }
      if (_tmdbId > 0) _loadMediaDetails(_tmdbId, _type);
    } else {
      if (widget.prefillTitle != null && widget.prefillTitle!.trim().isNotEmpty) {
        _titleController.text = widget.prefillTitle!.trim();
      }
      if (widget.prefillIsWatching != null) {
        _isWatching = widget.prefillIsWatching!;
      }
      if (_isWatching) {
        _startedAt = DateTime.now();
        _hasStartedDate = true;
        _hasStartedTime = true;
      } else {
        _hasStartedDate = false;
        _startedAt = null;
        _hasStartedTime = true;
      }
      if (widget.prefillTmdbId != null) {
        _tmdbId = widget.prefillTmdbId!;
      }
      if (widget.prefillType != null) {
        _type = AddEntrySheet.normalizeEntryType(widget.prefillType);
      }
      if (widget.prefillSeason != null) {
        _selectedSeasons = <int>{widget.prefillSeason!};
      }
      if (widget.prefillSuggestor != null) {
        _suggestedByUserId = widget.prefillSuggestor!.id;
        _suggestorUsername = widget.prefillSuggestor!.username;
        _suggestorDisplayName = widget.prefillSuggestor!.displayName;
        _suggestorAvatar = widget.prefillSuggestor!.profilePictureUrl;
      } else if (widget.prefillSuggestedByUserId != null && widget.prefillSuggestedByUserId!.isNotEmpty) {
        _suggestedByUserId = widget.prefillSuggestedByUserId;
        _fetchSuggestorProfile(_suggestedByUserId!);
      }
      if (_tmdbId > 0) {
        _loadMediaDetails(_tmdbId, _type);
        _checkPreviousWatch(_tmdbId, season: _currentSeason);
        if (_suggestedByUserId == null || _suggestedByUserId!.isEmpty) {
          _checkSuggestionsForTmdbId(_tmdbId);
          _checkWatchlistSuggestionsForTmdbId(_tmdbId);
        }
      }
    }
  }

  @override
  void dispose() {
    _friendDebounce?.cancel();
    _buddyDebounce?.cancel();
    _mediaDebounce?.cancel();
    _scrollController.dispose();
    _searchFocusNode.dispose();
    _reviewFocusNode.dispose();
    _locationFocusNode.dispose();
    _suggestedByFocusNode.dispose();
    _buddyFocusNode.dispose();
    _tagFocusNode.dispose();
    _titleController.dispose();
    _reviewController.dispose();
    _searchController.dispose();
    _suggestedByController.dispose();
    _buddyController.dispose();
    _locationController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  void _scrollToKey(GlobalKey key, {double alignment = 0.08}) {
    void executeScroll() {
      if (!mounted) return;
      final keyContext = key.currentContext;
      if (keyContext != null && keyContext.mounted && _scrollController.hasClients) {
        final renderObj = keyContext.findRenderObject();
        if (renderObj != null && renderObj.attached) {
          Scrollable.ensureVisible(
            keyContext,
            alignment: alignment,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      }
    }

    WidgetsBinding.instance.addPostFrameCallback((_) {
      executeScroll();
      Future.delayed(const Duration(milliseconds: 220), executeScroll);
    });
  }

  Widget _buildQuickNavStrip() {
    final hasMedia = _tmdbId > 0 || _selectedMedia != null || isEditing;
    final hasScore = _rating > 0;
    final hasReview = _reviewController.text.trim().isNotEmpty;
    final hasLocation = _watchLocation.trim().isNotEmpty;
    final hasFriend = _suggestedByUserId != null && _suggestedByUserId!.isNotEmpty;
    final hasTags = _tags.isNotEmpty;

    return Container(
      height: 44,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(bottom: BorderSide(color: AppColors.border, width: 0.8)),
      ),
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        children: [
          _buildNavPill(
            label: hasMedia ? 'Title ✓' : '1. Title',
            icon: Icons.movie_outlined,
            isCompleted: hasMedia,
            onTap: () {
              _scrollToKey(_mediaKey, alignment: 0.0);
              if (!hasMedia) _searchFocusNode.requestFocus();
            },
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: hasScore ? '${_rating.toStringAsFixed(1)} ★' : '2. Score',
            icon: Icons.star_rounded,
            isCompleted: hasScore,
            onTap: () => _scrollToKey(_scoreKey, alignment: 0.08),
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: _isWatching
                ? (_hasStartedDate && _startedAt != null ? DateFormat('MMM dd').format(_startedAt!) : 'Active')
                : (_hasWatchedDate ? DateFormat('MMM dd').format(_watchedDate) : 'Past Watch'),
            icon: Icons.calendar_today_rounded,
            isCompleted: true,
            onTap: () => _scrollToKey(_dateKey, alignment: 0.08),
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: hasReview ? 'Review ✓' : 'Review',
            icon: Icons.rate_review_outlined,
            isCompleted: hasReview,
            onTap: () {
              _scrollToKey(_reviewKey, alignment: 0.08);
              _reviewFocusNode.requestFocus();
            },
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: hasLocation ? _watchLocation : 'Place',
            icon: Icons.location_on_outlined,
            isCompleted: hasLocation,
            onTap: () {
              _scrollToKey(_locationKey, alignment: 0.08);
              _locationFocusNode.requestFocus();
            },
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: hasFriend
                ? (_suggestorUsername != null ? '@$_suggestorUsername' : 'Friend ✓')
                : 'Friend',
            icon: Icons.people_outline_rounded,
            isCompleted: hasFriend,
            isHighlighted: !hasFriend,
            onTap: () {
              _scrollToKey(_suggestedByKey, alignment: 0.05);
              if (!hasFriend) {
                _suggestedByFocusNode.requestFocus();
                if (_friendResults.isEmpty && !_isSearchingFriends) {
                  _searchFriends('');
                }
              }
            },
          ),
          const SizedBox(width: 8),
          _buildNavPill(
            label: hasTags ? '${_tags.length} Tags' : 'Tags',
            icon: Icons.sell_outlined,
            isCompleted: hasTags,
            onTap: () {
              _scrollToKey(_tagsKey, alignment: 0.1);
              _tagFocusNode.requestFocus();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNavPill({
    required String label,
    required IconData icon,
    required bool isCompleted,
    bool isHighlighted = false,
    required VoidCallback onTap,
  }) {
    final bgColor = isCompleted
        ? AppColors.primary.withValues(alpha: 0.16)
        : (isHighlighted ? AppColors.surfaceElevated : AppColors.surface);
    final borderColor = isCompleted
        ? AppColors.primary
        : AppColors.border;
    final textColor = isCompleted
        ? AppColors.textPrimary
        : AppColors.textSecondary;
    final iconColor = isCompleted
        ? const Color(0xFF2D2926)
        : AppColors.textMuted;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: borderColor, width: isCompleted ? 1.2 : 0.8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 13, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 11,
                  fontWeight: isCompleted ? FontWeight.w800 : FontWeight.w600,
                  color: textColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadMediaDetails(int tmdbId, String type) async {
    try {
      final mediaType = (type == 'TV_SHOW' || type == 'tv') ? 'tv' : 'movie';
      final details = mediaType == 'tv'
          ? await ref.read(searchRepositoryProvider).getTvDetails(tmdbId)
          : await ref.read(searchRepositoryProvider).getMovieDetails(tmdbId);
      if (mounted) {
        setState(() {
          _mediaDetails = details;
          if (_titleController.text.trim().isEmpty) {
            final fetched = (details['title'] ??
                    details['name'] ??
                    details['original_title'] ??
                    details['original_name'] ??
                    '')
                .toString()
                .trim();
            if (fetched.isNotEmpty) {
              _titleController.text = fetched;
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _checkPreviousWatch(int tmdbId, {int? season, List<int>? seasons}) async {
    if (tmdbId <= 0 || isEditing) {
      if (mounted) {
        setState(() {
          _hasWatchedBefore = false;
          _previousEntry = null;
        });
      }
      return;
    }
    try {
      final effectiveSeasons = _type == 'TV_SHOW'
          ? (seasons ?? (_selectedSeasons.isNotEmpty ? (_selectedSeasons.toList()..sort()) : null))
          : null;
      final effectiveSeason = _type == 'TV_SHOW' ? (season ?? _currentSeason) : null;
      final result = await ref.read(entriesRepositoryProvider).checkPreviousWatch(
        tmdbId,
        season: effectiveSeason,
        seasons: effectiveSeasons,
      );
      if (mounted && result.hasWatched) {
        setState(() {
          _hasWatchedBefore = true;
          _previousEntry = result.existingEntry;
          _isRewatch = true;
        });
      } else if (mounted) {
        setState(() {
          _hasWatchedBefore = false;
          _previousEntry = null;
        });
      }
    } catch (_) {}
  }

  Future<void> _checkSuggestionsForTmdbId(int tmdbId) async {
    try {
      final groups = await ref.read(suggestionsRepositoryProvider).getMySuggestions();
      final matches = groups.where((g) => g.tmdbId == tmdbId).toList();
      if (matches.isNotEmpty && matches.first.suggestors.isNotEmpty && mounted) {
        final s = matches.first.suggestors.first;
        setState(() {
          _suggestedByUserId = s.id;
          _suggestorUsername = s.username;
          _suggestorDisplayName = s.displayName;
          _suggestorAvatar = s.profilePictureUrl;
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchSuggestorProfile(String userId) async {
    try {
      final user = await ref.read(userRepositoryProvider).getUserProfile(userId);
      if (mounted) {
        setState(() {
          _suggestorUsername = user.username;
          _suggestorDisplayName = user.displayName;
          _suggestorAvatar = user.profilePictureUrl;
        });
      }
    } catch (_) {}
  }

  Future<void> _checkWatchlistSuggestionsForTmdbId(int tmdbId) async {
    if (_suggestedByUserId != null && _suggestedByUserId!.isNotEmpty) return;
    try {
      final data = await ref.read(watchlistRepositoryProvider).getWatchlist();
      final items = data['items'] as List<dynamic>? ?? [];
      final match = items.firstWhere(
        (it) => (it['tmdbId'] as num?)?.toInt() == tmdbId || it['tmdbId'].toString() == tmdbId.toString(),
        orElse: () => null,
      );
      if (match != null && mounted) {
        final userMap = match['suggestedByUser'] as Map<String, dynamic>?;
        final uid = match['suggestedByUserId'] as String? ?? userMap?['id'] as String?;
        final uname = userMap?['username'] as String? ?? match['suggestedByUsername'] as String?;
        if (uid != null && uid.isNotEmpty) {
          setState(() {
            _suggestedByUserId = uid;
            _suggestorUsername = uname;
            _suggestorDisplayName = userMap?['displayName'] as String?;
            _suggestorAvatar = userMap?['profilePictureUrl'] as String?;
          });
          if (_suggestorUsername == null || _suggestorUsername!.isEmpty) {
            _fetchSuggestorProfile(uid);
          }
        }
      }
    } catch (_) {}
  }

  Future<void> _searchMedia(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      _mediaSearchRequestId++;
      if (mounted) {
        setState(() {
          _searchResults = [];
          _showMediaPicker = false;
          _isSearching = false;
        });
      }
      return;
    }
    final requestId = ++_mediaSearchRequestId;
    setState(() {
      _isSearching = true;
      _showMediaPicker = true;
    });
    try {
      final results = await ref.read(searchRepositoryProvider).searchMedia(trimmed);
      if (!mounted || requestId != _mediaSearchRequestId) return;
      if (results.isNotEmpty) {
        setState(() => _searchResults = results.take(8).toList());
      } else {
        // Online search returned nothing; check local cache
        final local = await ref.read(offlineStorageServiceProvider).searchLocalMedia(trimmed);
        if (!mounted || requestId != _mediaSearchRequestId) return;
        if (local.isNotEmpty) {
          final mapped = local.map((l) => MediaResult(
            id: l['id'] as int,
            title: l['title'] as String,
            mediaType: l['mediaType'] as String,
            posterPath: l['posterPath'] as String?,
            releaseDate: l['year'] as String?,
          )).toList();
          setState(() => _searchResults = mapped.take(8).toList());
        } else {
          setState(() => _searchResults = []);
        }
      }
    } catch (_) {
      // Network failed or offline: fall back to local media cache
      try {
        final local = await ref.read(offlineStorageServiceProvider).searchLocalMedia(trimmed);
        if (!mounted || requestId != _mediaSearchRequestId) return;
        if (local.isNotEmpty) {
          final mapped = local.map((l) => MediaResult(
            id: l['id'] as int,
            title: l['title'] as String,
            mediaType: l['mediaType'] as String,
            posterPath: l['posterPath'] as String?,
            releaseDate: l['year'] as String?,
          )).toList();
          setState(() => _searchResults = mapped.take(8).toList());
        } else {
          setState(() => _searchResults = []);
        }
      } catch (_) {
        if (mounted && requestId == _mediaSearchRequestId) {
          setState(() => _searchResults = []);
        }
      }
    } finally {
      if (mounted && requestId == _mediaSearchRequestId) {
        setState(() => _isSearching = false);
      }
    }
  }

  Future<void> _searchFriends(String query) async {
    setState(() {
      _isSearchingFriends = true;
      _showFriendPicker = true;
    });
    _scrollToKey(_suggestedByKey, alignment: 0.05);
    try {
      if (_cachedFollowers == null) {
        final userRepo = ref.read(userRepositoryProvider);
        final me = await userRepo.getCurrentUser();
        final followers = await userRepo.getFollowers(me.id).catchError((_) => <User>[]);
        _cachedFollowers = followers.where((u) => u.id != me.id).toList();
      }

      final all = _cachedFollowers ?? <User>[];
      final trimmed = query.trim().toLowerCase();
      final results = trimmed.isEmpty
          ? all
          : all.where((u) {
              final name = (u.displayName ?? '').toLowerCase();
              final username = u.username.toLowerCase();
              return name.contains(trimmed) || username.contains(trimmed);
            }).toList();

      if (mounted) {
        setState(() {
          _friendResults = results;
          _isSearchingFriends = false;
        });
        _scrollToKey(_suggestedByKey, alignment: 0.05);
      }
    } catch (_) {
      if (mounted) setState(() => _isSearchingFriends = false);
    }
  }

  Future<void> _searchBuddies(String query, {bool prefetch = false}) async {
    if (!prefetch) {
      setState(() {
        _isSearchingBuddies = true;
        _showBuddyPicker = true;
      });
      _scrollToKey(_watchBuddiesKey, alignment: 0.05);
    } else {
      _isSearchingBuddies = true;
    }
    try {
      final results = await ref.read(userRepositoryProvider).getTaggableFriends(query: query, limit: 15);
      if (mounted) {
        setState(() {
          _buddyResults = results;
          if (query.trim().isEmpty && _frequentBuddies.isEmpty) {
            _frequentBuddies = results.take(5).toList();
          }
          _isSearchingBuddies = false;
        });
        if (!prefetch) {
          _scrollToKey(_watchBuddiesKey, alignment: 0.05);
        }
      }
    } catch (_) {
      if (mounted) setState(() => _isSearchingBuddies = false);
    }
  }

  void _toggleBuddy(User user) {
    HapticFeedback.lightImpact();
    setState(() {
      final idx = _selectedWatchBuddies.indexWhere((u) => u.id == user.id);
      if (idx >= 0) {
        _selectedWatchBuddies.removeAt(idx);
      } else {
        _selectedWatchBuddies.add(user);
      }
    });
  }

  void _addTag([String? customTag]) {
    final t = (customTag ?? _tagController.text).trim().replaceAll('#', '');
    if (t.isNotEmpty && !_tags.contains(t)) {
      setState(() {
        _tags.add(t);
        if (customTag == null) _tagController.clear();
      });
      HapticFeedback.lightImpact();
    }
  }

  void _removeTag(String tag) {
    setState(() => _tags.remove(tag));
    HapticFeedback.lightImpact();
  }

  Future<void> _pickStartedDate() async {
    final now = DateTime.now();
    final effectiveCurrent = _startedAt ?? (_hasWatchedDate ? _watchedDate : now);
    final maxDate = DateTime(now.year, now.month, now.day);
    final initial = effectiveCurrent.isAfter(maxDate) ? maxDate : effectiveCurrent;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: maxDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.black,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null || !mounted) return;

    var candidate = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      _hasStartedTime ? (_startedAt?.hour ?? 12) : 12,
      _hasStartedTime ? (_startedAt?.minute ?? 0) : 0,
    );

    if (candidate.isAfter(now)) {
      candidate = now;
    }

    if (mounted) {
      setState(() {
        _hasStartedDate = true;
        _startedAt = candidate;
        if (!_isWatching && _hasWatchedDate && _startedAt!.isAfter(_watchedDate)) {
          _watchedDate = _startedAt!;
        }
      });
    }
  }

  Future<void> _pickStartedTime() async {
    final now = DateTime.now();
    final effectiveCurrent = _startedAt ?? (_hasWatchedDate ? _watchedDate : now);
    final initialTime = _hasStartedTime ? TimeOfDay.fromDateTime(effectiveCurrent) : TimeOfDay.now();

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.black,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
          ),
          child: child!,
        );
      },
    );

    if (pickedTime != null && mounted) {
      final baseDate = _startedAt ?? now;
      var candidate = DateTime(
        baseDate.year,
        baseDate.month,
        baseDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );

      if (candidate.isAfter(now)) {
        candidate = now;
        WHAlert.showWarning(context, 'Start time cannot be in the future. Reset to current time.');
      }

      setState(() {
        _hasStartedDate = true;
        _hasStartedTime = true;
        _startedAt = candidate;
        if (!_isWatching && _hasWatchedDate && _startedAt!.isAfter(_watchedDate)) {
          _watchedDate = _startedAt!;
        }
      });
    }
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final maxDate = DateTime(now.year, now.month, now.day);
    final initial = _watchedDate.isAfter(maxDate) ? maxDate : _watchedDate;

    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(1900),
      lastDate: maxDate,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.black,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
          ),
          child: child!,
        );
      },
    );

    if (pickedDate == null || !mounted) return;

    var candidateDateTime = DateTime(
      pickedDate.year,
      pickedDate.month,
      pickedDate.day,
      _hasWatchedTime ? _watchedDate.hour : 12,
      _hasWatchedTime ? _watchedDate.minute : 0,
    );

    if (candidateDateTime.isAfter(now)) {
      candidateDateTime = now;
    }

    if (mounted) {
      setState(() {
        _hasWatchedDate = true;
        _watchedDate = candidateDateTime;
      });
    }
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final initialTime = _hasWatchedTime ? TimeOfDay.fromDateTime(_watchedDate) : TimeOfDay.now();
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.primary,
              onPrimary: Colors.black,
              surface: AppColors.surface,
              onSurface: AppColors.textPrimary,
            ),
            dialogTheme: const DialogThemeData(backgroundColor: AppColors.surface),
          ),
          child: child!,
        );
      },
    );

    if (pickedTime != null && mounted) {
      var candidate = DateTime(
        _watchedDate.year,
        _watchedDate.month,
        _watchedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
      if (candidate.isAfter(now)) {
        candidate = now;
        WHAlert.showWarning(context, 'Watch time cannot be in the future. Reset to current time.');
      }
      setState(() {
        _hasWatchedDate = true;
        _hasWatchedTime = true;
        _watchedDate = candidate;
      });
    }
  }

  Future<void> _save() async {
    var title = _titleController.text.trim();
    if (title.isEmpty) {
      final fallbackTitle = _selectedMedia?.title ??
          (_mediaDetails?['title'] ??
                  _mediaDetails?['name'] ??
                  _mediaDetails?['original_title'] ??
                  _mediaDetails?['original_name'])
              ?.toString()
              .trim() ??
          widget.prefillTitle?.trim() ??
          _searchController.text.trim();
      if (fallbackTitle.isNotEmpty) {
        title = fallbackTitle;
        _titleController.text = fallbackTitle;
      }
    }
    if (title.isEmpty) {
      WHAlert.showWarning(context, 'Please search or select a title.');
      return;
    }
    if (_hasWatchedBefore && !_isRewatch && !_isWatching) {
      WHAlert.showWarning(context, 'You have already watched this title. Rewatch must be enabled to log a duplicate entry.');
      return;
    }
    final now = DateTime.now();
    if (_watchedDate.isAfter(now)) {
      _watchedDate = now;
    }
    if (_startedAt != null && _startedAt!.isAfter(now)) {
      _startedAt = now;
    }
    if (!_isWatching && _hasWatchedDate && _startedAt != null && _startedAt!.isAfter(_watchedDate)) {
      _startedAt = _watchedDate;
    }
    final normalizedType = AddEntrySheet.normalizeEntryType(_type);
    setState(() => _isLoading = true);
    try {
      final poster = _selectedMedia?.posterPath ??
          _mediaDetails?['poster_path'] as String? ??
          widget.prefillPosterPath ??
          widget.editEntry?.posterPath;
      final backdrop = _mediaDetails?['backdrop_path'] as String? ??
          widget.editEntry?.backdropPath;
      final runtimeMinutes = (_mediaDetails?['runtime'] as num?)?.toInt();
      final totalRuntimeSeconds = (runtimeMinutes != null && runtimeMinutes > 0)
          ? runtimeMinutes * 60
          : widget.editEntry?.totalRuntimeSeconds;
      final savedProgressSeconds = _isWatching
          ? ((_progressHours > 0 || _progressMinutes > 0 || _progressRemSeconds > 0)
              ? hmsToSeconds(_progressHours, _progressMinutes, _progressRemSeconds)
              : null)
          : null;

      final data = {
        'tmdbId': _tmdbId > 0 ? _tmdbId : (_selectedMedia?.id ?? 0),
        'title': title,
        'type': normalizedType,
        if (_rating > 0) 'rating': (_rating.clamp(0.5, 10.0) * 10).round() / 10,
        if (_reviewController.text.trim().isNotEmpty) 'review': _reviewController.text.trim(),
        'isRewatch': _isRewatch,
        'isWatching': _isWatching,
        'postToFeed': _postToFeed,
        if (normalizedType == 'TV_SHOW' && _selectedSeasons.isNotEmpty) ...{
          'currentSeason': _currentSeason,
          'seasons': (_selectedSeasons.toList()..sort()),
        } else if (normalizedType == 'TV_SHOW') ...{
          'currentSeason': null,
          'seasons': null,
        },
        if (_watchLocation.trim().isNotEmpty) 'watchLocation': _watchLocation.trim(),
        'tags': _tags.where((t) => t.trim().isNotEmpty).toList(),
        if (_isWatching) ...{
          'progressSeconds': savedProgressSeconds,
          if (totalRuntimeSeconds != null) 'totalRuntimeSeconds': totalRuntimeSeconds,
          'watchedAt': (_hasStartedDate && _startedAt != null)
              ? (_hasStartedTime
                  ? _startedAt!.toUtc().toIso8601String()
                  : DateFormat('yyyy-MM-dd', 'en_US').format(_startedAt!))
              : null,
          if (!_hasStartedDate || _startedAt == null) ...{
            'unspecifiedDate': true,
            'unspecifiedStartDate': true,
            'startedAt': null,
          } else ...{
            'startedAt': _hasStartedTime
                ? _startedAt!.toUtc().toIso8601String()
                : DateFormat('yyyy-MM-dd', 'en_US').format(_startedAt!),
            'unspecifiedStartDate': false,
          },
        } else ...{
          'watchedAt': _hasWatchedDate
              ? (_hasWatchedTime
                  ? _watchedDate.toUtc().toIso8601String()
                  : DateFormat('yyyy-MM-dd', 'en_US').format(_watchedDate))
              : null,
          if (!_hasWatchedDate) 'unspecifiedDate': true,
          if (_hasWatchedDate)
            'completedAt': _hasWatchedTime
                ? _watchedDate.toUtc().toIso8601String()
                : DateFormat('yyyy-MM-dd', 'en_US').format(_watchedDate),
          if (_hasStartedDate && _startedAt != null)
            'startedAt': _hasStartedTime
                ? _startedAt!.toUtc().toIso8601String()
                : DateFormat('yyyy-MM-dd', 'en_US').format(_startedAt!)
          else ...{
            'startedAt': null,
            'unspecifiedStartDate': true,
          },
        },
        if (_suggestedByUserId != null && _suggestedByUserId!.trim().isNotEmpty)
          'suggestedByUserId': _suggestedByUserId!.trim(),
        if (_selectedWatchBuddies.isNotEmpty)
          'watchBuddyIds': _selectedWatchBuddies.map((u) => u.id).toList(),
        if (poster != null && poster.isNotEmpty) 'posterPath': poster,
        if (backdrop != null && backdrop.isNotEmpty) 'backdropPath': backdrop,
      };

      bool isPendingSync = false;
      bool syncedOfflineQueue = true;
      if (widget.syncQueueId != null) {
        syncedOfflineQueue = await ref
            .read(offlineSyncManagerProvider.notifier)
            .updateAndSyncAction(
              widget.syncQueueId!,
              widget.editEntry?.id ?? '',
              data,
              onEntrySynced: (syncedEntry, _) {
                ref.read(entriesProvider(true).notifier).updateEntry(syncedEntry);
                ref.read(entriesProvider(false).notifier).updateEntry(syncedEntry);
                if (syncedEntry.postToFeed) {
                  ref.read(feedProvider.notifier).prependEntry(syncedEntry);
                }
              },
            );
        isPendingSync = !syncedOfflineQueue;
        ref.read(entriesProvider(true).notifier).refresh();
        ref.read(entriesProvider(false).notifier).refresh();
        ref.read(continueWatchingProvider.notifier).refresh();
      } else if (isEditing) {
        final updated = await ref.read(entriesRepositoryProvider).updateEntry(widget.editEntry!.id, data);
        isPendingSync = updated.isPendingSync;
        ref.read(entriesProvider(true).notifier).updateEntry(updated);
        ref.read(entriesProvider(false).notifier).updateEntry(updated);
        ref.read(entriesProvider(true).notifier).refresh();
        ref.read(entriesProvider(false).notifier).refresh();
        ref.read(continueWatchingProvider.notifier).refresh();
        if (updated.postToFeed) {
          ref.read(feedProvider.notifier).updateEntry(updated);
        } else {
          ref.read(feedProvider.notifier).removeEntry(updated.id);
        }
      } else {
        final entry = await ref.read(entriesRepositoryProvider).createEntry(data);
        isPendingSync = entry.isPendingSync;
        ref.read(entriesProvider(true).notifier).addEntry(entry);
        ref.read(entriesProvider(false).notifier).addEntry(entry);
        ref.read(entriesProvider(true).notifier).refresh();
        ref.read(entriesProvider(false).notifier).refresh();
        ref.read(continueWatchingProvider.notifier).refresh();
        if (entry.postToFeed) {
          ref.read(feedProvider.notifier).prependEntry(entry);
        }
      }
      ref.read(offlineSyncManagerProvider.notifier).refreshPendingCount();

      final currentUserId = ref.read(authStateProvider).value?.user?.id;
      if (currentUserId != null && currentUserId.isNotEmpty) {
        HoneyBadgeService.awardBadgeLocally(currentUserId, 'pioneer');
        if (_isRewatch) {
          HoneyBadgeService.awardBadgeLocally(currentUserId, 'rewatcher');
        }
        if (_suggestedByUserId != null && _suggestedByUserId!.trim().isNotEmpty) {
          HoneyBadgeService.awardBadgeLocally(currentUserId, 'suggestion_starter');
        }
      }

      if (mounted) {
        final savedTitle = title;
        final savedRating = _rating;
        final savedReview = _reviewController.text;
        final savedTmdbId = _tmdbId > 0 ? _tmdbId : (_selectedMedia?.id ?? widget.prefillTmdbId);
        final savedMediaType = (_type == 'TV_SHOW' || _type == 'tv') ? 'tv' : 'movie';
        final wasCompleted = !_isWatching;
        final savedPoster = _selectedMedia?.posterPath ??
            _mediaDetails?['poster_path'] as String? ??
            widget.editEntry?.posterPath;
        final savedBackdrop = _mediaDetails?['backdrop_path'] as String? ??
            widget.editEntry?.backdropPath;
        final relDate = _selectedMedia?.releaseDate;
        final savedYear = (relDate != null && relDate.length >= 4)
            ? relDate.substring(0, 4)
            : null;
        final currentUser = ref.read(authStateProvider).value?.user;

        widget.onSuccess?.call();
        Navigator.of(context).pop();
        final targetContext = rootNavigatorKey.currentContext;
        if (targetContext == null || !targetContext.mounted) return;
        if (widget.syncQueueId != null) {
          if (syncedOfflineQueue) {
            WHAlert.showSuccess(targetContext, 'Entry updated and synced to your Hive!');
          } else {
            WHAlert.showInfo(
              targetContext,
              'Updated locally in Offline Storage. Tap Retry when you are ready to sync.',
            );
          }
        } else if (isPendingSync) {
          WHAlert.showInfo(
            targetContext,
            'Saved to Offline & Local Storage. You can review or edit it anytime from Profile.',
          );
        } else {
          PostLogSuccessDialog.show(
            targetContext,
            title: savedTitle,
            tmdbId: savedTmdbId,
            mediaType: savedMediaType,
            posterPath: savedPoster,
            backdropPath: savedBackdrop,
            releaseYear: savedYear,
            rating: wasCompleted ? savedRating : null,
            review: wasCompleted ? savedReview : null,
            isWatching: !wasCompleted,
            isEditing: isEditing,
            userDisplayName: currentUser?.displayName ?? currentUser?.username,
            username: currentUser?.username,
            userAvatarUrl: currentUser?.profilePictureUrl,
            watchBuddies: _selectedWatchBuddies.map((u) => u.displayName ?? u.username).toList(),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        WHAlert.showError(
          context,
          AppErrorHandler.toUserFriendlyMessage(
            e,
            defaultMessage: 'Could not save entry. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final posterPath = _selectedMedia?.posterPath ??
        _mediaDetails?['poster_path'] as String? ??
        widget.prefillPosterPath ??
        widget.editEntry?.posterPath;
    final displayTitle = _titleController.text.trim().isNotEmpty
        ? _titleController.text.trim()
        : (_selectedMedia?.title ??
            (_mediaDetails?['title'] ??
                    _mediaDetails?['name'] ??
                    _mediaDetails?['original_title'] ??
                    _mediaDetails?['original_name'])
                ?.toString()
                .trim() ??
            widget.prefillTitle ??
            'Selected Title');
    final releaseYear = _selectedMedia?.year ?? (_mediaDetails?['release_date'] as String? ?? _mediaDetails?['first_air_date'] as String?)?.split('-').first ?? '';
    final runtime = _mediaDetails?['runtime'] != null ? '${_mediaDetails!['runtime']} min' : _mediaDetails?['number_of_seasons'] != null ? '${_mediaDetails!['number_of_seasons']} Season${_mediaDetails!['number_of_seasons'] > 1 ? 's' : ''}' : '';
    final voteAverage = _selectedMedia?.voteAverage ?? (_mediaDetails?['vote_average'] as num?)?.toDouble();
    final overview = _selectedMedia?.overview ?? _mediaDetails?['overview'] as String?;
    final hasSelectedMedia = _tmdbId > 0 ||
        _selectedMedia != null ||
        (isEditing && !_clearedMediaForReSelection);

    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final screenHeight = MediaQuery.of(context).size.height;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        bottom: false,
        minimum: const EdgeInsets.only(top: 8),
        child: WHModalLoadingOverlay(
          isLoading: _isLoading,
          message: isEditing
              ? (widget.editEntry?.isWatching == true && !_isWatching
                  ? 'Completing your watch...'
                  : 'Updating your entry...')
              : (_isWatching ? 'Saving to Currently Watching...' : 'Logging your watch...'),
          child: Container(
            constraints: BoxConstraints(
              maxHeight: screenHeight * 0.92,
            ),
            decoration: const BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  margin: const EdgeInsets.only(top: 8, bottom: 4),
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.textMuted.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 8, 16, 12),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: AppColors.border, width: 0.8)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
                      child: const Icon(Icons.hive_rounded, color: AppColors.primary, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isEditing
                                ? (widget.editEntry?.isWatching == true && !_isWatching
                                    ? 'Complete Watch'
                                    : 'Edit Watch Entry')
                                : (_isWatching ? 'Track Currently Watching' : 'Log a Watch'),
                            style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                          const SizedBox(height: 2),
                          const Text('Rate, review, and log your thoughts', style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted)),
                        ],
                      ),
                    ),
                    Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: () => Navigator.of(context).pop(),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.surfaceElevated,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.border, width: 0.8),
                          ),
                          child: const Icon(Icons.close_rounded, color: AppColors.textPrimary, size: 18),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Interactive Navigation Strip across form sections
              _buildQuickNavStrip(),
              if (!ref.watch(connectivityServiceProvider).isOnline)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.5)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.wifi_off_rounded, size: 16, color: Color(0xFFB45309)),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Offline Mode: You can still log or edit entries. Changes will be saved locally and synced when back online.',
                          style: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF92400E),
                            height: 1.3,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Flexible(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    if (_isWatching) {
                                      if (_startedAt == null && widget.editEntry?.isWatching == true) {
                                        _startedAt = widget.editEntry!.startedAt?.toLocal() ??
                                            (widget.editEntry!.hasExactWatchDate
                                                ? widget.editEntry!.watchedAt.toLocal()
                                                : null);
                                      }
                                      _watchedDate = DateTime.now();
                                      _hasWatchedDate = true;
                                      _hasWatchedTime = true;
                                    }
                                    _isWatching = false;
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(color: !_isWatching ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                                  child: Center(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.check_circle_rounded, size: 16, color: !_isWatching ? Colors.black : AppColors.textMuted), const SizedBox(width: 6), Text('Completed Watch', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w800, color: !_isWatching ? Colors.black : AppColors.textMuted))])),
                                ),
                              ),
                            ),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  setState(() {
                                    _isWatching = true;
                                    if (_startedAt == null) {
                                      _startedAt = DateTime.now();
                                      _hasStartedDate = true;
                                      _hasStartedTime = true;
                                    }
                                  });
                                },
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  padding: const EdgeInsets.symmetric(vertical: 10),
                                  decoration: BoxDecoration(color: _isWatching ? AppColors.primary : Colors.transparent, borderRadius: BorderRadius.circular(12)),
                                  child: Center(child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [Icon(Icons.visibility_rounded, size: 16, color: _isWatching ? Colors.black : AppColors.textMuted), const SizedBox(width: 6), Text('Currently Watching', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w800, color: _isWatching ? Colors.black : AppColors.textMuted))])),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      KeyedSubtree(
                        key: _mediaKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (hasSelectedMedia) ...[
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [AppColors.surfaceElevated, AppColors.surfaceElevated.withValues(alpha: 0.8)]),
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.primary.withValues(alpha: 0.35), width: 1.2),
                                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 12, offset: const Offset(0, 4))],
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(12),
                                      child: posterPath != null && posterPath.isNotEmpty
                                          ? CachedNetworkImage(imageUrl: ApiEndpoints.tmdbPoster(posterPath), width: 68, height: 100, fit: BoxFit.cover, placeholder: (_, __) => Container(width: 68, height: 100, color: AppColors.surfaceHighest, child: const Center(child: Icon(Icons.movie_rounded, color: AppColors.textMuted))), errorWidget: (_, __, ___) => Container(width: 68, height: 100, color: AppColors.surfaceHighest, child: const Center(child: Icon(Icons.broken_image_rounded, color: AppColors.textMuted))))
                                          : Container(width: 68, height: 100, decoration: BoxDecoration(color: AppColors.surfaceHighest, borderRadius: BorderRadius.circular(12)), child: const Center(child: Icon(Icons.movie_creation_outlined, color: AppColors.primary, size: 28))),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            crossAxisAlignment: WrapCrossAlignment.center,
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              Container(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3), decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.primary.withValues(alpha: 0.3))), child: Text(_type == 'TV_SHOW' || _type == 'tv' ? '📺 TV SERIES' : '🎬 MOVIE', style: const TextStyle(fontFamily: 'Inter', fontSize: 9, fontWeight: FontWeight.w900, color: AppColors.textPrimary, letterSpacing: 0.5))),
                                              if (releaseYear.isNotEmpty) Text(releaseYear, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMuted)),
                                              if (runtime.isNotEmpty) ...[const Text('•', style: TextStyle(color: AppColors.textMuted, fontSize: 12)), Text(runtime, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500))],
                                            ],
                                          ),
                                          const SizedBox(height: 6),
                                          Text(displayTitle, style: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary, height: 1.2), maxLines: 2, overflow: TextOverflow.ellipsis),
                                          if (_type == 'TV_SHOW' || _type == 'tv') ...[
                                            const SizedBox(height: 6),
                                            SingleChildScrollView(
                                              scrollDirection: Axis.horizontal,
                                              child: Row(
                                                children: [
                                                  Text(
                                                    'SEASONS',
                                                    style: TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontSize: 10,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: 0.5,
                                                      color: AppColors.textPrimary.withValues(alpha: 0.7),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  if (_availableSeasons.isNotEmpty) ...[
                                                    GestureDetector(
                                                      onTap: () {
                                                        HapticFeedback.selectionClick();
                                                        setState(() {
                                                          if (_selectedSeasons.length == _availableSeasons.length) {
                                                            _selectedSeasons.clear();
                                                          } else {
                                                            _selectedSeasons = _availableSeasons.toSet();
                                                          }
                                                          if (_tmdbId > 0) {
                                                            _checkPreviousWatch(_tmdbId, seasons: _selectedSeasons.toList()..sort());
                                                          }
                                                        });
                                                      },
                                                      child: Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3.5),
                                                        decoration: BoxDecoration(
                                                          color: _selectedSeasons.length == _availableSeasons.length
                                                              ? AppColors.primary
                                                              : AppColors.surface,
                                                          borderRadius: BorderRadius.circular(6),
                                                          border: Border.all(
                                                            color: _selectedSeasons.length == _availableSeasons.length
                                                                ? AppColors.primaryDark
                                                                : AppColors.border,
                                                          ),
                                                        ),
                                                        child: Text(
                                                          _selectedSeasons.length == _availableSeasons.length ? 'Clear' : 'All',
                                                          style: TextStyle(
                                                            fontFamily: 'Inter',
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w800,
                                                            color: _selectedSeasons.length == _availableSeasons.length
                                                                ? Colors.black
                                                                : AppColors.textSecondary,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                  ],
                                                  ..._availableSeasons.map((s) {
                                                    final isSelected = _selectedSeasons.contains(s);
                                                    return Padding(
                                                      padding: const EdgeInsets.only(right: 5),
                                                      child: GestureDetector(
                                                        onTap: () {
                                                          HapticFeedback.selectionClick();
                                                          setState(() {
                                                            if (_selectedSeasons.contains(s)) {
                                                              _selectedSeasons.remove(s);
                                                            } else {
                                                              _selectedSeasons.add(s);
                                                            }
                                                            if (_tmdbId > 0) {
                                                              _checkPreviousWatch(_tmdbId, seasons: _selectedSeasons.toList()..sort());
                                                            }
                                                          });
                                                        },
                                                        child: Container(
                                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                                          decoration: BoxDecoration(
                                                            color: isSelected ? AppColors.primary : AppColors.surface,
                                                            borderRadius: BorderRadius.circular(6),
                                                            border: Border.all(
                                                              color: isSelected ? AppColors.primaryDark : AppColors.border,
                                                              width: isSelected ? 1.5 : 1.0,
                                                            ),
                                                          ),
                                                          child: Row(
                                                            mainAxisSize: MainAxisSize.min,
                                                            children: [
                                                              if (isSelected) ...[
                                                                const Icon(Icons.check_rounded, size: 11, color: Colors.black),
                                                                const SizedBox(width: 3),
                                                              ],
                                                              Text(
                                                                'S$s',
                                                                style: TextStyle(
                                                                  fontFamily: 'Inter',
                                                                  fontSize: 10,
                                                                  fontWeight: isSelected ? FontWeight.w900 : FontWeight.w700,
                                                                  color: isSelected ? Colors.black : AppColors.textSecondary,
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  }),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(height: 3),
                                            Text(
                                              _selectedSeasons.isEmpty
                                                  ? 'Entire series (No season selected)'
                                                  : 'Selected: ${_selectedSeasons.length} season${_selectedSeasons.length > 1 ? 's' : ''} (S${(_selectedSeasons.toList()..sort()).join(', S')})',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w600,
                                                color: _selectedSeasons.isEmpty ? AppColors.textMuted : AppColors.primaryDark,
                                              ),
                                            ),
                                          ],
                                          if (voteAverage != null && voteAverage > 0) ...[
                                            const SizedBox(height: 4),
                                            Row(children: [const Icon(Icons.star_rounded, size: 14, color: AppColors.primary), const SizedBox(width: 4), Text(voteAverage.toStringAsFixed(1), style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textPrimary)), const Text(' TMDB Score', style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted))]),
                                          ],
                                          if (overview != null && overview.isNotEmpty) ...[const SizedBox(height: 6), Text(overview, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted, height: 1.3))],
                                        ],
                                      ),
                                    ),
                                    if (_canChangeMedia) IconButton(icon: const Icon(Icons.close_rounded, color: AppColors.error, size: 20), onPressed: () => setState(() { _clearedMediaForReSelection = true; _tmdbId = 0; _selectedMedia = null; _mediaDetails = null; _selectedSeasons.clear(); _titleController.clear(); _searchController.clear(); _hasWatchedBefore = false; _previousEntry = null; })),
                                  ],
                                ),
                              ),
                            ] else ...[
                              const _SectionHeader(title: 'What did you watch?', subtitle: 'Search across millions of movies and TV shows from TMDB'),
                              const SizedBox(height: 8),
                              Container(
                                decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                                child: TextField(
                                  controller: _searchController,
                                  focusNode: _searchFocusNode,
                                  textInputAction: TextInputAction.search,
                                  style: const TextStyle(fontFamily: 'Inter', fontSize: 14, color: AppColors.textPrimary),
                                  onTap: () {
                                    if (_searchResults.isNotEmpty && !_showMediaPicker) {
                                      setState(() => _showMediaPicker = true);
                                    }
                                  },
                                  onChanged: (val) {
                                    _mediaDebounce?.cancel();
                                    if (val.trim().length < 2) {
                                      _mediaSearchRequestId++;
                                      setState(() {
                                        _searchResults.clear();
                                        _showMediaPicker = false;
                                        _isSearching = false;
                                      });
                                      return;
                                    }
                                    setState(() {});
                                    _mediaDebounce = Timer(const Duration(milliseconds: 300), () => _searchMedia(val));
                                  },
                                  onSubmitted: (val) {
                                    _mediaDebounce?.cancel();
                                    _searchMedia(val);
                                  },
                                  decoration: InputDecoration(
                                    hintText: 'Search title (e.g. Inception, Dune, Succession)…',
                                    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 13),
                                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary, size: 20),
                                    suffixIcon: _isSearching
                                        ? const Padding(padding: EdgeInsets.all(12), child: WHBeeSpinner(size: 16))
                                        : _searchController.text.isNotEmpty
                                            ? IconButton(
                                                icon: const Icon(Icons.clear_rounded, size: 18, color: AppColors.textMuted),
                                                onPressed: () {
                                                  _mediaDebounce?.cancel();
                                                  _mediaSearchRequestId++;
                                                  setState(() {
                                                    _searchController.clear();
                                                    _searchResults.clear();
                                                    _showMediaPicker = false;
                                                    _isSearching = false;
                                                  });
                                                },
                                              )
                                            : null,
                                    border: InputBorder.none,
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                                  ),
                                ),
                              ),
                              if (_isSearching) ...[
                                const SizedBox(height: 8),
                                const WHSkeletonMediaSearchList(count: 3),
                              ] else if (_showMediaPicker && _searchResults.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                WHDropdownCard(
                                  headerLabel: 'Search Results',
                                  borderRadius: 18,
                                  maxHeight: 320,
                                  onClose: () {
                                    setState(() => _showMediaPicker = false);
                                    _searchFocusNode.unfocus();
                                  },
                                  child: SingleChildScrollView(
                                    child: Column(
                                      children: _searchResults.map((media) => _SearchResultTile(
                                        media: media,
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          setState(() {
                                            _clearedMediaForReSelection = false;
                                            _selectedMedia = media;
                                            _tmdbId = media.id;
                                            _titleController.text = media.title;
                                            _type = media.mediaType == 'movie' ? 'MOVIE' : 'TV_SHOW';
                                            _selectedSeasons.clear();
                                            _searchResults.clear();
                                            _showMediaPicker = false;
                                          });
                                          _searchFocusNode.unfocus();
                                          _loadMediaDetails(media.id, _type);
                                          _checkPreviousWatch(media.id, seasons: _selectedSeasons.isNotEmpty ? (_selectedSeasons.toList()..sort()) : null);
                                          _checkSuggestionsForTmdbId(media.id);
                                          _scrollToKey(_mediaKey, alignment: 0.02);
                                        },
                                      )).toList(),
                                    ),
                                  ),
                                ),
                              ] else if (_showMediaPicker && _searchResults.isEmpty && _searchController.text.trim().length >= 2) ...[
                                const SizedBox(height: 8),
                                InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    final custom = _searchController.text.trim();
                                    setState(() {
                                      _clearedMediaForReSelection = false;
                                      _titleController.text = custom;
                                      _tmdbId = 0;
                                      _selectedMedia = MediaResult(
                                        id: 0,
                                        title: custom,
                                        mediaType: _type.toLowerCase().contains('tv') ? 'tv' : 'movie',
                                      );
                                      _searchResults.clear();
                                    });
                                    _searchFocusNode.unfocus();
                                    _scrollToKey(_mediaKey, alignment: 0.02);
                                  },
                                  borderRadius: BorderRadius.circular(16),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                    decoration: BoxDecoration(
                                      color: AppColors.surfaceElevated,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(8),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(alpha: 0.15),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(Icons.add_rounded, color: AppColors.primary, size: 20),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                'Use "${_searchController.text.trim()}"',
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  color: AppColors.textPrimary,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              const Text(
                                                'Log with custom title (ideal for offline or rare titles)',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  color: AppColors.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _scoreKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Expanded(
                                  child: _SectionHeader(title: 'Cinematic Score', subtitle: 'Slide timeline to score with 0.1 precision (0.0 to 10.0)'),
                                ),
                                if (_rating > 0)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                                    child: Text('⭐ ${_rating.toStringAsFixed(1)} / 10', style: const TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.primary)),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            WHRatingPicker(rating: _rating, onRatingChanged: (val) => setState(() => _rating = val)),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _dateKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!_isWatching) ...[
                              // ── 1. STARTED WATCHING SECTION ──
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: _SectionHeader(
                                      title: 'Started Watching',
                                      subtitle: _hasStartedDate && _startedAt != null
                                          ? 'Started screening on ${DateFormat('MMM dd, yyyy').format(_startedAt!)}'
                                          : 'Start date unknown (omitted)',
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton.icon(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            if (_hasStartedDate) {
                                              _hasStartedDate = false;
                                              _startedAt = null;
                                            } else {
                                              _hasStartedDate = true;
                                              _startedAt = _hasWatchedDate ? _watchedDate : DateTime.now();
                                              _hasStartedTime = true;
                                            }
                                          });
                                        },
                                        icon: Icon(
                                          _hasStartedDate ? Icons.help_outline_rounded : Icons.calendar_today_rounded,
                                          size: 14,
                                          color: AppColors.primary,
                                        ),
                                        label: Text(
                                          _hasStartedDate ? "Don't know start" : "Set date",
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        ),
                                      ),
                                      if (_hasStartedDate)
                                        TextButton.icon(
                                          onPressed: () {
                                            HapticFeedback.lightImpact();
                                            setState(() {
                                              _hasStartedDate = true;
                                              _hasStartedTime = true;
                                              _startedAt = DateTime.now();
                                            });
                                          },
                                          icon: const Icon(Icons.history_rounded, size: 14, color: AppColors.primary),
                                          label: const Text(
                                            'Now',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (!_hasStartedDate || _startedAt == null) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.help_outline_rounded, size: 20, color: AppColors.textMuted),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              "Don't know when I started watching",
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Start date omitted · You can add or edit it anytime',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            _hasStartedDate = true;
                                            _startedAt = _hasWatchedDate ? _watchedDate : DateTime.now();
                                            _hasStartedTime = true;
                                          });
                                        },
                                        style: TextButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                        child: const Text(
                                          'Set Date',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickStartedDate,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Started Date',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      DateFormat('MMM dd, yyyy').format(_startedAt!),
                                                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickStartedTime,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.access_time_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Started Time',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _hasStartedTime
                                                          ? DateFormat('h:mm a').format(_startedAt!)
                                                          : 'No specific time',
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 13,
                                                        fontWeight: _hasStartedTime ? FontWeight.bold : FontWeight.w500,
                                                        color: _hasStartedTime ? AppColors.textPrimary : AppColors.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (_hasStartedTime)
                                                GestureDetector(
                                                  onTap: () {
                                                    HapticFeedback.selectionClick();
                                                    setState(() => _hasStartedTime = false);
                                                  },
                                                  child: const Padding(
                                                    padding: EdgeInsets.only(left: 4),
                                                    child: Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 18),

                              // ── 2. COMPLETED WATCHING SECTION ──
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: _SectionHeader(
                                      title: 'Completed Watching',
                                      subtitle: _hasWatchedDate ? 'Date and time of your screening' : 'No screening date recorded',
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton.icon(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            _hasWatchedDate = !_hasWatchedDate;
                                            if (_hasWatchedDate && _watchedDate.isAfter(DateTime.now())) {
                                              _watchedDate = DateTime.now();
                                            }
                                          });
                                        },
                                        icon: Icon(
                                          _hasWatchedDate ? Icons.history_toggle_off_rounded : Icons.event_available_rounded,
                                          size: 14,
                                          color: AppColors.primary,
                                        ),
                                        label: Text(
                                          _hasWatchedDate ? "Past Watch" : "Set date",
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        ),
                                      ),
                                      if (_hasWatchedDate)
                                        TextButton.icon(
                                          onPressed: () {
                                            HapticFeedback.lightImpact();
                                            setState(() {
                                              _hasWatchedDate = true;
                                              _hasWatchedTime = true;
                                              _watchedDate = DateTime.now();
                                            });
                                          },
                                          icon: const Icon(Icons.history_rounded, size: 14, color: AppColors.primary),
                                          label: const Text(
                                            'Now',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (!_hasWatchedDate) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.history_toggle_off_rounded, size: 20, color: AppColors.textMuted),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'No specific watch date recorded',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Logged as a past viewing in your hive',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            _hasWatchedDate = true;
                                            _watchedDate = DateTime.now();
                                          });
                                        },
                                        style: TextButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                        child: const Text(
                                          'Set Date',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickDate,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Watched Date',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      DateFormat('MMM dd, yyyy').format(_watchedDate),
                                                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickTime,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.access_time_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Watched Time',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _hasWatchedTime
                                                          ? DateFormat('h:mm a').format(_watchedDate)
                                                          : 'No specific time',
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 13,
                                                        fontWeight: _hasWatchedTime ? FontWeight.bold : FontWeight.w500,
                                                        color: _hasWatchedTime ? AppColors.textPrimary : AppColors.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (_hasWatchedTime)
                                                GestureDetector(
                                                  onTap: () {
                                                    HapticFeedback.selectionClick();
                                                    setState(() => _hasWatchedTime = false);
                                                  },
                                                  child: const Padding(
                                                    padding: EdgeInsets.only(left: 4),
                                                    child: Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ] else ...[
                              // ── 3. CURRENTLY WATCHING SECTION ──
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: _SectionHeader(
                                      title: 'Started Watching',
                                      subtitle: _hasStartedDate && _startedAt != null
                                          ? 'Started screening on ${DateFormat('MMM dd, yyyy').format(_startedAt!)}'
                                          : 'Start date unknown (omitted)',
                                    ),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      TextButton.icon(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            if (_hasStartedDate) {
                                              _hasStartedDate = false;
                                              _startedAt = null;
                                            } else {
                                              _hasStartedDate = true;
                                              _startedAt = DateTime.now();
                                              _hasStartedTime = true;
                                            }
                                          });
                                        },
                                        icon: Icon(
                                          _hasStartedDate ? Icons.help_outline_rounded : Icons.calendar_today_rounded,
                                          size: 14,
                                          color: AppColors.primary,
                                        ),
                                        label: Text(
                                          _hasStartedDate ? "Don't know start" : "Set date",
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          visualDensity: VisualDensity.compact,
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                        ),
                                      ),
                                      if (_hasStartedDate)
                                        TextButton.icon(
                                          onPressed: () {
                                            HapticFeedback.lightImpact();
                                            setState(() {
                                              _hasStartedDate = true;
                                              _hasStartedTime = true;
                                              _startedAt = DateTime.now();
                                            });
                                          },
                                          icon: const Icon(Icons.history_rounded, size: 14, color: AppColors.primary),
                                          label: const Text(
                                            'Now',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.primary,
                                            ),
                                          ),
                                          style: TextButton.styleFrom(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              if (!_hasStartedDate || _startedAt == null) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceElevated,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: AppColors.border),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.help_outline_rounded, size: 20, color: AppColors.textMuted),
                                      const SizedBox(width: 10),
                                      const Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              "Don't know when I started watching",
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            SizedBox(height: 2),
                                            Text(
                                              'Tracking progress without an exact start date · Edit anytime',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      TextButton(
                                        onPressed: () {
                                          HapticFeedback.lightImpact();
                                          setState(() {
                                            _hasStartedDate = true;
                                            _startedAt = DateTime.now();
                                            _hasStartedTime = true;
                                          });
                                        },
                                        style: TextButton.styleFrom(
                                          backgroundColor: AppColors.primary,
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        ),
                                        child: const Text(
                                          'Set Date',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ] else ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickStartedDate,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Started Date',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      DateFormat('MMM dd, yyyy').format(_startedAt!),
                                                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: _pickStartedTime,
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                          decoration: BoxDecoration(
                                            color: AppColors.surfaceElevated,
                                            borderRadius: BorderRadius.circular(14),
                                            border: Border.all(color: AppColors.border),
                                          ),
                                          child: Row(
                                            children: [
                                              const Icon(Icons.access_time_rounded, size: 16, color: AppColors.primary),
                                              const SizedBox(width: 8),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Started Time',
                                                      style: TextStyle(fontFamily: 'Inter', fontSize: 10, color: AppColors.textMuted),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      _hasStartedTime
                                                          ? DateFormat('h:mm a').format(_startedAt!)
                                                          : 'No specific time',
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 13,
                                                        fontWeight: _hasStartedTime ? FontWeight.bold : FontWeight.w500,
                                                        color: _hasStartedTime ? AppColors.textPrimary : AppColors.textMuted,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (_hasStartedTime)
                                                GestureDetector(
                                                  onTap: () {
                                                    HapticFeedback.selectionClick();
                                                    setState(() => _hasStartedTime = false);
                                                  },
                                                  child: const Padding(
                                                    padding: EdgeInsets.only(left: 4),
                                                    child: Icon(Icons.close_rounded, size: 15, color: AppColors.textMuted),
                                                  ),
                                                ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              const SizedBox(height: 10),
                              _buildInlinePlaybackProgressCard(),
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF22C55E).withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: const Color(0xFF22C55E).withValues(alpha: 0.2)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFF16A34A)),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Added to your Currently Watching queue. Rating and review are optional while watching — you can complete them anytime!',
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: Color(0xFF14532D),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            if (_hasWatchedBefore) ...[
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppColors.primary.withValues(alpha: 0.35),
                                    width: 1.2,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(6),
                                          decoration: BoxDecoration(
                                            color: AppColors.primary.withValues(alpha: 0.2),
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: const Icon(
                                            Icons.history_rounded,
                                            size: 20,
                                            color: Color(0xFF2D2926),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  const Expanded(
                                                    child: Text(
                                                      'You already watched this title!',
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 12,
                                                        fontWeight: FontWeight.w800,
                                                        color: AppColors.textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primary.withValues(alpha: 0.25),
                                                      borderRadius: BorderRadius.circular(8),
                                                    ),
                                                    child: const Text(
                                                      'REWATCH REQUIRED',
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.w900,
                                                        color: Color(0xFF2D2926),
                                                        letterSpacing: 0.5,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              const SizedBox(height: 4),
                                              const Text(
                                                'Rewatch is enabled by default to record this viewing, creating another entry in your Hive history.',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: AppColors.textSecondary,
                                                  height: 1.3,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    if (_previousEntry != null) ...[
                                      const SizedBox(height: 10),
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(
                                            color: AppColors.border,
                                            width: 0.8,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                              children: [
                                                Row(
                                                  children: [
                                                    const Icon(Icons.event_available_rounded, size: 14, color: AppColors.textMuted),
                                                    const SizedBox(width: 5),
                                                    Text(
                                                      'Watched ${DateFormat('MMM d, yyyy').format(_previousEntry!.watchedAt)}',
                                                      style: const TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 11,
                                                        fontWeight: FontWeight.w600,
                                                        color: AppColors.textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                if (_previousEntry!.rating != null && _previousEntry!.rating! > 0)
                                                  Container(
                                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                                    decoration: BoxDecoration(
                                                      color: AppColors.primary.withValues(alpha: 0.15),
                                                      borderRadius: BorderRadius.circular(6),
                                                    ),
                                                    child: Row(
                                                      mainAxisSize: MainAxisSize.min,
                                                      children: [
                                                        const Icon(Icons.star_rounded, size: 12, color: AppColors.primary),
                                                        const SizedBox(width: 3),
                                                        Text(
                                                          '${_previousEntry!.rating!.toStringAsFixed(1)}/10',
                                                          style: const TextStyle(
                                                            fontFamily: 'Inter',
                                                            fontSize: 10,
                                                            fontWeight: FontWeight.w800,
                                                            color: Color(0xFF2D2926),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                              ],
                                            ),
                                            if (_previousEntry!.watchLocation != null && _previousEntry!.watchLocation!.trim().isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Row(
                                                children: [
                                                  const Icon(Icons.location_on_outlined, size: 13, color: AppColors.primary),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    'Watched at ${_previousEntry!.watchLocation}',
                                                    style: const TextStyle(
                                                      fontFamily: 'Inter',
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.w600,
                                                      color: AppColors.textPrimary,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                            if (_previousEntry!.review != null && _previousEntry!.review!.trim().isNotEmpty) ...[
                                              const SizedBox(height: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                                decoration: const BoxDecoration(
                                                  border: Border(left: BorderSide(color: AppColors.primary, width: 2)),
                                                ),
                                                child: Text(
                                                  '"${_previousEntry!.review!.trim()}"',
                                                  style: const TextStyle(
                                                    fontFamily: 'Inter',
                                                    fontSize: 11,
                                                    fontStyle: FontStyle.italic,
                                                    color: AppColors.textSecondary,
                                                  ),
                                                  maxLines: 3,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                            ],
                            GestureDetector(
                              onTap: () {
                                if (_hasWatchedBefore && !_isWatching && _isRewatch) {
                                  HapticFeedback.mediumImpact();
                                  WHAlert.showWarning(context, 'You already watched this title. Rewatch must be enabled to log a duplicate entry.');
                                  return;
                                }
                                HapticFeedback.lightImpact();
                                setState(() => _isRewatch = !_isRewatch);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: _isRewatch ? AppColors.primary.withValues(alpha: 0.12) : AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _isRewatch ? AppColors.primary : AppColors.border,
                                    width: _isRewatch ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.repeat_rounded, size: 18, color: _isRewatch ? const Color(0xFF2D2926) : AppColors.textMuted),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _hasWatchedBefore ? 'Rewatch Required for Duplicate' : 'Rewatch Status',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: _hasWatchedBefore ? const Color(0xFF2D2926) : AppColors.textMuted,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _isRewatch ? 'Rewatch' : 'First-Time Watch',
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: _isRewatch,
                                      activeThumbColor: AppColors.primary,
                                      activeTrackColor: AppColors.primary.withValues(alpha: 0.35),
                                      onChanged: (val) {
                                        if (_hasWatchedBefore && !_isWatching && !val) {
                                          HapticFeedback.mediumImpact();
                                          WHAlert.showWarning(context, 'You already watched this title. Rewatch must be enabled to log a duplicate entry.');
                                          return;
                                        }
                                        HapticFeedback.lightImpact();
                                        setState(() => _isRewatch = val);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                setState(() => _postToFeed = !_postToFeed);
                              },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: _postToFeed ? AppColors.primary.withValues(alpha: 0.12) : AppColors.surfaceElevated,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: _postToFeed ? AppColors.primary : AppColors.border,
                                    width: _postToFeed ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(Icons.rss_feed_rounded, size: 18, color: _postToFeed ? const Color(0xFF2D2926) : AppColors.textMuted),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Feed Visibility',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 10,
                                              fontWeight: FontWeight.w600,
                                              color: AppColors.textMuted,
                                              letterSpacing: 0.4,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _postToFeed ? 'Share to Feed' : 'Keep Private',
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 13,
                                              fontWeight: FontWeight.bold,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Switch.adaptive(
                                      value: _postToFeed,
                                      activeThumbColor: AppColors.primary,
                                      activeTrackColor: AppColors.primary.withValues(alpha: 0.35),
                                      onChanged: (val) {
                                        HapticFeedback.lightImpact();
                                        setState(() => _postToFeed = val);
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _reviewKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionHeader(title: 'Your Thoughts & Review', subtitle: 'What did you think of the story, acting, direction & soundtrack?'),
                            const SizedBox(height: 8),
                            Container(
                              decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(16), border: Border.all(color: AppColors.border)),
                              child: TextField(
                                controller: _reviewController,
                                focusNode: _reviewFocusNode,
                                maxLines: 4,
                                maxLength: 5000,
                                textInputAction: TextInputAction.newline,
                                style: const TextStyle(fontFamily: 'Inter', fontSize: 14, color: AppColors.textPrimary, height: 1.4),
                                decoration: const InputDecoration(hintText: 'Pour your cinematic critique here…', hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 13), border: InputBorder.none, contentPadding: EdgeInsets.all(16), counterText: ''),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _locationKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionHeader(title: 'Where did you watch?', subtitle: 'Select platform or theater venue'),
                            const SizedBox(height: 10),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _locationPresets.map((preset) {
                                  final isSelected = _watchLocation == preset.value ||
                                      preset.altValues.contains(_watchLocation);
                                  return Padding(
                                    padding: const EdgeInsets.only(right: 8),
                                    child: GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        setState(() {
                                          _watchLocation = isSelected ? '' : preset.value;
                                          _locationController.text = _watchLocation;
                                        });
                                      },
                                      child: AnimatedContainer(
                                        duration: const Duration(milliseconds: 180),
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: isSelected
                                              ? preset.color.withValues(alpha: 0.18)
                                              : AppColors.surfaceElevated,
                                          borderRadius: BorderRadius.circular(14),
                                          border: Border.all(
                                            color: isSelected ? preset.color : AppColors.border,
                                            width: isSelected ? 1.5 : 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            PlatformBrandLogo(
                                              platform: preset.value,
                                              size: 18,
                                              isSelected: isSelected,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              preset.label,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 12,
                                                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                                                color: isSelected ? AppColors.textPrimary : AppColors.textSecondary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Container(
                              decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                              child: TextField(
                                controller: _locationController,
                                focusNode: _locationFocusNode,
                                textInputAction: TextInputAction.next,
                                onSubmitted: (_) => _suggestedByFocusNode.requestFocus(),
                                style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary),
                                onChanged: (val) => setState(() => _watchLocation = val),
                                decoration: const InputDecoration(
                                  hintText: 'Or custom venue (e.g. IMAX Laser, Flight, Drive-in)…',
                                  hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                  prefixIcon: Icon(Icons.location_on_outlined, color: AppColors.primary, size: 18),
                                  border: InputBorder.none,
                                  contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _suggestedByKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionHeader(title: 'Recommended by a Friend', subtitle: 'Tag the friend who suggested this title'),
                            const SizedBox(height: 8),
                            if (_suggestedByUserId != null && _suggestedByUserId!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.amber.withValues(alpha: 0.4))),
                                child: Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: AppColors.primary,
                                      backgroundImage: _suggestorAvatar != null && _suggestorAvatar!.isNotEmpty ? NetworkImage(_suggestorAvatar!) : null,
                                      child: _suggestorAvatar == null || _suggestorAvatar!.isEmpty ? Text((_suggestorUsername ?? 'U')[0].toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black)) : null,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(_suggestorDisplayName ?? '@${_suggestorUsername ?? "user"}', style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                                          if (_suggestorUsername != null) Text('@$_suggestorUsername', style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: Color(0xFF2D2926), fontWeight: FontWeight.w600)),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      constraints: const BoxConstraints(),
                                      padding: const EdgeInsets.all(6),
                                      icon: const Icon(Icons.close_rounded, color: Color(0xFF2D2926), size: 20),
                                      onPressed: () {
                                        setState(() {
                                          _suggestedByUserId = null;
                                          _suggestorUsername = null;
                                          _suggestorDisplayName = null;
                                          _suggestorAvatar = null;
                                        });
                                        _scrollToKey(_suggestedByKey, alignment: 0.05);
                                        _suggestedByFocusNode.requestFocus();
                                      },
                                    ),
                                  ],
                                ),
                              )
                            else
                              Column(
                                children: [
                                  Container(
                                    decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                                    child: TextField(
                                      controller: _suggestedByController,
                                      focusNode: _suggestedByFocusNode,
                                      textInputAction: TextInputAction.next,
                                      onSubmitted: (_) => _tagFocusNode.requestFocus(),
                                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary),
                                      onChanged: (val) {
                                        _friendDebounce?.cancel();
                                        _friendDebounce = Timer(const Duration(milliseconds: 250), () => _searchFriends(val));
                                      },
                                      onTap: () {
                                        setState(() => _showFriendPicker = true);
                                        if (_friendResults.isEmpty && !_isSearchingFriends) {
                                          _searchFriends(_suggestedByController.text.trim());
                                        }
                                        _scrollToKey(_suggestedByKey, alignment: 0.05);
                                      },
                                      decoration: InputDecoration(
                                        hintText: 'Search follower username…',
                                        hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                        prefixIcon: const Icon(Icons.person_search_rounded, color: Colors.amber, size: 20),
                                        suffixIcon: _isSearchingFriends
                                            ? const Padding(padding: EdgeInsets.all(12), child: WHBeeSpinner(size: 16))
                                            : _suggestedByController.text.isNotEmpty
                                                ? IconButton(
                                                    icon: const Icon(Icons.clear_rounded, size: 18, color: AppColors.textMuted),
                                                    onPressed: () {
                                                      _suggestedByController.clear();
                                                      _searchFriends('');
                                                    },
                                                  )
                                                : IconButton(
                                                    tooltip: _showFriendPicker ? 'Close list' : 'Open list',
                                                    icon: Icon(
                                                      _showFriendPicker ? Icons.keyboard_arrow_up_rounded : Icons.expand_more_rounded,
                                                      size: 20,
                                                      color: AppColors.textMuted,
                                                    ),
                                                    onPressed: () {
                                                      if (_showFriendPicker) {
                                                        setState(() => _showFriendPicker = false);
                                                        _suggestedByFocusNode.unfocus();
                                                      } else {
                                                        setState(() => _showFriendPicker = true);
                                                        if (_friendResults.isEmpty && !_isSearchingFriends) {
                                                          _searchFriends('');
                                                        }
                                                      }
                                                    },
                                                  ),
                                        border: InputBorder.none,
                                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      ),
                                    ),
                                  ),
                                  if (_isSearchingFriends) ...[
                                    const SizedBox(height: 6),
                                    const WHSkeletonUserList(count: 2),
                                  ] else if (_showFriendPicker && _friendResults.isNotEmpty) ...[
                                    const SizedBox(height: 6),
                                    WHDropdownCard(
                                      headerLabel: 'Suggested by',
                                      maxHeight: 220,
                                      onClose: () {
                                        setState(() => _showFriendPicker = false);
                                        _suggestedByFocusNode.unfocus();
                                      },
                                      child: ListView.separated(
                                        shrinkWrap: true,
                                        padding: const EdgeInsets.all(6),
                                        itemCount: _friendResults.length,
                                        separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                                        itemBuilder: (ctx, i) {
                                          final user = _friendResults[i];
                                          return InkWell(
                                            borderRadius: BorderRadius.circular(10),
                                            onTap: () {
                                              HapticFeedback.lightImpact();
                                              setState(() {
                                                _suggestedByUserId = user.id;
                                                _suggestorUsername = user.username;
                                                _suggestorDisplayName = user.displayName;
                                                _suggestorAvatar = user.profilePictureUrl;
                                                _showFriendPicker = false;
                                              });
                                              _suggestedByFocusNode.unfocus();
                                              _scrollToKey(_tagsKey, alignment: 0.1);
                                            },
                                            child: Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                              child: Row(
                                                children: [
                                                  CircleAvatar(radius: 14, backgroundColor: AppColors.primary, backgroundImage: user.profilePictureUrl != null && user.profilePictureUrl!.isNotEmpty ? NetworkImage(user.profilePictureUrl!) : null, child: user.profilePictureUrl == null || user.profilePictureUrl!.isEmpty ? Text((user.displayName ?? user.username)[0].toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black)) : null),
                                                  const SizedBox(width: 10),
                                                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(user.displayName ?? user.username, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary)), Text('@${user.username}', style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted))])),
                                                  const Icon(Icons.add_circle_outline_rounded, color: AppColors.primary, size: 18),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ] else if (_showFriendPicker && !_isSearchingFriends && _friendResults.isEmpty) ...[
                                    const SizedBox(height: 6),
                                    WHDropdownEmptyCard(
                                      icon: Icons.person_off_rounded,
                                      message: _suggestedByController.text.isNotEmpty
                                          ? 'No followers found for "${_suggestedByController.text.trim()}".'
                                          : 'No friends in your hive yet.',
                                      actionLabel: 'Find friends',
                                      onAction: () {
                                        final currentUser = ref.read(authStateProvider).value?.user;
                                        if (currentUser != null) {
                                          AddFriendsSheet.show(context, user: currentUser);
                                        } else {
                                          context.push('/search');
                                        }
                                      },
                                      onClose: () {
                                        setState(() => _showFriendPicker = false);
                                        _suggestedByFocusNode.unfocus();
                                      },
                                    ),
                                  ],
                                ],
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _watchBuddiesKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _SectionHeader(
                              title: _isWatching ? 'Watching With' : 'Watched With',
                              subtitle: _isWatching ? 'Tag friends you are watching this title with' : 'Tag friends you watched this title with',
                            ),
                            const SizedBox(height: 8),

                            // Selected Watch Buddies Chips
                            if (_selectedWatchBuddies.isNotEmpty) ...[
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _selectedWatchBuddies.map((buddy) {
                                  final name = buddy.displayName?.trim().isNotEmpty == true
                                      ? buddy.displayName!.trim()
                                      : buddy.username;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        WHAvatar(
                                          imageUrl: buddy.profilePictureUrl,
                                          name: name,
                                          radius: 10,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          name,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        GestureDetector(
                                          onTap: () => _toggleBuddy(buddy),
                                          child: const Icon(Icons.close_rounded, size: 16, color: AppColors.textPrimary),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                              const SizedBox(height: 10),
                            ],

                            // Quick Frequent Buddies Chips
                            if (_frequentBuddies.where((fb) => !_selectedWatchBuddies.any((sb) => sb.id == fb.id)).isNotEmpty) ...[
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  const Text(
                                    'Quick Tag: ',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.textMuted,
                                    ),
                                  ),
                                  ..._frequentBuddies
                                      .where((fb) => !_selectedWatchBuddies.any((sb) => sb.id == fb.id))
                                      .take(4)
                                      .map((buddy) {
                                    final name = buddy.displayName?.trim().isNotEmpty == true
                                        ? buddy.displayName!.trim()
                                        : buddy.username;
                                    return GestureDetector(
                                      onTap: () => _toggleBuddy(buddy),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.surface,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: AppColors.border),
                                        ),
                                        child: Text(
                                          '+ $name',
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ],
                              ),
                              const SizedBox(height: 10),
                            ],

                            // Search friends input
                            Container(
                              decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                              child: TextField(
                                controller: _buddyController,
                                focusNode: _buddyFocusNode,
                                textInputAction: TextInputAction.next,
                                onSubmitted: (_) => _tagFocusNode.requestFocus(),
                                style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary),
                                onChanged: (val) {
                                  _buddyDebounce?.cancel();
                                  _buddyDebounce = Timer(const Duration(milliseconds: 250), () => _searchBuddies(val));
                                },
                                onTap: () {
                                  setState(() => _showBuddyPicker = true);
                                  if (_buddyResults.isEmpty && !_isSearchingBuddies) {
                                    _searchBuddies(_buddyController.text.trim());
                                  }
                                  _scrollToKey(_watchBuddiesKey, alignment: 0.05);
                                },
                                decoration: InputDecoration(
                                  hintText: _isWatching ? 'Search friends to tag who you are watching with…' : 'Search friends to tag who you watched with…',
                                  hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 12),
                                  prefixIcon: const Icon(Icons.group_add_rounded, color: Colors.amber, size: 20),
                                  suffixIcon: _isSearchingBuddies
                                      ? const Padding(padding: EdgeInsets.all(12), child: WHBeeSpinner(size: 16))
                                      : _buddyController.text.isNotEmpty
                                          ? IconButton(
                                              icon: const Icon(Icons.clear_rounded, size: 18, color: AppColors.textMuted),
                                              onPressed: () {
                                                _buddyController.clear();
                                                _searchBuddies('');
                                              },
                                            )
                                          : IconButton(
                                              tooltip: _showBuddyPicker ? 'Close list' : 'Open list',
                                              icon: Icon(
                                                _showBuddyPicker ? Icons.keyboard_arrow_up_rounded : Icons.expand_more_rounded,
                                                size: 20,
                                                color: AppColors.textMuted,
                                              ),
                                              onPressed: () {
                                                if (_showBuddyPicker) {
                                                  setState(() => _showBuddyPicker = false);
                                                  _buddyFocusNode.unfocus();
                                                } else {
                                                  setState(() => _showBuddyPicker = true);
                                                  if (_buddyResults.isEmpty && !_isSearchingBuddies) {
                                                    _searchBuddies('');
                                                  }
                                                }
                                              },
                                            ),
                                  border: InputBorder.none,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                ),
                              ),
                            ),
                            if (_isSearchingBuddies) ...[
                              const SizedBox(height: 6),
                              const WHSkeletonUserList(count: 2),
                            ] else if (_showBuddyPicker && _buddyResults.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              WHDropdownCard(
                                headerLabel: 'Tag Friends',
                                maxHeight: 220,
                                onClose: () {
                                  setState(() => _showBuddyPicker = false);
                                  _buddyFocusNode.unfocus();
                                },
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  padding: const EdgeInsets.all(6),
                                  itemCount: _buddyResults.length,
                                  separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.border),
                                  itemBuilder: (ctx, i) {
                                    final user = _buddyResults[i];
                                    final isSelected = _selectedWatchBuddies.any((u) => u.id == user.id);
                                    return InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        _toggleBuddy(user);
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        child: Row(
                                          children: [
                                            CircleAvatar(
                                              radius: 14,
                                              backgroundColor: AppColors.primary,
                                              backgroundImage: user.profilePictureUrl != null && user.profilePictureUrl!.isNotEmpty ? NetworkImage(user.profilePictureUrl!) : null,
                                              child: user.profilePictureUrl == null || user.profilePictureUrl!.isEmpty ? Text((user.displayName ?? user.username)[0].toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black)) : null,
                                            ),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(user.displayName ?? user.username, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                                                  Text('@${user.username}', style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted)),
                                                ],
                                              ),
                                            ),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                              decoration: BoxDecoration(
                                                color: isSelected ? AppColors.primary : AppColors.surface,
                                                borderRadius: BorderRadius.circular(6),
                                                border: Border.all(color: isSelected ? AppColors.primary : AppColors.border),
                                              ),
                                              child: Text(
                                                isSelected ? '✓ Tagged' : '+ Tag',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: isSelected ? Colors.black : AppColors.textSecondary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ] else if (_showBuddyPicker && !_isSearchingBuddies && _buddyResults.isEmpty) ...[
                              const SizedBox(height: 6),
                              WHDropdownEmptyCard(
                                icon: Icons.person_off_rounded,
                                message: _buddyController.text.isNotEmpty
                                    ? 'No friends found for "${_buddyController.text.trim()}".'
                                    : 'No friends found in your hive yet.',
                                onClose: () {
                                  setState(() => _showBuddyPicker = false);
                                  _buddyFocusNode.unfocus();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      KeyedSubtree(
                        key: _tagsKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const _SectionHeader(title: 'Cinematic Tags', subtitle: 'Categorize your entry with tags and genres'),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: _quickTagPresets.map((presetTag) {
                                final isAdded = _tags.contains(presetTag);
                                return GestureDetector(
                                  onTap: () => isAdded ? _removeTag(presetTag) : _addTag(presetTag),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                    decoration: BoxDecoration(color: isAdded ? AppColors.primary.withValues(alpha: 0.2) : AppColors.surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: isAdded ? AppColors.primary : AppColors.border)),
                                    child: Text('#$presetTag ${isAdded ? '✓' : '+'}', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: isAdded ? FontWeight.bold : FontWeight.w500, color: isAdded ? AppColors.primary : AppColors.textSecondary)),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(color: AppColors.surfaceElevated, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
                                    child: TextField(
                                      controller: _tagController,
                                      focusNode: _tagFocusNode,
                                      textInputAction: TextInputAction.done,
                                      onSubmitted: (_) => _addTag(),
                                      style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary),
                                      decoration: const InputDecoration(
                                        hintText: 'Type custom tag (e.g. noir, anime, plot-twist)…',
                                        hintStyle: TextStyle(color: AppColors.textMuted, fontSize: 12),
                                        prefixIcon: Icon(Icons.sell_outlined, color: AppColors.textMuted, size: 18),
                                        border: InputBorder.none,
                                        contentPadding: EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () => _addTag(),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppColors.primary,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                                  ),
                                  child: const Text('Add +', style: TextStyle(fontFamily: 'Inter', color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13)),
                                ),
                              ],
                            ),
                            if (_tags.isNotEmpty) ...[
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: _tags.map((tag) => Container(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5), decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10), border: Border.all(color: AppColors.primary.withValues(alpha: 0.35))), child: Row(mainAxisSize: MainAxisSize.min, children: [Text('#$tag', style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.primary)), const SizedBox(width: 5), GestureDetector(onTap: () => _removeTag(tag), child: const Icon(Icons.close_rounded, size: 14, color: AppColors.primary))]))).toList(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border, width: 0.8)),
                ),
                child: SafeArea(
                  top: false,
                  bottom: bottomInset == 0,
                  child: Row(
                    children: [
                      SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.surfaceElevated,
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border, width: 1.2),
                            padding: const EdgeInsets.symmetric(horizontal: 18),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                            elevation: 0,
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.close_rounded, size: 18, color: AppColors.textSecondary),
                              SizedBox(width: 6),
                              Text(
                                'Close',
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
                      const SizedBox(width: 12),
                      Expanded(
                        child: SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _save,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              elevation: 4,
                              shadowColor: AppColors.primary.withValues(alpha: 0.4),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: _isLoading
                                ? const WHBeeSpinner(size: 22)
                                : Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        isEditing
                                            ? (widget.editEntry?.isWatching == true && !_isWatching
                                                ? Icons.task_alt_rounded
                                                : Icons.save_rounded)
                                            : Icons.hive_rounded,
                                        color: Colors.black,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          isEditing
                                              ? (widget.editEntry?.isWatching == true && !_isWatching
                                                  ? 'Complete Watch'
                                                  : 'Save Changes')
                                              : (_isWatching
                                                  ? 'Start Watching'
                                                  : 'Log Watch'),
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: Colors.black,
                                            letterSpacing: 0.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                          ),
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
      ),
    );
  }

  Widget _buildInlinePlaybackProgressCard() {
    final totalSecs = hmsToSeconds(_progressHours, _progressMinutes, _progressRemSeconds);
    final hasProgress = totalSecs > 0;
    const presets = [15, 30, 45, 60];

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceElevated,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: hasProgress
              ? AppColors.primary.withValues(alpha: 0.55)
              : AppColors.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.timer_outlined, size: 16, color: AppColors.textPrimary),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Where You Left Off (Optional)',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (hasProgress)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    formatPlaybackTimestamp(totalSecs),
                    style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.black,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _buildTimeStepper(
                  label: 'Hours',
                  value: _progressHours,
                  onDecrement: () => setState(() {
                    _progressHours = _progressHours > 0 ? _progressHours - 1 : 0;
                  }),
                  onIncrement: () => setState(() {
                    _progressHours = _progressHours < 23 ? _progressHours + 1 : 23;
                  }),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildTimeStepper(
                  label: 'Minutes',
                  value: _progressMinutes,
                  onDecrement: () => setState(() {
                    if (_progressMinutes > 0) {
                      _progressMinutes--;
                    } else if (_progressHours > 0) {
                      _progressHours--;
                      _progressMinutes = 59;
                    }
                  }),
                  onIncrement: () => setState(() {
                    if (_progressMinutes < 59) {
                      _progressMinutes++;
                    } else if (_progressHours < 23) {
                      _progressHours++;
                      _progressMinutes = 0;
                    }
                  }),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ...presets.map((mins) {
                final presetSecs = mins * 60;
                final isSelected = totalSecs == presetSecs;
                return GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    final hms = splitSecondsToHms(presetSecs);
                    setState(() {
                      _progressHours = hms.hours;
                      _progressMinutes = hms.minutes;
                      _progressRemSeconds = 0;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isSelected ? AppColors.primary : AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSelected ? AppColors.primary : AppColors.border,
                      ),
                    ),
                    child: Text(
                      mins == 60 ? '1h' : '${mins}m',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: isSelected ? Colors.black : AppColors.textPrimary,
                      ),
                    ),
                  ),
                );
              }),
              if (hasProgress)
                GestureDetector(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() {
                      _progressHours = 0;
                      _progressMinutes = 0;
                      _progressRemSeconds = 0;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text(
                      'Clear',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTimeStepper({
    required String label,
    required int value,
    required VoidCallback onDecrement,
    required VoidCallback onIncrement,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 10,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onDecrement();
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.remove_rounded, size: 16, color: AppColors.textPrimary),
                ),
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onIncrement();
                },
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.add_rounded, size: 16, color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _SectionHeader({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: 0.2)),
        if (subtitle != null) ...[const SizedBox(height: 2), Text(subtitle!, style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppColors.textMuted))],
      ],
    );
  }
}

class _SearchResultTile extends StatelessWidget {
  final MediaResult media;
  final VoidCallback onTap;
  const _SearchResultTile({required this.media, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: media.posterPath != null && media.posterPath!.isNotEmpty
                  ? CachedNetworkImage(imageUrl: ApiEndpoints.tmdbPoster(media.posterPath!), width: 32, height: 48, fit: BoxFit.cover, placeholder: (_, __) => Container(width: 32, height: 48, color: AppColors.surfaceHighest), errorWidget: (_, __, ___) => Container(width: 32, height: 48, color: AppColors.surfaceHighest, child: const Icon(Icons.movie_rounded, size: 16, color: AppColors.textMuted)))
                  : Container(width: 32, height: 48, decoration: BoxDecoration(color: AppColors.surfaceHighest, borderRadius: BorderRadius.circular(6)), child: Icon(media.mediaType == 'movie' ? Icons.movie_creation_outlined : Icons.tv_outlined, color: AppColors.primary, size: 16)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(media.title, style: const TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppColors.textPrimary, fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          media.mediaType == 'movie' ? 'MOVIE' : 'TV',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 9,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      if (media.year.isNotEmpty) ...[const SizedBox(width: 6), Text(media.year, style: const TextStyle(fontSize: 11, color: AppColors.textMuted))],
                      if (media.voteAverage != null && media.voteAverage! > 0) ...[
                        const SizedBox(width: 6),
                        const Text('•', style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
                        const SizedBox(width: 6),
                        const Icon(Icons.star_rounded, size: 12, color: AppColors.primary),
                        const SizedBox(width: 2),
                        Text(media.voteAverage!.toStringAsFixed(1), style: const TextStyle(fontSize: 11, color: AppColors.primary, fontWeight: FontWeight.bold)),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.textMuted, size: 14),
          ],
        ),
      ),
    );
  }
}

