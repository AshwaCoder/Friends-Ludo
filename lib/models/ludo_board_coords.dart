import 'dart:ui';
import 'ludo_types.dart';

/// Grid coordinate (row 0..14, col 0..14) on the 15x15 classic Ludo board.
class GridPos {
  final double row;
  final double col;
  const GridPos(this.row, this.col);

  Offset toCenterOffset(double cellSize) =>
      Offset((col + 0.5) * cellSize, (row + 0.5) * cellSize);
}

class LudoBoardCoords {
  /// 52-cell clockwise outer track.
  static const List<GridPos> outerTrack = [
    // Red start (0) -> up into top arm
    GridPos(6, 1), // 0  - Red start (SAFE)
    GridPos(6, 2), // 1
    GridPos(6, 3), // 2
    GridPos(6, 4), // 3
    GridPos(6, 5), // 4
    GridPos(5, 6), // 5
    GridPos(4, 6), // 6
    GridPos(3, 6), // 7
    GridPos(2, 6), // 8  - Safe star
    GridPos(1, 6), // 9
    GridPos(0, 6), // 10
    GridPos(0, 7), // 11 - Green home gate
    GridPos(0, 8), // 12
    // Green start (13) -> right into right arm
    GridPos(1, 8), // 13 - Green start (SAFE)
    GridPos(2, 8), // 14
    GridPos(3, 8), // 15
    GridPos(4, 8), // 16
    GridPos(5, 8), // 17
    GridPos(6, 9), // 18
    GridPos(6, 10), // 19
    GridPos(6, 11), // 20
    GridPos(6, 12), // 21 - Safe star
    GridPos(6, 13), // 22
    GridPos(6, 14), // 23
    GridPos(7, 14), // 24 - Yellow home gate
    GridPos(8, 14), // 25
    // Yellow start (26) -> down into bottom arm
    GridPos(8, 13), // 26 - Yellow start (SAFE)
    GridPos(8, 12), // 27
    GridPos(8, 11), // 28
    GridPos(8, 10), // 29
    GridPos(8, 9), // 30
    GridPos(9, 8), // 31
    GridPos(10, 8), // 32
    GridPos(11, 8), // 33
    GridPos(12, 8), // 34 - Safe star
    GridPos(13, 8), // 35
    GridPos(14, 8), // 36
    GridPos(14, 7), // 37 - Blue home gate
    GridPos(14, 6), // 38
    // Blue start (39) -> left into left arm
    GridPos(13, 6), // 39 - Blue start (SAFE)
    GridPos(12, 6), // 40
    GridPos(11, 6), // 41
    GridPos(10, 6), // 42
    GridPos(9, 6), // 43
    GridPos(8, 5), // 44
    GridPos(8, 4), // 45
    GridPos(8, 3), // 46
    GridPos(8, 2), // 47 - Safe star
    GridPos(8, 1), // 48
    GridPos(8, 0), // 49
    GridPos(7, 0), // 50 - Red home gate
    GridPos(6, 0), // 51
  ];

  /// 5 safe home-column cells for each color (step 51..55).
  static const Map<LudoColor, List<GridPos>> homeStretch = {
    LudoColor.red: [
      GridPos(7, 1),
      GridPos(7, 2),
      GridPos(7, 3),
      GridPos(7, 4),
      GridPos(7, 5),
    ],
    LudoColor.green: [
      GridPos(1, 7),
      GridPos(2, 7),
      GridPos(3, 7),
      GridPos(4, 7),
      GridPos(5, 7),
    ],
    LudoColor.yellow: [
      GridPos(7, 13),
      GridPos(7, 12),
      GridPos(7, 11),
      GridPos(7, 10),
      GridPos(7, 9),
    ],
    LudoColor.blue: [
      GridPos(13, 7),
      GridPos(12, 7),
      GridPos(11, 7),
      GridPos(10, 7),
      GridPos(9, 7),
    ],
  };

  /// Outer track safe indices (4 start squares + 4 star squares).
  static const Set<int> safeTrackIndices = {0, 8, 13, 21, 26, 34, 39, 47};
  static const Set<int> startTrackIndices = {0, 13, 26, 39};
  static const Set<int> starTrackIndices = {8, 21, 34, 47};

