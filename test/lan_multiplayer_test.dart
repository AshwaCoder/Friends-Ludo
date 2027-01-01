import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:friends_ludo/models/chat_message.dart';
import 'package:friends_ludo/models/ludo_types.dart';
import 'package:friends_ludo/services/lan_host_server.dart';
import 'package:friends_ludo/services/multiplayer_client.dart';

void main() {
  test('LAN P2P host and client sync lobby, game state, chat, and voice frames', () async {
    final host = LanHostServer(hostId: 'host1', hostName: 'Alice');
    await host.start(preferredPort: 0);

    final client = MultiplayerClient(peerId: 'guest1');
    final lobbyCompleter = Completer<void>();
    final stateCompleter = Completer<void>();
    final chatCompleter = Completer<ChatMessage>();
    final voiceCompleter = Completer<String>();

    client.onLobbyChanged = (lobby) {
      if (lobby.seats.where((s) => s.isActive).length == 2 &&
          !lobbyCompleter.isCompleted) {
        lobbyCompleter.complete();
      }
    };
    client.onGameStateChanged = (state) {
      if (!stateCompleter.isCompleted) stateCompleter.complete();
    };
    client.onChatMessage = (msg) {
      if (!msg.isSystem && !chatCompleter.isCompleted) {
        chatCompleter.complete(msg);
      }
    };
    host.onVoiceFrame = (peerId, data, level) {
      if (peerId == 'guest1' && !voiceCompleter.isCompleted) {
        voiceCompleter.complete(data);
      }
    };

    await client.joinLan(
      hostIpOrUri: '127.0.0.1',
      port: host.port,
      playerName: 'Bob',
      roomCode: host.roomCode,
    );

    await lobbyCompleter.future.timeout(const Duration(seconds: 5));
    expect(host.startGame(), isTrue);
    await stateCompleter.future.timeout(const Duration(seconds: 5));

    host.sendHostChat(ChatMessage(
      id: 'm1',
      senderId: 'host1',
      senderName: 'Alice',
      senderColor: LudoColor.red,
      text: 'Good luck!',
      timestamp: DateTime.now(),
    ));
    final chatMsg = await chatCompleter.future.timeout(const Duration(seconds: 5));
    expect(chatMsg.text, 'Good luck!');

    client.sendVoice('AQIDBA==', 0.72);
    final voiceData = await voiceCompleter.future.timeout(const Duration(seconds: 5));
    expect(voiceData, 'AQIDBA==');

    await client.disconnect();
    await host.stop();
  });

  test('parseQrPayload extracts IP, port, and room code', () {
    final parsed = MultiplayerClient.parseQrPayload(
      'ludo://192.168.43.1:45678?room=K7P9&host=Alice',
    );
    expect(parsed, isNotNull);
    expect(parsed!.ip, '192.168.43.1');
    expect(parsed.port, 45678);
    expect(parsed.roomCode, 'K7P9');
  });
}
