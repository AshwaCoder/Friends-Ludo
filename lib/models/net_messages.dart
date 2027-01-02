import 'dart:convert';
import 'ludo_types.dart';

/// Unified message protocol shared between LAN/Hotspot P2P server and Online relay server.
class NetEnvelope {
  final String type;
  final String? roomCode;
  final String? senderId;
  final Map<String, dynamic> payload;

  const NetEnvelope({
    required this.type,
    this.roomCode,
    this.senderId,
    this.payload = const {},
  });

  String encode() => jsonEncode({
        'type': type,
        if (roomCode != null) 'roomCode': roomCode,
        if (senderId != null) 'senderId': senderId,
        'payload': payload,
      });

  static NetEnvelope? tryDecode(String raw) {
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final type = map['type'] as String?;
      if (type == null || type.isEmpty) return null;
      return NetEnvelope(
        type: type,
        roomCode: map['roomCode'] as String?,
        senderId: map['senderId'] as String?,
        payload: Map<String, dynamic>.from(map['payload'] as Map? ?? const {}),
      );
    } catch (_) {
      return null;
    }
  }
}

class LobbyState {
  final String roomCode;
  final String hostId;
  final String? hostAddress;
  final List<PlayerSeat> seats;
  final LudoRules rules;
  final bool started;
  /// Coin stake per player for online betting rooms (0 = free / P2P).
  final int entryFee;

  const LobbyState({
    required this.roomCode,
    required this.hostId,
    this.hostAddress,
    required this.seats,
    required this.rules,
    this.started = false,
    this.entryFee = 0,
  });

  LobbyState copyWith({
    String? roomCode,
    String? hostId,
    String? hostAddress,
    List<PlayerSeat>? seats,
    LudoRules? rules,
    bool? started,
    int? entryFee,
  }) {
    return LobbyState(
      roomCode: roomCode ?? this.roomCode,
      hostId: hostId ?? this.hostId,
      hostAddress: hostAddress ?? this.hostAddress,
      seats: seats ?? this.seats,
      rules: rules ?? this.rules,
      started: started ?? this.started,
      entryFee: entryFee ?? this.entryFee,
    );
  }

  Map<String, dynamic> toJson() => {
        'roomCode': roomCode,
        'hostId': hostId,
        'hostAddress': hostAddress,
        'seats': seats.map((s) => s.toJson()).toList(),
        'rules': rules.toJson(),
        'started': started,
        'entryFee': entryFee,
      };

  factory LobbyState.fromJson(Map<String, dynamic> json) => LobbyState(
        roomCode: json['roomCode'] as String? ?? '',
        hostId: json['hostId'] as String? ?? '',
        hostAddress: json['hostAddress'] as String?,
        seats: (json['seats'] as List<dynamic>? ?? [])
            .map((e) => PlayerSeat.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        rules: LudoRules.fromJson(
          Map<String, dynamic>.from(json['rules'] as Map? ?? {}),
        ),
        started: json['started'] as bool? ?? false,
        entryFee: (json['entryFee'] as num?)?.toInt() ?? 0,
      );
}
