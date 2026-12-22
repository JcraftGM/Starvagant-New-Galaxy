# Las piezas del Errante se buscan (`search`)

Antes, el escáner señalaba la pieza con el dedo. Ahora da un rumbo, dos rumbos se cruzan, el rastro lleva hasta el sitio y allí espera un reto corto que enseña lo que esa pieza va a desbloquear.

## Cómo funciona

1. **Rumbo** (F). Un cono de 18° hasta el borde del mapa, dibujado en el suelo, en el radar y en el mapa. Desde una meseta, de 8°. Siempre contiene lo que se busca, pero no lo centra; repetir a menos de 30 m sustituye la lectura en vez de sumar.
2. **Cruce**. La zona donde se cortan los conos se pinta en el mapa con sus metros. En la prueba, con la pieza a 280 m, la zona mide de lado (mediana) 191 m con una lectura, 142 con dos y 51 con la tercera, tomada desde el centro de la zona. El Radar da solo un rumbo fino de cada pieza que falta.
3. **Rastro** (a menos de 60 m). Termómetro arriba en el centro (frío, tibio, caliente), un latido que se acelera y vetas quemadas en el suelo que apuntan a la pieza. Escanear aquí no da cono: enciende las vetas en una onda.
4. **Vista** (a menos de 26 m). La pieza queda descubierta: marcador, mapa y radar.
5. **Reto**. Mientras no se resuelve, la pieza no se puede coger. Lo hecho se guarda.

| Pieza | Reto | Qué enseña |
|---|---|---|
| Reactor | Tres postes de energía en cadena hasta la toma de cobre. Suelta rayos: pegarse a él cuesta batería | La red y el alcance de los postes |
| Antena | Rodearla hasta que la señal suene limpia: primero la baliza, luego otra pieza, que deja un rumbo de 4° en el mapa | Leer rumbos de oído |
| Tren de aterrizaje | Clavar tres cables en suelo firme (grava clara). En el barro el cable se suelta. El barro frena a la mitad | Mirar el terreno, antes del deslizador |
| Escudo térmico | Llevar luz de planta en planta (4,5 s de luz por salto) entre chispas que la roban. Unos goterones de luz marcan en el suelo el camino a la siguiente | La luz es refugio, antes de la linterna |
| Ala | Un cierre de luz rosa. Se abre soltando esa luz (mecánica `light`) o encendiendo los tres cristales con el pulso en 7,5 s | Luz capturada |
| Motor de salto | Salta entre tres cráteres cada vez que cambia la luz del cielo; se coge en los 12 s después de llegar | Las fases del día |

El Panel del casco y el Núcleo de IA siguen como estaban: flecha exacta y sin reto. Los primeros pasos no se alargan. Los núcleos, los ecos y los fragmentos se buscan igual, sin reto.

**Modo guiado** (Opciones, «Escáner de piezas»): vuelve la flecha exacta. Los retos se quedan.

## Decisiones

- Las pistas están en el suelo, en el sonido y en el mapa, nunca en el horizonte: la cámara no lo enseña.
- Nada se abarata y nada exige compañía. El Ala se puede abrir sin haber aprendido a guardar luz.
- El rastro se ve a través de los helechos, no de los árboles: en la selva quedaba tapado. Mientras se sigue uno, los demás (los hay azules, de núcleos y ecos) se quedan en segundo plano.
- Un reto no cambia el sitio de la pieza. Los sitios nuevos (toma de tierra, plantas, cráteres) se eligen una vez y se guardan en `here.sites`.
- Partidas de 0.7.1: las piezas ya recogidas no ganan reto; las que faltan, sí.
- Los postes del Reactor son postes normales y se quedan. `grid_sources()` y `own_grid()` les dejan engancharse a él aunque no lleguen a la base.

## Dónde está cada cosa

`scripts/systems/search.gd`: lecturas, zona, rastro, mapa, radar y guía. `scripts/systems/search/`: `task.gd` es la base de los retos y hay un archivo por reto; `trail.gd`, las vetas; `gauge.gd`, el termómetro; `ground.gd`, los trozos de suelo. Números en `data/systems/search.json`.

Una pieza nueva sin reto no necesita nada. Con reto: un archivo que herede de `task.gd` (`sites`, `setup`, `build`, `tick`, `offer`, `guide`, `bot`) y una línea en `TASKS`.

Para las demás mecánicas: `systems.get_system("search")` tiene `current()` (qué se busca), `bearings(id)`, `zone(f)`, `pinned(f)` y `read(f, desde, medio_cono, "radar")`, para dar un rumbo gratis desde otro sitio.

## Para el tutorial

**Cuándo lo encuentra.** En la misión `f07` de FRONDA (el Reactor), tras el Panel del casco y con la primera Cosechadora montada. Es la primera vez que F no dibuja una flecha.

**Qué tiene que hacer la primera vez.** Pulsar F; andar unos 100 m hacia un lado, no hacia el cono; pulsar F otra vez; ir a la zona del mapa (M); seguir el termómetro; hacer lo que pide el reto.

**Dónde se va a equivocar.**

- Seguir el cono en línea recta sin cruzarlo. Se puede llegar, pero es buscar a ciegas en un cono que se ensancha. La guía le manda antes al segundo sitio.
- Repetir la lectura sin moverse. El aviso le dice cuántos metros faltan.
- Buscar la pieza a lo lejos: con esta cámara no se ve hasta los 26 m. Hay que mirar el suelo.
- Reactor: poner el primer poste demasiado lejos. Los círculos azules enseñan el alcance.
- Tren: clavar en el barro. Ese punto queda marcado y no se vuelve a ofrecer.
- Escudo: quedarse quieto con la luz en la mano. Se apaga a los 4,5 s y hay que volver a la última planta encendida.
- Motor de salto: esperar junto al cráter vacío equivocado. Las piedras de cada cráter tienen el color de la luz que lo trae.

**Avisos** (`Events.tutorial_event`), cada vez que pasa:

| Aviso | Cuándo |
|---|---|
| `search:read` | ha tomado un rumbo |
| `search:cross` | ese rumbo se cruza con otro tomado desde otro sitio |
| `search:trail` | ha entrado en el rastro |
| `search:found` | ha visto lo que buscaba |
| `search:task:<pieza>` | ha resuelto su reto: `reactor`, `antenna`, `landing_gear`, `heat_shield`, `wing`, `jump_engine` |

**Condiciones para `when` y `until`**: `sys:search:bearing`, `crossed`, `trail`, `found`, `task:<pieza>` (está delante de un reto sin resolver) y `done:<pieza>`.

**Lo que ya hay.** Dos lecciones, `bearings` y `trail`, y la guía de la mano entera: primera lectura, segundo sitio, zona, rastro y cada paso de cada reto (`guide_spot`). El termómetro, los conos y la leyenda del mapa no aparecen hasta que sirven. Las lecciones antiguas `scan` y `radar` siguen diciendo lo de antes: las cambia el hilo de los tutoriales.

## Pruebas

```
godot --headless --fixed-fps 30 --path . -- --sistema=search --planet=fronda --seed=7      # 133 comprobaciones
godot --headless --fixed-fps 20 --path . -- --jugador=piezas --seed=7                      # busca las seis andando
godot --fixed-fps 12 --path . -s tools/test/search_shots.gd -- --autostart --lang=es --seed=7 --out=/tmp/busca
```

`--jugador=piezas` empieza con la base montada y recorre de `f07` a `f12` sin teletransportarse: mide cuánto se tarda en encontrar cada pieza. Sus tiempos son de un jugador que no duda; falta verlo con personas.
