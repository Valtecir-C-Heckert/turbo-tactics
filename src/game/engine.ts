import { sound } from './audio';
import {
  BENCH_SIZE,
  BLUEPRINT_MAP,
  BOARD_COLS,
  BOARD_ROWS,
  CAR_BLUEPRINTS,
  LEVEL_XP_TABLE,
  MAX_ROUNDS,
  SHOP_ODDS,
  TRAITS,
  getSellValue,
  getStarMultiplier,
} from './data';
import { type HexMetrics, hexToPixel, pixelDistanceInHexes } from './hex';
import type {
  ActiveSynergy,
  GameState,
  Owner,
  TraitId,
  UnitInstance,
} from './types';

let uidCounter = 1;
function nextUid(prefix = 'u'): string {
  return `${prefix}_${uidCounter++}`;
}

export function createUnit(
  blueprintId: string,
  owner: Owner,
  star: 1 | 2 | 3 = 1,
  col = -1,
  row = -1,
  benchIndex: number | null = null,
): UnitInstance {
  const bp = BLUEPRINT_MAP[blueprintId];
  const mult = getStarMultiplier(star);
  const maxHp = Math.round(bp.hp * mult.hp);
  const atk = Math.round(bp.atk * mult.atk);

  return {
    uid: nextUid(owner === 'player' ? 'p' : 'e'),
    blueprintId,
    star,
    owner,
    col,
    row,
    benchIndex,
    x: 0,
    y: 0,
    angle: owner === 'player' ? -Math.PI / 2 : Math.PI / 2,
    hp: maxHp,
    maxHp,
    shield: 0,
    mana: bp.startMana,
    maxMana: bp.maxMana,
    atk,
    atkSpeed: bp.atkSpeed,
    armor: bp.armor,
    range: bp.range,
    moveSpeed: bp.moveSpeed,
    abilityPower: mult.ability,
    dodgeChance: 0,
    splashRatio: 0,
    sniperBonus: 0,
    manaRegen: 0,
    alive: true,
    targetUid: null,
    attackCooldown: 0.25 + Math.random() * 0.2,
    moveCooldown: 0,
    stunTimer: 0,
    boostTimer: 0,
    boostAtkSpeed: 0,
    hitFlash: 0,
    castFlash: 0,
    damageDealt: 0,
  };
}

export function computeSynergies(units: UnitInstance[]): ActiveSynergy[] {
  const seenBlueprints = new Set<string>();
  const counts: Partial<Record<TraitId, number>> = {};

  for (const u of units) {
    if (seenBlueprints.has(u.blueprintId)) continue;
    seenBlueprints.add(u.blueprintId);
    const bp = BLUEPRINT_MAP[u.blueprintId];
    counts[bp.origin] = (counts[bp.origin] ?? 0) + 1;
    counts[bp.role] = (counts[bp.role] ?? 0) + 1;
  }

  const list: ActiveSynergy[] = [];
  for (const [id, count] of Object.entries(counts) as [TraitId, number][]) {
    const trait = TRAITS[id];
    let activeTierIndex = -1;
    trait.tiers.forEach((t, idx) => {
      if (count >= t.count) activeTierIndex = idx;
    });
    list.push({ trait, count, activeTierIndex });
  }

  list.sort((a, b) => {
    if (b.activeTierIndex !== a.activeTierIndex) return b.activeTierIndex - a.activeTierIndex;
    if (b.count !== a.count) return b.count - a.count;
    return a.trait.name.localeCompare(b.trait.name);
  });

  return list;
}

export class GameEngine {
  public state: GameState;
  public metrics: HexMetrics;
  private onChange: () => void;

  constructor(metrics: HexMetrics, onChange: () => void) {
    this.metrics = metrics;
    this.onChange = onChange;
    this.state = this.createInitialState();
    this.syncUnitPositions();
  }

  public setMetrics(metrics: HexMetrics): void {
    this.metrics = metrics;
    if (this.state.phase === 'prep') {
      this.syncUnitPositions();
    }
  }

  public reset(): void {
    this.state = this.createInitialState();
    this.syncUnitPositions();
    this.onChange();
  }

  private createInitialState(): GameState {
    const starter = createUnit('civic_turbo', 'player', 1, 3, 4, null);
    const state: GameState = {
      stage: 1,
      round: 1,
      maxRounds: MAX_ROUNDS,
      playerHp: 100,
      maxPlayerHp: 100,
      gold: 10,
      level: 3,
      xp: 0,
      winStreak: 0,
      loseStreak: 0,
      shop: [null, null, null, null, null],
      shopLocked: false,
      phase: 'prep',
      phaseTimer: 30,
      combatTime: 0,
      combatSpeed: 1,
      bench: Array.from({ length: BENCH_SIZE }, () => null),
      playerBoard: [starter],
      enemyBoard: [],
      combatUnits: [],
      projectiles: [],
      particles: [],
      shockwaves: [],
      floatingTexts: [],
      tireTracks: [],
      selectedUnitUid: null,
      lastRoundBanner: {
        text: 'RODADA 1 — PREPARAÇÃO',
        subtext: 'Compre carros, monte sinergias e clique em INICIAR COMBATE',
        color: '#00e5ff',
        timer: 3.5,
      },
    };
    this.rollShopOnState(state);
    state.enemyBoard = this.generateEnemyWave(1);
    return state;
  }

  public syncUnitPositions(): void {
    for (const u of this.state.playerBoard) {
      const p = hexToPixel(u.col, u.row, this.metrics);
      u.x = p.x;
      u.y = p.y;
      u.angle = -Math.PI / 2;
      this.resetUnitStatsToBase(u);
    }
    for (const u of this.state.enemyBoard) {
      const p = hexToPixel(u.col, u.row, this.metrics);
      u.x = p.x;
      u.y = p.y;
      u.angle = Math.PI / 2;
      this.resetUnitStatsToBase(u);
    }
  }

  private resetUnitStatsToBase(u: UnitInstance): void {
    const bp = BLUEPRINT_MAP[u.blueprintId];
    const mult = getStarMultiplier(u.star);
    u.maxHp = Math.round(bp.hp * mult.hp);
    u.hp = u.maxHp;
    u.shield = 0;
    u.mana = bp.startMana;
    u.maxMana = bp.maxMana;
    u.atk = Math.round(bp.atk * mult.atk);
    u.atkSpeed = bp.atkSpeed;
    u.armor = bp.armor;
    u.range = bp.range;
    u.moveSpeed = bp.moveSpeed;
    u.abilityPower = mult.ability;
    u.dodgeChance = 0;
    u.splashRatio = 0;
    u.sniperBonus = 0;
    u.manaRegen = 0;
    u.alive = true;
    u.targetUid = null;
    u.stunTimer = 0;
    u.boostTimer = 0;
    u.boostAtkSpeed = 0;
    u.hitFlash = 0;
    u.castFlash = 0;
    u.damageDealt = 0;
  }

