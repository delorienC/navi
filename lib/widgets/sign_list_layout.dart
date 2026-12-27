import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'time_board.dart';

// How large the signs of the list are and how many of them fit.

/// Every sign of the list has the same size, the speed limit too: the large
/// one where the limit and all places below it fit, else the small one. It
/// depends on the screen alone, so it never changes during a drive.
double listSignSizeFor(Size screen, EdgeInsets pad, TextScaler scaler) {
  final fits = screen.width > screen.height
      ? screen.height - pad.vertical - 40 >=
            limitRoom(_largeSign) + maxSlotsLandscape * signSlotHeight(scaler, _largeSign)
      // Portrait: a low row above the map.
      : false;
  return fits ? _largeSign : _smallSign;
}

const _largeSign = 56.0, _smallSign = 48.0;

/// Room of the limit sign with the board of hours under it: the signs of the
/// game stand below, so the limit never moves when one comes or goes.
double limitRoom(double size) => size + 2 + restBoardHeight + slotGap;

/// Most signs below the limit: above the speedometer, and beside the map.
const maxSlotsPortrait = 2, maxSlotsLandscape = 3;

/// Gap above a sign in its place.
const slotGap = 4.0;

/// Gap between the limit ahead and its distance.
const limitAheadGap = 4.0;

/// The most the distance under a sign grows with the large text setting.
const maxSignTextScale = 4 / 3;

double _distanceHeight(TextScaler scaler) =>
    math.max(listBoardHeight, (math.min(scaler.scale(12), 12 * maxSignTextScale) * 1.25).ceilToDouble());

/// Height of one place for a sign: gap, sign and the distance under it.
double signSlotHeight(TextScaler scaler, double size) => slotGap + size + _distanceHeight(scaler);

/// What the limit takes more when it has a length and hours: a second board.
const secondBoardRoom = listBoardHeight + 4;

/// Width of a place in the row at the top (portrait).
const rowSlotWidth = 60.0;

/// Upright, the list is a row under the buttons at the top: how many
/// signs stand beside the limit with [room] dp left down to the speedometer.
int rowSlots(double room) => room < 100 ? 0 : (room < 140 ? 1 : maxSlotsPortrait);

/// Room (dp) in which the row and a long message below it fit.
const roomForMessages = 230.0;

/// How many signs fit with the limit into [room] dp, at most [max].
int signSlots(double room, TextScaler scaler, double size, int max, {bool twoBoards = false}) =>
    ((room - limitRoom(size) - (twoBoards ? secondBoardRoom : 0)) / signSlotHeight(scaler, size)).floor().clamp(0, max);
