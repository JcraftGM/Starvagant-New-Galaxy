# Mecánicas: cómo se añade una sin pisar a las demás

Las ocho mecánicas nuevas (22-dic) se construyen en hilos distintos y a la vez. Este documento es el contrato entre ellos: qué archivo es de quién, por dónde se engancha cada mecánica y cómo se prueba. Qué hace cada una y con qué números: el documento «Ocho propuestas de mecánicas para New Galaxy» (https://claude.ai/artifact/9QEftZ6F57hb4PG52UQUad).

## Una mecánica, un archivo

`scripts/systems/<id>.gd` hereda de `GameSystem` (`game_system.gd`) y rellena solo las funciones que necesita. `systems.gd` crea las que existan, en el orden de `ORDER`, y reparte entre ellas las preguntas del mundo, la colonia, RIKO y la interfaz. **No hace falta tocar esos archivos comunes para enganchar una mecánica.**

| id | Mecánica | Hilo | Archivos que son suyos |
|---|---|---|---|
| `sky` | 1 El cielo manda | A | `sky.gd` y `sky/`, `creature.gd`, `clock.gd`, energía de `colony.gd` (`_tick_power`, `lit`), farola y batería en `buildings.json` |
| `light` | 5 Luz capturada | A | `light.gd` y `light/`, con las doce salas |
| `search` | 2 Las piezas se buscan | B | `search.gd`, `part_marker.gd`, escáner de `robot.gd` (`scan`), `show_scan`, `_update_scan` y `_update_markers` de `hud.gd`, `_spot` y `_part` de `guide.gd` |
| `crew` | 4 Tripulación | C | `crew.gd`, `companion.gd`, `companions_panel.gd`, `robots.json`, `_create_robot` de `world.gd`, sección de la Fábrica |
| `economy` | 3 Economía con decisiones | D | `economy.gd`, `building.gd`, el resto de `buildings.json`, `recipes.json`, `items.json`, `add_item` de `game.gd`, `inventory_panel.gd` |
| `routes` | 7 Rutas entre mundos | D | `routes.gd` |
| `song` | 8 La canción | E | `song.gd`, `song_*.gd`, `song_panel.gd`, `song_score.gd`, `tools/audio`, `assets/audio/song`, la escena final de `cinematic.gd` y `song_ending.gd` |
| `rifts` | 6 Grietas | F | `rifts.gd` y lo de dentro de las grietas |

Lo que no está en la tabla es común: cambios pequeños, en una función concreta y sin reordenar ni reformatear lo demás. Si una mecánica necesita un enganche que no existe, se añade a `GameSystem` y a `systems.gd` con el mismo estilo (una función vacía en la base y un reparto) y se apunta aquí.

Cada mecánica trae además:

- `data/systems/<id>.json`: sus números. Se leen en `cfg`. En el código no quedan números de equilibrio.
- `data/lessons/<id>.json`: sus lecciones, `{"lessons": [...]}` con los mismos campos que `data/lessons.json`.
- `tools/i18n/m_<id>.py`: sus textos en los seis idiomas (ver más abajo).
- `tools/test/sys_<id>.gd`: su prueba.
- `docs/mecanicas/<id>.md`: cómo funciona y qué se decidió, en una página.

## Lo que ofrece GameSystem

Todo está comentado en `scripts/systems/game_system.gd`. Resumen:

- **Vida**: `setup()` con el mundo montado, `tick(delta)`, `save()` antes de guardar.
- **Estado**: `state` se guarda con la partida; `here`, uno por planeta. Son diccionarios que pasan por JSON: al volver a leer, los enteros son decimales y las claves, texto.
- **Reglas**: `provides()` dice qué nombres cambia; `mult(what, who)` los multiplica y `add(what, who)` los suma. Lo que pregunta el juego hoy:

| Nombre | `who` | Qué cambia |
|---|---|---|
| `machine` | edificio | ritmo de trabajo (`building.pace`) |
| `use` | edificio | consumo |
| `solar` | edificio | energía de los paneles |
| `light_range` | edificio | alcance de farolas y baliza |
| `crop` | edificio | crecimiento del invernadero |
| `harvest` | `{k, id, by_player, phase}` | cantidad cosechada (los decimales son probabilidad) |
| `crew` | robot | eficiencia de un compañero |
| `move_speed` | nada | velocidad de RIKO |
| `wild` | nada | chispas sueltas que buscan a RIKO de noche; 0 las quita |
| `price_buy`, `price_sell` | objeto | precios del puesto de trueque (0,9 en compra es un 10 % más barato; CHATARRA los mejora) |
| `route_risk`, `route_load` | robot que pilota | riesgo y carga de una ruta |
| `drain` (suma) | nada | consumo extra de la red, por segundo |
| `night_waves` (suma) | nada | oleadas de más o de menos esta noche (la lee `sky.gd`) |
| `mixed_seconds` (suma) | nada | segundos reales que se alarga la Convergencia (la lee `sky.gd`) |

- **Parar un edificio**: `stops(b)`; mientras sea verdad no gasta ni trabaja. `guide_blocked` dice cómo ponerlo en marcha.
- **Luz**: `lights(pos)` dice si hay una luz propia que aleja a las chispas.
- **Pulso**: `on_pulse(from)` avisa cuando RIKO lanza uno. Alcanza `robot.PULSE` metros (8,5).
- **Red eléctrica**: `grid_sources()` devuelve lo que reparte energía sin ser un edificio: `[{pos, range}]`. Un poste se puede enganchar ahí, y al construirlo se ve con el mismo círculo azul. `own_grid(b)` dice qué postes ya están en una de esas redes y no tienen que llegar a la baliza.
- **Convergencia**: `convergence_events()` ofrece acontecimientos; `sky.gd` elige uno al día.
- **Sitios del mundo**: `sites(taken)` devuelve lo que da `place(...)`: un claro, allanado o no, que se despeja y donde no se construye. Se recuerda con la partida.
- **Que no se atraviese**: `world.solids.append(Vector3(x, z, radio))` pone un estorbo redondo; `world.decks.append({"a": Vector3, "b": Vector3, "w": ancho, "arc": lo que sube en medio})`, una pasarela por la que se camina por encima del agua. Con `a` igual a `b` es un disco de `w` metros de ancho: un escalón o un rellano.
- **Tecla E**: `interaction(pos, facing)`. Gana lo que esté más cerca entre mecánicas, edificios y cosas. Con `hold`, usa la barra de cosecha.
- **Interfaz**: `draw_map`, `map_legend`, `draw_radar`, `station_section`, `building_status`. En `setup()`: `world.hud.status_box` admite filas propias bajo la batería y `world.hud.add_action(...)`, botones en la barra. `world.hud.parts["nombre"] = control` deja que una lección lo ilumine.
- **Otras teclas**: `world.hud.also(tecla, texto, color)` pone encima de la indicación de E otra tecla que sirve aquí. Hay que repetirlo mientras valga y admite varias a la vez. Para hacer algo con una tecla propia y su barra, `world.player.start_act({pos, hold, act, …})`, con la misma forma que `interaction` (`during`, si hace falta algo mientras dura, y `anim`).
- **Robots**: `Game.set_duty(id, "follow" | "pilot" | "song" | "")` saca a un robot de la colonia; mientras lo tenga, lo mueve la mecánica que responda en `companion_tick`. A los que pilotan los lleva `routes.gd`, y solo ofrece como pilotos a los que no tienen encargo.
- **Misiones y guía**: `objective_value`, `objective_label` y `guide_objective` para tipos de objetivo nuevos y para lo que abre la mecánica (`{"t": "unlock", "v": "<marca>"}`: cómo se consigue una receta o un edificio con esa marca en `unlock`); `guide_spot` para lo que está escondido; `guide_blocked`, si la mecánica puede parar un edificio.
- **Misiones propias**: `quests()` devuelve las que están en marcha (`{id, owner, name, color, def}`, con `def.sys` y textos ya traducidos en `title` y `desc`) y `quest_done(quest)` cobra al cumplirse. Los encargos de `economy` son así.
- **Al construir**: `place_hint(id, pos)` añade una línea `{text, color}` bajo el fantasma del edificio.
- **Viajar**: `travel_block()` devuelve `{text, secs}` mientras no se pueda cambiar de planeta. Lo respetan los botones de la baliza y la guía, que espera.
- **Lecciones**: la condición `sys:<id>:<lo que sea>` llega a `check()`. `--tutocheck` avisa si una lección pregunta algo a lo que `check()` no responde.
- **Prácticas**: `guide_practice(what, guide)` da los pasos de la primera vez que se usa la mecánica; cuándo empieza y cuándo queda aprendida está en `data/practices.json` (ver `TUTORIALES.md`).

Fuera de `GameSystem`:

- **Guardar recursos**: `Game.add_item(id, n, pos, always)` devuelve lo que ha entrado. Hay un tope, `Game.storage`, y lo que falta para llegar a él es `Game.room(id)`. Los premios y las compras pasan `always` y entran siempre.
- **Señalar un botón**: en un panel hecho sobre `WindowBase`, `_mark(boton, "nombre")` lo hace visible para `focus.button` de la guía y para el jugador automático.
- **Pinturas**: `Models.paint(grupo, color)` con los grupos `riko`, `bld` y `ship` cambia el naranja de todos los modelos de ese grupo.
- **Banderas**: `depot` se pone al acabar los primeros pasos, en cualquier modo de guía. Sirve de `"unlock"` para lo que no debe salir antes.
- `Game.note(what, data)` apunta algo que ha pasado y avisa con `Events.happened`; `Game.last_fact(what)` lo recuerda. De ahí salen las frases de los robots. Nombres usados: `night` (balance del amanecer), `light` (luz usada), `room` (sala resuelta), `rift`, `route`, `song`, `trip` (paseo con un robot), `robot` (uno nuevo despierta), `part` (pieza de la nave recuperada), `spot` (sitio de la tripulación abierto), `post` (sonda reparada), `order` (encargo cobrado: `{kind, by}`). `route` lleva `{robot, ship, zone, hours, ok}`; la frase del piloto al volver la dice ya `routes.gd`.
- `Game.world.systems.get_system("light")` da otra mecánica o `null` si esa versión no la trae. Preguntar siempre por `null`: así cada rama funciona sola.
- **Lugares cerrados** (`world.interior`): un nodo montado a partir de `x = 2000` (`INSIDE_X` en `world.gd`) con `height_at`, `is_liquid_at`, `resolve_collision`, `nearest_thing` y `guide_step`. Se entra con `world.enter_interior(nodo, punto)` y se sale con `leave_interior()`. La colonia sigue funcionando; dentro no hay sol, rover ni chispas sueltas, y si se guarda, la partida vuelve a la entrada. Dentro no se abren el mapa ni la construcción y el escáner no funciona. Si el nodo tiene `dress(day_cycle)`, pone su propia luz después de la del día; con `audio()`, su música y su ambiente (`[música, ambiente]`); y con `pulse_blocked()`, puede dejar a RIKO sin pulso. Da luz de frasco con `light_source(pos)` y la recibe con `light_goal(color)` (ver `mecanicas/light.md`). Con `radar_range`, el radar usa esos metros. Para que la cámara encuadre el sitio entero en vez de seguir a RIKO, `camera_rig.focus = nodo` (y `null` al salir).
- **Mejoras A o B**: `"modes"` en `data/buildings.json` (`cost`, `unlock` y lo que cambia: `light`, `use`, `speed` o campos propios que se leen con `building.mode_value`). El panel y el guardado ya están hechos; los textos son `mode_<edificio>_<mejora>` y `..._desc`.
- **Callar la música de fondo**: `Sfx.hush(true, segundos)` la baja sin pararla y sin tocar el volumen que eligió el jugador; `Sfx.hush(false, segundos)` la devuelve, y `Sfx.still()` la para del todo. Va por un canal propio, «Score», dentro de «Music»; lo que suene en «Music» se sigue oyendo.
- **Qué da cada cosa según la luz**: `Kinds.opens(tipo, luz)`, y `world.harvest(cosa, mult, jugador, luz)` para cosechar como si fuera otra hora.

## Teclas

Ocupadas: WASD y flechas, E, Mayús, Q, R, B, Tab e I, M, J, Espacio, F, V, Esc, C, X, F1 y H, G (la guía), N (rutas), Intro. Reservadas: T soltar luz, Z guardar luz y 1 a 5 elegir frasco (`light`); botón derecho, enviar al robot que acompaña, y mantenido, su rueda (`crew`). Libres: K, L, O, P, U, Y.

## Textos

`tools/i18n/m_<id>.py` lleva un diccionario `S6` con las seis lenguas en este orden: español, inglés, chino, portugués, coreano y japonés. Puede llevar también `ARTICLES` (nombres con artículo para la guía, solo en español, inglés y portugués) y `NEED` (claves que el código compone y `build.py` no ve). Si repite una clave antigua, la sustituye en los seis idiomas.

`cd tools/i18n && python3 build.py` genera `localization/*.json` y tiene que acabar en `faltan: 0`. **Esos JSON no se fusionan a mano**: si dos ramas chocan ahí, se coge cualquiera de las dos y se vuelve a lanzar `build.py`.

## Guía y jugador automático

El juego tiene que poder terminarse haciendo solo lo que dice la guía. Un paso nuevo usa los tipos que el jugador automático ya sabe hacer:

- `act:<algo>` con `pos`: ir y pulsar E sobre lo que ofrece `interaction`.
- `key:<algo>` con `action`: pulsar una tecla.
- `press:<algo>` con `window` y `focus.button`: un botón de una ventana.
- Los de siempre: `move`, `grab`, `make`, `wait`… (ver `tools/test/tutorial_bot.gd`).

Si hace falta otro, se le enseña en `bot_step(step, bot)` de la mecánica. Sin eso, la prueba acaba en «paso desconocido».

## Pruebas

```
godot --headless --fixed-fps 20 --path . -- --sistema=<id>          # la de la mecánica
godot --headless --fixed-fps 20 --path . -- --sistema=base          # los enganches comunes
godot --headless --fixed-fps 60 --path . -- --tutocheck             # lecciones y tarjetas
godot --headless --fixed-fps 20 --path . -- --sistema=practicas     # las prácticas guiadas, una a una
godot --headless --fixed-fps 20 --path . -- --jugador=metas         # la guía, para todo
godot --headless --fixed-fps 20 --path . -- --jugador=act1 --ritmo=2.5 --seed=7
godot --headless --fixed-fps 20 --path . -- --jugador=robots
godot --headless --fixed-fps 20 --path . -- --jugador=piezas --seed=7   # busca las seis piezas andando
godot --headless --fixed-fps 20 --path . -- --smoke
godot --headless --fixed-fps 20 --path . -- --jugador=todo --seed=1234   # 8 min, la historia entera
```

Las pruebas guardan partida en `user://`. Para lanzar varias a la vez, cada una con su carpeta: `XDG_DATA_HOME=/tmp/run/uno godot …`.

`tools/test/sys_test.gd` es la base de las pruebas de mecánicas: `ok`, `near`, `seconds`, `until`, `hour`, `give`, `build`, `move`, `press`, `reload` (guardar y volver a entrar) y `travel`. Un error del motor también cuenta como fallo.

## Ramas y orden de integración

Cada hilo sale de `claude/project-thread-rpitej`, trabaja en su rama y abre su PR hacia la rama de desarrollo. «Construir Starvagant New Galaxy» integra en este orden: A, B, C, D, E, F. Quien integra después resuelve los choques; en los archivos comunes suelen ser dos añadidos seguidos, y se quedan los dos.

Reglas que no cambian: nada se abarata, la guía llega hasta el final, los textos en seis idiomas, las partidas guardadas de 0.7.1 siguen funcionando y MySpaceTrave no se toca.
