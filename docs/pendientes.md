# Pendientes de Ruby1

Lista viva de pedidos. **Para agregar algo, pégalo en "Nuevos pedidos"** (como venga, sin formato); lo
ordenamos y repartimos nosotros. `[x]` = hecho (con el commit), `[ ]` = pendiente, `[~]` = en curso.

## Nuevos pedidos (pegar aquí)

-

## En curso

- [~] **Vuelta del León Rojo como segunda run por el mapa de paneles** (@default-this-device).
      Reglas aprobadas por el usuario:
      - Se parte desde la Torre y se puede elegir **cualquier hexágono vecino** hacia el Árbol Madre, también
        los no visitados; la ruta de la ida aparece marcada.
      - Cada etapa se juega **al revés**: desde la antena (arena) / la salida hasta la entrada.
      - La vida funciona igual que en la primera parte: **si mueres, se acaba la run**.
      - Las **fuentes y desvíos de riesgo se ven antes de elegir** panel.
      - Al llegar al Árbol Madre: la cinemática de devolver el Ruby1 (ya hecha).
      - La sala piloto actual (`red_return.tscn`) queda como salida de la Torre al mapa.
- [~] **Generación trenzada en las fábricas** (@claude). Afueras hechas (ver abajo); falta el **interior**
      (4 pisos) con la misma idea: rutas que se separan y se juntan, la semilla decide cuál conviene.

## Hecho

### Final de la run
- [x] Carrera del Sol horizontal contra el fantasma del León Blanco, récord por versión (`07fbdb3`).
- [x] 14 fps en el mundo del Sol: lava animada solo en pantalla (`99dec13`).
- [x] Duelo contra el León Blanco tras la carrera; repertorio según tus movimientos (`6aafcee`).
- [x] Buff del ganador de la carrera: **un revive** (tuyo o del León); morir sin revive reinicia el duelo con
      la vida de llegada (`e1b63d9`).
- [x] Fusión con el Ruby1 → vuelta del León Rojo (sala piloto, `2135cf2`) → cinemática de devolver el Ruby1
      al Árbol Madre con resumen (`c6813a4`).
- [x] Arte del León Rojo: tinte rojo provisional, se da por hecho.

### Fábricas
- [x] Entrada a las afueras mucho más larga (explanada de 2600 px) (`8366bcb`).
- [x] Prensas en óxido con aviso rojo de la zona que aplastan (`8366bcb`).
- [x] Paredes de enredaderas de la arena cortas (140 px) con escalón al pozo (`c62b8d4`).
- [x] Sin plataforma sobre el guardián; aparece en cualquier piso de la arena (`c62b8d4`).
- [x] Silos y contenedores: fondo con borde superior atravesable (`c62b8d4`).
- [x] Recintos de extractores cerrados (compuerta obligatoria) y a ras para seguir el wallrun (`e1b63d9`).
- [x] Acceso libre a todos los extractores (prueba `tests/tools/test_extractor_clearance.py`) (`b44c976`, `08eeddf`).
- [x] Torretas: fijan la mira y disparan ráfagas de tres (`3b2fb05`).
- [x] Lámparas de las vallas eléctricas rompibles y rebotables con pesado aéreo (`3b2fb05`).
- [x] Afueras trenzadas: pilotos A/B (`79eb574`) y las 6 afueras de la run generadas así, con temas
      (canal, patio, viaducto, silos, desguace).

### Movimiento y combate
- [x] Vapor como jump pad a ras de suelo, más rápido (`07fbdb3`, `bd429ea`).
- [x] Salto con impulso al trepar (monkey) (`c0d8c33`).
- [x] Menos cooldown en el dash attack (0,38 s) (`53f2e91`).
- [x] Indicador de ataque enemigo a la altura del arma (`40c91a9`).
- [x] Mejoras elementales de pesados: se activan al primer golpe con recarga de 3 s (`3b2fb05`).
- [x] Ejecución certera como parte base del kit (`3b2fb05`).
- [x] Critical Rush termina al llegar al máximo de golpes; la barra muestra el tiempo restante (`3b2fb05`).
- [x] Pruebas en rojo arregladas (`08eeddf`, `a8d5dc0`, `03c814f`).

## Decisiones ya tomadas (no reabrir)

- Wrath of Nature contra jefes abre un Critical Rush, no ejecuta. Con Ira encadenada no se puede volver a
  capturar al mismo jefe en la misma activación.
- Carrera del Sol: los checkpoints guardan la posición, no la vida; morir reinicia el Sol con el reloj y
  el León corriendo. Récords por versión del circuito.
- El León Blanco solo tiene el revive como ventaja (nada de anunciar más rápido ni pegar más fuerte).
