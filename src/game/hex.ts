import { BOARD_COLS, BOARD_ROWS } from './data';

export interface HexMetrics {
  radius: number;
  width: number;
  height: number;
  originX: number;
  originY: number;
}

/**
 * Computes responsive pointy-top hex metrics centered inside the canvas area.
 */
export function computeHexMetrics(canvasWidth: number, canvasHeight: number): HexMetrics {
  const padX = 48;
  const padY = 44;
  const availW = Math.max(300, canvasWidth - padX * 2);
  const availH = Math.max(240, canvasHeight - padY * 2);

  // For pointy-top odd-r offset grid:
  // totalW = sqrt(3) * r * (cols + 0.5)
  // totalH = r * (1.5 * rows + 0.5)
  const rByW = availW / (Math.sqrt(3) * (BOARD_COLS + 0.5));
  const rByH = availH / (1.5 * BOARD_ROWS + 0.5);
  const radius = Math.max(24, Math.min(54, Math.floor(Math.min(rByW, rByH))));

  const width = Math.sqrt(3) * radius;
  const height = 2 * radius;
  const gridW = width * (BOARD_COLS + 0.5);
  const gridH = radius * (1.5 * BOARD_ROWS + 0.5);

  const originX = (canvasWidth - gridW) / 2 + width / 2;
  const originY = (canvasHeight - gridH) / 2 + radius;

  return { radius, width, height, originX, originY };
}

export function hexToPixel(col: number, row: number, m: HexMetrics): { x: number; y: number } {
  const x = m.originX + col * m.width + (row % 2 === 1 ? m.width / 2 : 0);
  const y = m.originY + row * (m.radius * 1.5);
  return { x, y };
}

export function pixelToHex(
  px: number,
  py: number,
  m: HexMetrics,
): { col: number; row: number } | null {
  let bestCol = -1;
  let bestRow = -1;
  let bestDist = Infinity;

  for (let row = 0; row < BOARD_ROWS; row++) {
    for (let col = 0; col < BOARD_COLS; col++) {
      const center = hexToPixel(col, row, m);
      const dx = px - center.x;
      const dy = py - center.y;
      const dist = Math.hypot(dx, dy);
      if (dist < m.radius * 0.94 && dist < bestDist) {
        bestDist = dist;
        bestCol = col;
        bestRow = row;
      }
    }
  }

  if (bestCol === -1) return null;
  return { col: bestCol, row: bestRow };
}

/**
 * Odd-r offset to cube coordinates for exact hex distance.
 */
export function offsetToCube(col: number, row: number): { q: number; r: number; s: number } {
  const q = col - Math.floor((row - (row & 1)) / 2);
  const r = row;
  const s = -q - r;
  return { q, r, s };
}

export function hexDistance(c1: number, r1: number, c2: number, r2: number): number {
  const a = offsetToCube(c1, r1);
  const b = offsetToCube(c2, r2);
  return Math.max(Math.abs(a.q - b.q), Math.abs(a.r - b.r), Math.abs(a.s - b.s));
}

export function pixelDistanceInHexes(
  x1: number,
  y1: number,
  x2: number,
  y2: number,
  m: HexMetrics,
): number {
  return Math.hypot(x2 - x1, y2 - y1) / m.width;
}

export function traceHexPath(
  ctx: CanvasRenderingContext2D,
  cx: number,
  cy: number,
  radius: number,
): void {
  ctx.beginPath();
  for (let i = 0; i < 6; i++) {
    const angle = (Math.PI / 180) * (60 * i - 30);
    const vx = cx + radius * Math.cos(angle);
    const vy = cy + radius * Math.sin(angle);
    if (i === 0) ctx.moveTo(vx, vy);
    else ctx.lineTo(vx, vy);
  }
  ctx.closePath();
}
