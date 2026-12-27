import * as THREE from 'three';
import { mergeGeometries } from 'three/examples/jsm/utils/BufferGeometryUtils.js';
import { RoundedBoxGeometry } from 'three/examples/jsm/geometries/RoundedBoxGeometry.js';

/** Gộp nhiều mảnh theo vật liệu để giảm số lệnh vẽ. */
export class Batch {
  constructor() { this.parts = new Map(); }

  add(material, geometry, { at = [0, 0, 0], turn = [0, 0, 0], color, matrix } = {}) {
    let g = geometry.index ? geometry.toNonIndexed() : geometry.clone();
    g.applyMatrix4(new THREE.Matrix4().makeRotationFromEuler(new THREE.Euler(...turn)).setPosition(...at));
    if (matrix) g.applyMatrix4(matrix);
    for (const name of Object.keys(g.attributes)) if (!['position', 'normal', 'uv'].includes(name)) g.deleteAttribute(name);
    const n = g.attributes.position.count;
    if (!g.attributes.uv) g.setAttribute('uv', new THREE.BufferAttribute(new Float32Array(n * 2), 2));
    if (material.vertexColors) {
      const c = new THREE.Color(color ?? 0xffffff), data = new Float32Array(n * 3);
      for (let i = 0; i < n; i++) c.toArray(data, i * 3);
      g.setAttribute('color', new THREE.BufferAttribute(data, 3));
    }
    if (!this.parts.has(material)) this.parts.set(material, []);
    this.parts.get(material).push(g);
    return this;
  }

  box(material, x1, y1, z1, x2, y2, z2, { round = 0, ...options } = {}) {
    const w = x2 - x1, d = y2 - y1, h = z2 - z1;
    const g = round ? new RoundedBoxGeometry(w, d, h, 3, Math.min(round, w / 2.01, d / 2.01, h / 2.01)) : new THREE.BoxGeometry(w, d, h);
    return this.add(material, g, { ...options, at: [(x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2] });
  }

  /** Trụ tròn có trục song song với y. */
  axle(material, x, y, z, radius, width, segments = 28, options = {}) {
    return this.add(material, new THREE.CylinderGeometry(radius, radius, width, segments), { ...options, at: [x, y, z] });
  }

  build({ shadow = true, receive = true } = {}) {
    const group = new THREE.Group();
    for (const [material, list] of this.parts) {
      const mesh = new THREE.Mesh(list.length > 1 ? mergeGeometries(list) : list[0], material);
      mesh.castShadow = shadow && !material.transparent;
      mesh.receiveShadow = receive;
      group.add(mesh);
    }
    return group;
  }
}

/** Bốn điểm ngược chiều kim đồng hồ thành một mặt có uv từ (0,0) đến (u,v). */
export function quad(a, b, c, d, u = 1, v = 1) {
  const g = new THREE.BufferGeometry();
  g.setAttribute('position', new THREE.Float32BufferAttribute([...a, ...b, ...c, ...a, ...c, ...d], 3));
  g.setAttribute('uv', new THREE.Float32BufferAttribute([0, 0, u, 0, u, v, 0, 0, u, v, 0, v], 2));
  g.computeVertexNormals();
  return g;
}

export const std = (color, roughness = 0.8, metalness = 0, more = {}) =>
  new THREE.MeshStandardMaterial({ color, roughness, metalness, ...more });
