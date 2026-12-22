# Encargo de cada hilo

Cómo se engancha todo: `docs/MECANICAS.md`. Reglas y números aprobados: el documento «Ocho propuestas de mecánicas para New Galaxy» (https://claude.ai/artifact/9QEftZ6F57hb4PG52UQUad). Inge pidió construir las ocho **enteras**, no solo la primera entrega de cada una; la primera entrega es el orden en que conviene hacerlas. Aquí va lo que no está allí y conviene saber antes de empezar. Los archivos citados son de la 0.7.1.

Común a todos: estudiar primero `docs/DISENO.md`, `docs/ARQUITECTURA.md` y `docs/TUTORIALES.md`; todo texto nuevo en seis idiomas; una lección por idea nueva; la guía y el jugador automático tienen que seguir llegando al final; una partida guardada con 0.7.1 tiene que abrirse y seguir; capturas de pantalla para comprobar lo que se ve. Los nombres propios nuevos son provisionales hasta que Inge los decida.

## A · 1 El cielo manda y 5 Luz capturada
Rama `claude/project-thread-rpitej`. `sky.gd` elige el acontecimiento de cada Convergencia entre lo que ofrezcan todas las mecánicas en `convergence_events()`.

## B · 2 Las piezas se buscan
- Hoy `robot.scan()` y `hud.show_scan` dan la flecha exacta hacia `Quests.scan_target_kind()`; la guía la usa en `_spot` (`scan`, `follow`, `grab`). La guía tiene que saber llevar al jugador por los conos, el rastro y el reto de cada pieza, y el jugador automático, hacerlo.
- La flecha exacta se queda como «modo guiado» en las opciones (`options_box.gd`) y siempre para el Panel del casco. El Núcleo de IA no cambia: es el tutorial.
- La posición de las piezas sale de `world.features` y no se puede mover: las partidas guardadas la conocen. El reto se monta alrededor, con `sites()` si necesita sitio.
- El reto del Ala pide un cierre de luz de `light.gd`: usar `systems.get_system("light")` y, si no está, un cierre que se abra con el pulso. El Motor de salto cambia entre tres sitios al cambiar la fase: `Events.phase_changed`.
- `part_marker.gd` pone hoy una columna de luz que se ve de lejos: solo debe encenderse cerca o en modo guiado.

## C · 4 Tripulación
- `companion.gd` hace hoy las 14 tareas. Con `Game.set_duty(id, "follow")` el robot deja la colonia y lo mueve `companion_tick` de `crew.gd`.
- Clic derecho: hoy cancela al construir (`rclick`). Fuera de eso está libre. El ratón también cosecha con el botón izquierdo en `robot.gd`.
- La Fábrica crea los robots en un orden fijo (`world._create_robot`): pasa a elegir entre tres núcleos. La guía y el jugador automático usan la receta `robot`; elegir no puede dejarlos parados.
- Las frases salen de `Game.last_fact(...)` y `Events.happened`. Dos parejas que chocan están por decidir: KOBALT y PIXEL es una; elegir la otra con lo que dicen sus textos.
- VIGÍA de ronda ya va a por las chispas pegadas a las máquinas (`_patrol`): conservarlo.

## D · 3 Economía y 7 Rutas
- Las mejoras A o B ya existen (`"modes"`, panel, coste, guardado y textos) y la farola las usa. Faltan panel solar, extractor e invernadero, y los campos nuevos que necesiten.
- El tope va en `Game.add_item`: que se pierda lo que no cabe, avisando una vez, sin romper recompensas de misiones ni recetas (ningún coste pasa de 40).
- Los precios del trueque van en `data/systems/economy.json`. La hoja «Documentacion MySpaceTrave» tiene las reglas de equilibrio de Inge: nada se abarata.
- Rutas: las otras colonias están en `Game.planets_state[pid].buildings`. Lo que producen mientras RIKO no está se calcula con `Game.abs_hours()`. El piloto usa `Game.set_duty(id, "pilot")`.
- `building.gd` es de este hilo; `consumption`, `output` y `pace` son los puntos donde se cambia lo que gasta, da y rinde un edificio.

## E · 8 La canción
- Los 28 ecos: `Game.echoes` guarda `echo_<planeta>_<n>` (10 en FRONDA, 6 en cada uno de los otros). Se recogen en `world._lore_for`.
- El sonido se hace por código en `tools/audio/` (numpy, scipy, ffmpeg) a -20 LUFS como la música. El tema principal está en re menor a 72 BPM y el final en re mayor a 76. No sustituye a las canciones con voz de Inge.
- Lo que promete cada mezcla se consigue con `mult` (`harvest`, `solar`, `crop`) y con dos sumas que lee `sky.gd`: `night_waves` (oleadas de más o de menos) y `mixed_seconds` (duración de la Convergencia).
- La canción final entra en `cinematic.gd` (`ending`), con el mensaje para Saily.

## F · 6 Grietas
- La grieta es un «lugar cerrado» (`world.interior`), montado fuera del mapa. Se ofrece en `convergence_events()` con un sitio a menos de 250 m; el hilo A la elige y avisa.
- El camino corto y el largo, los Remansos y los Pactos son salas propias. La batería de RIKO es el recurso: `Game.battery`, `Game.use_energy`.
- Dentro no funcionan rover, construcción ni escáner: comprobar `build_controller.gd`, `robot.scan` y el mapa.
- El jugador automático no necesita entrar: la historia no la pide. Su prueba es `sys_rifts.gd`, que baja una grieta entera por los dos caminos.
