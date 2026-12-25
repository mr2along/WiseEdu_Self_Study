// Bộ dựng hình chân thật cho phần lái xe. Luật chơi và cách xe chạy vẫn do app
// tính; ở đây chỉ nhận trạng thái rồi vẽ.
//
// App gọi: Real.world(json), Real.state(json), Real.view('chase'|'top'|'driver'),
// Real.mirrors({left, center, right}), Real.sound(bool), Real.pause(bool). Trang báo lại qua RealHost:
// 'loaded', 'ready', 'shown', 'cabin ...' (chỗ vô lăng, màn hình giữa), 'stats khung/giây ms-CPU mức GPU', 'slow', 'error: ...'.
import * as THREE from 'three';
import { createSky, environment, HAZE, SUN } from './sky.js';
import { buildWorld } from './world.js';
import { bike, carCabin, lorry, sedan, tractor, tallTruckCabin, trailer, truckCabin, rearFrame, walker } from './vehicles.js';
import { trafficLight } from './props.js';
import { Sound } from './sound.js';
import { std } from './mesh.js';
import { canvas, texture } from './textures.js';

const tell = (message) => window.RealHost?.postMessage(message);
window.addEventListener('error', (e) => tell(`error: ${e.message}`));
window.addEventListener('unhandledrejection', (e) => tell(`error: ${e.reason}`));

const QUALITY = [
  { ratio: 0.7, shadow: 0, mirror: 3 },
  { ratio: 0.85, shadow: 1024, mirror: 2 },
  { ratio: 1.15, shadow: 1024, mirror: 1 },
  { ratio: 1.5, shadow: 2048, mirror: 1 },
  { ratio: 2, shadow: 2048, mirror: 1 },
];

const OWN = 0x1c4f9c;
const CARS = [0xf1f2f2, 0x9aa3aa, 0x1f2328, 0xa3201d, 0x1f4f8f];
const LORRIES = [0x2f6fb5, 0xd8dcdf, 0xc9a227, 0x2f8f5b];
const { clamp, lerp } = THREE.MathUtils;
const wrap = (a) => Math.atan2(Math.sin(a), Math.cos(a));
const blend = (a, b, t) => a + wrap(b - a) * t;
const UP = new THREE.Vector3(0, 0, 1);

class View {
  constructor() {
    this.renderer = new THREE.WebGLRenderer({ antialias: true, powerPreference: 'high-performance' });
    // Không dừng chờ kiểm tra từng shader, để trình điều khiển biên dịch song song.
    this.renderer.debug.checkShaderErrors = false;
    this.renderer.toneMapping = THREE.ACESFilmicToneMapping;
    this.renderer.toneMappingExposure = 1.02;
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    this.renderer.domElement.addEventListener('webglcontextlost', () => tell('error: mất ngữ cảnh WebGL'));
    document.body.append(this.renderer.domElement);
    this.scene = new THREE.Scene();
    this.scene.fog = new THREE.Fog(HAZE, 60, 1100);
    this.camera = new THREE.PerspectiveCamera(55, 1, 0.08, 2400);
    this.camera.up.copy(UP);
    this.sky = createSky();
    this.sky.rotation.x = Math.PI / 2;
    this.scene.add(this.sky);
    this.scene.environment = environment(this.renderer, this.sky);
    this.scene.environmentRotation.x = Math.PI / 2;
    this.scene.environmentIntensity = 0.7;
    this.sunDirection = new THREE.Vector3(SUN.x, -SUN.z, SUN.y);
    this.sun = new THREE.DirectionalLight(0xfff1d9, 4.1);
    this.sun.castShadow = true;
    this.sun.shadow.bias = -0.0004;
    this.sun.shadow.normalBias = 0.035;
    this.sun.shadow.radius = 2.2;
    this.scene.add(this.sun, this.sun.target);
    this.mode = 'chase';
    this.snaps = [];
    this.pool = new Map();
    this.motion = { pitch: 0, roll: 0, pitchV: 0, rollV: 0, speed: 0, accel: 0 };
    this.mirrorTurn = 0;
    this.clock = 0;
    this.level = 3;
    this.stats = { frames: 0, time: 0, work: 0, settle: 3 };
    this.applyQuality();
    window.addEventListener('resize', () => this.resize());
    this.resize();
  }

