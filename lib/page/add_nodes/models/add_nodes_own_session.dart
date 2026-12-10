import 'package:equatable/equatable.dart';

/// A session this tab started, remembered so that the add-nodes page can tell
/// it from someone else's when it opens again (#2072).
///
/// The router's session counter is the only thing that names a session:
/// `Status` and `Result` describe the router's last session, whoever started
/// it. The firmware stamps the counter before it answers `Started`, and a
/// `Stop()` leaves it as it is, so the counter read after either is this
/// session's.
class AddNodesOwnSession extends Equatable {
  const AddNodesOwnSession({
    required this.session,
    required this.isScan,
    required this.recordedAt,
    this.targets,
    this.stopped = false,
  });

  /// The router's session counter.
  final int session;

  /// Whether it is a `Scan()` (#2012), which lists nodes and onboards none,
  /// rather than a `Start()`. The router does not say which, and the two are
  /// followed differently.
  final bool isScan;

  /// The BLE MACs a `Start(MACAddresses)` named, or null for a `Start()` or a
  /// `Scan()`. They decide which of the router's rows are this session's.
  final Set<String>? targets;

  /// Whether this tab has stopped it: set as the `Stop()` is sent, and cleared
  /// again if it fails. A failed one leaves the session running as far as this
  /// tab can tell, so the page follows it again and offers Cancel rather than
  /// wait for an end that may not come.
  final bool stopped;

  /// When this tab first read the counter.
  final DateTime recordedAt;

  AddNodesOwnSession copyWith({bool? stopped}) => AddNodesOwnSession(
        session: session,
        isScan: isScan,
        recordedAt: recordedAt,
        targets: targets,
        stopped: stopped ?? this.stopped,
      );

  Map<String, Object?> toJson() => {
        'session': session,
        'scan': isScan,
        if (targets != null) 'targets': targets!.toList(),
        'stopped': stopped,
        'at': recordedAt.toUtc().toIso8601String(),
      };

  /// The session [json] describes, or null when it is not one: what this tab
  /// kept can be from an older build, or edited by hand.
  static AddNodesOwnSession? fromJson(Object? json) {
    if (json is! Map) return null;
    final session = json['session'];
    final isScan = json['scan'];
    final stopped = json['stopped'];
    final at = json['at'];
    final targets = json['targets'];
    if (session is! int || isScan is! bool || stopped is! bool) return null;
    if (at is! String) return null;
    final recordedAt = DateTime.tryParse(at);
    if (recordedAt == null) return null;
    if (targets != null &&
        (targets is! List || targets.any((mac) => mac is! String))) {
      return null;
    }
    return AddNodesOwnSession(
      session: session,
      isScan: isScan,
      recordedAt: recordedAt,
      targets: targets == null ? null : {...(targets as List).cast<String>()},
      stopped: stopped,
    );
  }

  @override
  List<Object?> get props => [session, isScan, targets, stopped, recordedAt];
}
