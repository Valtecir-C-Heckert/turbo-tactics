export type TraitId =
  | 'jdm'
  | 'muscle'
  | 'cyber'
  | 'offroad'
  | 'tank'
  | 'sniper'
  | 'nitro'
  | 'wrecker';

export type CarChassis = 'coupe' | 'muscle' | 'truck' | 'f1' | 'buggy' | 'cyber';

export type AbilityType =
  | 'nitro_burst'
  | 'shield_slam'
  | 'emp_nova'
  | 'drift_spin'
  | 'rail_shot'
  | 'homing_missiles'
  | 'team_roar'
  | 'plasma_beam'
  | 'seismic_slam'
  | 'turbo_heal';

export interface AbilityDef {
  name: string;
  description: string;
  type: AbilityType;
  power: number;
  secondary?: number;
  radius?: number;
}

export interface CarBlueprint {
  id: string;
  name: string;
  cost: 1 | 2 | 3 | 4;
  chassis: CarChassis;
  primaryColor: string;
  accentColor: string;
  origin: TraitId;
  role: TraitId;
  hp: number;
  armor: number;
  atk: number;
  atkSpeed: number; // attacks per second
  range: number; // in hexes (1 = melee, 2-4 = ranged)
  maxMana: number;
  startMana: number;
  moveSpeed: number; // pixels per second
  ability: AbilityDef;
}

export interface TraitTier {
  count: number;
  summary: string;
}

export interface TraitDef {
  id: TraitId;
  name: string;
  category: 'origin' | 'role';
  color: string;
  icon: string;
  description: string;
  tiers: TraitTier[];
}

export type Owner = 'player' | 'enemy';

export interface UnitInstance {
  uid: string;
  blueprintId: string;
  star: 1 | 2 | 3;
  owner: Owner;
  // Grid position (col 0..6, row 0..5). If on bench, col/row are -1.
  col: number;
  row: number;
  benchIndex: number | null; // 0..7 if on bench, null if on board

  // Combat runtime properties
  x: number;
  y: number;
  angle: number;
  hp: number;
  maxHp: number;
  shield: number;
  mana: number;
  maxMana: number;
  atk: number;
  atkSpeed: number;
  armor: number;
  range: number;
  moveSpeed: number;
  abilityPower: number; // multiplier, e.g. 1.0
  dodgeChance: number;
  splashRatio: number;
  sniperBonus: number;
  manaRegen: number;

  alive: boolean;
  targetUid: string | null;
  attackCooldown: number;
  moveCooldown: number;
  stunTimer: number;
  boostTimer: number;
  boostAtkSpeed: number;
  hitFlash: number;
  castFlash: number;
  damageDealt: number;
}

export interface Projectile {
  id: string;
  owner: Owner;
  sourceUid: string;
  targetUid: string | null;
  x: number;
  y: number;
  vx: number;
  vy: number;
  speed: number;
  damage: number;
  color: string;
  radius: number;
  piercing: boolean;
  hitUids: string[];
  splashRadius: number;
  isAbility: boolean;
  life: number;
}

export interface Particle {
  x: number;
  y: number;
  vx: number;
  vy: number;
  size: number;
  color: string;
  alpha: number;
  life: number;
  maxLife: number;
}

export interface Shockwave {
  x: number;
  y: number;
  radius: number;
  maxRadius: number;
  color: string;
  alpha: number;
  lineWidth: number;
}

export interface FloatingText {
  x: number;
  y: number;
  vy: number;
  text: string;
  color: string;
  size: number;
  life: number;
  maxLife: number;
}

export interface TireTrack {
  x1: number;
  y1: number;
  x2: number;
  y2: number;
  alpha: number;
}

export interface ActiveSynergy {
  trait: TraitDef;
  count: number;
  activeTierIndex: number; // -1 if inactive, 0 for first tier, 1 for second tier
}

export type GamePhase = 'prep' | 'combat' | 'round_end' | 'victory' | 'defeat';

export interface GameState {
  stage: number;
  round: number;
  maxRounds: number;
  playerHp: number;
  maxPlayerHp: number;
  gold: number;
  level: number;
  xp: number;
  winStreak: number;
  loseStreak: number;
  shop: (string | null)[];
  shopLocked: boolean;
  phase: GamePhase;
  phaseTimer: number;
  combatTime: number;
  combatSpeed: 1 | 2;
  bench: (UnitInstance | null)[];
  playerBoard: UnitInstance[];
  enemyBoard: UnitInstance[];
  combatUnits: UnitInstance[];
  projectiles: Projectile[];
  particles: Particle[];
  shockwaves: Shockwave[];
  floatingTexts: FloatingText[];
  tireTracks: TireTrack[];
  selectedUnitUid: string | null;
  lastRoundBanner: { text: string; subtext: string; color: string; timer: number } | null;
}
