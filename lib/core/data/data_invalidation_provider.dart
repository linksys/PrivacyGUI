import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/data/invalidation_domain.dart';
import 'package:privacy_gui/core/usp/providers/sse_invalidation_source.dart';
import 'package:privacy_gui/core/usp/providers/wan_interface_path_provider.dart';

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

/// Retries what telling the router's reports apart needs, where it did not
/// resolve: today the WAN interface's path, without which no report is
/// [InvalidationDomain.wanStatus]. What resolved is left as it is, so a pull
/// to refresh may call this every time.
///
/// The body is [retryWanInterfacePathIfUnresolved], in `lib/core/usp/`
/// (#2171).
void retryInvalidationRouting(Ref ref) =>
    retryWanInterfacePathIfUnresolved(ref);
