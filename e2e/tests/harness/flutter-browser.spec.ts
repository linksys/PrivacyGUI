import { test, expect, type Page } from '@playwright/test';
import { pressById, scrollToId } from '../../harness/flutter';
import { pattern } from '../../harness/selectors';

const WHEEL_SCROLLED_PAGE = `<!doctype html>
<style>
  body { margin: 0; }
  #view { position: fixed; inset: 0; overflow: hidden; }
  #content { position: absolute; top: 0; left: 0; width: 100%; height: 1600px; }
  #bar { position: fixed; left: 0; right: 0; bottom: 0; height: 80px; background: #eee; z-index: 1; }
  .card { position: absolute; left: 20px; width: 300px; height: 56px; }
</style>
<div id="view"><div id="content"></div></div>
<div id="bar"></div>
<script>
  const content = document.getElementById('content');
  let offset = 0;
  const lazyCard = () => {
    if (offset < 500 || document.querySelector('.card')) return;
    const card = document.createElement('flt-semantics');
    card.className = 'card';
    card.style.top = '1000px';
    card.setAttribute('flt-semantics-identifier', 'local-network-dhcp-reservations');
    content.appendChild(card);
  };
  addEventListener('wheel', (event) => {
    offset = Math.max(0, Math.min(1600 - innerHeight, offset + event.deltaY));
    content.style.top = -offset + 'px';
    lazyCard();
  });
</script>`;

async function hitsItsCenter(page: Page, id: string): Promise<boolean> {
  return page.evaluate((id) => {
    const target = document.querySelector(`[flt-semantics-identifier="${id}"]`);
    if (!target) return false;
    const box = target.getBoundingClientRect();
    const hit = document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2);
    return hit !== null && target.contains(hit);
  }, id);
}

test('scrollToId wheels the page until the identifier exists and nothing covers it', async ({ page }) => {
  await page.setContent(WHEEL_SCROLLED_PAGE);

  await scrollToId(page, 'local-network-dhcp-reservations');

  expect(await hitsItsCenter(page, 'local-network-dhcp-reservations')).toBe(true);
});

test('scrollToId fails naming an identifier that never comes into view', async ({ page }) => {
  await page.setContent(WHEEL_SCROLLED_PAGE);

  await expect(scrollToId(page, 'dhcp-reservation-add')).rejects.toThrow('dhcp-reservation-add did not scroll into view');
});

test('pressById activates a control from the keyboard, inside a node marked disabled', async ({ page }) => {
  await page.setContent(`<!doctype html>
    <flt-semantics role="checkbox" aria-disabled="true">
      <flt-semantics flt-semantics-identifier="dhcp-reservation-edit-00-00-5e-00-53-01">
        <flt-semantics role="button" tabindex="0">edit</flt-semantics>
      </flt-semantics>
    </flt-semantics>
    <script>
      document.querySelector('[role=button]').addEventListener('keydown', (event) => {
        if (event.key === 'Enter') document.title = 'pressed';
      });
    </script>`);

  await pressById(page, pattern('dhcp-reservation-edit-00-00-5e-00-53-01'));

  await expect(page).toHaveTitle('pressed');
});
