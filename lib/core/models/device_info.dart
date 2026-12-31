import 'package:equatable/equatable.dart';

/// UI layer DeviceInfo Model
///
/// This class is used to pass device information between Provider and View layers.
/// It does not contain JNAP protocol details (such as services list).
///
/// For raw JNAP response, use [JnapDeviceInfoRaw].
class NodeDeviceInfo extends Equatable {
  const NodeDeviceInfo({
    required this.modelNumber,
    required this.firmwareVersion,
    required this.description,
    required this.firmwareDate,
    required this.manufacturer,
    required this.serialNumber,
    required this.hardwareVersion,
    this.baseMacAddress,
    this.deviceUuid,
  });

  final String modelNumber;
  final String firmwareVersion;
  final String description;
  final String firmwareDate;
  final String manufacturer;
  final String serialNumber;
  final String hardwareVersion;

  /// The router's own MAC, from `Device.DeviceInfo.X_LINKSYS_BaseMACAddress`.
  ///
  /// This is the MAC the Linksys cloud registered the unit under, which is what
  /// makes it the one Guardian validates. Null on a firmware that does not serve
  /// the leaf.
  final String? baseMacAddress;

  /// The cloud's device UUID, from `Device.LocalAgent.EndpointID` with its
  /// `uuid::` prefix stripped.
  ///
  /// Not a locally generated id: the same value is obuspa's MQTT topic key and
  /// the subject of the device's cloud certificate. Guardian validates it
  /// case-sensitively. Null on a firmware that does not serve the leaf.
  final String? deviceUuid;

  Map<String, dynamic> toJson() {
    return {
      'modelNumber': modelNumber,
      'firmwareVersion': firmwareVersion,
      'description': description,
      'firmwareDate': firmwareDate,
      'manufacturer': manufacturer,
      'serialNumber': serialNumber,
      'hardwareVersion': hardwareVersion,
      'baseMacAddress': baseMacAddress,
      'deviceUuid': deviceUuid,
    }..removeWhere((key, value) => value == null);
  }

  NodeDeviceInfo copyWith({
    String? modelNumber,
    String? firmwareVersion,
    String? description,
    String? firmwareDate,
    String? manufacturer,
    String? serialNumber,
    String? hardwareVersion,
    String? baseMacAddress,
    String? deviceUuid,
  }) {
    return NodeDeviceInfo(
      modelNumber: modelNumber ?? this.modelNumber,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      description: description ?? this.description,
      firmwareDate: firmwareDate ?? this.firmwareDate,
      manufacturer: manufacturer ?? this.manufacturer,
      serialNumber: serialNumber ?? this.serialNumber,
      hardwareVersion: hardwareVersion ?? this.hardwareVersion,
      baseMacAddress: baseMacAddress ?? this.baseMacAddress,
      deviceUuid: deviceUuid ?? this.deviceUuid,
    );
  }

  @override
  List<Object?> get props => [
        modelNumber,
        firmwareVersion,
        description,
        firmwareDate,
        manufacturer,
        serialNumber,
        hardwareVersion,
        baseMacAddress,
        deviceUuid,
      ];
}
