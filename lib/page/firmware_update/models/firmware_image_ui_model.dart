import 'package:equatable/equatable.dart';
import 'package:privacy_gui/core/data/row_id.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';

class FirmwareImageUIModel extends Equatable with DiagnosticLoggable {
  final int instance;

  /// This bank's `FirmwareImage` row. Opaque above the service layer.
  final RowId rowId;

  /// Router-assigned name for the slot: `fw1`/`fw2` for the physical NAND banks
  /// and `ota` for the virtual instance that carries the version available for
  /// download. Null on builds without the Linksys fwup stack, which report no
  /// Alias at all. For diagnostics: whether this is the OTA row is [isOta].
  final String? alias;
  final String name;
  final String version;

  /// The router's TR-181 `Status` for this image, shown as it is in a failed
  /// install's message so it can be matched against the router's own output.
  /// Whether this is the image the router runs is [isActive].
  final String status;
  final bool available;
  final bool isBootTarget;

  /// Whether the router reports this as the image it runs. The service decides
  /// it from the router's `Status`; nothing above the service reads that value
  /// (#2189).
  final bool isActive;

  /// The virtual OTA instance rather than a bank the router can boot from. The
  /// service decides it from the router's `Alias` (#2189).
  final bool isOta;

  const FirmwareImageUIModel({
    this.instance = 0,
    required this.rowId,
    this.alias,
    required this.name,
    required this.version,
    required this.status,
    required this.available,
    this.isBootTarget = false,
    this.isActive = false,
    this.isOta = false,
  });

  @override
  String get diagnosticName => 'FirmwareImageUIModel';

  /// [namedProps] plus the two readings the service made, so they count for
  /// equality without changing what the diagnostic log prints.
  @override
  List<Object?> get props => [...namedProps.values, isActive, isOta];

  @override
  Map<String, Object?> get namedProps => {
        'instance': instance,
        'instancePath': rowId,
        'alias': alias,
        'name': name,
        'version': version,
        'status': status,
        'available': available,
        'isBootTarget': isBootTarget,
      };
}
