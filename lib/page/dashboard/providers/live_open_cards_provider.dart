import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/page/dashboard/models/live_card_column.dart';

/// The cards open in Live's column (#2145), by id: the first of them at first
/// (Austin, 2026-12-31), the rest shut to their title and summary.
///
/// Held for the session, so a card stays as the user left it when the column
/// becomes a drawer or a sheet, or Live is left and come back to.
final liveOpenCardsProvider =
    StateProvider<Set<String>>((ref) => {liveCardIds.first});
