import type { CarBlueprint } from './types';

/**
 * Draws a stylized top-down 2D car facing +X (right) centered at (0, 0).
 * Scale = 1 draws roughly a 40x24 px car.
 */
export function drawCarBody(
  ctx: CanvasRenderingContext2D,
  bp: CarBlueprint,
  scale = 1,
  options?: {
    star?: 1 | 2 | 3;
    boosted?: boolean;
    hitFlash?: number;
    castFlash?: number;
    headlights?: boolean;
  },
): void {
  const star = options?.star ?? 1;
  const boosted = options?.boosted ?? false;
  const hitFlash = options?.hitFlash ?? 0;
  const castFlash = options?.castFlash ?? 0;
  const headlights = options?.headlights ?? true;

  ctx.save();
  ctx.scale(scale, scale);

  // Star underglow aura
  const glowColor =
    star === 3 ? '#ffd633' : star === 2 ? '#00e5ff' : bp.primaryColor;
  const glowAlpha = star === 3 ? 0.55 : star === 2 ? 0.35 : 0.2;
  ctx.save();
  ctx.globalAlpha = glowAlpha + castFlash * 0.35;
  ctx.fillStyle = glowColor;
  ctx.beginPath();
  ctx.ellipse(0, 0, 23, 14, 0, 0, Math.PI * 2);
  ctx.fill();
  ctx.restore();

  // Headlight cones
  if (headlights) {
    const grad = ctx.createLinearGradient(16, 0, 44, 0);
    grad.addColorStop(0, 'rgba(255, 250, 210, 0.28)');
    grad.addColorStop(1, 'rgba(255, 250, 210, 0)');
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.moveTo(16, -7);
    ctx.lineTo(44, -14);
    ctx.lineTo(44, 14);
    ctx.lineTo(16, 7);
    ctx.closePath();
    ctx.fill();
  }

  // Turbo exhaust flames when boosted
  if (boosted) {
    const flicker = 0.8 + Math.random() * 0.4;
    ctx.fillStyle = '#39ff9c';
    ctx.beginPath();
    ctx.moveTo(-18, -5);
    ctx.lineTo(-32 * flicker, -3);
    ctx.lineTo(-18, -1);
    ctx.moveTo(-18, 1);
    ctx.lineTo(-32 * flicker, 3);
    ctx.lineTo(-18, 5);
    ctx.fill();
  }

  // Drop shadow
  ctx.fillStyle = 'rgba(0, 0, 0, 0.48)';
  roundRect(ctx, -19, -11 + 3, 38, 22, 6);
  ctx.fill();

  const bodyColor = hitFlash > 0.2 ? '#ffffff' : bp.primaryColor;
  const accent = hitFlash > 0.2 ? '#ffffff' : bp.accentColor;

  // Draw wheels first (underneath or exposed)
  drawWheels(ctx, bp.chassis);

  // Draw distinct chassis silhouette
  switch (bp.chassis) {
    case 'coupe': {
      ctx.fillStyle = bodyColor;
      roundRect(ctx, -19, -10, 38, 20, 6);
      ctx.fill();
      // Racing stripe
      ctx.fillStyle = accent;
      ctx.fillRect(-16, -2.5, 33, 5);
      // Windshield & cabin
      ctx.fillStyle = '#0e1726';
      roundRect(ctx, -8, -7.5, 16, 15, 4);
      ctx.fill();
      ctx.fillStyle = 'rgba(130, 225, 255, 0.45)';
      roundRect(ctx, 2, -6.5, 5, 13, 2);
      ctx.fill();
      // Rear JDM spoiler
      ctx.fillStyle = '#141820';
      ctx.fillRect(-19, -11, 4, 22);
      ctx.fillStyle = accent;
      ctx.fillRect(-19, -10, 2, 20);
      break;
    }

    case 'muscle': {
      ctx.fillStyle = bodyColor;
      roundRect(ctx, -20, -11, 40, 22, 4);
      ctx.fill();
      // Twin muscle stripes
      ctx.fillStyle = accent;
      ctx.fillRect(-19, -4.5, 38, 3);
      ctx.fillRect(-19, 1.5, 38, 3);
      // Cabin
      ctx.fillStyle = '#101520';
      roundRect(ctx, -11, -8, 15, 16, 3);
      ctx.fill();
      // Supercharger hood blower
      ctx.fillStyle = '#cfd8e3';
      roundRect(ctx, 7, -4, 7, 8, 2);
      ctx.fill();
      ctx.fillStyle = '#26303d';
      ctx.fillRect(10, -2.5, 3, 5);
      break;
    }

    case 'truck': {
      ctx.fillStyle = bodyColor;
      roundRect(ctx, -20, -12, 40, 24, 4);
      ctx.fill();
      // Cargo bed
      ctx.fillStyle = '#141a24';
      roundRect(ctx, -18, -9.5, 15, 19, 2);
      ctx.fill();
      // Roll bar
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2;
      ctx.strokeRect(-16, -8, 11, 16);
      // Heavy cab
      ctx.fillStyle = bodyColor;
      roundRect(ctx, -2, -10, 14, 20, 3);
      ctx.fill();
      // Windshield
      ctx.fillStyle = '#7ad7f0';
      roundRect(ctx, 8, -8.5, 4, 17, 1.5);
      ctx.fill();
      // Front bullbar
      ctx.fillStyle = '#dfe6ef';
      ctx.fillRect(19, -10, 3, 20);
      break;
    }

    case 'f1': {
      // Front wing
      ctx.fillStyle = accent;
      roundRect(ctx, 16, -12, 5, 24, 2);
      ctx.fill();
      // Rear wing
      ctx.fillStyle = accent;
      roundRect(ctx, -21, -11, 5, 22, 2);
      ctx.fill();
      // Narrow aerodynamic fuselage
      ctx.fillStyle = bodyColor;
      ctx.beginPath();
      ctx.moveTo(20, 0);
      ctx.lineTo(10, -5);
      ctx.lineTo(-4, -9);
      ctx.lineTo(-18, -7);
      ctx.lineTo(-18, 7);
      ctx.lineTo(-4, 9);
      ctx.lineTo(10, 5);
      ctx.closePath();
      ctx.fill();
      // Cockpit halo
      ctx.fillStyle = '#0c1320';
      ctx.beginPath();
      ctx.ellipse(-1, 0, 7, 3.8, 0, 0, Math.PI * 2);
      ctx.fill();
      ctx.fillStyle = '#ffd633';
      ctx.beginPath();
      ctx.arc(-2, 0, 2.5, 0, Math.PI * 2);
      ctx.fill();
      break;
    }

    case 'buggy': {
      // Exposed chassis frame
      ctx.fillStyle = bodyColor;
      ctx.beginPath();
      ctx.moveTo(19, -5);
      ctx.lineTo(19, 5);
      ctx.lineTo(6, 10);
      ctx.lineTo(-16, 10);
      ctx.lineTo(-19, 6);
      ctx.lineTo(-19, -6);
      ctx.lineTo(-16, -10);
      ctx.lineTo(6, -10);
      ctx.closePath();
      ctx.fill();
      // Roll cage bars
      ctx.strokeStyle = accent;
      ctx.lineWidth = 2.2;
      ctx.beginPath();
      ctx.moveTo(-12, -7);
      ctx.lineTo(6, -5);
      ctx.lineTo(6, 5);
      ctx.lineTo(-12, 7);
      ctx.closePath();
      ctx.stroke();
      // Inner cockpit
      ctx.fillStyle = '#111820';
      roundRect(ctx, -9, -5.5, 13, 11, 3);
      ctx.fill();
      break;
    }

    case 'cyber': {
      // Angular neon wedge hypercar
      ctx.fillStyle = '#121b2c';
      ctx.beginPath();
      ctx.moveTo(21, 0);
      ctx.lineTo(14, -10);
      ctx.lineTo(-17, -11);
      ctx.lineTo(-20, -6);
      ctx.lineTo(-20, 6);
      ctx.lineTo(-17, 11);
      ctx.lineTo(14, 10);
      ctx.closePath();
      ctx.fill();

      // Neon edge trim
      ctx.strokeStyle = bodyColor;
      ctx.lineWidth = 2.2;
      ctx.stroke();

      // Glowing cyber core & canopy
      ctx.fillStyle = bodyColor;
      ctx.beginPath();
      ctx.moveTo(12, 0);
      ctx.lineTo(0, -6.5);
      ctx.lineTo(-11, -5.5);
      ctx.lineTo(-11, 5.5);
      ctx.lineTo(0, 6.5);
      ctx.closePath();
      ctx.fill();

      ctx.fillStyle = accent;
      ctx.fillRect(-15, -2, 10, 4);
      break;
    }
  }

  // Headlights & brake lights
  ctx.fillStyle = '#fff9c4';
  ctx.fillRect(17, -8, 2.5, 4);
  ctx.fillRect(17, 4, 2.5, 4);

  ctx.fillStyle = '#ff2a55';
  ctx.fillRect(-19.5, -8, 2, 4.5);
  ctx.fillRect(-19.5, 3.5, 2, 4.5);

  ctx.restore();
}

