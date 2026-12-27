// Xe của người lái, khoang lái, xe cộ và người đi bộ.
// Mọi xe có gốc ở trục sau, trục x hướng tới, y sang trái, z lên trên.
import * as THREE from 'three';
import { Batch, quad, std } from './mesh.js';
import { canvas, texture } from './textures.js';
import { corrugated } from './props.js';

const paint = (color) => new THREE.MeshPhysicalMaterial({ color, roughness: 0.38, metalness: 0.35, clearcoat: 1, clearcoatRoughness: 0.06 });
const glass = std(0x0c1216, 0.06, 0.4, { envMapIntensity: 1.3 });
const trim = std(0xffffff, 0.7, 0, { vertexColors: true });
const rubber = std(0x17181a, 0.92);
const alloy = std(0xb9bfc4, 0.28, 0.9);
const chrome = std(0xe4e8ea, 0.12, 1);
const headlamp = new THREE.MeshStandardMaterial({ color: 0xdfe7ec, roughness: 0.1, emissive: 0xfff4dd, emissiveIntensity: 0.55 });

/** Nối các mặt cắt (mỗi mặt cắt là một dãy điểm) thành một vỏ trơn. */
function loft(sections) {
  const rows = sections.length, cols = sections[0].length, index = [];
  for (let i = 0; i < rows - 1; i++) for (let j = 0; j < cols - 1; j++) {
    const a = i * cols + j, b = a + cols;
    index.push(a, a + 1, b, a + 1, b + 1, b);
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(sections.flat(2), 3));
  g.setIndex(index);
  g.computeVertexNormals();
  return g;
}

const lerp = THREE.MathUtils.lerp;
const curve = (points) => (x) => {
  if (x <= points[0][0]) return points[0][1];
  for (let i = 1; i < points.length; i++) {
    const [x1, y1] = points[i], [x0, y0] = points[i - 1];
    if (x <= x1) { const t = (x - x0) / (x1 - x0); return lerp(y0, y1, t * t * (3 - 2 * t)); }
  }
  return points.at(-1)[1];
};

const TYRE = 0.325;
const hood = curve([[-0.95, 0.80], [-0.82, 0.95], [-0.45, 0.99], [2.0, 0.95], [2.3, 0.93], [3.1, 0.80], [3.36, 0.68], [3.45, 0.5]]);
const half = curve([[-0.95, 0.70], [-0.7, 0.81], [0, 0.85], [2.6, 0.85], [3.15, 0.79], [3.45, 0.60]]);

function sedanShell(from = -0.95) {
  const xs = [];
  for (let x = from; x < 3.4501; x += 0.05) xs.push(+x.toFixed(3));
  const rings = xs.map((x) => {
    let low = x > 3.3 || x < -0.85 ? 0.27 : 0.2;
    for (const w of [0, 2.6]) {
      const d = 0.385 ** 2 - (x - w) ** 2;
      if (d > 0) low = Math.max(low, TYRE + Math.sqrt(d));
    }
    const w = half(x), top = Math.max(hood(x), low + 0.03), side = Math.min(top - 0.02, 0.8);
    const mid = Math.max(low + 0.01, Math.min(0.55, side));
    const ring = [
      [w * 0.95, low], [w * 0.985, Math.max(low, lerp(low, mid, 0.5))], [w, mid], [w * 0.985, lerp(mid, side, 0.6)],
      [w * 0.955, side], [w * 0.88, lerp(side, top, 0.75)], [w * 0.7, top], [w * 0.35, top + 0.012], [0, top + 0.018],
    ];
    return [...ring.map(([y, z]) => [x, -y, z]), ...ring.slice(0, -1).reverse().map(([y, z]) => [x, y, z])];
  });
  // Bo tròn rồi khép kín đầu và đuôi xe.
  const close = (ring, step) => [[0.97, 0.4], [0.86, 0.8], [0.5, 1], [0, 1]].map(([k, d]) =>
    ring.map(([x, y, z]) => [x + step * d, y * (0.5 + k / 2) * (k ? 1 : 0), 0.52 + (z - 0.52) * k]));
  return loft([...(from < 0 ? close(rings[0], -0.05).reverse() : []), ...rings, ...close(rings.at(-1), 0.05)].reverse());
}

const shell = sedanShell(), bonnet = sedanShell(2.1);
const A = [2.12, 0.74, 0.945], B = [1.32, 0.585, 1.42], C = [0.15, 0.575, 1.425], D = [-0.52, 0.70, 0.985];
const flip = ([x, y, z]) => [x, -y, z];

function strip(a, b, radius) {
  const p = new THREE.Vector3(...a), q = new THREE.Vector3(...b), d = q.clone().sub(p);
  return new THREE.CylinderGeometry(radius, radius, d.length(), 8)
    .applyQuaternion(new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), d.normalize()))
    .translate(...p.add(q).multiplyScalar(0.5).toArray());
}

function plateMaterial(text) {
  const [c, g] = canvas(256, 64);
  g.fillStyle = '#f7f7f4';
  g.fillRect(0, 0, 256, 64);
  g.strokeStyle = g.fillStyle = '#15181b';
  g.lineWidth = 4;
  g.strokeRect(4, 4, 248, 56);
  g.font = '700 40px Roboto, Arial, sans-serif';
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  g.fillText(text, 128, 35);
  return new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), roughness: 0.4 });
}
const plate = plateMaterial('51K-600.11');

/** Đèn phanh và xi nhan riêng cho từng xe. */
function lamps() {
  const make = (color, emissive) => new THREE.MeshStandardMaterial({ color, emissive, emissiveIntensity: 0.1, roughness: 0.2 });
  return { brake: make(0xa80d0d, 0xff0600), left: make(0xc77a1c, 0xff8a10), right: make(0xc77a1c, 0xff8a10) };
}

const wheelCache = new Map();
/** Bánh xe quay quanh trục y, mâm hướng ra phía y dương. */
function wheel(radius, width, rim = 5) {
  const key = `${radius},${width}`;
  if (!wheelCache.has(key)) {
    const r = radius, w = width / 2, b = new Batch();
    const profile = [[r * 0.66, -w], [r * 0.93, -w], [r, -w * 0.7], [r, w * 0.7], [r * 0.93, w], [r * 0.66, w * 0.94]].map((p) => new THREE.Vector2(...p));
    b.add(rubber, new THREE.LatheGeometry(profile, 30));
    b.add(alloy, new THREE.LatheGeometry([[r * 0.67, w * 0.96], [r * 0.6, w * 0.9], [r * 0.58, w * 0.2], [r * 0.58, -w]].map((p) => new THREE.Vector2(...p)), 30));
    b.axle(trim, 0, -w * 0.2, 0, r * 0.6, 0.02, 24, { color: 0x24272a });
    b.axle(alloy, 0, w * 0.7, 0, r * 0.15, 0.05, 14);
    for (let i = 0; i < rim; i++) {
      const spoke = new THREE.BoxGeometry(r * 0.17, w * 0.35, r * 0.5).translate(0, w * 0.62, r * 0.36);
      b.add(alloy, spoke, { turn: [0, (i / rim) * Math.PI * 2, 0] });
    }
    wheelCache.set(key, b.build());
  }
  return wheelCache.get(key).clone();
}