  // ================= SHOP & ECONOMY =================

  private rollShopOnState(state: GameState): void {
    const odds = SHOP_ODDS[state.level] ?? SHOP_ODDS[8];
    const nextShop: (string | null)[] = [];

    for (let i = 0; i < 5; i++) {
      const r = Math.random() * 100;
      let cost: 1 | 2 | 3 | 4 = 1;
      if (r < odds[0]) cost = 1;
      else if (r < odds[0] + odds[1]) cost = 2;
      else if (r < odds[0] + odds[1] + odds[2]) cost = 3;
      else cost = 4;

      const pool = CAR_BLUEPRINTS.filter((c) => c.cost === cost);
      const chosen = pool[Math.floor(Math.random() * pool.length)];
      nextShop.push(chosen.id);
    }
    state.shop = nextShop;
  }

  public rerollShop(): boolean {
    if (this.state.phase === 'victory' || this.state.phase === 'defeat') return false;
    if (this.state.gold < 2) return false;
    this.state.gold -= 2;
    this.state.shopLocked = false;
    this.rollShopOnState(this.state);
    sound.reroll();
    this.onChange();
    return true;
  }

  public toggleShopLock(): void {
    this.state.shopLocked = !this.state.shopLocked;
    this.onChange();
  }

  public buyXp(): boolean {
    if (this.state.phase === 'victory' || this.state.phase === 'defeat') return false;
    if (this.state.level >= 8 || this.state.gold < 4) return false;
    this.state.gold -= 4;
    this.addXp(4);
    sound.buy();
    this.onChange();
    return true;
  }

  private addXp(amount: number): void {
    if (this.state.level >= 8) return;
    this.state.xp += amount;
    while (this.state.level < 8 && this.state.xp >= LEVEL_XP_TABLE[this.state.level]) {
      this.state.xp -= LEVEL_XP_TABLE[this.state.level];
      this.state.level += 1;
    }
    if (this.state.level >= 8) this.state.xp = 0;
  }

  public countOwnedCopies(blueprintId: string): number {
    let count = 0;
    for (const u of this.state.playerBoard) {
      if (u.blueprintId === blueprintId) count += u.star === 1 ? 1 : u.star === 2 ? 3 : 9;
    }
    for (const u of this.state.bench) {
      if (u && u.blueprintId === blueprintId) count += u.star === 1 ? 1 : u.star === 2 ? 3 : 9;
    }
    return count;
  }

  public buyFromShop(slotIndex: number): boolean {
    if (this.state.phase === 'victory' || this.state.phase === 'defeat') return false;
    const blueprintId = this.state.shop[slotIndex];
    if (!blueprintId) return false;
    const bp = BLUEPRINT_MAP[blueprintId];
    if (this.state.gold < bp.cost) return false;

    const emptyBenchIdx = this.state.bench.findIndex((b) => b === null);
    // Allow purchase even if bench is full IF it immediately completes a 3-of-a-kind 1★ merge
    const star1Copies = this.getAllPlayerUnits().filter(
      (u) => u.blueprintId === blueprintId && u.star === 1,
    );

    if (emptyBenchIdx === -1 && star1Copies.length < 2) {
      return false;
    }

    this.state.gold -= bp.cost;
    this.state.shop[slotIndex] = null;

    if (emptyBenchIdx !== -1) {
      const unit = createUnit(blueprintId, 'player', 1, -1, -1, emptyBenchIdx);
      this.state.bench[emptyBenchIdx] = unit;
    } else {
      // Temporary unit just to trigger immediate 2★ merge
      const unit = createUnit(blueprintId, 'player', 1, -1, -1, null);
      this.mergeDirectlyWithExtra(unit);
    }

    sound.buy();
    this.tryAutoMerge(blueprintId);
    this.onChange();
    return true;
  }

  private mergeDirectlyWithExtra(extra: UnitInstance): void {
    const matches = this.getAllPlayerUnits().filter(
      (u) => u.blueprintId === extra.blueprintId && u.star === 1,
    );
    if (matches.length < 2) return;
    // Prefer keeping a board unit if available
    matches.sort((a, b) => (a.benchIndex === null ? -1 : 1) - (b.benchIndex === null ? -1 : 1));
    const keeper = matches[0];
    const sacrifice = matches[1];
    this.removePlayerUnit(sacrifice.uid);
    this.upgradeUnitStar(keeper, 2);
  }

  private tryAutoMerge(blueprintId: string): void {
    for (const targetStar of [1, 2] as const) {
      let merged = true;
      while (merged) {
        merged = false;
        // During combat, only merge bench units (avoid mutating live combat units mid-fight)
        const pool =
          this.state.phase === 'prep'
            ? this.getAllPlayerUnits()
            : (this.state.bench.filter(Boolean) as UnitInstance[]);

        const matches = pool.filter(
          (u) => u.blueprintId === blueprintId && u.star === targetStar,
        );
        if (matches.length >= 3) {
          // Prefer keeping a unit already on the board
          matches.sort(
            (a, b) => (a.benchIndex === null ? -1 : 1) - (b.benchIndex === null ? -1 : 1),
          );
          const keeper = matches[0];
          this.removePlayerUnit(matches[1].uid);
          this.removePlayerUnit(matches[2].uid);
          const nextStar = (targetStar + 1) as 2 | 3;
          this.upgradeUnitStar(keeper, nextStar);
          merged = true;
        }
      }
    }
  }

  private upgradeUnitStar(unit: UnitInstance, newStar: 2 | 3): void {
    unit.star = newStar;
    this.resetUnitStatsToBase(unit);
    sound.starUp(newStar);

    const p =
      unit.benchIndex === null
        ? hexToPixel(unit.col, unit.row, this.metrics)
        : { x: this.metrics.originX + this.metrics.width * 3, y: this.metrics.originY + this.metrics.radius * 7 };

    const color = newStar === 3 ? '#ffd633' : '#00e5ff';
    this.state.shockwaves.push({
      x: p.x,
      y: p.y,
      radius: 10,
      maxRadius: newStar === 3 ? 110 : 75,
      color,
      alpha: 1,
      lineWidth: 4,
    });
    this.spawnParticles(p.x, p.y, color, newStar === 3 ? 28 : 16, 150);
    this.state.floatingTexts.push({
      x: p.x,
      y: p.y - 24,
      vy: -38,
      text: `${'★'.repeat(newStar)} UPGRADE!`,
      color,
      size: newStar === 3 ? 18 : 15,
      life: 1.4,
      maxLife: 1.4,
    });
  }

  public sellUnit(uid: string): boolean {
    const unit = this.findPlayerUnit(uid);
    if (!unit) return false;
    // Cannot sell board units mid-combat
    if (this.state.phase !== 'prep' && unit.benchIndex === null) return false;

    const bp = BLUEPRINT_MAP[unit.blueprintId];
    const refund = getSellValue(bp.cost, unit.star);
    this.removePlayerUnit(uid);
    this.state.gold += refund;
    if (this.state.selectedUnitUid === uid) {
      this.state.selectedUnitUid = null;
    }
    sound.sell();
    this.onChange();
    return true;
  }

