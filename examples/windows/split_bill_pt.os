# Dividir a conta: escreva quanto deu e veja quanto cada pessoa paga.
# osumium split_bill_pt.os abre a janela no seu navegador.

janela "Dividir a conta" {
  conta = ler("Conta", R$186.90)
  serviço = controle_deslizante("Serviço (%)", 0..20, 10)
  pessoas = controle_deslizante("Pessoas", 1..12, 4)

  total = arredondar(conta * (100 + serviço) / 100, 2)
  fileira {
    mostrar_grande("Com o serviço", total)
    mostrar_grande("Cada pessoa", teto(total / pessoas * 100 / R$1) / 100 * R$1)
  }
}
