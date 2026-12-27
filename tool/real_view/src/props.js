// Cây, nhà, cột và biển ven đường.
import * as THREE from 'three';
import { Batch, quad, std } from './mesh.js';
import { canvas, concrete, noise, normals, random, texture } from './textures.js';

const FONT = '"Roboto Condensed", Roboto, "Noto Sans", Arial, sans-serif';

/** Đặt nhiều bản sao, chia theo ô để phần khuất không phải vẽ. */
function scatter(root, model, items, matrixOf, { cell = 160, shadow = true } = {}) {
  const cells = new Map();
  for (const item of items) {
    const key = `${Math.floor(item[0] / cell)},${Math.floor(item[1] / cell)}`;
    if (!cells.has(key)) cells.set(key, []);
    cells.get(key).push(item);
  }
  for (const list of cells.values()) {
    for (const part of model.children) {
      const mesh = new THREE.InstancedMesh(part.geometry, part.material, list.length);
      list.forEach((item, i) => mesh.setMatrixAt(i, matrixOf(item)));
      mesh.castShadow = shadow;
      mesh.receiveShadow = part.receiveShadow;
      mesh.computeBoundingSphere();
      root.add(mesh);
    }
  }
}

const place = (x, y, turn = 0, scale = 1, up = scale) =>
  new THREE.Matrix4().compose(
    new THREE.Vector3(x, y, 0),
    new THREE.Quaternion().setFromAxisAngle(new THREE.Vector3(0, 0, 1), turn),
    new THREE.Vector3(scale, scale, up),
  );

/** Lá mỏng nên ánh sáng xuyên qua: thêm một phần sáng khi ngược nắng. */
function leafMaterial(map, color) {
  const m = new THREE.MeshStandardMaterial({ map, color, alphaTest: 0.45, side: THREE.DoubleSide, roughness: 0.85, envMapIntensity: 0.55 });
  m.onBeforeCompile = (s) => {
    // Hai mặt lá dùng chung pháp tuyến của tán để không loang lổ.
    s.fragmentShader = s.fragmentShader.replace('#include <normal_fragment_begin>', 'vec3 normal = normalize(vNormal); vec3 nonPerturbedNormal = normal;');
  };
  return m;
}

function leafTexture(seed) {
  const [c, g] = canvas(256);
  const rnd = random(seed);
  for (let k = 0; k < 150; k++) {
    const a = rnd() * 6.3, r = Math.sqrt(rnd()) * 112;
    const x = 128 + Math.cos(a) * r, y = 128 + Math.sin(a) * r, t = rnd();
    g.save();
    g.translate(x, y);
    g.rotate(rnd() * 6.3);
    g.fillStyle = `rgb(${(48 + t * 82) | 0},${(84 + t * 86) | 0},${(28 + t * 40) | 0})`;
    g.beginPath();
    g.ellipse(0, 0, 14, 6.5, 0, 0, 7);
    g.fill();
    g.strokeStyle = 'rgba(20,45,12,.35)';
    g.beginPath();
    g.moveTo(-12, 0);
    g.lineTo(12, 0);
    g.stroke();
    g.restore();
  }
  return texture(c, { repeat: false });
}

/** Tán lá: nhiều tấm lá quanh một khối bầu, pháp tuyến hướng ra ngoài. */
function crown(cards, center, size, radii, seed) {
  const rnd = random(seed), position = [], normal = [], uv = [];
  for (let k = 0; k < cards; k++) {
    const z = 1 - (2 * (k + 0.5)) / cards, a = k * 2.4 + rnd();
    const r = Math.sqrt(1 - z * z), depth = 0.55 + rnd() * 0.4;
    const n = new THREE.Vector3(Math.cos(a) * r, Math.sin(a) * r, z);
    const p = new THREE.Vector3(n.x * radii[0], n.y * radii[0], n.z * radii[1]).multiplyScalar(depth).add(new THREE.Vector3(0, 0, center));
    const face = n.clone().add(new THREE.Vector3(rnd() - 0.5, rnd() - 0.5, rnd() - 0.2)).normalize();
    const u = new THREE.Vector3(rnd() - 0.5, rnd() - 0.5, rnd() - 0.5).cross(face).normalize().multiplyScalar((size * (0.8 + rnd() * 0.4)) / 2);
    const v = face.clone().cross(u);
    const corner = (s, t) => p.clone().addScaledVector(u, s).addScaledVector(v, t);
    const q = [corner(-1, -1), corner(1, -1), corner(1, 1), corner(-1, 1)];
    for (const i of [0, 1, 2, 0, 2, 3]) {
      position.push(...q[i].toArray());
      const out = q[i].clone().sub(new THREE.Vector3(0, 0, center - radii[1] * 0.5)).normalize();
      normal.push(...out.toArray());
      uv.push(i === 1 || i === 2 ? 1 : 0, i > 1 ? 1 : 0);
    }
  }
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
  g.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
  return g;
}

