// Composed scenes, not builders — see `test/mocks/test_data/` one directory up.
//
// The two are different kinds of fixture and used to be different kinds of file
// with the same name: `wifi_settings_test_data.dart` existed here and there with
// different contents, and `devices_test_data.dart` did too. CLAUDE.md documents
// exactly one location for test data, so an author autocompleting the wrong import
// got a fixture that did not match the provider overrides it was paired with —
// which for a page- or card-family cell renders `AppLoader` instead of the page,
// the failure `PageSurfaceCase.requires` exists to catch and which reads as green
// in any suite that does not use it.
//
// The split, as the names now say it:
//
// * `test_data/<feature>_test_data.dart` — a class of static factory methods over
//   USP codegen models, parameterised with defaults (constitution Article I
//   §1.6.2). What a unit test calls to build the one object it is about.
// * `test_data/scenes/<feature>_scene_data.dart` — top-level finals holding whole
//   composed states, ready to hand to a provider override. What a golden, a
//   density test or a layout-gate cell pumps a real page with.

import 'package:privacy_gui/core/errors/service_error.dart';
import 'package:privacy_gui/core/usp/models/usp_row_id.dart';
import 'package:privacy_gui/framework/preservable.dart';
import 'package:privacy_gui/page/_shared/models/port_forwarding_rule_ui_model.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_forwarding_page_feature_state.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_forwarding_page_settings.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_forwarding_page_status.dart';
import 'package:privacy_gui/page/port_forwarding/models/port_triggering_rule_ui_model.dart';

// ---------------------------------------------------------------------------
// Sample Port Forwarding Rules
// ---------------------------------------------------------------------------

final httpServerRule = PortForwardingRuleUIModel(
  rowId: uspRowId('Device.NAT.PortMapping.1'),
  description: 'HTTP Server',
  externalPort: 80,
  externalPortEndRange: 0,
  internalPort: 80,
  internalClient: '192.168.1.100',
  protocol: 'TCP',
  enabled: true,
);

final sshRule = PortForwardingRuleUIModel(
  rowId: uspRowId('Device.NAT.PortMapping.2'),
  description: 'SSH Access',
  externalPort: 22,
  externalPortEndRange: 0,
  internalPort: 22,
  internalClient: '192.168.1.100',
  protocol: 'TCP',
  enabled: true,
);

final gameServerRangeRule = PortForwardingRuleUIModel(
  rowId: uspRowId('Device.NAT.PortMapping.3'),
  description: 'Game Server',
  externalPort: 3074,
  externalPortEndRange: 3080,
  internalPort: 3074,
  internalClient: '192.168.1.50',
  protocol: 'Both',
  enabled: true,
);

final mediaStreamingRangeRule = PortForwardingRuleUIModel(
  rowId: uspRowId('Device.NAT.PortMapping.4'),
  description: 'Media Streaming',
  externalPort: 8000,
  externalPortEndRange: 8010,
  internalPort: 8000,
  internalClient: '192.168.1.200',
  protocol: 'UDP',
  enabled: false,
);

// ---------------------------------------------------------------------------
// Sample Port Triggering Rules
// ---------------------------------------------------------------------------

const ftpTriggerRule = PortTriggeringRuleUIModel(
  instancePath: 'Device.NAT.PortTrigger.1',
  enabled: true,
  description: 'FTP Transfer',
  triggerPort: 21,
  triggerPortEndRange: 0,
  triggerProtocol: 'TCP',
  forwardRules: [
    PortTriggerForwardRuleUIModel(
      instancePath: 'Device.NAT.PortTrigger.1.Rule.1',
      forwardPort: 1024,
      forwardPortEndRange: 1030,
      forwardProtocol: 'TCP',
    ),
  ],
);

const ircTriggerRule = PortTriggeringRuleUIModel(
  instancePath: 'Device.NAT.PortTrigger.2',
  enabled: false,
  description: 'IRC Chat',
  triggerPort: 6667,
  triggerPortEndRange: 6669,
  triggerProtocol: 'TCP',
  forwardRules: [
    PortTriggerForwardRuleUIModel(
      instancePath: 'Device.NAT.PortTrigger.2.Rule.1',
      forwardPort: 113,
      forwardPortEndRange: 0,
      forwardProtocol: 'TCP',
    ),
  ],
);

