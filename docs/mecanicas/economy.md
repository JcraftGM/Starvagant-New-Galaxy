# Economía con decisiones

Propuesta 3. Antes se acumulaba sin límite y los titanios casi no servían. Ahora hay que decidir qué guardar, qué mejora poner en cada máquina, dónde colocarla y en qué gastar. Reglas: `scripts/systems/economy.gd`. Números: `data/systems/economy.json` y, para edificios y precios, `data/buildings.json` y `data/items.json`.

Nada de esto asoma en los primeros pasos: empieza cuando se acaban las misiones «act1», también con la guía apagada (`economy.started()`).

## Tope de recursos

- La baliza guarda 200 de cada recurso y cada **Almacén** suma 200 más. Cuentan los de todos los planetas, porque RIKO lleva consigo lo que tiene. El número está en `Game.storage`; lo que cabe de algo, en `Game.room(id)`.
- Lo que pasa del tope se pierde y se avisa una vez por recurso. El aviso se olvida cuando vuelve a haber un 10 % de sitio.
- Los premios, las compras y la carga de las naves entran siempre (`add_item(..., always)`). Los titanios, los núcleos y las piezas del Nodo no tienen tope (`"free"` en `items.json`). Ningún coste pasa de 40.
- Una máquina que solo saca cosas llenas se para y lo dice. Si le queda algo por sacar que sí cabe, sigue con eso.
- Si se desmonta un Almacén, lo guardado no se pierde: solo deja de entrar más.

## Mejoras A o B

Una por edificio. Se puede cambiar por la otra pagándola. Al ponerla, la máquina cambia de aspecto (`mode_*.glb`).

| Edificio | A | B |
|---|---|---|
| Panel solar | Espejo azul: ALFA +36 %, OMEGA −35 % | Espejo rosa: OMEGA +50 %, ALFA −20 % |
| Extractor | Broca honda: saca también titanio y azufre en cualquier veta, un 35 % más lento | Doble turno: +36 % de ritmo, +54 % de gasto |
| Invernadero | Luz rosa: ×4 con OMEGA, parado de noche (+27 % al día) | Savia: de noche da savia en vez de fibra |
| Farola | La lleva la mecánica `sky` | |

Los dos espejos rinden lo mismo al día (un 6 % más): lo que se elige es a qué hora llega la energía.

## Vecindad

Una máquina que recoge o fabrica lo que otra gasta la acelera un **15 %** si están casi juntas (2,5 m entre bordes). Qué abastece a qué se deduce de las recetas y de los productos, así que una receta nueva no obliga a tocar nada. Al construir, una barra verde une las dos y se dice cuánto se gana. No se acumula: con una vecina basta.

## Puestos de trueque

Hay una sonda estropeada en cada planeta, a entre 48 y 115 m de la baliza. Sale en el mapa al pasar cerca, o a los 40 segundos de haber terminado los primeros pasos. Se repara con 4 cables, 2 circuitos y 6 de chatarra.

- **Comprar**: materiales de los planetas ya conocidos. Lo que se saca allí vale un 30 % menos y lo de fuera un 30 % más.
- **Vender**: cualquier material o pieza, a la mitad de su valor. Comprar y revender lo mismo siempre pierde.
- Cada compra sube el precio un 10 % y cada venta lo baja un 10 %. En un día vuelve a su sitio.
- **Pista de un eco** (16 titanios): marca en el mapa y en el radar el eco sin oír más cercano.
- **Pinturas**: cambian el naranja de RIKO (30), de la colonia (50) o de las naves (40). Se pagan una vez. Tres están desde el principio y las otras tres llegan con cada planeta.

## Encargos y racha

La baliza ofrece tres encargos cada día, pensados para el planeta en el que está RIKO: llevar un material, llevar algo fabricado, recoger o soltar chispas. Se acepta uno cada vez y hay un día para cumplirlo. Cada encargo seguido paga un 10 % más, hasta el 50 %. Dejarlo o pasarse de plazo rompe la racha, y nada más.

Son misiones de verdad: salen en el panel del objetivo y la guía sabe llevar a ellas (`quests()`, `guide_objective`).

## Decisiones

- **El tope no viaja con cada planeta**: sería castigar a quien deja una colonia montada, y RIKO ya lleva todo encima.
- **No se cobran los titanios de las rutas ni de los encargos al vender**: el puesto paga la mitad para que fabricar y explorar siga valiendo más.
- **Las pinturas cambian solo el naranja**: así RIKO, los edificios y las naves siguen siendo reconocibles (`shaders/paint.gdshaderinc`).
- Los nombres nuevos son provisionales. Los números salen de cuentas y de pruebas automáticas, no de partidas con gente: habrá que ajustarlos jugando.

## Para el tutorial

Lecciones que ya vienen puestas (`data/lessons/economy.json`): `eco_cap`, `eco_modes`, `eco_near`, `eco_post`, `eco_orders`. Las condiciones que se pueden preguntar son `sys:economy:` y `full`, `modes`, `moded`, `pair`, `linked`, `post_lost`, `post`, `orders`.

| Parte | Cuándo la conoce el jugador | Qué tiene que hacer esa vez | En qué se va a equivocar |
|---|---|---|---|
| Tope | La primera vez que llena algo, casi siempre fibra o madera con la Cosechadora en marcha | Construir un Almacén (se desbloquea al acabar los primeros pasos) | Creer que la Cosechadora se ha roto porque se para. Creer que el Almacén solo sirve en su planeta |
| Mejoras | Al recuperar el Reactor, en un panel solar | Abrir el panel con E y elegir una de las dos | Buscar cuál es mejor: rinden igual, cambia la hora. Pensar que no hay vuelta atrás |
| Vecindad | Al colocar un Taller o una Refinería después de la Cosechadora | Acercarla hasta que salga la barra verde | Dejar un hueco para que quede bonito. Poner vecinas dos máquinas que no se dan nada |
| Trueque | Cuando SOLA oye la sonda, poco después de los primeros pasos | Llevar 4 cables, 2 circuitos y 6 de chatarra, y mantener E | Llegar sin circuitos. Vender mucho de lo mismo y no entender por qué pagan cada vez menos |
| Encargos | Al abrir la baliza después de los primeros pasos | Aceptar uno, conseguirlo y **volver a la baliza a entregarlo** | Esperar a que se entregue solo al tener el material. Aceptar uno largo antes de viajar |

Avisos que da el juego (las lecciones los leen como `did:<nombre>`):

| Aviso | Cuándo |
|---|---|
| `eco:full:<objeto>` | Se pierde algo por estar lleno |
| `build:warehouse` | Se construye un Almacén |
| `mode:<edificio>:<mejora>` | Se elige una mejora |
| `eco:linked:<edificio>` | Una máquina empieza a recibir de su vecina |
| `eco:post` | Se repara la sonda |
| `eco:buy:<objeto>`, `eco:sell:<objeto>` | Se compra o se vende |
| `eco:hint`, `eco:paint` | Se compra una pista o una pintura |
| `eco:order_take`, `eco:order_done` | Se acepta o se cobra un encargo |

Nombres para `focus.button`: en el puesto (`trade_panel`), `buy:<objeto>`, `sell:<objeto>` y `buy:echo`; en la baliza (`station_panel`), `order:take:<raw|made|gather|chispa>` y `order:give`.

## Prueba

`--sistema=economy`: unas 200 comprobaciones, desde que no asoma nada al empezar hasta guardar, volver y viajar.
