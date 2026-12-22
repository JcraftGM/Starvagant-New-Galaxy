# 5 · Luz capturada

La luz del cielo se guarda en frascos y se gasta donde haga falta: abre una flor de noche, hace trabajar el doble a una máquina, espanta a las chispas y enciende las lámparas de las salas urianas. Cada sol da una luz con carácter propio, así que la hora del día deja de ser algo que se espera y pasa a ser algo que se lleva encima.

## Los frascos

Con la Linterna de cristal aparecen tres frascos junto a la batería. **Z** guarda la luz que haya (dos segundos bajo el cielo, algo menos de uno si es de una chispa), **T** la suelta y **1 a 5** eligen frasco. No gasta batería.

| Luz | De dónde sale | A una cosa del mundo | A un edificio | Con chispas cerca |
|---|---|---|---|---|
| Azul | ALFA, de 0 a 7 | Cristal cerrado: sus dos cristales de día | Panel solar: a pleno sol un minuto | Las frena en 13 m durante 15 s |
| Rosa | OMEGA, de 10 a 17 | Flor cerrada: sus dos pólenes | Invernadero o Cultivo: crece al doble aunque no sea hora | Las junta en un punto 16 s |
| Mezclada | Convergencia, de 7 a 10 | El doble de lo que dé cualquier cosa que vuelva a crecer | Cualquier máquina: ritmo doble un minuto | Una chispa acompaña a RIKO 90 s y las demás no se acercan |
| De noche | Una chispa, a menos de 8 m | Seta: madura al momento | Batería o Baliza: 40 de energía | RIKO deja de verse 12 s |

La indicación de T dice siempre lo que va a pasar antes de gastarla. Si no hay nada que hacer con esa luz, el frasco no se vacía.

## Las salas de luz

Tres puertas urianas por planeta, a unos 100, 170 y 250 m de la colonia. Una puerta se abre con la luz que pide: cada gema encendida se queda encendida, así que se puede traer de una en una. Detrás hay una sala sobre la niebla, con un cristal al final. Son doce, hechas a mano. Cada trío enseña una idea, la complica y le da la vuelta.

| Sala | Pide | Idea |
|---|---|---|
| f1, f2, f3 (FRONDA) | azul · azul y rosa · mezclada | El azul tiende un puente que se va con él; el rosa hace crecer raíces que se quedan; las dos cosas a la vez |
| c1, c2, c3 (CENIZA) | rosa · azul y rosa · mezclada | Dos colores abren una puerta; un reloj sube y baja las losas; un reloj que solo anda cuando se le da luz |
| n1, n2, n3 (NÁCAR) | azul · azul y rosa · mezclada | Un haz y un espejo; el mismo haz con dos colores; un cristal que parte la mezcla en dos |
| u1, u2, u3 (UMBRA) | noche · noche y rosa · las cuatro | La noche apaga una barrera y levanta otra; una lámpara con tres respuestas; las cuatro luces, cada una en su sitio |

**Reglas dentro.** Se entra con los frascos vacíos y al salir se recuperan tal como estaban. Las luces de la sala no se gastan: Z las coge de una lámpara, T las deja, y dar luz a una lámpara encendida cambia una por otra. El aro de cada lámpara dice qué luces le sirven y la hilera de puntos, a qué llegan. No hay tiempo límite ni enemigos. Si el suelo desaparece, RIKO vuelve a la última piedra firme sin perder nada, y una luz que sostiene el suelo que se pisa no se deja coger.

**Atascarse.** No se puede: la prueba recorre todos los estados de las doce y desde todos se llega al final. Salir por el arco empieza la sala de nuevo. Con G, la guía dice adónde hay que llegar y repite la inscripción; tras 25 s sin tocar nada señala el paso siguiente, calculado con la sala tal como está.

**Un robot ayuda.** Si entra alguno con RIKO, la luz llega una losa más lejos, y varias salas se acortan (c3 pasa de once pasos a siete). A solas también salen todas. Si el robot se queda al otro lado de un hueco, al segundo y medio salta junto a RIKO.

**Premios.** Monedas y material raro del planeta, de 12 monedas en la primera a 60 en la última. La puerta de una sala resuelta aleja a las chispas y recarga a RIKO. Con tres salas, el Taller aprende a hacer dos frascos más. Con las tres de un planeta, SOLA cuenta para qué las usaban los urianos.

## Cómo se dibuja un mapa

En `data/systems/light_rooms.json`. Cada letra es una casilla de 2 m; el norte de la sala queda arriba.

| Letra | Qué es |
|---|---|
| `.` `@` `*` | suelo, entrada, pedestal |
| `#` | muro |
| Mayúscula | una lámpara: `{"has": luz al empezar, "beam": "^v<>" si dispara, "cage": solo admite noche, "wants": luz que pide}` y, por cada grupo que mueve, `"<letra>": "bridge" \| "root" \| "barrier" \| "shade"` |
| Minúscula | un grupo de casillas que mueve una lámpara, una puerta (`doors`) o un reloj (`clock`) |
| Cifra | un espejo que se gira (`mirrors`), uno fijo (`fixed`) o el prisma (`prism`) |

`bridge` se pisa con azul; `root`, para siempre en cuanto llega rosa; `barrier` se apaga de noche y `shade` se levanta de noche. Una puerta pide la mezcla o los dos colores entre sus lámparas; la de `all`, a cada una la suya. Un reloj con `every` da un paso cada tantos segundos y con `crank`, uno por cada luz que recibe su lámpara.

Después de tocar un mapa: `--sistema=rooms --planet=<planeta>` demuestra que tiene solución, que nadie se queda encerrado y lo juega entero. Con `--sistema=rooms_guia` se resuelve haciendo solo lo que dicen las pistas, y se comprueba que las teclas sirven con RIKO pegado a cada lámpara.

