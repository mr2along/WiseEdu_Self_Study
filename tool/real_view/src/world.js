// Dựng phần đứng yên của cảnh từ dữ liệu app gửi sang.
import * as THREE from 'three';
import { asphalt, concrete, crops, grass, groundMaterial, noise, normals } from './textures.js';
import { addHouses, addPlants, addRoadText, addSigns } from './props.js';
import { std } from './mesh.js';

/** Màu trong bản vẽ nhẹ ứng với loại bề mặt nào. */
const SURFACE = {
  0x4b5056: ['asphalt', 0xb9bcc0], 0x8d8c86: ['asphalt', 0xe6e4de], 0x6f7175: ['asphalt', 0xcfd0d2],
  0xb9b6ac: ['tiles', 0xe6e0d2], 0xdad7cd: ['concrete', 0xf0ece2], 0xcfcbc0: ['concrete', 0xe8e4d8],
  0x9c9a92: ['concrete', 0xd8d5cc], 0x3f5e86: ['concrete', 0x5d86bd], 0x8e9188: ['concrete', 0xc9cbc4],
  0x7c9c58: ['grass', 0xf2f6dc], 0x84a85a: ['grass', 0xffffff],
  0x77a650: ['crops', 0x86b75a], 0xa3be5c: ['crops', 0xb7c95e], 0x8db65a: ['crops', 0x9cc062], 0xc2be66: ['crops', 0xd9c667],
  0xb59f72: ['dirt', 0xd0b27c], 0xa8a07a: ['dirt', 0xc2b48c], 0x6e98a8: ['water', 0x35586a],
  0xf2f2ee: ['paint', 0xf4f4ee], 0xf5f5f1: ['paint', 0xf4f4ee], 0xf2f2ec: ['paint', 0xf4f4ee],
  0xf2c230: ['paint', 0xf5b91c], 0xebc23c: ['paint', 0xf5b91c], 0xf9c531: ['paint', 0xf5b91c],
  0xb9bdc1: ['metal', 0xb9bdc1], 0x6b5644: ['concrete', 0x86694e],
};

function surfaces() {
  const [road, roadBump] = asphalt(92, 1), [lawn, lawnBump] = grass(), [slab, slabBump] = concrete(176, 21);
  const [tile, tileBump] = concrete(176, 33, 6), [field, fieldBump] = crops(), [soil, soilBump] = concrete(170, 47);
  const [mark, markBump] = concrete(228, 52);
  const cache = new Map();
  const make = {
    asphalt: (color) => groundMaterial(road, roadBump, 2.6, { color, roughness: 0.88, macro: 0.22, bump: 0.9 }),
    grass: (color) => groundMaterial(lawn, lawnBump, 5, { color, macro: 0.55, bump: 0.8 }),
    concrete: (color) => groundMaterial(slab, slabBump, 4, { color, roughness: 0.92, macro: 0.25, bump: 0.6 }),
    tiles: (color) => groundMaterial(tile, tileBump, 2.4, { color, roughness: 0.9, macro: 0.2 }),
    crops: (color) => groundMaterial(field, fieldBump, 9, { color, macro: 0.4 }),
    dirt: (color) => groundMaterial(soil, soilBump, 3, { color, macro: 0.4 }),
    paint: (color) => groundMaterial(mark, markBump, 1.7, { color, roughness: 0.62, macro: 0.35, bump: 0.5 }),
    metal: (color) => std(color, 0.35, 0.85),
    water: (color) => {
      const m = new THREE.MeshStandardMaterial({ color, roughness: 0.08, metalness: 0.1, normalMap: normals(noise(256, 6, 5, 8), 256, 3.5) });
      m.normalScale.setScalar(0.28);
      m.userData.scale = 9;
      return m;
    },
  };
  return (hex) => {
    if (!cache.has(hex)) {
      const [kind, color] = SURFACE[hex] ?? ['concrete', hex];
      const m = make[kind](color);
      m.userData.kind = kind;
      cache.set(hex, m);
    }
    return cache.get(hex);
  };
}

/** Chia các tam giác thành ô để phần khuất không phải vẽ. */
function split(points, stride, cell) {
  const cells = new Map(), n = stride * 3;
  for (let i = 0; i < points.length; i += n) {
    const key = cell ? `${Math.floor(points[i] / cell)},${Math.floor(points[i + 1] / cell)}` : '';
    if (!cells.has(key)) cells.set(key, []);
    const list = cells.get(key);
    for (let k = 0; k < n; k++) list.push(points[i + k]);
  }
  return cells.values();
}

