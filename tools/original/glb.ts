import { deflateSync } from 'node:zlib';

// Escritor mínimo de GLB: mallas con piel, huesos, animaciones y texturas PNG. Se escribe a mano (y
// no con el GLTFExporter de three.js) para guardar en los vértices lo que el robot original lleva en
// atributos propios (aspereza y metal van en las UV) y no depender de un navegador.

export interface Junta {
  nombre: string;
  padre: number; // -1: cuelga de la raíz
  t: number[];
  r: number[];
  s: number[];
  /** Inversa de su matriz de reposo (16, por columnas). */
  inversa: number[];
}

export interface Parte {
  material: string;
  posicion: Float32Array;
  normal: Float32Array;
  uv: Float32Array;
  /** sRGB 0-255, 4 por vértice. */
  color: Uint8Array | null;
  juntas: Uint8Array;
  pesos: Float32Array;
}

export interface Material {
  nombre: string;
  metal?: number;
  aspereza?: number;
  dosCaras?: boolean;
  /** RGBA de n×n (sRGB). */
  textura?: { n: number; datos: Uint8Array };
}

export interface Pista {
  junta: number;
  canal: 'rotation' | 'translation' | 'scale';
  valores: Float32Array;
}

export interface Clip {
  nombre: string;
  tiempos: Float32Array;
  pistas: Pista[];
}

const FLOAT = 5126;
const U8 = 5121;

export function png(n: number, rgba: Uint8Array): Uint8Array {
  const crcT = new Uint32Array(256);
  for (let i = 0; i < 256; i++) {
    let c = i;
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
    crcT[i] = c >>> 0;
  }
  const crc = (b: Uint8Array): number => {
    let c = 0xffffffff;
    for (const x of b) c = (crcT[(c ^ x) & 255] as number) ^ (c >>> 8);
    return (c ^ 0xffffffff) >>> 0;
  };
  const trozo = (tipo: string, d: Uint8Array): Buffer => {
    const cab = Buffer.alloc(4);
    cab.writeUInt32BE(d.length);
    const cuerpo = Buffer.concat([Buffer.from(tipo, 'latin1'), d]);
    const fin = Buffer.alloc(4);
    fin.writeUInt32BE(crc(cuerpo));
    return Buffer.concat([cab, cuerpo, fin]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(n, 0);
  ihdr.writeUInt32BE(n, 4);
  ihdr.set([8, 6, 0, 0, 0], 8);
  const filas = Buffer.alloc(n * (n * 4 + 1));
  for (let y = 0; y < n; y++) filas.set(rgba.subarray(y * n * 4, (y + 1) * n * 4), y * (n * 4 + 1) + 1);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), trozo('IHDR', ihdr), trozo('IDAT', deflateSync(filas, { level: 9 })), trozo('IEND', new Uint8Array(0))]);
}

