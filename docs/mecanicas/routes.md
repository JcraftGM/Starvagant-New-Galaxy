# Rutas entre mundos

Propuesta 7. Las colonias que RIKO deja atrás siguen produciendo, pero lo que guardan solo llega si una nave va a buscarlo. Reglas: `scripts/systems/routes.gd`. Números: `data/systems/routes.json`.

## Cómo funciona

1. Se abre el mapa del sistema con **N** o desde la baliza. Está disponible desde CENIZA, en cuanto hay un robot.
2. Se elige nave, piloto, zona y horas (6, 12 o 23 horas de juego). El panel enseña la probabilidad de volver sin avería y cuánto cabe en la bodega.
3. La nave baja junto a la baliza, el robot camina hasta ella y despega. Mientras está fuera no ayuda en la colonia.
4. Al volver, aterriza, entrega la carga y el robot cuenta en una frase qué ha visto. Hay una por robot y por zona, y otra para las averías.

Hay como mucho **tres rutas** a la vez. Lo que va a pasar se decide al salir, con su propia semilla: guardar y volver a cargar no cambia el resultado.

## Zonas

| Zona | Carga por hora | Riesgo por hora | Parte que se llena en las colonias | Desde |
|---|---|---|---|---|
| Órbita baja | 0,6 | 0,5 % | 85 % | CENIZA |
| Cinturón | 1,0 | 2 % | 60 % | CENIZA |
| Frente de tormenta | 1,5 | 4 % | 35 % | NÁCAR |
| Lo desconocido | 2,2 | 8 % | 0 % | Vagabundo |

Una unidad de carga vale 6,5 titanios. Solo se encuentran cosas de planetas ya conocidos.

## Naves y pilotos

- **Errante**: vale para todo, pero mientras vuela RIKO no puede cambiar de planeta (`travel_block`). La guía espera con él. Por eso el mapa propone antes cualquier otra nave libre, y la práctica no sale cuando la historia pide viajar y no hay otra (`sys:routes:trip`).
- **Semilla**: llena de fibra, savia y polen lo que no ocupan las colonias, un 50 % más.
- **Grulla**: carga la mitad. Cada 6 horas localiza un eco y la sonda de trueque del siguiente planeta por conocer.
- **Faro**: con existir, baja un 40 % el riesgo de todas las rutas.
- **Vagabundo**: la única que va a lo desconocido.

El carácter del piloto cambia la carga y el riesgo: VIGÍA es quien menos arriesga, PIXEL quien más carga y más arriesga, CHATARRA siempre trae titanios.

## Averías

Se pierde la carga y la nave necesita 3 placas, 2 cables y 1 circuito antes de volver a salir. **La nave y el robot vuelven siempre.** El Errante averiado sigue sirviendo para viajar.

## Las colonias que quedaron atrás

Al irse RIKO se apunta la hora. Lo producido se calcula cuando hace falta, con lo que cada máquina tenía cerca, su mejora y la energía media del día. Cada recurso tiene el mismo tope que con RIKO allí (200 más sus almacenes). Las estaciones no fabrican solas: trabajan la Cosechadora, el Extractor, el Invernadero y las demás máquinas que recogen o cultivan. Si RIKO vuelve en persona, la colonia se lo entrega; lo que no le cabe espera.

## Partidas anteriores

Una partida de la 0.7.1 no sabía qué tenía cerca cada máquina ni si estaba conectada: se usa lo que hay en ese planeta y se da por conectada. Empieza a guardar desde que se abre con esta versión.

## Decisiones

- **Ninguna zona es siempre la mejor**: cuanto más tiempo fuera, más segura conviene. Sin contar el carácter del piloto y con la reparación descontada, para 6 horas gana lo desconocido, para 12 el frente de tormenta y para 23 el Cinturón (tabla en el documento de propuestas). Una ruta de 12 horas por el Cinturón carga unos 78 titanios en material.
- **El riesgo está siempre a la vista** antes de enviar.
- Los nombres de las zonas son provisionales.

## Para el tutorial

Lecciones que ya vienen puestas (`data/lessons/routes.json`): `routes_first` y `routes_repair`. Condiciones: `sys:routes:` y `open`, `ready`, `flying`, `sent`, `broken`, `stock`.

| Parte | Cuándo la conoce el jugador | Qué tiene que hacer esa vez | En qué se va a equivocar |
|---|---|---|---|
| Primera ruta | En CENIZA, con el Errante arreglado y al menos un robot. FRONDA ya lleva un rato guardando | Abrir el mapa (N), y dejar lo que sale elegido: primera nave libre (el Errante, si no hay otra), primer robot libre, órbita baja, 6 horas. Enviar | Mandar el Errante justo cuando quería viajar. Enviar al robot que le hacía falta en la colonia. Elegir 23 horas la primera vez |
| La vuelta | 6 horas de juego después | Nada: llega sola | Esperar más de lo que cabe en la bodega. Tener el almacén lleno (la carga entra igual) |
| Avería | La primera que ocurra; con la órbita baja casi nunca | Repararla en el mismo mapa | Creer que ha perdido la nave o al robot |

Avisos del juego: `route:depart:<nave>`, `route:return:<nave>`, `route:repair:<nave>`.

Nombres para `focus.button`: `route:open` en la baliza (`station_panel`); en el mapa (`routes_panel`), `route:ship:<nave>`, `route:pilot:<robot>`, `route:zone:<orbit|belt|storm|unknown>`, `route:hours:<6|12|23>`, `route:send` y `route:repair:<nave>`. El botón de la barra es la acción `routes`.

## Prueba

`--sistema=routes`: deja una colonia en FRONDA, manda naves desde CENIZA, provoca una avería, guarda en pleno vuelo, vuelve a casa y abre una partida antigua.
