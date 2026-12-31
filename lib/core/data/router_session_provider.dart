import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/data_backend.dart';
import 'package:privacy_gui/core/data/router_session.dart';

export 'package:privacy_gui/core/data/router_session.dart';

/// The session with the router. Never null; see [RouterSession.isOpen].
///
/// Its body is the installed [DataBackend]'s: the session is a USP client
/// today, and the client stays in `lib/core/usp/` (constitution §5.4.5).
final routerSessionProvider =
    Provider<RouterSession>((ref) => installedDataBackend.routerSession(ref));
