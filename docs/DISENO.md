# Starvagant: New Galaxy — Documento de diseño

> Spin-off de **Starvagant** (AxisJS Software). Juego de gestión de colonia en 3D con vista isométrica,
> generación procedural y referencias al juego original. Godot 4.8, PC (Windows / Linux), un jugador.
> Idiomas: español, inglés, chino, portugués, coreano y japonés.

## 1. Premisa

En el sistema **Saily** un robot excéntrico (nombre provisional **RIKO**, configurable en `data/game.json`)
reúne piezas para una nave capaz de hacer un *salto* como los que se hacen de un nodo a otro… pero sin
nodo de destino. Salta a ciegas y aparece en un sistema desconocido que bautiza **URIANAS**, con dos estrellas:

| Estrella | Color | Efecto en el juego |
|---|---|---|
| **ALFA URIANA** | Azul | Luz fría y dura. Carga los paneles solares y los cristales azules. |
| **OMEGA URIANA** | Rosa | Luz cálida. Hace florecer la flora, crecer cultivos y madurar el polen rosa. |

La nave llega destrozada. En la atmósfera del planeta más cercano (**FRONDA**) se parte en ocho pedazos que caen
repartidos por el planeta. RIKO aterriza con el núcleo de IA de la nave y tiene que sobrevivir, montar una colonia,
recuperar las piezas, reparar la nave y seguir adelante. El objetivo final es construir una **estación con un nodo**
y un **transmisor interestelar** para avisar al sistema Saily de que existe un camino hasta URIANAS.

## 2. Pilares

1. **Siempre hay algo a la vista.** Ningún tramo del mundo debe obligar a caminar más de ~10-15 s sin encontrar
   un recurso, un punto de interés, una criatura o un secreto. La generación procedural reparte el contenido con
   un presupuesto de densidad por celda (ver §8).
2. **El cielo manda.** Las cuatro fases del día cambian qué se puede hacer: la luz no es decorativa.
3. **De la supervivencia a la automatización.** Empiezas recogiendo ramas con las pinzas y acabas dirigiendo una
   colonia de robots con personalidad que trabaja por ti mientras exploras.
4. **Rendimiento primero.** Mundos densos dibujados con MultiMesh, generación en hilos y streaming por chunks.

## 3. El ciclo del día

Un día estándar dura 23 horas de juego (1 hora de juego = 40 s reales; un día completo ≈ 15 min reales).
La duración cambia por planeta (multiplicador en el JSON del planeta), pero la proporción se mantiene:

| Fase | Horas | Luz | Qué cambia |
|---|---|---|---|
| **Noche** | 6 h | Solo bioluminiscencia | Sin carga solar. La savia lumínica y los hongos de noche solo se cosechan ahora. Salen las *chispas* (fauna que roba energía). Las farolas protegen la colonia. |
| **Día azul** (ALFA) | 7 h | Azul, sombras nítidas | Paneles solares al 100 %. Cristales azules cargados (se pueden extraer). Robots trabajan +10 % rápido. |
| **Mezcla** (ALFA + OMEGA) | 3 h | Azul y rosa, doble sombra | **Convergencia**: floraciones raras, eventos especiales, el polen y los cristales dan doble. Ventana corta y muy valiosa. |
| **Día rosa** (OMEGA) | 7 h | Rosa cálido | Paneles al 60 %. Cultivos y regeneración de la flora ×2. Polen rosa maduro. |

Orden: Noche → Día azul → Mezcla → Día rosa → Noche. En toda la partida quedan trazos azules y rosas en la niebla
y el cielo, aunque predomine el verde del planeta.

## 4. Bucles de juego

- **Micro (10-30 s):** ver algo → acercarse → cosechar / escanear / recoger. Respuesta inmediata (partículas,
  sonido, número flotante, el inventario se llena).
- **Medio (5-15 min):** volver a la colonia → procesar → construir o mejorar → la fase del día cambia y te
  empuja a otra actividad (cristales de día azul, polen en rosa, savia de noche).
