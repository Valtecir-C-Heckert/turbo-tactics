import { drawCarBody } from './carSprite';
import { BLUEPRINT_MAP, BOARD_COLS, BOARD_ROWS } from './data';
import { type HexMetrics, hexToPixel, traceHexPath } from './hex';
import type { GameState, UnitInstance } from './types';

export interface RenderContextState {
  hoverHex: { col: number; row: number } | null;
  draggingUnit: UnitInstance | null;
  dragPos: { x: number; y: number } | null;
}

export function renderArena(
  ctx: CanvasRenderingContext2D,
  width: number,
  height: number,
  state: GameState,
  metrics: HexMetrics,
  ui: RenderContextState,
): void {
  ctx.clearRect(0, 0, width, height);

  // Asphalt arena base with subtle stadium spotlight
  const bgGrad = ctx.createRadialGradient(
    width * 0.5,
    height * 0.5,
    40,
    width * 0.5,
    height * 0.5,
    Math.max(width, height) * 0.68,
  );
  bgGrad.addColorStop(0, '#18202c');
  bgGrad.addColorStop(0.65, '#101620');
  bgGrad.addColorStop(1, '#0a0e16');
  ctx.fillStyle = bgGrad;
  ctx.fillRect(0, 0, width, height);

  // Subtle racetrack arena frame around the hex grid
  const topLeft = hexToPixel(0, 0, metrics);
  const botRight = hexToPixel(BOARD_COLS - 1, BOARD_ROWS - 1, metrics);
  const padX = metrics.width * 0.72;
  const padY = metrics.radius * 1.15;
  const rx = topLeft.x - padX;
  const ry = topLeft.y - padY;
  const rw = botRight.x - topLeft.x + padX * 2 + metrics.width * 0.5;
  const rh = botRight.y - topLeft.y + padY * 2;

  ctx.save();
  ctx.strokeStyle = 'rgba(255, 255, 255, 0.06)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.roundRect(rx, ry, rw, rh, 20);
  ctx.stroke();

  // Center track divider line between Enemy (rows 0-2) and Player (rows 3-5)
  const midY = (hexToPixel(0, 2, metrics).y + hexToPixel(0, 3, metrics).y) / 2;
  ctx.setLineDash([12, 10]);
  ctx.strokeStyle = 'rgba(255, 214, 51, 0.22)';
  ctx.lineWidth = 2;
  ctx.beginPath();
  ctx.moveTo(rx + 18, midY);
  ctx.lineTo(rx + rw - 18, midY);
  ctx.stroke();
  ctx.setLineDash([]);
  ctx.restore();

  // Draw hex tiles
  for (let row = 0; row < BOARD_ROWS; row++) {
    const isPlayerSide = row >= 3;
    for (let col = 0; col < BOARD_COLS; col++) {
      const { x, y } = hexToPixel(col, row, metrics);
      const isHover = ui.hoverHex?.col === col && ui.hoverHex?.row === row;
      const isValidDrop = Boolean(ui.draggingUnit && state.phase === 'prep' && isPlayerSide);

      traceHexPath(ctx, x, y, metrics.radius - 2.5);

      if (isHover && isValidDrop) {
        ctx.fillStyle = 'rgba(0, 229, 255, 0.26)';
      } else if (isHover) {
        ctx.fillStyle = 'rgba(255, 255, 255, 0.09)';
      } else if (isPlayerSide) {
        ctx.fillStyle = isValidDrop
          ? 'rgba(0, 229, 255, 0.08)'
          : 'rgba(24, 38, 56, 0.55)';
      } else {
        ctx.fillStyle = 'rgba(42, 24, 34, 0.42)';
      }
      ctx.fill();

      ctx.lineWidth = isHover && isValidDrop ? 2.2 : 1.2;
      if (isHover && isValidDrop) {
        ctx.strokeStyle = '#00e5ff';
      } else if (isPlayerSide) {
        ctx.strokeStyle = isValidDrop
          ? 'rgba(0, 229, 255, 0.34)'
          : 'rgba(78, 168, 255, 0.22)';
      } else {
        ctx.strokeStyle = 'rgba(255, 82, 82, 0.18)';
      }
      ctx.stroke();
    }
  }

  // Side labels during prep
  if (state.phase === 'prep') {
    ctx.save();
    ctx.font = '600 11px "Space Grotesk", system-ui, sans-serif';
    ctx.letterSpacing = '1.5px';
    ctx.fillStyle = 'rgba(255, 110, 110, 0.5)';
    ctx.textAlign = 'left';
    ctx.fillText('GRID INIMIGO (PRÉVIA)', rx + 18, ry + 16);

    ctx.fillStyle = 'rgba(0, 229, 255, 0.6)';
    ctx.fillText(
      `SEU GRID (${state.playerBoard.length}/${state.level} CARROS)`,
      rx + 18,
      ry + rh - 8,
    );
    ctx.restore();
  }

  // Tire tracks
  if (state.tireTracks.length > 0) {
    ctx.save();
    ctx.lineCap = 'round';
    ctx.lineWidth = 4;
    for (const t of state.tireTracks) {
      ctx.strokeStyle = `rgba(5, 8, 12, ${t.alpha})`;
      ctx.beginPath();
      ctx.moveTo(t.x1, t.y1);
      ctx.lineTo(t.x2, t.y2);
      ctx.stroke();
    }
    ctx.restore();
  }

  // Shockwaves
  for (const sw of state.shockwaves) {
    ctx.save();
    ctx.globalAlpha = sw.alpha;
    ctx.strokeStyle = sw.color;
    ctx.lineWidth = sw.lineWidth;
    ctx.beginPath();
    ctx.arc(sw.x, sw.y, sw.radius, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  // Determine units to draw
  const unitsToDraw: UnitInstance[] =
    state.phase === 'combat' || state.phase === 'round_end'
      ? state.combatUnits.filter((u) => u.alive)
      : [...state.enemyBoard, ...state.playerBoard];

  // Range indicator for selected or dragged unit
  const focusUnit =
    ui.draggingUnit ??
    (state.selectedUnitUid
      ? unitsToDraw.find((u) => u.uid === state.selectedUnitUid) ?? null
      : null);

  if (focusUnit && state.phase === 'prep') {
    const cx = ui.draggingUnit && ui.dragPos ? ui.dragPos.x : focusUnit.x;
    const cy = ui.draggingUnit && ui.dragPos ? ui.dragPos.y : focusUnit.y;
    const rangePx = focusUnit.range * metrics.width;
    ctx.save();
    ctx.strokeStyle = 'rgba(0, 229, 255, 0.25)';
    ctx.fillStyle = 'rgba(0, 229, 255, 0.05)';
    ctx.lineWidth = 1.5;
    ctx.setLineDash([6, 6]);
    ctx.beginPath();
    ctx.arc(cx, cy, rangePx, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.restore();
  }

  // Draw units
  const carScale = Math.max(0.76, Math.min(1.18, metrics.radius / 38));
  for (const u of unitsToDraw) {
    if (ui.draggingUnit && ui.draggingUnit.uid === u.uid) continue;
    drawUnitOnArena(ctx, u, carScale, state.selectedUnitUid === u.uid);
  }

  // Draw dragged unit floating under cursor
  if (ui.draggingUnit && ui.dragPos) {
    ctx.save();
    ctx.globalAlpha = 0.92;
    const ghost: UnitInstance = {
      ...ui.draggingUnit,
      x: ui.dragPos.x,
      y: ui.dragPos.y,
      angle: -Math.PI / 2,
    };
    drawUnitOnArena(ctx, ghost, carScale * 1.12, true);
    ctx.restore();
  }

  // Projectiles
  for (const p of state.projectiles) {
    ctx.save();
    ctx.shadowColor = p.color;
    ctx.shadowBlur = 12;
    ctx.fillStyle = p.color;
    ctx.beginPath();
    ctx.arc(p.x, p.y, p.radius, 0, Math.PI * 2);
    ctx.fill();

    ctx.fillStyle = '#ffffff';
    ctx.beginPath();
    ctx.arc(p.x, p.y, p.radius * 0.45, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  // Particles
  for (const pt of state.particles) {
    ctx.save();
    ctx.globalAlpha = pt.alpha;
    ctx.fillStyle = pt.color;
    ctx.beginPath();
    ctx.arc(pt.x, pt.y, pt.size, 0, Math.PI * 2);
    ctx.fill();
    ctx.restore();
  }

  // Floating combat texts
  for (const ft of state.floatingTexts) {
    const alpha = Math.min(1, (ft.life / ft.maxLife) * 1.5);
    ctx.save();
    ctx.globalAlpha = alpha;
    ctx.font = `700 ${ft.size}px "Space Grotesk", system-ui, sans-serif`;
    ctx.textAlign = 'center';
    ctx.lineWidth = 3;
    ctx.strokeStyle = 'rgba(0, 0, 0, 0.78)';
    ctx.strokeText(ft.text, ft.x, ft.y);
    ctx.fillStyle = ft.color;
    ctx.fillText(ft.text, ft.x, ft.y);
    ctx.restore();
  }

  // Overtime badge
  if (state.phase === 'combat' && state.combatTime > 25) {
    ctx.save();
    ctx.font = '700 13px "Space Grotesk", system-ui, sans-serif';
    ctx.textAlign = 'center';
    ctx.fillStyle = '#ff4d4d';
    ctx.fillText('⚡ TURBO OVERTIME (2x DANO & VELOCIDADE) ⚡', width / 2, 24);
    ctx.restore();
  }

  // Center round banner overlay (positioned along center track divider so it doesn't cover enemy hexes)
  if (state.lastRoundBanner) {
    const b = state.lastRoundBanner;
    const alpha = Math.min(1, b.timer * 1.6);
    ctx.save();
    ctx.globalAlpha = alpha;
    const bw = Math.min(420, width - 40);
    const bh = 54;
    const bx = (width - bw) / 2;
    const by = midY - bh / 2;
    ctx.fillStyle = 'rgba(10, 14, 22, 0.9)';
    ctx.beginPath();
    ctx.roundRect(bx, by, bw, bh, 12);
    ctx.fill();
    ctx.strokeStyle = b.color;
    ctx.lineWidth = 1.6;
    ctx.stroke();

    ctx.textAlign = 'center';
    ctx.font = '700 15px "Space Grotesk", system-ui, sans-serif';
    ctx.fillStyle = b.color;
    ctx.fillText(b.text, width / 2, by + 23);

    ctx.font = '500 11.5px "Inter", system-ui, sans-serif';
    ctx.fillStyle = '#cbd5e1';
    ctx.fillText(b.subtext, width / 2, by + 42);
    ctx.restore();
  }
}

function drawUnitOnArena(
  ctx: CanvasRenderingContext2D,
  u: UnitInstance,
  scale: number,
  isSelected: boolean,
): void {
  const bp = BLUEPRINT_MAP[u.blueprintId];

  // Selection ring
  if (isSelected) {
    ctx.save();
    ctx.strokeStyle = '#ffd633';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(u.x, u.y, 26 * scale, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  // Shield dome
  if (u.shield > 0) {
    ctx.save();
    ctx.strokeStyle = 'rgba(78, 168, 255, 0.85)';
    ctx.fillStyle = 'rgba(78, 168, 255, 0.14)';
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(u.x, u.y, 25 * scale, 0, Math.PI * 2);
    ctx.fill();
    ctx.stroke();
    ctx.restore();
  }

  // Car body rotated along heading
  ctx.save();
  ctx.translate(u.x, u.y);
  ctx.rotate(u.angle);
  drawCarBody(ctx, bp, scale * (u.star === 3 ? 1.15 : u.star === 2 ? 1.07 : 1), {
    star: u.star,
    boosted: u.boostTimer > 0,
    hitFlash: u.hitFlash,
    castFlash: u.castFlash,
    headlights: true,
  });
  ctx.restore();

  // Stun indicator
  if (u.stunTimer > 0) {
    ctx.save();
    ctx.strokeStyle = '#00e5ff';
    ctx.lineWidth = 2;
    ctx.setLineDash([4, 4]);
    ctx.beginPath();
    ctx.arc(u.x, u.y, 22 * scale, 0, Math.PI * 2);
    ctx.stroke();
    ctx.restore();
  }

  // Overhead HUD: HP bar + Shield + Mana bar + Star badge
  const barW = 44 * scale;
  const barH = 6;
  const bx = u.x - barW / 2;
  const by = u.y - 31 * scale;

  // Bar background
  ctx.fillStyle = 'rgba(8, 12, 20, 0.88)';
  ctx.fillRect(bx - 1, by - 1, barW + 2, barH + 5);

  // HP fill
  const hpRatio = Math.max(0, Math.min(1, u.hp / u.maxHp));
  ctx.fillStyle = u.owner === 'player' ? '#2ee58d' : '#ff4d5a';
  ctx.fillRect(bx, by, barW * hpRatio, barH);

  // Shield overlay on HP bar
  if (u.shield > 0) {
    const shieldRatio = Math.min(1, u.shield / u.maxHp);
    ctx.fillStyle = '#e2f1ff';
    ctx.fillRect(bx + barW * Math.max(0, hpRatio - shieldRatio * 0.4), by, barW * Math.min(shieldRatio, 1 - hpRatio + shieldRatio * 0.4), barH);
  }

  // Mana bar
  const manaRatio = Math.max(0, Math.min(1, u.mana / u.maxMana));
  ctx.fillStyle = '#00d2ff';
  ctx.fillRect(bx, by + barH + 1, barW * manaRatio, 3);

  // Stars above HP bar
  const starText = '★'.repeat(u.star);
  ctx.font = `700 ${u.star === 3 ? 11 : 10}px system-ui, sans-serif`;
  ctx.textAlign = 'center';
  ctx.fillStyle = u.star === 3 ? '#ffd633' : u.star === 2 ? '#7ceeff' : '#d0dbe8';
  ctx.fillText(starText, u.x, by - 3);
}
