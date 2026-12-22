# 6 · Grietas de la Convergencia

Cuando coinciden los dos soles, el cielo se rasga sobre una cicatriz uriana cercana. RIKO baja sala a sala con la batería que lleve: dentro no se recarga. En cada Remanso puede salir con todo; si se queda sin batería a medio tramo, la grieta le echa con la mitad.

## Cómo funciona

- **Dónde y cuándo.** Una al día como mucho (con «El cielo manda», la primera es segura y las demás entran en el sorteo del día: salen más o menos dos de cada tres Convergencias en que toca elegir), solo durante la Convergencia (120 s en FRONDA y UMBRA; 96 s en CENIZA y 144 s en NÁCAR, porque sus días duran distinto) y siempre que se pueda a menos de 250 m de RIKO. Se abre sobre una de las cicatrices: círculos de piedras rotas, uno por cada cuadro de 300 m, que están ahí todo el año. SOLA avisa; el mapa, el radar y el panel de la batería la marcan con la cuenta atrás.
- **El recorrido.** Entrada, tres tramos que acaban en un Remanso, la última sala y el fondo. En cada tramo se elige: el **camino largo** son dos salas tranquilas (28, 40 y 60 de batería); el **corto**, una vigilada que cuesta la mitad si nadie te ve (14, 20 y 30) y el doble si te cogen las tres veces. Los dos dan lo mismo. Al pisar una sala, el puente de detrás se apaga y el otro camino se pierde.
- **Los sellos.** La puerta está siempre a la vista desde la entrada. Primero pide su luz y luego batería; el número flota encima. Bajar entera por el largo cuesta 168; limpia por el corto, 104.
- **Los golpes.** Cada uno quita lo mismo que el sello, tres como mucho por sala. Después los vigías se sacian y dejan pasar.
- **El botín.** Cada sala vale más que la anterior: 1; 1,2; 1,5; 1,9; 2,4; 3 y 4 veces la unidad del planeta. En UMBRA cuesta y vale el doble.
- **Los Pactos.** En el segundo Remanso hay dos altares. Aceptar uno pone una pega hasta salir y, a cambio, lo que queda vale un 30 % más. Uno toca al peligro (silencio, pies de plomo, ojos abiertos) y otro al precio (sellos hambrientos, contra el reloj, sin red).
- **Guardar dentro.** La partida vuelve a la entrada y paga lo que tocaría saliendo en ese momento: todo si estaba en un Remanso, la mitad si estaba a medio tramo.

## Lo que Inge no había decidido

Está hecho con lo que recomendaba el documento, y se cambia en `data/systems/rifts.json`:

| Qué | Elegido | Dónde |
|---|---|---|
| Qué hay al fondo | Un recuerdo de la travesía uriana, distinto cada vez hasta completar ocho. Se pueden releer en la Baliza | `bottom`: `"memories"`; con `"none"` solo queda el botín. Los textos, `rift_mem_1` a `rift_mem_8` en `tools/i18n/m_rifts.py` |
| Qué cuesta caer | La mitad del botín. RIKO vuelve con 20 de batería | `fall.keep` (0,5 = se queda la mitad; 0 = lo pierde todo) y `fall.battery`. Si cambia, retocar `ls_rift_seal_text` y `say_rift_fell`, que dicen «la mitad» |

Los ocho recuerdos cuentan una historia nueva a partir del eco 3 de UMBRA («No desaparecieron. Cruzaron.»). Son un borrador para que Inge los cambie.

## Dónde está cada cosa

- `scripts/systems/rifts.gd`: lo de fuera. Cicatrices, apertura, premio, guardado, mapa y lecciones.
- `scripts/rifts/rift_place.gd`: el interior como `world.interior`. Paradas, tramos, puentes, Pactos, fondo y luz.
- `scripts/rifts/rift_room.gd`: una sala. Se monta con piezas sueltas: pedestales y luces, diales, espejos, losas, pilares, vigías, faros y muros.
- `scripts/rifts/rift_guard.gd`, `rift_hud.gd`, `rift_sign.gd` y `rift_art.gd`: vigías, panel, carteles y piezas hechas por código.
- `data/systems/rift_rooms.json`: las 23 salas (13 tranquilas, 8 vigiladas y 2 últimas). Medidas en metros, `[derecha, frente]` desde la entrada. Salen reflejadas la mitad de las veces y no se repiten las 8 últimas vistas.
- `tools/blender/rifts.py` y `tools/audio/rifts.py`: modelos, música y sonidos.

**Añadir una sala** es añadir una entrada al JSON. La prueba comprueba que tiene solución y que no puede dejar encerrado a nadie.

## Pruebas

```
godot --headless --fixed-fps 20 --path . -- --sistema=rifts [--seed=7]
godot --path . -- --sistema=rifts_fotos --fotos=/tmp/fotos/ [--salas=prisms_1,hunt_2]
```

La primera baja una grieta entera por cada camino resolviendo los puzles, y comprueba precios, golpes, caída, Pactos, guardado y UMBRA. La segunda saca capturas.

## Para el tutorial

- **Primera vez.** La primera Convergencia después de los primeros pasos (`Game.guide_state.act1`, o sus misiones hechas). Antes no se abre ninguna.
- **Qué tiene que hacer esa vez.** Ir hasta la marca, mantener E y elegir un camino. Entrar es voluntario: la historia no lo pide.
- **En qué se va a equivocar.**
  1. Entrar con media batería. SOLA lo avisa al abrirse, la lección lo repite y el aviso de la tecla E dice cuánta lleva.
  2. Creer que el sello se abre solo con la luz: después cobra batería.
  3. Pagar un sello que no puede. El aviso cambia a «caerías».
  4. Coger el camino corto pensando que siempre es más barato.
  5. No saber que en el Remanso se puede salir. El desgarrón azul está siempre en la isla.
- **Avisos** (`Events.tutorial_event`): `rift:open`, `rift:enter`, `rift:room:<tipo>` (`carry`, `phases`, `prisms`, `tiles`, `song`, `patrol`, `sweep`, `waves`, `hunt`), `rift:rest:<1 a 4>` (4 es el fondo), `rift:pact:<cuál>`, `rift:bottom`, `rift:leave` y `rift:fall` (sin batería).
- **Condiciones** (`sys:rifts:…`): `open`, `near`, `inside`, `room`, `rest` y `altar`.
- **Lecciones que ya trae**: `rift`, `rift_seal`, `rift_rest` y `rift_pact`. Salen también dentro. El panel de la grieta va bajo la batería, arriba a la izquierda, y la tarjeta cabe debajo.
- «Guíame» (G) funciona dentro: señala lo siguiente que hay que hacer en cada sala.