- **Largo (1-2 h):** encontrar una pieza de la nave → desbloquea un edificio o una capacidad → permite llegar a
  zonas nuevas → la siguiente pieza.
- **Meta (toda la partida):** reparar la nave → nuevo planeta con recursos nuevos → fábrica de robots → automatizar
  → estación final.

### Energía del robot
RIKO tiene una **batería** (100 al principio, mejorable). Cosechar, correr y conducir consumen energía; la luz de
las estrellas la recarga despacio (rápido con ALFA, lento con OMEGA, nada de noche) y el **cargador** de la colonia
la recarga rápido. Si llega a 0, RIKO entra en modo ahorro (va lento) hasta llegar a luz o a un cargador. Es la
cuerda que obliga a volver a la colonia y que hace la noche tensa sin ser punitiva.

## 5. Recursos

### Planeta 1 — FRONDA (bosque)
| Recurso | Fuente | Notas |
|---|---|---|
| Madera de fronda | Árboles, troncos caídos | Básico |
| Fibra | Arbustos, helechos | Básico |
| Piedra | Rocas | Básico |
| Mineral de hierro | Vetas grises | Necesita refinería para placas |
| Mineral de cobre | Vetas verdeazuladas | Cables |
| Chatarra | Restos de la nave | Reciclaje: placas + circuitos |
| Cristal azul | Racimos de cristal | Solo extraíble con luz ALFA o en mezcla |
| Polen rosa | Flores rosa | Solo maduro con luz OMEGA o en mezcla |
| Savia lumínica | Hongos y árboles brillantes | Solo de noche |
| Núcleo robótico | Ruinas y alijos (8) | Para la fábrica de robots (planeta 2) |

### Procesados
Placa de hierro (refinería), cable de cobre (refinería), bio-resina (fibra + savia), célula solar (cristal + cobre),
circuito (chatarra + cobre), aleación (hierro + cristal, planeta 2 en adelante), y los recursos de los planetas
siguientes (§10).

## 6. La colonia (planeta 1)

| Edificio | Coste base | Función | Se desbloquea con |
|---|---|---|---|
| Baliza de campamento | — | Almacén, punto de guardado, cargador básico | Inicio |
| Taller | 6 madera, 4 piedra | Fabricar herramientas y componentes | Inicio |
| Panel solar | 4 madera, 2 cobre | +energía según la fase del día | Inicio |
| Batería | 4 placas, 2 cables | Guarda energía para la noche | Pieza: Reactor |
| Farola | 3 madera, 1 savia | Luz que ahuyenta a las chispas | Inicio |
| Refinería | 8 piedra, 4 hierro | Mineral → placas y cables | Pieza: Panel del casco |
| Extractor | 4 placas, 2 cables | Extrae mineral solo, en una veta | Pieza: Reactor |
| Cosechadora | 6 madera, 2 placas | Cosecha madera y fibra en un radio | Pieza: Panel del casco |
| Invernadero | 6 madera, 4 fibra, 2 cristal | Cultiva fibra y polen | Pieza: Escudo térmico |
| Radar | 4 placas, 3 cables, 2 cristal | Da un rumbo fino de cada pieza que falta | Pieza: Antena |
| Garaje | 8 placas, 4 cables | Fabrica el rover | Pieza: Tren de aterrizaje |
| Dique de reparación | 12 placas, 6 circuitos | Monta las piezas de la nave | Pieza: Motor de salto |

Los edificios se conectan a la red eléctrica por proximidad a la baliza o a un poste. La energía producida y la
consumida se muestran en el HUD; si la demanda supera a la oferta, los edificios van más lentos.

## 7. Las ocho piezas de la nave

Cada pieza cae en un tipo de lugar distinto, colocado de forma procedural según la semilla, y cada una desbloquea algo:

