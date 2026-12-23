import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/invalidation_domain.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_source.dart';

export 'package:privacy_gui/core/data/invalidation_domain.dart';

/// Emits an [InvalidationEvent] when the router reports that a domain's data
/// changed.
///
/// Providers can `ref.listen` to this and selectively re-fetch or
/// `ref.invalidateSelf()` when their domain is signaled — reading
/// `next.valueOrNull?.domain` and ignoring the `seq` tag, whose only job is to
/// keep two consecutive events for the same domain unequal. See
/// [InvalidationEvent] for why that matters.
///
/// The events come from SSE today: [sseInvalidationEvents] maps each
/// notification's TR-181 path to an [InvalidationDomain]. That mapping stays
/// in `lib/core/usp/`, so a listener sees a domain and never a path
/// (constitution §5.4.5).
final dataInvalidationProvider =
    StreamProvider<InvalidationEvent>(sseInvalidationEvents);
