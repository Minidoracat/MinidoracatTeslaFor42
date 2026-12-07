# Tutoriel : créer un Cybertruck de police noir et blanc

[English](TUTORIAL.md)

Ce guide pas à pas va du gabarit vierge jusqu'au véhicule en jeu. Les règles détaillées de chaque champ sont dans le [guide de l'auteur](README.md) ; cette page suit simplement le parcours une fois.

![Résultat : un Cybertruck de police noir et blanc en jeu, à côté d'un Cybertruck d'origine](tutorial/result.jpg)

## Ce qu'il vous faut

- Project Zomboid Build 42 avec [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) abonné (`42.22.2-0.16.0` ou plus récent).
- Un éditeur d'images avec calques enregistrant en PNG transparent (Krita, GIMP, Photopea, Photoshop conviennent tous).
- Pour tester l'outil sans dessiner, téléchargez les cinq vues d'exemple
  ([gauche](tutorial/sample/left.png), [droite](tutorial/sample/right.png), [dessus](tutorial/sample/top.png), [avant](tutorial/sample/front.png), [arrière](tutorial/sample/rear.png)) et passez directement à l'étape 3.

## Étape 1 : choisir le véhicule et télécharger les gabarits

Ouvrez l'outil : <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Il tourne dans votre navigateur et ne téléverse rien. La langue et le thème clair / sombre sont en haut à droite.