| # | Pieza | Dónde suele caer | Desbloquea |
|---|---|---|---|
| 1 | Núcleo de IA | Junto al punto de aterrizaje (tutorial) | Taller completo, mapa, misiones |
| 2 | Panel del casco | Claro del bosque cercano | Refinería, cosechadora |
| 3 | Reactor | Cráter humeante | Batería, extractor, +20 batería de RIKO |
| 4 | Antena | Lo alto de una meseta | Radar |
| 5 | Tren de aterrizaje | Orilla de un lago | Garaje y rover |
| 6 | Escudo térmico | Bosque profundo (sin luz) | Invernadero, linterna de RIKO |
| 7 | Ala | Ruinas urianas | Turbo del rover |
| 8 | Motor de salto | Lo más lejos, en la zona más densa | Dique de reparación |

Con las 8 piezas montadas y un coste final de recursos, la nave despega: **fin de la primera mitad**.

De la 3 a la 8 se buscan cruzando rumbos del escáner, y junto a cada una espera un reto corto que enseña lo que va a desbloquear: `docs/mecanicas/search.md`.

## 8. Generación procedural

- **Semilla** por partida. Cada planeta deriva su semilla de la global + su índice.
- **Terreno**: mapa de alturas con ruido fractal (`FastNoiseLite`) + ruido de dominio + mesetas. El mundo de cada
  planeta mide 1 024 × 1 024 m (planeta 1) dividido en chunks de 64 m que se generan en hilos y se cargan alrededor
  del jugador.
- **Biomas** (planeta 1): bosque de fronda, bosque profundo (dosel cerrado y oscuro), claros de helecho, pantano
  luminoso, mesetas rocosas, lagos. Se eligen con ruido de temperatura/humedad.
- **Presupuesto de densidad**: cada celda de 16 × 16 m tiene al menos 1 "cosa interesante" (recurso, POI menor o
  criatura) y cada celda de 64 × 64 m tiene al menos 1 POI mayor. La vegetación decorativa va aparte
  (miles de instancias por chunk con MultiMesh).
- **POI**: restos de nave, alijos de chatarra, sondas abandonadas, ruinas urianas (con *Ecos*, fragmentos de
  historia coleccionables), árboles huecos, círculos de hongos, racimos de cristal, nidos de criaturas, estanques,
  núcleos robóticos, campamentos de sondas antiguas de Saily (referencias al original).
- **Colocación de piezas**: cada pieza busca el lugar que mejor cumple su regla (ver §7) a una distancia creciente
  del punto de aterrizaje, para que la exploración se abra en anillos.

## 9. Robots compañeros (desde el planeta 2)

En el planeta 2 se construye la **Fábrica de robots**. Cada cierto tiempo, y con un **núcleo robótico** (hay 8,
escondidos en el planeta 1), fabrica un robot nuevo, sin recuerdos, con personalidad propia. Máximo 8.

| Robot | Personalidad | Habla | Afinidad de tarea |
|---|---|---|---|
| **BRISA** | Optimista, soñadora | En metáforas de viento | Recolección +25 % |
| **KOBALT** | Gruñón, minero de corazón | Frases cortas, refunfuña | Minería +30 % |
| **PIXEL** | Hiperactiva, curiosa | Rápido, exclamaciones | Exploración: revela POI |
| **ÓRBITA** | Científica pedante | Datos y porcentajes | Investigación / refinado +25 % |
| **MUSGO** | Tranquilo, jardinero | Lento, pausas | Cultivo ×1,5 |
| **CHATARRA** | Pícaro comerciante | Regatea todo | Logística, reciclaje |
| **VIGÍA** | Guardián paranoico | Alerta, en clave | Defensa nocturna, farolas |
| **LIRA** | Artista melancólica | Canta y rima | Construcción +20 %, ánimo del equipo |

- **Tareas asignables**: recolectar (tipo de recurso), minar, transportar, operar edificio, cultivar, patrullar,
  explorar, construir.
- **Ánimo**: cada robot tiene preferencias (fase del día favorita, tarea que le gusta y tarea que odia). Con buen
  ánimo rinde más; con mal ánimo protesta y rinde menos.
