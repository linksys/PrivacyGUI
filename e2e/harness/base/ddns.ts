import type { SourcedAnswers } from './compose';

const JNAP = 'http://linksys.com/jnap/';

export const ddnsAnswers: SourcedAnswers = {
  [`${JNAP}ddns/GetDDNSSettings`]: {
    source: 'JNAP reference, ddns/GetDDNSSettings, with DDNS off (DDNSProvider None), as on a router out of the box, so with no provider settings.',
    answer: { result: 'OK', output: { ddnsProvider: 'None' } },
  },
  [`${JNAP}ddns/GetSupportedDDNSProviders`]: {
    source:
      "JNAP reference, ddns/GetSupportedDDNSProviders, with every value of the DDNSProvider enumeration: the recorded services include ddns, and the 1.x app has a form for each provider. The reference sample's lone None is a placeholder.",
    answer: { result: 'OK', output: { supportedDDNSProviders: ['None', 'DynDNS', 'TZO', 'No-IP'] } },
  },
  [`${JNAP}ddns/GetDDNSStatus2`]: {
    source: 'JNAP reference, ddns/GetDDNSStatus2, with the DDNSStatus2 value of DDNS turned off.',
    answer: { result: 'OK', output: { status: 'NotEnabled' } },
  },
};
