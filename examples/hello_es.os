# Osumium en un minuto. Para ejecutarlo:  osumium hello_es.os

nombre = "mundo"
imprimir("¡Hola, {nombre}!")

# Los decimales son exactos: nada de 0.30000000000000004
imprimir(0.1 + 0.2)
imprimir(0.1 + 0.2 == 0.3)

# Los números llevan unidades, y las unidades se convierten solas
imprimir(60 km/h * 90 min)
imprimir(1500 W * 3 h -> kWh)
imprimir(redondear((2 h + 35 min) / 42.195 km -> min/km, 2))

# Los porcentajes funcionan como en la vida diaria
precio = €80
imprimir(precio + 21%)
imprimir(precio - 25%)

# Las listas empiezan en 1, como cuando contamos
frutas = ["manzana", "naranja", "cereza"]
imprimir(frutas[1], frutas[-1], longitud(frutas))

función gritar(palabra) {
  "¡" + mayúsculas(palabra) + "!"
}

para f en frutas {
  imprimir(gritar(f))
}

prueba "el IVA de un precio" {
  afirmar €80 + 21% == €96.80
}

prueba "las listas empiezan en 1" {
  afirmar frutas[1] == "manzana"
}
