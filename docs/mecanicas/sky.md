# 1 · El cielo manda

Cada noche es distinta y se sabe antes de que llegue. SOLA avisa dos horas antes de lo que viene, por dónde y con cuánta fuerza; el jugador se prepara; la noche apaga máquinas, nunca las rompe; al amanecer se premia lo que ha aguantado encendido. Y en cada Convergencia pasa una sola cosa.

## Cómo funciona

| Noche | Oleadas | Fuerza de cada una | Premio |
|---|---|---|---|
| Tranquila | 1 | 3 | ×1 |
| Normal | 3 | 5 | ×2 |
| Dura | 4, por dos lados | 8 | ×3 |

- La noche sale de la semilla y del día: volver a cargar no la cambia. La primera siempre es tranquila, no hay ninguna dura antes de la tercera, nunca dos duras seguidas ni tres tranquilas.
- Aviso a las 15:00 (hora rosa): SOLA lo dice, aparece una fila bajo la batería, arcos en el radar y flechas en el mapa por donde llegará. En la Baliza se ve lo mismo.
- Al amanecer (azul): una moneda por máquina que no llegó a apagarse, hasta 10, por el premio de la noche, y un regalo propio del planeta. La tarjeta del balance enseña cada máquina, encendida o apagada.
- **Dormir**: en la Baliza, de noche. La noche sigue sin RIKO y el premio baja a un tercio.
- Las noches que se pasan en otro planeta no cuentan.

Qué viene depende del planeta. Cada cosa es un «frente», un archivo de `scripts/systems/sky/`:

| Planeta | Frente | Qué hace | Cómo se para |
|---|---|---|---|
| FRONDA | `swarm` | Un enjambre de chispas busca máquinas a oscuras, se pega a ellas y las para mientras bebe de la batería | Luz cerca (farola, baliza), un pulso que las suelta, o una farola puesta de trampa que las caza |
| CENIZA | `swarm` a 0,6 y `vents` | Ocho fumarolas mayores estallan por turnos, una por hora, siempre en el mismo orden. Escupen obsidiana, azufre y titanio calientes que se recogen al pasar, meten 600 de energía en cada geotérmica a menos de 42 m y llenan de ceniza los paneles a menos de 30 m | La ceniza se va con un pulso o sola, en dos minutos y medio |
| NÁCAR | `frost` e `ice_song` | Ráfagas que congelan las máquinas más frías. Y, cada noche, un camino de losas de hielo que cantan el tema del juego y llevan a una almeja gigante | Calor: junto a la Baliza o a un horno trabajando no se congela nada; con una farola aguantan una ráfaga. Un pulso rompe el hielo |
| UMBRA | `storm` | Rayos que avisan con un aro en el suelo antes de caer y dejan sin corriente a la máquina que tocan. Uno de cada cuatro cae cerca de RIKO y deja los cristales exóticos llenos y cargados: esa noche dan el doble | El Pararrayos (edificio nuevo) se lleva los que caerían a menos de 18 m y guarda 60 de energía de cada uno. Al tercero seguido se satura un rato. Un pulso reinicia la máquina |

En la **Convergencia**, `sky.gd` pide a todas las mecánicas lo que ofrecen (`convergence_events`) y elige una al día, sin repetir la anterior si hay otra. Suyas son dos: una **sonda** de Saily que cae y se puede abrir hasta el final de la tarde, y una **floración**: nueve flores que solo están abiertas mientras dura.

## Dónde está cada cosa

- `scripts/systems/sky.gd`: qué noche toca, avisos, oleadas, amanecer, dormir, Convergencia, filas, radar y mapa.
- `scripts/systems/sky/front.gd`: lo que un frente puede responder. `halt.gd`: lo común a los que paran máquinas un rato (helada y rayos).
- `scripts/systems/sky/happenings.gd`: sonda y floración. `scripts/ui/night_card.gd`: el balance.
- `data/systems/sky.json`: todos los números. `planets` dice qué frentes, qué regalo y qué trae la Convergencia en cada uno.
- `shaders/coat.gdshader`: la capa de ceniza, hielo o corriente encima de un edificio.
- Modelos: `tools/blender/build_sky.py`. Sonidos: `tools/audio/sfx_sky.py`. Textos: `tools/i18n/m_sky.py`.

Para añadir un frente: un archivo que herede de `SkyFront`, su entrada en `FRONTS` y sus números en `sky.json`. El primero de la lista de un planeta da nombre a los textos de la noche (`sky_warn_<frente>_<noche>`, `sky_now_<frente>`).

## Lo que ofrece a las demás mecánicas