  // ================= BOARD & BENCH PLACEMENT =================

  public getAllPlayerUnits(): UnitInstance[] {
    const res = [...this.state.playerBoard];
    for (const b of this.state.bench) {
      if (b) res.push(b);
    }
    return res;
  }

  public findPlayerUnit(uid: string): UnitInstance | null {
    const onBoard = this.state.playerBoard.find((u) => u.uid === uid);
    if (onBoard) return onBoard;
    for (const b of this.state.bench) {
      if (b && b.uid === uid) return b;
    }
    return null;
  }

  public findAnyVisibleUnit(uid: string): UnitInstance | null {
    if (this.state.phase === 'combat' || this.state.phase === 'round_end') {
      const c = this.state.combatUnits.find((u) => u.uid === uid);
      if (c) return c;
    }
    const p = this.findPlayerUnit(uid);
    if (p) return p;
    return this.state.enemyBoard.find((u) => u.uid === uid) ?? null;
  }

  private removePlayerUnit(uid: string): void {
    const bIdx = this.state.playerBoard.findIndex((u) => u.uid === uid);
    if (bIdx !== -1) {
      this.state.playerBoard.splice(bIdx, 1);
      return;
    }
    for (let i = 0; i < this.state.bench.length; i++) {
      if (this.state.bench[i]?.uid === uid) {
        this.state.bench[i] = null;
        return;
      }
    }
  }

  public getBoardUnitAt(col: number, row: number): UnitInstance | null {
    const p = this.state.playerBoard.find((u) => u.col === col && u.row === row);
    if (p) return p;
    const e = this.state.enemyBoard.find((u) => u.col === col && u.row === row);
    return e ?? null;
  }

  public moveUnitToHex(uid: string, col: number, row: number): boolean {
    if (this.state.phase !== 'prep') return false;
    // Player can only place on rows 3..5
    if (row < 3 || row >= BOARD_ROWS || col < 0 || col >= BOARD_COLS) return false;

    const unit = this.findPlayerUnit(uid);
    if (!unit) return false;

    const occupant = this.state.playerBoard.find((u) => u.col === col && u.row === row);
    if (occupant && occupant.uid === unit.uid) return true;

    const fromBench = unit.benchIndex !== null;

    if (fromBench) {
      const srcBench = unit.benchIndex!;
      if (occupant) {
        // Swap bench unit with board occupant
        this.state.bench[srcBench] = occupant;
        occupant.benchIndex = srcBench;
        occupant.col = -1;
        occupant.row = -1;

        const idx = this.state.playerBoard.indexOf(occupant);
        this.state.playerBoard[idx] = unit;
        unit.benchIndex = null;
        unit.col = col;
        unit.row = row;
      } else {
        // Enforce level cap
        if (this.state.playerBoard.length >= this.state.level) {
          this.state.floatingTexts.push({
            x: hexToPixel(col, row, this.metrics).x,
            y: hexToPixel(col, row, this.metrics).y - 16,
            vy: -30,
            text: `LIMITE NÍVEL ${this.state.level}!`,
            color: '#ff5252',
            size: 13,
            life: 1.1,
            maxLife: 1.1,
          });
          return false;
        }
        this.state.bench[srcBench] = null;
        unit.benchIndex = null;
        unit.col = col;
        unit.row = row;
        this.state.playerBoard.push(unit);
      }
    } else {
      // Moving from board to board
      if (occupant) {
        const oldCol = unit.col;
        const oldRow = unit.row;
        unit.col = col;
        unit.row = row;
        occupant.col = oldCol;
        occupant.row = oldRow;
      } else {
        unit.col = col;
        unit.row = row;
      }
    }

    this.syncUnitPositions();
    sound.place();
    this.onChange();
    return true;
  }

  public moveUnitToBench(uid: string, targetBenchIdx: number): boolean {
    if (targetBenchIdx < 0 || targetBenchIdx >= BENCH_SIZE) return false;
    const unit = this.findPlayerUnit(uid);
    if (!unit) return false;

    const fromBench = unit.benchIndex !== null;
    if (!fromBench && this.state.phase !== 'prep') return false;

    const occupant = this.state.bench[targetBenchIdx];
    if (occupant && occupant.uid === unit.uid) return true;

    if (fromBench) {
      const srcIdx = unit.benchIndex!;
      this.state.bench[srcIdx] = occupant;
      if (occupant) occupant.benchIndex = srcIdx;
      this.state.bench[targetBenchIdx] = unit;
      unit.benchIndex = targetBenchIdx;
    } else {
      // From board to bench
      const boardIdx = this.state.playerBoard.indexOf(unit);
      if (occupant) {
        // Swap board unit with bench occupant
        occupant.benchIndex = null;
        occupant.col = unit.col;
        occupant.row = unit.row;
        this.state.playerBoard[boardIdx] = occupant;
      } else {
        this.state.playerBoard.splice(boardIdx, 1);
      }
      unit.col = -1;
      unit.row = -1;
      unit.benchIndex = targetBenchIdx;
      this.state.bench[targetBenchIdx] = unit;
    }

    this.syncUnitPositions();
    sound.place();
    this.onChange();
    return true;
  }

  public quickToggleUnit(uid: string): boolean {
    if (this.state.phase !== 'prep') return false;
    const unit = this.findPlayerUnit(uid);
    if (!unit) return false;

    if (unit.benchIndex !== null) {
      // Move to first empty player hex (prefer front row for melee, back row for ranged)
      const bp = BLUEPRINT_MAP[unit.blueprintId];
      const preferredRows = bp.range <= 1 ? [3, 4, 5] : [5, 4, 3];
      for (const r of preferredRows) {
        for (const c of [3, 2, 4, 1, 5, 0, 6]) {
          if (!this.state.playerBoard.some((u) => u.col === c && u.row === r)) {
            return this.moveUnitToHex(uid, c, r);
          }
        }
      }
      return false;
    } else {
      const emptyBench = this.state.bench.findIndex((b) => b === null);
      if (emptyBench === -1) return false;
      return this.moveUnitToBench(uid, emptyBench);
    }
  }

  // ================= ENEMY WAVE GENERATOR =================

