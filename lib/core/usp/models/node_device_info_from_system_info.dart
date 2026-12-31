import 'package:privacy_gui/core/models/device_info.dart';
import 'package:privacy_gui/generated/system_info.g.dart';

/// A [NodeDeviceInfo] from the codegen [SystemInfo]. It lives in the
/// connection layer, so the model itself does not depend on the codegen
/// (#2220); it was `NodeDeviceInfo.fromUsp`.
///
/// Field mapping:
/// - modelName → modelNumber (different name, same semantics)
/// - softwareVersion → firmwareVersion (different name, same semantics)
/// - firmwareDate/description → empty string (not available in TR-181)
///
/// [NodeDeviceInfo.baseMacAddress] and [NodeDeviceInfo.deviceUuid] are
/// deliberately **not** set here — `SessionService` copies both in
/// (PrivacyGUI#1582, PrivacyGUI#1592):
///
/// - The UUID **cannot** come from this DTO: it is `Device.LocalAgent.EndpointID`,
///   and the `system_info` definition covers `Device.DeviceInfo.*`.
/// - The MAC *is* on the DTO since PrivacyGUI#1572 added
///   `X_LINKSYS_BaseMACAddress` to the definition, and `SessionService` now reads
///   it from there instead of paying a second Get. It is not mapped here because
///   the value needs the same upper-casing Guardian requires of the UUID, and
///   splitting that rule across a DTO mapper and a service would leave two places
///   encoding it. This mapping stays a pure field mapping.
NodeDeviceInfo nodeDeviceInfoFromSystemInfo(SystemInfo info) => NodeDeviceInfo(
      manufacturer: info.manufacturer,
      modelNumber: info.modelName,
      serialNumber: info.serialNumber,
      hardwareVersion: info.hardwareVersion,
      firmwareVersion: info.softwareVersion,
      firmwareDate: '',
      description: '',
    );