- `sky.zone(what, pos, r, seconds)` y `zone_at(what, p)`: una luz suelta que cambia a las chispas de alrededor. `slow` las frena, `lure` las atrae y `hide` hace que no vean a RIKO.
- `sky.swarm_over()`: esta noche ya no queda ninguna chispa por llegar.
- `Game.last_fact("night")`: el balance del amanecer (`kind`, `kept`, `of`, `lost`, `freed`, `caught`, `slept`).
- `systems.add("night_waves")` quita o pone oleadas; `systems.add("mixed_seconds")` alarga la Convergencia.
- `convergence_events()` de cualquier mecánica entra en el sorteo con su peso.

## Qué se decidió y por qué

- **Se apaga, no se rompe.** Perder una noche cuesta el premio y un rato de producción, nunca un edificio. Así una noche dura da emoción y no miedo.
- **El aviso va antes que el peligro**, siempre con lugar, dirección y cantidad: la decisión es del jugador.
- **Las chispas no van a por RIKO, van a por las máquinas.** Lo que se defiende es lo que se ha construido. Las chispas sueltas de la 0.7 siguen fuera de la colonia.
- **La luz protege, pero no lo resuelve sola**: una farola en modo trampa deja de alumbrar igual y caza; una farola normal aleja. Es una elección por cada poste.
- **Los planetas no repiten el problema.** FRONDA pide luz, CENIZA pide estar atento al reloj, NÁCAR pide juntar las máquinas al calor y UMBRA pide repartir pararrayos.
- **Las fumarolas estallan a la media hora**, no en punto, para que nunca caigan en un cambio de luz.
- Todo lo que cae del cielo en campo abierto (piedras calientes, losas, cristales cargados) aparece cerca de donde está RIKO o se ve en el mapa: siempre hay algo que ir a buscar de noche.

## Para el tutorial

**Primera vez.** La primera noche que se pasa con alguna máquina conectada. Es siempre tranquila: una oleada de tres chispas por un solo lado, a las 19:00. SOLA la anuncia a las 15:00 del mismo día. En los otros tres planetas, la primera noche vuelve a presentarlo todo con lo suyo.

**Qué tiene que hacer.** Ver el aviso, dejar una farola junto a la máquina que esté a oscuras por ese lado y, si aun así se pega una chispa, acercarse a menos de ocho metros y pulsar Espacio. Con eso ya sabe defenderse; la farola trampa se enseña más tarde, cuando ya tiene dos farolas.

**En qué se va a equivocar.**

- Creer que hay que quedarse junto a la colonia toda la noche. No: puede irse y volver, o dormir.
- Lanzar el pulso desde lejos: alcanza ocho metros y medio.
- Pensar que una máquina apagada está rota y demolerla.
- Poner la farola en el centro y no por el lado que marca el radar.
- En CENIZA, correr hacia la fumarola antes de que estalle: a menos de siete metros quita 15 de batería. El aro rojo lo marca.
- En NÁCAR, repartir las máquinas y no juntarlas alrededor de un horno. Y ver las losas de hielo como decorado.
- En UMBRA, un solo Pararrayos para toda la colonia: cubre 18 metros y al tercer rayo seguido se satura.

**Avisos** (`Events.tutorial_event`):

| Nombre | Cuándo |
|---|---|
| `wave` | llega una oleada |
| `stuck` / `unstuck` | una máquina se para / un pulso la suelta |
| `trapped` | una farola trampa caza una chispa, o un Pararrayos se lleva un rayo |
| `dawn` | sale el balance del amanecer |
| `happening` | empieza lo de la Convergencia |
| `probe_open`, `bloom_pick` | sonda abierta, flor recogida |
| `eruption`, `hot_rock`, `geo_burst`, `ash_clean` | CENIZA: estallido visto, piedra recogida, golpe de energía, panel limpiado |
| `ice_path`, `ice_step`, `ice_song` | NÁCAR: aparece el camino, losa pisada, almeja abierta |
| `charged` | UMBRA: cristales cargados |

**Condiciones** para lecciones: `sys:sky:warned`, `stuck`, `freed`, `night`, `dawned`, `event`, `eruption`.

**Lecciones que ya trae** (`data/lessons/sky.json`): `forecast`, `swarm`, `dawn`, `trap`, `happening`, `vents`, `frost`, `storm`. No toca las antiguas `night`, `night_soon`, `lamp`, `battery_bld`, `mixed`, `ceniza`, `nacar` y `umbra`, que se ponen al día al final.

**En la pantalla.** La fila de la noche no existe hasta el primer aviso; la de las fumarolas, hasta que se ve estallar la primera; el botón de dormir, solo de noche.

## Prueba

```
godot --headless --fixed-fps 20 --path . -- --sistema=sky --seed=7                  # noches, enjambre, amanecer, Convergencia
godot --headless --fixed-fps 20 --path . -- --sistema=sky --planet=ceniza --seed=7  # y nacar, umbra
```

`tools/test/sys_sky_fotos.gd` saca las capturas (necesita pantalla: vale xvfb).
