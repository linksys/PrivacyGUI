import type { Locator, Page } from '@playwright/test';
import type { Id, PatternId } from './identifiers.generated';

declare const patternBrand: unique symbol;

export type PatternRef = string & { readonly [patternBrand]: true };

export type Hook = Id | PatternRef;

export function pattern(id: PatternId): PatternRef {
  return id as PatternRef;
}

export function part(id: Id, name: string): PatternRef {
  return `${id}-${name}` as PatternRef;
}

export function byId(page: Page, hook: Hook): Locator {
  return page.locator(`[flt-semantics-identifier="${hook}"]`);
}

export function identifierSlug(text: string): string {
  return text
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-|-$/g, '');
}

export function macIdentifierKey(macAddress: string): string {
  return macAddress.toLowerCase().replace(/[^0-9a-f]/g, '');
}

export function dhcpReservationIdentifierKey(macAddress: string): string {
  return macAddress.toLowerCase().replaceAll(':', '-');
}

export function wifiBandIdentifierKey(radioID: string): string {
  return identifierSlug(radioID.replace(/^RADIO_/, '').replace(/\s/g, ''));
}
