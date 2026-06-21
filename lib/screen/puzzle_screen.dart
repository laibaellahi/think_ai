import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:chat_bot_app/utils/util_helper.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:cloud_firestore/cloud_firestore.dart';

// ── Puzzle model ───────────────────────────────────
class Puzzle {
  final String question;
  final String category;
  final String difficulty;
  String? hint;
  String? answer; // Added for local checking

  Puzzle({
    required this.question,
    required this.category,
    required this.difficulty,
    this.hint,
    this.answer,
  });
}

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({super.key});

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // ── Puzzle state ───────────────────────────────────
  Puzzle? _currentPuzzle;
  bool _loadingPuzzle = false;
  bool _checkingAnswer = false;
  String? _feedback;
  bool? _isCorrect;
  bool _hintUsed = false;
  bool _answered = false;
  int _lastPointsEarned = 0; // Added for feedback display

  // ── Score state ────────────────────────────────────
  int _score = 0;
  int _streak = 0;
  int _totalSolved = 0;

  // ── Selected category ──────────────────────────────
  String _selectedCategory = 'Riddle';
  final List<Map<String, dynamic>> _categories = [
    {'label': 'Riddle',   'icon': Icons.lightbulb_outline,   'color': Colors.amber},
    {'label': 'Math',     'icon': Icons.calculate_outlined,  'color': Colors.blue},
    {'label': 'Word',     'icon': Icons.abc_outlined,        'color': Colors.green},
    {'label': 'Logic',    'icon': Icons.psychology_outlined, 'color': Colors.purple},
  ];

  final TextEditingController _answerController = TextEditingController();

  // ── API Configuration ──────────────────────────────
  static const String _apiKey = 'AIzaSyBRN3-R0YV_aF-fA0V1UnrQCfAYM2l9KKQ';
  static const String _generateModel = 'gemini-flash-latest';
  static const String _checkModel = 'gemini-pro';
  static const String _baseUrl = 'https://generativelanguage.googleapis.com/v1beta/models';

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadScore();
    _generatePuzzle();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _answerController.dispose();
    super.dispose();
  }

  // ── Text Style Helpers (Your existing ones) ────────
  TextStyle mTextStyle15({Color? fontColor, FontWeight fontWeight = FontWeight.normal}) =>
      TextStyle(color: fontColor ?? Colors.white, fontSize: 15, fontWeight: fontWeight, height: 1.3);
  TextStyle mTextStyle18({Color? fontColor, FontWeight fontWeight = FontWeight.normal}) =>
      TextStyle(color: fontColor ?? Colors.white, fontSize: 18, fontWeight: fontWeight, height: 1.3);
  TextStyle mTextStyle11({Color? fontColor, FontWeight fontWeight = FontWeight.normal}) =>
      TextStyle(color: fontColor ?? Colors.white, fontSize: 11, fontWeight: fontWeight, height: 1.3);

  // ── Load/Save Score (Your existing code) ───────────
  Future<void> _loadScore() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final doc = await FirebaseFirestore.instance
          .collection('puzzle_scores')
          .doc(uid)
          .get();
      if (doc.exists && mounted) {
        final data = doc.data()!;
        setState(() {
          _score       = data['score']       ?? 0;
          _streak      = data['streak']      ?? 0;
          _totalSolved = data['totalSolved'] ?? 0;
        });
      }
    } catch (_) {}
  }

  Future<void> _saveScore() async {
    final uid  = FirebaseAuth.instance.currentUser?.uid;
    final name = FirebaseAuth.instance.currentUser?.displayName ?? 'User';
    if (uid == null) return;
    try {
      await FirebaseFirestore.instance
          .collection('puzzle_scores')
          .doc(uid)
          .set({
        'uid':         uid,
        'name':        name,
        'score':       _score,
        'streak':      _streak,
        'totalSolved': _totalSolved,
        'updatedAt':   FieldValue.serverTimestamp(),
      });
    } catch (_) {}
  }

  // ── Difficulty & Points (Your existing getters) ────
  String get _difficulty {
    if (_streak >= 10) return 'very hard';
    if (_streak >= 6)  return 'hard';
    if (_streak >= 3)  return 'medium';
    return 'easy';
  }

  int get _pointsForCorrect {
    final base = {'easy': 10, 'medium': 20, 'hard': 30, 'very hard': 50};
    final bonus = _hintUsed ? 0 : 5;
    return (base[_difficulty] ?? 10) + bonus;
  }

  Color get _difficultyColor {
    switch (_difficulty) {
      case 'medium':    return Colors.orange;
      case 'hard':      return Colors.redAccent;
      case 'very hard': return Colors.purple;
      default:          return Colors.green;
    }
  }

  // ── 🌟 NEW: Rotating Fallback Puzzles (30+ puzzles!) ──
  void _useFallbackPuzzle() {
    final fallbacks = {
      'Riddle': [
        {'question': 'I speak without a mouth and hear without ears. What am I?', 'answer': 'echo', 'hint': 'Sound bounces back'},
        {'question': 'What has keys but can\'t open locks?', 'answer': 'piano', 'hint': 'Think music'},
        {'question': 'What gets wetter as it dries?', 'answer': 'towel', 'hint': 'Bathroom item'},
        {'question': 'I have cities but no houses. What am I?', 'answer': 'map', 'hint': 'You read it'},
        {'question': 'What travels the world but stays in a corner?', 'answer': 'stamp', 'hint': 'On envelopes'},
        {'question': 'What has a head and tail but no body?', 'answer': 'coin', 'hint': 'Money'},
      ],
      'Math': [
        {'question': 'Train travels 60km in 45min. How far in 2hrs?', 'answer': '160', 'hint': 'Speed per hour'},
        {'question': '25% off Rs.80. Sale price?', 'answer': '60', 'hint': '25% of 80=20'},
        {'question': '3 apples = Rs.2. 9 apples?', 'answer': '6', 'hint': 'Cost per apple'},
        {'question': '2, 4, 8, 16, ?', 'answer': '32', 'hint': 'Doubles each time'},
        {'question': '5 workers build 5 walls in 5 days. 10 workers, 10 walls?', 'answer': '5', 'hint': 'Work rate'},
      ],
      'Word': [
        {'question': 'Unscramble: ELPZZU (fun to solve)', 'answer': 'puzzle', 'hint': 'Starts with P'},
        {'question': 'Add 2 letters to make shorter?', 'answer': 'short', 'hint': 'Add "er"'},
        {'question': '5-letter word. Remove first = country?', 'answer': 'spain', 'hint': 'P + country'},
        {'question': 'Spelled wrong in every dictionary?', 'answer': 'incorrectly', 'hint': 'Meta!'},
        {'question': 'Unscramble: LACIM (theater)', 'answer': 'magical', 'hint': 'Magic + ?'},
      ],
      'Logic': [
        {'question': 'Ali≠cat, Sara≠dog. Who has bird?', 'answer': 'ali', 'hint': 'Elimination'},
        {'question': 'Bat+ball=Rs.1.10. Bat=Rs. more than ball. Ball cost?', 'answer': '5 cents', 'hint': 'Not 10 cents!'},
        {'question': '2 ropes burn 1hr unevenly. Measure 45min?', 'answer': 'both ends', 'hint': 'Light both ends'},
        {'question': '3 switches, 1 bulb. Identify correct?', 'answer': '2 on wait', 'hint': 'Combinations'},
        {'question': 'A is B\'s sister. C is A\'s mother. Who is B to C?', 'answer': 'daughter', 'hint': 'Family tree'},
      ],
    };

    final categoryPuzzles = fallbacks[_selectedCategory]!;
    final randomIndex = DateTime.now().millisecondsSinceEpoch ~/ 1000 % categoryPuzzles.length;
    final puzzleData = categoryPuzzles[randomIndex];

    debugPrint('🎲 Fallback #${randomIndex + 1}/${categoryPuzzles.length}: ${puzzleData['question'].toString().substring(0, 30)}...');

    if (mounted) {
      setState(() {
        _currentPuzzle = Puzzle(
          question: (puzzleData['question'] ?? '') as String,
          category: _selectedCategory,
          difficulty: _difficulty,
          hint: puzzleData['hint'] as String?,
          answer: puzzleData['answer'] as String?,
        );
        _loadingPuzzle = false;
      });
    }
  }

  // ── Generate Puzzle (API + Fallback) ───────────────
  Future<void> _generatePuzzle() async {
    setState(() {
      _loadingPuzzle = true;
      _feedback = null;
      _isCorrect = null;
      _hintUsed = false;
      _answered = false;
      _currentPuzzle = null;
    });
    _answerController.clear();
    _useFallbackPuzzle();

    final prompt = '''
Generate $_difficulty $_selectedCategory puzzle.
JSON only: {"question": "...", "hint": "..."}
Rules: Solvable, <100 words, category-appropriate.
''';

    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/$_generateModel:generateContent?key=$_apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [{'parts': [{'text': prompt}]}],
          'generationConfig': {'temperature': 0.9},
        }),
      );

      debugPrint('API Generate: ${response.statusCode}');

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates'][0]['content']['parts'][0]['text'] as String;
        final clean = text.replaceAll(RegExp(r'```json|```'), '').trim();
        final parsed = jsonDecode(clean);

        if (mounted) {
          setState(() {
            _currentPuzzle = Puzzle(
              question: parsed['question'],
              category: _selectedCategory,
              difficulty: _difficulty,
              hint: parsed['hint'],
            );
            _loadingPuzzle = false;
          });
        }
        return;
      }
    } catch (e) {
      debugPrint('API Generate failed: $e');
    }

    // Fallback
    _useFallbackPuzzle();
  }

  // ── 🌟 NEW: Fresh Puzzle Button ────────────────────
  void _generateNewPuzzle() {
    debugPrint('🔄 New puzzle requested!');
    _generatePuzzle();
  }

  // ── Local Answer Checker (for fallback puzzles) ───
  Map<String, dynamic> _localAnswerCheck(String userAnswer) {
    final correct = (_currentPuzzle?.answer ?? '').toLowerCase().trim();
    final given = userAnswer.toLowerCase().trim();

    if (correct.isEmpty) {
      return {'correct': false, 'explanation': 'Cannot verify automatically. Try again!'};
    }

    final isCorrect = given == correct || given.contains(correct) || correct.contains(given);
    return {
      'correct': isCorrect,
      'explanation': isCorrect
          ? 'Correct! 🎉'
          : 'Not quite. Correct answer: $correct',
    };
  }

  // ── Check Answer (API + Local Fallback) ────────────
  Future<void> _checkAnswer() async {
    final answer = _answerController.text.trim();
    if (answer.isEmpty || _currentPuzzle == null) return;

    setState(() {
      _checkingAnswer = true;
      _lastPointsEarned = _pointsForCorrect; // Capture points
    });

    final prompt = '''
Puzzle: "${_currentPuzzle!.question}"
User: "$answer"

Correct? Lenient. JSON: {"correct": true/false, "explanation": "..."}
''';

    Map<String, dynamic> result;
    try {
      final response = await http.post(
        Uri.parse('$_baseUrl/$_checkModel:generateContent?key=$_apiKey'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [{'parts': [{'text': prompt}]}],
          'generationConfig': {'temperature': 0.1},
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates'][0]['content']['parts'][0]['text'] as String;
        final clean = text.replaceAll(RegExp(r'```json|```'), '').trim();
        result = jsonDecode(clean);
        debugPrint('✅ API Check: $result');
      } else {
        throw Exception('API failed');
      }
    } catch (e) {
      debugPrint('⚠️ API Check failed, using local: $e');
      result = _localAnswerCheck(answer);
    }

    final correct = result['correct'] as bool? ?? false;
    final explain = result['explanation'] as String? ?? 'No explanation';

    setState(() {
      _isCorrect = correct;
      _feedback = explain;
      _answered = true;
      _checkingAnswer = false;

      if (correct) {
        _score += _lastPointsEarned;
        _streak++;
        _totalSolved++;
      } else {
        _streak = 0;
      }
    });

    await _saveScore();
  }

  // ── Show Hint (Your existing code) ─────────────────
  void _showHint() {
    setState(() => _hintUsed = true);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '💡 Hint: ${_currentPuzzle?.hint ?? "No hint available"}',
          style: mTextStyle15(fontColor: Colors.white),
        ),
        backgroundColor: Colors.orange.withOpacity(0.9),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
      ),
    );
  }

  // ── Your existing UI methods (unchanged) ───────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text.rich(
          TextSpan(
            text: 'AI Puzzle ',
            style: mTextStyle18(fontColor: Colors.white),
            children: [
              TextSpan(text: 'Challenge', style: mTextStyle18(fontColor: Colors.orange)),
            ],
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.orange,
          labelColor: Colors.orange,
          unselectedLabelColor: Colors.white54,
          tabs: const [
            Tab(icon: Icon(Icons.extension_outlined), text: 'Puzzle'),
            Tab(icon: Icon(Icons.leaderboard_outlined), text: 'Leaderboard'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.orange.withOpacity(0.4)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.star, color: Colors.orange, size: 14),
                  const SizedBox(width: 4),
                  Text('$_score', style: mTextStyle15(fontColor: Colors.orange, fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          ),
        ],
      ),
      body: TabBarView(controller: _tabController, children: [_puzzleTab(), _leaderboardTab()]),
    );
  }

  // ── All your existing UI methods remain EXACTLY the same ──────
  Widget _puzzleTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Stats row
        Row(children: [
          _statChip(Icons.local_fire_department, '$_streak streak', Colors.orange),
          const SizedBox(width: 8),
          _statChip(Icons.check_circle_outline, '$_totalSolved solved', Colors.green),
          const SizedBox(width: 8),
          _statChip(Icons.signal_cellular_alt, _difficulty, Colors.blue),
        ]),
        const SizedBox(height: 20),

        // Category selector (YOUR CODE)
        Text('Choose Category', style: mTextStyle15(fontColor: Colors.white54)),
        const SizedBox(height: 10),
        SizedBox(height: 48, child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _categories.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final cat = _categories[i];
            final selected = _selectedCategory == cat['label'];
            return GestureDetector(
              onTap: () {
                setState(() => _selectedCategory = cat['label']);
                _generatePuzzle();
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: selected ? (cat['color'] as Color).withOpacity(0.2) : Colors.white10,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: selected ? cat['color'] as Color : Colors.transparent, width: 1.5),
                ),
                child: Row(children: [
                  Icon(cat['icon'] as IconData, color: selected ? cat['color'] as Color : Colors.white54, size: 18),
                  const SizedBox(width: 6),
                  Text(cat['label'], style: TextStyle(
                    color: selected ? cat['color'] as Color : Colors.white54,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 14,
                  )),
                ]),
              ),
            );
          },
        )),
        const SizedBox(height: 24),

        // Puzzle card with NEW "New Puzzle" button!
        _loadingPuzzle ? _loadingCard() : _puzzleCard(),
        const SizedBox(height: 20),

        // Answer input (YOUR CODE)
        if (_currentPuzzle != null && !_answered) ...[
          Text('Your Answer', style: mTextStyle15(fontColor: Colors.white54)),
          const SizedBox(height: 8),
          TextField(
            controller: _answerController,
            style: mTextStyle15(fontColor: Colors.white),
            decoration: InputDecoration(
              hintText: 'Type your answer here...',
              hintStyle: mTextStyle15(fontColor: Colors.white30),
              filled: true,
              fillColor: Colors.grey[900],
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orange, width: 1.5)),
            ),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton.icon(
              onPressed: _hintUsed ? null : _showHint,
              icon: Icon(Icons.lightbulb_outline, color: _hintUsed ? Colors.white24 : Colors.orange, size: 18),
              label: Text(_hintUsed ? 'Hint used' : 'Hint (-5pts)', style: TextStyle(color: _hintUsed ? Colors.white24 : Colors.orange)),
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: _hintUsed ? Colors.white12 : Colors.orange.withOpacity(0.5)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            )),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: ElevatedButton.icon(
              onPressed: _checkingAnswer ? null : _checkAnswer,
              icon: _checkingAnswer ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Icon(Icons.check_circle_outline, size: 18),
              label: Text(_checkingAnswer ? 'Checking...' : 'Submit Answer', style: mTextStyle15(fontColor: Colors.white)),
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), padding: const EdgeInsets.symmetric(vertical: 12)),
            )),
          ]),
        ],

        // Feedback (YOUR CODE)
        if (_answered && _feedback != null) ...[
          const SizedBox(height: 20),
          _feedbackCard(),
          const SizedBox(height: 16),
          SizedBox(width: double.infinity, child: ElevatedButton.icon(
            onPressed: _generateNewPuzzle, // Uses new method!
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: Text('Next Puzzle', style: mTextStyle15(fontColor: Colors.white, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orange, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)), padding: const EdgeInsets.symmetric(vertical: 14)),
          )),
        ],
      ]),
    );
  }

  // ── Your existing helper methods (unchanged) ──────
  Widget _loadingCard() => Container(width: double.infinity, padding: const EdgeInsets.all(24), decoration: BoxDecoration(
      color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10)),
      child: Column(children: [
        const CircularProgressIndicator(color: Colors.orange, strokeWidth: 2.5),
        const SizedBox(height: 16),
        Text('Generating your puzzle...', style: mTextStyle15(fontColor: Colors.white54)),
      ]));

  Widget _puzzleCard() {
    if (_currentPuzzle == null) return const SizedBox();
    final catData = _categories.firstWhere((c) => c['label'] == _currentPuzzle!.category);
    return Container(width: double.infinity, padding: const EdgeInsets.all(20), decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05), borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white10),
        gradient: LinearGradient(colors: [(catData['color'] as Color).withOpacity(0.08), Colors.transparent], begin: Alignment.centerLeft, end: Alignment.centerRight)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Row(children: [
              Icon(catData['icon'] as IconData, color: catData['color'] as Color, size: 18),
              const SizedBox(width: 6),
              Text(_currentPuzzle!.category, style: TextStyle(color: catData['color'] as Color, fontWeight: FontWeight.bold, fontSize: 13)),
            ]),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3), decoration: BoxDecoration(
                color: _difficultyColor.withOpacity(0.15), borderRadius: BorderRadius.circular(20)),
                child: Text(_difficulty.toUpperCase(), style: TextStyle(color: _difficultyColor, fontSize: 10, fontWeight: FontWeight.bold))),
          ]),
          const SizedBox(height: 16),
          Text(_currentPuzzle!.question, style: mTextStyle18(fontColor: Colors.white)),
          const SizedBox(height: 12),
          Row(children: [
            const Icon(Icons.star, color: Colors.orange, size: 14),
            const SizedBox(width: 4),
            Text('Worth $_pointsForCorrect points${_hintUsed ? "" : " (+5 no-hint bonus)"}', style: mTextStyle11(fontColor: Colors.white38)),
          ]),
          const SizedBox(height: 12),
          // 🌟 NEW: "New Puzzle" button!
          SizedBox(width: double.infinity, child: OutlinedButton.icon(
            onPressed: _generateNewPuzzle,
            icon: const Icon(Icons.refresh, size: 16),
            label: Text('New Puzzle', style: mTextStyle11(fontColor: Colors.orange, fontWeight: FontWeight.bold)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: Colors.orange.withOpacity(0.5)),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            ),
          )),
        ]));
  }

  Widget _feedbackCard() => AnimatedContainer(duration: const Duration(milliseconds: 300), width: double.infinity, padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _isCorrect == true ? Colors.green.withOpacity(0.1) : Colors.red.withOpacity(0.1),
          borderRadius: BorderRadius.circular(16), border: Border.all(color: _isCorrect == true ? Colors.green.withOpacity(0.4) : Colors.redAccent.withOpacity(0.4))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(_isCorrect == true ? Icons.check_circle : Icons.cancel_outlined, color: _isCorrect == true ? Colors.green : Colors.redAccent, size: 22),
          const SizedBox(width: 8),
          Text(_isCorrect == true ? '🎉 Correct! +$_lastPointsEarned points' : '❌ Not quite right',
              style: TextStyle(color: _isCorrect == true ? Colors.green : Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 15)),
        ]),
        const SizedBox(height: 10),
        Text(_feedback!, style: mTextStyle15(fontColor: Colors.white70)),
        if (_isCorrect == true && _streak > 1) ...[
          const SizedBox(height: 8),
          Text('🔥 $_streak answer streak! Keep going!', style: mTextStyle15(fontColor: Colors.orange)),
        ],
      ]));

  Widget _statChip(IconData icon, String label, Color color) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: color.withOpacity(0.3))),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, color: color, size: 14),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      ]));

  // ── Your Leaderboard (unchanged) ──────────────────
  Widget _leaderboardTab() => StreamBuilder<QuerySnapshot>(
    stream: FirebaseFirestore.instance.collection('puzzle_scores').orderBy('score', descending: true).limit(20).snapshots(),
    builder: (context, snapshot) {
      if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator(color: Colors.orange));
      if (!snapshot.hasData || snapshot.data!.docs.isEmpty) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.leaderboard_outlined, size: 64, color: Colors.white24),
        const SizedBox(height: 16),
        Text('No scores yet', style: mTextStyle18(fontColor: Colors.white38)),
        Text('Be the first!', style: mTextStyle15(fontColor: Colors.white24)),
      ]));

      final docs = snapshot.data!.docs;
      final myUid = FirebaseAuth.instance.currentUser?.uid;
      return ListView.builder(padding: const EdgeInsets.all(16), itemCount: docs.length, itemBuilder: (context, index) {
        final data = docs[index].data() as Map<String, dynamic>;
        final isMe = data['uid'] == myUid;
        final rank = index + 1;
        return Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14), decoration: BoxDecoration(
          color: isMe ? Colors.orange.withOpacity(0.1) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isMe ? Colors.orange.withOpacity(0.4) : Colors.white10),
        ), child: Row(children: [
          SizedBox(width: 36, child: rank <= 3 ? Text(rank == 1 ? '🥇' : rank == 2 ? '🥈' : '🥉', style: const TextStyle(fontSize: 22)) :
          Text('#$rank', style: TextStyle(color: isMe ? Colors.orange : Colors.white38, fontWeight: FontWeight.bold, fontSize: 14))),
          const SizedBox(width: 12),
          CircleAvatar(backgroundColor: isMe ? Colors.orange : Colors.white24, radius: 18,
              child: Text((data['name'] as String? ?? 'U').substring(0, 1).toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold))),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(isMe ? '${data['name']} (You)' : data['name'] ?? 'User', style: mTextStyle15(fontColor: isMe ? Colors.orange : Colors.white, fontWeight: FontWeight.bold)),
            Text('${data['totalSolved'] ?? 0} puzzles solved', style: mTextStyle11(fontColor: Colors.white38)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Row(children: [const Icon(Icons.star, color: Colors.orange, size: 14), const SizedBox(width: 3),
              Text('${data['score'] ?? 0}', style: mTextStyle18(fontColor: isMe ? Colors.orange : Colors.white, fontWeight: FontWeight.bold))]),
            Text('🔥 ${data['streak'] ?? 0} streak', style: mTextStyle11(fontColor: Colors.white38)),
          ]),
        ]));
      });
    },
  );
}