  /// Exact grid centers for the 4 recessed yard token sockets per color.
  /// Remember `toCenterOffset` adds 0.5, so center of a 6x6 yard starting at
  /// `(r0, c0)` is `(r0 + 2.5, c0 + 2.5)` in GridPos space!
  static List<GridPos> yardSlots(LudoColor color) {
    final (r0, c0) = yardOrigin(color);
    final cy = r0 + 2.5;
    final cx = c0 + 2.5;
    const d = 1.02;
    return [
      GridPos(cy - d, cx - d),
      GridPos(cy - d, cx + d),
      GridPos(cy + d, cx - d),
      GridPos(cy + d, cx + d),
    ];
  }

  /// Top-left cell (row, col) of each 6x6 yard.
  static (int, int) yardOrigin(LudoColor color) {
    switch (color) {
      case LudoColor.red:
        return (0, 0);
      case LudoColor.green:
        return (0, 9);
      case LudoColor.yellow:
        return (9, 9);
      case LudoColor.blue:
        return (9, 0);
    }
  }

  /// Resting spots for finished tokens inside each color's center triangle.
  static GridPos finishedSlot(LudoColor color, int tokenId) {
    final offset = (tokenId - 1.5) * 0.34;
    final sideOffset = tokenId.isEven ? 0.14 : -0.14;
    switch (color) {
      case LudoColor.red:
        return GridPos(7.0 + offset, 6.45 + sideOffset * 0.35);
      case LudoColor.green:
        return GridPos(6.45 + sideOffset * 0.35, 7.0 + offset);
      case LudoColor.yellow:
        return GridPos(7.0 + offset, 7.55 - sideOffset * 0.35);
      case LudoColor.blue:
        return GridPos(7.55 - sideOffset * 0.35, 7.0 + offset);
    }
  }

  /// Resolves a token's exact board GridPos for any step (-1..56).
  static GridPos positionFor(LudoColor color, int tokenId, int step) {
    if (step < 0) return yardSlots(color)[tokenId];
    if (step <= 50) return outerTrack[(color.startTrackIndex + step) % 52];
    if (step <= 55) return homeStretch[color]![step - 51];
    return finishedSlot(color, tokenId);
  }

  /// Number of 90° counter-clockwise quarter turns needed to place
  /// [bottomLeftColor]'s yard at the screen bottom-left (row 9..14, col 0..5).
  static int ccwTurnsForBottomLeft(LudoColor bottomLeftColor) =>
      (bottomLeftColor.index + 1) % 4;

  /// Rotates a GridPos `(row, col)` CCW around board center `(7, 7)`.
  static GridPos rotateGridPos(GridPos p, int ccwTurns) {
    var r = p.row;
    var c = p.col;
    final t = ccwTurns & 3;
    for (var i = 0; i < t; i++) {
      final nextR = 14.0 - c;
      final nextC = r;
      r = nextR;
      c = nextC;
    }
    return GridPos(r, c);
  }

  /// Rotates the top-left `(row, col)` of a square region of size [span] cells CCW.
  static (double, double) rotateCellRectOrigin(
    double row,
    double col,
    double span,
    int ccwTurns,
  ) {
    final half = span / 2.0;
    final center = GridPos(row + half - 0.5, col + half - 0.5);
    final rotated = rotateGridPos(center, ccwTurns);
    return (rotated.row - half + 0.5, rotated.col - half + 0.5);
  }

  /// Maps screen corners when [bottomLeftColor] sits at bottom-left,
  /// preserving clockwise turn order (BL -> TL -> TR -> BR).
  static ({
    LudoColor bottomLeft,
    LudoColor topLeft,
    LudoColor topRight,
    LudoColor bottomRight,
  }) cornerColorsFor(LudoColor bottomLeftColor) {
    LudoColor at(int offset) =>
        LudoColor.values[(bottomLeftColor.index + offset) % 4];
    return (
      bottomLeft: at(0),
      topLeft: at(1),
      topRight: at(2),
      bottomRight: at(3),
    );
  }
}
