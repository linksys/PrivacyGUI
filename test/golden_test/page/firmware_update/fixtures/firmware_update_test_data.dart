import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/page/_shared/models/system_info_ui_model.dart'
    hide FirmwareImageUIModel;
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/admin/providers/system_info_data_provider.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_auto_update_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_failure.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_image_ui_model.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_check_result.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_ota_install_progress.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_phase.dart';
import 'package:privacy_gui/page/firmware_update/models/firmware_update_state.dart';
import 'package:privacy_gui/page/firmware_update/providers/firmware_banks_data_provider.dart';

// -----------------------------------------------------------------------------
// Firmware Banks Data
// -----------------------------------------------------------------------------

final testActiveBank = FirmwareImageUIModel(
  instance: 1,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.1.'),
  name: 'Bank1',
  version: '1.0.16.26013014',
  status: 'Active',
  available: true,
  isActive: true,
);

final testAvailableBank = FirmwareImageUIModel(
  instance: 2,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.2.'),
  name: 'Bank2',
  version: '1.0.15.25090212',
  status: 'Available',
  available: true,
);

final testUpdatedActiveBank = FirmwareImageUIModel(
  instance: 2,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.2.'),
  name: 'Bank2',
  version: '1.0.17.26050100',
  status: 'Active',
  available: true,
  isActive: true,
);

/// The measured shape of the spare NAND bank: `Available=1` but no readable
/// version, because only the running image can report one.
final testEmptyVersionBank = FirmwareImageUIModel(
  instance: 2,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.2.'),
  alias: 'fw2',
  name: '',
  version: '',
  status: 'Available',
  available: true,
);

/// The virtual third instance. Not a bank — it carries the version the router
/// could update *to*, so it must never appear where banks are listed.
final testOtaInstance = FirmwareImageUIModel(
  instance: 3,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.3.'),
  alias: 'ota',
  name: '',
  version: '2.0.1.26091009',
  status: 'Available',
  available: true,
  isOta: true,
);

/// The same virtual row on a router that is holding nothing.
///
/// `Status=NoImage`, `Available=0`, no version — measured, and the reason #1550's
/// "found nothing" verdict comes from a deadline rather than from a reading: this is
/// also exactly what the row looks like when the router has *never* been asked. What
/// it is not is a router that cannot be asked; that one has no `ota` row at all, and
/// [testBanksData] is it.
final testIdleOtaInstance = FirmwareImageUIModel(
  instance: 3,
  rowId: uspRowId('Device.DeviceInfo.FirmwareImage.3.'),
  alias: 'ota',
  name: '',
  version: '',
  status: 'NoImage',
  available: false,
  isOta: true,
);

FirmwareBanksData get testBanksData => FirmwareBanksData(
      banks: [testActiveBank, testAvailableBank],
    );

/// A router with the fwup stack that is holding nothing to install.
///
/// The pair to [testThreeInstanceBanksData]: same two physical banks, same virtual
/// row, and the row says no. Pumped where a page must offer the check and report
/// nothing found.
FirmwareBanksData get testThreeInstanceBanksDataNoImage => FirmwareBanksData(
      banks: [testActiveBank, testEmptyVersionBank, testIdleOtaInstance],
    );

/// What a 2.0 router with the fwup stack actually reports: two physical banks
/// plus the virtual ota row.
FirmwareBanksData get testThreeInstanceBanksData => FirmwareBanksData(
      banks: [
        FirmwareImageUIModel(
          instance: 1,
          rowId: uspRowId('Device.DeviceInfo.FirmwareImage.1.'),
          alias: 'fw1',
          name: 'Bank1',
          version: '1.0.16.26013014',
          status: 'Active',
          available: true,
          isActive: true,
        ),
        testEmptyVersionBank,
        testOtaInstance,
      ],
    );

FirmwareBanksData get testEmptyBanksData => const FirmwareBanksData(
      banks: [],
    );

// -----------------------------------------------------------------------------
// System Info Data
// -----------------------------------------------------------------------------

const testSystemInfoModel = SystemInfoUIModel(
  manufacturer: 'Linksys',
  modelName: 'M60TB-EU',
  serialNumber: 'ABC123456789',
  hardwareVersion: '1.0',
  softwareVersion: '1.0.16.26013014',
  uptime: 86400,
  totalMemoryBytes: 524288 * 1024,
  freeMemoryBytes: 262144 * 1024,
  cpuUsage: 25,
);

SystemInfoData get testSystemInfoData => const SystemInfoData(
      model: testSystemInfoModel,
    );

// -----------------------------------------------------------------------------
// Firmware Update States
// -----------------------------------------------------------------------------

FirmwareUpdateState get idleNoFileState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.idle,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
    );

FirmwareUpdateState get idleFileSelectedState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.idle,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      selectedFileName: 'linksys-m60tb-1.0.17.img',
      selectedFileSize: 73400320,
      selectedFileMd5: 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6',
    );

