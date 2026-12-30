import 'package:flutter_test/flutter_test.dart';
import 'package:privacy_gui/page/_shared/models/wifi_band.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/page/_shared/models/wifi_radio_ui_model.dart';
import 'package:privacy_gui/page/channel_finder/models/auto_channel_status.dart';

import '../../../mocks/test_data/wifi_settings_test_data.dart';

/// The last scheduled check, and a time before and after it.
final _checkedAt = DateTime.utc(2026, 12, 11, 2);
final _beforeCheck = DateTime.utc(2026, 12, 9, 15);
final _afterCheck = DateTime.utc(2026, 12, 12, 9);

/// A 5 GHz radio on channel 36, Auto channel on, last checked at [_checkedAt].
WifiRadioUIModel _radio({
  bool enable = true,
  bool autoChannelEnable = true,
  int channelInUse = 36,
  DateTime? checkedAt,
  bool noCheckTime = false,
  AutoChannelCheckResult? result = AutoChannelCheckResult.kept,
  ChannelSelectionReason? reason = ChannelSelectionReason.autoStartup,
  DateTime? changedAt,
}) =>
    WifiSettingsTestData.createRadioUIModel(
      instancePath: 'Device.WiFi.Radio.2.',
      band: '5GHz',
      enable: enable,
      channel: 36,
      channelInUse: channelInUse,
      autoChannelEnable: autoChannelEnable,
      autoChannelCheckTime: noCheckTime ? null : checkedAt ?? _checkedAt,
      autoChannelCheckResult: result,
      channelSelectionReason: reason,
      channelLastChangedAt: changedAt ?? _beforeCheck,
    );

