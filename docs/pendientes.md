# Pendientes de Ruby1

Lista viva de pedidos. **Para agregar algo, pégalo en "Nuevos pedidos"** (como venga, sin formato); lo
ordenamos y repartimos nosotros. `[x]` = hecho (con el commit), `[ ]` = pendiente, `[~]` = en curso.

## Nuevos pedidos (pegar aquí)

-

## Pendiente (próxima sesión)

- [ ] **Interior trenzado** (@claude): los 4 pisos de la fábrica con la misma idea de las afueras (rutas que
      se separan y se juntan; la semilla decide cuál conviene). Primero piloto A/B con `--braid-indoor-pilot-a/-b`.
- [ ] **Recorrer las bajadas de la vuelta jugando** (salas `*_rev.tscn`), sobre todo los interiores de 4 pisos:
      confirmar que no hay tramos trabados al bajar. Si alguno lo está, se arregla en el generador.
- [ ] **Probar con mando** lo que solo se verificó con pruebas automáticas: final completo (carrera → duelo →
      fusión → vuelta por el mapa → cinemática) y las afueras trenzadas con temas.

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
- [x] Vuelta del León Rojo como segunda run por el mapa (`2fbbe9e`): desde la Torre, paneles nuevos o los de
      la ida (en dorado), fuentes visibles antes de elegir, cada fábrica al revés (arena → interior → afueras,
      salas `*_rev.tscn`, `7a155fb`) sin extractores ni guardias obligatorios; morir cierra la run; al llegar,
      la cinemática del Árbol Madre.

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
      (canal, patio, viaducto, silos, desguace) (`46e19d9`).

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
