# Osumium en une minute. Pour le lancer :  osumium hello_fr.os

nom = "le monde"
afficher("Bonjour, {nom} !")

# Les nombres à virgule sont exacts : jamais de 0.30000000000000004
afficher(0.1 + 0.2)
afficher(0.1 + 0.2 == 0.3)

# Les nombres ont des unités, et les unités se convertissent toutes seules
afficher(60 km/h * 90 min)
afficher(1500 W * 3 h -> kWh)
afficher(arrondir((2 h + 35 min) / 42.195 km -> min/km, 2))

# Les pourcentages marchent comme dans la vie de tous les jours
prix = €80
afficher(prix + 20%)
afficher(prix - 25%)

# Les listes commencent à 1, comme quand on compte
fruits = ["pomme", "banane", "cerise"]
afficher(fruits[1], fruits[-1], longueur(fruits))

fonction crier(mot) {
  majuscules(mot) + " !"
}

pour f dans fruits {
  afficher(crier(f))
}

test "la TVA sur un prix" {
  vérifier €80 + 20% == €96
}

test "les listes commencent à 1" {
  vérifier fruits[1] == "pomme"
}