  private generateEnemyWave(round: number): UnitInstance[] {
    const waveTemplates: {
      units: { id: string; star: 1 | 2 | 3; col: number; row: number }[];
    }[] = [
      // Round 1: 2 light cars
      {
        units: [
          { id: 'kei_truck', star: 1, col: 3, row: 2 },
          { id: 'civic_turbo', star: 1, col: 2, row: 1 },
        ],
      },
      // Round 2: 3 cars (JDM + Tank)
      {
        units: [
          { id: 'impala_67', star: 1, col: 3, row: 2 },
          { id: 'civic_turbo', star: 1, col: 4, row: 2 },
          { id: 'buggy_baja', star: 1, col: 1, row: 0 },
        ],
      },
      // Round 3: 3 cars with a 2-star frontline
      {
        units: [
          { id: 'impala_67', star: 2, col: 3, row: 2 },
          { id: 'neon_pod', star: 1, col: 2, row: 1 },
          { id: 'cyber_bike', star: 1, col: 5, row: 0 },
        ],
      },
      // Round 4: 4 cars (Muscle + Wrecker)
      {
        units: [
          { id: 'hummer_x', star: 1, col: 2, row: 2 },
          { id: 'charger_rt', star: 2, col: 4, row: 2 },
          { id: 'rx7_drift', star: 1, col: 3, row: 1 },
          { id: 'buggy_baja', star: 2, col: 6, row: 0 },
        ],
      },
      // Round 5: 5 cars (Cyber Neon + Sniper)
      {
        units: [
          { id: 'hummer_x', star: 2, col: 3, row: 2 },
          { id: 'neon_pod', star: 2, col: 2, row: 2 },
          { id: 'cyber_bike', star: 2, col: 5, row: 1 },
          { id: 'cyber_rail', star: 1, col: 1, row: 0 },
          { id: 'skyline_gtr', star: 1, col: 6, row: 0 },
        ],
      },
      // Round 6: 5 cars (JDM Drift squad)
      {
        units: [
          { id: 'kei_truck', star: 2, col: 2, row: 2 },
          { id: 'rx7_drift', star: 2, col: 4, row: 2 },
          { id: 'civic_turbo', star: 2, col: 3, row: 2 },
          { id: 'mustang_shelby', star: 2, col: 5, row: 1 },
          { id: 'skyline_gtr', star: 2, col: 0, row: 0 },
        ],
      },
      // Round 7: 6 cars (Off-Road Titans)
      {
        units: [
          { id: 'hummer_x', star: 2, col: 2, row: 2 },
          { id: 'monster_6x6', star: 2, col: 4, row: 2 },
          { id: 'dakar_titan', star: 1, col: 3, row: 2 },
          { id: 'charger_rt', star: 2, col: 5, row: 1 },
          { id: 'buggy_baja', star: 2, col: 0, row: 0 },
          { id: 'cyber_rail', star: 2, col: 6, row: 0 },
        ],
      },
      // Round 8: 6 cars (Cyber Valkyrie comp)
      {
        units: [
          { id: 'valkyrie_f1', star: 2, col: 3, row: 2 },
          { id: 'hummer_x', star: 2, col: 1, row: 2 },
          { id: 'neon_pod', star: 2, col: 5, row: 2 },
          { id: 'cyber_bike', star: 2, col: 2, row: 1 },
          { id: 'cyber_rail', star: 2, col: 0, row: 0 },
          { id: 'interceptor_v12', star: 1, col: 6, row: 0 },
        ],
      },
      // Round 9: 7 cars (Muscle V8 + Snipers)
      {
        units: [
          { id: 'impala_67', star: 3, col: 2, row: 2 },
          { id: 'monster_6x6', star: 2, col: 4, row: 2 },
          { id: 'mustang_shelby', star: 2, col: 3, row: 2 },
          { id: 'charger_rt', star: 2, col: 5, row: 2 },
          { id: 'dakar_titan', star: 2, col: 1, row: 1 },
          { id: 'skyline_gtr', star: 2, col: 0, row: 0 },
          { id: 'interceptor_v12', star: 2, col: 6, row: 0 },
        ],
      },
      // Round 10: GRAND FINALE BOSS SQUAD (7 cars)
      {
        units: [
          { id: 'valkyrie_f1', star: 2, col: 3, row: 2 },
          { id: 'dakar_titan', star: 2, col: 2, row: 2 },
          { id: 'monster_6x6', star: 2, col: 4, row: 2 },
          { id: 'rx7_drift', star: 3, col: 5, row: 2 },
          { id: 'mustang_shelby', star: 2, col: 1, row: 1 },
          { id: 'cyber_rail', star: 2, col: 0, row: 0 },
          { id: 'interceptor_v12', star: 2, col: 6, row: 0 },
        ],
      },
    ];

    const tpl = waveTemplates[Math.min(round - 1, waveTemplates.length - 1)];
    return tpl.units.map((u) => createUnit(u.id, 'enemy', u.star, u.col, u.row, null));
  }

  // ================= COMBAT START & SYNERGIES =================

  public startCombat(): void {
    if (this.state.phase !== 'prep') return;

    // Auto-deploy bench units if player has spare level slots
    while (this.state.playerBoard.length < this.state.level) {
      const nextBench = this.state.bench.find((b) => b !== null);
      if (!nextBench) break;
      if (!this.quickToggleUnit(nextBench.uid)) break;
    }

    if (this.state.playerBoard.length === 0) {
      this.state.lastRoundBanner = {
        text: 'POSICIONE AO MENOS 1 CARRO!',
        subtext: 'Compre um carro na loja abaixo e coloque na arena',
        color: '#ff5252',
        timer: 2.2,
      };
      this.onChange();
      return;
    }

    this.state.phase = 'combat';
    this.state.combatTime = 0;
    this.state.projectiles = [];
    this.state.particles = [];
    this.state.shockwaves = [];
    this.state.floatingTexts = [];
    this.state.tireTracks = [];

    // Clone units for combat simulation so prep board stays untouched
    const pClones = this.state.playerBoard.map((u) => this.cloneForCombat(u));
    const eClones = this.state.enemyBoard.map((u) => this.cloneForCombat(u));

    this.applySynergiesToTeam(pClones);
    this.applySynergiesToTeam(eClones);

    this.state.combatUnits = [...pClones, ...eClones];
    this.state.lastRoundBanner = {
      text: `COMBATE — RODADA ${this.state.round}`,
      subtext: 'Motores ligados!',
      color: '#ff8c24',
      timer: 1.6,
    };
    sound.combatStart();
    this.onChange();
  }

  private cloneForCombat(u: UnitInstance): UnitInstance {
    const p = hexToPixel(u.col, u.row, this.metrics);
    const clone: UnitInstance = { ...u };
    this.resetUnitStatsToBase(clone);
    clone.x = p.x;
    clone.y = p.y;
    clone.angle = u.owner === 'player' ? -Math.PI / 2 : Math.PI / 2;
    clone.attackCooldown = 0.2 + Math.random() * 0.25;
    return clone;
  }

