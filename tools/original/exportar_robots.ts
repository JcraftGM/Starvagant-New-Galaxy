import fs from 'node:fs';
import path from 'node:path';
import { Bone, Color, type Material as Mat3, Matrix4, Mesh, type MeshBasicMaterial, type MeshStandardMaterial, type Object3D, Quaternion, SkinnedMesh, Vector3 } from 'three';
import { BibliotecaAnim, muestrear, TAM_POSE, NUM_HUESOS } from './orig/packages/client/src/render/robot-anim/clips.ts';
import { AnimadorRobot } from './orig/packages/client/src/render/robot-anim/animador.ts';
import { ROBOT_BONES } from './orig/packages/client/src/render/robot-huesos.ts';
import { GESTOS, RobotRig } from './orig/packages/client/src/render/robot-model.ts';
import { CLOTH, mascaras } from './orig/packages/client/src/render/estampados-dibujo.ts';
import { RobotLookSchema } from './orig/packages/shared/src/schemas/robot.ts';
import { ArmaEnRobot } from './orig/packages/client/src/render/armas/animacion.ts';
import { type Clip, escribirGlb, type Junta, type Material, type Parte, type Pista } from './glb.ts';

// Arma cada robot de aspectos.json con el creador de personajes del Starvagant original (RobotRig:
// cuerpo, cabeza, visor, antena, ropa…) y lo exporta a GLB con sus huesos y sus animaciones: las de
// Blender del original (robot.anim) y las de código (gestos, saludo, posturas), cocidas cuadro a
// cuadro. Además escribe data/robots_modelo.json con las medidas que necesita el juego.
//
//   npx tsx exportar_robots.ts <repo de New Galaxy> [robot…]

const repo = path.resolve(process.argv[2] ?? '.');
const soloEstos = process.argv.slice(3);
const FPS = 30;
const MUSLO_REF = 0.88;

// Siempre lo mismo: nada al azar.
let semilla = 7;
Math.random = () => {
  semilla = (semilla * 16807) % 2147483647;
  return semilla / 2147483647;
};

const crudo = fs.readFileSync('orig/packages/client/public/animaciones/robot.anim');
const lib = BibliotecaAnim.leer(crudo.buffer.slice(crudo.byteOffset, crudo.byteOffset + crudo.byteLength) as ArrayBuffer);

/** Clips de Blender que usa New Galaxy. */
const CLIPS = [
  'quieto', 'andar', 'trotar', 'correr', 'agachado', 'recoger', 'interactuar', 'usar_objeto', 'minar_mano',
  'salto_inicio', 'salto_aire', 'salto_caida', 'rodar', 'abatido', 'levantarse', 'golpe_recibido', 'golpe_fuerte',
  'guadana_alto', 'guadana_siega', 'espada_tajo', 'guantes_martillo', 'guantes_gancho',
];
const LOCO = ['andar', 'trotar', 'correr'];
const POSES = ['sentado', 'apoyado', 'trabajando', 'calentandose', 'agachado'] as const;

/** El cortador minero de cada uno (armas.json del original) y la hoz de todos. */
const CORTADOR: Record<string, string> = { riko: 'minero-cortadora-faena', kobalt: 'minero-taladro-pozo', chatarra: 'minero-rayo-ambar' };
const CORTADOR_DE_SERIE = 'minero-picolaser';
const HOZ = 'guadana-hoz-faena';
const ARMAS = (JSON.parse(fs.readFileSync('orig/packages/shared/content/armas.json', 'utf8')) as { armas: { id: string }[] }).armas;

const srgb = (c: number): number => (c <= 0.0031308 ? c * 12.92 : 1.055 * c ** (1 / 2.4) - 0.055);
const byte = (c: number): number => Math.max(0, Math.min(255, Math.round(srgb(Math.max(0, Math.min(1, c))) * 255)));

type Cualquiera = any; // el original guarda en privado casi todo lo que hace falta aquí

