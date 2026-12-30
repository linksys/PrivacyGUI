import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:privacy_gui/core/usp/errors/usp_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/core/usp/providers/usp_client_provider.dart';
import 'package:privacy_gui/core/usp/services/usp_client.dart';
import 'package:privacy_gui/generated/firmware_images.g.dart';
import 'package:privacy_gui/page/_shared/services/empty_row.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_image_ui_model.dart';

final firmwareBanksDataServiceProvider = Provider<FirmwareBanksDataService>(
  (ref) => FirmwareBanksDataService(ref.read(uspClientProvider)!),
);

/// Service layer for fetching firmware bank data.
///
/// Wraps codegen `FirmwareImages.fetch()` to comply with constitution
/// Article V §5.4.3 (no codegen in providers).
class FirmwareBanksDataService {
  final UspClient _usp;

  FirmwareBanksDataService(this._usp);

  /// Fetch all firmware banks from the router.
  Future<List<FirmwareImageUIModel>> fetch() async {
    try {
      final images = await FirmwareImages.fetch(_usp);
      // A bank with every value blank is no bank (usp-codegen 0.17 dropped it).
      return images.items
          .where((img) => !isEmptyFirmwareImage(img))
          .map(_toUIModel)
          .toList();
    } catch (e) {
      throw mapUspErrorToServiceError(e);
    }
  }

  FirmwareImageUIModel _toUIModel(FirmwareImage img) =>
      firmwareImageUIModelOf(img);
}

/// Router alias of the virtual `FirmwareImage` instance that reports the version
/// available for download, as opposed to the physical NAND banks (`fw1`/`fw2`).
/// The one spelling of this string — anything deciding "bank or not" compares
/// against it, and only services do (#2189). A row with no Alias (a build
/// without the Linksys fwup stack) is a physical bank, so the test is for `ota`
/// rather than an allow-list of `fw1`/`fw2`.
const kOtaFirmwareAlias = 'ota';

/// The TR-181 `Status` of the image the router runs.
const _activeFirmwareStatus = 'Active';

/// [img] as the firmware pages read it: whether it is the active image and
/// whether it is the OTA row are decided here, from the router's values, so
/// the page model carries the answers rather than the vocabulary (#2189).
FirmwareImageUIModel firmwareImageUIModelOf(FirmwareImage img) =>
    FirmwareImageUIModel(
      instance: _instanceFromPath(img.instancePath),
      rowId: uspRowId(img.instancePath),
      alias: img.alias,
      name: img.name,
      version: img.version,
      status: img.status,
      available: img.available,
      isActive: img.status == _activeFirmwareStatus,
      isOta: img.alias == kOtaFirmwareAlias,
    );

int _instanceFromPath(String path) {
  final trimmed =
      path.endsWith('.') ? path.substring(0, path.length - 1) : path;
  final lastDot = trimmed.lastIndexOf('.');
  if (lastDot < 0) return 0;
  return int.tryParse(trimmed.substring(lastDot + 1)) ?? 0;
}

/// `path:status` for each of [banks], comma-separated: the bank table as the
/// install's verify step logs it. Here rather than in the notifier because it
/// prints each bank's row (#2168).
String firmwareBanksLogSummary(Iterable<FirmwareImageUIModel> banks) =>
    banks.map((b) => '${b.rowId.serviceValue}:${b.status}').join(', ');