// ---------------------------------------------------------------------------
// State Factories
// ---------------------------------------------------------------------------

/// Data state with sample forwarding and triggering rules.
PortForwardingPageFeatureState dataState({
  List<PortForwardingRuleUIModel>? forwardingRules,
  List<PortTriggeringRuleUIModel> triggeringRules = const [
    ftpTriggerRule,
    ircTriggerRule,
  ],
}) {
  final settings = PortForwardingPageSettings(
    forwardingRules: forwardingRules ??
        [httpServerRule, sshRule, gameServerRangeRule, mediaStreamingRangeRule],
    triggeringRules: triggeringRules,
  );
  return PortForwardingPageFeatureState(
    settings: Preservable(original: settings, current: settings),
    status: const PortForwardingPageStatus(),
  );
}

/// Every list at FWDEV#204's limit: 50 single-port, 25 range and 25 triggering
/// rules, so all three Add buttons are disabled.
PortForwardingPageFeatureState get fullDataState => dataState(
      forwardingRules: [
        for (var i = 0; i < 50; i++)
          PortForwardingRuleUIModel(
            rowId: uspRowId('Device.NAT.PortMapping.${i + 1}.'),
            description: 'Single $i',
            externalPort: 10000 + i,
            internalPort: 80,
            internalClient: '192.168.1.${100 + i}',
            protocol: 'TCP',
            enabled: true,
          ),
        for (var i = 0; i < 25; i++)
          PortForwardingRuleUIModel(
            rowId: uspRowId('Device.NAT.PortMapping.${51 + i}.'),
            description: 'Range $i',
            externalPort: 20000 + i * 10,
            externalPortEndRange: 20000 + i * 10 + 5,
            internalPort: 20000 + i * 10,
            internalClient: '192.168.1.${150 + i}',
            protocol: 'UDP',
            enabled: true,
          ),
      ],
      triggeringRules: [
        for (var i = 0; i < 25; i++)
          PortTriggeringRuleUIModel(
            instancePath: 'Device.NAT.PortTrigger.${i + 1}.',
            enabled: true,
            description: 'Trigger $i',
            triggerPort: 30000 + i,
            triggerProtocol: 'Both',
            forwardRules: [
              PortTriggerForwardRuleUIModel(
                forwardPort: 40000 + i,
                forwardProtocol: 'Both',
              ),
            ],
          ),
      ],
    );

/// Data state with empty lists (no rules configured).
PortForwardingPageFeatureState get emptyDataState {
  const settings = PortForwardingPageSettings();
  return PortForwardingPageFeatureState(
    settings: Preservable(original: settings, current: settings),
    status: const PortForwardingPageStatus(),
  );
}

/// Dirty state: a new rule has been added locally but not saved.
PortForwardingPageFeatureState dirtyState({bool isSaving = false}) {
  final original = PortForwardingPageSettings(
    forwardingRules: [httpServerRule, sshRule],
    triggeringRules: const [ftpTriggerRule],
  );

  const newRule = PortForwardingRuleUIModel(
    rowId: null,
    description: 'Minecraft Server',
    externalPort: 25565,
    externalPortEndRange: 0,
    internalPort: 25565,
    internalClient: '192.168.1.150',
    protocol: 'TCP',
    enabled: true,
  );

  final current = PortForwardingPageSettings(
    forwardingRules: [httpServerRule, sshRule, newRule],
    triggeringRules: const [ftpTriggerRule],
  );

  return PortForwardingPageFeatureState(
    settings: Preservable(original: original, current: current),
    status: PortForwardingPageStatus(isSaving: isSaving),
  );
}

/// Error state: fetch failed.
PortForwardingPageFeatureState get errorState => PortForwardingPageFeatureState(
      settings: Preservable(
        original: const PortForwardingPageSettings(),
        current: const PortForwardingPageSettings(),
      ),
      status: const PortForwardingPageStatus(
        error: ConnectivityError(detail: 'Connection failed'),
      ),
    );