/** Gắn bánh, trả về danh sách để quay và đánh lái. */
function mountWheels(group, places, radius, width, rim) {
  return places.map(([x, y, steers]) => {
    const pivot = new THREE.Group(), spin = wheel(radius, width, rim);
    pivot.position.set(x, y, radius);
    const holder = new THREE.Group();
    if (y < 0) holder.rotation.z = Math.PI;
    holder.add(spin);
    pivot.add(holder);
    group.add(pivot);
    return { pivot, spin, steers, radius, side: y < 0 ? -1 : 1 };
  });
}

/** Xe con. `own` là xe của người lái nên cần xi nhan và mâm rõ. */
export function sedan(color) {
  const root = new THREE.Group(), body = new Batch(), lamp = lamps(), skin = paint(color);
  body.add(skin, shell);
  // Đầu và đuôi xe.
  body.box(trim, 3.4, -0.46, 0.3, 3.515, 0.46, 0.46, { round: 0.03, color: 0x16181a });
  for (let i = 0; i < 3; i++) body.box(chrome, 3.5, -0.42, 0.33 + i * 0.045, 3.522, 0.42, 0.338 + i * 0.045);
  body.box(trim, -1.015, -0.6, 0.24, -0.9, 0.6, 0.38, { round: 0.03, color: 0x1b1d1f });
  body.add(plate, quad([-1.006, 0.24, 0.5], [-1.006, -0.24, 0.5], [-1.006, -0.24, 0.61], [-1.006, 0.24, 0.61]));
  body.add(plate, quad([3.525, -0.24, 0.3], [3.525, 0.24, 0.3], [3.525, 0.24, 0.41], [3.525, -0.24, 0.41]));
  for (const s of [-1, 1]) {
    body.add(headlamp, new THREE.SphereGeometry(1, 16, 10).scale(0.13, 0.17, 0.065).rotateZ(-s * 0.5).translate(3.27, s * 0.56, 0.635));
    body.add(lamp.brake, new THREE.SphereGeometry(1, 16, 10).scale(0.06, 0.17, 0.06).rotateZ(s * 0.3).translate(-0.94, s * 0.53, 0.72));
    const blink = s > 0 ? lamp.left : lamp.right;
    body.add(blink, new THREE.SphereGeometry(1, 12, 8).scale(0.06, 0.05, 0.05).translate(-0.9, s * 0.69, 0.72));
    body.add(blink, new THREE.SphereGeometry(1, 12, 8).scale(0.07, 0.06, 0.035).translate(3.2, s * 0.7, 0.57));
    // Gương, tay nắm, viền cửa.
    body.add(skin, new THREE.SphereGeometry(1, 14, 10).scale(0.07, 0.12, 0.08).translate(1.78, s * 0.93, 0.99));
    body.box(chrome, 0.62, s * 0.843 - 0.012, 0.74, 0.8, s * 0.843 + 0.012, 0.765);
    body.box(trim, 0.92, s * 0.849 - 0.004, 0.3, 0.93, s * 0.849 + 0.004, 0.86, { color: 0x202326 });
    body.box(trim, 1.98, s * 0.848 - 0.004, 0.42, 1.99, s * 0.848 + 0.004, 0.86, { color: 0x202326 });
    body.box(trim, 0.45, s * 0.82 - 0.03, 0.2, 2.15, s * 0.82 + 0.03, 0.27, { color: 0x1c1e20 });
    for (const x of [0, 2.6]) body.add(trim, new THREE.CylinderGeometry(0.385, 0.385, 0.5, 24, 1, true, 0, Math.PI * 2).scale(-1, 1, 1).translate(x, s * 0.56, TYRE), { color: 0x0c0d0e });
  }
  body.box(trim, -0.8, -0.72, 0.2, 3.2, 0.72, 0.3, { color: 0x111213 });
  // Khoang kính: thụt vào để thấy viền sơn quanh cửa.
  const roof = new Batch();
  const P = flip;
  roof.add(glass, quad(P(A), A, B, P(B)));
  roof.add(glass, quad(D, P(D), P(C), C));
  for (const f of [(p) => p, P]) {
    const q = [f(D), f(A), f(B), f(C)];
    roof.add(glass, quad(...(f === P ? q : [q[1], q[0], q[3], q[2]])));
    roof.add(skin, strip(f(A), f(B), 0.028));
    roof.add(skin, strip(f(C), f(D), 0.045));
    roof.add(skin, strip(f(B), f(C), 0.03));
    roof.add(trim, strip(f([0.93, 0.8, 0.95]), f([0.8, 0.59, 1.42]), 0.03), { color: 0x131517 });
    roof.add(trim, strip(f([-0.48, 0.765, 0.955]), f([2.1, 0.80, 0.925]), 0.016), { color: 0x9aa0a4 });
  }
  roof.add(skin, loft([-1, -0.5, 0, 0.5, 1].map((t) => [[B[0] + 0.03, 1.405], [B[0] - 0.2, 1.445], [0.75, 1.462], [C[0] + 0.15, 1.45], [C[0] - 0.05, 1.41]].map(([x, z]) => [x, -t * 0.595, z - t * t * 0.022]))));
  const lower = body.build(), upper = roof.build();
  const shellGroup = new THREE.Group();
  shellGroup.add(lower, upper);
  root.add(shellGroup);
  const wheels = mountWheels(root, [[0, 0.73], [0, -0.73], [2.6, 0.73, true], [2.6, -0.73, true]], TYRE, 0.22, 5);
  return { root, body: shellGroup, upper, wheels, lamp, wheelbase: 2.6 };
}

