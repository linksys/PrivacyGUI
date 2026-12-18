import { expect, type Locator, type Page } from '@playwright/test';
import { byId, type Hook } from './selectors';

export async function waitForFlutterReady(page: Page): Promise<void> {
  await page.locator('flt-semantics-host').waitFor({ state: 'attached', timeout: 60_000 });
}

export async function waitForId(page: Page, hook: Hook, timeout = 30_000): Promise<Locator> {
  const target = byId(page, hook).first();
  await target.waitFor({ state: 'visible', timeout });
  return target;
}

export async function clickById(page: Page, hook: Hook): Promise<void> {
  await (await waitForId(page, hook)).click();
}

// A pointer event puts the engine in pointer gesture mode for 500 ms, during which
// the semantics <input> ignores focus, so the field is focused without a click.
export async function fillById(page: Page, hook: Hook, value: string): Promise<void> {
  const container = await waitForId(page, hook);
  const nested = container.locator('flt-semantics input');
  const input = (await nested.count()) > 0 ? nested.first() : container.locator('input').first();
  await page.waitForTimeout(550);
  await input.evaluate((el: HTMLInputElement) => el.focus());
  try {
    await expect
      .poll(async () => {
        const active = await input.evaluate((el) => el === document.activeElement);
        if (!active) await input.evaluate((el: HTMLInputElement) => el.focus());
        return active;
      })
      .toBe(true);
    const readValue = () => input.evaluate((el: HTMLInputElement) => el.value);
    for (let attempt = 1; ; attempt++) {
      const existing = (await readValue()).length;
      await page.keyboard.press('End');
      for (let i = 0; i < existing; i++) await page.keyboard.press('Backspace');
      await expect.poll(readValue).toBe('');
      // The engine takes the emptied value a moment later and drops a key typed before that; if one is still lost, type again.
      await page.waitForTimeout(300);
      await page.keyboard.type(value, { delay: 30 });
      try {
        await expect.poll(readValue, { timeout: 2_000 }).toBe(value);
        break;
      } catch (error) {
        if (attempt === 2) throw error;
      }
    }
    await page.keyboard.press('Tab');
    await expect.poll(() => input.evaluate((el) => el === document.activeElement), { message: `${hook} kept the focus after Tab` }).toBe(false);
  } finally {
    if ((await input.getAttribute('type')) === 'password') {
      await input.evaluate((el: HTMLInputElement) => el.blur());
      await releaseSecureInput(page);
    }
  }
}

async function releaseSecureInput(page: Page): Promise<void> {
  const blank = await page.context().newPage();
  await blank.close();
  await page.bringToFront();
}
