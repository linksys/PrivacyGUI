import { expect, type Locator, type Page } from '@playwright/test';
import { byId, type Hook } from './selectors';

const MAX_WHEELS = 20;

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

// The engine scrolls on wheel events only; Playwright's own scrolling moves the semantics DOM, not the painted page.
export async function scrollToId(page: Page, hook: Hook): Promise<void> {
  const target = byId(page, hook).first();
  const viewport = page.viewportSize()!;
  await page.mouse.move(viewport.width / 2, viewport.height / 2);
  for (let wheels = 0; ; wheels++) {
    const place = (await target.count()) > 0 ? await target.evaluate(placeInView) : 'below';
    if (place === 'visible') return;
    if (wheels === MAX_WHEELS) throw new Error(`${hook} did not scroll into view`);
    await page.mouse.wheel(0, place === 'above' ? -200 : 200);
    // Two frames: the engine applies the scroll in one and writes the semantics tree after it.
    await page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  }
}

function placeInView(element: Element): 'visible' | 'above' | 'below' {
  const box = element.getBoundingClientRect();
  if (box.bottom <= 0) return 'above';
  const hit = document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2);
  return hit !== null && element.contains(hit) ? 'visible' : 'below';
}

// A control inside a semantics node marked disabled refuses a click; a keyboard user still reaches it.
export async function pressById(page: Page, hook: Hook): Promise<void> {
  const control = (await waitForId(page, hook)).locator('[tabindex]').first();
  await focusWithoutClick(page, control);
  await page.keyboard.press('Enter');
}

export async function fillById(page: Page, hook: Hook, value: string): Promise<void> {
  const container = await waitForId(page, hook);
  const nested = container.locator('flt-semantics input');
  const input = (await nested.count()) > 0 ? nested.first() : container.locator('input').first();
  try {
    await focusWithoutClick(page, input);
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

// A pointer event puts the engine in pointer gesture mode for 500 ms, during which
// a semantics node ignores focus, so it is focused without a click.
async function focusWithoutClick(page: Page, target: Locator): Promise<void> {
  await page.waitForTimeout(550);
  await target.evaluate((el: HTMLElement) => el.focus());
  await expect
    .poll(async () => {
      const active = await target.evaluate((el) => el === document.activeElement);
      if (!active) await target.evaluate((el: HTMLElement) => el.focus());
      return active;
    })
    .toBe(true);
}

async function releaseSecureInput(page: Page): Promise<void> {
  const blank = await page.context().newPage();
  await blank.close();
  await page.bringToFront();
}
