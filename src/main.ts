import './style.css';
import { sound } from './game/audio';
import { getCarPreviewDataUrl } from './game/carSprite';
import {
  BLUEPRINT_MAP,
  COST_COLORS,
  LEVEL_XP_TABLE,
  SHOP_ODDS,
  TRAITS,
  getSellValue,
} from './game/data';
import { GameEngine, computeSynergies } from './game/engine';
import { computeHexMetrics, pixelToHex } from './game/hex';
import { renderArena } from './game/renderer';
import type { UnitInstance } from './game/types';

// ================= DOM REFERENCES =================
const canvasWrap = document.getElementById('canvas-wrap') as HTMLDivElement;
const canvas = document.getElementById('arena-canvas') as HTMLCanvasElement;
const ctx = canvas.getContext('2d')!;
const sellDropzone = document.getElementById('sell-dropzone') as HTMLDivElement;

const hudRound = document.getElementById('hud-round')!;
const hudHpBar = document.getElementById('hud-hp-bar') as HTMLDivElement;
const hudHpVal = document.getElementById('hud-hp-val')!;
const hudGoldVal = document.getElementById('hud-gold-val')!;
const hudInterest = document.getElementById('hud-interest')!;
const hudStreak = document.getElementById('hud-streak')!;

const btnCombat = document.getElementById('btn-combat') as HTMLButtonElement;
const btnSpeed = document.getElementById('btn-speed') as HTMLButtonElement;
const btnMute = document.getElementById('btn-mute') as HTMLButtonElement;
const btnHelp = document.getElementById('btn-help') as HTMLButtonElement;
const btnRestart = document.getElementById('btn-restart') as HTMLButtonElement;

const synergyBoardCount = document.getElementById('synergy-board-count')!;
const synergiesList = document.getElementById('synergies-list')!;
const benchSlotsEl = document.getElementById('bench-slots')!;
const inspectorTitle = document.getElementById('inspector-title')!;
const inspectorBody = document.getElementById('inspector-body')!;

const shopLevel = document.getElementById('shop-level')!;
const shopXp = document.getElementById('shop-xp')!;
const shopXpBar = document.getElementById('shop-xp-bar') as HTMLDivElement;
const btnBuyXp = document.getElementById('btn-buy-xp') as HTMLButtonElement;
const btnReroll = document.getElementById('btn-reroll') as HTMLButtonElement;
const btnLock = document.getElementById('btn-lock') as HTMLButtonElement;
const shopOdds = document.getElementById('shop-odds')!;
const shopCardsEl = document.getElementById('shop-cards')!;

const helpModal = document.getElementById('help-modal')!;
const btnCloseHelp = document.getElementById('btn-close-help')!;
const endgameModal = document.getElementById('endgame-modal')!;
const endgameTitle = document.getElementById('endgame-title')!;
const endgameSubtitle = document.getElementById('endgame-subtitle')!;
const btnPlayAgain = document.getElementById('btn-play-again')!;

// ================= CANVAS SIZING & ENGINE =================
let canvasW = 720;
let canvasH = 440;

function resizeCanvas(): void {
  const rect = canvasWrap.getBoundingClientRect();
  canvasW = Math.max(320, Math.floor(rect.width));
  canvasH = Math.max(240, Math.floor(rect.height));
  const dpr = window.devicePixelRatio || 1;
  canvas.width = Math.floor(canvasW * dpr);
  canvas.height = Math.floor(canvasH * dpr);
  ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
  if (engine) {
    engine.setMetrics(computeHexMetrics(canvasW, canvasH));
  }
}

let uiDirty = true;
const engine = new GameEngine(computeHexMetrics(canvasW, canvasH), () => {
  uiDirty = true;
});

resizeCanvas();
window.addEventListener('resize', resizeCanvas);

// ================= DRAG & POINTER STATE =================
let hoverHex: { col: number; row: number } | null = null;
let draggingUnit: UnitInstance | null = null;
let dragPos: { x: number; y: number } | null = null;
let dragPointerDownTime = 0;
let lastClickUid: string | null = null;
let lastClickTime = 0;

function getCanvasPoint(clientX: number, clientY: number): { x: number; y: number } {
  const rect = canvas.getBoundingClientRect();
  return { x: clientX - rect.left, y: clientY - rect.top };
}

function isPointOverCanvas(clientX: number, clientY: number): boolean {
  const rect = canvas.getBoundingClientRect();
  return (
    clientX >= rect.left &&
    clientX <= rect.right &&
    clientY >= rect.top &&
    clientY <= rect.bottom
  );
}