  private applySynergiesToTeam(team: UnitInstance[]): void {
    const synergies = computeSynergies(team);
    const activeMap = new Map<TraitId, number>();
    for (const s of synergies) {
      if (s.activeTierIndex >= 0) {
        activeMap.set(s.trait.id, s.activeTierIndex);
      }
    }

    const tankTier = activeMap.get('tank') ?? -1;

    for (const u of team) {
      const bp = BLUEPRINT_MAP[u.blueprintId];

      // Global Tank armor buff
      if (tankTier === 0) u.armor += bp.role === 'tank' ? 24 : 12;
      if (tankTier === 1) u.armor += bp.role === 'tank' ? 56 : 28;

      // Origin buffs
      const jdmTier = activeMap.get('jdm') ?? -1;
      if (bp.origin === 'jdm' && jdmTier >= 0) {
        u.atkSpeed *= jdmTier === 0 ? 1.25 : 1.55;
        u.dodgeChance += jdmTier === 0 ? 0.15 : 0.3;
      }

      const muscleTier = activeMap.get('muscle') ?? -1;
      if (bp.origin === 'muscle' && muscleTier >= 0) {
        u.atk += muscleTier === 0 ? 18 : 42;
        u.shield += muscleTier === 0 ? 160 : 380;
      }

      const cyberTier = activeMap.get('cyber') ?? -1;
      if (bp.origin === 'cyber' && cyberTier >= 0) {
        u.abilityPower *= cyberTier === 0 ? 1.25 : 1.6;
        u.manaRegen += cyberTier === 0 ? 6 : 14;
      }

      const offroadTier = activeMap.get('offroad') ?? -1;
      if (bp.origin === 'offroad' && offroadTier >= 0) {
        const hpBonus = offroadTier === 0 ? 240 : 580;
        u.maxHp += hpBonus;
        u.hp += hpBonus;
        u.armor += offroadTier === 0 ? 18 : 42;
      }

      // Role buffs
      const sniperTier = activeMap.get('sniper') ?? -1;
      if (bp.role === 'sniper' && sniperTier >= 0) {
        u.sniperBonus = sniperTier === 0 ? 0.12 : 0.24;
      }

      const nitroTier = activeMap.get('nitro') ?? -1;
      if (bp.role === 'nitro' && nitroTier >= 0) {
        u.mana = Math.min(u.maxMana, u.mana + (nitroTier === 0 ? 20 : 45));
        u.boostTimer = 5;
        u.boostAtkSpeed = nitroTier === 0 ? 0.3 : 0.65;
      }

      const wreckerTier = activeMap.get('wrecker') ?? -1;
      if (bp.role === 'wrecker' && wreckerTier >= 0) {
        u.splashRatio = wreckerTier === 0 ? 0.25 : 0.55;
      }
    }
  }

  public toggleCombatSpeed(): void {
    this.state.combatSpeed = this.state.combatSpeed === 1 ? 2 : 1;
    this.onChange();
  }

  // ================= REAL-TIME SIMULATION TICK =================

  public update(rawDt: number): void {
    const dt = Math.min(rawDt, 0.05);

    if (this.state.lastRoundBanner) {
      this.state.lastRoundBanner.timer -= dt;
      if (this.state.lastRoundBanner.timer <= 0) {
        this.state.lastRoundBanner = null;
      }
    }

    // Always animate particles, shockwaves, floating texts, and tire tracks
    this.updateVfx(dt);

    if (this.state.phase === 'round_end') {
      this.state.phaseTimer -= dt;
      if (this.state.phaseTimer <= 0) {
        this.advanceToNextPrep();
      }
      return;
    }

    if (this.state.phase !== 'combat') return;

    const simDt = dt * this.state.combatSpeed;
    this.state.combatTime += simDt;

    const overtimeMult = this.state.combatTime > 25 ? 2.0 : 1.0;

    // Update each alive unit
    for (const u of this.state.combatUnits) {
      if (!u.alive) continue;

      if (u.hitFlash > 0) u.hitFlash = Math.max(0, u.hitFlash - simDt * 4);
      if (u.castFlash > 0) u.castFlash = Math.max(0, u.castFlash - simDt * 2.5);

      if (u.boostTimer > 0) {
        u.boostTimer = Math.max(0, u.boostTimer - simDt);
        if (u.boostTimer === 0) u.boostAtkSpeed = 0;
      }

      if (u.manaRegen > 0) {
        u.mana = Math.min(u.maxMana, u.mana + u.manaRegen * simDt);
      }

      if (u.stunTimer > 0) {
        u.stunTimer = Math.max(0, u.stunTimer - simDt);
        continue;
      }

      const target = this.findNearestEnemy(u);
      if (!target) continue;
      u.targetUid = target.uid;

      const distHex = pixelDistanceInHexes(u.x, u.y, target.x, target.y, this.metrics);
      const desiredAngle = Math.atan2(target.y - u.y, target.x - u.x);
      u.angle = lerpAngle(u.angle, desiredAngle, Math.min(1, simDt * 10));

      const effectiveRange = u.range <= 1 ? 1.05 : u.range + 0.15;

      if (distHex > effectiveRange) {
        // Drive smoothly toward target with soft separation from other cars
        let sepX = 0;
        let sepY = 0;
        const minSep = this.metrics.radius * 1.12;
        for (const other of this.state.combatUnits) {
          if (!other.alive || other.uid === u.uid) continue;
          const dx = u.x - other.x;
          const dy = u.y - other.y;
          const d = Math.hypot(dx, dy);
          if (d > 0.1 && d < minSep) {
            const push = (minSep - d) / minSep;
            sepX += (dx / d) * push * 90;
            sepY += (dy / d) * push * 90;
          }
        }

        const dirX = Math.cos(desiredAngle);
        const dirY = Math.sin(desiredAngle);
        const prevX = u.x;
        const prevY = u.y;
        u.x += (dirX * u.moveSpeed + sepX) * simDt;
        u.y += (dirY * u.moveSpeed + sepY) * simDt;

        // Subtle tire tracks
        u.moveCooldown -= simDt;
        if (u.moveCooldown <= 0) {
          u.moveCooldown = 0.08;
          this.state.tireTracks.push({
            x1: prevX,
            y1: prevY,
            x2: u.x,
            y2: u.y,
            alpha: 0.28,
          });
          if (this.state.tireTracks.length > 260) {
            this.state.tireTracks.shift();
          }
        }
      } else {
        // In range! Check ability first, then basic attack
        if (u.mana >= u.maxMana) {
          u.mana = 0;
          this.castAbility(u, target, overtimeMult);
          u.attackCooldown = 0.35;
        } else {
          u.attackCooldown -= simDt * overtimeMult;
          if (u.attackCooldown <= 0) {
            const effAtkSpeed = u.atkSpeed * (1 + u.boostAtkSpeed);
            u.attackCooldown = 1 / Math.max(0.2, effAtkSpeed);
            this.performBasicAttack(u, target, overtimeMult);
          }
        }
      }
    }

    // Update projectiles
    this.updateProjectiles(simDt);

    // Check round end condition
    const playersAlive = this.state.combatUnits.some((u) => u.owner === 'player' && u.alive);
    const enemiesAlive = this.state.combatUnits.some((u) => u.owner === 'enemy' && u.alive);

    if (!playersAlive || !enemiesAlive) {
      this.resolveCombat(playersAlive && !enemiesAlive);
    }
  }