/** Đầu xe tải cabin trên động cơ. */
export function tractor(color = 0xc8372d) {
  const root = new THREE.Group(), lamp = lamps(), skin = paint(color), b = new Batch(), dark = 0x1a1c1e;
  b.box(trim, -0.9, -0.42, 0.72, 4.6, 0.42, 0.98, { color: 0x2a2d30 });
  b.box(trim, -0.55, -0.55, 0.98, 1.0, 0.55, 1.1, { color: 0x34383b, round: 0.04 });
  const cab = new Batch();
  cab.box(skin, 3.05, -1.24, 1.0, 5.12, 1.24, 1.85, { round: 0.09 });
  cab.box(skin, 3.05, -1.24, 3.05, 5.02, 1.24, 3.5, { round: 0.12 });
  cab.box(skin, 3.05, -1.24, 1.7, 3.75, 1.24, 3.2, { round: 0.05 });
  cab.add(skin, loft([-1, -0.5, 0, 0.5, 1].map((t) => [[4.75, 3.42], [4.3, 3.85], [3.6, 4.05], [3.1, 4.05]].map(([x, z]) => [x, -t * 1.05, z - t * t * 0.08]))));
  cab.box(skin, 3.1, -1.02, 3.4, 4.0, 1.02, 3.95, { round: 0.1 });
  const F = 5.1, T = 4.93;
  cab.add(glass, quad([F, -1.14, 1.85], [F, 1.14, 1.85], [T, 1.1, 3.1], [T, -1.1, 3.1]));
  for (const s of [-1, 1]) {
    const y = s * 1.225, q = [[3.75, y, 1.9], [F - 0.06, y, 1.9], [T - 0.06, y, 3.1], [3.75, y, 3.1]];
    cab.add(glass, quad(...(s < 0 ? q : [q[1], q[0], q[3], q[2]])));
    cab.add(skin, strip([F - 0.02, s * 1.17, 1.8], [T - 0.02, s * 1.17, 3.15], 0.07));
    cab.box(trim, 3.72, y - 0.012, 1.1, 3.74, y + 0.02 * s + 0.012, 3.1, { color: dark });
    cab.box(chrome, 3.9, s * 1.25 - 0.015, 1.68, 4.1, s * 1.25 + 0.015, 1.72);
    // Gương lớn hai bên.
    cab.add(trim, strip([4.95, s * 1.22, 2.95], [5.05, s * 1.5, 2.9], 0.02), { color: dark });
    cab.box(trim, 4.98, s * 1.52 - 0.14, 2.1, 5.1, s * 1.52 + 0.14, 2.92, { round: 0.04, color: dark });
    cab.add(headlamp, new THREE.BoxGeometry(0.06, 0.42, 0.18).translate(5.21, s * 0.92, 0.78));
    const blink = s > 0 ? lamp.left : lamp.right;
    cab.box(blink, 5.18, s * 1.17 - 0.05, 0.7, 5.23, s * 1.17 + 0.05, 0.86);
    b.box(lamp.brake, -0.95, s * 0.72 - 0.16, 0.78, -0.9, s * 0.72 + 0.16, 0.9);
    b.box(blink, -0.95, s * 0.98 - 0.08, 0.78, -0.9, s * 0.98 + 0.08, 0.9);
    // Chắn bùn, bình dầu, bậc lên xuống.
    b.add(trim, new THREE.CylinderGeometry(0.62, 0.62, 0.62, 20, 1, false, 0, Math.PI).rotateY(-Math.PI / 2).translate(0, s * 0.93, 0.56), { color: dark });
    b.add(alloy, new THREE.CylinderGeometry(0.33, 0.33, 1.3, 20).rotateZ(Math.PI / 2).translate(1.75, s * 0.9, 0.72));
    b.box(trim, 3.1, s * 1.0 - 0.2, 0.42, 3.25, s * 1.0 + 0.2, 1.0, { color: dark });
  }
  cab.box(trim, 5.0, -1.22, 0.42, 5.2, 1.22, 1.02, { round: 0.06, color: 0x2b2e31 });
  for (let i = 0; i < 5; i++) cab.box(trim, 5.1, -0.95, 1.12 + i * 0.12, 5.14, 0.95, 1.19 + i * 0.12, { color: dark });
  cab.add(plate, quad([5.205, -0.28, 0.52], [5.205, 0.28, 0.52], [5.205, 0.28, 0.65], [5.205, -0.28, 0.65]));
  const body = new THREE.Group(), cabin = cab.build();
  body.add(b.build(), cabin);
  root.add(body);
  const wheels = mountWheels(root, [[0, 0.98], [0, -0.98], [3.8, 1.03, true], [3.8, -1.03, true]], 0.51, 0.34, 8);
  return { root, body, upper: cabin, wheels, lamp, wheelbase: 3.8 };
}

/** Rơ moóc thùng, gốc ở chốt kéo. */
export function trailer() {
  const root = new THREE.Group(), lamp = lamps(), b = new Batch(), side = corrugated(0xe9edf0);
  const [x1, x2, y, z1, z2] = [-10.4, 1.5, 1.25, 1.05, 3.95];
  b.add(side, quad([x1, -y, z1], [x2, -y, z1], [x2, -y, z2], [x1, -y, z2], 30, 1));
  b.add(side, quad([x2, y, z1], [x1, y, z1], [x1, y, z2], [x2, y, z2], 30, 1));
  b.add(side, quad([x2, -y, z1], [x2, y, z1], [x2, y, z2], [x2, -y, z2], 6, 1));
  b.add(side, quad([x1, y, z1], [x1, -y, z1], [x1, -y, z2], [x1, y, z2], 6, 1));
  b.box(trim, x1, -y, z2, x2, y, z2 + 0.04, { color: 0xdfe3e6 });
  for (const s of [-1, 1]) {
    for (const z of [z1, z2]) b.box(trim, x1, s * y - 0.03, z - 0.05, x2, s * y + 0.03, z + 0.05, { color: 0x1f5fa8 });
    b.box(trim, x1 - 0.02, s * 0.03 - 0.02, z1, x1, s * 0.03 + 0.02, z2, { color: 0x30363a });
    b.box(chrome, x1 - 0.06, s * 0.4 - 0.02, z1 + 0.05, x1 - 0.02, s * 0.4 + 0.02, z2 - 0.05);
    b.box(trim, x1 - 0.05, s * 0.9 - 0.32, 0.72, x1, s * 0.9 + 0.32, 0.98, { color: 0x202326 });
    b.box(lamp.brake, x1 - 0.08, s * 0.98 - 0.2, 0.78, x1 - 0.05, s * 0.98 + 0.02, 0.92);
    b.box(s > 0 ? lamp.left : lamp.right, x1 - 0.08, s * 1.13 - 0.07, 0.78, x1 - 0.05, s * 1.13 + 0.07, 0.92);
    b.box(trim, -1.6, s * 0.7 - 0.06, 0.25, -1.45, s * 0.7 + 0.06, 1.0, { color: 0x3a3f43 });
    b.box(trim, -6, s * 1.18 - 0.02, 0.5, -2.2, s * 1.18 + 0.02, 0.62, { color: 0xb9bfc4 });
  }
  b.box(trim, x1, -0.5, 0.82, x2, 0.5, 1.05, { color: 0x2a2d30 });
  root.add(b.build());
  const wheels = mountWheels(root, [-8.7, -7.4, -6.1].flatMap((x) => [[x, 0.98], [x, -0.98]]), 0.5, 0.34, 8);
  return { root, body: root, wheels, lamp };
}

