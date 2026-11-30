# Territoires hexagonaux Implementation Plan

> Mise en œuvre en solo, avec les tests Godot du projet et une vérification graphique en portrait.

**Objectif.** Depuis l’onglet Territoires, étendre la frontière de la capitale, construire une exploitation, protéger une case voisine et fonder un bourg qui continue à travailler après fermeture.

- [x] Écrire le test du parcours de conquête, des gains d’influence, de la protection et de la reprise hors ligne. Implémenter le plan fixe et le moteur territorial, puis vérifier la sauvegarde.
- [x] Ajouter la carte hexagonale Godot, le panneau de case et les commandes du bourg. Le bilan d’absence rapporte les événements territoriaux et le bouton Suivre ouvre la case concernée. Vérifier la manipulation en portrait.
- [x] Valider les spécialités productives et la recherche, la pénurie et le ravitaillement. Vérifier une copie de la partie existante, la recette complète et le lancement de l’exécutable Windows.

La progression sur la carte se joue en solo. La partie hébergée conserve son parcours validé. Le prototype territorial utilise des délais courts pour les essais. La roadmap reste la référence pour l’équilibrage de durée et les paliers des bâtiments de la capitale.

**Vérification.** Sept suites passent en mode headless. Le parcours graphique vérifie la sélection d’une case, le zoom à deux doigts, le glissement et les panneaux en portrait à 390 × 844 et 360 × 780. L’exécutable Windows a été lancé avec une copie de la sauvegarde existante, puis ouvert sur le PC. Deux clients Windows ont également rejoué le parcours de la vallée hébergée avec l’exécutable.