export function escribirGlb(raiz: string, juntas: Junta[], partes: Parte[], materiales: Material[], clips: Clip[]): Buffer {
  const trozos: Buffer[] = [];
  let largo = 0;
  const vistas: object[] = [];
  const accesores: object[] = [];
  const vista = (d: ArrayBufferView, target?: number): number => {
    const b = Buffer.from(d.buffer, d.byteOffset, d.byteLength);
    vistas.push({ buffer: 0, byteOffset: largo, byteLength: b.length, ...(target ? { target } : {}) });
    trozos.push(b);
    largo += b.length;
    const relleno = (4 - (largo % 4)) % 4;
    if (relleno) {
      trozos.push(Buffer.alloc(relleno));
      largo += relleno;
    }
    return vistas.length - 1;
  };
  const accesor = (d: Float32Array | Uint8Array, tipo: string, n: number, extra: object = {}, target?: number): number => {
    accesores.push({ bufferView: vista(d, target), componentType: d instanceof Float32Array ? FLOAT : U8, count: d.length / n, type: tipo, ...extra });
    return accesores.length - 1;
  };

  // Nodos: 0 la raíz, 1 la malla, y detrás las juntas.
  const nodos: Record<string, unknown>[] = [{ name: raiz, children: [1] }, { name: 'Malla', mesh: 0, ...(juntas.length ? { skin: 0 } : {}) }];
  juntas.forEach((j) => nodos.push({ name: j.nombre, translation: j.t, rotation: j.r, scale: j.s }));
  juntas.forEach((j, i) => {
    const p = nodos[j.padre < 0 ? 0 : j.padre + 2] as { children?: number[] };
    (p.children ??= []).push(i + 2);
  });

  const texturas: object[] = [];
  const imagenes: object[] = [];
  const mats = materiales.map((m) => {
    const pbr: Record<string, unknown> = { metallicFactor: m.metal ?? 0, roughnessFactor: m.aspereza ?? 1 };
    if (m.textura) {
      imagenes.push({ name: m.nombre, mimeType: 'image/png', bufferView: vista(png(m.textura.n, m.textura.datos)) });
      texturas.push({ source: imagenes.length - 1, sampler: 0 });
      pbr.baseColorTexture = { index: texturas.length - 1 };
    }
    return { name: m.nombre, pbrMetallicRoughness: pbr, doubleSided: !!m.dosCaras };
  });

  const primitivas = partes.map((p) => {
    const min = [Infinity, Infinity, Infinity];
    const max = [-Infinity, -Infinity, -Infinity];
    for (let i = 0; i < p.posicion.length; i++) {
      const v = p.posicion[i] as number;
      min[i % 3] = Math.min(min[i % 3] as number, v);
      max[i % 3] = Math.max(max[i % 3] as number, v);
    }
    const attributes: Record<string, number> = {
      POSITION: accesor(p.posicion, 'VEC3', 3, { min, max }, 34962),
      NORMAL: accesor(p.normal, 'VEC3', 3, {}, 34962),
      TEXCOORD_0: accesor(p.uv, 'VEC2', 2, {}, 34962),
    };
    if (p.color) attributes.COLOR_0 = accesor(p.color, 'VEC4', 4, { normalized: true }, 34962);
    if (juntas.length) {
      attributes.JOINTS_0 = accesor(p.juntas, 'VEC4', 4, {}, 34962);
      attributes.WEIGHTS_0 = accesor(p.pesos, 'VEC4', 4, {}, 34962);
    }
    return { attributes, material: materiales.findIndex((m) => m.nombre === p.material), mode: 4 };
  });

  const inversas = new Float32Array(juntas.length * 16);
  juntas.forEach((j, i) => inversas.set(j.inversa, i * 16));

  const animations = clips.map((c) => {
    const input = accesor(c.tiempos, 'SCALAR', 1, { min: [0], max: [c.tiempos[c.tiempos.length - 1]] });
    const samplers: object[] = [];
    const channels: object[] = [];
    for (const p of c.pistas) {
      samplers.push({ input, output: accesor(p.valores, p.canal === 'rotation' ? 'VEC4' : 'VEC3', p.canal === 'rotation' ? 4 : 3), interpolation: 'LINEAR' });
      channels.push({ sampler: samplers.length - 1, target: { node: p.junta + 2, path: p.canal } });
    }
    return { name: c.nombre, samplers, channels };
  });

  const json: Record<string, unknown> = {
    asset: { version: '2.0', generator: 'New Galaxy tools/original' },
    scene: 0,
    scenes: [{ name: raiz, nodes: [0] }],
    nodes: nodos,
    meshes: [{ name: raiz, primitives: primitivas }],
    materials: mats,
  };
  if (juntas.length) json.skins = [{ joints: juntas.map((_, i) => i + 2), skeleton: 2, inverseBindMatrices: accesor(inversas, 'MAT4', 16) }];
  if (animations.length) json.animations = animations;
  if (imagenes.length) Object.assign(json, { images: imagenes, textures: texturas, samplers: [{ magFilter: 9729, minFilter: 9987, wrapS: 10497, wrapT: 10497 }] });
  json.accessors = accesores;
  json.bufferViews = vistas;
  json.buffers = [{ byteLength: largo }];

  let texto = Buffer.from(JSON.stringify(json), 'utf8');
  if (texto.length % 4) texto = Buffer.concat([texto, Buffer.alloc(4 - (texto.length % 4), 0x20)]);
  const cab = Buffer.alloc(20);
  cab.write('glTF', 0, 'latin1');
  cab.writeUInt32LE(2, 4);
  cab.writeUInt32LE(12 + 8 + texto.length + 8 + largo, 8);
  cab.writeUInt32LE(texto.length, 12);
  cab.write('JSON', 16, 'latin1');
  const cabBin = Buffer.alloc(8);
  cabBin.writeUInt32LE(largo, 0);
  cabBin.write('BIN\0', 4, 'latin1');
  return Buffer.concat([cab, texto, cabBin, ...trozos]);
}
