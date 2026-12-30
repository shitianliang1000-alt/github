# El costo de combustible de un viaje, escrito en español.

función costo(distancia, consumo, precio) {
  devolver distancia * consumo * precio
}

distancia = 350 km
consumo = 6.5 L / 100 km
precio = €1.65/L

total = costo(distancia, consumo, precio)
imprimir("Combustible: {distancia * consumo}")
imprimir("Costo: {redondear(total, 2)}")

para persona en ["Ana", "Luis", "Marta"] {
  imprimir("{persona} paga {redondear(total / 3, 2)}")
}

prueba "el costo de 100 km" {
  afirmar costo(100 km, consumo, precio) == €10.725
}
