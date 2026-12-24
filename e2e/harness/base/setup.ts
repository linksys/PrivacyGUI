import type { SourcedAnswers } from './compose';

const JNAP = 'http://linksys.com/jnap/';

export const setupAnswers: SourcedAnswers = {
  [`${JNAP}nodes/setup/GetAutoMasterStatus`]: {
    source:
      'Not in the JNAP reference (Setup12). The shape is GetAutoMasterStatusResponse in lib/core/jnap/models/auto_master_status.dart; Failed is what this M63TS-EU answered right after a reset and after PnP (docs vault, raw/bench-1923-2026-11-25/RESULT.md).',
    answer: { result: 'OK', output: { autoMasterStatus: 'Failed' } },
  },
  [`${JNAP}nodes/setup/GetSimpleWiFiSettings`]: {
    source: 'JNAP reference, nodes/setup/GetSimpleWiFiSettings: one SimpleWiFiSettings for each recorded radio, with the band, SSID, security and passphrase of the recorded GetRadioInfo3.',
    answer: {
      result: 'OK',
      output: {
        simpleWiFiSettings: [
          { band: '2.4GHz', ssid: 'E2E-WiFi-1', security: 'WPA2-Personal', passphrase: 'e2e-pass-0001' },
          { band: '5GHz', ssid: 'E2E-WiFi-1', security: 'WPA2-Personal', passphrase: 'e2e-pass-0001' },
        ],
      },
    },
  },
  [`${JNAP}nodes/autoonboarding/GetBluetoothAutoOnboardingSettings`]: {
    source: 'JNAP reference sample of nodes/autoonboarding/GetBluetoothAutoOnboardingSettings; the recorded services include nodes/autoonboarding.',
    answer: { result: 'OK', output: { isAutoOnboardingEnabled: true } },
  },
};
