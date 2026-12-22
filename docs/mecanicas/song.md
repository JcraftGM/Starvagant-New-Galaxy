# 8 · La canción de las ocho voces (`song`)

Cada eco guarda una frase de una melodía. De noche, cuando el enjambre ha pasado, RIKO se sienta en la piedra que brilla junto a la baliza, elige cuatro frases y decide quién toca cada una. La mezcla suena al momento, con la tripulación alrededor, y puede dejar un regalo para el día siguiente. Lleva menos de un minuto, solo se puede una vez por noche y nunca es obligatorio.

## Cómo se juega

- **28 ecos, 28 frases**: 10 de FRONDA y 6 de cada uno de los otros planetas. Cada frase tiene planeta y color de cielo (azul, mezcla, rosa o noche; siete de cada). Al encontrar un eco suena la suya.
- **Voces**: RIKO silba. Cada robot trae su instrumento: BRISA flauta de caña, KOBALT bombo, PIXEL teclado, ÓRBITA teremín, MUSGO bajo de tronco, CHATARRA banjo, VIGÍA trompa y LIRA arpa. Hasta dos por frase, así que en FRONDA se silba solo y las ocho voces a la vez piden la tripulación entera.
- **Componer**: pulsar una frase la pone en el hueco elegido y ya suena; pulsar a un robot lo pone a tocarla. «Al azar» rellena los cuatro huecos. «Tocar» es lo único que gasta la noche.
- **Ninguna mezcla está mal**: todas las frases comparten escala, tempo y duración, y cualquier combinación encaja.
- **Mezclas especiales**: no se anuncian. Al tocarlas quedan en el cuaderno, y desde ahí se pueden repetir.

| Mezcla | Qué deja al día siguiente |
|---|---|
| Cuatro frases del mismo planeta | +10 % de cosecha en ese planeta |
| Cuatro azules | paneles al 110 % |
| Cuatro rosas | cultivos al 110 % |
| Cuatro de mezcla | +30 s de Convergencia |
| Cuatro de noche | una oleada menos |
| Los dos de una pareja que se entiende | +10 de ánimo a los dos, en el momento |
| Las ocho voces | la canción final: viaja con el mensaje a Saily |

Un regalo dura un día y no se acumula: la canción siguiente lo sustituye. Quien toca gana además 3 de ánimo.

**El final.** Con las ocho voces tocadas alguna vez, la última mezcla de ese tipo acompaña la escena del nodo: entran dos robots en cada vuelta y sus notas se van por el rayo. Después suena entera «La canción de las ocho voces» (1:40, re mayor): el mensaje, la banda uno a uno, las cuatro frases elegidas con lo que contaba cada eco, y los créditos. Cada pulsación pasa a la parte siguiente. Sin ella, el final es el de siempre. Si algún día existe `assets/audio/music/credits_vocal.ogg` («Coordenadas»), suena en los créditos en los dos casos.

Todos los números están en `data/systems/song.json`. Son los del documento de propuestas y no se han probado con gente.

## Decisiones

- **La piedra que canta** es un objeto del mundo y no un edificio: no cuesta nada y busca sola un sitio libre junto a la baliza. Solo aparece con cuatro ecos.
- **Cuándo ha pasado el enjambre** lo dice `sky.swarm_over()` si esa función existe. Si no, basta con que lleve una hora de noche (`wait_h`).
- **Las parejas** son las de `data/systems/crew.json`. Si esa mecánica no está, se usan las de `song.json`, que son las mismas.
- Un robot con `duty` `"pilot"` o `"route"` está lejos y no toca. Los demás vienen todos, trabajen o vayan con RIKO, y al acabar vuelven a lo suyo.
- **Los nombres nuevos son provisionales** hasta que Inge diga: los de las 28 frases, los de los instrumentos y «la piedra que brilla».

## El código

- `scripts/systems/song.gd`: las reglas. `song_player.gd`: toca las voces a tiempo. `song_stage.gd` y `song_arms.gd`: la escena y las manos sobre cada instrumento.
- `scripts/ui/song_panel.gd` (componer y cuaderno) y `song_score.gd` (la partitura pequeña).
- `scripts/cinematics/song_ending.gd`: el final. `cinematic.gd` solo le pregunta.
- **Una mezcla** es una lista de cuatro huecos, `{"p": "fronda_1", "v": ["brisa", "musgo"]}`. Con `v` vacío, silba RIKO.
- **En la partida**, `Game.systems.song`: `sung` (día de la última), `gift` (`day` y `mixes`), `found` (cuaderno), `last`, `final` y `count`. Una partida de la 0.7.1 empieza con el cuaderno en blanco y todas sus frases.

Lo que otras mecánicas pueden usar:

- `systems.mult("harvest" | "solar" | "crop")`, y las sumas `systems.add("night_waves")` (−1) y `systems.add("mixed_seconds")` (+30), que valen durante todo el día siguiente y las lee el cielo.
- `Game.note("song", {voices, phrases, mixes, new})`, para que los robots lo comenten.
- `Sfx.hush(true, segundos)` calla la música de fondo sin tocar el volumen del jugador, y `Sfx.hush(false, segundos)` la devuelve.

## El sonido

Todo sale de `tools/audio/`, sin grabaciones:

```
cd tools/audio
python3 song.py                 # todo, menos de un minuto
python3 song.py brisa lira      # solo esas voces
python3 song.py base            # el fondo
python3 song.py final           # la canción entera (ocho_voces.ogg)
```

- `song_voices.py` son los instrumentos. `song.py` toca con cada uno las 28 frases de `song.json`, en 28 casillas de 9 s dentro de un solo archivo por voz.
- 72 pulsos por minuto, re menor pentatónico, dos compases por frase. Cualquier mezcla de cuatro queda entre −20,5 y −18,8 LUFS, como la música del juego. La canción entera, a −20.
- `song_player.gd` lanza las voces de cada vuelta en el punto exacto de su casilla. Entran de dos en dos dentro del margen de 0,1 s que lleva cada casilla, para no parar el hilo de audio. Grabado desde el juego, se separan como mucho 2 ms.
- **Si cambia una frase** en `song.json`, hay que volver a lanzar `song.py`. Lo que se ve en pantalla sale del mismo sitio.
- Ocupan 20 MB en `assets/audio/song/`.

Instrumentos y piedra: `python tools/blender/build_song.py assets/models`. Cada uno se modela donde lo sujeta su robot, y `HOLD` y `_hands()` de `song_stage.gd` dicen dónde van las manos.

## Pruebas

- `--sistema=song`: reglas, regalos, cuaderno, escena, guardado y final.
- `--sistema=song_shots --out=/tmp/x --only=stage8,panel --lang=es` (con pantalla o `xvfb`): capturas. Otras claves: `prompt`, `panel1`, `stage1`, `stage3`, `close`, `hands`, `book`, `beacon` y `end1` a `end5`.

## Para el tutorial

**Primera vez.** La primera noche en calma con cuatro ecos oídos. Suele ser en FRONDA, que tiene diez, y por eso esa primera vez RIKO silba solo. Hasta tener cuatro no hay nada en pantalla: ni piedra, ni sección en la baliza, ni línea en el transmisor. La fila bajo la batería solo sale el día que hay un regalo.

**Qué tiene que hacer.** Ir a la piedra que brilla (`song.stone_pos()`), pulsar E, elegir cuatro frases y pulsar «Tocar». La escena se salta con dos pulsaciones y el regalo no se pierde.

**En qué se va a equivocar.**

1. Ir de día, o antes de que pase el enjambre. La piedra solo responde de noche, y ahí el aviso de la tecla E dice qué falta. En la baliza se puede componer a cualquier hora como ensayo, pero «Tocar» está apagado y dice por qué.
2. Creer que hay una combinación correcta. No la hay; el panel lo repite.
3. No ver que un hueco sin robot lo silba RIKO.
4. Buscar un regalo cada vez. La mayoría de las mezclas no deja nada, y el panel dice «nadie sabe qué traerá mañana».
5. Querer tocar dos veces la misma noche.

**Avisos** (`Events.tutorial_event`):

| Aviso | Cuándo |
|---|---|
| `song:open` | abre la composición o el cuaderno |
| `song:sung` | termina una canción (la primera y todas) |
| `song:new` | descubre una mezcla especial |

**Condiciones de lección**: `sys:song:ready` (se puede tocar y aún no se ha hecho nunca), `voices` (ya ha tocado y tiene robots), `book` (hay algo en el cuaderno) y `robots_sang`.

**Botones** para `focus.button`, con `window` `song_panel`. El nombre del nodo sirve para buscarlos desde una prueba:

| `focus.button` | Nodo | Qué es |
|---|---|---|
| `song:phrase` | | la primera frase sin usar |
| `song:phrase:fronda_1` | `song_phrase_fronda_1` | una frase concreta |
| `song:slot:1` | `song_slot_1` | un hueco, del 1 al 4 |
| `song:voice` | | el primer robot libre |
| `song:voice:brisa` | `song_voice_brisa` | un robot |
| `song:listen` | `song_listen` | escuchar o parar |
| `song:sing` | `song_sing` | tocar |

El `press` del jugador automático busca el botón por su texto, y las frases llevan partitura en vez de texto: para una práctica guiada hay que pulsarlas por el nombre del nodo.

**Lección escrita**: `song`, la única. Las mezclas especiales no se explican. La lección `echo` se queda corta: no dice que cada eco guarda una frase.