  private findNearestEnemy(unit: UnitInstance): UnitInstance | null {
    let best: UnitInstance | null = null;
    let bestDist = Infinity;
    for (const other of this.state.combatUnits) {
      if (!other.alive || other.owner === unit.owner) continue;
      const d = Math.hypot(other.x - unit.x, other.y - unit.y);
      if (d < bestDist) {
        bestDist = d;
        best = other;
      }
    }
    return best;
  }

  private performBasicAttack(attacker: UnitInstance, target: UnitInstance, overtimeMult: number): void {
    const bp = BLUEPRINT_MAP[attacker.blueprintId];
    const distHex = pixelDistanceInHexes(attacker.x, attacker.y, target.x, target.y, this.metrics);
    const sniperMult = 1 + attacker.sniperBonus * Math.max(0, distHex - 1);
    const dmg = Math.round(attacker.atk * sniperMult * overtimeMult);

    attacker.mana = Math.min(attacker.maxMana, attacker.mana + 12);

    if (attacker.range <= 1) {
      // Melee ram attack
      this.applyDamage(attacker, target, dmg, false);
      this.spawnParticles(
        (attacker.x + target.x) / 2,
        (attacker.y + target.y) / 2,
        '#ffd633',
        6,
        90,
      );
      if (attacker.splashRatio > 0) {
        this.applySplashDamage(attacker, target, Math.round(dmg * attacker.splashRatio), 95);
      }
      sound.hit(false);
    } else {
      // Ranged neon bolt
      const angle = Math.atan2(target.y - attacker.y, target.x - attacker.x);
      const speed = 460;
      this.state.projectiles.push({
        id: nextUid('prj'),
        owner: attacker.owner,
        sourceUid: attacker.uid,
        targetUid: target.uid,
        x: attacker.x + Math.cos(angle) * 16,
        y: attacker.y + Math.sin(angle) * 16,
        vx: Math.cos(angle) * speed,
        vy: Math.sin(angle) * speed,
        speed,
        damage: dmg,
        color: bp.primaryColor,
        radius: 5,
        piercing: false,
        hitUids: [],
        splashRadius: attacker.splashRatio > 0 ? 85 : 0,
        isAbility: false,
        life: 2.0,
      });
    }
  }