## Dónde está cada cosa

- `scripts/systems/light.gd`: frascos, llenar y soltar, lo que hace cada luz. `light/glow.gd`: la luz cuando se ve. `scripts/ui/flasks_row.gd`: los frascos en pantalla.
- `scripts/systems/light/rooms.gd`: las puertas, abrirlas, entrar y salir, premios, mapa.
- `scripts/systems/light/room.gd`: la sala por dentro. `logic.gd`: las reglas y la solución, sin nada que se vea. `decor.gd`: lo que la rodea, con los colores de cada planeta.
- `data/systems/light.json` y `light_rooms.json`: números y mapas.
- `shaders/light_*.gdshader`: puentes, haces, cortinas, hileras de puntos y niebla.
- Modelos: `tools/blender/build_light.py`. Sonidos: `tools/audio/sfx_light.py`; música y ambiente, `light_room.py`. Textos: `tools/i18n/m_light.py` y `m_rooms.py`.
- Pruebas: `--sistema=light`, `--sistema=rooms` y `--sistema=rooms_guia` (con `--sala=c2`, solo una; con `--pasos`, cuenta cada paso). Capturas: `sys_light_fotos.gd` y `sys_rooms_fotos.gd`.

## Lo que ofrece a las demás mecánicas

- `light.open_lock(pos, colores)`: verdad si se ha soltado cerca una luz de las que pide un cierre. Hay que preguntarlo mientras el cierre esté delante: así T ya ofrece abrirlo.
- `light.flasks()`, `light.has()`, `light.color()`: lo que lleva RIKO.
- Un lugar cerrado puede dar luz con `light_source(pos)` y recibirla con `light_goal(color)`; sin esas funciones, dentro no se puede usar.
- `Game.note("light", {color, what})` al soltar una luz fuera, y `Game.note("room", {room, planet, moves, done})` al resolver una sala por primera vez (`done`, cuántas van en ese planeta).

## Qué se decidió y por qué

- **Primero se ve lo que pasará.** Ninguna luz se gasta en balde ni por sorpresa. Es lo que permite probar cosas.
- **Las luces de la sala no se consumen.** Un puzle que se puede romper obliga a tener miedo; este se puede tocar.
- **Dentro se empieza sin nada.** Así cada sala tiene una sola solución de partida y no depende de lo que se traiga.
- **La inscripción de cada sala es su pista**, no un adorno: dice la regla con otras palabras.
- **La ayuda es de verdad.** No es un texto fijo: resuelve la sala desde donde estés y dice también dónde ponerse, porque quitar una luz desde el lado equivocado deja sin puente.
- **Los relojes avisan**: durante el último segundo de cada paso tiemblan las losas que se van a hundir.
- **La última sala es la única que usa las cuatro luces**, con once lámparas. Se resuelve en catorce pasos.

## Para el tutorial

**Primera vez.** Los frascos aparecen al fabricar la Linterna de cristal. La primera puerta la marca SOLA en cuanto se tiene la linterna, y dice a cuántos metros está. La primera sala, f1, solo tiene azul, tres lámparas y dos puentes.

**La guía ya sabe llevar.** A quien quiera los dos frascos de más, G le señala la puerta sin resolver más cercana de las que se pueden abrir ya, qué luz le falta y cuántas salas lleva; dentro, G es la ayuda de la sala. La primera vez que hay una puerta a la vista y luz para abrirla, la guía sale sola (práctica `door`) y acompaña hasta dar luz a la primera lámpara.

**Qué tiene que hacer.** Guardar luz con Z bajo el cielo, soltarla con T sobre algo que la pida. En la puerta: traer el color que dice la indicación y soltarlo delante. En la sala: coger el azul de la primera lámpara, dárselo a la segunda, cruzar, volver a cogerlo desde el otro lado y dárselo a la tercera.

**En qué se va a equivocar.**

- Buscar la luz a deshora: el azul solo está hasta las 7 y el rosa, de 10 a 17. De noche hace falta una chispa.
- Moverse mientras se llena el frasco: se cancela.
- En f1, quitar el azul antes de cruzar. No pasa nada, pero el puente se va.
- No ver que se puede coger la luz desde el otro lado del hueco: llega a tres losas.
- En c2, cruzar cuando las losas ya tiemblan. Cae y vuelve sin perder nada.
- En los espejos, girar antes de encender: sin haz no se ve adónde mira.

**Avisos** (`Events.tutorial_event`):

| Nombre | Cuándo |
|---|---|
| `light_fill`, `light_fill:<luz>` | se llena un frasco |
| `light_use`, `light_use:<qué>` | se suelta una luz: `open`, `ripe`, `tap`, `double` (cosas), `solar`, `crop`, `machine`, `charge` (edificios), `slow`, `lure`, `hide`, `ally` (chispas), `lock`, `gem`, `lamp` (cierres, puertas y salas) |
| `light_door:gem`, `light_door:open` | se enciende una gema; se abre la puerta |
| `light_room:enter`, `light_room:leave` | se entra; se sale |
| `light_room:take`, `light_room:give`, `light_room:turn` | se coge luz de una lámpara; se da; se gira un espejo |
| `light_room:won` | se resuelve una sala por primera vez |

**Condiciones** para lecciones: `sys:light:has`, `full`, `used`, `goal`, `source`, `spark`, `useful` (hay cerca algo a lo que le sirve una luz de los frascos), `door` (hay una puerta a menos de 12 m), `ready` (hay una a menos de 40 m que se puede abrir ya) y `room` (RIKO está dentro de una sala).
