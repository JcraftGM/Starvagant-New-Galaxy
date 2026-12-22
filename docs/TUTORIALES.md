# Tutoriales

Cómo enseña a jugar New Galaxy, por qué se hace así y cómo ampliarlo cuando cambie el juego.

## La idea

Se aprende jugando la historia de verdad, no en un nivel aparte. Hay tres ayudas y cada una hace un solo trabajo:

| Ayuda | Responde a | Cuándo está |
|---|---|---|
| **Guía** (panel del objetivo, marcador dorado y brillo en las ventanas) | ¿Qué hago ahora, con qué tecla y dónde? | Siempre en los primeros pasos. Después se esconde y se pide con **G** |
| **Lecciones** (tarjeta corta a la izquierda) | ¿Qué es esto nuevo? | La primera vez que aparece cada cosa, durante todo el juego |
| **Ayuda** (F1) | ¿Cómo era aquello? | Siempre: controles y lecciones ya vistas, para releerlas |

SOLA y RIKO cuentan el porqué en los diálogos; nunca dictan teclas.

Reglas que conviene respetar:

1. **Una idea por tarjeta**, en 34 palabras como mucho (90 caracteres en chino, coreano y japonés). `build.py` avisa si alguna se pasa.
2. **Nada bloquea.** Ninguna tarjeta para el juego ni obliga a pulsar «vale».
3. **Se explica cuando hace falta**, no antes. Lo peligroso (la noche, quedarse sin batería) se avisa justo antes.
4. **La ayuda se va apagando.** Primero cada paso; luego solo si se pide; si alguien lleva mucho rato sin avanzar, el juego se la ofrece una vez.
5. **La recompensa sirve para el paso siguiente.** Cada misión de los primeros pasos deja en la mano lo que pide la próxima.
6. **Todo se puede saltar y todo se puede volver a ver.**
7. **Los números salen de los datos**, no de los textos (`Lessons.facts()`), para que no se queden viejos al ajustar el equilibrio.

## Primeros pasos

Son las ocho misiones de FRONDA marcadas con `"act1": true` en `data/quests.json`:

| Misión | Enseña |
|---|---|
| Despertar | Andar y usar **E** |
| Manos a las pinzas | Recoger |
| Un techo propio | Construir dentro de la red de energía |
| Piernas más rápidas | Fabricar, y que lo fabricado se nota enseguida (+15 % de velocidad) |
| Antes de que anochezca | Energía y luz, antes de la primera noche |
| Señales en el bosque | Escanear y seguir la señal hasta una pieza de la nave |
| Metal de verdad | Una cadena de dos pasos: mineral, Refinería, placas |
| Que trabaje sola | La primera máquina que recoge sin nadie |

Terminan ahí porque ya se ha vivido una vuelta completa del juego y lo que queda es una meta grande y visible: las seis piezas que faltan para despegar. Entonces sale la tarjeta de fin y la guía se esconde.

La interfaz se va destapando a la vez (`PARTS` y `_revealed` en `tutorial.gd`): al empezar solo se ven el reloj, la batería y el objetivo.

Quien juega elige al empezar (y cuando quiera en Opciones o en F1): **Guía completa**, **Solo consejos** o **Sin ayudas**.

## Piezas

| Archivo | Qué hace |
|---|---|
| `scripts/ui/tutorial.gd` | Coordina todo: modos, G, qué misión se guía, cuándo se ofrece ayuda, qué parte de la interfaz se ve |
| `scripts/tutorial/guide.gd` | Calcula el siguiente paso de **cualquier** misión mirando la partida y los datos |
| `scripts/tutorial/guide_marker.gd` | Marcador, flecha en el borde, aro en el suelo y foco sobre la interfaz |
| `scripts/tutorial/lessons.gd` + `data/lessons.json` | Cuándo sale cada lección |
| `scripts/tutorial/lesson_card.gd` | La tarjeta |
| `scripts/tutorial/summary_card.gd` | Fin de los primeros pasos y «¿Por dónde íbamos?» al volver tras seis horas o más |
| `scripts/ui/help_panel.gd` | Ayuda F1 |
| `tools/i18n/s_tut.py`, `tools/i18n/s_lessons.py` | Textos en los 6 idiomas |

El estado se guarda en la partida (`Game.guide_state`). Las partidas guardadas con versiones anteriores se adaptan solas: no repiten misiones y dan por sabido lo que ya se ha vivido.

## Ampliarlo

**Una misión, un edificio, una receta o un recurso nuevos.** Normalmente no hay que tocar la guía: deduce la cadena (tener, fabricar, construir, recolectar, escanear, viajar) de `data/*.json` y de `scripts/world/kinds.gd`. Solo hacen falta los textos con artículo (`a_bld_…`, `a_thing_…`), y `build.py` dice cuáles faltan.

**Un tipo de objetivo nuevo.** Se añade en `_objective()` de `guide.gd` (qué paso toca) y en `Quests.objective_value()` (cuánto se lleva).

**Una misión de aprendizaje en mitad de la historia.** Con `"act1": true` cuenta en los primeros pasos. Con `"early": true` se la saltan las partidas guardadas que ya habían pasado ese punto.

**Una mecánica nueva.** Lleva su lección:

1. En `data/lessons.json`: `id`, `topic` (survive, colony, explore, robots, travel), `icon` y `when` (cuándo sale). Si hay que practicarla, `done` y `keys`. Las condiciones disponibles están en `check()` de `lessons.gd`, y sus campos, al principio de ese archivo.
2. En `tools/i18n/s_lessons.py`: `title`, `text`, `do` si pide hacer algo y `more` para el detalle que solo se ve en F1.
3. Si la señal no existe todavía: `Events.tutorial_event.emit("mi_señal")` donde ocurra, y `"when": ["did:mi_señal"]`.

**Textos.** `cd tools/i18n && python3 build.py`. Tiene que terminar con `faltan: 0`.

## Comprobarlo

Ninguna necesita pantalla, salvo las capturas.

| Qué | Orden (`godot --headless --path . --fixed-fps 20 -- …`) | Tarda |
|---|---|---|
| Lecciones: condiciones, iconos y que quepan en los 6 idiomas | `--tutocheck` | 3 s |
| Que la guía sepa llegar a cualquier edificio, receta u objetivo | `--jugador=metas` | 3 s |
| Primeros pasos, al ritmo de alguien que empieza | `--jugador=act1 --ritmo=2.5 --seed=7` | 30 s |
| Misiones de los ocho robots | `--jugador=robots` | 35 s |
| Buscar las seis piezas con reto, andando de verdad | `--jugador=piezas --seed=7` | 1 min |
| Un planeta suelto (con `--vacio` se llega sin nada) | `--jugador=todo --planet=ceniza` | 1 min |
| Toda la historia de un tirón | `--jugador=todo --seed=1234` | 8 min |

El jugador automático (`tools/test/tutorial_bot.gd`) no sabe nada del juego: lee el paso que enseña la guía y hace solo eso. Si se atasca, la guía está mal. Termina con `BIEN` o `MAL` y cuenta minutos, palabras leídas y veces que la guía ha dudado.

Capturas de todo lo que enseña, en el idioma que sea:

`godot --path . --rendering-method gl_compatibility --resolution 1600x900 --fixed-fps 10 -- --tutoshots=/tmp/t/es --lang=es [--solo=inicio,leccion]`
