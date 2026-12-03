# Ouvrir les portes de l’Académie

Sur une installation neuve, la fiche des nouveautés s’ouvrait devant le survol. Lorsque le joueur finissait de lire, une partie de l’arrivée avait déjà eu lieu derrière la fiche. Le survol animé commence désormais à la fermeture des nouveautés. Le bouton **Ouvrir les portes** déclenche deux battants de vitrail qui se séparent devant la fondation. Le bouton **Entrer à l’Académie** reste disponible pendant toute la révélation.

| Moment | Main | Deuxième passe |
|---|---|---|
| Première lecture des nouveautés | [Fiche](avant/titre-invitation.png) | [Invitation et sceau](apres/titre-invitation.png) |
| Après la fermeture de la fiche | [Survol](avant/titre-portail.png) | [Vantaux](apres/titre-portail.png) · [Comparaison animée](apres/titre-portail.gif) |
| Titre dégagé | [Lettrage](avant/titre-sceau.png) | [Sceau de la lanterne et lettres dorées](apres/titre-sceau.png) |

Le motif du vitrail est une seule texture de 216 × 932. La moitié droite utilise son reflet. Le contrôle temporaire déplace les deux images et se libère après 2,45 secondes. Une sauvegarde existante conserve le trajet direct sur sa vraie cité et bénéficie du nouveau lettrage. En mouvement réduit ou économie d’énergie, la scène montre d’emblée la pose fixe. L’entrée en vallée connectée et les notes de version gardent leurs points d’accès.

Le thème déjà publié, `assets/audio/musique/theme.ogg`, continue sur le lecteur musical du jeu. Lire les nouveautés prend autant de temps que le souhaite le joueur. Fermer la fiche fait commencer la caméra et laisse la lecture du thème se poursuivre. Le volume et l’interrupteur général restent ceux des Réglages.

Le [pilote de première visite](../tests/title_portal_capture.gd) ouvre une fondation vierge sur les deux versions, ferme la fenêtre via son bouton, fixe la lumière du survol à 18 h 30 pour la comparaison et vérifie le flux audio sur le bus Musique. Il rejoue ensuite le titre en mouvement réduit. Le thème a été testé sous pilote Dummy. Le GIF conserve une image sur deux sur 145 images rendues à 30 i/s.
