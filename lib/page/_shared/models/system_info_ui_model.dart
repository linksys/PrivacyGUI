import 'package:equatable/equatable.dart';
import 'package:privacy_gui/framework/diagnostic_loggable.dart';
import 'package:privacy_gui/core/utils/usp_formatters.dart';
import 'package:privacy_gui/page/_shared/utils/memory_usage.dart';

/// Presentation Layer Model for a firmware image partition.
class FirmwareImageUIModel extends Equatable with DiagnosticLoggable {
  final String instancePath;
  final String name;
  final String version;
  final String status;
  final bool available;
  final bool isActive;
  final bool isBootTarget;

  const FirmwareImageUIModel({
    required this.instancePath,
    required this.name,
    required this.version,
    required this.status,
    required this.available,
    this.isActive = false,
    this.isBootTarget = false,
  });

  @override
  String get diagnosticName => 'FirmwareImageUIModel';

  @override
  Map<String, Object?> get namedProps => {
        'instancePath': instancePath,
        'name': name,
        'version': version,
        'status': status,
        'available': available,
        'isActive': isActive,
        'isBootTarget': isBootTarget,
      };
}

/// Presentation Layer Model for router system information.
class SystemInfoUIModel extends Equatable with DiagnosticLoggable {
  final String manufacturer;
  final String modelName;
  final String serialNumber;
  final String hardwareVersion;
  final String softwareVersion;
  final int uptime;
  final int totalMemory;
  final int freeMemory;

  /// Memory in use, in percent, from
  /// `DeviceInfo.MemoryStatus.MemoryMonitor.MemUtilization` (#1144). It
  /// counts buffers and cache as free; [freeMemory] does not. Null when the
  /// router does not report it.
  final int? memoryUtilization;
  final int cpuUsage;
  final List<FirmwareImageUIModel> firmwareImages;

  /// The router's own MAC, from `Device.DeviceInfo.X_LINKSYS_BaseMACAddress`,
  /// upper-cased. Null when the router does not report it.
  ///
  /// This is the MAC to show for the router. The master node's ID is not: on
  /// FLWRT 2.0 it comes from DataElements, which answers after the device list
  /// does — and sometimes with no controller row at all — so until then the
  /// master node reads the literal `'GATEWAY'` (#1665).
  final String? baseMacAddress;

  /// The name the user gave the router (`DeviceInfo.X_LINKSYS_UserDeviceLocation`,
  /// #1691), which the node detail page edits. Null when unset.
  final String? userDeviceLocation;

  /// `DeviceInfo.FriendlyName`, read as a fallback name: the app does not write
  /// it, and unlike a client's, the firmware does not fill it from the
  /// location. Null when unset.
  final String? friendlyName;

  /// `DeviceInfo.HostName` (e.g. `Linksys12345`, from the serial number), the
  /// router's name when the user has given it none (#1751): an agent with no
  /// user name shows its host name, so the controller does too, rather than
  /// its model, which every unit of the model shares. Null when unset.
  final String? hostName;

  /// The router's CPU temperature in whole °C, read with the rest of DeviceInfo
  /// (#1926). The dashboard pushes it as its first snapshot at login and on
  /// every refresh; what the card shows after that comes from the system
  /// monitor's poll. Null when the router has no `cpu-top-thermal` reading.
  final int? cpuTemperatureCelsius;

  const SystemInfoUIModel({
    required this.manufacturer,
    required this.modelName,
    required this.serialNumber,
    required this.hardwareVersion,
    required this.softwareVersion,
    required this.uptime,
    required this.totalMemory,
    required this.freeMemory,
    this.memoryUtilization,
    required this.cpuUsage,
    this.firmwareImages = const [],
    this.baseMacAddress,
    this.userDeviceLocation,
    this.friendlyName,
    this.hostName,
    this.cpuTemperatureCelsius,
  });

  /// Display name for the gateway (router model or fallback).
  String get gatewayName => modelName.isNotEmpty ? modelName : 'Router';

  /// CPU usage clamped to 0–100.
  int get cpuPercent => cpuUsage.clamp(0, 100);

  /// Memory in use, in percent: [memoryUtilization] clamped to 0–100. Null
  /// when the router does not report it.
  int? get memoryPercent => memoryPercentOf(memoryUtilization);

  /// Memory used in KB, from [memoryPercent] (see [memoryUsedKbOf]).
  int? get memoryUsedKb =>
      memoryUsedKbOf(totalKb: totalMemory, percent: memoryPercent);

  /// Human-readable total memory (e.g. "512 MB").
  String get formattedTotalMemory =>
      UspFormatters.formatBytes(totalMemory * 1024);

  /// Human-readable free memory (e.g. "256 MB").
  String get formattedFreeMemory =>
      UspFormatters.formatBytes(freeMemory * 1024);

  /// Human-readable used memory (e.g. "256 MB"), or "--" when the router
  /// does not report [memoryUtilization].
  String get formattedUsedMemory => formatMemoryKb(memoryUsedKb);

  /// Formatted uptime string (e.g. "2d 5h 30m").
  String get formattedUptime {
    final days = uptime ~/ 86400;
    final hours = (uptime % 86400) ~/ 3600;
    final minutes = (uptime % 3600) ~/ 60;
    if (days > 0) return '${days}d ${hours}h ${minutes}m';
    if (hours > 0) return '${hours}h ${minutes}m';
    return '${minutes}m';
  }

  @override
  String get diagnosticName => 'SystemInfoUIModel';

  @override
  Map<String, Object?> get namedProps => {
        'manufacturer': manufacturer,
        'modelName': modelName,
        'serialNumber': serialNumber,
        'hardwareVersion': hardwareVersion,
        'softwareVersion': softwareVersion,
        'uptime': uptime,
        'totalMemory': totalMemory,
        'freeMemory': freeMemory,
        'memoryUtilization': memoryUtilization,
        'cpuUsage': cpuUsage,
        'firmwareImages': firmwareImages,
        'baseMacAddress': baseMacAddress,
        'userDeviceLocation': userDeviceLocation,
        'friendlyName': friendlyName,
        'hostName': hostName,
        'cpuTemperatureCelsius': cpuTemperatureCelsius,
      };
}