  applyQuality() {
    const q = QUALITY[this.level];
    this.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, q.ratio));
    this.sun.castShadow = q.shadow > 0;
    if (q.shadow && this.sun.shadow.mapSize.x !== q.shadow) {
      this.sun.shadow.mapSize.set(q.shadow, q.shadow);
      this.sun.shadow.map?.dispose();
      this.sun.shadow.map = null;
    }
    this.quality = q;
  }

  resize() {
    const w = Math.max(1, window.innerWidth), h = Math.max(1, window.innerHeight);
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    this.camera.updateProjectionMatrix();
    if (this.own) this.furnish();
  }

  world(world) {
    if (this.built) this.scene.remove(this.built.root);
    this.truck = world.mode === 'highway';
    this.built = buildWorld(world, this.level);
    this.scene.add(this.built.root);
    if (world.mode === 'highway') this.scene.fog.far = 1300;

    this.own = this.truck ? tractor() : sedan(OWN);
    this.scene.add(this.own.root);
    if (this.truck) {
      this.tow = trailer();
      this.scene.add(this.tow.root);
    }
    this.rear = rearFrame();
    this.rear.visible = false;
    this.own.root.add(this.rear);
    this.furnish();
    this.sound = new Sound(this.truck);
    this.sound.enable(!!this.wantSound && !this.paused);
    tell('ready');
  }

  /** Chọn khoang lái theo chiều máy, dựng lại khi người dùng xoay máy. */
  furnish() {
    const tall = window.innerHeight > window.innerWidth;
    if (this.cabin?.tall === tall) return;
    if (this.cabin) {
      this.own.root.remove(this.cabin.root);
      for (const m of this.cabin.mirrors) m.target.dispose();
      this.overlay = undefined;
    }
    const lamp = this.own.lamp;
    this.cabin = this.truck ? (tall ? tallTruckCabin(lamp) : truckCabin()) : carCabin(OWN, lamp, tall);
    this.cabin.tall = tall;
    this.own.root.add(this.cabin.root);
    for (const m of this.cabin.mirrors) {
      const width = m.aspect > 1 ? 448 : 288;
      m.target = new THREE.WebGLRenderTarget(width, Math.round(width / m.aspect), { type: THREE.HalfFloatType, generateMipmaps: false });
      m.camera = new THREE.PerspectiveCamera(m.fov, m.aspect, 0.3, 500);
      m.camera.up.copy(UP);
      m.mesh.material.map = m.target.texture;
    }
    this.dialClock = 1;
    this.mirrorTurn = 0;
    this.wheelAt = undefined;
  }

  state(state) {
    const now = performance.now() / 1000, last = this.snaps.at(-1);
    if (last && state.t < last.t) this.snaps.length = 0;
    // Chơi lại từ đầu thì bỏ các vị trí cũ.
    if (!this.snaps.length) this.offset = now - state.t;
    this.offset = Math.min(this.offset + 0.0004, now - state.t);
    this.snaps.push(state);
    if (this.snaps.length > 12) this.snaps.shift();
  }

  /** Nội suy giữa hai trạng thái gần nhất để hình mượt khi nhịp gửi không đều. */
  sample() {
    const t = performance.now() / 1000 - this.offset - 0.05, s = this.snaps;
    let b = s.length - 1;
    while (b > 1 && s[b - 1].t > t) b--;
    const next = s[b], prev = s[Math.max(0, b - 1)], span = next.t - prev.t;
    return { prev, next, k: span > 0 ? clamp((t - prev.t) / span, 0, 1.6) : 1 };
  }

  frame(dt) {
    if (!this.built || !this.snaps.length) return;
    const { prev, next, k } = this.sample();
    const a = prev.car, c = next.car;
    const x = lerp(a[0], c[0], k), y = lerp(a[1], c[1], k), z = lerp(a[2], c[2], k), heading = blend(a[3], c[3], k);
    const steer = lerp(a[4], c[4], k), speed = lerp(a[5], c[5], k), grade = lerp(a[6], c[6], k);
    this.clock += dt;
    const blinkOn = this.clock % 0.72 < 0.36;
    const own = this.own, driver = this.mode === 'driver';

    // Thân xe nhún theo gia tốc, nghiêng khi vào cua, rung theo tốc độ.
    const m = this.motion;
    if (dt > 0) {
      m.accel = lerp(m.accel, clamp((speed - m.speed) / dt, -9, 5), Math.min(1, dt * 9));
      m.speed = speed;
      const side = clamp((speed * speed * Math.tan(steer * 0.62)) / own.wheelbase, -8, 8);
      const stiff = this.truck ? 46 : 85, damp = this.truck ? 6 : 9.5, soft = this.truck ? 0.0085 : 0.0075;
      for (let left = Math.min(dt, 0.1); left > 0; left -= 1 / 120) {
        const h = Math.min(left, 1 / 120);
        m.pitchV += ((-m.accel * soft - m.pitch) * stiff - m.pitchV * damp) * h;
        m.rollV += ((-side * soft - m.roll) * stiff - m.rollV * damp) * h;
        m.pitch += m.pitchV * h;
        m.roll += m.rollV * h;
      }
    }
    const v = Math.abs(speed), t = this.clock;
    const rough = Math.min(1, v / 22);
    const shake = (Math.sin(t * 47) * 0.5 + Math.sin(t * 31.3) * 0.7 + Math.sin(t * 73.1) * 0.3) * rough * (this.truck ? 0.0045 : 0.0022);
    const idle = Math.sin(t * 95) * (this.truck ? 0.0012 : 0.0003);
    own.root.position.set(x, y, z);
    own.root.rotation.set(0, -Math.atan(grade), heading, 'ZYX');
    own.body.position.z = shake + idle;
    own.body.rotation.set(-m.roll, m.pitch, 0);
    this.cabin.root.position.copy(own.body.position);
    this.cabin.root.rotation.copy(own.body.rotation);
    this.roll(own, speed * dt, steer);
    this.light(own.lamp, c[8] > 0.05, c[11] && blinkOn, c[12] && blinkOn);
    if (this.tow) {
      const to = blend(prev.trailer, next.trailer, k);
      this.tow.root.position.set(x + Math.cos(heading) * 0.3, y + Math.sin(heading) * 0.3, z);
      this.tow.root.rotation.z = to;
      this.roll(this.tow, speed * dt, 0);
      this.light(this.tow.lamp, c[8] > 0.05, c[11] && blinkOn, c[12] && blinkOn);
    }
    this.cabin.root.visible = driver;
    (this.truck ? own.upper : own.body).visible = !driver;

    this.traffic(prev, next, k, dt, x, y);
    this.lamps(next.l);
    this.goal(next.goal, x, y);
    this.aim(x, y, z, heading, grade, speed, dt);

    // Nắng đi theo xe; làm tròn theo ô bóng để viền bóng không rung.
    const reach = driver || !this.truck ? 48 : 62, shade = this.sun.shadow.camera;
    if (shade.right !== reach) {
      shade.left = shade.bottom = -reach;
      shade.right = shade.top = reach;
      shade.near = 10;
      shade.far = 320;
      shade.updateProjectionMatrix();
    }
    const ahead = this.mode === 'top' ? 0 : reach * 0.62, unit = (reach * 2) / this.sun.shadow.mapSize.x * 8;
    const sx = Math.round((x + Math.cos(this.yaw) * ahead) / unit) * unit, sy = Math.round((y + Math.sin(this.yaw) * ahead) / unit) * unit;
    this.sun.target.position.set(sx, sy, 0);
    this.sun.position.copy(this.sunDirection).multiplyScalar(160).add(this.sun.target.position);

    this.sky.material.uniforms.time.value = this.clock;
    this.built.tick(this.clock);
    if (driver) {
      this.cabin.wheel.rotation.z = -steer * this.cabin.turns;
      if ((this.dialClock = (this.dialClock ?? 1) + dt) > 0.08) {
        this.dialClock = 0;
        this.cabin.dials.draw(speed, c[10], next.gear, c[11] && blinkOn, c[12] && blinkOn, c[8] > 0.05);
      }
      this.reflect();
    }
    this.sound.update({
      speed, rpm: c[10], throttle: c[7], inside: driver,
      slip: Math.abs(speed * speed * Math.tan(steer * 0.62)) / own.wheelbase / 8,
      blink: c[11] || c[12] ? blinkOn : undefined,
    });
    this.renderer.render(this.scene, this.camera);
    if (driver && !this.cabin.tall) this.insets();
    if (driver) this.reportWheel();
    if (!this.shown) {
      this.shown = true;
      tell('shown');
    }
  }

  roll(vehicle, distance, steer) {
    for (const w of vehicle.wheels) {
      w.spin.rotation.y += (distance / w.radius) * w.side;
      if (w.steers) w.pivot.rotation.z = -steer * 0.62;
    }
  }

  light(lamp, brake, left, right) {
    lamp.brake.emissiveIntensity = brake ? 1.7 : 0.15;
    lamp.left.emissiveIntensity = left ? 3.4 : 0.05;
    lamp.right.emissiveIntensity = right ? 3.4 : 0.05;
  }

  /** Lấy mô hình đã tạo cho một xe hoặc người, tạo mới nếu chưa có. */
  actor(key, create) {
    let a = this.pool.get(key);
    if (!a) {
      a = create();
      this.pool.set(key, a);
      this.scene.add(a.root);
    }
    a.seen = this.frameId;
    a.root.visible = true;
    return a;
  }

  traffic(prev, next, k, dt, x, y) {
    this.frameId = (this.frameId ?? 0) + 1;
    const before = new Map(prev.v.map((v) => [v[0], v]));
    for (const v of next.v) {
      const [id, kind, , , , style] = v, p = before.get(id) ?? v;
      const jumped = Math.abs(p[2] - v[2]) + Math.abs(p[3] - v[3]) > 12, q = jumped ? v : p;
      const vx = lerp(q[2], v[2], k), vy = lerp(q[3], v[3], k);
      if ((vx - x) ** 2 + (vy - y) ** 2 > 420 ** 2) continue;
      const a = this.actor(`v${id}.${kind}.${style}`, () => (kind === 0 ? bike(style) : kind === 1 ? sedan(CARS[style % CARS.length]) : lorry(LORRIES[style % LORRIES.length])));
      const heading = blend(q[4], v[4], k);
      const turn = dt > 0 && a.heading !== undefined ? wrap(heading - a.heading) / dt : 0;
      a.heading = heading;
      a.lean = lerp(a.lean ?? 0, clamp(turn * v[7] * 0.09, -0.5, 0.5), Math.min(1, dt * 5));
      // Gốc xe ở trục sau còn app gửi điểm giữa thân.
      const back = kind === 0 ? 0.6 : kind === 1 ? 1.25 : 1.5;
      a.root.position.set(vx - Math.cos(heading) * back, vy - Math.sin(heading) * back, 0);
      a.root.rotation.set(kind === 0 ? -a.lean : 0, 0, heading, 'ZYX');
      this.roll(a, v[7] * dt, clamp(-turn * 0.4, -1, 1));
      this.light(a.lamp, v[6] === 1, false, false);
    }
    next.w.forEach((w, i) => {
      const p = prev.w[i] ?? w, a = this.actor(`w${i}`, () => walker(i));
      a.root.position.set(lerp(p[0], w[0], k), lerp(p[1], w[1], k), 0);
      const move = Math.atan2(w[1] - p[1], w[0] - p[0]);
      if (Math.hypot(w[1] - p[1], w[0] - p[0]) > 0.001) a.root.rotation.z = move;
      a.swing(w[3] ? Math.sin(this.clock * 7.5 + i) * 0.5 : 0);
    });
    for (const [key, a] of this.pool) {
      if (a.seen === this.frameId || key[0] === 'l') continue;
      a.root.visible = false;
      if (this.frameId - a.seen > 1800) {
        this.scene.remove(a.root);
        this.pool.delete(key);
      }
    }
  }

  lamps(list) {
    list.forEach(([x, y, h, lit], i) => {
      const a = this.actor(`l${i}`, () => {
        const root = trafficLight();
        root.position.set(x, y, 0);
        root.rotation.z = h;
        return { root };
      });
      if (a.lit !== lit) a.root.userData.light((a.lit = lit));
    });
  }

  goal(goal, x, y) {
    if (!goal) return;
    const key = goal.join();
    if (key !== this.goalKey) {
      this.goalKey = key;
      if (this.mark) this.scene.remove(this.mark);
      this.mark = goal[0] === 'flag' ? flag(goal[3]) : bay(goal[4], goal[5]);
      this.mark.position.set(goal[1], goal[2], 0);
      if (goal[0] === 'bay') this.mark.rotation.z = goal[3];
      this.scene.add(this.mark);
    }
    if (goal[0] === 'flag') this.mark.rotation.z = Math.atan2(y - goal[2], x - goal[1]);
    this.mark.userData.glow.opacity = 0.34 + Math.sin(this.clock * 4) * 0.12;
  }

  aim(x, y, z, heading, grade, speed, dt) {
    const camera = this.camera, w = window.innerWidth, h = window.innerHeight, tall = h > w;
    let fov = 55;
    this.follow = this.follow === undefined || dt === 0 ? heading : blend(this.follow, heading, Math.min(1, dt * (this.truck ? 2.4 : 4)));
    if (this.mode === 'driver') {
      const eye = new THREE.Vector3(...this.cabin.eye);
      this.own.root.updateMatrixWorld();
      const m = this.cabin.root.matrixWorld;
      camera.position.copy(eye).applyMatrix4(m);
      const target = eye.clone().add(new THREE.Vector3(1, this.cabin.glance, this.cabin.look)).applyMatrix4(m);
      camera.up.set(0, 0, 1).transformDirection(m);
      camera.lookAt(target);
      // Máy dọc: bề ngang quyết định tiêu cự, để hai gương luôn nằm trong hình.
      fov = tall ? THREE.MathUtils.radToDeg(2 * Math.atan(h / 2 / Math.min(w * 1.046, h * 0.5))) : 54 + Math.min(6, Math.abs(speed) * 0.2);
      this.yaw = heading;
    } else if (this.mode === 'top') {
      const mid = this.truck ? -3 : 1.6, height = this.truck ? 34 : 17;
      const cx = x + Math.cos(heading) * mid, cy = y + Math.sin(heading) * mid;
      camera.up.set(Math.cos(heading), Math.sin(heading), 0);
      camera.position.set(cx, cy, z + height);
      camera.lookAt(cx, cy, z);
      fov = tall ? 74 : 55;
      this.yaw = heading;
    } else {
      const far = this.truck ? 17.5 : 5.6, high = this.truck ? 6.2 : 2.35, mid = this.truck ? -2 : 1.2;
      const yaw = this.follow, cx = x + Math.cos(heading) * mid, cy = y + Math.sin(heading) * mid;
      const lag = clamp(this.motion.accel * 0.09, -0.6, 0.5);
      camera.up.copy(UP);
      camera.position.set(cx - Math.cos(yaw) * (far + lag), cy - Math.sin(yaw) * (far + lag), z + high - grade * far * 0.6);
      camera.lookAt(cx + Math.cos(yaw) * 7, cy + Math.sin(yaw) * 7, z + (this.truck ? 1.6 : 0.75) + grade * 7);
      fov = (tall ? 78 : 50) + Math.min(9, Math.abs(speed) * 0.3);
      this.yaw = yaw;
    }
    // Máy dọc có nút lái ở dưới, nên tâm hình dời lên trên.
    const shift = tall ? h * 0.1 : 0;
    if (Math.abs(camera.fov - fov) > 0.02 || this.shift !== shift || camera.view?.fullHeight !== h || camera.view?.fullWidth !== w) {
      this.shift = shift;
      camera.fov = fov;
      camera.setViewOffset(w, h, 0, shift, w, h);
    }
  }

  /** Báo cho app chỗ vô lăng và màn hình giữa nằm trên màn hình để đặt vùng chạm và bản đồ đúng lên đó. */
  reportWheel() {
    const w = window.innerWidth, h = window.innerHeight, tilt = this.cabin.tilt;
    if (!tilt || this.wheelAt === `${w}x${h}`) return;
    this.wheelAt = `${w}x${h}`;
    const at = (p) => p.applyMatrix4(tilt.matrixWorld).project(this.camera);
    const c = at(new THREE.Vector3()), e = at(new THREE.Vector3(this.cabin.radius, 0, 0));
    const px = (v) => [((v.x + 1) / 2) * w, ((1 - v.y) / 2) * h];
    const [x, y] = px(c), [ex, ey] = px(e);
    // Màn hình giữa táp lô là chỗ app đặt bản đồ.
    const [a, b] = this.cabin.screen.map((p) => px(new THREE.Vector3(...p).applyMatrix4(this.cabin.wheel.parent.parent.matrixWorld).project(this.camera)));
    tell(`cabin ${[x, y, Math.hypot(ex - x, ey - y), a[0], a[1], b[0], b[1]].map((v) => v.toFixed(1)).join(' ')}`);
  }

  /** Gương nằm ngoài khung nhìn thì hiện thu nhỏ ở mép màn hình. */
  insets() {
    if (!this.overlay) {
      this.overlay = new THREE.Scene();
      this.flat = new THREE.OrthographicCamera(0, 1, 1, 0, -1, 1);
      this.insetFrames = this.cabin.mirrors.map((m) => {
        const frame = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.MeshBasicMaterial({ color: 0x101214 }));
        const face = new THREE.Mesh(m.mesh.geometry.clone().deleteAttribute('position'), m.mesh.material);
        face.geometry.setAttribute('position', new THREE.PlaneGeometry(1, 1).attributes.position);
        face.position.z = 0.1;
        this.overlay.add(frame, face);
        return [frame, face];
      });
    }
    const w = window.innerWidth, h = window.innerHeight, spot = new THREE.Vector3();
    let any = false;
    this.cabin.mirrors.forEach((m, i) => {
      const [frame, face] = this.insetFrames[i];
      const side = Math.sign(m.at[1]);
      m.mesh.getWorldPosition(spot).project(this.camera);
      const hidden = side !== 0 && (Math.abs(spot.x) > 0.92 || spot.z > 1);
      frame.visible = face.visible = hidden;
      if (!hidden) return;
      any = true;
      const height = m.aspect < 1 ? Math.min(h * 0.3, 170) : Math.min(h * 0.15, 76), width = height * m.aspect, pad = 8;
      const x = side > 0 ? pad + width / 2 : w - pad - width / 2, y = h * (m.aspect < 1 ? 0.4 : 0.42);
      face.position.set(x / w, y / h, 0.1);
      face.scale.set(width / w, height / h, 1);
      frame.position.set(x / w, y / h, 0);
      frame.scale.set((width + 6) / w, (height + 6) / h, 1);
    });
    if (!any) return;
    this.renderer.autoClear = false;
    this.renderer.clearDepth();
    this.renderer.render(this.overlay, this.flat);
    this.renderer.autoClear = true;
  }

  /** Mỗi khung hình chỉ vẽ lại một gương. */
  reflect() {
    // Mức thấp thì gương làm mới thưa hơn, nhưng không gương nào bị tối đen.
    const list = this.cabin.mirrors;
    if (this.mirrorTurn >= list.length && this.frameId % this.quality.mirror) return;
    const m = list[this.mirrorTurn++ % list.length], matrix = this.own.root.matrixWorld;
    m.camera.position.set(...m.at).applyMatrix4(matrix);
    const [turn, tip] = this.angles?.[m.name] ?? [0, 0], yaw = m.yaw + turn, pitch = (m.pitch ?? -0.03) + tip;
    m.camera.lookAt(new THREE.Vector3(m.at[0] - Math.cos(yaw), m.at[1] - Math.sin(yaw), m.at[2] + Math.tan(pitch)).applyMatrix4(matrix));
    const own = this.own;
    this.cabin.root.visible = false;
    // Gương giữa nhìn qua kính sau, hai gương ngoài thấy hông xe.
    own.body.visible = own.upper.visible = !m.frame;
    this.rear.visible = !!m.frame;
    for (const w of own.wheels) w.pivot.visible = !m.frame;
    const shadows = this.renderer.shadowMap.autoUpdate;
    this.renderer.shadowMap.autoUpdate = false;
    this.renderer.setRenderTarget(m.target);
    this.renderer.render(this.scene, m.camera);
    this.renderer.setRenderTarget(null);
    this.renderer.shadowMap.autoUpdate = shadows;
    this.rear.visible = false;
    own.body.visible = own.upper.visible = true;
    for (const w of own.wheels) w.pivot.visible = true;
    (this.truck ? own.upper : own.body).visible = false;
    this.cabin.root.visible = true;
  }

  /**
   * Đo tốc độ khung hình, hạ hoặc nâng chất lượng cho hợp máy, và báo số đo cho
   * app. Chỉ kêu chậm khi mức thấp nhất vẫn không lái nổi.
   */
  adapt(gap) {
    const s = this.stats;
    if (s.settle > 0) { s.settle -= Math.min(gap, 0.5); return; }
    // Một lần khựng dài (mở bảng khác, biên dịch shader) không phản ánh sức máy.
    if (gap > 0.6 && !s.crawl) { s.crawl = true; return; }
    s.crawl = false;
    s.frames++;
    s.time += gap;
    if (s.time < 2) return;
    const ms = (s.time / s.frames) * 1000, work = s.work / s.frames;
    s.frames = s.time = s.work = 0;
    tell(`stats ${Math.round(1000 / ms)} ${Math.round(work)} ${this.level} ${this.gpu()}`);
    if (ms > 27) {
      if (this.level > 0) {
        this.level = ms > 60 ? Math.max(0, this.level - 2) : this.level - 1;
        this.ceiling = this.level;
        this.applyQuality();
        this.resize();
        s.settle = 1;
      } else if (ms > 80 && (s.bad = (s.bad ?? 0) + 1) >= 2 && !this.reported) {
        this.reported = true;
        tell('slow');
      }
    } else {
      s.bad = 0;
      if (ms < 17.5 && this.level < (this.ceiling ?? 4)) {
        this.level++;
        this.applyQuality();
        this.resize();
        s.settle = 1;
      }
    }
  }

  gpu() {
    if (!this.gpuName) {
      const gl = this.renderer.getContext(), info = gl.getExtension('WEBGL_debug_renderer_info');
      this.gpuName = String(gl.getParameter(info ? info.UNMASKED_RENDERER_WEBGL : gl.RENDERER));
    }
    return this.gpuName;
  }
}

