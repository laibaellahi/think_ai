import 'package:animated_text_kit/animated_text_kit.dart';
import 'package:chat_bot_app/model/chat_session_model.dart';
import 'package:chat_bot_app/model/message_model.dart';
import 'package:chat_bot_app/provider/msg_provider.dart';
import 'package:chat_bot_app/services/sentiment_service.dart';
import 'package:chat_bot_app/services/smart_reply_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import '../utils/util_helper.dart';

class ChatScreen extends StatefulWidget {
  final String? query;
  final ChatSession? session;

  const ChatScreen({super.key, this.query, this.session});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final TextEditingController chatBoxController = TextEditingController();
  final DateFormat dateFormat = DateFormat().add_jm();

  // ── Voice fields ──────────────────────────────────────────────────────────
  final stt.SpeechToText _speech = stt.SpeechToText();
  bool _isListening    = false;
  bool _speechAvailable = false;

  // ── ML: Smart Reply ───────────────────────────────────────────────────────
  final SmartReplyService _smartReplyService = SmartReplyService();
  List<String> _suggestions = [];
  bool _loadingSuggestions = false;

  // ✅ FIXED: Prevent multiple suggestion updates (stops blinking!)
  int _lastBotMessageCount = 0;
  bool _suggestionUpdateScheduled = false;

