import * as THREE from 'three';
import { noise, paint, texture } from './textures.js';

export const SUN = new THREE.Vector3(-0.5, 0.62, 0.6).normalize();
export const HAZE = new THREE.Color(0xc3d4de);

/** Vòm trời có mây, mặt trời và lớp mờ sát chân trời. */
export function createSky() {
  const cloud = noise(256, 4, 6, 77, 0.56);
  const map = texture(paint(256, (i) => [cloud[i] * 255, cloud[i] * 255, cloud[i] * 255]), { srgb: false });
  const material = new THREE.ShaderMaterial({
    side: THREE.BackSide,
    depthWrite: false,
    depthTest: false,
    fog: false,
    
    uniforms: { cloud: { value: map }, sun: { value: SUN }, haze: { value: HAZE }, ground: { value: 0 }, time: { value: 0 } },
    vertexShader: `varying vec3 dir; void main(){ dir = position; vec4 p = projectionMatrix * mat4(mat3(modelViewMatrix)) * vec4(position, 1.0); gl_Position = p.xyww; }`,
    fragmentShader: `
      varying vec3 dir; uniform sampler2D cloud; uniform vec3 sun, haze; uniform float ground, time;
      void main(){
        vec3 d = normalize(dir); float h = max(d.y, 0.0), s = max(dot(d, sun), 0.0);
        vec3 c = mix(haze * 1.02, vec3(0.13, 0.33, 0.66), pow(smoothstep(0.0, 0.75, h), 0.62));
        vec2 uv = d.xz / (d.y + 0.16) * 0.16 + time * 0.0006;
        float n = texture2D(cloud, uv).r * 0.72 + texture2D(cloud, uv * 3.1 + 0.3).r * 0.28;
        float m = smoothstep(0.50, 0.70, n) * smoothstep(0.03, 0.2, d.y);
        float lit = smoothstep(0.78, 0.5, n);
        c = mix(c, mix(vec3(0.70, 0.75, 0.80), vec3(1.0, 0.99, 0.97), lit), m * 0.85);
        c += vec3(1.0, 0.85, 0.6) * (pow(s, 12.0) * 0.12 + pow(s, 350.0) * 0.9) * (1.0 - m * 0.6);
        c += vec3(9.0, 8.0, 6.4) * smoothstep(0.99975, 0.9999, s) * (1.0 - m) * (1.0 - ground);
        if (ground > 0.5 && d.y < 0.0) c = mix(haze * 0.8, vec3(0.20, 0.21, 0.17), smoothstep(0.0, -0.2, d.y));
        gl_FragColor = vec4(c, 1.0);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }`,
  });
  const dome = new THREE.Mesh(new THREE.SphereGeometry(1, 48, 24), material);
  dome.frustumCulled = false;
  dome.renderOrder = -100;
  return dome;
}

/** Ánh sáng môi trường lấy từ chính vòm trời, để sơn xe và kính phản chiếu. */
export function environment(renderer, dome) {
  const scene = new THREE.Scene();
  const copy = new THREE.Mesh(dome.geometry, dome.material.clone());
  copy.material.uniforms.cloud.value = dome.material.uniforms.cloud.value;
  copy.material.uniforms.ground.value = 1;
  copy.scale.setScalar(50);
  copy.material.depthTest = false;
  copy.frustumCulled = false;
  scene.add(copy);
  const pmrem = new THREE.PMREMGenerator(renderer);
  const map = pmrem.fromScene(scene, 0, 0.1, 100).texture;
  pmrem.dispose();
  return map;
}