/** Xe tải thùng của người khác. */
export function lorry(color) {
  const root = new THREE.Group(), lamp = lamps(), b = new Batch(), skin = paint(color);
  b.box(skin, 3.0, -1.05, 0.62, 4.9, 1.05, 1.6, { round: 0.1 });
  b.box(skin, 3.0, -1.05, 2.25, 4.55, 1.05, 2.5, { round: 0.1 });
  b.box(skin, 3.0, -1.05, 1.5, 3.3, 1.05, 2.4);
  b.add(glass, quad([4.86, -0.98, 1.55], [4.86, 0.98, 1.55], [4.5, 0.95, 2.3], [4.5, -0.95, 2.3]));
  b.add(glass, quad([3.3, -1.03, 1.55], [4.84, -1.03, 1.55], [4.5, -1.0, 2.3], [3.3, -1.0, 2.3]));
  b.add(glass, quad([4.84, 1.03, 1.55], [3.3, 1.03, 1.55], [3.3, 1.0, 2.3], [4.5, 1.0, 2.3]));
  b.box(trim, 4.8, -1.05, 0.4, 5.0, 1.05, 0.72, { round: 0.05, color: 0x2b2e31 });
  b.box(trim, -2.0, -0.4, 0.62, 3.2, 0.4, 0.85, { color: 0x26292b });
  b.box(trim, -2.0, -1.12, 0.92, 2.85, 1.12, 3.0, { color: 0xdde2e5 });
  for (const s of [-1, 1]) {
    b.box(headlamp, 4.88, s * 0.8 - 0.16, 0.78, 4.93, s * 0.8 + 0.16, 0.94);
    b.box(lamp.brake, -2.04, s * 0.85 - 0.16, 0.68, -2.0, s * 0.85 + 0.16, 0.82);
    b.box(trim, -1.95, s * 1.125 - 0.01, 0.92, 2.85, s * 1.125 + 0.01, 1.02, { color });
  }
  const body = b.build();
  root.add(body);
  const wheels = mountWheels(root, [[0, 0.88], [0, -0.88], [3.7, 0.88, true], [3.7, -0.88, true]], 0.44, 0.28, 6);
  return { root, body, wheels, lamp, wheelbase: 3.7 };
}

const SHIRTS = [0x2f6fb5, 0xc9504a, 0x3f8f63, 0xd8a13a, 0x6b5aa8, 0xe4e2dc];
const ball = (r, a = 14, b = 10) => new THREE.SphereGeometry(r, a, b);
const limb = (a, b, r) => strip(a, b, r);

/** Xe máy có người lái, gốc ở bánh sau. */
export function bike(style) {
  const root = new THREE.Group(), lamp = lamps(), b = new Batch();
  const shirt = SHIRTS[style % SHIRTS.length], main = [0xb3261e, 0x1f3f77, 0x202326, 0xe9ecee][style % 4], skin = 0xc99a74;
  const add = (g, color) => b.add(trim, g, { color });
  add(new THREE.CapsuleGeometry(0.13, 0.7, 4, 10).rotateZ(Math.PI / 2).translate(0.25, 0, 0.62), main);
  add(new THREE.BoxGeometry(0.75, 0.24, 0.09).translate(0.2, 0, 0.78), 0x17181a);
  add(limb([0.95, 0, 0.45], [0.88, 0, 0.98], 0.1), main);
  add(limb([1.24, 0, 0.3], [0.95, 0, 0.95], 0.035), 0x9aa0a4);
  add(limb([0.92, -0.33, 1.02], [0.92, 0.33, 1.02], 0.018), 0x202326);
  add(new THREE.BoxGeometry(0.16, 0.24, 0.16).translate(1.02, 0, 0.92), main);
  add(limb([0.05, -0.16, 0.36], [-0.2, -0.17, 0.48], 0.05), 0x7e8488);
  b.box(headlamp, 1.09, -0.07, 0.86, 1.12, 0.07, 0.96);
  b.box(lamp.brake, -0.33, -0.08, 0.66, -0.29, 0.08, 0.74);
  add(new THREE.CapsuleGeometry(0.17, 0.36, 4, 12).rotateX(Math.PI / 2).rotateY(0.12).translate(0.2, 0, 1.14), shirt);
  add(ball(0.12).translate(0.27, 0, 1.55), skin);
  add(ball(0.155).scale(1, 0.95, 0.9).translate(0.255, 0, 1.6), [0xf0f0ee, 0x1e2226, 0xc9504a][style % 3]);
  for (const s of [-1, 1]) {
    add(limb([0.24, s * 0.2, 1.32], [0.52, s * 0.3, 1.08], 0.05), shirt);
    add(limb([0.52, s * 0.3, 1.08], [0.88, s * 0.29, 1.04], 0.038), skin);
    add(limb([0.2, s * 0.12, 0.88], [0.62, s * 0.18, 0.76], 0.075), 0x2b3340);
    add(limb([0.62, s * 0.18, 0.76], [0.55, s * 0.17, 0.32], 0.055), 0x2b3340);
  }
  const body = b.build();
  root.add(body);
  const wheels = mountWheels(root, [[0, 0.001], [1.25, 0.001, true]], 0.29, 0.1, 5);
  return { root, body, wheels, lamp, wheelbase: 1.25 };
}

export function walker(index) {
  const root = new THREE.Group(), b = new Batch(), shirt = SHIRTS[index % SHIRTS.length], skin = 0xc99a74;
  const add = (batch, g, color) => batch.add(trim, g, { color });
  add(b, new THREE.CapsuleGeometry(0.16, 0.36, 4, 12).rotateX(Math.PI / 2).translate(0, 0, 1.15), shirt);
  add(b, ball(0.11).scale(1, 0.9, 1.15).translate(0.01, 0, 1.56), skin);
  add(b, ball(0.122).scale(1, 0.95, 0.9).translate(-0.02, 0, 1.61), 0x1c1a19);
  root.add(b.build());
  const parts = [-1, 1].flatMap((s) => [[s * 0.09, 0.92, 0.84, 0.07, 0x2b3340, s], [s * 0.22, 1.36, 0.58, 0.045, skin, -s]]).map(([y, z, l, r, color, phase]) => {
    const part = new Batch().add(trim, limb([0, 0, 0], [0, 0, -l], r), { color }).build();
    part.position.set(0, y, z);
    root.add(part);
    return [part, phase];
  });
  return { root, swing: (a) => { for (const [part, phase] of parts) part.rotation.y = a * phase; } };
}

