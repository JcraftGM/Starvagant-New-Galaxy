# Arquitectura técnica

## Motor y estructura
- **Godot 4.8**, GDScript, renderizador Forward+. Escena principal `scenes/main.tscn` (`scripts/main.gd`): menú → intro → planeta → viajes → final.
- **Autoloads** (en este orden): `Data` (lee `data/*.json`), `Events` (bus de señales), `Loc` (idiomas y ajustes), `Clock` (hora, fases y soles), `Game` (partida, inventario, banderas, guardado), `Quests` (misiones), `Sfx` (música, ambiente y efectos).
- Casi todo el contenido es **dato**: objetos, edificios, recetas, misiones, robots y planetas viven en `data/`. Añadir un planeta = un JSON nuevo en `data/planets/` + entrada de viaje en misiones.

## Mundo
- `scripts/world/planet_gen.gd`: altura, biomas y color del suelo con `FastNoiseLite` (domain warp), montañas en el borde, zona de aterrizaje aplanada.
- `chunk_builder.gd`: chunks de 64 m (malla 64×64) generados en **hilos propios** (`world.gd`, `_worker_loop`) e integrados uno por frame. Vegetación y rocas en `MultiMesh` con rangos de visibilidad; recursos con colisión y reaparición.
- `kinds.gd`: comportamiento de cada cosa recolectable. `models.gd`: carga los GLB y les pone los shaders propios (viento, emisión, corte de copas).
- `day_cycle.gd`: dos soles (ALFA azul, OMEGA rosa) más luz estelar, cielo propio, niebla y uniformes globales.

## Gráficos
- **Suelo**: `shaders/terrain.gdshader` mezcla 9 texturas (`GROUND_LAYERS` en `world.gd`) según los pesos que `ChunkBuilder._paint_ground` guarda en `CUSTOM0`; cada bioma elige sus capas en `layers` (JSON del planeta). El color de la paleta es sRGB y se pasa a lineal en el shader.
- **Hierba**: `grass_field.gd` (`GrassField`) reparte parches de briznas por chunk. `shaders/grass.gdshader` las apoya en el terreno con dos texturas por chunk: alturas y control (rgb = color del suelo, a = densidad). Construir pone la densidad a 0.
- **Naturaleza**: árboles, plantas, rocas, vetas, cristales y ruinas salen de `tools/blender/build_nature.py`. `models.gd` cambia el material según su nombre en Blender: `Leaf*` → `foliage`, `Rock`/`Bark` → `surface` (musgo, nieve o ceniza encima, `cover` en el planeta), `Crystal`/`Ice` → `crystal`, y el resto → `veg`. También crea los LOD.
- **Líquidos**: `water`, `lava` e `ice.gdshader`. Funciones comunes (viento, sombras de nubes, corte de copas) en `shaders/common.gdshaderinc`.
- **Aire**: `ambient_fx.gd` (polen, luciérnagas, hojas, brasas, ceniza, nieve, lluvia, motas), según `ambient_fx` del planeta. Exposición, bruma, nubes y noche, en `look`.
- **Calidad**: `gfx_quality.gd` (`GfxQuality`) define Baja, Media, Alta y Ultra. La hierba y las partículas cambian al cargar terreno nuevo; lo demás, al momento.
- Decoración y recursos van en un `MultiMesh` por modelo y cuadrante de 32 m, para que la cámara descarte lo que no ve. Cada cosa guarda el suyo en `t.mm`.
- Al tocar la generación hay que conservar el orden del azar de los recursos: las partidas guardadas identifican cada cosa por su índice.

## Jugador y colonia
- `scripts/player/robot.gd`: movimiento, batería solar, linterna, recolección, pulso y escáner. `camera_rig.gd`: cámara isométrica (FOV 30, giro de 90°, zoom, inclinación automática si algo tapa al robot).
- `scripts/entities/colony.gd`: colocación, red eléctrica (BFS desde la baliza y torres), iluminación y cargadores. `building.gd`: colas de fabricación, producción automática.
- `robot_rig.gd`: cuerpo de RIKO y los compañeros (`RobotRig.crear(id)`): malla con huesos del creador de personajes del original, árbol de animación, gestos y mirada; `robot_retoques.gd` mueve por código párpados, antenas y capas. `robot_faena.gd`: herramienta en la mano, rayo y chispas al cosechar.
- `companion.gd`: los 8 robots (tareas, ánimo, frases). Fuera de la colonia, con RIKO, los mueve `scripts/systems/crew.gd` (`docs/mecanicas/crew.md`). `vehicle.gd`: rover (deslizador que flota, con el robot sentado). `creature.gd`: plumbos y chispas.

## Mecánicas
- Cada mecánica (la noche, la luz capturada, las rutas…) es un archivo de `scripts/systems/` que hereda de `GameSystem`, con sus números en `data/systems/`, sus lecciones en `data/lessons/`, sus textos en `tools/i18n/m_<id>.py` y su prueba en `tools/test/sys_<id>.gd`. Enganches, reparto de archivos, teclas y pruebas: `docs/MECANICAS.md`.

