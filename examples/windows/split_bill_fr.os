# Partager l’addition : écrivez le montant, et voyez ce que chacun paie.
# osumium split_bill_fr.os ouvre la fenêtre dans votre navigateur.

fenêtre "Partager l’addition" {
  addition = lire("Addition", 72.40 €)
  pourboire = curseur("Pourboire (%)", 0..20, 5)
  personnes = curseur("Personnes", 1..12, 4)

  total = arrondir(addition * (100 + pourboire) / 100, 2)
  rangée {
    afficher_en_grand("Avec le pourboire", total)
    afficher_en_grand("Par personne", plafond(total / personnes * 100 / 1 €) / 100 * 1 €)
  }
}