/** Tán cây gồm nhiều cụm lá lớn nhỏ quanh cụm giữa. */
function canopy(cards, center, seed) {
  const rnd = random(seed), clumps = [[0, 0, center, 0.24]];
  for (let k = 0; k < 6; k++) {
    const a = k * 1.047 + rnd() * 0.6, r = 0.2 + rnd() * 0.07;
    clumps.push([Math.cos(a) * r, Math.sin(a) * r, center - 0.1 + rnd() * 0.16, 0.13 + rnd() * 0.06]);
  }
  clumps.push([0.05, -0.04, center + 0.2, 0.14]);
  return clumps.map(([x, y, z, r], i) => crown(Math.round(cards / 7) + (i ? 0 : 4), z, r * 1.7, [r, r * 0.85], seed + i).translate(x, y, 0));
}

function limb(points, r1, r2, sides = 7) {
  const curve = new THREE.CatmullRomCurve3(points.map((p) => new THREE.Vector3(...p)));
  const g = new THREE.TubeGeometry(curve, 6, 1, sides);
  const p = g.attributes.position, rows = 7;
  for (let i = 0; i < rows; i++) {
    const c = curve.getPointAt(i / (rows - 1)), r = r1 + ((r2 - r1) * i) / (rows - 1);
    for (let j = 0; j <= sides; j++) {
      const k = i * (sides + 1) + j;
      p.setXYZ(k, c.x + (p.getX(k) - c.x) * r, c.y + (p.getY(k) - c.y) * r, c.z + (p.getZ(k) - c.z) * r);
    }
  }
  return g;
}

function barkMaterial(tone, tint) {
  const [map, normalMap] = concrete(tone, 61);
  map.repeat.set(2, 5);
  normalMap.repeat.set(2, 5);
  return new THREE.MeshStandardMaterial({ map, normalMap, color: tint, roughness: 1, envMapIntensity: 0.5 });
}

export function addPlants(root, props, quality) {
  const bark = barkMaterial(150, 0x9a8268), leaves = [leafTexture(11), leafTexture(12)];
  const cards = quality > 1 ? 34 : 20, lime = std(0xeeeee8, 0.9);
  // Mô hình cây cao 1 đơn vị rồi phóng theo chiều cao thật.
  const trees = [0xb9d98a, 0xa2c676].map((color, k) => {
    const leaf = leafMaterial(leaves[k], color), batch = new Batch()
      .add(bark, limb([[0, 0, 0], [0.015, 0.01, 0.25], [-0.01, 0.02, 0.6]], 0.03, 0.015))
      .add(bark, limb([[0, 0, 0.3], [0.08, 0.04, 0.45], [0.18, 0.06, 0.6]], 0.016, 0.006, 5))
      .add(bark, limb([[0, 0, 0.36], [-0.07, -0.05, 0.5], [-0.16, -0.1, 0.66]], 0.015, 0.006, 5))
;
    // Gốc cây quét vôi trắng.
    batch.add(lime, new THREE.CylinderGeometry(0.0285, 0.0325, 0.17, 10, 1, true).rotateX(Math.PI / 2).translate(0.004, 0.003, 0.085));
    for (const g of canopy(cards * 2, 0.7, 40 + k * 20)) batch.add(leaf, g);
    return batch.build();
  });
  for (const m of trees) scatterTrees(m, (_, i) => i % 2 === trees.indexOf(m), props.tree ?? []);
  function scatterTrees(model, pick, all) {
    scatter(root, model, all.filter(pick), ([x, y, h]) => place(x, y, x * 7 + y, h * 1.12));
  }

  const bush = new Batch()
    .add(bark, limb([[0, 0, 0], [0, 0, 0.3], [0, 0, 0.6]], 0.05, 0.03))
    .add(leafMaterial(leaves[1], 0x8fbf55), crown(20, 0.92, 0.62, [0.42, 0.4], 50))
    .build();
  scatter(root, bush, props.bush ?? [], ([x, y, s]) => place(x, y, x + y, s));

  if (props.palm) scatter(root, palm(bark), props.palm, ([x, y, h, seed]) => place(x, y, seed * 1.7, 0.85 + (seed % 5) * 0.06, h / 5.2));
}

