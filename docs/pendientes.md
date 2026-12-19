# Pendientes de Ruby1

Lista viva de pedidos del usuario que todavía no están implementados. Al terminar uno, se borra de aquí
y se menciona el commit en el reporte.

## Tanda en curso (aprobada)

- [ ] **Duelo contra el León Blanco** (@claude). Usa el resultado de la carrera del Sol (`RunState.sun_race`:
      tiempo, si ganaste, vida con la que llegas). Si le ganas, el León no tiene buff; si pierdes, empieza
      con una ventaja visible que se rompe con un parry (no más vida). Repertorio armado con los movimientos
      que más usaste en la carrera (dash, uppercut, pesado). Probar dos llegadas: ganar con poca vida y
      perder con mucha.
- [ ] **Pruebas en rojo desde antes** (@claude): `test_speedrun` (nodo nulo), `test_art_refresh`,
      `test_combat_revision`. Arreglarlas antes de tocar el combate del duelo.
- [ ] **Acceso a todos los extractores** (@claude): comprobar en las 12 variantes que cada puesto tiene
      un acceso libre (silos, torretas, entrada, fosos). Los silos ya los corrigió `b44c976`.
- [ ] **La vuelta en una sola sala** (@default-this-device): León Rojo con tinte rojo provisional, SSS fijo
      y salida por un atajo que no existía a la ida. Sin extractores ni jefes.
- [ ] **Rutas de fábrica** (después, entre los dos): la ruta rápida y la segura se reencuentran sin
      retroceder, y la semilla cambia qué camino conviene.

## Siguiente tanda (pedido del usuario, 2026-12-18)

1. **Entrada a las afueras más larga.** El tramo antes de la primera compuerta destructible debe ser
   mucho más largo: correr hasta reventarla, con sensación de irrumpir en la base enemiga.
2. **Paredes de enredaderas de la arena de jefes aún más cortas:** lo justo para un wallrun y subir.
3. **Salto en mantle (nueva mecánica).** Durante el mantle, apretar salto lanza a Viridy hacia adelante
   y arriba, como un monkey de parkour. Hoy el mantle pierde la velocidad acumulada; esto da una forma
   activa de conservarla.
4. **Menos cooldown en el dash attack**, para que sea más entretenido.
5. **Torretas más amenazantes:** que disparen casi igual que los robots disparadores.
6. **Lámparas celestes de las vallas eléctricas destructibles y rebotables con heavy aéreo.** Si se
   destruyen las dos, la valla se desactiva.
7. **Prensas más legibles:** se confunden con el escenario por el color. Agregar un indicador de la zona
   que van a aplastar, como el aviso de las trampas eléctricas.
8. **Indicador de ataque de los enemigos a media altura.** Hoy sale abajo; debe aparecer más o menos
   donde sale el ataque, para que el jugador lea la dirección y pueda parrear.

## Decisiones ya tomadas (no reabrir)

- Wrath of Nature contra jefes abre un Critical Rush, no ejecuta. Con Ira encadenada no se puede volver a
  capturar al mismo jefe en la misma activación.
- Carrera del Sol: los checkpoints guardan la posición, no la vida; morir reinicia el Sol con el reloj y
  el León corriendo. Récords por versión del circuito.