export function buildWorld(world, quality) {
  const root = new THREE.Group(), surface = surfaces(), water = [];

  const base = surface(world.mode === 'highway' ? 0x84a85a : 0x7c9c58);
  const field = new THREE.PlaneGeometry(9000, 9000);
  const uv = field.attributes.uv;
  for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) * (9000 / base.userData.scale), uv.getY(i) * (9000 / base.userData.scale));
  const plain = new THREE.Mesh(field, base);
  plain.receiveShadow = true;
  plain.renderOrder = -90;
  root.add(plain);

  // Các lớp mặt đất nằm cùng cao độ: vẽ lần lượt, không ghi độ sâu, nên
  // vạch sơn không bao giờ nhấp nháy với mặt đường.
  world.ground.forEach(({ c, p }, layer) => {
    const material = surface(c), scale = material.userData.scale ?? 1;
    if (material.userData.kind === 'water') water.push(material);
    for (const part of split(p, 2, 260)) {
      const n = part.length / 2, position = new Float32Array(n * 3), normal = new Float32Array(n * 3), map = new Float32Array(n * 2);
      for (let t = 0; t < n; t += 3) {
        const area = (part[t * 2 + 2] - part[t * 2]) * (part[t * 2 + 5] - part[t * 2 + 1]) - (part[t * 2 + 4] - part[t * 2]) * (part[t * 2 + 3] - part[t * 2 + 1]);
        [0, area < 0 ? 2 : 1, area < 0 ? 1 : 2].forEach((from, k) => {
          const x = part[(t + from) * 2], y = part[(t + from) * 2 + 1], i = t + k;
          position[i * 3] = x;
          position[i * 3 + 1] = y;
          normal[i * 3 + 2] = 1;
          map[i * 2] = x / scale;
          map[i * 2 + 1] = y / scale;
        });
      }
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.BufferAttribute(position, 3));
      g.setAttribute('normal', new THREE.BufferAttribute(normal, 3));
      g.setAttribute('uv', new THREE.BufferAttribute(map, 2));
      const mesh = new THREE.Mesh(g, material);
      mesh.receiveShadow = true;
      mesh.renderOrder = -80 + layer;
      root.add(mesh);
    }
  });
  for (const m of [base, ...world.ground.map(({ c }) => surface(c))]) m.depthWrite = false;

  const solid = new Map();
  for (const { c, p } of world.solid) {
    if (!solid.has(c)) {
      const m = surface(c).clone();
      m.onBeforeCompile = () => {};
      m.customProgramCacheKey = () => 'solid';
      m.userData = surface(c).userData;
      m.depthWrite = true;
      m.side = THREE.DoubleSide;
      solid.set(c, m);
    }
    const material = solid.get(c), scale = material.userData.scale ?? 1;
    for (const part of split(p, 3, 260)) {
      const g = new THREE.BufferGeometry();
      g.setAttribute('position', new THREE.Float32BufferAttribute(part, 3));
      g.computeVertexNormals();
      const normal = g.attributes.normal, map = new Float32Array((part.length / 3) * 2);
      for (let i = 0; i < part.length / 3; i++) {
        const x = part[i * 3], y = part[i * 3 + 1], z = part[i * 3 + 2];
        // Mặt nằm chiếu từ trên xuống, mặt đứng chiếu ngang.
        const flat = Math.abs(normal.getZ(i)) > 0.6, wide = Math.abs(normal.getY(i)) > Math.abs(normal.getX(i));
        map[i * 2] = (flat || wide ? x : y) / scale;
        map[i * 2 + 1] = (flat ? y : z) / scale;
      }
      g.setAttribute('uv', new THREE.BufferAttribute(map, 2));
      const mesh = new THREE.Mesh(g, material);
      mesh.castShadow = mesh.receiveShadow = true;
      root.add(mesh);
    }
  }

  addPlants(root, world.props, quality);
  addHouses(root, world.props);
  addSigns(root, world.props);
  addRoadText(root, world.props);
  root.traverse((o) => {
    o.matrixAutoUpdate = false;
    o.updateMatrix();
  });
  return { root, tick: (time) => { for (const m of water) m.normalMap.offset.set(time * 0.012, time * 0.007); } };
}