// ---------- Khoang lái ----------

const soft = (color, rough = 0.85) => std(color, rough, 0, { envMapIntensity: 1.1 });

function steeringWheel(radius) {
  const b = new Batch(), leather = soft(0x17181a, 0.6), satin = std(0xaeb4b9, 0.35, 0.8), r = radius;
  b.add(leather, new THREE.TorusGeometry(r, r * 0.088, 16, 56));
  // Túi khí hình thang bo tròn, ba chấu có nẹp bạc và cụm nút.
  b.add(leather, new THREE.SphereGeometry(1, 28, 18).scale(r * 0.36, r * 0.3, r * 0.14).translate(0, -r * 0.03, r * 0.02));
  for (const side of [-1, 1]) {
    b.add(leather, new THREE.BoxGeometry(r * 0.72, r * 0.24, r * 0.1).translate(side * r * 0.62, r * 0.01, 0));
    b.add(satin, new THREE.BoxGeometry(r * 0.4, r * 0.035, r * 0.11).translate(side * r * 0.63, -r * 0.11, r * 0.004));
    b.add(soft(0x303438, 0.5), new THREE.BoxGeometry(r * 0.2, r * 0.13, r * 0.12).translate(side * r * 0.56, r * 0.03, r * 0.004));
  }
  b.add(leather, new THREE.BoxGeometry(r * 0.3, r * 0.7, r * 0.09).translate(0, -r * 0.6, 0));
  b.add(satin, new THREE.BoxGeometry(r * 0.12, r * 0.42, r * 0.1).translate(0, -r * 0.62, r * 0.004));
  b.add(satin, new THREE.TorusGeometry(r * 0.085, r * 0.014, 8, 28).scale(1.25, 1, 1).translate(0, 0, r * 0.155));
  const wheel = b.build({ receive: false });
  const tilt = new THREE.Group();
  tilt.add(wheel);
  return [tilt, wheel];
}

/** Đồng hồ vẽ lại bằng canvas. */
export function gauges(truck) {
  const [c, g] = canvas(512, 208), map = texture(c, { repeat: false });
  const maxSpeed = truck ? 120 : 200, maxRpm = truck ? 3 : 8;
  const dial = (x, y, r, value, max, step, label, big, size) => {
    const from = Math.PI * 0.78, span = Math.PI * 1.44, at = (v) => from + span * Math.min(1, v / max);
    g.lineWidth = r * 0.09;
    g.strokeStyle = '#20272c';
    g.beginPath(); g.arc(x, y, r, from, from + span); g.stroke();
    g.strokeStyle = '#45c3ff';
    g.beginPath(); g.arc(x, y, r, from, at(value)); g.stroke();
    g.strokeStyle = '#dfe6ea';
    g.fillStyle = '#dfe6ea';
    g.lineWidth = 2.5;
    g.font = `600 ${Math.round(r * 0.17)}px Roboto, Arial, sans-serif`;
    for (let v = 0; v <= max; v += step) {
      const c = Math.cos(at(v)), s = Math.sin(at(v));
      g.beginPath(); g.moveTo(x + c * r * 0.93, y + s * r * 0.93); g.lineTo(x + c * r * 0.82, y + s * r * 0.82); g.stroke();
      if (max <= 120 || (v / step) % 2 === 0) g.fillText(v, x + c * r * 0.68, y + s * r * 0.68);
    }
    g.strokeStyle = '#ff5a3c';
    g.lineWidth = r * 0.05;
    const c = Math.cos(at(value)), s = Math.sin(at(value));
    g.beginPath(); g.moveTo(x + c * r * 0.5, y + s * r * 0.5); g.lineTo(x + c * r * 0.95, y + s * r * 0.95); g.stroke();
    g.fillStyle = '#fff';
    g.font = `700 ${size}px Roboto, Arial, sans-serif`;
    g.fillText(big, x, y);
    g.fillStyle = '#8b979e';
    g.font = '500 13px Roboto, Arial, sans-serif';
    g.fillText(label, x, y + size * 0.78);
  };
  return {
    material: new THREE.MeshBasicMaterial({ map }),
    draw(speed, rpm, gear, left, right, brake) {
      g.fillStyle = '#07090b';
      g.fillRect(0, 0, 512, 208);
      g.textAlign = 'center';
      g.textBaseline = 'middle';
      const kmh = Math.abs(speed) * 3.6;
      dial(256, 106, 92, kmh, maxSpeed, 20, 'km/h', Math.round(kmh), 46);
      dial(84, 122, 70, rpm / 1000, maxRpm, 1, 'x1000 v/ph', (rpm / 1000).toFixed(1), 26);
      g.strokeStyle = '#20272c';
      g.lineWidth = 6;
      g.beginPath(); g.arc(428, 122, 70, 0, 7); g.stroke();
      g.fillStyle = '#fff';
      g.font = '700 66px Roboto, Arial, sans-serif';
      g.fillText(gear, 428, 118);
      g.fillStyle = '#8b979e';
      g.font = '500 14px Roboto, Arial, sans-serif';
      g.fillText('SỐ', 428, 162);
      if (brake) {
        g.fillStyle = '#ff4a3a';
        g.fillText('PHANH', 428, 76);
      }
      for (const [on, s] of [[left, -1], [right, 1]]) {
        g.fillStyle = on ? '#2be36b' : '#1a2420';
        g.beginPath(); g.moveTo(256 + s * 146, 26); g.lineTo(256 + s * 116, 8); g.lineTo(256 + s * 116, 44); g.fill();
      }
      map.needsUpdate = true;
    },
  };
}

/** Vòm che nắng trên cụm đồng hồ, có bề dày. */
function cowl(y, half, z, height, front, back) {
  const arc = (x, k) => Array.from({ length: 21 }, (_, i) => {
    const a = (i / 20) * Math.PI, c = Math.cos(a), s = Math.sin(a);
    return [x, y - Math.sign(c) * Math.abs(c) ** 0.45 * half * k, z + s ** 0.45 * height * k];
  });
  return loft([arc(front, 1), arc(lerp(front, back, 0.5), 1.02), arc(back, 1), arc(back - 0.004, 0.97), arc(back, 0.94), arc(front, 0.93)].reverse());
}