function getBenchIndexAtPoint(clientX: number, clientY: number): number | null {
  const slots = benchSlotsEl.querySelectorAll<HTMLElement>('.bench-slot');
  for (let i = 0; i < slots.length; i++) {
    const r = slots[i].getBoundingClientRect();
    if (clientX >= r.left && clientX <= r.right && clientY >= r.top && clientY <= r.bottom) {
      return i;
    }
  }
  return null;
}

function isPointOverSellZone(clientX: number, clientY: number): boolean {
  const r = sellDropzone.getBoundingClientRect();
  return clientX >= r.left && clientX <= r.right && clientY >= r.top && clientY <= r.bottom;
}

canvas.addEventListener('pointerdown', (e) => {
  const pt = getCanvasPoint(e.clientX, e.clientY);
  const hex = pixelToHex(pt.x, pt.y, engine.metrics);

  if (engine.state.phase === 'prep' && hex) {
    const unit = engine.getBoardUnitAt(hex.col, hex.row);
    if (unit) {
      engine.state.selectedUnitUid = unit.uid;
      uiDirty = true;
      if (unit.owner === 'player') {
        const now = performance.now();
        if (lastClickUid === unit.uid && now - lastClickTime < 320) {
          engine.quickToggleUnit(unit.uid);
          lastClickUid = null;
          return;
        }
        lastClickUid = unit.uid;
        lastClickTime = now;

        draggingUnit = unit;
        dragPos = pt;
        dragPointerDownTime = now;
        sellDropzone.classList.remove('hidden');
      }
      return;
    }
  } else if (engine.state.phase === 'combat') {
    // Allow clicking combat units to inspect
    let closest: UnitInstance | null = null;
    let bestD = 32;
    for (const u of engine.state.combatUnits) {
      if (!u.alive) continue;
      const d = Math.hypot(u.x - pt.x, u.y - pt.y);
      if (d < bestD) {
        bestD = d;
        closest = u;
      }
    }
    if (closest) {
      engine.state.selectedUnitUid = closest.uid;
      uiDirty = true;
    }
  }
});

window.addEventListener('pointermove', (e) => {
  if (isPointOverCanvas(e.clientX, e.clientY)) {
    const pt = getCanvasPoint(e.clientX, e.clientY);
    hoverHex = pixelToHex(pt.x, pt.y, engine.metrics);
    if (draggingUnit) {
      dragPos = pt;
    }
  } else {
    hoverHex = null;
    if (draggingUnit) {
      dragPos = getCanvasPoint(e.clientX, e.clientY);
    }
  }
});

window.addEventListener('pointerup', (e) => {
  if (!draggingUnit) return;
  const unit = draggingUnit;
  draggingUnit = null;
  dragPos = null;
  sellDropzone.classList.add('hidden');

  // If it was just a quick click without dragging, keep selection
  if (performance.now() - dragPointerDownTime < 120) return;

  if (isPointOverSellZone(e.clientX, e.clientY)) {
    engine.sellUnit(unit.uid);
    return;
  }

  const benchIdx = getBenchIndexAtPoint(e.clientX, e.clientY);
  if (benchIdx !== null) {
    engine.moveUnitToBench(unit.uid, benchIdx);
    return;
  }

  if (isPointOverCanvas(e.clientX, e.clientY)) {
    const pt = getCanvasPoint(e.clientX, e.clientY);
    const hex = pixelToHex(pt.x, pt.y, engine.metrics);
    if (hex && hex.row >= 3) {
      engine.moveUnitToHex(unit.uid, hex.col, hex.row);
    }
  }
});

// ================= BUTTONS & SHORTCUTS =================
btnCombat.addEventListener('click', () => engine.startCombat());
btnSpeed.addEventListener('click', () => engine.toggleCombatSpeed());
btnBuyXp.addEventListener('click', () => engine.buyXp());
btnReroll.addEventListener('click', () => engine.rerollShop());
btnLock.addEventListener('click', () => engine.toggleShopLock());

btnMute.addEventListener('click', () => {
  sound.muted = !sound.muted;
  btnMute.textContent = sound.muted ? '🔇' : '🔊';
});

btnHelp.addEventListener('click', () => helpModal.classList.remove('hidden'));
btnCloseHelp.addEventListener('click', () => helpModal.classList.add('hidden'));
helpModal.addEventListener('click', (e) => {
  if (e.target === helpModal) helpModal.classList.add('hidden');
});

btnRestart.addEventListener('click', () => {
  endgameModal.classList.add('hidden');
  engine.reset();
});
btnPlayAgain.addEventListener('click', () => {
  endgameModal.classList.add('hidden');
  engine.reset();
});

