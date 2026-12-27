// Vân bề mặt vẽ bằng mã, nên app không phải kèm hay tải ảnh nào.
import * as THREE from 'three';

export function random(seed) {
  let s = seed >>> 0;
  return () => {
    s = (s + 0x6d2b79f5) >>> 0;
    let t = Math.imul(s ^ (s >>> 15), 1 | s);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/** Nhiễu lặp được, giá trị 0..1, gồm nhiều lớp từ thô đến mịn. */
export function noise(size, cells, octaves, seed, fade = 0.5) {
  const out = new Float32Array(size * size);
  const rnd = random(seed);
  let amplitude = 1, total = 0;
  for (let o = 0; o < octaves; o++) {
    const n = cells << o;
    const grid = new Float32Array(n * n);
    for (let i = 0; i < grid.length; i++) grid[i] = rnd();
    // Chỉ số ô và trọng số tính một lần cho cả hàng lẫn cột.
    const low = new Int32Array(size), high = new Int32Array(size), weight = new Float32Array(size);
    for (let i = 0; i < size; i++) {
      const f = (i / size) * n, t = f - (low[i] = Math.floor(f));
      high[i] = (low[i] + 1) % n;
      weight[i] = t * t * (3 - 2 * t);
    }
    const line = new Float32Array(n);
    for (let y = 0, i = 0; y < size; y++) {
      const r0 = low[y] * n, r1 = high[y] * n, v = weight[y];
      for (let x = 0; x < n; x++) line[x] = (grid[r0 + x] + (grid[r1 + x] - grid[r0 + x]) * v) * amplitude;
      for (let x = 0; x < size; x++, i++) {
        const l = line[low[x]];
        out[i] += l + (line[high[x]] - l) * weight[x];
      }
    }
    total += amplitude;
    amplitude *= fade;
    if (n * 2 > size) break;
  }
  for (let i = 0; i < out.length; i++) out[i] /= total;
  return out;
}

export function canvas(width, height = width) {
  const c = document.createElement('canvas');
  c.width = width;
  c.height = height;
  return [c, c.getContext('2d')];
}

export function texture(source, { srgb = true, repeat = true } = {}) {
  const t = new THREE.CanvasTexture(source);
  if (srgb) t.colorSpace = THREE.SRGBColorSpace;
  if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
  t.anisotropy = 8;
  return t;
}

/** Ảnh màu từ hàm (chỉ số điểm ảnh) => [r, g, b]. */
export function paint(size, at) {
  const [c, g] = canvas(size);
  const image = g.createImageData(size, size);
  for (let i = 0; i < size * size; i++) {
    const p = at(i);
    image.data[i * 4] = p[0];
    image.data[i * 4 + 1] = p[1];
    image.data[i * 4 + 2] = p[2];
    image.data[i * 4 + 3] = 255;
  }
  g.putImageData(image, 0, 0);
  return c;
}

/** Bản đồ pháp tuyến từ độ cao. */
export function normals(height, size, strength) {
  return texture(
    paint(size, (i) => {
      const x = i % size, y = (i / size) | 0;
      const dx = height[y * size + ((x + 1) % size)] - height[y * size + ((x + size - 1) % size)];
      const dy = height[((y + 1) % size) * size + x] - height[((y + size - 1) % size) * size + x];
      const nx = -dx * strength, ny = dy * strength, l = Math.hypot(nx, ny, 1);
      return [127.5 + (nx / l) * 127, 127.5 + (ny / l) * 127, 127.5 + 127 / l];
    }),
    { srgb: false },
  );
}

/**
 * Vật liệu mặt đất: vân mịn lặp mỗi [scale] mét, cộng một lớp loang lớn để
 * mắt không nhận ra vân lặp.
 */
export function groundMaterial(map, normalMap, scale, { roughness = 1, macro = 0.35, bump = 1, color = 0xffffff } = {}) {
  const m = new THREE.MeshStandardMaterial({ map, normalMap, roughness, color });
  m.normalScale.setScalar(bump);
  m.userData.scale = scale;
  m.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace(
      '#include <map_fragment>',
      `#include <map_fragment>
       float large = texture2D(map, vMapUv * 0.043).g + texture2D(map, vMapUv * 0.0117 + 0.37).g;
       float mean = texture2D(map, vMapUv, 9.0).g;
       diffuseColor.rgb *= 1.0 + ${macro.toFixed(2)} * (large / max(mean, 0.01) - 2.0);`,
    );
  };
  m.customProgramCacheKey = () => `ground${macro}`;
  return m;
}

const SIZE = 512;
const mix = (a, b, t) => a + (b - a) * t;

export function asphalt(tone = 96, seed = 1) {
  const grain = noise(SIZE, 128, 3, seed, 0.8), patch = noise(SIZE, 4, 4, seed + 9);
  const rnd = random(seed + 3);
  const height = new Float32Array(SIZE * SIZE);
  const map = texture(
    paint(SIZE, (i) => {
      // Đá dăm sáng tối lẫn trong nhựa đường.
      const stone = rnd() > 0.86 ? (rnd() - 0.35) * 46 : 0;
      height[i] = grain[i] + stone * 0.012;
      const v = tone + (grain[i] - 0.5) * 34 + (patch[i] - 0.5) * 26 + stone;
      return [v, v * 1.005, v * 1.02];
    }),
  );
  return [map, normals(height, SIZE, 1.6)];
}

export function grass(seed = 5) {
  const fine = noise(SIZE, 64, 4, seed, 0.75), patch = noise(SIZE, 5, 4, seed + 2);
  const [c, g] = [paint(SIZE, (i) => {
    const t = fine[i] * 0.6 + patch[i] * 0.4;
    return [mix(84, 158, t), mix(104, 166, t), mix(50, 92, t)];
  })].flatMap((x) => [x, x.getContext('2d')]);
  const rnd = random(seed + 7);
  for (let k = 0; k < 9000; k++) {
    const x = rnd() * SIZE, y = rnd() * SIZE, a = rnd() * 6.3, l = 3 + rnd() * 6, t = rnd();
    g.strokeStyle = `rgba(${mix(76, 186, t) | 0},${mix(102, 186, t) | 0},${mix(44, 104, t) | 0},.5)`;
    g.lineWidth = 0.8;
    g.beginPath();
    g.moveTo(x, y);
    g.lineTo(x + Math.cos(a) * l, y + Math.sin(a) * l);
    g.stroke();
  }
  return [texture(c), normals(fine, SIZE, 3)];
}

export function concrete(tone = 168, seed = 21, tiles = 0) {
  const grain = noise(SIZE, 64, 4, seed, 0.7), stain = noise(SIZE, 4, 5, seed + 1);
  const height = new Float32Array(SIZE * SIZE);
  const rnd = random(seed), shades = Array.from({ length: 64 }, () => (rnd() - 0.5) * 16);
  const map = texture(
    paint(SIZE, (i) => {
      const x = i % SIZE, y = (i / SIZE) | 0;
      let v = tone + (grain[i] - 0.5) * 22 + (stain[i] - 0.5) * 46;
      height[i] = grain[i] * 0.4;
      if (tiles) {
        const s = SIZE / tiles, gap = Math.min(x % s, y % s);
        v += shades[(((x / s) | 0) * 7 + ((y / s) | 0) * 3) % 64];
        if (gap < 3) { v -= 34; height[i] -= 0.5; }
      }
      return [v, v * 0.985, v * 0.95];
    }),
  );
  return [map, normals(height, SIZE, tiles ? 1.6 : 1.2)];
}

/** Lúa và ruộng: luống chạy dọc theo trục x. */
export function crops(seed = 31) {
  const fine = noise(SIZE, 64, 4, seed, 0.75), patch = noise(SIZE, 5, 3, seed + 1);
  const map = texture(
    paint(SIZE, (i) => {
      const y = (i / SIZE) | 0, row = Math.sin((y / SIZE) * Math.PI * 2 * 20) * 0.5 + 0.5;
      const t = fine[i] * 0.5 + row * 0.25 + patch[i] * 0.25;
      return [mix(92, 226, t), mix(108, 230, t), mix(70, 190, t)];
    }),
  );
  return [map, normals(fine, SIZE, 3)];
}
