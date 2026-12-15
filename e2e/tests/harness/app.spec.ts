import { test, expect } from '@playwright/test';
import { writeCalls } from '../../harness/app';
import { JnapMock } from '../../harness/jnap-mock';
import { defaultSetRules } from '../../harness/set-rules';

const action = (name: string) => `http://linksys.com/jnap/${name}`;

test('writeCalls keeps every call that writes, alone or in a transaction, and nothing else', () => {
  const mock = new JnapMock({
    data: { [action('wirelessap/GetRadioInfo3')]: { result: 'OK', output: { radios: [] } } },
    setRules: defaultSetRules,
    adminPassword: 'e2e-admin',
  });
  const set = { action: action('wirelessap/SetRadioSettings3'), request: { radios: [] } };
  const read = { action: action('wirelessap/GetRadioInfo3'), request: {} };

  mock.handle(read.action, {}, {});
  mock.handle(action('nodes/firmwareupdate/UpdateFirmwareNow'), { onlyCheck: true }, {});
  mock.handle(action('core/Transaction'), [read], {});
  mock.handle(action('core/Transaction'), [read, set], {});
  mock.handle(set.action, set.request, {});

  expect(writeCalls(mock)).toEqual([
    { action: action('core/Transaction'), request: [read, set] },
    set,
  ]);
});
