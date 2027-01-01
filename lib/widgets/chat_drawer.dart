import 'package:flutter/material.dart';
import '../models/chat_message.dart';
import '../services/session_controller.dart';
import '../theme/app_theme.dart';

class ChatDrawer extends StatefulWidget {
  final SessionController session;

  const ChatDrawer({super.key, required this.session});

  static Future<void> show(BuildContext context, SessionController session) {
    session.setChatOpen(true);
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ChatDrawer(session: session),
    ).whenComplete(() => session.setChatOpen(false));
  }

  @override
  State<ChatDrawer> createState() => _ChatDrawerState();
}

class _ChatDrawerState extends State<ChatDrawer> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _send([String? quickText, bool isEmote = false]) {
    final text = quickText ?? _inputCtrl.text.trim();
    if (text.isEmpty) return;
    widget.session.sendChatMessage(text, isEmote: isEmote);
    if (quickText == null) _inputCtrl.clear();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final messages = widget.session.chatMessages;
        return Container(
          height: MediaQuery.of(context).size.height * 0.62 + bottomInset,
          padding: EdgeInsets.only(bottom: bottomInset),
          decoration: const BoxDecoration(
            color: AppTheme.bgMid,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(top: BorderSide(color: AppTheme.borderSubtle)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.borderSubtle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.forum_rounded,
                        color: AppTheme.brass, size: 20),
                    const SizedBox(width: 8),
                    const Text(
                      'Table Chat',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded,
                          color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
              // Quick Reactions
              SizedBox(
                height: 36,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  scrollDirection: Axis.horizontal,
                  itemCount: quickReactions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (_, idx) {
                    final r = quickReactions[idx];
                    return ActionChip(
                      backgroundColor: AppTheme.surface,
                      side: const BorderSide(color: AppTheme.borderSubtle),
                      label: Text(
                        r,
                        style: const TextStyle(
                          color: AppTheme.ivory,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onPressed: () => _send(r, true),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              const Divider(height: 1, color: AppTheme.borderSubtle),
              // Message List
              Expanded(
                child: messages.isEmpty
                    ? Center(
                        child: Text(
                          'Tap a reaction or say hello!',
                          style: TextStyle(
                            color: AppTheme.textSecondary.withValues(alpha: 0.75),
                            fontSize: 13.5,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        padding: const EdgeInsets.all(14),
                        itemCount: messages.length,
                        itemBuilder: (_, i) {
                          final m = messages[i];
                          if (m.isSystem) {
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Center(
                                child: Text(
                                  m.text,
                                  style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontSize: 11.5,
                                    fontStyle: FontStyle.italic,
                                  ),
                                ),
                              ),
                            );
                          }
                          final isMine = m.senderId == widget.session.localPeerId;
                          final tagColor =
                              m.senderColor?.primary ?? AppTheme.brass;
                          return Align(
                            alignment: isMine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: Container(
                              margin: const EdgeInsets.symmetric(vertical: 4),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 8),
                              constraints: const BoxConstraints(maxWidth: 270),
                              decoration: BoxDecoration(
                                color: isMine
                                    ? AppTheme.surfaceElevated
                                    : AppTheme.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: tagColor.withValues(alpha: 0.55),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    m.senderName,
                                    style: TextStyle(
                                      color: tagColor,
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    m.text,
                                    style: TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: m.isEmote ? 15 : 13.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
              ),
              // Input row
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _send(),
                        decoration: const InputDecoration(
                          hintText: 'Message your friends...',
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: () => _send(),
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.brass,
                        foregroundColor: AppTheme.bgDark,
                      ),
                      icon: const Icon(Icons.send_rounded, size: 19),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
