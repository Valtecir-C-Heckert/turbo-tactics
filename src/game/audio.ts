/**
 * Lightweight Web Audio synthesizer for arcade car & TFT UI feedback.
 * Zero external audio assets required.
 */
class SoundEngine {
  private ctx: AudioContext | null = null;
  public muted = false;

  private ensureContext(): AudioContext | null {
    if (this.muted) return null;
    if (!this.ctx) {
      const AudioCtx = window.AudioContext || (window as unknown as { webkitAudioContext: typeof AudioContext }).webkitAudioContext;
      if (!AudioCtx) return null;
      this.ctx = new AudioCtx();
    }
    if (this.ctx.state === 'suspended') {
      this.ctx.resume().catch(() => {});
    }
    return this.ctx;
  }

  private playTone(
    freq: number,
    endFreq: number,
    duration: number,
    type: OscillatorType = 'triangle',
    gainPeak = 0.09,
    delay = 0,
  ): void {
    const ctx = this.ensureContext();
    if (!ctx) return;
    const now = ctx.currentTime + delay;
    const osc = ctx.createOscillator();
    const gain = ctx.createGain();
    osc.type = type;
    osc.frequency.setValueAtTime(freq, now);
    osc.frequency.exponentialRampToValueAtTime(Math.max(20, endFreq), now + duration);

    gain.gain.setValueAtTime(0.001, now);
    gain.gain.linearRampToValueAtTime(gainPeak, now + 0.015);
    gain.gain.exponentialRampToValueAtTime(0.001, now + duration);

    osc.connect(gain);
    gain.connect(ctx.destination);
    osc.start(now);
    osc.stop(now + duration + 0.02);
  }

  public buy(): void {
    this.playTone(520, 780, 0.09, 'triangle', 0.08);
    this.playTone(780, 1040, 0.09, 'sine', 0.06, 0.05);
  }

  public sell(): void {
    this.playTone(680, 460, 0.1, 'triangle', 0.07);
    this.playTone(920, 1200, 0.08, 'sine', 0.05, 0.05);
  }

  public reroll(): void {
    this.playTone(300, 520, 0.07, 'sine', 0.05);
  }

  public place(): void {
    this.playTone(220, 320, 0.07, 'triangle', 0.07);
  }

  public starUp(star: number): void {
    // Engine rev + triumphant chime
    this.playTone(110, 260, 0.22, 'sawtooth', 0.05);
    const notes = star === 3 ? [523, 659, 784, 1046] : [440, 554, 659];
    notes.forEach((n, i) => {
      this.playTone(n, n * 1.02, 0.18, 'triangle', 0.09, i * 0.07);
    });
  }

  public combatStart(): void {
    this.playTone(180, 240, 0.16, 'sawtooth', 0.06);
    this.playTone(360, 540, 0.25, 'triangle', 0.08, 0.12);
  }

  public hit(heavy = false): void {
    if (heavy) {
      this.playTone(150, 55, 0.12, 'sawtooth', 0.05);
    } else {
      this.playTone(260, 120, 0.06, 'triangle', 0.03);
    }
  }

  public ability(): void {
    this.playTone(340, 880, 0.18, 'sawtooth', 0.05);
    this.playTone(680, 420, 0.16, 'sine', 0.05, 0.07);
  }

  public roundWin(): void {
    [523, 659, 784].forEach((n, i) => this.playTone(n, n, 0.18, 'triangle', 0.08, i * 0.09));
  }

  public roundLose(): void {
    [340, 280, 210].forEach((n, i) => this.playTone(n, n * 0.92, 0.22, 'sawtooth', 0.06, i * 0.1));
  }
}

export const sound = new SoundEngine();
