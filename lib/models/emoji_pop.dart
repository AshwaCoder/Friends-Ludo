import 'dart:math';
import 'ludo_types.dart';

class EmojiPopEvent {
  final String id;
  final LudoColor color;
  final String emoji;
  final String? tag;
  final bool isSad;
  final DateTime createdAt;

  const EmojiPopEvent({
    required this.id,
    required this.color,
    required this.emoji,
    this.tag,
    this.isSad = false,
    required this.createdAt,
  });

  static const List<String> sixEmojis = ['🎉', '🔥', '🤩', '🙌', '⚡', '🎯'];
  static const List<String> sadEmojis = ['😢', '😭', '💔', '😫', '🥺'];

  static String randomSixEmoji([Random? rng]) {
    final r = rng ?? Random();
    return sixEmojis[r.nextInt(sixEmojis.length)];
  }

  static String randomSadEmoji([Random? rng]) {
    final r = rng ?? Random();
    return sadEmojis[r.nextInt(sadEmojis.length)];
  }
}
