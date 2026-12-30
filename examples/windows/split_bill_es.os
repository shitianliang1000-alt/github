# Dividir la cuenta: escribe cuánto es y mira cuánto paga cada persona.
# osumium split_bill_es.os abre la ventana en tu navegador.

ventana "Dividir la cuenta" {
  cuenta = leer("Cuenta", 64.50 €)
  propina = deslizador("Propina (%)", 0..20, 5)
  personas = deslizador("Personas", 1..12, 4)

  total = redondear(cuenta * (100 + propina) / 100, 2)
  fila {
    mostrar_grande("Con la propina", total)
    mostrar_grande("Cada persona", techo(total / personas * 100 / 1 €) / 100 * 1 €)
  }
}