interface Medidas {
  altura: number;
  /** Su cortador minero (assets/models/original/objetos/). */
  cortador: string;
  ojos: number;
  marcha: 'bipedo' | 'arana' | 'flotante';
  /** Velocidad (m/s) a la que avanza cada bucle de andar. */
  velocidad: Record<string, number>;
  /** Marcas de cada clip (s). */
  marcas: Record<string, Record<string, number>>;
  parpados: string[];
  pupila: string | null;
  capas: { hueso: string; largo: number }[];
  llama: string | null;
  colgantes: { hueso: string; dir: number[]; largo: number; frecuencia: number; amortigua: number; maxAngulo: number; gravedad: number; fuera: number[] | null }[];
}

function exportar(id: string, aspecto: unknown): Medidas {
  const look = RobotLookSchema.parse(aspecto);
  const rig: Cualquiera = new RobotRig(look);
  const marcha = look.locomotion ?? 'bipedo';
  rig.resetPose();
  rig.updatePistons();
  rig.group.updateMatrixWorld(true);

  // ------------------------------------------------------------ Juntas: todo lo que no es una malla con piel
  const nodos: Object3D[] = [];
  const nombres: string[] = [];
  const padres: number[] = [];
  const cuenta: Record<string, number> = {};
  const nombrar = (o: Object3D): string => {
    if (o instanceof Bone) return o.name;
    const parpado = rig.blinkers.findIndex((b: Cualquiera) => b.mesh === o);
    if (parpado >= 0) return `parpado-${parpado}`;
    if (o === rig.pupil) return 'pupila';
    if (o === rig.flame) return 'llama';
    const capa = rig.capes.findIndex((c: Cualquiera) => c.pivot === o);
    if (capa >= 0) return `capa-${capa}`;
    const base = 'pieza';
    cuenta[base] = (cuenta[base] ?? -1) + 1;
    return `${base}-${cuenta[base]}`;
  };
  const recorrer = (o: Object3D, padre: number): void => {
    let yo = padre;
    if (o !== rig.group && !(o instanceof SkinnedMesh)) {
      yo = nodos.length;
      nodos.push(o);
      nombres.push(nombrar(o));
      padres.push(padre);
    }
    for (const h of o.children) recorrer(h, yo);
  };
  recorrer(rig.group, -1);

  const esqueleto = rig.skeleton;
  const inversaDe = (o: Object3D): Matrix4 => {
    const i = esqueleto.bones.indexOf(o as Bone);
    return i >= 0 ? esqueleto.boneInverses[i].clone() : o.matrixWorld.clone().invert();
  };
  const juntas: Junta[] = nodos.map((o, i) => ({
    nombre: nombres[i] as string,
    padre: padres[i] as number,
    t: o.position.toArray(),
    r: o.quaternion.toArray(),
    s: o.scale.toArray(),
    inversa: inversaDe(o).toArray(),
  }));

  // ------------------------------------------------------------ Mallas
  const partes: Parte[] = [];
  const materiales: Material[] = [];
  const juntar = new Map<string, Parte[]>();
  const poner = (p: Parte): void => {
    const l = juntar.get(p.material) ?? [];
    l.push(p);
    juntar.set(p.material, l);
  };

  rig.group.traverse((o: Object3D) => {
    if (!(o instanceof Mesh)) return;
    const mat = o.material as Mat3 & Partial<MeshStandardMaterial & MeshBasicMaterial>;
    const geo = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry.clone();
    const pos = geo.attributes.position!;
    const n = pos.count;
    if (n === 0) return;
    const basico = mat.type === 'MeshBasicMaterial';
    const doble = mat.side === 2;
    const conPiel = o instanceof SkinnedMesh;
    const p: Parte = {
      material: '',
      posicion: new Float32Array(n * 3),
      normal: new Float32Array(n * 3),
      uv: new Float32Array(n * 2),
      color: new Uint8Array(n * 4).fill(255),
      juntas: new Uint8Array(n * 4),
      pesos: new Float32Array(n * 4),
    };
    const v = new Vector3();
    // Posiciones en la pose de reposo: las sueltas, con la matriz de su nodo.
    for (let i = 0; i < n; i++) {
      v.fromBufferAttribute(pos, i);
      if (conPiel) v.applyMatrix4((o as SkinnedMesh).bindMatrix);
      else v.applyMatrix4(o.matrixWorld);
      p.posicion.set([v.x, v.y, v.z], i * 3);
      if (conPiel) {
        const si = geo.attributes.skinIndex!;
        const sw = geo.attributes.skinWeight!;
        for (let k = 0; k < 4; k++) {
          const w = sw.getComponent(i, k);
          p.juntas[i * 4 + k] = w > 0 ? nodos.indexOf(esqueleto.bones[si.getComponent(i, k)]) : 0;
          p.pesos[i * 4 + k] = w;
        }
      } else {
        p.juntas[i * 4] = nodos.indexOf(o);
        p.pesos[i * 4] = 1;
      }
    }
    // Todo el original va con caras planas: la normal es la del triángulo.
    const a = new Vector3();
    const b = new Vector3();
    const c = new Vector3();
    for (let i = 0; i < n; i += 3) {
      a.fromArray(p.posicion, i * 3);
      b.fromArray(p.posicion, i * 3 + 3);
      c.fromArray(p.posicion, i * 3 + 6);
      const nor = b.sub(a).cross(c.sub(a)).normalize();
      for (let k = 0; k < 3; k++) p.normal.set([nor.x, nor.y, nor.z], (i + k) * 3);
    }

    const col = geo.attributes.color;
    const pintar = (i: number, r: number, g: number, bl: number): void => p.color!.set([byte(r), byte(g), byte(bl), 255], i * 4);
    const nombreMalla = o.name;
    const zona = /^robot-ropa-r:([a-z]+)$/.exec(nombreMalla)?.[1] ?? (conPiel ? undefined : zonaDeCapa(rig, o));
    const prenda = zona ? (look.clothes as Cualquiera)?.[zona] : undefined;
    const dibujo = prenda?.pattern && prenda.pattern !== 'liso' && Object.hasOwn(mat, 'onBeforeCompile') && mat.name === '' ? (prenda.pattern as string) : null;

    if (basico) {
      // Brillos: el color (a 1 como mucho) en los vértices, y en las UV cuánto brilla y si late.
      p.material = o === rig.flame ? 'llama' : 'brillo';
      const pulso = geo.attributes.aPulso;
      for (let i = 0; i < n; i++) {
        const k = mat.color!;
        const r = k.r * (col && mat.vertexColors ? col.getX(i) : 1);
        const g = k.g * (col && mat.vertexColors ? col.getY(i) : 1);
        const bl = k.b * (col && mat.vertexColors ? col.getZ(i) : 1);
        const m = Math.max(r, g, bl, 1e-4);
        pintar(i, r / m, g / m, bl / m);
        p.uv.set([m, pulso ? pulso.getX(i) : 0], i * 2);
      }
      if (o === rig.flame) for (let i = 0; i < n; i++) p.uv[i * 2 + 1] = geo.attributes.uv ? geo.attributes.uv.getY(i) : 0;
    } else if (dibujo) {
      // Tela con dibujo: la baldosa se cuece con los colores de la prenda. En el original se
      // proyecta por los tres ejes; aquí cada cara se queda con el suyo.
      const clave = `tela_${zona}`;
      p.material = clave;
      p.color = null;
      const TILE = 0.3; // CLOTH_TILE del original
      for (let i = 0; i < n; i++) {
        const x = Math.abs(p.normal[i * 3] as number);
        const y = Math.abs(p.normal[i * 3 + 1] as number);
        const z = Math.abs(p.normal[i * 3 + 2] as number);
        const q = [p.posicion[i * 3] as number, p.posicion[i * 3 + 1] as number, p.posicion[i * 3 + 2] as number] as const;
        const uv = x >= y && x >= z ? [q[1], q[2]] : y >= z ? [q[0], q[2]] : [q[0], q[1]];
        p.uv.set([(uv[0] as number) / TILE, (uv[1] as number) / TILE], i * 2);
      }
      if (!materiales.some((m) => m.nombre === clave)) {
        const info = (CLOTH as Cualquiera)[dibujo];
        const masc = mascaras(`tela:${dibujo}`, info);
        const nt = info.size as number;
        const c1 = new Color(prenda.color);
        const c2 = prenda.color2 ? new Color(prenda.color2) : c1.clone().multiplyScalar(0.62);
        const c3 = prenda.color3 ? new Color(prenda.color3) : c1.clone().lerp(new Color('#ffffff'), 0.35);
        const datos = new Uint8Array(nt * nt * 4);
        const t = new Color();
        for (let i = 0; i < nt * nt; i++) {
          t.copy(c1).lerp(c2, (masc[i * 4] as number) / 255).lerp(c3, (masc[i * 4 + 1] as number) / 255);
          t.multiplyScalar(0.55 + ((masc[i * 4 + 2] as number) / 255) * 0.9);
          datos.set([byte(t.r), byte(t.g), byte(t.b), 255], i * 4);
        }
        materiales.push({ nombre: clave, metal: 0.04, aspereza: 0.86, dosCaras: true, textura: { n: nt, datos } });
      }
    } else {
      // Lisas: el color en los vértices y, en las UV, aspereza y metal.
      p.material = doble ? 'liso_doble' : 'liso';
      const rm = geo.attributes.aRM;
      const k = mat.color!;
      for (let i = 0; i < n; i++) {
        pintar(i, k.r * (col && mat.vertexColors ? col.getX(i) : 1), k.g * (col && mat.vertexColors ? col.getY(i) : 1), k.b * (col && mat.vertexColors ? col.getZ(i) : 1));
        p.uv.set([rm ? rm.getX(i) : mat.roughness!, rm ? rm.getY(i) : mat.metalness!], i * 2);
      }
    }
    if (!materiales.some((m) => m.nombre === p.material)) materiales.push({ nombre: p.material, dosCaras: p.material === 'liso_doble' || p.material === 'llama' });
    poner(p);
  });
  for (const l of juntar.values()) partes.push(unir(l));

  // ------------------------------------------------------------ Animaciones
  const escala = rig.dims.alturaCadera / MUSLO_REF;
  const clips: Clip[] = [];
  const reposo = nodos.map((o) => ({ q: o.quaternion.clone(), p: o.position.clone() }));
  const seMueve = (i: number): boolean => nodos[i] instanceof Bone && !(nombres[i] as string).startsWith('colgante');

  const grabar = (nombre: string, cuadros: number, pon: (f: number) => void, bucle = false, funde = 0): void => {
    const q = nodos.map(() => new Float32Array(cuadros * 4));
    const p = nodos.map(() => new Float32Array(cuadros * 3));
    for (let f = 0; f < cuadros; f++) {
      pon(f);
      nodos.forEach((o, i) => {
        const Q = q[i] as Float32Array;
        const s = f > 0 && Q[f * 4 - 4]! * o.quaternion.x + Q[f * 4 - 3]! * o.quaternion.y + Q[f * 4 - 2]! * o.quaternion.z + Q[f * 4 - 1]! * o.quaternion.w < 0 ? -1 : 1;
        Q.set([o.quaternion.x * s, o.quaternion.y * s, o.quaternion.z * s, o.quaternion.w * s], f * 4);
        (p[i] as Float32Array).set([o.position.x, o.position.y, o.position.z], f * 3);
      });
    }
    let total = cuadros;
    if (bucle && funde > 0) {
      // Bucle sacado de una animación por código: el final se funde con el principio.
      total = cuadros - funde;
      const a = new Quaternion();
      const b = new Quaternion();
      nodos.forEach((_, i) => {
        const Q = q[i] as Float32Array;
        const P = p[i] as Float32Array;
        for (let k = 0; k < funde; k++) {
          const w = (k + 1) / (funde + 1);
          a.fromArray(Q, (total + k) * 4);
          b.fromArray(Q, k * 4);
          a.slerp(b, w).toArray(Q, k * 4);
          for (let e = 0; e < 3; e++) P[k * 3 + e] = P[(total + k) * 3 + e]! * (1 - w) + P[k * 3 + e]! * w;
        }
      });
    }
    // Un bucle por código acaba donde empieza.
    const cierra = bucle && funde > 0 ? 1 : 0;
    const tiempos = new Float32Array(total + cierra);
    for (let f = 0; f < tiempos.length; f++) tiempos[f] = f / FPS;
    const pistas: Pista[] = [];
    nodos.forEach((_, i) => {
      if (!seMueve(i)) return;
      const Q = new Float32Array((total + cierra) * 4);
      const P = new Float32Array((total + cierra) * 3);
      Q.set((q[i] as Float32Array).subarray(0, total * 4));
      P.set((p[i] as Float32Array).subarray(0, total * 3));
      if (cierra) {
        Q.set(Q.subarray(0, 4), total * 4);
        P.set(P.subarray(0, 3), total * 3);
      }
      pistas.push({ junta: i, canal: 'rotation', valores: Q });
      if (nombres[i] === 'cadera' || nombres[i] === 'torso') pistas.push({ junta: i, canal: 'translation', valores: P });
    });
    clips.push({ nombre, tiempos, pistas });
  };

  const med: Medidas = {
    altura: rig.dims.altura, cortador: CORTADOR[id] ?? CORTADOR_DE_SERIE, ojos: rig.dims.ojos, marcha, velocidad: {}, marcas: {},
    parpados: rig.blinkers.map((_: unknown, i: number) => `parpado-${i}`),
    pupila: rig.pupil ? 'pupila' : null,
    capas: rig.capes.map((c: Cualquiera, i: number) => ({ hueso: `capa-${i}`, largo: c.largo })),
    llama: rig.flame ? 'llama' : null,
    colgantes: rig.colgantes.map((c: Cualquiera) => ({ hueso: c.hueso.name, dir: c.muelle.dir.toArray(), largo: c.muelle.largo, ...c.muelle.def })),
  };

  // Con las piernas de código (araña, flotante) o a pie con todo del original.
  const suelta = (vel: number, agacha = 0): void => {
    rig.group.position.set(0, 0, 0);
    rig.gait = null;
    rig.animador = null;
    rig.setMotion({ vel: { x: 0, y: 0, z: -vel }, grounded: true, crouch: agacha, aim: { yaw: 0, pitch: 0 } });
    rig.usarAnimaciones(lib);
    rig.gaze.yaw = rig.gaze.pitch = rig.gaze.toYaw = rig.gaze.toPitch = 0;
    rig.gestoEn = 1e9;
    rig.gestos = true;
  };
  const paso = (vel: number): void => {
    rig.group.position.z -= vel / FPS;
    rig.group.updateMatrixWorld(true);
    rig.update(1 / FPS);
  };

  const pose = new Float32Array(TAM_POSE);
  for (const nombre of CLIPS) {
    const clip = lib.get(nombre);
    if (!clip) throw new Error(`Falta el clip ${nombre}`);
    if (LOCO.includes(nombre) && marcha !== 'bipedo') continue;
    med.marcas[nombre] = { ...clip.marcas };
    if (clip.vel) med.velocidad[nombre] = clip.vel * escala;
    if (marcha !== 'bipedo') {
      // Solo el cuerpo de arriba: las patas, en reposo con sus pasos de código.
      suelta(0);
      for (let i = 0; i < 20; i++) paso(0);
    }
    const caderaAntes = rig.bone('cadera').position.clone();
    const abajo = marcha === 'bipedo' ? null : ['cadera', 'muslo_i', 'rodilla_i', 'pie_i', 'punta_i', 'muslo_d', 'rodilla_d', 'pie_d', 'punta_d'].map((h) => [h, rig.bone(h).quaternion.clone()] as const);
    grabar(nombre, clip.cuadros, (f) => {
      if (marcha === 'bipedo') rig.resetPose();
      muestrear(clip, clip.bucle && f === clip.cuadros - 1 ? 0 : f / clip.fps, pose);
      for (let h = 1; h < NUM_HUESOS; h++) rig.bone(ROBOT_BONES[h]).quaternion.fromArray(pose, h * 4);
      const c = rig.bone('cadera');
      if (abajo) {
        for (const [h, q] of abajo) rig.bone(h).quaternion.copy(q);
        c.position.copy(caderaAntes);
        // Al agacharse (recoger, picar…) el cuerpo baja un poco, sin meterse en el suelo.
        c.position.y += Math.max(-0.22, pose[NUM_HUESOS * 4 + 1]! * escala) * (['quieto'].includes(nombre) ? 0 : 1);
      } else {
        const r = rig.restOf('cadera');
        c.position.set(r.x + pose[NUM_HUESOS * 4]! * escala, r.y + pose[NUM_HUESOS * 4 + 1]! * escala, r.z + pose[NUM_HUESOS * 4 + 2]! * escala);
      }
      rig.updatePistons();
    });
  }

  if (marcha !== 'bipedo') {
    for (const [nombre, vel] of [['andar', 1.2], ['trotar', 4], ['correr', 7]] as const) {
      suelta(vel);
      for (let i = 0; i < 90; i++) paso(vel);
      const ciclo = cicloDe(rig, vel, paso, nodos);
      grabar(nombre, ciclo + 6, () => paso(vel), true, 6);
      med.velocidad[nombre] = vel;
      med.marcas[nombre] = {};
    }
  }

  // Gestos de espera, saludo y posturas: los dibuja el código del original.
  const dur: Record<string, number> = { estirar: 2.8, reloj: 2.6, cuello: 3, pie: 2.4, mirar: 3.4, sacudir: 1.8, rascar: 2.4, jarras: 3.6 };
  for (const g of GESTOS) {
    suelta(0);
    for (let i = 0; i < 10; i++) paso(0);
    rig.hacerGesto(g);
    grabar(`gesto_${g}`, Math.round((dur[g] as number) * FPS), () => paso(0));
    rig.gesto = null;
  }
  suelta(0);
  for (let i = 0; i < 10; i++) paso(0);
  rig.wave();
  grabar('saludo', Math.round(2.3 * FPS), () => paso(0));
  for (const pos of POSES) {
    if (marcha !== 'bipedo' && (pos === 'agachado' || pos === 'sentado')) continue;
    rig.setMotion(null);
    rig.animador = null;
    rig.group.position.set(0, 0, 0);
    rig.gestos = false;
    rig.gazeIn = 1e9;
    rig.gaze.yaw = rig.gaze.pitch = rig.gaze.toYaw = rig.gaze.toPitch = 0;
    rig.pose = pos;
    for (let i = 0; i < 5; i++) rig.update(1 / FPS);
    grabar(`pose_${pos}`, 6 * FPS + 12, () => rig.update(1 / FPS), true, 12);
    rig.pose = null;
  }

  // Con sus herramientas en las manos (ArmaEnRobot del original): picar con el cortador minero,
  // apuntando a la roca, y segar con la hoz. Las herramientas se exportan aparte (exportar_objetos.ts).
  const conHerramienta = (arma: string): Cualquiera => {
    suelta(0);
    const def = ARMAS.find((a) => a.id === arma) as Cualquiera;
    const enMano = new ArmaEnRobot(rig, def, rig.group);
    enMano.empunar(true);
    return enMano;
  };
  const estado = { golpe: null, carga: null, bloqueando: false, parando: false, apuntando: false, calor: 0, sobrecalentado: false, recarga: 0, desdeDisparo: 99, rayo: null };
  {
    const arma = conHerramienta(med.cortador);
    const trabaja = (): void => {
      paso(0);
      arma.aplicar(1 / FPS, { estado: { ...estado, apuntando: true, rayo: 2 }, pitch: -0.42 });
      rig.updatePistons();
    };
    for (let i = 0; i < 40; i++) trabaja();
    grabar('picar', 2 * FPS + 10, trabaja, true, 10);
    arma.modelo.dispose();
    arma.mundo.removeFromParent();
  }
  {
    const arma = conHerramienta(HOZ);
    const [carga, golpe, recupera] = [0.26, 0.16, 0.5];
    let t = 0;
    let indice = 0;
    const siega = (): void => {
      const c = t < carga ? { fase: 'carga', t: t / carga } : t < carga + golpe ? { fase: 'golpe', t: (t - carga) / golpe } : { fase: 'recupera', t: (t - carga - golpe) / recupera };
      const g = { anim: indice % 2 ? 'guadana_inversa' : 'guadana_siega', indice, secundario: false, ...c };
      rig.combate = { golpe: { ...g, recupera }, carga: null, cargaT: 0, bloqueo: null };
      paso(0);
      arma.aplicar(1 / FPS, { estado: { ...estado, golpe: g } });
      rig.updatePistons();
      t += 1 / FPS;
      if (t >= carga + golpe + recupera) {
        t = 0;
        indice++;
      }
    };
    const ciclo = 2 * Math.ceil((carga + golpe + recupera) * FPS - 1e-6);
    for (let i = 0; i < ciclo; i++) siega();
    grabar('segar', ciclo + 4, siega, true, 4);
    rig.combate = null;
    arma.modelo.dispose();
    arma.mundo.removeFromParent();
  }

  const glb = escribirGlb(id, juntas, partes, materiales, clips);
  const destino = path.join(repo, 'assets/models/original/robots', `${id}.glb`);
  fs.mkdirSync(path.dirname(destino), { recursive: true });
  fs.writeFileSync(destino, glb);
  const tri = partes.reduce((s, p) => s + p.posicion.length / 9, 0);
  console.log(`${id}: ${tri} triángulos, ${juntas.length} huesos, ${clips.length} animaciones, ${(glb.length / 1e6).toFixed(2)} MB, ${partes.map((p) => p.material).join(' ')}`);
  void reposo;
  return med;
}