function palm(bark) {
  const [c, g] = canvas(128, 512);
  const rnd = random(4);
  g.lineCap = 'round';
  g.strokeStyle = '#7d8a45';
  g.lineWidth = 5;
  g.beginPath();
  g.moveTo(64, 512);
  g.lineTo(64, 6);
  g.stroke();
  for (let y = 500; y > 8; y -= 6) {
    const w = 58 * Math.sin(Math.min(1, (y + 40) / 260) * 1.57);
    for (const s of [-1, 1]) {
      g.strokeStyle = `rgb(${(66 + rnd() * 50) | 0},${(104 + rnd() * 54) | 0},${(36 + rnd() * 26) | 0})`;
      g.lineWidth = 3.4;
      g.beginPath();
      g.moveTo(64, y);
      g.quadraticCurveTo(64 + s * w * 0.6, y - 12, 64 + s * w, y + 4 - rnd() * 18);
      g.stroke();
    }
  }
  const batch = new Batch().add(bark, limb([[0, 0, 0], [0.08, 0, 1.8], [0.02, 0.04, 3.7], [0, 0, 5.2]], 0.19, 0.11, 9));
  const leaf = leafMaterial(texture(c, { repeat: false }), 0xa9c776);
  for (let k = 0; k < 15; k++) {
    const a = k * 2.4, lift = 0.9 - (k / 15) * 1.5, long = 2.9, seg = 5;
    const position = [], normal = [], uv = [], rows = [];
    for (let i = 0; i <= seg; i++) {
      const t = i / seg, out = t * long * Math.cos(lift * 0.6), z = 5.15 + lift * t * long * 0.75 - t * t * 1.9;
      rows.push([out, z, t]);
    }
    const half = 0.42, ca = Math.cos(a), sa = Math.sin(a);
    const at = ([o, z], s) => [ca * o - sa * s * half, sa * o + ca * s * half, z - Math.abs(s) * 0.12];
    for (let i = 0; i < seg; i++) for (const s of [-1, 1]) {
      const p = [at(rows[i], 0), at(rows[i + 1], 0), at(rows[i + 1], s), at(rows[i], s)];
      const m = [0.5, 0.5, 0.5 + s / 2, 0.5 + s / 2], n = [rows[i][2], rows[i + 1][2], rows[i + 1][2], rows[i][2]];
      for (const j of [0, 1, 2, 0, 2, 3]) {
        position.push(...p[j]);
        normal.push(ca * 0.35 - sa * s * 0.35, sa * 0.35 + ca * s * 0.35, 0.87);
        uv.push(m[j], n[j]);
      }
    }
    const f = new THREE.BufferGeometry();
    f.setAttribute('position', new THREE.Float32BufferAttribute(position, 3));
    f.setAttribute('normal', new THREE.Float32BufferAttribute(normal, 3));
    f.setAttribute('uv', new THREE.Float32BufferAttribute(uv, 2));
    batch.add(leaf, f);
  }
  return batch.build();
}

// ---------- Nhà ----------

/** Vẽ một ô mặt tiền thành ba ảnh: màu, độ nhám và độ cao. */
function facade(draw, size = 256) {
  const [c, g] = canvas(size), [r, rg] = canvas(size), [h, hg] = canvas(size);
  const grain = noise(size, 32, 4, 91, 0.7), stain = noise(size, 3, 4, 17);
  const image = g.createImageData(size, size);
  for (let i = 0; i < size * size; i++) {
    const v = 236 + (grain[i] - 0.5) * 22 + (stain[i] - 0.5) * 34;
    image.data.set([v, v, v, 255], i * 4);
  }
  g.putImageData(image, 0, 0);
  rg.fillStyle = 'rgb(0,235,0)';
  rg.fillRect(0, 0, size, size);
  hg.fillStyle = '#999';
  hg.fillRect(0, 0, size, size);
  const k = size / 256;
  const rect = (x, y, w, d, color, rough = 235, depth = 150, metal = 0) => {
    g.fillStyle = color;
    g.fillRect(x * k, y * k, w * k, d * k);
    rg.fillStyle = `rgb(0,${rough},${metal})`;
    rg.fillRect(x * k, y * k, w * k, d * k);
    hg.fillStyle = `rgb(${depth},${depth},${depth})`;
    hg.fillRect(x * k, y * k, w * k, d * k);
  };
  draw(rect, g, k);
  const data = hg.getImageData(0, 0, size, size).data;
  const height = Float32Array.from({ length: size * size }, (_, i) => data[i * 4] / 255);
  const rough = texture(r, { srgb: false });
  return new THREE.MeshStandardMaterial({
    map: texture(c), roughnessMap: rough, metalnessMap: rough, metalness: 1, roughness: 1,
    normalMap: normals(height, size, 1.6), vertexColors: true,
  });
}

const glassPane = (rect, g, k, x, y, w, d) => {
  rect(x, y, w, d, '#1f2c36', 22, 60, 90);
  const shine = g.createLinearGradient(x * k, y * k, (x + w) * k, (y + d) * k);
  shine.addColorStop(0, 'rgba(150,185,205,.6)');
  shine.addColorStop(0.55, 'rgba(60,85,100,.25)');
  shine.addColorStop(1, 'rgba(15,22,28,.4)');
  g.fillStyle = shine;
  g.fillRect(x * k, y * k, w * k, d * k);
};