void main() {
  // The table in #2010's body, one row per test.
  group('of', () {
    test('Auto on, the check kept the channel', () {
      expect(
        AutoChannelStatus.of(_radio()),
        AutoChannelStatus(
            band: '5GHz',
            wifiBand: WifiBand.ghz5,
            kind: AutoChannelStatusKind.kept,
            checkedAt: _checkedAt),
      );
    });

    test('Auto on, the check moved the radio: the channel it is on now', () {
      final status = AutoChannelStatus.of(_radio(
          result: AutoChannelCheckResult.changed,
          channelInUse: 149,
          reason: ChannelSelectionReason.autoRefresh,
          changedAt: _checkedAt));

      expect(status?.kind, AutoChannelStatusKind.changed);
      expect(status?.checkedAt, _checkedAt);
      expect(status?.channel, 149);
    });

    // PR #2116 review (Hank, W1): a check record survives a later move, and
    // the bench showed one (2026-12-15, M60 `2.0.5.26121310`): turning Auto
    // back on restarted the radio, which re-ran ACS (`Auto_Startup`), while the
    // check's `Changed` stayed. Any save that restarts the radio does the same.
    test(
        'Changed, then moved again for another reason: the line names no '
        'channel, since the one in use is not the check\'s', () {
      for (final reason in [
        ChannelSelectionReason.autoStartup,
        ChannelSelectionReason.unknown,
        null,
      ]) {
        final status = AutoChannelStatus.of(_radio(
            result: AutoChannelCheckResult.changed,
            channelInUse: 36,
            reason: reason,
            changedAt: _afterCheck));

        expect(status?.kind, AutoChannelStatusKind.changed, reason: '$reason');
        expect(status?.checkedAt, _checkedAt, reason: '$reason');
        expect(status?.channel, isNull, reason: '$reason');
      }
    });

    test('Auto on, the check did not finish', () {
      final status =
          AutoChannelStatus.of(_radio(result: AutoChannelCheckResult.failed));

      expect(status?.kind, AutoChannelStatusKind.failed);
      expect(status?.checkedAt, _checkedAt);
    });

    test('Auto on, not checked yet', () {
      expect(
        AutoChannelStatus.of(
            _radio(result: AutoChannelCheckResult.none, noCheckTime: true)),
        const AutoChannelStatus(
            band: '5GHz',
            wifiBand: WifiBand.ghz5,
            kind: AutoChannelStatusKind.notChecked),
      );
    });

    test('Auto on, a radar move after the last check wins over the check', () {
      final status = AutoChannelStatus.of(_radio(
          channelInUse: 100,
          reason: ChannelSelectionReason.autoDfs,
          changedAt: _afterCheck));

      expect(status?.kind, AutoChannelStatusKind.movedByRadar);
      expect(status?.channel, 100);
    });

    test('Auto on, a radar move before the last check is the check\'s line',
        () {
      final status = AutoChannelStatus.of(_radio(
          reason: ChannelSelectionReason.autoDfs, changedAt: _beforeCheck));

      expect(status?.kind, AutoChannelStatusKind.kept);
    });

    test('Auto on, a radar move with no check yet is the radar move', () {
      final status = AutoChannelStatus.of(_radio(
          result: AutoChannelCheckResult.none,
          noCheckTime: true,
          reason: ChannelSelectionReason.autoDfs));

      expect(status?.kind, AutoChannelStatusKind.movedByRadar);
    });

    // FWDEV#324: "a radar detection on a DFS channel moves the radio even
    // with Auto off".
    test('Auto off, moved by radar', () {
      final status = AutoChannelStatus.of(_radio(
          autoChannelEnable: false,
          channelInUse: 100,
          reason: ChannelSelectionReason.autoDfs,
          changedAt: _beforeCheck));

      expect(status?.kind, AutoChannelStatusKind.movedByRadar);
      expect(status?.channel, 100);
    });

    // usp_framework#133: a radio on a fixed channel keeps the record of its
    // last check from before, "so show it only while autoChannelEnable is on".
    test('Auto off: off, and the old check record is not read', () {
      expect(
        AutoChannelStatus.of(_radio(
            autoChannelEnable: false, reason: ChannelSelectionReason.manual)),
        const AutoChannelStatus(
            band: '5GHz',
            wifiBand: WifiBand.ghz5,
            kind: AutoChannelStatusKind.off),
      );
    });

    test('a radio that is off has no line', () {
      expect(AutoChannelStatus.of(_radio(enable: false)), isNull);
      expect(
          AutoChannelStatus.of(_radio(enable: false, autoChannelEnable: false)),
          isNull);
    });

    test('Auto on and no check record reported: no line', () {
      expect(AutoChannelStatus.of(_radio(result: null, reason: null)), isNull);
    });

    test('an outcome with no time is left out, not shown with an age', () {
      expect(AutoChannelStatus.of(_radio(noCheckTime: true)), isNull);
    });

    test('a moved radio whose channel is unknown keeps an unknown channel', () {
      // Built directly: the test data builder reads a null channelInUse as
      // "the configured channel".
      final status = AutoChannelStatus.of(WifiRadioUIModel(
        rowId: uspRowId('Device.WiFi.Radio.2.'),
        band: '5GHz',
        wifiBand: WifiBand.ghz5,
        enable: true,
        transmitPower: -1,
        maxBitRate: 4804,
        channel: 36,
        channelInUse: null,
        autoChannelEnable: true,
        channelBandwidth: '80MHz',
        supportedStandards: 'a,n,ac,ax',
        autoChannelCheckTime: _checkedAt,
        autoChannelCheckResult: AutoChannelCheckResult.changed,
      ));

      expect(status?.kind, AutoChannelStatusKind.changed);
      expect(status?.channel, isNull);
    });
  });

  group('ofRadios', () {
    test('one line per enabled radio, 2.4 GHz first', () {
      final statuses = AutoChannelStatus.ofRadios([
        WifiSettingsTestData.createRadioUIModel(
            band: '6GHz', autoChannelEnable: false),
        WifiSettingsTestData.createRadioUIModel(
            band: '5GHz', autoChannelEnable: false, enable: false),
        WifiSettingsTestData.createRadioUIModel(
            band: '2.4GHz', autoChannelEnable: false),
      ]);

      expect(statuses.map((s) => s.band), ['2.4GHz', '6GHz']);
    });

    test('no radios, no lines', () {
      expect(AutoChannelStatus.ofRadios(const []), isEmpty);
    });
  });
}