function mirrorPlane(width, height) {
  const geometry = new THREE.PlaneGeometry(width, height);
  const uv = geometry.attributes.uv;
  for (let i = 0; i < uv.count; i++) uv.setX(i, 1 - uv.getX(i));
  // Mặt phẳng quay về phía sau xe, cạnh trên hướng lên.
  geometry.applyMatrix4(new THREE.Matrix4().makeBasis(new THREE.Vector3(0, -1, 0), new THREE.Vector3(0, 0, 1), new THREE.Vector3(-1, 0, 0)));
  return new THREE.Mesh(geometry, new THREE.MeshBasicMaterial({ color: 0xdfe6ea }));
}

/** Gương ngoài kiểu xe con: vỏ sơn cùng màu thân, viền đen, xi nhan trên vỏ. */
function doorMirror(side, width, height, skin, blinker) {
  const face = mirrorPlane(width, height), b = new Batch(), w = width / 2, h = height / 2;
  b.box(soft(0x141618), 0.004, -w - 0.012, -h - 0.012, 0.05, w + 0.012, h + 0.012, { round: 0.02 });
  b.add(skin, new THREE.SphereGeometry(1, 24, 16).scale(0.085, w * 1.14, h * 1.18).translate(0.1, 0, 0));
  b.box(blinker, 0.03, side * (w + 0.014) - 0.008, -h * 0.1, 0.07, side * (w + 0.014) + 0.008, h * 0.35, { round: 0.006 });
  face.add(b.build({ shadow: false, receive: false }));
  return face;
}

/**
 * Hai kiểu khoang: `wide` đúng tỉ lệ xe thật cho máy ngang; `tall` cho máy dọc
 * thu hẹp bề ngang và nâng trần để kính lái, táp lô và cả hai gương cùng nằm
 * trong khung hình hẹp.
 */
const SHAPES = {
  wide: {
    base: [2.16, 0.79, 0.92], head: [1.34, 0.62, 1.4], eye: [0.72, 0.36, 1.19], look: -0.1, glance: -0.05,
    wheel: [1.4, 0.36, 0.775], radius: 0.185, cluster: [1.6, 0.36, 0.948], dial: [0.27, 0.105], cowl: [0.9, 0.115],
    screen: [1.54, -0.08, 0.93], center: [1.36, 0, 1.315], face: [0.25, 0.062], outer: [1.72, 0.95, 1.0], glass: [0.2, 0.125],
  },
  tall: {
    base: [1.9, 0.345, 0.95], head: [1.2, 0.3, 1.73], eye: [0.55, 0, 1.32], look: 0, glance: 0,
    wheel: [1.17, 0.084, 0.8], radius: 0.155, cluster: [1.5, 0.128, 0.885], dial: [0.39, 0.158], cowl: [0.83, 0.17],
    screen: [1.5, -0.225, 0.895], center: [1.3, -0.02, 1.62], face: [0.27, 0.075], outer: [1.52, 0.352, 1.2], glass: [0.24, 0.158],
  },
};

const TRIMS = {
  car: { upper: 0x2c2e31, lower: 0xb9aa90, ceiling: 0xcfc8ba, accent: 0xb4bac0 },
  truck: { upper: 0x3c4045, lower: 0x77746d, ceiling: 0xbdb6a8, accent: 0x7a5639 },
};

/** Màn hình giữa: đồng hồ và nhiệt độ, chỉ để trang trí. */
function headUnit() {
  const [c, g] = canvas(320, 190);
  const back = g.createLinearGradient(0, 0, 320, 190);
  back.addColorStop(0, '#12304a');
  back.addColorStop(1, '#0a121b');
  g.fillStyle = back;
  g.fillRect(0, 0, 320, 190);
  g.fillStyle = '#e9f2f8';
  g.textAlign = 'left';
  g.font = '700 34px Roboto, Arial, sans-serif';
  g.fillText('FM 91.0', 22, 56);
  g.font = '500 18px Roboto, Arial, sans-serif';
  g.fillStyle = '#9fb6c6';
  g.fillText('VOV Giao thông', 22, 84);
  ['#2f7fc1', '#2d9d78', '#c98a2b', '#8a5fc0'].forEach((color, i) => {
    g.fillStyle = color;
    g.beginPath();
    g.roundRect ? g.roundRect(22 + i * 72, 118, 58, 48, 10) : g.rect(22 + i * 72, 118, 58, 48);
    g.fill();
  });
  return new THREE.MeshBasicMaterial({ map: texture(c, { repeat: false }) });
}