- **Tripulación**: un robot puede salir con RIKO (dos desde NÁCAR) a cambio de dejar su tarea. Va a su lado, obedece a
  lo que se señala con el botón derecho y abre sitios que a solas cuestan más o dan menos. Se elige a quién despertar
  entre tres núcleos. Además, piden favores, se llevan bien o mal entre ellos y comentan lo que ha pasado. Reglas y
  números: `docs/mecanicas/crew.md`.
- **Misiones personales**: cada robot tiene una cadena de 3 misiones que va recuperando fragmentos de quién fue
  (pista: todos los núcleos son de la misma nave uriana perdida). Completarla da una mejora única.

## 10. Los cuatro planetas

| # | Planeta | Bioma | Recursos nuevos | Hito |
|---|---|---|---|---|
| 1 | **FRONDA** | Bosque denso, verde con destellos azul/rosa | Madera, fibra, cristal azul, polen, savia | Piezas de la nave, rover, despegue |
| 2 | **CENIZA** | Volcánico, ríos de lava, géiseres | Azufre, obsidiana, titanio | Fábrica de robots |
| 3 | **NÁCAR** | Mar helado con arrecifes de cristal | Hielo, perlas de nácar, plasma frío | Astillero orbital, naves |
| 4 | **UMBRA** | Planeta de tormentas con ruinas urianas gigantes | Materia exótica, fragmentos de nodo | Nodo y transmisor |

Los planetas se diseñan como datos (`data/planets/*.json`) para poder añadir más planetas después sin tocar código.

## 11. Final

En órbita del último planeta se construye la **Estación nodo**. Requisitos:
- El **nodo** (fragmentos de nodo + materia exótica + aleaciones).
- **Cuatro naves**: tres diseños originales (*Semilla*, *Grulla*, *Faro*) y una referencia a Starvagant
  (el *Vagabundo*, inspirado en las naves del original).
- El **transmisor interestelar**.

Al activarlo se abre la pantalla de transmisión: se envía al sistema Saily las coordenadas de URIANAS, el aviso de
que el nodo está listo y **un mensaje libre escrito por el jugador**. Créditos. Fin.

## 12. Misiones

- **Historia principal**: guía por planeta (aterrizaje → colonia → piezas → despegue → …).
- **Misiones de robot**: 3 por robot (24).
- **Misiones de colonia**: pequeños encargos generados (reúne X durante la fase Y, construye Z) que dan
  mejoras y núcleos de investigación.
- **Ecos urianos**: coleccionables de historia en ruinas.

## 13. Equilibrio (valores iniciales)

- Cosechar a mano: 1 unidad cada 0,8 s; árbol = 4 madera; roca = 3 piedra; veta = 6 mineral.
- Regeneración de flora: 1 día (×2 en día rosa).
- Batería de RIKO: 100; correr −1/s; cosechar −0,5 por golpe; carga solar ALFA +2/s, OMEGA +1/s, cargador +10/s.
- Panel solar: 10 W (ALFA), 6 W (OMEGA), 12 W (mezcla), 0 de noche. Batería: 200 Wh.
- Primer despegue esperado: 3-4 h de juego para un jugador que explora.

## 14. Controles

| Acción | Teclado y ratón |
|---|---|
| Mover | WASD (relativo a la cámara) |
| Interactuar / cosechar | E o clic izquierdo |
| Girar cámara 90° | Q / R |
| Zoom | Rueda |
| Construir | B |
| Inventario | Tab / I |
| Mapa | M |
| Misiones | J |
| Pausa | Esc |

## 15. Referencias al Starvagant original
- El sistema Saily, los nodos y los saltos.
- Los titanios aparecen como moneda de los restos de sondas de Saily.
- Una de las naves finales es un homenaje al estilo de las naves del original.
- Ecos con mensajes de robots de Saily (en el original los humanos desaparecieron y solo quedan robots).
