import { test, expect } from '@playwright/test';
import { writeCalls } from '../../harness/app';
import { JnapMock } from '../../harness/jnap-mock';
import { defaultSetRules } from '../../harness/set-rules';

const action = (name: string) => `http://linksys.com/jnap/${name}`;

test('writeCalls keeps every call that is not a read, alone or in a transaction, except a firmware check', () => {
  const mock = new JnapMock({
    data: {
      [action('wirelessap/GetRadioInfo3')]: { result: 'OK', output: { radios: [] } },
      [action('core/Reboot2')]: { result: 'OK', output: {} },
      [action('devicelist/DeleteDevice')]: { result: 'OK', output: {} },
    },
    setRules: defaultSetRules,
    adminPassword: 'e2e-admin',
  });
  const set = { action: action('wirelessap/SetRadioSettings3'), request: { radios: [] } };
  const read = { action: action('wirelessap/GetRadioInfo3'), request: {} };
  const reboot = { action: action('core/Reboot2'), request: {} };
  const deleteDevice = { action: action('devicelist/DeleteDevice'), request: { deviceID: 'x' } };
  const install = { action: action('nodes/firmwareupdate/UpdateFirmwareNow'), request: { onlyCheck: false } };

  mock.handle(read.action, {}, {});
  mock.handle(action('nodes/firmwareupdate/UpdateFirmwareNow'), { onlyCheck: true }, {});
  mock.handle(action('core/Transaction'), [read], {});
  mock.handle(action('core/Transaction'), [read, set], {});
  mock.handle(set.action, set.request, {});
  mock.handle(reboot.action, reboot.request, {});
  mock.handle(action('core/Transaction'), [read, deleteDevice], {});
  mock.handle(install.action, install.request, {});

  expect(writeCalls(mock)).toEqual([
    { action: action('core/Transaction'), request: [read, set] },
    set,
    reboot,
    { action: action('core/Transaction'), request: [read, deleteDevice] },
    install,
  ]);
});