function drawWheels(ctx: CanvasRenderingContext2D, chassis: CarBlueprint['chassis']): void {
  ctx.fillStyle = '#090b10';
  if (chassis === 'f1' || chassis === 'buggy') {
    // Wide exposed wheels
    roundRect(ctx, 6, -14, 9, 5, 2);
    ctx.fill();
    roundRect(ctx, 6, 9, 9, 5, 2);
    ctx.fill();
    roundRect(ctx, -16, -14.5, 11, 5.5, 2);
    ctx.fill();
    roundRect(ctx, -16, 9, 11, 5.5, 2);
    ctx.fill();
  } else if (chassis === 'truck') {
    roundRect(ctx, 7, -14.5, 10, 4.5, 1.5);
    ctx.fill();
    roundRect(ctx, 7, 10, 10, 4.5, 1.5);
    ctx.fill();
    roundRect(ctx, -16, -14.5, 10, 4.5, 1.5);
    ctx.fill();
    roundRect(ctx, -16, 10, 10, 4.5, 1.5);
    ctx.fill();
  } else {
    roundRect(ctx, 7, -12, 8, 3, 1);
    ctx.fill();
    roundRect(ctx, 7, 9, 8, 3, 1);
    ctx.fill();
    roundRect(ctx, -15, -12, 8, 3, 1);
    ctx.fill();
    roundRect(ctx, -15, 9, 8, 3, 1);
    ctx.fill();
  }
}

