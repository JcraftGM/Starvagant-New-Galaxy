# 4 · Tripulación (`crew`)

Un robot sale de la colonia con RIKO, obedece a lo que se le señala y hace en el mundo algo que nadie más sabe hacer. A cambio, su tarea se queda sin hacer. Un sitio al principio; dos al llegar a NÁCAR.

## Cómo se juega

- **Ven conmigo**: clic derecho sobre un robot, su ficha (C) o hablando con él (E). Va al lado de RIKO, medio paso por detrás; PIXEL va por delante. En el rover, uno en el asiento de atrás y otro de pie en la cola. Si se queda lejos, aparece al lado.
- **Señalar**: un toque del botón derecho manda al robot más indicado de los que van a lo que haya ahí: abrir un sitio, recoger una cosa o solo ir y esperar. Manteniéndolo sale la **rueda**: ven conmigo, trabaja aquí, espera, vuelve a casa. Sobre un robot, la orden es solo para él.
- **Elegir a quién despertar**: la Fábrica enseña tres núcleos con una frase y su talento. Los otros dos vuelven al montón.
- **Peticiones** (dos por robot): traer algo, salir lejos juntos, construir o hablar con otro. No caducan; dan 25 de ánimo y un regalo.
- **Parejas**: cuatro se entienden (+15 % los dos) y dos chocan (−10 %), fuera o trabajando a la vez en la colonia. No se avisa: se descubre cuando hablan entre ellos.
- **Frases que saben qué pasó**: la noche, una pieza recuperada, una salida larga, un compañero triste. Cada robot comenta cada hecho una vez.

## Talentos y sitios

| Robot | Siempre que va | Sitio que abre |
|---|---|---|
| BRISA | cruza el agua planeando | `islet`, `nest`: trae ella la caja |
| KOBALT | | `rockfall` (caja) y `tunnel` (atajo de ida y vuelta) |
| PIXEL | marca ecos, núcleos y sitios a 60 m | |
| ÓRBITA | un circuito más por sonda, y marca un sitio | `machine`: luz, recarga y marca los ecos, núcleos y sitios que haya a 130 m |
| MUSGO | | `roots` (puente a un islote) y `garden`: cosecha diaria |
| CHATARRA | +1 chatarra por resto; compra a 0,85 y vende a 1,15 | |
| VIGÍA | luz de 14 m que aleja a las chispas | `sparks` |
| LIRA | hasta 5 chispas dejan de picar y alumbran | `sparks` |
| cualquiera | | `buried`: solo en CENIZA, a menos de 50 m de la llegada |

**Nada se cierra a quien juega sin robots**: todos los sitios se abren también a solas, con más tiempo, batería o material, y las cajas dan entonces entre la mitad y el 60 %. Donde no hay agua que cruzar, `islet` pasa a ser `nest` y `roots`, `garden`.

Todos los números están en `data/systems/crew.json`. Salen del documento de propuestas y no se han probado con gente: habrá que ajustarlos jugando.

## El código

- `scripts/systems/crew.gd`: quién va, órdenes, movimiento y talentos. `crew/spots.gd` y `crew/spot.gd`: los sitios. `crew/talk.gd`: frases, parejas y peticiones.
- `scripts/ui/crew_wheel.gd` (rueda), `crew_row.gd` (fila bajo la batería), `crew_offer.gd` (la Fábrica), `talk_panel.gd` y `speech_bubble.gd`: bocadillo que sirve para cualquier nodo con `info.name` y `model.altura()`.
- `scripts/entities/companion.gd`: lo común a dentro y fuera (`move_to`, `gather`, `find`, `place`, `pose`).
- Modelos: `python3 tools/blender/build_crew.py [--only=crew_cache]`. El frente de cada uno es +X.
- Pruebas: `--sistema=crew` (entera) o por partes con `--parte=robots|habla|sitios|ceniza|nacar|umbra`. Capturas: `--sistema=crewshots --fotos=/tmp/crew:seguir,rueda,sitios,paneles,noche,rover`.

Lo que otras mecánicas pueden usar:

- `crew.party()`, `crew.with_riko("pixel", 40.0)`, `crew.mult("crew", robot)`, `crew.say(rid, clave)`.
- `systems.mult("price_buy", objeto)` y `mult("price_sell", objeto)`.
- `"pairs"` y `"clashes"` de `data/systems/crew.json`.
- Un robot con `duty` distinto de `""` y `"follow"` (`"pilot"`, `"song"`) no se toca, no habla y no se le puede llevar.
- Dentro de un `world.interior`, quien va con la orden «ven conmigo» entra con RIKO.

En la partida: `Game.systems.crew` (órdenes, oferta, peticiones, parejas conocidas) y, por planeta, `sys.crew` (estado de cada sitio y lo que marcó PIXEL). Una partida de la 0.7.1 empieza sin nadie fuera y con los sitios sin abrir.

## Para el tutorial

**Primera vez.** El primer robot, en CENIZA. Antes de eso no hay nada nuevo en pantalla: la fila de la tripulación solo sale si alguien va con RIKO o quiere hablar. Los sitios sí están en FRONDA desde el principio y se pueden abrir a solas; ahí el aviso de la tecla E solo dice que un robot lo haría mejor.

**Qué tiene que hacer.** Clic derecho en el robot, y clic derecho en la caja medio enterrada que hay cerca de la llegada (`crew.spots.get_spot("buried:1")`): cualquiera de los ocho puede sacarla. Sirve de práctica aunque el primero sea PIXEL o CHATARRA, que no abren ningún otro sitio.

**En qué se va a equivocar.**

1. No ver que, al llevárselo, su tarea se queda sin hacer.
2. Olvidar a un robot en «Espera» o «Trabaja aquí». Si RIKO se aleja más de 50 m vuelve solo con él.
3. Querer cazar chispas con VIGÍA al lado: su luz no las deja acercarse. La guía ya lo avisa si una misión las pide (`gd_crew_vigia`).
4. Esperar que PIXEL o CHATARRA abran algo: lo suyo ocurre solo, al andar.
5. Usar el botón derecho mientras construye: ahí sigue siendo cancelar.

**Avisos** (`Events.tutorial_event`; valen como `did:` con y sin lo que va detrás de los dos puntos):

| Aviso | Cuándo |
|---|---|
| `crew_pick:<robot>` | elige un núcleo en la Fábrica |
| `crew_join:<robot>` / `crew_home:<robot>` | se lo lleva / vuelve a casa |
| `crew_send:<robot>` | le señala algo |
| `crew_wheel` y `crew_order:<follow\|work\|wait\|home>` | abre la rueda y da una orden |
| `crew_talent:<robot>` | usa su talento |
| `crew_spot:<clase>` | un sitio queda abierto, con robot o a solas |
| `crew_asks:<robot>` / `crew_thanks:<robot>` | pide algo / petición cumplida |
| `crew_pair:<a>_<b>` | pareja descubierta |

**Condiciones de lección**: `sys:crew:party`, `can_invite`, `offer`, `wants`, `spot` (hay uno cerrado a menos de 16 m).

**Lecciones escritas**: `crew_pick`, `crew_invite`, `crew_send` y `crew_request`. Las parejas no se explican.
