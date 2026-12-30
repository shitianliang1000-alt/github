# Osumium em um minuto. Para executar:  osumium hello_pt.os

nome = "mundo"
mostrar("Olá, {nome}!")

# Os números decimais são exatos: nada de 0.30000000000000004
mostrar(0.1 + 0.2)
mostrar(0.1 + 0.2 == 0.3)

# Os números têm unidades, e as unidades se convertem sozinhas
mostrar(60 km/h * 90 min)
mostrar(1500 W * 3 h -> kWh)
mostrar(arredondar((2 h + 35 min) / 42.195 km -> min/km, 2))

# As porcentagens funcionam como no dia a dia
conta = 120 BRL
mostrar(conta + 10%)
mostrar(conta - 25%)

# As listas começam em 1, como quando contamos
frutas = ["maçã", "banana", "cereja"]
mostrar(frutas[1], frutas[-1], tamanho(frutas))

função gritar(palavra) {
  maiúsculas(palavra) + "!"
}

para f em frutas {
  mostrar(gritar(f))
}

teste "a taxa de serviço de 10%" {
  verificar 120 BRL + 10% == 132 BRL
}

teste "as listas começam em 1" {
  verificar frutas[1] == "maçã"
}