  @override
  void initState() {
    super.initState();
    _initSpeech();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = context.read<MessageProvider>();
      if (widget.session != null) {
        provider.openSession(widget.session!);
        // Load suggestions for resumed session
        _updateSuggestions(provider.listMessage);
      } else if (widget.query != null && widget.query!.isNotEmpty) {
        provider.startNewSession();
        provider.sendMessage(message: widget.query!);
      } else {
        provider.startNewSession();
      }
    });
  }

  // ── Speech initialisation ─────────────────────────────────────────────────
  Future<void> _initSpeech() async {
    _speechAvailable = await _speech.initialize(
      onError: (e) => setState(() => _isListening = false),
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          setState(() => _isListening = false);
        }
      },
    );
    setState(() {});
  }

  // ── Toggle mic ────────────────────────────────────────────────────────────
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
            chatBoxController.text = result.recognizedWords;
            chatBoxController.selection = TextSelection.fromPosition(
              TextPosition(offset: chatBoxController.text.length),
            );
          });
        },
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        localeId: 'en_US',
      );
    }
  }

  // ── ML: fetch smart reply suggestions after bot responds ─────────────────
  Future<void> _updateSuggestions(List<MessageModel> messages) async {
    if (messages.isEmpty || !mounted) return;

    setState(() => _loadingSuggestions = true);
    try {
      final results = await _smartReplyService.getSuggestions(messages);
      if (mounted) {
        setState(() {
          _suggestions = results;
          _suggestionUpdateScheduled = false;  // ✅ Reset flag
        });
      }
    } catch (_) {
      if (mounted) setState(() {
        _suggestions = [];
        _suggestionUpdateScheduled = false;  // ✅ Reset flag
      });
    } finally {
      if (mounted) setState(() => _loadingSuggestions = false);
    }
  }

  // ── Send a message (clears suggestions until next reply) ─────────────────
  void _sendMessage(String text) {
    if (text.trim().isEmpty) return;
    if (_isListening) {
      _speech.stop();
      setState(() => _isListening = false);
    }
    setState(() {
      _suggestions = [];
      _lastBotMessageCount = 0;  // ✅ Reset counter
    });
    context.read<MessageProvider>().sendMessage(message: text.trim());
    chatBoxController.clear();
  }

  @override
  void dispose() {
    _speech.stop();
    chatBoxController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Consumer<MessageProvider>(
          builder: (_, provider, __) {
            final title = provider.activeSession?.title ?? 'Chatbot';
            return Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Image.asset("assets/icon/robot.png", height: 30),
                Flexible(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: mTextStyle18(fontColor: Colors.white),
                  ),
                ),
              ],
            );
          },
        ),
        leading: Padding(
          padding: const EdgeInsets.all(4.0),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.orange.shade200.withOpacity(0.1),
              borderRadius: BorderRadius.circular(100),
            ),
            child: IconButton(
              icon: const Icon(Icons.arrow_back_rounded),
              onPressed: () {
                context.read<MessageProvider>().closeActiveSession();
                Navigator.pop(context);
              },
            ),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12.0),
            child: Container(
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(100),
              ),
              child: IconButton(
                icon: const Icon(Icons.delete_outline_rounded),
                tooltip: "Delete this chat",
                onPressed: () async {
                  final provider = context.read<MessageProvider>();
                  final sessionId = provider.activeSession?.id;
                  if (sessionId == null) return;

                  final confirmed = await showDialog<bool>(
                    context: context,
                    builder: (_) => AlertDialog(
                      backgroundColor: Colors.grey[900],
                      title: Text("Delete chat?",
                          style: mTextStyle18(fontColor: Colors.white)),
                      content: Text(
                          "This conversation will be permanently deleted.",
                          style: mTextStyle15(fontColor: Colors.white60)),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: Text("Cancel",
                              style: mTextStyle15(fontColor: Colors.white54)),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context, true),
                          child: Text("Delete",
                              style: mTextStyle15(fontColor: Colors.redAccent)),
                        ),
                      ],
                    ),
                  );
                  if (confirmed == true && context.mounted) {
                    await provider.deleteSession(sessionId);
                    if (context.mounted) Navigator.pop(context);
                  }
                },
              ),
            ),
          ),
        ],
      ),

      body: Column(
        children: [
          // ── CHAT LIST ──────────────────────────────────────────────────────
          Expanded(
            child: Consumer<MessageProvider>(
              builder: (_, provider, __) {
                final listMsg = provider.listMessage;
                final loading = provider.isLoading;

                // ✅ FIXED: Smart logic - only trigger ONCE per new BOT message
                if (!loading &&
                    listMsg.isNotEmpty &&
                    listMsg.last.sendId != 0 &&  // Bot message
                    listMsg.length > _lastBotMessageCount &&  // New message
                    _suggestions.isEmpty &&
                    !_loadingSuggestions &&
                    !_suggestionUpdateScheduled) {

                  _lastBotMessageCount = listMsg.length;
                  _suggestionUpdateScheduled = true;

                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    _updateSuggestions(listMsg);
                  });
                }

                if (listMsg.isEmpty && !loading) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset("assets/icon/robot.png",
                            height: 64,
                            opacity: const AlwaysStoppedAnimation(0.3)),
                        const SizedBox(height: 12),
                        Text("Ask me anything!",
                            style: mTextStyle18(fontColor: Colors.white30)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  reverse: true,
                  itemCount: listMsg.length + (loading ? 1 : 0),
                  itemBuilder: (context, index) {
                    if (loading && index == 0) return _typingBubble();
                    final msgIndex = loading ? index - 1 : index;
                    final msg = listMsg[msgIndex];
                    return msg.sendId == 0
                        ? userChatBox(msg)
                        : botChatBox(msg, msgIndex);
                  },
                );
              },
            ),
          ),

          // ── ML: SMART REPLY CHIPS ──────────────────────────────────────────
          _buildSmartReplySuggestions(),

          // ── INPUT BOX ─────────────────────────────────────────────────────
          Consumer<MessageProvider>(
            builder: (_, provider, __) {
              return Padding(
                padding: const EdgeInsets.all(8.0),
                child: TextField(
                  controller: chatBoxController,
                  enabled: !provider.isLoading && !_isListening,
                  style: mTextStyle18(fontColor: Colors.white70),
                  decoration: InputDecoration(
                    prefixIcon: GestureDetector(
                      onTap: provider.isLoading ? null : _toggleListening,
                      child: Icon(
                        _isListening ? Icons.mic : Icons.mic_none,
                        color: _isListening ? Colors.orange : Colors.white54,
                      ),
                    ),
                    suffixIcon: InkWell(
                      onTap: provider.isLoading
                          ? null
                          : () => _sendMessage(chatBoxController.text),
                      child: Icon(
                        Icons.send,
                        color: provider.isLoading
                            ? Colors.orange.withOpacity(0.3)
                            : Colors.orange,
                      ),
                    ),
                    hintText: _isListening
                        ? "Listening..."
                        : provider.isLoading
                        ? "Chatbot is typing..."
                        : "Write a question!",
                    hintStyle: mTextStyle18(
                      fontColor:
                      _isListening ? Colors.orange : Colors.white38,
                    ),
                    filled: true,
                    fillColor: Colors.grey[900],
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(21),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(21),
                      borderSide: _isListening
                          ? const BorderSide(color: Colors.orange, width: 1.5)
                          : BorderSide.none,
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  // ── All other methods remain EXACTLY the same ─────────────────────────────
  Widget _buildSmartReplySuggestions() {
    if (_loadingSuggestions) {
      return Padding(
        padding: const EdgeInsets.only(left: 12, right: 12, bottom: 6),
        child: Row(
          children: List.generate(
            3,
                (_) => Container(
              margin: const EdgeInsets.only(right: 8),
              width: 80,
              height: 28,
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
        ),
      );
    }

    if (_suggestions.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(left: 12, right: 12, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              "Suggested replies",
              style: mTextStyle11(fontColor: Colors.white38),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _suggestions.map((suggestion) {
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => _sendMessage(suggestion),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: Colors.orange.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.orange.withOpacity(0.4),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        suggestion,
                        style: mTextStyle15(fontColor: Colors.orange),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _typingBubble() {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.orange.shade300,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(21),
            topRight: Radius.circular(21),
            bottomRight: Radius.circular(21),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _dot(delay: 0),
            const SizedBox(width: 4),
            _dot(delay: 200),
            const SizedBox(width: 4),
            _dot(delay: 400),
          ],
        ),
      ),
    );
  }

  Widget _dot({required int delay}) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeInOut,
      builder: (_, value, child) {
        return Transform.translate(
          offset: Offset(0, -4 * (value < 0.5 ? value * 2 : (1 - value) * 2)),
          child: child,
        );
      },
      child: Container(
        width: 8,
        height: 8,
        decoration: const BoxDecoration(
          color: Colors.black45,
          shape: BoxShape.circle,
        ),
      ),
    );
  }

  Widget userChatBox(MessageModel msgModel) {
    final time = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(
        int.tryParse(msgModel.sendAt ?? "0") ?? 0,
      ),
    );

    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: const BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(21),
            topRight: Radius.circular(21),
            bottomLeft: Radius.circular(21),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              msgModel.msg ?? "",
              style: mTextStyle18(fontColor: Colors.white70),
            ),
            Text(
              time,
              style: mTextStyle11(
                fontColor: Colors.white38,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget botChatBox(MessageModel msgModel, int index) {
    final time = dateFormat.format(
      DateTime.fromMillisecondsSinceEpoch(
        int.tryParse(msgModel.sendAt ?? "0") ?? 0,
      ),
    );

    final sentiment = SentimentService.analyze(msgModel.msg ?? "");
    final sentimentEmoji = SentimentService.emojiFor(sentiment);
    final sentimentColor = SentimentService.colorFor(sentiment);

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 6, horizontal: 12),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.8,
        ),
        decoration: BoxDecoration(
          color: Colors.orange.shade300,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(21),
            topRight: Radius.circular(21),
            bottomRight: Radius.circular(21),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            msgModel.isRead == true
                ? SelectableText(
              msgModel.msg ?? "",
              style: mTextStyle18(fontColor: Colors.black87),
            )
                : DefaultTextStyle(
              style: mTextStyle18(fontColor: Colors.black87),
              child: AnimatedTextKit(
                key: ValueKey("${msgModel.sendAt}_$index"),
                isRepeatingAnimation: false,
                displayFullTextOnTap: true,
                onFinished: () {
                  if (msgModel.isRead != true)  {
                    context.read<MessageProvider>().updateMessageRead(index);
                  }
                },
                animatedTexts: [
                  TypewriterAnimatedText(msgModel.msg ?? ""),
                ],
              ),
            ),

            const SizedBox(height: 5),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Image.asset(
                      "assets/icon/typing.png",
                      height: 30,
                      width: 30,
                    ),
                    InkWell(
                      onTap: () {
                        Clipboard.setData(
                          ClipboardData(text: msgModel.msg ?? ""),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              "Copied to clipboard!",
                              style: mTextStyle18(fontColor: Colors.white70),
                            ),
                            backgroundColor:
                            Colors.orange.withOpacity(0.8),
                          ),
                        );
                      },
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 8.0),
                        child:
                        Icon(Icons.copy_rounded, color: Colors.black45),
                      ),
                    ),
                  ],
                ),

                Row(
                  children: [
                    Tooltip(
                      message: sentiment.name,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        margin: const EdgeInsets.only(right: 6),
                        decoration: BoxDecoration(
                          color: sentimentColor.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: sentimentColor.withOpacity(0.5),
                            width: 1,
                          ),
                        ),
                        child: Text(
                          sentimentEmoji,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                    Text(
                      time,
                      style: mTextStyle15(
                        fontColor: Colors.white54,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}