function houseMaterials() {
  const upper = [
    // Hai cửa sổ khung nhôm và gờ sàn.
    facade((rect, g, k) => {
      for (const x of [28, 142]) {
        rect(x - 5, 62, 96, 118, '#e6e6e2', 120, 205);
        glassPane(rect, g, k, x, 68, 41, 106);
        glassPane(rect, g, k, x + 45, 68, 41, 106);
        rect(x - 10, 180, 106, 9, '#cfcdc6', 220, 235);
      }
      rect(0, 238, 256, 18, '#c8c5bd', 230, 225);
    }),
    // Ban công có lan can sắt và cửa đi.
    facade((rect, g, k) => {
      rect(66, 40, 124, 200, '#5a4636', 150, 200);
      glassPane(rect, g, k, 74, 48, 50, 186);
      glassPane(rect, g, k, 132, 48, 50, 186);
      rect(0, 236, 256, 20, '#d2cfc7', 230, 245);
      for (let x = 14; x < 244; x += 13) rect(x, 158, 4, 80, '#2c2f33', 110, 235, 160);
      rect(8, 152, 240, 8, '#2c2f33', 100, 245, 160);
    }),
    // Vách kính lớn.
    facade((rect, g, k) => {
      for (let i = 0; i < 4; i++) {
        glassPane(rect, g, k, 8 + i * 62, 20, 56, 150);
        glassPane(rect, g, k, 8 + i * 62, 176, 56, 52);
      }
      for (let i = 0; i < 5; i++) rect(2 + i * 62, 14, 6, 220, '#8d959b', 90, 220, 200);
      rect(0, 234, 256, 22, '#b9bcbd', 200, 225);
    }),
    // Cửa chớp và cục nóng máy lạnh.
    facade((rect, g, k) => {
      rect(26, 58, 110, 128, '#4c6f63', 170, 205);
      for (let y = 64; y < 180; y += 8) { rect(32, y, 46, 5, '#5f887a', 190, 225); rect(84, y, 46, 5, '#5f887a', 190, 225); }
      rect(18, 186, 126, 9, '#cfcdc6', 220, 235);
      rect(166, 118, 66, 52, '#d9dbd9', 150, 230);
      rect(172, 124, 40, 40, '#5b6165', 170, 150);
      rect(0, 240, 256, 16, '#c8c5bd', 230, 222);
    }),
  ];
  const shutter = facade((rect) => {
    rect(12, 40, 232, 216, '#8b949b', 120, 90, 120);
    for (let y = 44; y < 256; y += 11) rect(12, y, 232, 5, '#a7afb5', 110, 130, 120);
  });
  const shop = facade((rect, g, k) => {
    rect(8, 34, 240, 222, '#59483a', 160, 190);
    glassPane(rect, g, k, 16, 42, 72, 206);
    glassPane(rect, g, k, 168, 42, 72, 206);
    rect(94, 42, 68, 214, '#2a2420', 230, 40);
    rect(100, 120, 24, 136, '#7a5c42', 220, 60);
  });
  const [wall, wallBump] = concrete(222, 83);
  const plain = new THREE.MeshStandardMaterial({ map: wall, normalMap: wallBump, roughness: 0.95, vertexColors: true });
  return { upper, lower: [shutter, shop], plain };
}

const SHOPS = ['CÀ PHÊ', 'TẠP HÓA', 'CƠM TẤM', 'SỬA XE', 'NHÀ THUỐC', 'VĂN PHÒNG PHẨM', 'HỦ TIẾU', 'ĐIỆN MÁY'];
function shopSigns() {
  const [c, g] = canvas(512, 512);
  const colors = ['#5b3a22', '#1f5fa8', '#b8322a', '#1e2328', '#2d7f53', '#d98e1f', '#a02c2c', '#27457a'];
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  SHOPS.forEach((name, i) => {
    g.fillStyle = colors[i];
    g.fillRect(0, i * 64, 512, 64);
    g.strokeStyle = 'rgba(255,255,255,.35)';
    g.lineWidth = 3;
    g.strokeRect(5, i * 64 + 5, 502, 54);
    g.fillStyle = i === 5 ? '#fff8e0' : '#fff';
    g.font = `700 40px ${FONT}`;
    g.fillText(name, 256, i * 64 + 34, 470);
  });
  return new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), roughness: 0.45 });
}