window.addEventListener('keydown', (e) => {
  if (e.repeat) return;
  const key = e.key.toLowerCase();
  if (key === 'd') {
    engine.rerollShop();
  } else if (key === 'f') {
    engine.buyXp();
  } else if (key === ' ') {
    e.preventDefault();
    if (engine.state.phase === 'prep') engine.startCombat();
  } else if (key === 'e' && engine.state.selectedUnitUid) {
    engine.sellUnit(engine.state.selectedUnitUid);
  }
});

// ================= UI RENDERING =================
let damageMeterRefreshAcc = 0;

function renderUI(): void {
  const s = engine.state;

  // Top bar
  hudRound.textContent = `RODADA ${s.round} / ${s.maxRounds}`;
  hudHpVal.textContent = `${s.playerHp}`;
  hudHpBar.style.width = `${Math.max(0, (s.playerHp / s.maxPlayerHp) * 100)}%`;
  hudGoldVal.textContent = `${s.gold}`;
  const interest = Math.min(5, Math.floor(s.gold / 10));
  hudInterest.textContent = `+${interest} juros`;

  if (s.winStreak > 0) {
    hudStreak.textContent = `🔥 Vitórias: ${s.winStreak}`;
    hudStreak.style.color = '#39ff9c';
  } else if (s.loseStreak > 0) {
    hudStreak.textContent = `⚡ Derrotas: ${s.loseStreak}`;
    hudStreak.style.color = '#ff8e97';
  } else {
    hudStreak.textContent = 'Sequência: 0';
    hudStreak.style.color = '#94a3b8';
  }

  // Combat / Speed buttons
  if (s.phase === 'prep') {
    btnCombat.classList.remove('hidden');
    btnSpeed.classList.add('hidden');
  } else if (s.phase === 'combat') {
    btnCombat.classList.add('hidden');
    btnSpeed.classList.remove('hidden');
    btnSpeed.textContent = `⚡ ${s.combatSpeed}x`;
  } else {
    btnCombat.classList.add('hidden');
    btnSpeed.classList.add('hidden');
  }

  // Synergies panel
  synergyBoardCount.textContent = `${s.playerBoard.length} / ${s.level}`;
  renderSynergies();

  // Bench slots
  renderBench();

  // Inspector / Damage meter
  renderInspector();

  // Shop dock
  renderShop();

  // Endgame modal
  if (s.phase === 'victory' || s.phase === 'defeat') {
    endgameModal.classList.remove('hidden');
    endgameTitle.textContent = s.phase === 'victory' ? '🏆 CAMPEÃO DA ARENA!' : '💥 MOTOR FUNDIDO';
    endgameTitle.style.color = s.phase === 'victory' ? '#ffd633' : '#ff4d5a';
    endgameSubtitle.textContent =
      s.phase === 'victory'
        ? `Você dominou todas as ${s.maxRounds} rodadas com ${s.playerHp} HP restante!`
        : `Você foi eliminado na Rodada ${s.round} de ${s.maxRounds}. Tente novas sinergias!`;
  }
}

function renderSynergies(): void {
  const synergies = computeSynergies(engine.state.playerBoard);
  if (synergies.length === 0) {
    synergiesList.innerHTML =
      '<div class="synergy-empty">Posicione carros no grid azul para ativar sinergias de Montadora e Função.</div>';
    return;
  }

  synergiesList.innerHTML = synergies
    .map((syn) => {
      const cls =
        syn.activeTierIndex === 1
          ? 'synergy-item active tier-max'
          : syn.activeTierIndex === 0
            ? 'synergy-item active'
            : 'synergy-item';
      const activeText =
        syn.activeTierIndex >= 0
          ? syn.trait.tiers[syn.activeTierIndex].summary
          : syn.trait.tiers[0].summary;

      const tiersHtml = syn.trait.tiers
        .map((t, idx) => `<span class="${idx === syn.activeTierIndex ? 'lit' : ''}">${t.count}</span>`)
        .join(' / ');

      return `
        <div class="${cls}" title="${syn.trait.description}">
          <div class="synergy-top">
            <div class="synergy-name-wrap">
              <span class="synergy-badge" style="color:${syn.trait.color}">${syn.trait.icon}</span>
              <span>${syn.trait.name}</span>
            </div>
            <span class="synergy-count" style="color:${syn.activeTierIndex >= 0 ? syn.trait.color : '#64748b'}">${syn.count}</span>
          </div>
          <div class="synergy-tiers">Níveis: ${tiersHtml}</div>
          <div class="synergy-desc">${activeText}</div>
        </div>
      `;
    })
    .join('');
}