function roundRect(
  ctx: CanvasRenderingContext2D,
  x: number,
  y: number,
  w: number,
  h: number,
  r: number,
): void {
  ctx.beginPath();
  ctx.moveTo(x + r, y);
  ctx.lineTo(x + w - r, y);
  ctx.quadraticCurveTo(x + w, y, x + w, y + r);
  ctx.lineTo(x + w, y + h - r);
  ctx.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  ctx.lineTo(x + r, y + h);
  ctx.quadraticCurveTo(x, y + h, x, y + h - r);
  ctx.lineTo(x, y + r);
  ctx.quadraticCurveTo(x, y, x + r, y);
  ctx.closePath();
}

/**
 * Generates a small crisp data URL preview of a car for shop cards & bench slots.
 */
const previewCache = new Map<string, string>();
export function getCarPreviewDataUrl(bp: CarBlueprint, star: 1 | 2 | 3 = 1): string {
  const key = `${bp.id}_${star}`;
  const cached = previewCache.get(key);
  if (cached) return cached;

  const canvas = document.createElement('canvas');
  canvas.width = 92;
  canvas.height = 56;
  const ctx = canvas.getContext('2d');
  if (!ctx) return '';

  ctx.save();
  ctx.translate(46, 28);
  ctx.rotate(-0.18);
  drawCarBody(ctx, bp, 1.25, { star, headlights: false });
  ctx.restore();

  const url = canvas.toDataURL();
  previewCache.set(key, url);
  return url;
}