function glowMaterial(color) {
  return new THREE.MeshBasicMaterial({ color, transparent: true, opacity: 0.4, side: THREE.DoubleSide, depthWrite: false, fog: false });
}

function flag(label) {
  const root = new THREE.Group(), glow = glowMaterial(0x35d07f);
  const beam = new THREE.Mesh(new THREE.CylinderGeometry(1.6, 1.6, 9, 32, 1, true).rotateX(Math.PI / 2).translate(0, 0, 4.5), glow);
  const [c, g] = canvas(128);
  g.fillStyle = '#0c9a57';
  g.beginPath();
  g.arc(64, 64, 62, 0, 7);
  g.fill();
  g.fillStyle = '#fff';
  g.font = '700 74px Roboto, Arial, sans-serif';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.fillText(label, 64, 69);
  const face = new THREE.Mesh(new THREE.CircleGeometry(1, 32), new THREE.MeshBasicMaterial({ map: texture(c, { repeat: false }), side: THREE.DoubleSide }));
  face.geometry.rotateZ(Math.PI / 2).rotateY(Math.PI / 2);
  face.position.z = 4.2;
  const pole = new THREE.Mesh(new THREE.CylinderGeometry(0.05, 0.05, 3.3, 10).rotateX(Math.PI / 2).translate(0, 0, 1.65), std(0xe8ecee, 0.4));
  root.add(beam, face, pole);
  root.userData.glow = glow;
  return root;
}

