# Audio de Starvagant New Galaxy

Todo este audio se generó por código, con Python (numpy y scipy) y ffmpeg. No usa samples ni material con licencia. Los formatos son:

- OGG Vorbis a 44,1 kHz.
- Efectos en mono para usarlos en 3D. Las dos cinemáticas, `ship_launch` y `jump`, van en estéreo.
- Música y ambientes en estéreo.

## Niveles

| Grupo | Objetivo | Notas |
|---|---|---|
| `sfx/` | unos -14 LUFS | Pico máximo de -1 dBFS y sin silencio al inicio. `ship_launch` queda en -16 LUFS para conservar el golpe de ignición. |
| `music/` | -20 LUFS | Bucles exactos de 114 a 140 s. |
| `amb/` | -22 LUFS | Bucles exactos de 40 a 60 s. Van un poco por debajo de la música para sonar de fondo. |
| `sfx/rover_loop.ogg` | -14 LUFS | Bucle exacto de 2 s. |

## Integración en Godot 4

1. **Bucles:** en el panel Import, activa `Loop` en todo `music/`, en todo `amb/` y en `sfx/rover_loop.ogg`, y pulsa *Reimport*. Ningún bucle tiene silencio ni fundido en los extremos: el final enlaza muestra a muestra con el inicio, así que no hay que ajustar `loop_offset`.
2. **Buses sugeridos:** `Music` en 0 dB, `Ambience` en 0 dB, `SFX` en 0 dB y `Voices` en 0 dB. Los niveles ya vienen equilibrados entre sí.
3. **Música por hora del día:** cambia de pista con un fundido cruzado de 3 a 4 s entre dos `AudioStreamPlayer`. Las pistas de Fronda siguen el ciclo así:
   - `fronda_night` para la noche.
   - `fronda_blue` para el día azul.
   - `fronda_pink` para el día rosa.
   - `fronda_mixed` para la mezcla.
4. **Voces de robot:** `robot_voice_N` se reproduce al hablar o al recibir una orden. Si cada reproducción usa un `pitch_scale` aleatorio entre 0,95 y 1,05, la voz no suena repetitiva. Las personalidades son:
   1. Soñadora
   2. Gruñón
   3. Hiperactiva
   4. Pedante
   5. Tranquilo
   6. Pícaro
   7. Paranoico
   8. Melancólica que canta
5. **`typewriter`:** dura 35 ms y está pensado para sonar con cada letra del texto. Si cada reproducción usa un `pitch_scale` aleatorio entre 0,9 y 1,1, el tecleo suena más natural.
6. **`step`:** conviene variar `pitch_scale` entre 0,9 y 1,1 en cada paso.

## Coherencia musical

El tema principal es una melodía de 8 compases en re menor. Suena con flauta en `menu`, con un timbre alienígena en `intro` y resuelto en re mayor en `finale`. Las canciones con voz de `PROMPTS_CANCIONES.md` usan la misma tonalidad y el mismo tempo.

| Pista | Escala | BPM | Carácter |
|---|---|---|---|
| menu | re eólico | 72 | Misterioso y esperanzado, con el tema |
| intro | re eólico | 64 | Cinemático, con latido y el tema en voz alienígena |
| fronda_blue | mi lidio | 84 | Frío y cristalino |
| fronda_pink | fa mayor | 80 | Cálido, con kalimba orgánica y flauta |
| fronda_mixed | mi♭ lidio aumentado | 76 | Mágico, con campanas en tresillos |
| fronda_night | do♯ dórico | 60 | Misterioso y bioluminiscente |
| ceniza_day | la frigio | 72 | Volcánico y tribal |
| ceniza_night | la frigio dominante | 56 | Brasas y latido |
| nacar_day | si eólico | 66 | Catedral de hielo, con silbido de viento |
| nacar_night | sol♯ eólico | 52 | Congelado y casi inmóvil |
| umbra_day | do menor armónico | 96 | Tormenta tensa, con lluvia y truenos |
| umbra_night | do frigio | 60 | Ruinas inquietantes bajo la lluvia |
| finale | re mayor | 76 | Resolución luminosa del tema |

Cada pista sube de intensidad hacia la mitad del bucle y vuelve a calmarse, de modo que el bucle respira y no se nota dónde empieza.

## Regenerar

Los scripts están en `tools/`. Necesitan Python 3, numpy, scipy y ffmpeg. Cada pista usa semillas fijas, así que el resultado sale idéntico en cada generación:

```
python3 tools/music.py music          # todas las pistas (o: python3 tools/music.py music menu intro)
python3 tools/sfx.py sfx
python3 tools/amb.py amb
```

Para cambiar una pista, edita su entrada en `TRACKS` dentro de `tools/music.py`. Ahí se fijan la tonalidad, el tempo, la progresión de acordes y las capas.

## La canción de las ocho voces (`song/`)

Son las voces con las que el jugador compone con los ecos, el fondo que las acompaña y la canción entera del final. **No son bucles y no hay que activar `Loop`.** Cada voz es un solo archivo estéreo con 28 casillas de 9 s, una por frase, en el orden de `data/systems/song.json`; `song_player.gd` salta a la casilla que toca. Una mezcla de cuatro voces queda en unos -20 LUFS.

| Archivo | Duración | Qué es |
|---|---|---|
| `riko.ogg`, `brisa.ogg`, `kobalt.ogg`, `pixel.ogg`, `orbita.ogg`, `musgo.ogg`, `chatarra.ogg`, `vigia.ogg`, `lira.ogg` | 252 s | Silbido, flauta de caña, bombo, teclado, teremín, bajo de tronco, banjo, trompa y arpa |
| `echo.ogg` | 252 s | La piedra que guarda cada frase; suena al encontrar un eco |
| `bed.ogg` | 54 s | El fondo: seis casillas de acordes |
| `ocho_voces.ogg` | 100,7 s | La canción entera, en re mayor a 76, a -20 LUFS |

