// Âm thanh tổng hợp: động cơ, gió, lốp, tiếng xi nhan.
export class Sound {
  constructor(truck) {
    this.truck = truck;
    this.on = false;
  }

  start() {
    const Context = window.AudioContext || window.webkitAudioContext;
    if (this.context || !Context) return;
    const c = (this.context = new Context());
    this.master = c.createGain();
    this.master.gain.value = 0;
    this.master.connect(c.destination);

    // Mỗi chu kỳ sóng gồm nhiều họa âm lệch nhau cho tiếng nổ không đều.
    const parts = this.truck ? [0, 0.9, 0.7, 1, 0.45, 0.5, 0.3, 0.2, 0.18] : [0, 0.35, 1, 0.25, 0.6, 0.15, 0.3, 0.1, 0.16];
    const wave = c.createPeriodicWave(new Float32Array(parts.length), Float32Array.from(parts));
    this.filter = c.createBiquadFilter();
    this.filter.type = 'lowpass';
    this.engine = c.createGain();
    this.filter.connect(this.engine).connect(this.master);
    this.tones = [1, 1.006, 0.5].map((ratio, i) => {
      const o = c.createOscillator(), g = c.createGain();
      o.setPeriodicWave(wave);
      g.gain.value = [0.5, 0.35, 0.4][i];
      o.connect(g).connect(this.filter);
      o.start();
      return [o, ratio];
    });

    const buffer = c.createBuffer(1, c.sampleRate * 3, c.sampleRate), data = buffer.getChannelData(0);
    for (let i = 0; i < data.length; i++) data[i] = Math.random() * 2 - 1;
    const hiss = (type, frequency) => {
      const s = c.createBufferSource(), f = c.createBiquadFilter(), g = c.createGain();
      s.buffer = buffer;
      s.loop = true;
      f.type = type;
      f.frequency.value = frequency;
      g.gain.value = 0;
      s.connect(f).connect(g).connect(this.master);
      s.start();
      return [f, g];
    };
    this.wind = hiss('bandpass', 700);
    this.tyre = hiss('lowpass', 220);
    this.squeal = hiss('bandpass', 1500);
    this.squeal[0].Q.value = 9;
  }

  enable(on) {
    this.on = on;
    if (on) {
      this.start();
      this.context?.resume();
    }
    this.master?.gain.setTargetAtTime(on ? 0.5 : 0, this.context.currentTime, 0.08);
    if (!on) this.context?.suspend?.call(this.context).catch(() => {});
  }

  update({ speed, rpm, throttle, slip, inside, blink }) {
    if (!this.on || !this.context) return;
    const now = this.context.currentTime, v = Math.abs(speed);
    const set = (p, value) => p.setTargetAtTime(value, now, 0.05);
    const base = (rpm / 60) * (this.truck ? 1.5 : 1);
    for (const [o, ratio] of this.tones) set(o.frequency, Math.max(12, base * ratio));
    set(this.filter.frequency, (inside ? 260 : 480) + throttle * 900 + rpm * 0.12);
    set(this.engine.gain, 0.22 + throttle * 0.3);
    set(this.wind[1].gain, Math.min(0.22, (v / 34) ** 2 * 0.22) * (inside ? 0.6 : 1));
    set(this.wind[0].frequency, 450 + v * 22);
    set(this.tyre[1].gain, Math.min(0.5, v * 0.022));
    set(this.squeal[1].gain, Math.max(0, slip - 0.75) * 0.5);
    if (blink !== this.blinking) {
      this.blinking = blink;
      if (blink !== undefined) this.tick(blink ? 1900 : 1400);
    }
  }

  tick(frequency) {
    const c = this.context, o = c.createOscillator(), g = c.createGain(), t = c.currentTime;
    o.type = 'square';
    o.frequency.value = frequency;
    g.gain.setValueAtTime(0.06, t);
    g.gain.exponentialRampToValueAtTime(0.0005, t + 0.03);
    o.connect(g).connect(this.master);
    o.start(t);
    o.stop(t + 0.04);
  }
}