/** Khoang lái nhìn từ ghế tài, gốc tọa độ như xe con. */
function interior(shapeName, trimName, color, lamp) {
  const S = SHAPES[shapeName], T = TRIMS[trimName], tall = shapeName === 'tall', truck = trimName === 'truck';
  const root = new THREE.Group(), b = new Batch();
  const upper = soft(T.upper, 0.8), lower = soft(T.lower, 0.85), light = soft(T.ceiling, 0.9), dark = soft(0x17191b), silver = std(T.accent, truck ? 0.4 : 0.32, truck ? 0 : 0.75);
  const glossy = std(0x0c0e10, 0.12, 0.2);
  const [bx, by, bz] = S.base, [hx, hy, hz] = S.head;
  const across = (material, points, half = 0.84) =>
    b.add(material, loft([-1, -0.5, 0, 0.5, 1].map((t) => points.map(([x, z]) => [x + t * t * -0.03, t * half, z - t * t * 0.012])).reverse()));

  // Táp lô ba tầng: mặt trên đen, nẹp bạc chạy ngang, phần dưới sáng màu.
  across(upper, [[bx + 0.04, bz], [1.9, 0.955], [1.7, 0.95], [1.61, 0.925], [1.58, 0.88], [1.6, 0.83]]);
  across(silver, [[1.6, 0.83], [1.575, 0.826], [1.575, 0.806], [1.6, 0.802]]);
  across(lower, [[1.6, 0.802], [1.59, 0.76], [1.63, 0.68], [1.72, 0.6]]);
  across(dark, [[1.72, 0.6], [1.78, 0.45], [1.8, 0.24]]);
  b.box(dark, -0.4, -0.84, 0.22, 2.0, 0.84, 0.26);

  // Cụm giữa: màn hình, hai cửa gió đứng, ba núm điều hòa, cần số.
  const [sx, sy, sz] = S.screen, wide = tall ? 0.115 : 0.105, high = tall ? 0.088 : 0.062;
  b.box(glossy, sx + 0.004, sy - wide - 0.012, sz - high - 0.012, sx + 0.06, sy + wide + 0.012, sz + high + 0.012, { round: 0.014 });
  root.add(new THREE.Mesh(quad([sx, sy + wide, sz - high], [sx, sy - wide, sz - high], [sx, sy - wide, sz + high], [sx, sy + wide, sz + high]), headUnit()));
  const vent = (y, z, w, h) => {
    b.box(silver, 1.555, y - w - 0.008, z - h - 0.008, 1.6, y + w + 0.008, z + h + 0.008, { round: 0.012 });
    b.box(dark, 1.55, y - w, z - h, 1.575, y + w, z + h, { round: 0.008 });
    for (let i = -2; i <= 2; i++) b.box(upper, 1.546, y - w * 0.9, z + (i * h) / 2.7 - 0.003, 1.556, y + w * 0.9, z + (i * h) / 2.7 + 0.003);
  };
  vent(sy - wide - 0.1, 0.885, 0.045, 0.034);
  vent(tall ? 0.4 : 0.68, 0.885, 0.05, 0.034);
  vent(-0.7, 0.885, 0.05, 0.034);
  b.box(glossy, 1.565, sy - 0.13, 0.665, 1.66, sy + 0.13, 0.785, { round: 0.012 });
  for (const d of [-0.085, 0, 0.085]) {
    b.add(silver, new THREE.CylinderGeometry(0.028, 0.031, 0.03, 24).rotateZ(Math.PI / 2).translate(1.555, sy + d, 0.725));
    b.add(dark, new THREE.CylinderGeometry(0.02, 0.022, 0.034, 20).rotateZ(Math.PI / 2).translate(1.552, sy + d, 0.725));
  }
  b.box(dark, 0.5, sy - 0.12, 0.3, 1.62, sy + 0.12, 0.56, { round: 0.04 });
  b.box(upper, 1.12, sy - 0.07, 0.555, 1.42, sy + 0.07, 0.57, { round: 0.006 });
  b.add(silver, new THREE.TorusGeometry(0.045, 0.005, 8, 28).translate(1.3, sy, 0.572));
  b.add(chrome, limb([1.3, sy, 0.56], [1.25, sy, 0.68], 0.011));
  b.add(dark, new THREE.SphereGeometry(1, 18, 12).scale(0.03, 0.028, 0.038).translate(1.245, sy, 0.7));

  // Cột A, viền kính, trần và tấm che nắng.
  for (const s of [-1, 1]) {
    const foot = [bx, s * by, bz], top = [hx, s * hy, hz];
    b.add(light, limb(foot, top, tall ? 0.017 : 0.034));
    b.add(light, limb(top, [-0.2, s * (tall ? 0.42 : hy), hz + 0.02], tall ? 0.018 : 0.035));
    // Bậu cửa sổ, ốp cửa, tay nắm.
    const sill = tall ? [0.75, s * 0.66, 0.93] : [0.2, s * 0.8, 0.95];
    b.add(dark, limb([bx - 0.02, s * by, bz - 0.005], sill, 0.02));
    if (!tall) {
      b.add(upper, new THREE.BoxGeometry(2.2, 0.09, 0.2).translate(0.85, s * 0.84, 0.83));
      b.add(lower, new THREE.BoxGeometry(2.2, 0.1, 0.4).translate(0.85, s * 0.85, 0.55));
      b.add(silver, limb([1.2, s * 0.785, 0.84], [1.36, s * 0.785, 0.85], 0.012));
      b.add(dark, limb([0.7, s * 0.82, 0.94], [0.64, s * hy, hz], 0.04));
    }
    b.add(light, new THREE.BoxGeometry(tall ? 0.17 : 0.15, tall ? 0.26 : 0.4, 0.014).rotateY(-0.16).translate(hx - 0.1, s * (tall ? 0.155 : 0.3), hz - 0.012));
  }
  b.add(light, quad([hx, hy + 0.02, hz], [hx, -hy - 0.02, hz], [-0.3, -0.7, hz + 0.03], [-0.3, 0.7, hz + 0.03]));
  b.add(dark, limb([hx + 0.01, hy, hz - 0.004], [hx + 0.01, -hy, hz - 0.004], 0.012));
  // Gạt mưa nằm sát chân kính.
  for (const y of [0.45, -0.15]) b.add(dark, limb([bx + 0.1, y * by * 1.2, bz + 0.012], [bx + 0.06, (y - 0.55) * by * 1.2, bz + 0.022], 0.006));

  // Đồng hồ và vòm che.
  const [cx, cy, cz] = S.cluster, [cw, ch] = S.dial;
  b.add(upper, cowl(cy, cw / 2 + 0.03, S.cowl[0], S.cowl[1], cx + 0.2, cx - 0.045));
  b.box(glossy, cx + 0.004, cy - cw / 2 - 0.012, cz - ch / 2 - 0.02, cx + 0.05, cy + cw / 2 + 0.012, cz + ch / 2 + 0.004);
  const dials = gauges(truck);
  const face = quad([cx - 0.012, cy + cw / 2, cz - ch / 2], [cx - 0.012, cy - cw / 2, cz - ch / 2], [cx, cy - cw / 2, cz + ch / 2], [cx, cy + cw / 2, cz + ch / 2]);
  root.add(new THREE.Mesh(face, dials.material));

  if (!truck) b.add(paint(color), bonnet, { at: [tall ? 0.02 : 0, 0, tall ? -0.03 : 0] });
  root.add(b.build({ shadow: false, receive: false }));

  const [tilt, wheel] = steeringWheel(S.radius);
  tilt.position.set(...S.wheel);
  const lean = tall ? 0.6 : 0.42, upright = Math.sqrt(1 - lean * lean);
  // Trục vô lăng nghiêng về phía ngực người lái.
  tilt.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(new THREE.Vector3(0, -1, 0), new THREE.Vector3(lean, 0, upright), new THREE.Vector3(-upright, 0, lean)));
  root.add(tilt);

  // Gương quay mặt về phía mắt người lái.
  const toward = (x, y) => Math.atan2(y - S.eye[1], x - S.eye[0]);
  const mirrors = [];
  if (!truck) {
    const [mx, my, mz] = S.center, [mw, mh] = S.face, mesh = mirrorPlane(mw, mh);
    mesh.position.set(mx, my, mz);
    mesh.rotation.z = toward(mx, my) * 0.8;
    mesh.add(new Batch()
      .box(dark, 0.004, -mw / 2 - 0.012, -mh / 2 - 0.012, 0.05, mw / 2 + 0.012, mh / 2 + 0.012, { round: 0.022 })
      .add(dark, limb([0.05, 0, 0.02], [0.12, 0, mh / 2 + 0.08], 0.012))
      .build({ shadow: false, receive: false }));
    root.add(mesh);
    mirrors.push({ name: 'center', mesh, at: [0.6, 0, 1.24], yaw: 0, fov: 15, aspect: mw / mh, frame: true });
  }
  for (const s of [1, -1]) {
    // Gương xe tải cao nên đặt gần mắt hơn, cho khỏi vướng cột kính.
    const [mx, my, mz] = truck ? [1.33, 0.285, 1.25] : S.outer;
    const [mw, mh] = truck ? [0.17, 0.28] : S.glass;
    const mesh = doorMirror(s, mw, mh, truck ? dark : paint(color), s > 0 ? lamp.left : lamp.right);
    const y = s * my;
    mesh.position.set(mx, y, mz);
    mesh.rotation.z = toward(mx, y) * 0.75;
    root.add(mesh);
    mirrors.push(truck
      ? { name: s > 0 ? 'left' : 'right', mesh, at: [1.8, s * 1.55, 1.2], yaw: s * -0.06, fov: 34, aspect: mw / mh }
      : { name: s > 0 ? 'left' : 'right', mesh, at: [1.75, s * 0.98, 1.0], yaw: s * -0.13, pitch: -0.05, fov: 21, aspect: mw / mh });
  }
  return { root, wheel, tilt, radius: S.radius, screen: [[sx, sy + wide, sz + high], [sx, sy - wide, sz - high]], dials, eye: S.eye, look: S.look, glance: S.glance, turns: tall ? 4.71 : 9, mirrors, tall };
}