export function addHouses(root, props) {
  const mats = houseMaterials(), signs = shopSigns();
  const metal = std(0xc3c8cb, 0.3, 0.8), roof = std(0xffffff, 0.85, 0, { vertexColors: true });
  const cells = new Map();
  const cellOf = (x, y) => {
    const key = `${Math.floor(x / 200)},${Math.floor(y / 200)}`;
    if (!cells.has(key)) cells.set(key, new Batch());
    return cells.get(key);
  };
  (props.house ?? []).forEach(([x, y, facing, width, depth, floors, wall, style], index) => {
    const rnd = random(index * 13 + 5), batch = cellOf(x, y);
    // Trục x của khối hướng ra đường, y chạy dọc mặt tiền.
    const matrix = new THREE.Matrix4().makeRotationZ(facing).setPosition(x, y, 0);
    const w = width / 2, d = depth / 2, base = 3.4, h = floors * 3.4 + 0.5;
    const color = new THREE.Color(wall).multiplyScalar(0.92 + rnd() * 0.12);
    const put = (m, g, tint = color) => batch.add(m, g, { matrix, color: tint });
    const bays = Math.max(1, Math.round(width / 3.8));
    put(mats.lower[(style + index) % 3 ? 1 : 0], quad([d, -w, 0], [d, w, 0], [d, w, base - 0.55], [d, -w, base - 0.55], bays, 1));
    put(mats.plain, quad([d, -w, base - 0.55], [d, w, base - 0.55], [d, w, base], [d, -w, base], width / 3, 0.2));
    if (floors > 1) put(mats.upper[style], quad([d, -w, base], [d, w, base], [d, w, h - 0.5], [d, -w, h - 0.5], bays, floors - 1));
    put(mats.plain, quad([d, -w, h - 0.5], [d, w, h - 0.5], [d, w, h], [d, -w, h], width / 3, 0.2));
    const rest = [[[d, w], [-d, w], depth], [[-d, w], [-d, -w], width], [[-d, -w], [d, -w], depth]];
    for (const [a, b, l] of rest) put(mats.plain, quad([...a, 0], [...b, 0], [...b, h], [...a, h], l / 3, h / 3));
    put(roof, quad([-d, -w, h - 0.3], [d, -w, h - 0.3], [d, w, h - 0.3], [-d, w, h - 0.3]), new THREE.Color([0x9a5a48, 0x8d8f8c, 0xa5a29a][index % 3]));
    // Bảng hiệu nhô ra, mái hiên, bồn nước trên nóc.
    const k = (index * 5 + style) % SHOPS.length, sw = Math.min(w * 0.94, 3.4), sign = new THREE.BoxGeometry(0.14, sw * 2, 0.72);
    const uv = sign.attributes.uv;
    for (let i = 0; i < uv.count; i++) uv.setXY(i, 0.5, 1 - (k + 0.1) / 8);
    // Mặt +x của hộp là bốn đỉnh đầu tiên.
    [[1, 0], [1, 1], [0, 0], [0, 1]].forEach(([v, u2], i) => {
      const py = sign.attributes.position.getY(i), pz = sign.attributes.position.getZ(i);
      uv.setXY(i, py > 0 ? 1 : 0, 1 - (k + (pz > 0 ? 0.02 : 0.98)) / 8);
    });
    batch.add(signs, sign, { at: [d + 0.1, 0, base - 0.18], matrix });
    if (index % 3 === 0) put(roof, new THREE.BoxGeometry(1.5, width * 0.92, 0.07).rotateY(0.16).translate(d + 0.75, 0, base - 0.68), new THREE.Color([0xb84a3a, 0x3e7a5c, 0x5a7fa6][index % 9 / 3 | 0]));
    if (floors > 1 && rnd() > 0.35) {
      batch.add(metal, new THREE.CylinderGeometry(0.5, 0.5, 1.5, 14), { at: [-d * 0.4, w * 0.4, h + 0.75], matrix });
      put(mats.plain, new THREE.BoxGeometry(2.4, Math.min(2.6, w * 1.4), 2.3).translate(-d * 0.55, -w * 0.25, h + 0.85));
    }
    if (floors > 2) for (let f = 1; f < floors; f++) put(mats.plain, new THREE.BoxGeometry(0.55, width * 0.98, 0.12).translate(d + 0.24, 0, f * 3.4 + 0.02));
  });

  const sheet = corrugated();
  for (const [x, y, facing, name] of props.warehouse ?? []) {
    const matrix = new THREE.Matrix4().makeRotationZ(facing).setPosition(x, y, 0), batch = cellOf(x, y);
    const at = (m, g, color) => batch.add(m, g, { matrix, color });
    at(sheet, quad([9, -12, 1], [9, 12, 1], [9, 12, 8], [9, -12, 8], 12, 1));
    at(sheet, quad([9, 12, 0], [-9, 12, 0], [-9, 12, 8], [9, 12, 8], 9, 1));
    at(sheet, quad([-9, -12, 0], [9, -12, 0], [9, -12, 8], [-9, -12, 8], 9, 1));
    at(mats.plain, new THREE.BoxGeometry(18.3, 24.1, 1.05).translate(0, 0, 0.52), 0xa9a9a4);
    at(roof, new THREE.BoxGeometry(18.8, 24.1, 0.25).translate(0, 0, 8.1), 0x7f8d98);
    for (const dy of [-7.5, 0, 7.5]) {
      at(roof, new THREE.BoxGeometry(0.2, 4.2, 4).translate(9.05, dy, 3), 0x59636c);
      at(roof, new THREE.BoxGeometry(0.12, 3.6, 3.4).translate(9.12, dy, 2.8), 0xd8dcdf);
      at(roof, new THREE.BoxGeometry(1.6, 4.8, 0.12).translate(9.8, dy, 5.4), 0x1f5fa8);
      for (const s of [-1.5, 1.5]) at(roof, new THREE.BoxGeometry(0.25, 0.3, 0.6).translate(9.2, dy + s, 0.75), 0x1c1e20);
    }
    if (name) batch.add(plate([[name, 74]], 512, 80, '#1f5fa8'), quad([9.12, -7.5, 6.4], [9.12, 7.5, 6.4], [9.12, 7.5, 7.7], [9.12, -7.5, 7.7]), { matrix });
  }
  for (const batch of cells.values()) root.add(batch.build());
}