  private castAbility(caster: UnitInstance, target: UnitInstance, overtimeMult: number): void {
    const bp = BLUEPRINT_MAP[caster.blueprintId];
    const ab = bp.ability;
    const power = Math.round(ab.power * caster.abilityPower * overtimeMult);
    caster.castFlash = 1;
    sound.ability();

    this.state.floatingTexts.push({
      x: caster.x,
      y: caster.y - 26,
      vy: -26,
      text: ab.name.toUpperCase(),
      color: bp.primaryColor,
      size: 11,
      life: 1.0,
      maxLife: 1.0,
    });

    switch (ab.type) {
      case 'nitro_burst': {
        caster.boostTimer = 4;
        caster.boostAtkSpeed = Math.max(caster.boostAtkSpeed, ab.secondary ?? 0.6);
        this.applyDamage(caster, target, power, true);
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 8,
          maxRadius: 58,
          color: '#39ff9c',
          alpha: 0.9,
          lineWidth: 3,
        });
        this.spawnParticles(caster.x, caster.y, '#39ff9c', 14, 140);
        break;
      }
      case 'shield_slam': {
        caster.shield += power;
        const slamDmg = Math.round((ab.secondary ?? 100) * caster.abilityPower * overtimeMult);
        this.applyDamage(caster, target, slamDmg, true);
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 10,
          maxRadius: 68,
          color: '#4ea8ff',
          alpha: 0.95,
          lineWidth: 4,
        });
        this.spawnParticles(target.x, target.y, '#4ea8ff', 14, 120);
        break;
      }
      case 'emp_nova': {
        const radius = ab.radius ?? 140;
        if (bp.id === 'valkyrie_f1') {
          caster.shield += Math.round(power * 0.9);
        }
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 12,
          maxRadius: radius,
          color: '#00e5ff',
          alpha: 1,
          lineWidth: 4,
        });
        for (const foe of this.state.combatUnits) {
          if (!foe.alive || foe.owner === caster.owner) continue;
          if (Math.hypot(foe.x - caster.x, foe.y - caster.y) <= radius) {
            this.applyDamage(caster, foe, power, true);
            foe.stunTimer = Math.max(foe.stunTimer, ab.secondary ?? 1.2);
            this.spawnParticles(foe.x, foe.y, '#00e5ff', 10, 110);
          }
        }
        break;
      }
      case 'drift_spin': {
        const radius = ab.radius ?? 125;
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 10,
          maxRadius: radius,
          color: '#ff3b7f',
          alpha: 1,
          lineWidth: 5,
        });
        this.spawnParticles(caster.x, caster.y, '#ffd166', 22, 160);
        for (const foe of this.state.combatUnits) {
          if (!foe.alive || foe.owner === caster.owner) continue;
          if (Math.hypot(foe.x - caster.x, foe.y - caster.y) <= radius) {
            this.applyDamage(caster, foe, power, true);
          }
        }
        break;
      }
      case 'seismic_slam': {
        const radius = ab.radius ?? 145;
        this.state.shockwaves.push({
          x: target.x,
          y: target.y,
          radius: 12,
          maxRadius: radius,
          color: '#ff8c24',
          alpha: 1,
          lineWidth: 5,
        });
        this.spawnParticles(target.x, target.y, '#ff8c24', 22, 160);
        for (const foe of this.state.combatUnits) {
          if (!foe.alive || foe.owner === caster.owner) continue;
          if (Math.hypot(foe.x - target.x, foe.y - target.y) <= radius) {
            this.applyDamage(caster, foe, power, true);
            foe.stunTimer = Math.max(foe.stunTimer, ab.secondary ?? 1.4);
          }
        }
        break;
      }
      case 'rail_shot': {
        const angle = Math.atan2(target.y - caster.y, target.x - caster.x);
        const speed = 680;
        this.state.projectiles.push({
          id: nextUid('rail'),
          owner: caster.owner,
          sourceUid: caster.uid,
          targetUid: target.uid,
          x: caster.x,
          y: caster.y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed,
          speed,
          damage: power,
          color: '#ffd633',
          radius: 8,
          piercing: false,
          hitUids: [],
          splashRadius: 0,
          isAbility: true,
          life: 1.8,
        });
        break;
      }
      case 'plasma_beam': {
        const angle = Math.atan2(target.y - caster.y, target.x - caster.x);
        const speed = 720;
        this.state.projectiles.push({
          id: nextUid('beam'),
          owner: caster.owner,
          sourceUid: caster.uid,
          targetUid: null,
          x: caster.x,
          y: caster.y,
          vx: Math.cos(angle) * speed,
          vy: Math.sin(angle) * speed,
          speed,
          damage: power,
          color: '#00f0ff',
          radius: 11,
          piercing: true,
          hitUids: [],
          splashRadius: 0,
          isAbility: true,
          life: 1.5,
        });
        break;
      }
      case 'homing_missiles': {
        const count = ab.secondary ?? 3;
        const enemies = this.state.combatUnits.filter(
          (e) => e.alive && e.owner !== caster.owner,
        );
        for (let i = 0; i < count; i++) {
          const picked = enemies[i % Math.max(1, enemies.length)] ?? target;
          const spread = (i - (count - 1) / 2) * 0.35;
          const angle = Math.atan2(picked.y - caster.y, picked.x - caster.x) + spread;
          const speed = 420;
          this.state.projectiles.push({
            id: nextUid('msl'),
            owner: caster.owner,
            sourceUid: caster.uid,
            targetUid: picked.uid,
            x: caster.x,
            y: caster.y,
            vx: Math.cos(angle) * speed,
            vy: Math.sin(angle) * speed,
            speed,
            damage: power,
            color: '#ff5226',
            radius: 7,
            piercing: false,
            hitUids: [],
            splashRadius: 65,
            isAbility: true,
            life: 2.5,
          });
        }
        break;
      }
      case 'team_roar': {
        const radius = ab.radius ?? 220;
        caster.shield += power;
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 10,
          maxRadius: radius,
          color: '#ff9500',
          alpha: 0.9,
          lineWidth: 3,
        });
        for (const ally of this.state.combatUnits) {
          if (!ally.alive || ally.owner !== caster.owner) continue;
          if (Math.hypot(ally.x - caster.x, ally.y - caster.y) <= radius) {
            ally.boostTimer = 4.5;
            ally.boostAtkSpeed = Math.max(ally.boostAtkSpeed, ab.secondary ?? 0.45);
            this.spawnParticles(ally.x, ally.y, '#ff9500', 8, 90);
          }
        }
        break;
      }
      case 'turbo_heal': {
        const healAmt = power;
        caster.hp = Math.min(caster.maxHp, caster.hp + healAmt);
        caster.boostTimer = 4;
        caster.boostAtkSpeed = 0.65;
        this.state.floatingTexts.push({
          x: caster.x,
          y: caster.y - 18,
          vy: -34,
          text: `+${healAmt}`,
          color: '#39ff9c',
          size: 14,
          life: 1.0,
          maxLife: 1.0,
        });
        const radius = ab.radius ?? 150;
        const dmg = Math.round((ab.secondary ?? 240) * caster.abilityPower * overtimeMult);
        this.state.shockwaves.push({
          x: caster.x,
          y: caster.y,
          radius: 10,
          maxRadius: radius,
          color: '#80ff2b',
          alpha: 1,
          lineWidth: 4,
        });
        for (const foe of this.state.combatUnits) {
          if (!foe.alive || foe.owner === caster.owner) continue;
          if (Math.hypot(foe.x - caster.x, foe.y - caster.y) <= radius) {
            this.applyDamage(caster, foe, dmg, true);
          }
        }
        break;
      }
    }
  }

  private updateProjectiles(dt: number): void {
    for (let i = this.state.projectiles.length - 1; i >= 0; i--) {
      const p = this.state.projectiles[i];
      p.life -= dt;
      if (p.life <= 0) {
        this.state.projectiles.splice(i, 1);
        continue;
      }

      // Homing steering if targetUid is set and non-piercing
      if (p.targetUid && !p.piercing) {
        const tgt = this.state.combatUnits.find((u) => u.uid === p.targetUid && u.alive);
        if (tgt) {
          const angle = Math.atan2(tgt.y - p.y, tgt.x - p.x);
          p.vx = Math.cos(angle) * p.speed;
          p.vy = Math.sin(angle) * p.speed;
        }
      }

      p.x += p.vx * dt;
      p.y += p.vy * dt;

      // Trail particle
      if (Math.random() < 0.55) {
        this.state.particles.push({
          x: p.x,
          y: p.y,
          vx: (Math.random() - 0.5) * 20,
          vy: (Math.random() - 0.5) * 20,
          size: p.radius * 0.55,
          color: p.color,
          alpha: 0.7,
          life: 0.22,
          maxLife: 0.22,
        });
      }

      const source = this.state.combatUnits.find((u) => u.uid === p.sourceUid) ?? null;

      let remove = false;
      for (const foe of this.state.combatUnits) {
        if (!foe.alive || foe.owner === p.owner) continue;
        if (p.hitUids.includes(foe.uid)) continue;
        if (Math.hypot(foe.x - p.x, foe.y - p.y) <= 22 + p.radius) {
          p.hitUids.push(foe.uid);
          this.applyDamage(source, foe, p.damage, p.isAbility);
          this.spawnParticles(p.x, p.y, p.color, p.isAbility ? 14 : 7, 110);
          if (p.splashRadius > 0 && source) {
            this.applySplashDamage(
              source,
              foe,
              Math.round(p.damage * (p.isAbility ? 0.5 : source.splashRatio)),
              p.splashRadius,
            );
          }
          sound.hit(p.isAbility);
          if (!p.piercing) {
            remove = true;
            break;
          }
        }
      }

      if (remove) {
        this.state.projectiles.splice(i, 1);
      }
    }
  }

  private applySplashDamage(
    attacker: UnitInstance,
    primaryTarget: UnitInstance,
    splashDmg: number,
    radius: number,
  ): void {
    if (splashDmg <= 0) return;
    for (const foe of this.state.combatUnits) {
      if (!foe.alive || foe.owner === attacker.owner || foe.uid === primaryTarget.uid) continue;
      if (Math.hypot(foe.x - primaryTarget.x, foe.y - primaryTarget.y) <= radius) {
        this.applyDamage(attacker, foe, splashDmg, false);
      }
    }
  }

  private applyDamage(
    attacker: UnitInstance | null,
    target: UnitInstance,
    rawDamage: number,
    isAbility: boolean,
  ): void {
    if (!target.alive) return;

    // Dodge check (only basic attacks)
    if (!isAbility && target.dodgeChance > 0 && Math.random() < target.dodgeChance) {
      this.state.floatingTexts.push({
        x: target.x,
        y: target.y - 18,
        vy: -32,
        text: 'DRIFT!',
        color: '#ff3b7f',
        size: 12,
        life: 0.75,
        maxLife: 0.75,
      });
      return;
    }

    // Armor mitigation formula (TFT style: 100 / (100 + armor))
    const armorFactor = 100 / (100 + Math.max(0, target.armor));
    const finalDmg = Math.max(8, Math.round(rawDamage * (isAbility ? 0.5 + 0.5 * armorFactor : armorFactor)));

    let remaining = finalDmg;
    if (target.shield > 0) {
      const absorbed = Math.min(target.shield, remaining);
      target.shield -= absorbed;
      remaining -= absorbed;
    }

    target.hp = Math.max(0, target.hp - remaining);
    target.hitFlash = 1;
    target.mana = Math.min(target.maxMana, target.mana + 6);
    if (attacker) attacker.damageDealt += finalDmg;

    this.state.floatingTexts.push({
      x: target.x + (Math.random() - 0.5) * 14,
      y: target.y - 16,
      vy: -36,
      text: `${finalDmg}`,
      color: isAbility ? '#ffd633' : '#ffffff',
      size: isAbility ? 15 : 12,
      life: 0.7,
      maxLife: 0.7,
    });

    if (target.hp <= 0) {
      target.alive = false;
      this.spawnParticles(target.x, target.y, '#ff5226', 24, 175);
      this.spawnParticles(target.x, target.y, '#ffd633', 12, 120);
      this.state.shockwaves.push({
        x: target.x,
        y: target.y,
        radius: 6,
        maxRadius: 56,
        color: '#ff5226',
        alpha: 0.95,
        lineWidth: 3,
      });
      sound.hit(true);
    }
  }

  private resolveCombat(playerWon: boolean): void {
    this.state.phase = 'round_end';
    this.state.phaseTimer = 2.6;

    if (playerWon) {
      this.state.winStreak += 1;
      this.state.loseStreak = 0;
      this.state.gold += 1; // +1 win gold
      sound.roundWin();

      if (this.state.round >= this.state.maxRounds) {
        this.state.phase = 'victory';
        this.state.lastRoundBanner = {
          text: 'CAMPEÃO DA ARENA!',
          subtext: `Você venceu todas as ${this.state.maxRounds} rodadas!`,
          color: '#ffd633',
          timer: 99,
        };
        this.onChange();
        return;
      }

      this.state.lastRoundBanner = {
        text: 'VITÓRIA NA RODADA!',
        subtext: `+1 ouro de vitória • Sequência: ${this.state.winStreak}`,
        color: '#39ff9c',
        timer: 2.5,
      };
    } else {
      this.state.loseStreak += 1;
      this.state.winStreak = 0;
      const survivingEnemies = this.state.combatUnits.filter(
        (u) => u.owner === 'enemy' && u.alive,
      ).length;
      const hpLoss = 4 + survivingEnemies * 3 + Math.floor(this.state.round / 2);
      this.state.playerHp = Math.max(0, this.state.playerHp - hpLoss);
      sound.roundLose();

      if (this.state.playerHp <= 0) {
        this.state.phase = 'defeat';
        this.state.lastRoundBanner = {
          text: 'DERROTA — MOTOR FUNDIDO',
          subtext: `Você chegou até a Rodada ${this.state.round} de ${this.state.maxRounds}`,
          color: '#ff4d4d',
          timer: 99,
        };
        this.onChange();
        return;
      }

      this.state.lastRoundBanner = {
        text: `DERROTA (-${hpLoss} HP)`,
        subtext: `${survivingEnemies} carro(s) inimigo(s) sobreviveram`,
        color: '#ff4d4d',
        timer: 2.5,
      };
    }

    this.onChange();
  }

  private advanceToNextPrep(): void {
    // Income: +5 base + interest (up to +5) + streak bonus
    const interest = Math.min(5, Math.floor(this.state.gold / 10));
    const streak = Math.max(this.state.winStreak, this.state.loseStreak);
    const streakGold = streak >= 5 ? 3 : streak >= 3 ? 2 : streak >= 2 ? 1 : 0;
    const totalIncome = 5 + interest + streakGold;

    this.state.gold += totalIncome;
    this.state.round += 1;
    this.addXp(2);

    if (!this.state.shopLocked) {
      this.rollShopOnState(this.state);
    }

    this.state.phase = 'prep';
    this.state.combatUnits = [];
    this.state.projectiles = [];
    this.state.enemyBoard = this.generateEnemyWave(this.state.round);
    this.syncUnitPositions();

    // Check if any bench merges can now merge with board units
    for (const bp of CAR_BLUEPRINTS) {
      this.tryAutoMerge(bp.id);
    }

    this.state.lastRoundBanner = {
      text: `RODADA ${this.state.round} / ${this.state.maxRounds}`,
      subtext: `+${totalIncome} ouro (+5 base, +${interest} juros${streakGold ? `, +${streakGold} sequência` : ''})`,
      color: '#00e5ff',
      timer: 2.6,
    };

    this.onChange();
  }

  // ================= VFX HELPERS =================

  private spawnParticles(x: number, y: number, color: string, count: number, speed: number): void {
    for (let i = 0; i < count; i++) {
      const a = Math.random() * Math.PI * 2;
      const spd = speed * (0.3 + Math.random() * 0.7);
      const life = 0.25 + Math.random() * 0.35;
      this.state.particles.push({
        x,
        y,
        vx: Math.cos(a) * spd,
        vy: Math.sin(a) * spd,
        size: 2.2 + Math.random() * 3.5,
        color,
        alpha: 1,
        life,
        maxLife: life,
      });
    }
  }

  private updateVfx(dt: number): void {
    for (let i = this.state.particles.length - 1; i >= 0; i--) {
      const p = this.state.particles[i];
      p.life -= dt;
      if (p.life <= 0) {
        this.state.particles.splice(i, 1);
        continue;
      }
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.vx *= 0.94;
      p.vy *= 0.94;
      p.alpha = p.life / p.maxLife;
    }

    for (let i = this.state.shockwaves.length - 1; i >= 0; i--) {
      const sw = this.state.shockwaves[i];
      sw.radius += (sw.maxRadius - sw.radius) * Math.min(1, dt * 10) + 60 * dt;
      sw.alpha = Math.max(0, 1 - sw.radius / sw.maxRadius);
      if (sw.radius >= sw.maxRadius || sw.alpha <= 0.02) {
        this.state.shockwaves.splice(i, 1);
      }
    }

    for (let i = this.state.floatingTexts.length - 1; i >= 0; i--) {
      const ft = this.state.floatingTexts[i];
      ft.life -= dt;
      if (ft.life <= 0) {
        this.state.floatingTexts.splice(i, 1);
        continue;
      }
      ft.y += ft.vy * dt;
    }

    for (let i = this.state.tireTracks.length - 1; i >= 0; i--) {
      const t = this.state.tireTracks[i];
      t.alpha -= dt * 0.09;
      if (t.alpha <= 0.01) {
        this.state.tireTracks.splice(i, 1);
      }
    }
  }
}

function lerpAngle(a: number, b: number, t: number): number {
  let diff = ((b - a + Math.PI * 3) % (Math.PI * 2)) - Math.PI;
  return a + diff * t;
}