/** Khung kính sau và tựa đầu ghế, chỉ hiện trong gương giữa. */
export function rearFrame() {
  const b = new Batch(), dark = soft(0x1c1e20), seat = soft(0xa89a82);
  for (const s of [-1, 1]) {
    b.add(dark, limb([-0.62, s * 0.5, 1.0], [0.1, s * 0.46, 1.4], 0.05));
    b.add(seat, new THREE.SphereGeometry(1, 16, 12).scale(0.06, 0.13, 0.085).translate(-0.35, s * 0.33, 1.1));
  }
  b.box(dark, -0.75, -0.7, 0.86, -0.2, 0.7, 0.975, { round: 0.03 });
  b.box(dark, -0.05, -0.6, 1.37, 0.2, 0.6, 1.45);
  return b.build({ shadow: false, receive: false });
}

export const carCabin = (color, lamp, tall) => interior(tall ? 'tall' : 'wide', 'car', color, lamp);

/** Máy dọc dùng chung khoang thu hẹp, đặt lên cao độ ghế xe tải. */
export function tallTruckCabin(lamp) {
  const c = interior('tall', 'truck', 0, lamp), move = [3.1, 0, 1.2], shifted = new THREE.Group();
  c.root.position.set(...move);
  shifted.add(c.root);
  const add = (p) => p.map((v, i) => v + move[i]);
  return { ...c, root: shifted, eye: add(c.eye), mirrors: c.mirrors.map((m) => ({ ...m, at: add(m.at) })) };
}

/** Khoang xe tải. */
export function truckCabin() {
  const root = new THREE.Group(), b = new Batch(), dash = soft(0x44484c), dark = soft(0x1d1f21), light = soft(0xb9b2a5), wood = soft(0x6a4a30, 0.35);
  b.add(dash, loft([-1.15, -0.5, 0, 0.5, 1.15].map((y) => [[5.08, 1.86], [4.98, 1.93], [4.86, 1.93], [4.82, 1.86], [4.84, 1.55], [4.95, 1.2]].map(([x, z]) => [x, y, z])).reverse()));
  b.box(wood, 4.8, -1.12, 1.74, 4.83, 0.1, 1.79);
  b.add(dash, cowl(0.5, 0.31, 1.92, 0.165, 5.0, 4.77));
  b.box(dark, 4.78, -0.3, 1.93, 4.8, -0.02, 2.09, { round: 0.008 });
  for (const y of [-0.9, -0.55, 0.98]) b.box(dark, 4.79, y - 0.1, 1.82, 4.83, y + 0.1, 1.9, { round: 0.01 });
  for (const s of [-1, 1]) {
    b.add(light, limb([5.07, s * 1.17, 1.8], [4.92, s * 1.14, 3.12], 0.055));
    b.add(dash, new THREE.BoxGeometry(1.4, 0.1, 0.95).translate(4.35, s * 1.2, 1.5));
    b.add(dark, limb([3.7, s * 1.17, 1.985], [5.05, s * 1.17, 1.985], 0.03));
    b.add(light, limb([3.76, s * 1.18, 1.9], [3.76, s * 1.18, 3.1], 0.05));
    b.add(light, limb([3.7, s * 1.15, 3.1], [4.95, s * 1.15, 3.1], 0.05));
  }
  b.box(dark, 3.2, -1.15, 1.0, 5.1, 1.15, 1.05);
  b.add(light, quad([4.93, 1.15, 3.12], [4.93, -1.15, 3.12], [3.4, -1.15, 3.14], [3.4, 1.15, 3.14]));
  b.box(light, 4.55, -1.1, 2.98, 4.93, 1.1, 3.13, { round: 0.03 });
  b.box(dark, 4.9, -1.05, 2.86, 4.93, 1.05, 3.0);
  for (const s of [-1, 1]) b.box(dark, 4.975, s * 1.5 - 0.17, 2.1, 5.05, s * 1.5 + 0.17, 2.9, { round: 0.03 });
  root.add(b.build({ shadow: false, receive: false }));
  const dials = gauges(true);
  root.add(new THREE.Mesh(quad([4.825, 0.74, 1.86], [4.825, 0.26, 1.86], [4.845, 0.26, 2.045], [4.845, 0.74, 2.045]), dials.material));
  const [tilt, wheel] = steeringWheel(0.24);
  tilt.position.set(4.62, 0.5, 1.9);
  tilt.quaternion.setFromRotationMatrix(new THREE.Matrix4().makeBasis(new THREE.Vector3(0, -1, 0), new THREE.Vector3(0.75, 0, 0.661), new THREE.Vector3(-0.661, 0, 0.75)));
  root.add(tilt);
  const mirrors = [1, -1].map((s) => {
    const m = mirrorPlane(0.29, 0.7);
    m.position.set(4.97, s * 1.5, 2.5);
    m.rotation.z = s * -0.2;
    root.add(m);
    return { name: s > 0 ? 'left' : 'right', mesh: m, at: [4.9, s * 1.55, 2.5], yaw: s * -0.07, fov: 32, aspect: 0.42 };
  });
  return { root, wheel, dials, eye: [3.86, 0.5, 2.52], look: -0.2, glance: -0.04, turns: 12, mirrors };
}