export function corrugated(color = 0xffffff) {
  const size = 128, height = new Float32Array(size * size);
  for (let i = 0; i < size * size; i++) height[i] = Math.abs(((i % size) / size) * 2 - 1) < 0.5 ? 1 : 0;
  const grain = noise(size, 8, 4, 3);
  const [c, g] = canvas(size);
  const image = g.createImageData(size, size);
  for (let i = 0; i < size * size; i++) image.data.set([0, 1, 2].map(() => 225 + (grain[i] - 0.5) * 26).concat(255), i * 4);
  g.putImageData(image, 0, 0);
  return new THREE.MeshStandardMaterial({ color, map: texture(c), normalMap: normals(height, size, 0.9), roughness: 0.5, metalness: 0.25 });
}

// ---------- Cột và biển ----------

export function plate(lines, width, height, back, { color = '#fff', border = true } = {}) {
  const [c, g] = canvas(width, height);
  g.fillStyle = back;
  g.fillRect(0, 0, width, height);
  if (border) {
    g.strokeStyle = color;
    g.lineWidth = height * 0.03;
    g.strokeRect(height * 0.05, height * 0.05, width - height * 0.1, height * 0.9);
  }
  g.fillStyle = color;
  g.textAlign = 'center';
  g.textBaseline = 'middle';
  const total = lines.reduce((s, l) => s + l[1], 0);
  let y = (height - total * 1.12) / 2;
  for (const [text, size] of lines) {
    g.font = `700 ${size}px ${FONT}`;
    g.fillText(text, width / 2, y + size * 0.6, width * 0.88);
    y += size * 1.12;
  }
  return new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), roughness: 0.42, metalness: 0.1 });
}

