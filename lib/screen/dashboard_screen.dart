import 'package:chat_bot_app/model/chat_session_model.dart';
import 'package:chat_bot_app/provider/msg_provider.dart';
import 'package:chat_bot_app/screen/chat_screen.dart';
import 'package:chat_bot_app/screen/login.dart';
import 'package:chat_bot_app/screen/puzzle_screen.dart';
import 'package:chat_bot_app/utils/app_constant.dart';
import 'package:chat_bot_app/utils/trending_helper.dart';
import 'package:chat_bot_app/utils/util_helper.dart';
import 'package:chat_bot_app/services/insight_tab.dart'; // ← NEW: proper InsightsTab widget
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:chat_bot_app/screen/memory_screen.dart';
import 'package:chat_bot_app/services/memory_service.dart';
import 'package:provider/provider.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  int selectedIndex = 0;
  var searchController = TextEditingController();
  final DateFormat _dateFormat = DateFormat('MMM d, h:mm a');

  // ── Voice ─────────────────────────────────────────────────────────────────
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening     = false;
  bool _speechAvailable = false;

  // ── Trending state ────────────────────────────────────────────────────────
  List<TrendingItem> _trendingItems = [];
  bool _trendingLoading             = true;
  bool _trendingError               = false;
  String _selectedCountryCode       = 'PK';

  TrendingCountry get _selectedCountry => TrendingHelper.supportedCountries
      .firstWhere((c) => c.code == _selectedCountryCode);

  // ── Lifecycle ─────────────────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _initSpeech();
    _loadTrending();

    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<MessageProvider>().loadSessionsFromFirestore();
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    searchController.dispose();
    _speech.stop();
    super.dispose();
  }

  // ── Trending ──────────────────────────────────────────────────────────────
  Future<void> _loadTrending({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      _trendingLoading = true;
      _trendingError   = false;
    });

    try {
      final results = await TrendingHelper.fetchTrending(
        countryCode:  _selectedCountryCode,
        forceRefresh: forceRefresh,
      );

      if (!mounted) return;

      final isFallback = results.isNotEmpty &&
          results.first.title == 'What is artificial intelligence?';

      setState(() {
        _trendingItems   = results;
        _trendingLoading = false;
        _trendingError   = isFallback;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _trendingLoading = false;
        _trendingError   = true;
      });
    }
  }

  Future<void> _onCountryChanged(String code) async {
    if (code == _selectedCountryCode) return;
    setState(() => _selectedCountryCode = code);
    await _loadTrending();
  }

  // ── Speech ────────────────────────────────────────────────────────────────
  Future<void> _initSpeech() async {
    _speechAvailable = await _speech.initialize(
      onError:  (e) => setState(() => _isListening = false),
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          setState(() => _isListening = false);
        }
      },
    );
    setState(() {});
  }

  Future<void> _toggleListening() async {
    if (!_speechAvailable) return;
    if (_isListening) {
      await _speech.stop();
      setState(() => _isListening = false);
    } else {
      setState(() => _isListening = true);
      await _speech.listen(
        onResult: (result) {
          setState(() {
            searchController.text = result.recognizedWords;
            searchController.selection = TextSelection.fromPosition(
              TextPosition(offset: searchController.text.length),
            );
          });
        },
        listenFor: const Duration(seconds: 30),
        pauseFor:  const Duration(seconds: 3),
        localeId:  'en_US',
      );
    }
  }

  // ── Navigation ────────────────────────────────────────────────────────────
  void _openChat({String? query, ChatSession? session}) {
    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatScreen(query: query, session: session),
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BUILD
  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text.rich(
              TextSpan(
                text:  'Think',
                style: mTextStyle25(fontColor: Colors.white),
                children: [
                  TextSpan(
                    text:  'AI',
                    style: mTextStyle25(fontColor: Colors.orange),
                  ),
                ],
              ),
            ),
            // Memory count badge
            Consumer<MemoryService>(
              builder: (_, mem, __) {
                if (mem.totalCount == 0) return const SizedBox.shrink();
                return Container(
                  margin:   const EdgeInsets.only(left: 8),
                  padding:  const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color:        Colors.orange.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                    border:       Border.all(color: Colors.orange.withOpacity(0.4)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.memory_outlined, color: Colors.orange, size: 11),
                      const SizedBox(width: 3),
                      Text('${mem.totalCount}',
                          style: const TextStyle(color: Colors.orange, fontSize: 10)),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
        bottom: TabBar(
          controller:           _tabController,
          indicatorColor:       Colors.orange,
          labelColor:           Colors.orange,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(icon: Icon(Icons.chat_bubble_outline), text: 'New Chat'),
            Tab(icon: Icon(Icons.extension_outlined),  text: 'Challenge'),
            Tab(icon: Icon(Icons.history),             text: 'History'),
            Tab(icon: Icon(Icons.insights),            text: 'Insights'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child:   _profileMenu(),
          ),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _newChatTab(),
          _brainChallengeTab(),
          _historyTab(),
          // ── FIXED: replaced broken FutureBuilder with proper stateful widget
          const InsightsTab(),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // PROFILE MENU
  // ─────────────────────────────────────────────────────────────────────────
  Widget _profileMenu() {
    return Container(
      decoration: BoxDecoration(
        color:        Colors.white.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(100),
      ),
      child: PopupMenuButton<String>(
        icon: CircleAvatar(
          backgroundColor: Colors.orange,
          radius: 16,
          child: Text(
            FirebaseAuth.instance.currentUser?.displayName?.isNotEmpty == true
                ? FirebaseAuth.instance.currentUser!.displayName![0]
                .toUpperCase()
                : 'U',
            style: const TextStyle(
              color:      Colors.white,
              fontWeight: FontWeight.bold,
              fontSize:   14,
            ),
          ),
        ),
        color: Colors.grey[900],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (value) async {
          if (value == 'logout') {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: Colors.grey[900],
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                title:   const Text('Logout',
                    style: TextStyle(color: Colors.white)),
                content: const Text('Are you sure you want to logout?',
                    style: TextStyle(color: Colors.white70)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.white54)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Logout',
                        style: TextStyle(color: Colors.orange)),
                  ),
                ],
              ),
            );
            if (confirm == true) {
              TrendingHelper.clearCache();
              await FirebaseAuth.instance.signOut();
              if (!mounted) return;
              Navigator.pushAndRemoveUntil(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
                    (route) => false,
              );
            }
          } else if (value == 'clear_history') {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (ctx) => AlertDialog(
                backgroundColor: Colors.grey[900],
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16)),
                title:   const Text('Clear all history?',
                    style: TextStyle(color: Colors.white)),
                content: const Text(
                    'All saved conversations will be permanently deleted.',
                    style: TextStyle(color: Colors.white70)),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel',
                        style: TextStyle(color: Colors.white54)),
                  ),
                  TextButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Clear All',
                        style: TextStyle(color: Colors.redAccent)),
                  ),
                ],
              ),
            );
            if (confirm == true && mounted) {
              await context.read<MessageProvider>().clearAllHistory();
            }
          } else if (value == 'memory') {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const MemoryScreen()),
            );
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value:   'user',
            enabled: false,
            child: Row(
              children: [
                const Icon(Icons.person, color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                Text(
                  FirebaseAuth.instance.currentUser?.displayName ?? 'User',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          const PopupMenuItem(
            value: 'clear_history',
            child: Row(
              children: [
                Icon(Icons.delete_sweep_outlined,
                    color: Colors.redAccent, size: 20),
                SizedBox(width: 8),
                Text('Clear History', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
          const PopupMenuDivider(),
          PopupMenuItem(
            value: 'memory',
            child: Row(
              children: [
                const Icon(Icons.memory_outlined, color: Colors.orange, size: 20),
                const SizedBox(width: 8),
                const Text('My Memory', style: TextStyle(color: Colors.white)),
                const Spacer(),
                Consumer<MemoryService>(
                  builder: (_, mem, __) => mem.totalCount > 0
                      ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${mem.totalCount}',
                        style: const TextStyle(color: Colors.orange, fontSize: 11)),
                  )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const PopupMenuItem(
            value: 'logout',
            child: Row(
              children: [
                Icon(Icons.logout, color: Colors.orange, size: 20),
                SizedBox(width: 8),
                Text('Logout', style: TextStyle(color: Colors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // NEW CHAT TAB
  // ─────────────────────────────────────────────────────────────────────────
  Widget _newChatTab() {
    return Padding(
      padding: const EdgeInsets.all(12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.wb_sunny_outlined, color: Colors.orange, size: 18),
              const SizedBox(width: 8),
              Text(
                "What's on your mind?",
                style: mTextStyle18(
                    fontColor: Colors.white70, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Search / input box
          Container(
            decoration: BoxDecoration(
              color:        Colors.grey[900],
              borderRadius: BorderRadius.circular(9),
              border: _isListening
                  ? Border.all(color: Colors.orange, width: 1.5)
                  : null,
            ),
            child: Column(
              children: [
                TextField(
                  controller:  searchController,
                  style:       mTextStyle18(fontColor: Colors.white70),
                  enabled:     !_isListening,
                  onSubmitted: (value) {
                    if (value.trim().isEmpty) return;
                    _openChat(query: value.trim());
                    searchController.clear();
                  },
                  maxLines:  6,
                  decoration: InputDecoration(
                    hintText:  _isListening ? 'Listening...' : 'Write a question!',
                    hintStyle: mTextStyle18(
                      fontColor:
                      _isListening ? Colors.orange : Colors.white38,
                    ),
                    filled:    true,
                    fillColor: Colors.grey[900],
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide:   BorderSide.none,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: GestureDetector(
                        onTap: _toggleListening,
                        child: Container(
                          decoration: BoxDecoration(
                            color: _isListening
                                ? Colors.orange.withValues(alpha: 0.2)
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(100),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(4.0),
                            child: Icon(
                              _isListening ? Icons.mic : Icons.mic_none,
                              color: _isListening
                                  ? Colors.orange
                                  : Colors.white,
                              size: 30,
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(8.0),
                      child: InkWell(
                        onTap: () {
                          if (_isListening) {
                            _speech.stop();
                            setState(() => _isListening = false);
                          }
                          final text = searchController.text.trim();
                          if (text.isEmpty) return;
                          _openChat(query: text);
                          searchController.clear();
                        },
                        child: Container(
                          decoration: BoxDecoration(
                            color:        Colors.orange,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 16.0, vertical: 6),
                            child: Icon(Icons.send),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Category chips
          SizedBox(
            height: 40,
            child: ListView.builder(
              itemCount:       AppConstant.defaultQues.length,
              scrollDirection: Axis.horizontal,
              shrinkWrap:      true,
              itemBuilder:     (context, index) {
                return InkWell(
                  onTap: () => setState(() => selectedIndex = index),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                      border: index == selectedIndex
                          ? Border.all(width: 1, color: Colors.orange)
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9),
                      child: Center(
                        child: Text(
                          AppConstant.defaultQues[index]['title'],
                          style: index == selectedIndex
                              ? mTextStyle18(fontColor: Colors.orange)
                              : mTextStyle18(fontColor: Colors.white60),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 20),

          Expanded(
            child: _isTrendingTabSelected()
                ? _trendingSection()
                : _staticGrid(),
          ),
        ],
      ),
    );
  }

  bool _isTrendingTabSelected() {
    final title = AppConstant.defaultQues[selectedIndex]['title']
        .toString()
        .toLowerCase();
    return title.contains('trend');
  }

  // ─────────────────────────────────────────────────────────────────────────
  // BRAIN CHALLENGE TAB
  // ─────────────────────────────────────────────────────────────────────────
  Widget _brainChallengeTab() {
    return Padding(
      padding: const EdgeInsets.all(16.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.extension_outlined,
                  color: Colors.orange, size: 20),
              const SizedBox(width: 8),
              Text(
                'AI Puzzle Challenge',
                style: mTextStyle18(
                    fontColor: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Sharpen your mind with puzzles, riddles and logic games.',
            style: mTextStyle15(fontColor: Colors.white54),
          ),
          const SizedBox(height: 24),

          // Large challenge card
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const PuzzleScreen()),
            ),
            child: Container(
              width:   double.infinity,
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.orange.withValues(alpha: 0.3),
                    Colors.deepOrange.withValues(alpha: 0.15),
                  ],
                  begin: Alignment.topLeft,
                  end:   Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border:
                Border.all(color: Colors.orange.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color:  Colors.orange.withValues(alpha: 0.25),
                      shape:  BoxShape.circle,
                    ),
                    child: const Icon(Icons.extension_outlined,
                        color: Colors.orange, size: 32),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Today's Challenge",
                    style: mTextStyle25(
                        fontColor: Colors.white, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Test yourself with daily riddles, math puzzles, logic questions and word games.',
                    style: mTextStyle15(fontColor: Colors.white70),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 10),
                    decoration: BoxDecoration(
                      color:        Colors.orange,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Start Challenge',
                          style: mTextStyle15(
                              fontColor:  Colors.white,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward,
                            color: Colors.white, size: 16),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),

          Text(
            'Categories',
            style: mTextStyle15(
                fontColor: Colors.white54, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing:    10,
            runSpacing: 10,
            children: const [
              _CategoryChip(
                  icon: Icons.lightbulb_outline, label: 'Riddles'),
              _CategoryChip(
                  icon: Icons.calculate_outlined, label: 'Math'),
              _CategoryChip(
                  icon: Icons.psychology_outlined, label: 'Logic'),
              _CategoryChip(
                  icon: Icons.text_fields_outlined, label: 'Word Puzzles'),
            ],
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // TRENDING SECTION
  // ─────────────────────────────────────────────────────────────────────────
  Widget _trendingSection() {
    if (_trendingLoading) return _trendingLoadingState();
    if (_trendingError && _trendingItems.isEmpty) return _trendingErrorState();
    return _trendingList();
  }

  Widget _trendingLoadingState() {
    return Column(
      children: [
        _trendingHeader(showActions: false),
        const SizedBox(height: 12),
        Expanded(
          child: ListView.separated(
            physics:          const NeverScrollableScrollPhysics(),
            itemCount:        8,
            separatorBuilder: (_, __) =>
            const Divider(color: Colors.white10, height: 1),
            itemBuilder: (_, i) => _skeletonRow(),
          ),
        ),
      ],
    );
  }

  Widget _skeletonRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: Row(
        children: [
          Container(
            width:      28,
            height:     28,
            decoration: const BoxDecoration(
                color: Colors.white10, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height:     13,
                  decoration: BoxDecoration(
                      color:        Colors.white10,
                      borderRadius: BorderRadius.circular(6)),
                ),
                const SizedBox(height: 6),
                Container(
                  height: 10,
                  width:  80,
                  decoration: BoxDecoration(
                      color:        Colors.white10,
                      borderRadius: BorderRadius.circular(6)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _trendingErrorState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off, color: Colors.white24, size: 48),
          const SizedBox(height: 12),
          Text('Could not load trending topics',
              style: mTextStyle15(fontColor: Colors.white38)),
          const SizedBox(height: 4),
          Text('Check your connection and try again.',
              style: mTextStyle11(fontColor: Colors.white24)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => _loadTrending(forceRefresh: true),
            icon:  const Icon(Icons.refresh, size: 16),
            label: const Text('Retry'),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trendingList() {
    return Column(
      children: [
        _trendingHeader(showActions: true),
        if (_trendingError)
          Container(
            margin:  const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color:  Colors.orange.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline, color: Colors.orange, size: 14),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Could not reach Google Trends. Showing sample topics.',
                    style: mTextStyle11(fontColor: Colors.orange),
                  ),
                ),
                GestureDetector(
                  onTap: () => _loadTrending(forceRefresh: true),
                  child: Text('Retry',
                      style: mTextStyle11(fontColor: Colors.orange)),
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        Expanded(
          child: RefreshIndicator(
            color:     Colors.orange,
            onRefresh: () => _loadTrending(forceRefresh: true),
            child: ListView.separated(
              itemCount:        _trendingItems.length,
              separatorBuilder: (_, __) =>
              const Divider(color: Colors.white10, height: 1),
              itemBuilder: (context, index) =>
                  _trendingTile(index, _trendingItems[index]),
            ),
          ),
        ),
      ],
    );
  }

  Widget _trendingHeader({required bool showActions}) {
    final lastFetched =
    TrendingHelper.lastFetchedAt(_selectedCountryCode);
    final updatedLabel = lastFetched != null
        ? 'Updated ${_relativeTime(lastFetched)}'
        : null;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Icon(Icons.trending_up, color: Colors.orange, size: 18),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize:       MainAxisSize.min,
            children: [
              Text(
                'Trending in ${_selectedCountry.name}',
                style:    mTextStyle15(fontColor: Colors.white70),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
              if (updatedLabel != null)
                Text(
                  updatedLabel,
                  style:    mTextStyle11(fontColor: Colors.white30),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
            ],
          ),
        ),
        if (showActions) ...[
          const SizedBox(width: 8),
          _countryPickerButton(),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => _loadTrending(forceRefresh: true),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color:        Colors.white10,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.refresh, color: Colors.orange, size: 14),
                  const SizedBox(width: 4),
                  Text('Refresh',
                      style: mTextStyle11(fontColor: Colors.orange)),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _countryPickerButton() {
    return GestureDetector(
      onTap: _showCountryPicker,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color:        Colors.white10,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_selectedCountry.flag,
                style: const TextStyle(fontSize: 13)),
            const SizedBox(width: 4),
            Text(_selectedCountry.code,
                style: mTextStyle11(fontColor: Colors.white70)),
            const SizedBox(width: 2),
            const Icon(Icons.expand_more, color: Colors.white38, size: 13),
          ],
        ),
      ),
    );
  }

  void _showCountryPicker() {
    showModalBottomSheet(
      context:         context,
      backgroundColor: Colors.grey[900],
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                margin:     const EdgeInsets.only(top: 10, bottom: 8),
                width:      36,
                height:     4,
                decoration: BoxDecoration(
                  color:        Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'Select country',
                  style: mTextStyle18(
                      fontColor: Colors.white, fontWeight: FontWeight.bold),
                ),
              ),
              const Divider(color: Colors.white12, height: 1),
              ...TrendingHelper.supportedCountries.map(
                    (country) => ListTile(
                  leading:  Text(country.flag,
                      style: const TextStyle(fontSize: 22)),
                  title:    Text(country.name,
                      style: mTextStyle15(fontColor: Colors.white)),
                  trailing: _selectedCountryCode == country.code
                      ? const Icon(Icons.check, color: Colors.orange, size: 18)
                      : null,
                  onTap: () {
                    Navigator.pop(context);
                    _onCountryChanged(country.code);
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Widget _trendingTile(int index, TrendingItem item) {
    final isTop3 = index < 3;
    return InkWell(
      onTap:        () => _openChat(query: item.title),
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width:  28,
              height: 28,
              decoration: BoxDecoration(
                color: isTop3
                    ? Colors.orange.withValues(alpha: 0.2)
                    : Colors.white10,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  '${index + 1}',
                  style: TextStyle(
                    color:      isTop3 ? Colors.orange : Colors.white54,
                    fontWeight: FontWeight.bold,
                    fontSize:   12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style:    mTextStyle15(fontColor: Colors.white),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (item.traffic.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    _trafficBadge(item.traffic, isTop3),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (item.picture.isNotEmpty)
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(
                  item.picture,
                  width:  52,
                  height: 42,
                  fit:    BoxFit.cover,
                  errorBuilder:   (_, __, ___) => const SizedBox.shrink(),
                  loadingBuilder: (_, child, progress) {
                    if (progress == null) return child;
                    return Container(
                      width:  52,
                      height: 42,
                      decoration: BoxDecoration(
                        color:        Colors.white10,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    );
                  },
                ),
              )
            else
              const Icon(Icons.arrow_forward_ios,
                  color: Colors.white24, size: 14),
          ],
        ),
      ),
    );
  }

  Widget _trafficBadge(String traffic, bool isTop3) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isTop3
            ? Colors.orange.withValues(alpha: 0.15)
            : Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search,
              size:  10,
              color: isTop3 ? Colors.orange : Colors.white38),
          const SizedBox(width: 3),
          Text(
            '$traffic searches',
            style: TextStyle(
              color:    isTop3 ? Colors.orange : Colors.white38,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
  }

  String _relativeTime(DateTime time) {
    final diff = DateTime.now().difference(time);
    if (diff.inMinutes < 1)  return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours   < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  // ─────────────────────────────────────────────────────────────────────────
  // STATIC GRID
  // ─────────────────────────────────────────────────────────────────────────
  Widget _staticGrid() {
    return GridView.builder(
      itemCount: AppConstant.defaultQues[selectedIndex]['question'].length,
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisSpacing: 8,
        mainAxisSpacing:  8,
        crossAxisCount:   2,
      ),
      itemBuilder: (context, index) {
        final data = AppConstant.defaultQues[selectedIndex]['question']
        [index] as Map<String, dynamic>;
        return InkWell(
          onTap: () => _openChat(query: data['ques'] as String),
          child: Container(
            decoration: BoxDecoration(
              color:        Colors.white.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: Column(
                mainAxisAlignment:  MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 11),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: data['color'] as Color,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(4.0),
                          child: Icon(data['icon'] as IconData, size: 30),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Text(
                      data['ques'] as String,
                      style: mTextStyle18(
                        fontColor:  Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────────────────────────────────
  // HISTORY TAB
  // ─────────────────────────────────────────────────────────────────────────
  Widget _historyTab() {
    return Consumer<MessageProvider>(
      builder: (_, provider, __) {
        final sessions = provider.sessions;

        if (sessions.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.history, size: 64, color: Colors.white24),
                const SizedBox(height: 16),
                Text('No history yet',
                    style: mTextStyle18(fontColor: Colors.white38)),
                const SizedBox(height: 8),
                Text('Your past conversations will appear here.',
                    style: mTextStyle15(fontColor: Colors.white24)),
              ],
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          itemCount:        sessions.length,
          separatorBuilder: (_, __) =>
          const Divider(color: Colors.white12, height: 1),
          itemBuilder: (context, index) {
            final session = sessions[index];
            final time = _dateFormat.format(
              DateTime.fromMillisecondsSinceEpoch(session.updatedAt),
            );

            return Dismissible(
              key:       Key(session.id),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding:   const EdgeInsets.only(right: 20),
                color:     Colors.red.withValues(alpha: 0.7),
                child:     const Icon(Icons.delete_outline, color: Colors.white),
              ),
              confirmDismiss: (_) async {
                return await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    backgroundColor: Colors.grey[900],
                    title: Text('Delete chat?',
                        style: mTextStyle18(fontColor: Colors.white)),
                    content: Text(
                        'This conversation will be permanently deleted.',
                        style: mTextStyle15(fontColor: Colors.white60)),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: Text('Cancel',
                            style: mTextStyle15(fontColor: Colors.white54)),
                      ),
                      TextButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: Text('Delete',
                            style:
                            mTextStyle15(fontColor: Colors.redAccent)),
                      ),
                    ],
                  ),
                );
              },
              onDismissed: (_) => provider.deleteSession(session.id),
              child: ListTile(
                contentPadding: const EdgeInsets.symmetric(
                    vertical: 8, horizontal: 4),
                leading: Container(
                  decoration: BoxDecoration(
                    color: Colors.orange.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(10),
                  child: const Icon(Icons.chat_bubble_outline,
                      color: Colors.orange, size: 22),
                ),
                title: Text(
                  session.title,
                  style:    mTextStyle18(fontColor: Colors.white),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 3),
                    Text(session.preview,
                        style:    mTextStyle15(fontColor: Colors.white38),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 3),
                    Text(time,
                        style: mTextStyle11(
                            fontColor:  Colors.white24,
                            fontWeight: FontWeight.bold)),
                  ],
                ),
                trailing:
                const Icon(Icons.chevron_right, color: Colors.white24),
                onTap: () => _openChat(session: session),
              ),
            );
          },
        );
      },
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Helper widget: small category chip for the Brain Challenge tab
// ─────────────────────────────────────────────────────────────────────────────
class _CategoryChip extends StatelessWidget {
  final IconData icon;
  final String   label;

  const _CategoryChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color:        Colors.white.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.orange, size: 15),
          const SizedBox(width: 6),
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 13)),
        ],
      ),
    );
  }
}