/** La zona de la ropa de una malla suelta (las capas cuelgan de su pivote). */
function zonaDeCapa(rig: Cualquiera, o: Object3D): string | undefined {
  return rig.capes.some((c: Cualquiera) => c.pivot === o.parent) ? 'back' : undefined;
}

/** Cuántos cuadros dura el ciclo de unos pasos por código: donde la pose vuelve a parecerse más. */
function cicloDe(rig: Cualquiera, vel: number, paso: (v: number) => void, nodos: Object3D[]): number {
  const huesos = nodos.filter((o) => o instanceof Bone && !o.name.startsWith('colgante') && !o.name.startsWith('piston'));
  const foto = (): number[] => huesos.flatMap((o) => o.quaternion.toArray());
  const fotos: number[][] = [];
  for (let i = 0; i < 110; i++) {
    paso(vel);
    fotos.push(foto());
  }
  let mejor = 20;
  let d0 = Infinity;
  for (let l = 12; l <= 75; l++) {
    let d = 0;
    for (let i = 0; i < 30; i++) d += (fotos[i] as number[]).reduce((s, x, k) => s + (x - (fotos[i + l] as number[])[k]!) ** 2, 0);
    if (d < d0 * 0.7) {
      d0 = d;
      mejor = l;
    }
  }
  return mejor;
}

