import fs from 'node:fs';
import path from 'node:path';
import { AdditiveBlending, Box3, Color, type Group, Matrix4, Mesh, type MeshBasicMaterial, type MeshStandardMaterial, Object3D, Vector3 } from 'three';
import { GLTFLoader } from 'three/examples/jsm/loaders/GLTFLoader.js';
import { ArmaEnRobot } from './orig/packages/client/src/render/armas/animacion.ts';
import { RobotRig } from './orig/packages/client/src/render/robot-model.ts';
import { vehiculoModelo } from './orig/packages/client/src/render/vehiculo-model.ts';
import { escribirGlb, type Material, type Parte } from './glb.ts';

// Exporta objetos sueltos del Starvagant original (naves de Blender, estructuras de los Plegadores,
// vehículos y herramientas hechos por código) en el formato de los modelos de New Galaxy: mirando a
// +X, el color en los vértices (lineal) y tres materiales: Base, Metal y Glow (scripts/world/models.gd).
//
//   npx tsx exportar_objetos.ts <repo de New Galaxy> <copia de MySpaceTrave>

const repo = path.resolve(process.argv[2] ?? '.');
const orig = path.resolve(process.argv[3] ?? 'orig');
const lista = JSON.parse(fs.readFileSync('objetos.json', 'utf8'));
type Cualquiera = any;

type Clase = 'Base' | 'Metal' | 'Glow';
interface Aspecto { clase: Clase; color: Color }

/** De un objeto de three.js a partes por material. `m`: lo que lo lleva a los ejes del juego. */
function partesDe(raiz: Object3D, m: Matrix4, aspecto: (malla: Mesh) => Aspecto | null): Parte[] {
  raiz.updateMatrixWorld(true);
  const listas = new Map<Clase, { p: number[]; n: number[]; c: number[] }>();
  const v = new Vector3();
  const tri = [new Vector3(), new Vector3(), new Vector3()];
  raiz.traverse((o) => {
    if (!(o instanceof Mesh) || !visible(o, raiz)) return;
    const a = aspecto(o);
    if (!a) return;
    const geo = o.geometry.index ? o.geometry.toNonIndexed() : o.geometry;
    const pos = geo.attributes.position;
    if (!pos) return;
    const w = new Matrix4().multiplyMatrices(m, o.matrixWorld);
    const l = listas.get(a.clase) ?? { p: [], n: [], c: [] };
    listas.set(a.clase, l);
    const color = [a.color.r, a.color.g, a.color.b].map((x) => Math.round(Math.min(1, Math.max(0, x)) * 255));
    const espejo = w.determinant() < 0;
    for (let i = 0; i < pos.count; i += 3) {
      for (let k = 0; k < 3; k++) tri[k]!.fromBufferAttribute(pos, i + (espejo && k ? 3 - k : k)).applyMatrix4(w);
      const n = v.copy(tri[1]!).sub(tri[0]!).cross(new Vector3().copy(tri[2]!).sub(tri[0]!)).normalize();
      if (n.lengthSq() < 0.5) continue; // triángulo sin área
      for (const t of tri) {
        l.p.push(t.x, t.y, t.z);
        l.n.push(n.x, n.y, n.z);
        l.c.push(color[0]!, color[1]!, color[2]!, 255);
      }
    }
  });
  return [...listas].map(([clase, l]) => ({
    material: clase,
    posicion: Float32Array.from(l.p),
    normal: Float32Array.from(l.n),
    uv: new Float32Array((l.p.length / 3) * 2),
    color: Uint8Array.from(l.c),
    juntas: new Uint8Array(0),
    pesos: new Float32Array(0),
  }));
}

function visible(o: Object3D, raiz: Object3D): boolean {
  for (let p: Object3D | null = o; p && p !== raiz.parent; p = p.parent) if (!p.visible) return false;
  return true;
}

function guardar(ruta: string, nombre: string, partes: Parte[]): void {
  const mats: Material[] = partes.map((p) => ({ nombre: p.material }));
  const glb = escribirGlb(nombre, [], partes, mats, []);
  const destino = path.join(repo, ruta, `${nombre}.glb`);
  fs.mkdirSync(path.dirname(destino), { recursive: true });
  fs.writeFileSync(destino, glb);
  const caja = new Box3();
  for (const p of partes) for (let i = 0; i < p.posicion.length; i += 3) caja.expandByPoint(new Vector3(p.posicion[i], p.posicion[i + 1], p.posicion[i + 2]));
  const t = caja.getSize(new Vector3());
  console.log(`${nombre}: ${partes.reduce((s, p) => s + p.posicion.length / 9, 0)} triángulos, ${t.x.toFixed(2)}×${t.y.toFixed(2)}×${t.z.toFixed(2)}, ${(glb.length / 1024).toFixed(0)} KB`);
}

/** Del original (delante es -Z) al juego (delante es +X). */
const GIRO = new Matrix4().makeRotationY(-Math.PI / 2);

async function cargar(archivo: string): Promise<Group> {
  const b = fs.readFileSync(archivo);
  const g = await new GLTFLoader().parseAsync(b.buffer.slice(b.byteOffset, b.byteOffset + b.byteLength) as ArrayBuffer, '');
  return g.scene;
}