export function addSigns(root, props) {
  const steel = std(0xaab0b4, 0.42, 0.75), back = std(0x8b9195, 0.5, 0.6);
  const batch = new Batch();
  const post = (m, x, y, height, radius = 0.045) =>
    batch.add(steel, new THREE.CylinderGeometry(radius, radius, height, 10).rotateX(Math.PI / 2).translate(x, y, height / 2), { matrix: m });
  const sheet = (m, material, y, z, w, h) => {
    batch.add(material, quad([0.06, y - w / 2, z - h / 2], [0.06, y + w / 2, z - h / 2], [0.06, y + w / 2, z + h / 2], [0.06, y - w / 2, z + h / 2]), { matrix: m });
    batch.add(back, new THREE.BoxGeometry(0.03, w, h).translate(0.04, y, z), { matrix: m });
  };
  const at = (x, y, facing) => new THREE.Matrix4().makeRotationZ(facing).setPosition(x, y, 0);

  const speed = new Map();
  for (const [x, y, facing, limit] of props.speed ?? []) {
    if (!speed.has(limit)) {
      const [c, g] = canvas(256);
      g.fillStyle = '#c81e1e';
      g.fillRect(0, 0, 256, 256);
      g.fillStyle = '#fbfbf8';
      g.beginPath();
      g.arc(128, 128, 98, 0, 7);
      g.fill();
      g.fillStyle = '#15181b';
      g.font = `700 118px ${FONT}`;
      g.textAlign = 'center';
      g.textBaseline = 'middle';
      g.fillText(limit, 128, 136);
      speed.set(limit, new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), roughness: 0.4 }));
    }
    const m = at(x, y, facing);
    post(m, 0, 0, 3);
    batch.add(speed.get(limit), new THREE.CircleGeometry(0.36, 32).rotateZ(Math.PI / 2).rotateY(Math.PI / 2).rotateX(0).translate(0.075, 0, 2.6), { matrix: m });
    batch.add(back, new THREE.CylinderGeometry(0.36, 0.36, 0.03, 32).rotateZ(Math.PI / 2).translate(0.055, 0, 2.6), { matrix: m });
  }
  for (const [x, y, facing, big, small] of props.board ?? []) {
    const m = at(x, y, facing);
    post(m, 0, -0.6, 2.7);
    post(m, 0, 0.6, 2.7);
    sheet(m, plate([[big, 86], [small, 44]], 384, 256, '#0b57a4'), 0, 2.1, 1.9, 1.27);
  }
  for (const [x, y, facing, text] of props.plate ?? []) {
    const m = at(x, y, facing);
    post(m, 0, 0, 2);
    sheet(m, plate([[text, 62]], 320, 110, '#f6f6f2', { color: '#15181b' }), 0, 1.75, 1.5, 0.52);
  }
  for (const [x, y, facing, name, text] of props.gantry ?? []) {
    const m = at(x, y, facing);
    post(m, 0, 5.75, 7, 0.16);
    post(m, 0, -5.75, 7, 0.16);
    for (const z of [6.2, 6.9]) batch.add(steel, new THREE.CylinderGeometry(0.09, 0.09, 11.5, 10).translate(0, 0, z), { matrix: m });
    sheet(m, plate([[name, 104], [text, 70]], 768, 256, '#0f6b3c'), 0, 6.5, 7.8, 2.6);
  }
  const faces = new Map();
  for (const [x, y, facing, kind] of props.sign ?? []) {
    if (!faces.has(kind)) faces.set(kind, roadSign(kind));
    const m = at(x, y, facing);
    post(m, 0, 0, 2.7);
    batch.add(faces.get(kind), quad([0.06, -0.45, 1.95], [0.06, 0.45, 1.95], [0.06, 0.45, 2.85], [0.06, -0.45, 2.85]), { matrix: m });
  }
  // Lan can dốc: hai thanh ngang, cột cách nhau khoảng 1,7 m.
  const white = std(0xf1f1ec, 0.55, 0.1);
  for (const [ax, ay, az, bx, by, bz] of props.rail ?? []) {
    for (const h of [0.5, 0.9]) batch.add(white, limb([[ax, ay, az + h], [bx, by, bz + h]], 0.035, 0.035, 8));
    for (let i = 0; i < 3; i++) {
      const t = i / 3, x = ax + (bx - ax) * t, y = ay + (by - ay) * t, z = az + (bz - az) * t;
      batch.add(white, limb([[x, y, z - 0.1], [x, y, z + 0.93]], 0.03, 0.03, 8));
    }
  }
  const lamp = std(0xf3f0e4, 0.3);
  for (const [x, y, ax, ay, h] of props.pole ?? []) {
    const m = at(x, y, Math.atan2(ay, ax)), arm = Math.hypot(ax, ay);
    batch.add(steel, limb([[0, 0, 0], [0, 0, h * 0.5], [0, 0, h - 0.4]], 0.12, 0.07, 9), { matrix: m });
    batch.add(steel, limb([[0, 0, h - 0.5], [arm * 0.25, 0, h + 0.2], [arm, 0, h + 0.45]], 0.06, 0.045, 7), { matrix: m });
    batch.add(steel, new THREE.BoxGeometry(0.8, 0.26, 0.1).translate(arm + 0.2, 0, h + 0.46), { matrix: m });
    batch.add(lamp, new THREE.BoxGeometry(0.6, 0.2, 0.03).translate(arm + 0.2, 0, h + 0.4), { matrix: m });
  }
  root.add(batch.build());
}

