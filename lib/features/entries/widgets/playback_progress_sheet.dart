import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/playback_time.dart';

/// Shows a WatchersHive Warm Honey & Cream bottom sheet to bookmark or clear
/// the exact timestamp ("where you left off") for a movie or episode.
Future<void> showPlaybackProgressSheet({
  required BuildContext context,
  required String title,
  String? subtitle,
  int? initialSeconds,
  int? totalRuntimeSeconds,
  required Future<void> Function(int? progressSeconds) onSave,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _PlaybackProgressSheet(
      title: title,
      subtitle: subtitle,
      initialSeconds: initialSeconds,
      totalRuntimeSeconds: totalRuntimeSeconds,
      onSave: onSave,
    ),
  );
}

class _PlaybackProgressSheet extends StatefulWidget {
  final String title;
  final String? subtitle;
  final int? initialSeconds;
  final int? totalRuntimeSeconds;
  final Future<void> Function(int? progressSeconds) onSave;

  const _PlaybackProgressSheet({
    required this.title,
    this.subtitle,
    this.initialSeconds,
    this.totalRuntimeSeconds,
    required this.onSave,
  });

  @override
  State<_PlaybackProgressSheet> createState() => _PlaybackProgressSheetState();
}

class _PlaybackProgressSheetState extends State<_PlaybackProgressSheet> {
  late int _hours;
  late int _minutes;
  late int _seconds;
  bool _saving = false;
  String? _error;

  static const _presetMinutes = [15, 30, 45, 60, 90];

  @override
  void initState() {
    super.initState();
    final hms = splitSecondsToHms(widget.initialSeconds);
    _hours = hms.hours;
    _minutes = hms.minutes;
    _seconds = hms.seconds;
  }

  int get _totalSeconds => hmsToSeconds(_hours, _minutes, _seconds);

  int? get _safeMaxRuntime =>
      (widget.totalRuntimeSeconds != null && widget.totalRuntimeSeconds! > 0)
          ? widget.totalRuntimeSeconds
          : null;

  void _applySeconds(int nextSec) {
    final maxR = _safeMaxRuntime;
    final clamped = maxR != null
        ? nextSec.clamp(0, maxR)
        : clampPlaybackSeconds(nextSec);
    final hms = splitSecondsToHms(clamped);
    setState(() {
      _hours = hms.hours;
      _minutes = hms.minutes;
      _seconds = hms.seconds;
    });
  }

  Future<void> _submit(int? targetSeconds) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(targetSeconds);
      if (mounted) {
        HapticFeedback.lightImpact();
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not save timestamp right now. Please try again.';
        });
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _totalSeconds;
    final maxRuntime = _safeMaxRuntime;
    final ratio = computePlaybackRatio(total, maxRuntime);
    final remaining = (maxRuntime != null && total > 0)
        ? (maxRuntime - total).clamp(0, maxRuntime)
        : null;

    return Container(
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 12,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Drag Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // Header
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.4),
                    ),
                  ),
                  child: const Icon(
                    Icons.timer_outlined,
                    color: AppColors.primaryDark,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Where You Left Off',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        widget.subtitle != null && widget.subtitle!.isNotEmpty
                            ? '${widget.title} • ${widget.subtitle}'
                            : widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(
                    Icons.close_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),

            const SizedBox(height: 16),

            // Main H : M : S Stepper Card
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'TIMESTAMP (H : MM : SS)',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: AppColors.textMuted,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceElevated,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Text(
                          total > 0 ? formatPlaybackClock(total) : '0:00',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _UnitStepper(
                          label: 'Hours',
                          value: _hours,
                          onDecrement: () => setState(
                            () => _hours = (_hours - 1).clamp(0, 23),
                          ),
                          onIncrement: () => setState(
                            () => _hours = (_hours + 1).clamp(0, 23),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _UnitStepper(
                          label: 'Minutes',
                          value: _minutes,
                          onDecrement: () => setState(
                            () => _minutes = (_minutes - 1).clamp(0, 59),
                          ),
                          onIncrement: () => setState(
                            () => _minutes = (_minutes + 1).clamp(0, 59),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _UnitStepper(
                          label: 'Seconds',
                          value: _seconds,
                          onDecrement: () => setState(
                            () => _seconds = (_seconds - 1).clamp(0, 59),
                          ),
                          onIncrement: () => setState(
                            () => _seconds = (_seconds + 1).clamp(0, 59),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (maxRuntime != null) ...[
                    const SizedBox(height: 10),
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        activeTrackColor: AppColors.primary,
                        inactiveTrackColor: AppColors.surfaceElevated,
                        thumbColor: AppColors.primaryDark,
                        overlayColor: AppColors.primary.withValues(alpha: 0.2),
                      ),
                      child: Slider(
                        value: total.clamp(0, maxRuntime).toDouble(),
                        min: 0,
                        max: maxRuntime.toDouble(),
                        divisions: (maxRuntime ~/ 30).clamp(1, 200),
                        onChanged: (val) => _applySeconds(val.round()),
                      ),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          ratio != null
                              ? '${(ratio * 100).round()}% watched'
                              : 'Slide to scrub',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          remaining != null
                              ? '${formatPlaybackTimestamp(remaining)} left'
                              : 'Runtime: ${formatPlaybackTimestamp(maxRuntime)}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Quick Presets
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ..._presetMinutes
                    .where((m) => maxRuntime == null || m * 60 <= maxRuntime)
                    .map(
                      (m) => GestureDetector(
                        onTap: () => _applySeconds(m * 60),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            m >= 60 ? '${m ~/ 60}h' : '${m}m',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                GestureDetector(
                  onTap: () => _applySeconds(total + 600),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceElevated,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: const Text(
                      '+10m',
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ],
            ),

            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.error,
                ),
              ),
            ],

            const SizedBox(height: 16),

            // Footer Actions
            Row(
              children: [
                OutlinedButton(
                  onPressed: _saving || (widget.initialSeconds == null && total == 0)
                      ? null
                      : () => _submit(null),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    side: const BorderSide(color: AppColors.border),
                    backgroundColor: AppColors.surface,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Clear',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _saving
                        ? null
                        : () => _submit(total > 0 ? total : null),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textPrimary,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _saving ? 'Saving...' : 'Save Timestamp',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 13,
                        fontWeight: FontWeight.w900,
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
    );
  }
}

class _UnitStepper extends StatelessWidget {
  final String label;
  final int value;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;

  const _UnitStepper({
    required this.label,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontFamily: 'Inter',
              fontSize: 9,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                onTap: onDecrement,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(
                    Icons.remove_rounded,
                    size: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Text(
                value.toString().padLeft(2, '0'),
                style: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  color: AppColors.textPrimary,
                ),
              ),
              InkWell(
                onTap: onIncrement,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: const Icon(
                    Icons.add_rounded,
                    size: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