/** Los colores de una nave por zonas (render/ship-models.ts: zoneMaterial). */
function zona(nombre: string, c: Record<string, string>): Aspecto {
  const col = (h: string, k = 1): Color => new Color(h).multiplyScalar(k);
  switch (nombre) {
    case 'principal': return { clase: 'Base', color: col(c.primary!) };
    case 'secundario': return { clase: 'Base', color: col(c.secondary!) };
    case 'detalle': return { clase: 'Base', color: col(c.accent!) };
    case 'cristal': return { clase: 'Metal', color: col('#16405f') };
    case 'luz': return { clase: 'Glow', color: col(c.accent!).lerp(new Color('#ffffff'), 0.12) };
    case 'motor': return { clase: 'Glow', color: col(c.engine!) };
    case 'pantalla': return { clase: 'Glow', color: col('#2b8fd0') };
    case 'roja': return { clase: 'Glow', color: col('#ff3b3b') };
    case 'verde': return { clase: 'Glow', color: col('#3bff7a') };
    default: return { clase: 'Metal', color: col('#22262d', 1.6) };
  }
}

for (const [id, n] of Object.entries({ ...lista.naves, ...lista.ecos } as Record<string, Cualquiera>)) {
  const g = await cargar(path.join(orig, 'packages/client/public/modelos/naves', `${n.modelo}.glb`));
  // El interior de la cabina no se ve desde fuera.
  g.getObjectByName('cabina')?.removeFromParent();
  g.updateMatrixWorld(true);
  const caja = new Box3().setFromObject(g);
  const t = caja.getSize(new Vector3());
  const k = n.largo ? n.largo / t.z : n.alto / t.y;
  const c = caja.getCenter(new Vector3());
  const m = GIRO.clone().multiply(new Matrix4().makeScale(k, k, k)).multiply(new Matrix4().makeTranslation(-c.x, -caja.min.y, -c.z));
  guardar('assets/models', id, partesDe(g, m, (malla) => zona((malla.material as MeshStandardMaterial).name, n.colores)));
}

const vehiculos = JSON.parse(fs.readFileSync('orig/packages/shared/content/vehiculos.json', 'utf8'));
const datos: Record<string, Cualquiera> = { vehiculos: {}, herramientas: {} };
for (const [id, n] of Object.entries(lista.vehiculos as Record<string, Cualquiera>)) {
  const def = vehiculos.vehiculos.find((x: Cualquiera) => x.id === n.id);
  const mod = vehiculoModelo(def, n.colores);
  const aspecto = (malla: Mesh): Aspecto | null => {
    const mat = malla.material as MeshStandardMaterial;
    if (mat.type === 'ShaderMaterial' || (mat as Cualquiera).blending === AdditiveBlending) return null; // la mancha de sombra y los resplandores
    if (mat.emissive && mat.emissiveIntensity > 1.5 && mat.emissive.getHex() !== 0) return { clase: 'Glow', color: mat.emissive.clone() };
    if (mat.transparent) return { clase: 'Metal', color: new Color('#2f6f8f') };
    return { clase: mat.metalness > 0.6 ? 'Metal' : 'Base', color: mat.color.clone() };
  };
  let suelo = Infinity;
  for (const p of partesDe(mod.group, new Matrix4(), aspecto)) for (let i = 1; i < p.posicion.length; i += 3) suelo = Math.min(suelo, p.posicion[i]!);
  // La panza queda a 45 cm del suelo: flota (los vehículos del original no llevan ruedas).
  const m = GIRO.clone().multiply(new Matrix4().makeScale(n.escala, n.escala, n.escala)).multiply(new Matrix4().makeTranslation(0, -suelo + 0.45, 0));
  const pasar = (v: Vector3): number[] => v.clone().applyMatrix4(m).toArray();
  guardar('assets/models', id, partesDe(mod.group, m, aspecto));
  datos.vehiculos[id] = { asientos: mod.asientos.map(pasar) };
}

// Herramientas, colgadas de la mano derecha como en el original: su origen es el del hueso mano_d.
const armas = JSON.parse(fs.readFileSync('orig/packages/shared/content/armas.json', 'utf8')).armas as Cualquiera[];
const robot: Cualquiera = new RobotRig({ body: 'estandar', head: 'capsula', visor: 'franja', antenna: 'ninguna', mark: 'ninguna', colors: { primary: '#ffffff', secondary: '#ffffff', visor: '#ffffff' } });
for (const id of lista.herramientas as string[]) {
  const arma: Cualquiera = new ArmaEnRobot(robot, armas.find((a) => a.id === id), new Object3D() as Cualquiera);
  arma.empunar(true);
  for (const h of arma.modelo.hojas) h.scale.setScalar(1);
  const g = arma.modelo.piezas[0].group as Object3D;
  g.updateMatrix();
  const local = g.matrix.clone();
  g.removeFromParent();
  const mats = arma.modelo.mats;
  const inv = new Matrix4();
  g.matrixAutoUpdate = false;
  g.matrix.identity();
  guardar('assets/models/original/objetos', id, partesDe(g, inv.copy(local), (malla) => {
    const mat = malla.material as MeshBasicMaterial & MeshStandardMaterial;
    if (mat === mats.halo || mat.blending === AdditiveBlending) return null;
    if (mat.type === 'MeshBasicMaterial') {
      const c = mat.color.clone();
      return { clase: 'Glow', color: c.multiplyScalar(1 / Math.max(1, c.r, c.g, c.b)) };
    }
    return { clase: mat.metalness > 0.5 ? 'Metal' : 'Base', color: mat.color.clone() };
  }));
  const boca = arma.modelo.boca as Vector3 | null;
  datos.herramientas[id] = { color: armas.find((a) => a.id === id).color, boca: boca ? boca.clone().applyMatrix4(local).toArray() : null, frente: new Vector3(0, 0, -1).transformDirection(local).toArray() };
}
fs.writeFileSync(path.join(repo, 'data/objetos_original.json'), JSON.stringify(datos, (_, v) => (typeof v === 'number' ? Math.round(v * 1e4) / 1e4 : v), 1) + '\n');