/** Mặt biển báo, vẽ theo hình dạng và màu của quy chuẩn báo hiệu đường bộ. */
function roadSign(kind) {
  const [c, g] = canvas(256);
  g.clearRect(0, 0, 256, 256);
  g.translate(128, 128);
  const shape = (points, color) => {
    g.fillStyle = color;
    g.beginPath();
    points.forEach(([x, y], i) => (i ? g.lineTo(x, y) : g.moveTo(x, y)));
    g.fill();
  };
  const polygon = (n, r, from, color, cy = 0) => shape(Array.from({ length: n }, (_, i) => [Math.cos(from + (i * 2 * Math.PI) / n) * r, cy + Math.sin(from + (i * 2 * Math.PI) / n) * r]), color);
  const disc = (x, y, r, color) => { g.fillStyle = color; g.beginPath(); g.arc(x, y, r, 0, 7); g.fill(); };
  const text = (value, size) => {
    g.fillStyle = '#fff';
    g.font = `800 ${size}px ${FONT}`;
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(value, 0, size * 0.05);
  };
  const ink = '#15181b';
  if (kind === 'stop') {
    polygon(8, 126, Math.PI / 8, '#fff');
    polygon(8, 116, Math.PI / 8, '#c81e1e');
    text('STOP', 76);
  } else if (kind === 'right') {
    disc(0, 0, 120, '#fff');
    disc(0, 0, 112, '#0b57a4');
    shape([[-68, -14], [18, -14], [18, 14], [-68, 14]], '#fff');
    shape([[10, -48], [76, 0], [10, 48]], '#fff');
  } else if (kind === 'park') {
    shape([[-116, -116], [116, -116], [116, 116], [-116, 116]], '#0b57a4');
    text('P', 190);
  } else {
    polygon(3, 142, -Math.PI / 2, '#d02a20', 26);
    polygon(3, 104, -Math.PI / 2, '#f9c531', 26);
    if (kind === 'walk') {
      disc(0, -26, 11, ink);
      g.strokeStyle = ink;
      g.lineWidth = 11;
      g.lineCap = 'round';
      for (const [a, b, x, y] of [[0, -10, 0, 26], [0, 26, -17, 62], [0, 26, 18, 60], [0, -4, -20, 18], [0, -4, 20, 14]]) {
        g.beginPath(); g.moveTo(a, b); g.lineTo(x, y); g.stroke();
      }
    } else if (kind === 'signal') {
      disc(0, -20, 14, '#d02a20');
      disc(0, 16, 14, '#e8901a');
      disc(0, 52, 14, '#1f8a4c');
    } else if (kind === 'railway') {
      shape([[-46, 0], [20, 0], [20, 44], [-46, 44]], ink);
      shape([[20, 16], [50, 16], [50, 44], [20, 44]], ink);
      shape([[30, -10], [42, -10], [42, 18], [30, 18]], ink);
      for (const x of [-30, 0, 34]) disc(x, 52, 11, ink);
    } else {
      const s = kind === 'slopeUp' ? 1 : -1;
      shape([[-54 * s, 62], [54 * s, 62], [54 * s, 10]], ink);
      g.fillStyle = ink;
      g.font = `800 34px ${FONT}`;
      g.textAlign = 'center';
      g.fillText('10%', -8 * s, 4);
    }
  }
  return new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), alphaTest: 0.5, roughness: 0.42, side: THREE.DoubleSide });
}

/** Chữ sơn trên mặt đường, đọc được theo hướng xe chạy. */
export function addRoadText(root, props) {
  for (const [x, y, direction, value, width] of props.text ?? []) {
    const [c, g] = canvas(1024, 256);
    g.clearRect(0, 0, 1024, 256);
    g.fillStyle = '#f4f4ee';
    g.font = `800 190px ${FONT}`;
    g.textAlign = 'center';
    g.textBaseline = 'middle';
    g.fillText(value, 512, 136, 1000);
    const material = new THREE.MeshStandardMaterial({ map: texture(c, { repeat: false }), transparent: true, depthWrite: false, roughness: 0.7 });
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(width, 1.9).rotateZ(direction - Math.PI / 2), material);
    mesh.position.set(x, y, 0);
    // Vẽ ngay sau các lớp mặt đất, trước mọi vật đứng.
    material.transparent = false;
    material.alphaTest = 0.35;
    mesh.renderOrder = -20;
    mesh.receiveShadow = true;
    root.add(mesh);
  }
}

/** Cột đèn tín hiệu, trả về hàm đổi màu đang sáng. */
export function trafficLight() {
  const steel = std(0x5d646a, 0.5, 0.6), black = std(0x101214, 0.6);
  const batch = new Batch();
  batch.add(steel, new THREE.CylinderGeometry(0.075, 0.09, 4.9, 12).rotateX(Math.PI / 2), { at: [0, 0, 2.45] });
  batch.box(black, 0.02, -0.21, 3.35, 0.3, 0.21, 4.75, { round: 0.05 });
  for (let i = 0; i < 3; i++) batch.add(black, new THREE.CylinderGeometry(0.17, 0.17, 0.2, 18, 1, true, Math.PI / 2, Math.PI).rotateZ(-Math.PI / 2), { at: [0.4, 0, 4.5 - i * 0.45] });
  const group = batch.build();
  const colors = [0xff2a1a, 0xffb21a, 0x22e07a];
  const lamps = colors.map((color, i) => {
    const mesh = new THREE.Mesh(new THREE.CircleGeometry(0.15, 24).rotateZ(Math.PI / 2).rotateY(Math.PI / 2), new THREE.MeshStandardMaterial({ color: 0x1b1d1f, emissive: color, roughness: 0.4 }));
    mesh.position.set(0.31, 0, 4.5 - i * 0.45);
    group.add(mesh);
    return mesh.material;
  });
  group.userData.light = (lit) => lamps.forEach((m, i) => { m.emissiveIntensity = i === lit ? 3.2 : 0.03; });
  return group;
}