## Interfaz
- `scripts/ui/ui_theme.gd`: tema global (Exo 2 + Noto CJK), variaciones `PrimaryButton`, `TabButton`, `FlatButton`, `Card`, `Slot`, `SoftPanel`, `TutorialPanel`, y piezas reutilizables (teclas, chips de coste, iconos).
- Texturas 9-slice en `assets/ui/skin` (`tools/icons/ui_skin.py`), glifos en `assets/ui/glyphs` (`tools/icons/ui_glyphs.py`) e iconos 3D en `assets/icons`: `tools/blender/build_items.py` modela los 30 objetos y `tools/icons/render_icons.gd` fotografía objetos, edificios, piezas, naves, robot y rover (`godot --path . -s tools/icons/render_icons.gd`, necesita pantalla o xvfb).
- `hud.gd`: estado y franja del día, objetivo, recursos, barra de acciones clicable, radar, avisos, diálogos con retrato y ventanas.
- Tutoriales: `tutorial.gd` coordina la guía (calcula el siguiente paso de cualquier misión), las lecciones (`data/lessons.json`) y la ayuda F1. Cómo funcionan, cómo ampliarlos y cómo probarlos: `docs/TUTORIALES.md`.
- Las fuentes son variables y el grosor se elige con la etiqueta numérica del eje (`UiTheme._weight`): con el nombre «wght» a secas Godot no hace nada, y las Noto salen en el más fino.
- Ventanas (`WindowBase`): construir, inventario, diario, robots, mapa, estación, pausa y ayuda. Con `live = true` se ponen al día solas cuando cambia el inventario o lo que pide la guía.
- Capturas de la interfaz: `godot --path . -- --lang=es --uishots=/tmp/ui/a`.

## Recursos y herramientas
- Piezas de la nave: `tools/blender/ship_parts.py` (8 piezas + `part_crater`, con oclusión horneada en los vértices). Se llama desde `build_models.py` o suelto: `python tools/blender/ship_parts.py assets/models wing`. En el mundo, `scripts/entities/part_marker.gd` añade el cráter amoldado al terreno, la columna de luz dorada, el anillo y el humo. Capturas: `godot --path . -s tools/test/part_shots.gd -- --autostart --out=/tmp/piezas`.
- Edificios: `tools/blender/buildings.py` (los 24, cada uno con modelo propio) sobre las piezas comunes de `building_kit.py`. Se llama desde `build_models.py` o suelto: `python tools/blender/buildings.py assets/models radar garage`. Reglas: el frente es -Y y el lado bueno +X (lo que ve la cámara sin girarlo), no salirse del `radius` de `data/buildings.json` y los colores «Glow» oscuros y saturados, o se queman a blanco. Bajo la plataforma llevan un cimiento de piedra que tapa los desniveles (`Colony.seat_height` los asienta en el punto más alto); `Models.building_afloat` lo quita para iconos y cinemáticas.
- Partes que giran: `"spin": {"pos", "axis", "speed"}` en `data/buildings.json` y el modelo `<modelo>_spin`. Giran con energía (`building.gd`); más despacio si el edificio no está trabajando.
- Capturas de edificios: `godot --path . -s tools/test/building_shots.gd -- --autostart --planet=ceniza --ids=foundry,dorm --at=10,22 --out=/tmp/edif`.
- Modelos: `tools/blender/build_models.py` (naves, criaturas y objetos sueltos) y `tools/blender/build_nature.py` (los 50 de naturaleza; `python tools/blender/build_nature.py assets/models --only=fern,reed`), con Blender (`bpy`).
- Texturas del mundo: `python tools/textures/build_textures.py` → `assets/textures/world/`.
- Del Starvagant original: `tools/original/` lee una copia de sus fuentes (solo lectura) y exporta robots (`aspectos.json` + `exportar_robots.ts` → `assets/models/original/robots`) y naves, deslizador, herramientas y estructuras (`objetos.json` + `exportar_objetos.ts`).
- Capturas de revisión: `-- --robots=ruta:clip1,clip2`, `-- --modelos=ruta:modelo` y `-- --acciones=ruta` (robots en faena dentro del juego).
- Audio: `tools/audio/` genera música, ambiente y efectos (`assets/audio/`). La canción de las ocho voces, con sus nueve instrumentos, sale de `song.py` y `song_voices.py`; los modelos de esos instrumentos, de `tools/blender/build_song.py`. Detalle en `docs/mecanicas/song.md`.
- Textos: `tools/i18n/` → `localization/<idioma>.json` (es, en, zh, pt, ko, ja).
- Prueba de humo: `godot --path . -- --smoke` recorre edificios, ventanas, robots, vehículo, guardado, viaje y final.
- Jugador automático: `godot --headless --fixed-fps 20 --path . -- --jugador=todo --seed=1234` juega la historia entera haciendo solo lo que dice la guía (8 min). Más corto: `act1`, `robots`, `metas` o un planeta suelto. Sirve también para ver si un cambio de equilibrio deja a alguien sin salida. Detalles en `docs/TUTORIALES.md`.
- Capturas de gráficos siempre desde los mismos sitios y horas: `godot --path . -- --planet=fronda --gfxshots=/tmp/g/f --spots=landing,water,forest --hours=3,13,20 --quality=2`. También imprime dibujos y primitivas.
- Capturas: `godot --path . -- --autostart --planet=umbra --shots=/tmp/x:8,12`.

## Exportar
`export_presets.cfg` trae «Windows Desktop» y «Linux» con el .pck incrustado:
`godot --headless --export-release "Windows Desktop" build/windows/StarvagantNewGalaxy.exe`