function renderBench(): void {
  const s = engine.state;
  benchSlotsEl.innerHTML = '';

  s.bench.forEach((unit, idx) => {
    const slot = document.createElement('div');
    slot.className = 'bench-slot';
    if (unit && s.selectedUnitUid === unit.uid) {
      slot.classList.add('selected');
    }

    if (unit) {
      const bp = BLUEPRINT_MAP[unit.blueprintId];
      const img = document.createElement('img');
      img.src = getCarPreviewDataUrl(bp, unit.star);
      img.alt = bp.name;

      const name = document.createElement('div');
      name.className = 'bench-slot-name';
      name.textContent = bp.name;

      const stars = document.createElement('div');
      stars.className = 'bench-slot-stars';
      stars.textContent = '★'.repeat(unit.star);
      stars.style.color = unit.star === 3 ? '#ffd633' : unit.star === 2 ? '#00e5ff' : '#cbd5e1';

      slot.append(img, name, stars);

      slot.addEventListener('pointerdown', (e) => {
        e.preventDefault();
        engine.state.selectedUnitUid = unit.uid;
        uiDirty = true;

        const now = performance.now();
        if (lastClickUid === unit.uid && now - lastClickTime < 320) {
          engine.quickToggleUnit(unit.uid);
          lastClickUid = null;
          return;
        }
        lastClickUid = unit.uid;
        lastClickTime = now;

        draggingUnit = unit;
        dragPos = getCanvasPoint(e.clientX, e.clientY);
        dragPointerDownTime = now;
        sellDropzone.classList.remove('hidden');
      });
    } else {
      slot.innerHTML = `<span style="font-size:10px;color:#334155">${idx + 1}</span>`;
    }

    benchSlotsEl.appendChild(slot);
  });
}

function renderInspector(): void {
  const s = engine.state;

  // During combat, show live Damage Meter!
  if (s.phase === 'combat' || s.phase === 'round_end') {
    inspectorTitle.textContent = 'MEDIDOR DE DANO';
    const playerCombatUnits = s.combatUnits
      .filter((u) => u.owner === 'player')
      .sort((a, b) => b.damageDealt - a.damageDealt);

    const maxDmg = Math.max(1, ...playerCombatUnits.map((u) => u.damageDealt));

    inspectorBody.innerHTML = playerCombatUnits
      .map((u) => {
        const bp = BLUEPRINT_MAP[u.blueprintId];
        const pct = Math.round((u.damageDealt / maxDmg) * 100);
        return `
          <div class="dmg-row">
            <div class="dmg-row-top">
              <span style="color:${u.alive ? '#f1f5f9' : '#64748b'}">${bp.name} ${'★'.repeat(u.star)}</span>
              <span style="color:${bp.primaryColor}">${u.damageDealt}</span>
            </div>
            <div class="dmg-bar-track">
              <div class="dmg-bar-fill" style="width:${pct}%;background:${bp.primaryColor}"></div>
            </div>
          </div>
        `;
      })
      .join('');
    return;
  }

  inspectorTitle.textContent = 'DETALHES DO CARRO';
  const selected = s.selectedUnitUid ? engine.findAnyVisibleUnit(s.selectedUnitUid) : null;

  if (!selected) {
    inspectorBody.innerHTML = `
      <div class="inspector-placeholder">
        Clique em qualquer carro da arena ou do Box para ver atributos e habilidade.<br><br>
        <strong>Dica:</strong> Arraste carros para os hexágonos azuis ou dê <strong>duplo-clique</strong> para posicionar rápido.
      </div>
    `;
    return;
  }

  const bp = BLUEPRINT_MAP[selected.blueprintId];
  const origin = TRAITS[bp.origin];
  const role = TRAITS[bp.role];
  const sellVal = getSellValue(bp.cost, selected.star);

  inspectorBody.innerHTML = `
    <div class="insp-header">
      <div class="insp-preview">
        <img src="${getCarPreviewDataUrl(bp, selected.star)}" alt="${bp.name}" />
      </div>
      <div>
        <div class="insp-name">${bp.name}</div>
        <div class="insp-meta">${'★'.repeat(selected.star)} • Tier ${bp.cost} • ${selected.owner === 'player' ? 'Seu Carro' : 'Inimigo'}</div>
      </div>
    </div>

    <div class="trait-pills">
      <span class="trait-pill" style="color:${origin.color}">${origin.icon} ${origin.name}</span>
      <span class="trait-pill" style="color:${role.color}">${role.icon} ${role.name}</span>
    </div>

    <div class="stats-grid">
      <div class="stat-cell"><span>Vida</span><strong>${selected.maxHp}</strong></div>
      <div class="stat-cell"><span>Ataque</span><strong>${selected.atk}</strong></div>
      <div class="stat-cell"><span>Vel. Atk</span><strong>${selected.atkSpeed.toFixed(2)}</strong></div>
      <div class="stat-cell"><span>Blindagem</span><strong>${selected.armor}</strong></div>
      <div class="stat-cell"><span>Alcance</span><strong>${selected.range} hex</strong></div>
      <div class="stat-cell"><span>Mana</span><strong>${selected.mana}/${selected.maxMana}</strong></div>
    </div>

    <div class="ability-box">
      <div class="ability-title">⚡ ${bp.ability.name}</div>
      <div class="ability-desc">${bp.ability.description}</div>
    </div>
  `;

  if (selected.owner === 'player') {
    const sellBtn = document.createElement('button');
    sellBtn.className = 'btn-sell';
    sellBtn.textContent = `VENDER CARRO (+${sellVal}g) [E]`;
    sellBtn.addEventListener('click', () => engine.sellUnit(selected.uid));
    inspectorBody.appendChild(sellBtn);
  }
}

