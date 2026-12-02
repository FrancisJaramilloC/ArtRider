// Mediciones de layout dentro de la página (basadas en scripts/ui-audit/audit.mjs).
import type { Page } from '@playwright/test';

export const MIN_TOUCH = 44;

export interface LayoutReport {
  viewportWidth: number;
  scrollWidth: number;
  overflowing: string[];
  offscreen: string[];
  smallTargets: string[];
  clippedText: string[];
  marginLeft: number | null;
  marginRight: number | null;
}

// Pestañas: en la web la barra se dibuja arriba (en el teléfono es nativa y va abajo).
const TAB_LABELS = ['Home', 'Reservas', 'Mensajes', 'Perfil', 'Hoy', 'Calendario', 'Anuncios', 'Menú'];

export async function measureLayout(page: Page): Promise<LayoutReport> {
  return page.evaluate(
    ({ minTouch, tabLabels }) => {
      const vw = window.innerWidth;
      const label = (e: Element): string =>
        (e.getAttribute('aria-label') || e.getAttribute('data-testid') || e.textContent || e.tagName).trim().slice(0, 30);
      const visible = (e: Element): boolean => {
        const r = e.getBoundingClientRect();
        const cs = getComputedStyle(e);
        return r.width > 0 && r.height > 0 && cs.visibility !== 'hidden' && cs.display !== 'none';
      };
      const inHScroll = (e: Element): boolean => {
        for (let p = e.parentElement; p; p = p.parentElement) {
          const cs = getComputedStyle(p);
          if ((cs.overflowX === 'auto' || cs.overflowX === 'scroll') && p.scrollWidth > p.clientWidth + 1) return true;
        }
        return false;
      };
      const all = [...document.querySelectorAll('body *')].filter(visible);

      const overflowing = all
        .filter((e) => e.getBoundingClientRect().right > vw + 1 && !inHScroll(e) && getComputedStyle(e).position !== 'fixed')
        .slice(0, 5)
        .map(label);

      const clickable = [...document.querySelectorAll('[role="button"], button, a[href], input, textarea, [role="link"], [role="switch"], [role="tab"]')]
        .filter(visible)
        .filter((e) => !(e.getBoundingClientRect().top < 80 && tabLabels.includes(label(e))));

      const offscreen = clickable
        .filter((e) => {
          const r = e.getBoundingClientRect();
          return (r.left < -1 || r.right > vw + 1) && !inHScroll(e);
        })
        .slice(0, 5)
        .map(label);

      const smallTargets = clickable
        .filter((e) => {
          const r = e.getBoundingClientRect();
          return r.width < minTouch - 0.5 || r.height < minTouch - 0.5;
        })
        .slice(0, 8)
        .map((e) => {
          const r = e.getBoundingClientRect();
          return `${label(e)} ${Math.round(r.width)}×${Math.round(r.height)}`;
        });

      const clippedText = [...document.querySelectorAll('[dir="auto"]')]
        .filter(visible)
        .filter((e) => {
          const cs = getComputedStyle(e);
          const clamp = cs.webkitLineClamp && cs.webkitLineClamp !== 'none';
          const hidden = cs.overflow === 'hidden' || cs.overflowX === 'hidden';
          const ellipsis = cs.textOverflow === 'ellipsis';
          const h = hidden && !clamp && !ellipsis && e.scrollWidth > e.clientWidth + 1;
          const v = hidden && !clamp && e.scrollHeight > e.clientHeight + 2;
          return h || v;
        })
        .slice(0, 5)
        .map(label);

      // Márgenes laterales de los bloques anchos (tarjetas, inputs, botones) bajo la cabecera.
      const blocks = all
        .map((e) => ({ e, r: e.getBoundingClientRect() }))
        .filter(({ e, r }) => r.width >= vw * 0.5 && r.width < vw - 1.5 && r.height >= 24 && r.top > 80 && !inHScroll(e) && getComputedStyle(e).position !== 'fixed');
      const marginLeft = blocks.length ? Math.min(...blocks.map(({ r }) => r.left)) : null;
      const marginRight = blocks.length ? vw - Math.max(...blocks.map(({ r }) => r.right)) : null;

      return {
        viewportWidth: vw,
        scrollWidth: document.documentElement.scrollWidth,
        overflowing,
        offscreen,
        smallTargets,
        clippedText,
        marginLeft,
        marginRight,
      };
    },
    { minTouch: MIN_TOUCH, tabLabels: TAB_LABELS },
  );
}
