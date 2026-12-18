import type { Page } from '@playwright/test';
import {
  editWifiName,
  editWifiPassword,
  expectRadiosUnchanged,
  openAndLogIn,
  openWifiSettings,
  readWifiSave,
  saveWifiSettings,
  type Radio,
} from '../../harness/app';
import { recordedOutput, test, expect } from '../../harness/app-test';
import { clickById, waitForId } from '../../harness/flutter';
import { identifierSlug, pattern, wifiBandIdentifierKey } from '../../harness/selectors';

interface RecordedRadio extends Radio {
  supportedSecurityTypes: string[];
}

interface BandChange {
  field: string;
  change(page: Page, band: RecordedRadio): Promise<void>;
  expectSent(sent: Radio, band: RecordedRadio): void;
}

const NEW_NAME = 'E2E Advanced Band';
const NEW_PASSWORD = 'e2e-band-pass-1';

const recordedRadios = recordedOutput('wirelessap/GetRadioInfo').radios as RecordedRadio[];
const changedBand = recordedRadios[recordedRadios.length - 1];

const changes: BandChange[] = [
  {
    field: 'name',
    change: (page, band) => editWifiName(page, pattern(`wifi-name-${wifiBandIdentifierKey(band.radioID)}`), NEW_NAME),
    expectSent: (sent) => expect(sent.settings.ssid, `${sent.radioID} name`).toBe(NEW_NAME),
  },
  {
    field: 'password',
    change: (page, band) =>
      editWifiPassword(page, pattern(`wifi-password-${wifiBandIdentifierKey(band.radioID)}`), NEW_PASSWORD),
    expectSent: (sent) => expect(sent.settings.wpaPersonalSettings?.passphrase, `${sent.radioID} password`).toBe(NEW_PASSWORD),
  },
  {
    field: 'security mode',
    change: async (page, band) => {
      await clickById(page, pattern(`wifi-security-mode-${wifiBandIdentifierKey(band.radioID)}`));
      await clickById(page, pattern(`wifi-security-mode-item-${identifierSlug(otherSecurityMode(band))}`));
      await clickById(page, 'wifi-security-mode-ok');
    },
    expectSent: (sent, band) => expect(sent.settings.security, `${sent.radioID} security mode`).toBe(otherSecurityMode(band)),
  },
];

function otherSecurityMode(band: RecordedRadio): string {
  const mode = band.supportedSecurityTypes.find((type) => type !== band.settings.security && type.endsWith('-Personal'));
  if (!mode) throw new Error(`${band.radioID} supports no other personal security mode`);
  return mode;
}

for (const { field, change, expectSent } of changes) {
  test(`changing one band's ${field} in advanced mode changes only that band`, async ({ page, mock }) => {
    await openAndLogIn(page);
    await openWifiSettings(page);
    await clickById(page, 'wifi-quick-setup');
    await waitForId(page, pattern(`wifi-name-${wifiBandIdentifierKey(changedBand.radioID)}`));
    await change(page, changedBand);
    await saveWifiSettings(page);

    const { radios } = await readWifiSave(mock);
    expect(radios.map((r) => r.radioID).sort(), 'every band is sent').toEqual(recordedRadios.map((r) => r.radioID).sort());
    expectSent(radios.find((r) => r.radioID === changedBand.radioID)!, changedBand);
    expectRadiosUnchanged(radios.filter((r) => r.radioID !== changedBand.radioID), recordedRadios);
  });
}