function unir(l: Parte[]): Parte {
  const f = (k: 'posicion' | 'normal' | 'uv' | 'pesos'): Float32Array => {
    const out = new Float32Array(l.reduce((s, p) => s + p[k].length, 0));
    let o = 0;
    for (const p of l) {
      out.set(p[k], o);
      o += p[k].length;
    }
    return out;
  };
  const u = (k: 'color' | 'juntas'): Uint8Array => Uint8Array.from(l.flatMap((p) => [...(p[k] as Uint8Array)]));
  return { material: l[0]!.material, posicion: f('posicion'), normal: f('normal'), uv: f('uv'), pesos: f('pesos'), juntas: u('juntas'), color: l[0]!.color ? u('color') : null };
}

void AnimadorRobot;
const aspectos = JSON.parse(fs.readFileSync('aspectos.json', 'utf8')) as Record<string, unknown>;
const salida = path.join(repo, 'data/robots_modelo.json');
const medidas: Record<string, Medidas> = fs.existsSync(salida) ? JSON.parse(fs.readFileSync(salida, 'utf8')) : {};
for (const [id, a] of Object.entries(aspectos)) {
  if (soloEstos.length && !soloEstos.includes(id)) continue;
  medidas[id] = exportar(id, a);
}
const redondo = (_: string, v: unknown): unknown => (typeof v === 'number' ? Math.round(v * 1e4) / 1e4 : v);
fs.writeFileSync(salida, JSON.stringify(medidas, redondo, 1) + '\n');