function renderShop(): void {
  const s = engine.state;
  const xpNeed = LEVEL_XP_TABLE[s.level] ?? 999;

  shopLevel.textContent = `Nível ${s.level}`;
  shopXp.textContent = s.level >= 8 ? 'MAX' : `${s.xp} / ${xpNeed} XP`;
  shopXpBar.style.width = s.level >= 8 ? '100%' : `${Math.min(100, (s.xp / xpNeed) * 100)}%`;

  btnBuyXp.disabled = s.level >= 8 || s.gold < 4;
  btnReroll.disabled = s.gold < 2;
  btnLock.textContent = s.shopLocked ? '🔒' : '🔓';
  btnLock.classList.toggle('locked', s.shopLocked);

  const odds = SHOP_ODDS[s.level] ?? SHOP_ODDS[8];
  shopOdds.innerHTML = odds
    .map((pct, i) => `<span style="color:${COST_COLORS[i + 1]}">T${i + 1}: ${pct}%</span>`)
    .join('');

  shopCardsEl.innerHTML = '';
  s.shop.forEach((bpId, idx) => {
    const card = document.createElement('div');
    card.className = 'shop-card';

    if (!bpId) {
      card.classList.add('sold');
      card.textContent = 'VENDIDO';
      shopCardsEl.appendChild(card);
      return;
    }

    const bp = BLUEPRINT_MAP[bpId];
    const origin = TRAITS[bp.origin];
    const role = TRAITS[bp.role];
    const affordable = s.gold >= bp.cost;
    const owned = engine.countOwnedCopies(bpId);

    card.style.borderColor = COST_COLORS[bp.cost];
    if (!affordable) card.classList.add('unaffordable');

    const upgradeTag =
      owned % 3 === 2
        ? '<div class="upgrade-badge">★★ UPGRADE!</div>'
        : owned % 3 === 1
          ? '<div class="upgrade-badge" style="background:#00e5ff">PAR</div>'
          : '';

    card.innerHTML = `
      ${upgradeTag}
      <div class="shop-card-top">
        <span class="shop-card-name">${bp.name}</span>
        <span class="shop-card-cost">${bp.cost}g</span>
      </div>
      <div class="shop-card-mid">
        <img src="${getCarPreviewDataUrl(bp, 1)}" alt="${bp.name}" />
        <div class="shop-card-traits">
          <span class="mini-trait" style="color:${origin.color}">${origin.icon} ${origin.name}</span>
          <span class="mini-trait" style="color:${role.color}">${role.icon} ${role.name}</span>
        </div>
      </div>
    `;

    card.addEventListener('click', () => {
      engine.buyFromShop(idx);
    });

    shopCardsEl.appendChild(card);
  });
}

// ================= MAIN ANIMATION LOOP =================
let lastTime = performance.now();

function loop(now: number): void {
  const dt = (now - lastTime) / 1000;
  lastTime = now;

  engine.update(dt);

  if (engine.state.phase === 'combat') {
    damageMeterRefreshAcc += dt;
    if (damageMeterRefreshAcc >= 0.2) {
      damageMeterRefreshAcc = 0;
      renderInspector();
    }
  }

  if (uiDirty) {
    uiDirty = false;
    renderUI();
  }

  renderArena(ctx, canvasW, canvasH, engine.state, engine.metrics, {
    hoverHex,
    draggingUnit,
    dragPos,
  });

  requestAnimationFrame(loop);
}

requestAnimationFrame(loop);
