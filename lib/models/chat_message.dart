import '../models/ludo_types.dart';

class ChatMessage {
  final String id;
  final String senderId;
  final String senderName;
  final LudoColor? senderColor;
  final String text;
  final bool isEmote;
  final bool isSystem;
  final DateTime timestamp;

  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    this.senderColor,
    required this.text,
    this.isEmote = false,
    this.isSystem = false,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'senderId': senderId,
        'senderName': senderName,
        'senderColor': senderColor?.name,
        'text': text,
        'isEmote': isEmote,
        'isSystem': isSystem,
        'timestamp': timestamp.toIso8601String(),
      };

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String? ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        senderId: json['senderId'] as String? ?? '',
        senderName: json['senderName'] as String? ?? 'Player',
        senderColor: json['senderColor'] != null
            ? LudoColor.fromName(json['senderColor'] as String)
            : null,
        text: json['text'] as String? ?? '',
        isEmote: json['isEmote'] as bool? ?? false,
        isSystem: json['isSystem'] as bool? ?? false,
        timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ??
            DateTime.now(),
      );
}

const List<String> quickReactions = [
  '🎲 Lucky 6!',
  '😅 Sorry!',
  '🔥 Watch out!',
  '😂 Haha!',
  '⏳ Your turn!',
  '👏 Nice move!',
  '👑 GG!',
  '🤝 Rematch?',
];