![Étape 1 à l'écran](tutorial/fr/step1.png)

1. **Modèle** : choisissez `Tesla Cybertruck (Cyberbeast)`.
2. **Couleur de base (zones non peintes)** : choisissez `Noir furtif`. Tout ce que vous ne peignez pas prend cette couleur ; pour une voiture de police noir et blanc, il suffit donc de peindre les zones blanches.
3. **Finition de la peinture** : choisissez `Brillant` (le Cybertruck démarre sur `Inox`).
4. Cliquez sur **Télécharger les 5 gabarits (.zip)** et décompressez l'archive. Vous obtenez `cybertruck_template_left.png` ainsi que les gabarits droite, dessus, avant et arrière.

## Étape 2 : peindre sur les gabarits

Un gabarit ressemble à ceci. La carrosserie (zone claire) reçoit la peinture ; les vitres, phares, roues et garnitures gris foncé restent d'origine quoi que vous peigniez dessus.

![Le gabarit de la vue gauche](tutorial/template-left.png)

Ouvrez le gabarit dans votre éditeur, **ajoutez un nouveau calque** et peignez sur ce calque :

![Un calque au-dessus du gabarit : panneau de porte blanc, POLICE, insigne, LOUISVILLE](tutorial/paint-layers.png)

Quand vous avez fini, **masquez le calque du gabarit** et enregistrez en PNG. L'image enregistrée ne contient que ce que vous avez peint ; le reste est transparent (le damier gris ci-dessous représente la transparence) :

![L'image exportée : uniquement les parties peintes, le reste transparent](tutorial/paint-export.png)

Faites de même pour les cinq vues. Gardez à l'esprit :

- Conservez exactement la taille du gabarit pour chaque image. Ne recadrez pas et ne redimensionnez pas.
- La vue droite montre la voiture vue de son côté droit : écrivez le texte à l'endroit, sans effet miroir.
- Vous pouvez omettre une vue ; ce côté gardera la couleur de base.
- Écrivez en grand : au moins 64 px de haut sur le gabarit, sinon le texte sera flou en jeu.
- Laissez `left`, `right`, `top`, `front` ou `rear` dans chaque nom de fichier : l'outil s'en sert pour placer l'image au bon endroit.
- Plus d'infos dans le guide de l'auteur, « [Drawing tips](README.md#drawing-tips) ».

## Étape 3 : déposer les images et vérifier l'aperçu

![Étape 3 à l'écran](tutorial/fr/step3.png)

1. Glissez les cinq PNG en une fois sur **Déposez jusqu'à 5 PNG ici ensemble** (ou cliquez sur **Choisir des fichiers** pour les sélectionner).
2. Chaque image se place dans son emplacement selon son nom. Un emplacement accepte aussi une image seule : glissez-la dessus ou cliquez sur son bouton **Parcourir**.
3. Cochez **Ajouter des gyrophares** pour obtenir la rampe avec sirène sur le toit ; le menu **Couleur des optiques** juste dessous garde **Rouge / bleu (police)** ou passe à **Rouge / rouge (pompiers)** ou **Bleu / bleu (ambulance)**. La ligne suivante, **Ajouter une barre de poussée de police**, ajoute une barre sur le pare-chocs avant (Cybertruck, Model 3, Model Y, Model X) ; cet exemple la laisse décochée. La Model 3 propose aussi **Ajouter un lumineux de taxi sur le toit**.
4. L'aperçu à droite se met à jour tout seul. **Aperçu 3D** montre la voiture : glissez pour tourner, molette pour zoomer. Les rendus brillant et mat restent des approximations du jeu.
5. **Texture à plat** affiche toute la texture dépliée telle que le jeu l'utilise. Si un élément est mal placé, corrigez-le dans votre éditeur et déposez de nouveau l'image.

## Étape 4 : nommer et télécharger

![Étape 4 à l'écran](tutorial/fr/step4.png)

1. **Nom affiché en jeu** : par exemple `Louisville Police` (affiché dans l'application du téléphone et sur le tableau de bord).
2. **Suffixe d'ID de la livrée** : par exemple `Patrol`.
3. **Mod ID** : par exemple `MyPoliceTesla`. Lettres ASCII, chiffres et tiret bas uniquement.
4. **Nom du mod (facultatif)** : par exemple `My Police Tesla`. Les joueurs le voient dans la liste des mods ; laissé vide, il reprend le Mod ID.
5. L'encadré dessous affiche l'ID de ce véhicule en jeu : `Base.MyPoliceTesla_Cybertruck_Patrol`.
6. Cliquez sur **Télécharger le pack de mod (.zip)**.
7. Un encadré vert indique où décompresser et répète l'ID du véhicule pour le faire apparaître.
8. Pour ajouter d'autres livrées dans le même pack (même voiture ou une autre), cliquez sur **+ Ajouter une autre livrée au pack** avant de télécharger : cette livrée passe dans la liste, les deux noms se vident et vous créez la suivante depuis l'étape 1. **Télécharger le pack de mod (.zip)** réunit ensuite la liste et la livrée affichée dans un seul zip.

Le Mod ID et les IDs des véhicules ne peuvent plus changer après publication : les modifier transforme les voitures des sauvegardes existantes en d'autres véhicules. Choisissez-les avant de remplir les champs.

## Étape 5 : installer

Décompressez le zip dans `%USERPROFILE%\Zomboid\mods\`. Vous devez obtenir :

```
Zomboid\mods\MyPoliceTesla\
├─ README.txt
├─ common\ …
└─ 42\
   ├─ mod.info
   └─ media\ …
```

Lancez le jeu et activez à la fois **Tesla Collection** et votre **My Police Tesla** dans la liste des mods.

## Étape 6 : voir le véhicule en jeu

Un pack de livrées ne place pas ses véhicules tout seul dans le monde. Faites-en apparaître un d'abord avec l'outil de spawn debug ou admin ; l'ID du véhicule est `Base.MyPoliceTesla_Cybertruck_Patrol`.

![Le résultat sous quatre angles](tutorial/result.jpg)

C'est un Cybertruck en tout point : batterie, recharge, tableau de bord, application téléphone et améliorations fonctionnent comme sur le véhicule d'origine, seule l'apparence change. Appuyez sur V pour ouvrir le menu radial et commander les gyrophares et la sirène.

## Plus tard : ajouter des livrées au même pack

Gardez le fichier zip. Pour lui ajouter d'autres véhicules un autre jour :

![Ajout à un pack créé précédemment](tutorial/fr/step7.png)

1. Ouvrez l'outil et, avant de rien ajouter, déposez l'ancien zip sur **Vous avez déjà un pack de livrées ? Déposez son .zip ici pour en ajouter** (ou cliquez sur **Choisir un .zip**).
2. Le Mod ID est verrouillé sur celui du pack afin que les voitures déjà présentes dans les sauvegardes conservent leur ID. **Vider le pack** le déverrouille.
3. Les anciennes livrées passent en tête de liste, marquées « Chargé depuis » suivi du nom du zip. Elles ne peuvent pas être retirées une par une : leurs voitures dans les sauvegardes deviendraient d'autres voitures.
4. Créez la nouvelle livrée (étapes 1 à 4) et cliquez sur **Télécharger le pack de mod (.zip)**. Décompressez par-dessus l'ancien dossier dans `Zomboid\mods\`. Si vous avez modifié `mod.info` ou `README.txt` à la main, l'outil garde votre version et liste les lignes qu'il aurait ajoutées ; les autres fichiers ajoutés au pack reviennent intacts.

## Suite

- Faire apparaître le véhicule tout seul dans le monde (sur le parking d'un commissariat, par exemple) : guide de l'auteur, « [4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world) ».
- À lire avant de publier sur le Workshop : « [5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe) » et « [6. Licence](README.md#6-licence) ».
- La livrée ne s'affiche pas, ou le véhicule ne se comporte pas comme une Tesla : cherchez `livery <id> refused` dans `console.txt` ; les causes sont listées à la section 2 du guide de l'auteur.
