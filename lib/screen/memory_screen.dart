import 'package:chat_bot_app/services/memory_service.dart';
import 'package:chat_bot_app/utils/util_helper.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MemoryScreen  —  full memory management UI
// Open from: profile menu, settings, or AppBar action
// ─────────────────────────────────────────────────────────────────────────────
class MemoryScreen extends StatefulWidget {
  const MemoryScreen({super.key});

  @override
  State<MemoryScreen> createState() => _MemoryScreenState();
}

class _MemoryScreenState extends State<MemoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        title: Row(
          children: [
            const Icon(Icons.memory_outlined, color: Colors.orange, size: 20),
            const SizedBox(width: 8),
            Text('My Memory', style: mTextStyle18(fontColor: Colors.white)),
          ],
        ),
        bottom: TabBar(
          controller:           _tabs,
          indicatorColor:       Colors.orange,
          labelColor:           Colors.orange,
          unselectedLabelColor: Colors.white38,
          tabs: const [
            Tab(icon: Icon(Icons.person_outline),   text: 'Profile'),
            Tab(icon: Icon(Icons.favorite_outline),  text: 'Preferences'),
            Tab(icon: Icon(Icons.history_edu_outlined), text: 'Context'),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline, color: Colors.orange),
            tooltip: 'Add memory',
            onPressed: () => _showAddMemoryDialog(context),
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined, color: Colors.white38),
            tooltip: 'Clear all',
            onPressed: () => _confirmClearAll(context),
          ),
        ],
      ),
      body: Consumer<MemoryService>(
        builder: (context, memoryService, _) {
          return TabBarView(
            controller: _tabs,
            children: [
              _ProfileTab(memoryService: memoryService),
              _MemoryListTab(
                entries:  memoryService.preferenceMemories,
                category: 'preference',
                emptyMsg: 'No preferences saved yet.\nTell ThinkAI what you like!',
              ),
              _MemoryListTab(
                entries:       memoryService.contextMemories,
                category:      'context',
                emptyMsg:      'No context memories yet.\nThey are captured automatically as you chat.',
                showClearBtn:  true,
                onClearAll:    () => memoryService.clearContextMemories(),
              ),
            ],
          );
        },
      ),
    );
  }

  // ── Add memory dialog ──────────────────────────────────────────────────────
  void _showAddMemoryDialog(BuildContext context, {MemoryEntry? editing}) {
    final keyCtrl = TextEditingController(text: editing?.key ?? '');
    final valCtrl = TextEditingController(text: editing?.value ?? '');
    String selectedCategory = editing?.category ?? 'preference';
    bool   isPinned         = editing?.isPinned ?? false;

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: Colors.grey[900],
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text(
            editing == null ? 'Add Memory' : 'Edit Memory',
            style: mTextStyle18(fontColor: Colors.white),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Category selector
                Text('Category', style: mTextStyle11(fontColor: Colors.white54)),
                const SizedBox(height: 6),
                Row(
                  children: ['profile', 'preference', 'context'].map((cat) {
                    final selected = selectedCategory == cat;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setDialogState(() => selectedCategory = cat),
                        child: Container(
                          margin:  const EdgeInsets.only(right: 6),
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          decoration: BoxDecoration(
                            color: selected
                                ? Colors.orange.withOpacity(0.2)
                                : Colors.white10,
                            borderRadius: BorderRadius.circular(8),
                            border: selected
                                ? Border.all(color: Colors.orange, width: 1)
                                : null,
                          ),
                          child: Center(
                            child: Text(
                              _catLabel(cat),
                              style: TextStyle(
                                color:    selected ? Colors.orange : Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // Key field
                Text('Label', style: mTextStyle11(fontColor: Colors.white54)),
                const SizedBox(height: 6),
                _dialogField(keyCtrl, 'e.g. favorite color, location, hobby'),
                const SizedBox(height: 12),

                // Value field
                Text('Value', style: mTextStyle11(fontColor: Colors.white54)),
                const SizedBox(height: 6),
                _dialogField(valCtrl, 'e.g. blue, Lahore, reading'),
                const SizedBox(height: 12),

                // Pin toggle
                GestureDetector(
                  onTap: () => setDialogState(() => isPinned = !isPinned),
                  child: Row(
                    children: [
                      Icon(
                        isPinned ? Icons.push_pin : Icons.push_pin_outlined,
                        color: isPinned ? Colors.orange : Colors.white38,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Pin (always injected into every chat)',
                        style: mTextStyle11(
                            fontColor: isPinned ? Colors.orange : Colors.white54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: mTextStyle15(fontColor: Colors.white38)),
            ),
            TextButton(
              onPressed: () async {
                final k = keyCtrl.text.trim();
                final v = valCtrl.text.trim();
                if (k.isEmpty || v.isEmpty) return;

                final svc = context.read<MemoryService>();
                if (editing != null) await svc.deleteMemory(editing.id);
                await svc.addMemory(
                  category: selectedCategory,
                  key:      k,
                  value:    v,
                  isPinned: isPinned,
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: Text('Save', style: mTextStyle15(fontColor: Colors.orange)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dialogField(TextEditingController ctrl, String hint) {
    return TextField(
      controller: ctrl,
      style: mTextStyle15(fontColor: Colors.white),
      decoration: InputDecoration(
        hintText:  hint,
        hintStyle: mTextStyle11(fontColor: Colors.white24),
        filled:    true,
        fillColor: Colors.black45,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   BorderSide.none,
        ),
      ),
    );
  }

  void _confirmClearAll(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.grey[900],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title:   Text('Clear all memory?', style: mTextStyle18(fontColor: Colors.white)),
        content: Text('This will delete your profile, preferences and all context memories.',
            style: mTextStyle15(fontColor: Colors.white60)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: mTextStyle15(fontColor: Colors.white38)),
          ),
          TextButton(
            onPressed: () async {
              await context.read<MemoryService>().clearAll();
              if (context.mounted) Navigator.pop(context);
            },
            child: Text('Clear All', style: mTextStyle15(fontColor: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  String _catLabel(String cat) {
    switch (cat) {
      case 'profile':    return 'Profile';
      case 'preference': return 'Preference';
      case 'context':    return 'Context';
      default:           return cat;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Profile Tab  —  structured UserProfile form
// ─────────────────────────────────────────────────────────────────────────────
class _ProfileTab extends StatefulWidget {
  final MemoryService memoryService;
  const _ProfileTab({required this.memoryService});

  @override
  State<_ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<_ProfileTab> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _langCtrl;
  late final TextEditingController _occupCtrl;
  late final TextEditingController _intCtrl;
  late String _style;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    final p = widget.memoryService.profile;
    _nameCtrl  = TextEditingController(text: p.name);
    _langCtrl  = TextEditingController(text: p.preferredLanguage);
    _occupCtrl = TextEditingController(text: p.occupation);
    _intCtrl   = TextEditingController(text: p.interests);
    _style     = p.communicationStyle.isEmpty ? 'casual' : p.communicationStyle;

    for (final c in [_nameCtrl, _langCtrl, _occupCtrl, _intCtrl]) {
      c.addListener(() => setState(() => _dirty = true));
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose(); _langCtrl.dispose();
    _occupCtrl.dispose(); _intCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await widget.memoryService.updateProfile(UserProfile(
      name:               _nameCtrl.text.trim(),
      preferredLanguage:  _langCtrl.text.trim(),
      occupation:         _occupCtrl.text.trim(),
      interests:          _intCtrl.text.trim(),
      communicationStyle: _style,
    ));
    setState(() => _dirty = false);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:         Text('Profile saved!', style: mTextStyle15(fontColor: Colors.white)),
          backgroundColor: Colors.orange.withOpacity(0.85),
          duration:        const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Header ──
        _sectionHeader('Personal Info', Icons.person_outline, Colors.blue.shade300),
        const SizedBox(height: 12),

        _profileField(_nameCtrl,  'Your name',       Icons.badge_outlined),
        _profileField(_occupCtrl, 'Occupation',       Icons.work_outline),
        _profileField(_intCtrl,   'Interests & hobbies', Icons.interests_outlined),
        _profileField(_langCtrl,  'Preferred reply language', Icons.language_outlined),

        const SizedBox(height: 20),
        _sectionHeader('Communication Style', Icons.chat_outlined, Colors.orange),
        const SizedBox(height: 12),

        // Style selector
        Row(
          children: ['casual', 'formal', 'technical'].map((s) {
            final sel = _style == s;
            return Expanded(
              child: GestureDetector(
                onTap: () => setState(() { _style = s; _dirty = true; }),
                child: Container(
                  margin:  const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: sel
                        ? Colors.orange.withOpacity(0.2)
                        : Colors.white.withOpacity(0.05),
                    borderRadius: BorderRadius.circular(10),
                    border: sel
                        ? Border.all(color: Colors.orange)
                        : Border.all(color: Colors.white12),
                  ),
                  child: Column(
                    children: [
                      Icon(_styleIcon(s),
                          color: sel ? Colors.orange : Colors.white38,
                          size: 20),
                      const SizedBox(height: 4),
                      Text(
                        _cap(s),
                        style: TextStyle(
                          color:    sel ? Colors.orange : Colors.white38,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),

        const SizedBox(height: 28),

        // Save button
        ElevatedButton.icon(
          onPressed: _dirty ? _save : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.orange,
            disabledBackgroundColor: Colors.white12,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          icon:  const Icon(Icons.save_outlined, color: Colors.white),
          label: Text(
            _dirty ? 'Save Profile' : 'Profile Saved',
            style: mTextStyle15(fontColor: Colors.white, fontWeight: FontWeight.bold),
          ),
        ),

        const SizedBox(height: 16),

        // Info card
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color:        Colors.orange.withOpacity(0.07),
            borderRadius: BorderRadius.circular(12),
            border:       Border.all(color: Colors.orange.withOpacity(0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, color: Colors.orange, size: 16),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'ThinkAI uses this profile to personalise every response. '
                      'Your name and occupation are automatically detected from chats too.',
                  style: mTextStyle11(fontColor: Colors.orange),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _profileField(
      TextEditingController ctrl, String label, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: ctrl,
        style: mTextStyle15(fontColor: Colors.white),
        decoration: InputDecoration(
          labelText:     label,
          labelStyle:    mTextStyle11(fontColor: Colors.white38),
          prefixIcon:    Icon(icon, color: Colors.white24, size: 18),
          filled:        true,
          fillColor:     Colors.white.withOpacity(0.05),
          contentPadding: const EdgeInsets.symmetric(
              horizontal: 12, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:   BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide:   const BorderSide(color: Colors.orange, width: 1),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Row(
      children: [
        Icon(icon, color: color, size: 16),
        const SizedBox(width: 6),
        Text(title, style: mTextStyle15(fontColor: color, fontWeight: FontWeight.bold)),
      ],
    );
  }

  IconData _styleIcon(String s) {
    switch (s) {
      case 'formal':    return Icons.business_outlined;
      case 'technical': return Icons.code_outlined;
      default:          return Icons.emoji_emotions_outlined;
    }
  }

  String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

// ─────────────────────────────────────────────────────────────────────────────
// MemoryListTab  —  shows preference or context entries
// ─────────────────────────────────────────────────────────────────────────────
class _MemoryListTab extends StatelessWidget {
  final List<MemoryEntry> entries;
  final String            category;
  final String            emptyMsg;
  final bool              showClearBtn;
  final VoidCallback?     onClearAll;

  const _MemoryListTab({
    required this.entries,
    required this.category,
    required this.emptyMsg,
    this.showClearBtn = false,
    this.onClearAll,
  });

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                category == 'preference'
                    ? Icons.favorite_outline
                    : Icons.history_edu_outlined,
                size:  52,
                color: Colors.white12,
              ),
              const SizedBox(height: 16),
              Text(emptyMsg,
                  textAlign: TextAlign.center,
                  style: mTextStyle15(fontColor: Colors.white38)),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        if (showClearBtn && entries.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${entries.length} memories',
                    style: mTextStyle11(fontColor: Colors.white38)),
                TextButton.icon(
                  onPressed: onClearAll,
                  icon:  const Icon(Icons.delete_sweep_outlined,
                      color: Colors.redAccent, size: 16),
                  label: Text('Clear Context',
                      style: mTextStyle11(fontColor: Colors.redAccent)),
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.separated(
            padding:          const EdgeInsets.all(12),
            itemCount:        entries.length,
            separatorBuilder: (_, __) =>
            const Divider(color: Colors.white10, height: 1),
            itemBuilder: (context, i) => _MemoryTile(entry: entries[i]),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// MemoryTile  —  swipe-to-delete + pin toggle
// ─────────────────────────────────────────────────────────────────────────────
class _MemoryTile extends StatelessWidget {
  final MemoryEntry entry;
  const _MemoryTile({required this.entry});

  @override
  Widget build(BuildContext context) {
    final svc = context.read<MemoryService>();

    return Dismissible(
      key:       Key(entry.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding:   const EdgeInsets.only(right: 20),
        color:     Colors.red.withOpacity(0.6),
        child:     const Icon(Icons.delete_outline, color: Colors.white),
      ),
      onDismissed: (_) => svc.deleteMemory(entry.id),
      child: ListTile(
        contentPadding:
        const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color:  entry.color.withOpacity(0.15),
            shape:  BoxShape.circle,
          ),
          child: Icon(entry.icon, color: entry.color, size: 18),
        ),
        title: Text(entry.key,
            style: mTextStyle15(fontColor: Colors.white70)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(entry.value,
                style: mTextStyle18(
                    fontColor: Colors.white,
                    fontWeight: FontWeight.bold)),
            const SizedBox(height: 2),
            Text(
              _timeAgo(entry.savedAt),
              style: mTextStyle11(fontColor: Colors.white24),
            ),
          ],
        ),
        trailing: GestureDetector(
          onTap: () => svc.togglePin(entry.id),
          child: Padding(
            padding: const EdgeInsets.all(8.0),
            child: Icon(
              entry.isPinned ? Icons.push_pin : Icons.push_pin_outlined,
              color: entry.isPinned ? Colors.orange : Colors.white24,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1)  return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours   < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}