function bay(length, width) {
  const root = new THREE.Group(), glow = glowMaterial(0x35d07f);
  const add = (w, h, x, y) => root.add(new THREE.Mesh(new THREE.PlaneGeometry(w, h).translate(x, y, 0.03), glow));
  add(length, 0.25, 0, width / 2);
  add(length, 0.25, 0, -width / 2);
  add(0.25, width, length / 2, 0);
  add(0.25, width, -length / 2, 0);
  root.userData.glow = glow;
  return root;
}

const view = new View();
let last = 0, started = false;
function loop(now) {
  requestAnimationFrame(loop);
  const gap = (now - last) / 1000, dt = Math.min(0.1, gap);
  last = now;
  // Khung đầu tiên luôn vẽ, để tạm dừng lúc đang dựng cảnh không bị coi là hỏng.
  if (document.hidden || (view.paused && view.shown)) return;
  if (!started && view.own) { started = true; tell(`drawing ${view.gpu()}`); }
  // Đổi cỡ khung sẽ xóa hình, nên phải làm trước khi vẽ.
  if (view.shown) view.adapt(gap);
  const start = performance.now();
  view.frame(dt);
  view.stats.work += performance.now() - start;
}

window.Real = {
  scene: view,
  world: (data) => view.world(data),
  state: (data) => view.state(data),
  view: (mode) => { view.mode = mode; },
  // Góc xoay từng gương, tính bằng radian: { left: [sang phải, lên], ... }.
  mirrors: (angles) => { view.angles = angles; },
  sound: (on) => { view.wantSound = on; view.sound?.enable(on && !view.paused); },
  pause: (on) => { view.paused = on; view.stats.settle = 1; view.sound?.enable(!!view.wantSound && !on); },
};
if (!window.realManual) requestAnimationFrame(loop);
tell('loaded');