Se regeneran con `python3 song.py` desde `tools/audio/` (menos de un minuto). Más en `docs/mecanicas/song.md`.

## Inventario

### sfx/

| Archivo | Duración | Canales | LUFS | Pico |
|---|---|---|---|---|
| `build.ogg` | 1.38 s | mono | -14.3 | -1.0 dBFS |
| `chispa.ogg` | 0.42 s | mono | -14.1 | -6.2 dBFS |
| `click.ogg` | 0.04 s | mono | -14.0 | -1.2 dBFS |
| `deny.ogg` | 0.51 s | mono | -14.0 | -7.5 dBFS |
| `done.ogg` | 1.70 s | mono | -13.9 | -1.0 dBFS |
| `harvest_soft.ogg` | 0.45 s | mono | -14.3 | -1.1 dBFS |
| `harvest_stone.ogg` | 0.43 s | mono | -14.5 | -1.0 dBFS |
| `harvest_wood.ogg` | 0.45 s | mono | -14.1 | -0.8 dBFS |
| `jump.ogg` | 3.00 s | estéreo | -14.2 | -1.3 dBFS |
| `part_found.ogg` | 2.12 s | mono | -14.0 | -0.9 dBFS |
| `pop.ogg` | 0.29 s | mono | -14.3 | -1.1 dBFS |
| `pulse.ogg` | 1.17 s | mono | -14.3 | -0.8 dBFS |
| `quest_done.ogg` | 3.34 s | mono | -14.0 | -1.0 dBFS |
| `robot_voice_1.ogg` | 1.00 s | mono | -13.9 | -2.6 dBFS |
| `robot_voice_2.ogg` | 0.49 s | mono | -14.0 | -3.4 dBFS |
| `robot_voice_3.ogg` | 0.58 s | mono | -14.0 | -5.2 dBFS |
| `robot_voice_4.ogg` | 0.94 s | mono | -14.0 | -4.4 dBFS |
| `robot_voice_5.ogg` | 1.00 s | mono | -14.0 | -1.3 dBFS |
| `robot_voice_6.ogg` | 0.59 s | mono | -14.0 | -2.9 dBFS |
| `robot_voice_7.ogg` | 0.60 s | mono | -14.0 | -5.2 dBFS |
| `robot_voice_8.ogg` | 1.00 s | mono | -14.0 | -2.4 dBFS |
| `rover_loop.ogg` | 2.00 s | mono | -14.0 | -1.0 dBFS |
| `scan.ogg` | 1.50 s | mono | -14.0 | -3.7 dBFS |
| `ship_launch.ogg` | 5.58 s | estéreo | -15.9 | -0.8 dBFS |
| `step.ogg` | 0.25 s | mono | -14.6 | -0.9 dBFS |
| `typewriter.ogg` | 0.03 s | mono | -14.0 | -1.5 dBFS |
| `ui_close.ogg` | 0.54 s | mono | -14.1 | -4.5 dBFS |
| `ui_open.ogg` | 0.49 s | mono | -14.1 | -1.4 dBFS |
| `unlock.ogg` | 2.18 s | mono | -14.1 | -1.0 dBFS |
| `zap.ogg` | 0.55 s | mono | -14.2 | -2.7 dBFS |

### music/

| Archivo | Duración | Canales | LUFS | Pico |
|---|---|---|---|---|
| `ceniza_day.ogg` | 133.33 s | estéreo | -20.0 | -6.0 dBFS |
| `ceniza_night.ogg` | 120.00 s | estéreo | -20.0 | -7.1 dBFS |
| `finale.ogg` | 126.32 s | estéreo | -20.0 | -8.0 dBFS |
| `fronda_blue.ogg` | 114.29 s | estéreo | -20.0 | -8.3 dBFS |
| `fronda_mixed.ogg` | 113.68 s | estéreo | -20.0 | -8.6 dBFS |
| `fronda_night.ogg` | 128.00 s | estéreo | -20.0 | -6.9 dBFS |
| `fronda_pink.ogg` | 120.00 s | estéreo | -20.0 | -7.8 dBFS |
| `intro.ogg` | 120.00 s | estéreo | -20.0 | -8.3 dBFS |
| `menu.ogg` | 133.33 s | estéreo | -20.0 | -7.5 dBFS |
| `nacar_day.ogg` | 116.36 s | estéreo | -20.0 | -8.9 dBFS |
| `nacar_night.ogg` | 120.00 s | estéreo | -20.0 | -7.2 dBFS |
| `umbra_day.ogg` | 140.00 s | estéreo | -20.0 | -5.1 dBFS |
| `umbra_night.ogg` | 128.00 s | estéreo | -20.0 | -7.1 dBFS |

### amb/

| Archivo | Duración | Canales | LUFS | Pico |
|---|---|---|---|---|
| `forest_day.ogg` | 48.00 s | estéreo | -22.2 | -10.2 dBFS |
| `forest_night.ogg` | 52.00 s | estéreo | -22.0 | -5.2 dBFS |
| `ice_wind.ogg` | 50.00 s | estéreo | -22.1 | -9.0 dBFS |
| `lava.ogg` | 40.00 s | estéreo | -22.2 | -2.2 dBFS |
| `storm.ogg` | 60.00 s | estéreo | -22.2 | -9.7 dBFS |