/// The OTA page's own busy phase: the check is in flight, so no verdict has
/// arrived yet and there is nothing to install.
///
/// The only phase in the enum that belongs to exactly one page. It has no
/// `selectedFile*`, because an OTA check has no local file, and leaves `otaCheck`
/// at `notChecked`, because that is what it is waiting for — #1550 moved the check
/// from the cloud API to the router and replaced the old `otaInfo`/`otaUpToDate`
/// pair with that one field.
FirmwareUpdateState get checkingOtaState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.checkingOta,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
    );

FirmwareUpdateState get pickingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.picking,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
    );

FirmwareUpdateState get validatingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.validating,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      selectedFileName: 'linksys-m60tb-1.0.17.img',
    );

FirmwareUpdateState get uploadingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.uploading,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      selectedFileName: 'linksys-m60tb-1.0.17.img',
      selectedFileSize: 73400320,
      selectedFileMd5: 'a1b2c3d4e5f6g7h8i9j0k1l2m3n4o5p6',
      uploadedChunks: 50,
      totalChunks: 100,
    );

FirmwareUpdateState get triggeringState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.triggering,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      selectedFileName: 'linksys-m60tb-1.0.17.img',
      selectedFileSize: 73400320,
      uploadedChunks: 100,
      totalChunks: 100,
    );

FirmwareUpdateState get installingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.installing,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      selectedFileName: 'linksys-m60tb-1.0.17.img',
      uploadedChunks: 100,
      totalChunks: 100,
    );

FirmwareUpdateState get rebootingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.rebooting,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
    );

FirmwareUpdateState get verifyingState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.verifying,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
    );

FirmwareUpdateState get doneState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.done,
      activeBank: testUpdatedActiveBank,
      targetBank: testActiveBank,
    );

/// A failed manual upload.
///
/// The failure is a `ServiceError` rather than one of the firmware-specific
/// reasons because that is the shape a dropped upload actually takes, and it is
/// the one that renders through `localizeServiceError` — so a locale sweep over
/// this state exercises both mappers, not just the new one.
FirmwareUpdateState get failedState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.failed,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      failure: FirmwareFailure.serviceError(
        TimeoutError(detail: 'upload timed out after 30 seconds'),
      ),
    );

// -----------------------------------------------------------------------------
// Router-side OTA install states (#1551)
// -----------------------------------------------------------------------------

/// Idle, with a check that found an image. The one state that offers the install.
///
/// Pair it with [testThreeInstanceBanksData]: the offer needs both the verdict and
/// the virtual `ota` row, and dropping either is what a test asserting the button's
/// *absence* has to vary.
FirmwareUpdateState get otaUpdateAvailableState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.idle,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      otaCheck:
          FirmwareOtaCheckResult.updateAvailable(version: '2.0.1.26091009'),
    );

/// Idle, with a check that ran and found nothing.
///
/// The third of the three verdicts, and the one that is *not* the resting state:
/// [FirmwareOtaCheckVerdict.notChecked] is where a page opens and where a failed
/// check lands, so a fixture pinning it cannot photograph the sentence a completed
/// check produces. Pair it with [testThreeInstanceBanksDataNoImage] — the router
/// still has the virtual row, so the check is still offered, and the row says no.
FirmwareUpdateState get otaNoUpdateFoundState => FirmwareUpdateState(
      phase: FirmwareUpdatePhase.idle,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      otaCheck: FirmwareOtaCheckResult.noUpdateFound(),
    );

/// One `fwup_state` reading, in the `installing` phase the poll loop publishes.
///
/// A helper rather than five more top-level finals: what the progress card renders
/// is decided by the reading's `status`, and every caller varies exactly that plus
/// the number. `rawState` is the value the firmware actually publishes for each
/// status, so a card that reads it instead of `status` still gets a real one.
FirmwareUpdateState otaInstallProgressState(
  FirmwareAutoUpdateStatus status, {
  int progress = 0,
  String? rawState,
}) =>
    FirmwareUpdateState(
      phase: FirmwareUpdatePhase.installing,
      activeBank: testActiveBank,
      targetBank: testAvailableBank,
      otaProgress: FirmwareOtaInstallProgress(
        status: status,
        rawProgress: progress,
        rawState: rawState ?? _rawStateFor(status),
      ),
    );

String _rawStateFor(FirmwareAutoUpdateStatus status) => switch (status) {
      FirmwareAutoUpdateStatus.idle => '0',
      FirmwareAutoUpdateStatus.checking => '1',
      FirmwareAutoUpdateStatus.downloading => '3',
      FirmwareAutoUpdateStatus.installing => '4',
      FirmwareAutoUpdateStatus.rebooting => '5',
      // Not in the domain of `mapAutoUpdateStatus`, which is the point: REQ-A7 is
      // about a firmware that grows a sixth value.
      FirmwareAutoUpdateStatus.unknown => '7',
    };

/// The router could not be asked about its firmware at all.
///
/// `phase` stays `idle` on purpose — this is the state whose whole requirement is
/// that it is not an install failure. See [FirmwareUpdateState.stateReadError].
FirmwareUpdateState get firmwareStateUnreadableState =>
    const FirmwareUpdateState(
      phase: FirmwareUpdatePhase.idle,
      stateReadError: 'Network error: the router did not respond',
    );
