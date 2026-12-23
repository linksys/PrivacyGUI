import { test, expect } from '@playwright/test';
import { suiteBase } from '../../harness/base';
import { composeBase, type SourcedAnswers } from '../../harness/base/compose';

const GET_DEVICE_INFO = 'http://linksys.com/jnap/core/GetDeviceInfo';
const GET_WAN_SETTINGS = 'http://linksys.com/jnap/router/GetWANSettings5';
const RECORDED = { [GET_DEVICE_INFO]: { result: 'OK', output: { modelNumber: 'M63TS-EU' } } };

test('a recorded answer joins the base with the recording as its source', () => {
  const base = composeBase(RECORDED, {}, {});

  expect(base.data[GET_DEVICE_INFO]).toEqual(RECORDED[GET_DEVICE_INFO]);
  expect(base.sources[GET_DEVICE_INFO]).toBe('recording');
});

test('a hand-written answer joins the base with its own source', () => {
  const handWritten: SourcedAnswers = {
    [GET_WAN_SETTINGS]: { source: 'JNAP reference, GetWANSettings5', answer: { result: 'OK', output: { wanType: 'DHCP', mtu: 0 } } },
  };

  const base = composeBase(RECORDED, handWritten, {});

  expect(base.data[GET_WAN_SETTINGS]).toEqual({ result: 'OK', output: { wanType: 'DHCP', mtu: 0 } });
  expect(base.sources[GET_WAN_SETTINGS]).toBe('JNAP reference, GetWANSettings5');
});

test('a hand-written answer for a recorded action fails, naming the action', () => {
  const handWritten: SourcedAnswers = {
    [GET_DEVICE_INFO]: { source: 'JNAP reference, GetDeviceInfo', answer: { result: 'OK', output: { modelNumber: 'WHW03' } } },
  };

  expect(() => composeBase(RECORDED, handWritten, {})).toThrow(`${GET_DEVICE_INFO} is recorded; change it with a correction`);
});

test('a correction replaces a recorded answer and names its source', () => {
  const corrections: SourcedAnswers = {
    [GET_DEVICE_INFO]: { source: 'bench record of this router', answer: { result: 'OK', output: { modelNumber: 'M63TS-EU', hardwareVersion: '1' } } },
  };

  const base = composeBase(RECORDED, {}, corrections);

  expect(base.data[GET_DEVICE_INFO]).toEqual({ result: 'OK', output: { modelNumber: 'M63TS-EU', hardwareVersion: '1' } });
  expect(base.sources[GET_DEVICE_INFO]).toBe('bench record of this router');
});

test('a correction of an action the recording does not hold fails, naming the action', () => {
  const corrections: SourcedAnswers = {
    [GET_WAN_SETTINGS]: { source: 'JNAP reference, GetWANSettings5', answer: { result: 'OK', output: { wanType: 'DHCP', mtu: 0 } } },
  };

  expect(() => composeBase(RECORDED, {}, corrections)).toThrow(`${GET_WAN_SETTINGS} is not recorded; write it as a hand-written answer`);
});

test('an answer with an empty source fails, naming the action', () => {
  const handWritten: SourcedAnswers = { [GET_WAN_SETTINGS]: { source: ' ', answer: { result: 'OK', output: { wanType: 'DHCP', mtu: 0 } } } };

  expect(() => composeBase(RECORDED, handWritten, {})).toThrow(`${GET_WAN_SETTINGS} names no source`);
});

test('an answer without a source fails the type check, and fails when the base is built', () => {
  // @ts-expect-error a hand-written answer names its source
  const handWritten: SourcedAnswers = { [GET_WAN_SETTINGS]: { answer: { result: 'OK', output: { wanType: 'DHCP', mtu: 0 } } } };

  expect(() => composeBase(RECORDED, handWritten, {})).toThrow(`${GET_WAN_SETTINGS} names no source`);
});

test('building the base leaves the answers it was given unchanged', () => {
  const recorded = structuredClone(RECORDED);
  const base = composeBase(recorded, {}, {});

  (base.data[GET_DEVICE_INFO].output as Record<string, unknown>).modelNumber = 'changed';

  expect(recorded).toEqual(RECORDED);
});

test('every answer in the suite base names its source', () => {
  const actions = Object.keys(suiteBase.data);

  expect(actions.length, 'the suite base holds answers').toBeGreaterThan(0);
  for (const action of actions) {
    expect(suiteBase.sources[action]?.trim(), `${action} names its source`).toBeTruthy();
  }
});
