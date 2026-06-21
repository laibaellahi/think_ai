import 'package:flutter/material.dart';
import 'package:chat_bot_app/services/mood_analytics_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// InsightsTab
// Drop this widget anywhere — it manages its own state, shows loading /
// empty / error states, and has a manual refresh button.
//
// Usage:
//   TabBarView(children: [ ..., const InsightsTab() ])
// ─────────────────────────────────────────────────────────────────────────────

class InsightsTab extends StatefulWidget {
  const InsightsTab({super.key});

  @override
  State<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends State<InsightsTab>
    with AutomaticKeepAliveClientMixin {
  // Keep state alive when user switches tabs
  @override
  bool get wantKeepAlive => true;

  final MoodAnalyticsService _service = MoodAnalyticsService();

  List<DayMood> _data = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error   = null;
    });
    try {
      final result = await _service.getHistory(days: 7);
      if (mounted) setState(() => _data = result);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: Colors.orange,
        onRefresh: _load,
        child: _buildBody(),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.orange),
      );
    }

    if (_error != null) {
      return _centeredMessage(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load insights',
        subtitle: _error!,
        showRetry: true,
      );
    }

    if (_data.isEmpty) {
      return _centeredMessage(
        icon: Icons.bar_chart_rounded,
        title: 'No data yet',
        subtitle: 'Send a few messages and come back here.\n'
            'Mood data is recorded after every AI reply.',
        showRetry: true,
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        // ── Header ───────────────────────────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chat Mood',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  'Last ${_data.length} day${_data.length == 1 ? '' : 's'}',
                  style: const TextStyle(color: Colors.white38, fontSize: 12),
                ),
              ],
            ),
            IconButton(
              icon: const Icon(Icons.refresh_rounded, color: Colors.white38),
              tooltip: 'Refresh',
              onPressed: _load,
            ),
          ],
        ),

        const SizedBox(height: 8),

        // ── Summary pill ─────────────────────────────────────────────────────
        _buildSummaryPill(),

        const SizedBox(height: 20),

        // ── Day-by-day bars ──────────────────────────────────────────────────
        ..._data.map(_buildDayRow),
      ],
    );
  }

  Widget _buildSummaryPill() {
    if (_data.isEmpty) return const SizedBox.shrink();

    final totalMsgs  = _data.fold(0, (s, d) => s + d.total);
    final totalScore = _data.fold(0, (s, d) => s + d.score);
    final avg = totalMsgs > 0 ? totalScore / totalMsgs : 0.0;

    String label;
    Color  color;
    String emoji;

    if (avg > 0.1) {
      label = 'Mostly Positive';
      color = Colors.green.shade400;
      emoji = '😊';
    } else if (avg < -0.1) {
      label = 'Mostly Negative';
      color = Colors.red.shade400;
      emoji = '😟';
    } else {
      label = 'Mostly Neutral';
      color = Colors.grey.shade500;
      emoji = '😐';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.35), width: 1),
      ),
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 22)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                      color: color,
                      fontWeight: FontWeight.bold,
                      fontSize: 14),
                ),
                Text(
                  '$totalMsgs AI message${totalMsgs == 1 ? '' : 's'} analysed',
                  style: const TextStyle(color: Colors.white38, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDayRow(DayMood day) {
    // Format date: "2025-05-11" → "May 11"
    String label = day.date;
    try {
      final parts = day.date.split('-');
      final dt = DateTime(
          int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
      final months = [
        '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
      ];
      label = '${months[dt.month]} ${dt.day}';
    } catch (_) {}

    // Check if today
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final isToday = day.date == today;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.04),
        borderRadius: BorderRadius.circular(14),
        border: isToday
            ? Border.all(color: Colors.orange.withOpacity(0.4), width: 1)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date + emoji + message count
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(day.emoji, style: const TextStyle(fontSize: 16)),
                  const SizedBox(width: 6),
                  Text(
                    isToday ? 'Today' : label,
                    style: TextStyle(
                      color: isToday ? Colors.orange : Colors.white70,
                      fontWeight: isToday
                          ? FontWeight.bold
                          : FontWeight.normal,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              Text(
                '${day.total} msg${day.total == 1 ? '' : 's'}',
                style: const TextStyle(color: Colors.white38, fontSize: 11),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: day.progressValue,
              minHeight: 8,
              backgroundColor: Colors.white10,
              valueColor: AlwaysStoppedAnimation<Color>(day.color),
            ),
          ),

          const SizedBox(height: 4),

          // Negative ← label → Positive
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: const [
              Text('😟 negative',
                  style: TextStyle(color: Colors.white24, fontSize: 10)),
              Text('positive 😊',
                  style: TextStyle(color: Colors.white24, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _centeredMessage({
    required IconData icon,
    required String title,
    required String subtitle,
    bool showRetry = false,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: Colors.white24),
            const SizedBox(height: 16),
            Text(title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 16,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Text(subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white38, fontSize: 13)),
            if (showRetry) ...[
              const SizedBox(height: 20),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.orange,
                  side: const BorderSide(color: Colors.orange),
                ),
                onPressed: _load,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}