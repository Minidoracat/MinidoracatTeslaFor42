# Tutoriel : créer un Cybertruck de police noir et blanc

[English](TUTORIAL.md)

Ce guide pas à pas va du gabarit vierge jusqu'au véhicule en jeu. Les règles détaillées de chaque champ sont dans le [guide de l'auteur](README.md) ; cette page suit simplement le parcours une fois.

![Résultat : un Cybertruck de police noir et blanc en jeu, à côté d'un Cybertruck d'origine](tutorial/result.jpg)

Il y a deux façons de créer une livrée :

- **Juste une nouvelle couleur** : choisissez une couleur, nommez la livrée et téléchargez. Ni éditeur d'images ni gabarits. Le Cybertruck rose juste en dessous prend une minute.
- **Avec des graphismes** : peignez sur les gabarits de la voiture dans un éditeur d'images et déposez les images dans l'outil. Les étapes 1 à 6 créent ainsi la voiture de police.

Les accessoires (gyrophares, barre de poussée, lumineux de taxi) ne demandent pas non plus d'éditeur d'images : vous pouvez les ajouter à une couleur unie.

## Ce qu'il vous faut

- Project Zomboid Build 42 avec [Tesla Collection](https://steamcommunity.com/sharedfiles/filedetails/?id=3829501237) abonné (`42.22.2-0.16.0` ou plus récent).
- Pour les graphismes uniquement : un éditeur d'images avec calques enregistrant en PNG transparent (Krita, GIMP, Photopea, Photoshop conviennent tous).
- Pour tester les graphismes sans dessiner, téléchargez les cinq vues d'exemple
  ([gauche](tutorial/sample/left.png), [droite](tutorial/sample/right.png), [dessus](tutorial/sample/top.png), [avant](tutorial/sample/front.png), [arrière](tutorial/sample/rear.png)) et passez directement à l'étape 3.

## Démarrage rapide : un Cybertruck rose, sans dessiner

Ouvrez l'outil : <https://minidoracat.github.io/MinidoracatTeslaFor42/livery/>

Il tourne dans votre navigateur et ne téléverse rien. La langue, le thème clair / sombre et ce tutoriel sont en haut à droite (dans le menu sur un écran étroit).

![Un Cybertruck rose nommé Pink, prêt à télécharger](tutorial/fr/solid.png)

1. Sous **Véhicule et peinture**, **Modèle** : choisissez `Tesla Cybertruck (Cyberbeast)`.
2. Cliquez sur la couleur **Personnalisée** et tapez `#EE91AF`. L'aperçu devient rose. Gardez la **Finition de la peinture** de départ de la voiture.
3. **Graphismes et accessoires (facultatif)** indique « Peinture unie · aucune image requise » : laissez-le fermé.
4. Sous **Nom et téléchargement**, **Nom affiché en jeu** : tapez `Pink`.
5. L'outil remplit les ID pour vous : un Mod ID comme `Paint_7K3M9Q` (`Paint_` et six lettres ou chiffres au hasard) et le suffixe d'ID de livrée `L01`. L'ID du véhicule sous l'aperçu ressemble à `Base.Paint_7K3M9Q_Cybertruck_L01`. Vous pouvez les changer dans **Personnaliser les ID et le nom du mod** avant d'ajouter la livrée à la liste ou de la télécharger (l'étape 4 montre comment).
6. Cliquez sur **Télécharger le pack de mod (.zip)**, puis installez et faites apparaître la voiture comme aux étapes 5 et 6.

## Étape 1 : choisir le véhicule et la peinture, puis télécharger les gabarits

![Étape 1 à l'écran](tutorial/fr/step1.png)

1. **Modèle** : choisissez `Tesla Cybertruck (Cyberbeast)`.
2. **Couleur de base (zones non peintes)** : cliquez sur `Noir furtif`. Tout ce que vous ne peignez pas prend cette couleur ; pour une voiture de police noir et blanc, il suffit donc de peindre les zones blanches. Chaque couleur affiche son nom et son code hexadécimal ; vous pouvez aussi les choisir au clavier.
3. **Finition de la peinture** : choisissez `Brillant` (le Cybertruck démarre sur `Inox`).
4. Dans **Graphismes et accessoires (facultatif)**, ouvrez **Ajouter des graphismes · gabarits et PNG**.
5. Cliquez sur **Télécharger les 5 gabarits (.zip)** et décompressez l'archive. Vous obtenez `cybertruck_template_left.png` ainsi que les gabarits droite, dessus, avant et arrière. Ce zip sert uniquement à dessiner : ce n'est pas un mod et il ne s'installe pas.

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

## Étape 3 : déposer les images, ajouter des accessoires et vérifier l'aperçu

![Étape 3 à l'écran](tutorial/fr/step3.png)

1. Sous **Ajouter des graphismes · gabarits et PNG**, glissez les cinq PNG en une fois sur **Déposez jusqu'à 5 PNG ici ensemble** (ou cliquez sur **Choisir des fichiers** pour les sélectionner).
2. Chaque image se place dans son emplacement selon son nom. Un emplacement accepte aussi une image seule : glissez-la dessus ou cliquez sur son bouton **Parcourir**. Si une image n'a pas la taille du gabarit, son emplacement l'indique et ce côté garde la couleur de base jusqu'à ce que vous la remplaciez.
3. Ouvrez **Ajouter des accessoires** et choisissez **Ajouter des gyrophares** pour obtenir la rampe avec sirène sur le toit ; le menu **Couleur des optiques** garde **Rouge / bleu (police)** ou passe à **Rouge / rouge (pompiers)** ou **Bleu / bleu (ambulance)**. Les gyrophares et le lumineux de taxi se partagent le toit : vous choisissez l'un des deux ou **Aucun accessoire de toit** (la Model 3 propose aussi **Ajouter un lumineux de taxi sur le toit**). **Ajouter une barre de poussée de police** ajoute une barre sur le pare-chocs avant (Cybertruck, Model 3, Model Y, Model X) ; cet exemple la laisse décochée.
4. L'aperçu à droite se met à jour tout seul. **Aperçu 3D** montre la voiture : glissez pour tourner, molette pour zoomer, ou utilisez les boutons de **Rotation et zoom**. Les rendus brillant et mat restent des approximations du jeu.
5. **Texture à plat** affiche toute la texture dépliée telle que le jeu l'utilise. Si un élément est mal placé, corrigez-le dans votre éditeur et déposez de nouveau l'image.

Changer de véhicule efface les images (chaque voiture a ses propres gabarits) ; l'outil demande confirmation avant.

## Étape 4 : nommer et télécharger

![Étape 4 à l'écran](tutorial/fr/step4.png)

1. **Nom affiché en jeu** : `Louisville Police` (affiché dans l'application du téléphone et sur le tableau de bord).
2. Ouvrez **Personnaliser les ID et le nom du mod**. L'outil a déjà rempli un Mod ID et un suffixe ; cet exemple les remplace :
   - **Suffixe d'ID de la livrée** : `Patrol`.
   - **Mod ID** : `MyPoliceTesla`. Lettres ASCII, chiffres et tiret bas uniquement.
   - **Nom du mod (facultatif)** : `My Police Tesla`. Les joueurs le voient dans la liste des mods ; laissé vide, il reprend le Mod ID.
3. L'ID du véhicule sous l'aperçu est l'ID de cette voiture en jeu : `Base.MyPoliceTesla_Cybertruck_Patrol`.
4. Cliquez sur **Télécharger le pack de mod (.zip)**. La ligne sous le bouton rappelle que la voiture n'apparaît pas toute seule dans le monde : vous la faites apparaître après l'installation.

Le Mod ID et les ID des véhicules ne peuvent plus changer après publication : les modifier transforme les voitures des sauvegardes existantes en d'autres véhicules. Changez-les avant d'ajouter la livrée à la liste ou de la télécharger pour la première fois ; ensuite, le pack les conserve.

Après le téléchargement, un encadré indique la suite :

![L'encadré après le téléchargement : décompresser, activer les deux mods, faire apparaître la voiture](tutorial/fr/done.png)

- Où décompresser et quel fichier vérifier (étape 5), et les deux mods à activer.
- **Faire apparaître votre véhicule** : comment le faire apparaître (étape 6), avec l'ID du véhicule et un bouton **Copier**.
- Gardez le zip : il vous servira pour ajouter d'autres livrées à ce pack plus tard.
- **Retoucher cette livrée et la retélécharger** : modifiez quelque chose et téléchargez de nouveau. Le zip contient toujours une seule livrée.
- **Ajouter à la liste et en créer une autre** : voir la section suivante.

### Plusieurs livrées dans le même pack

Le téléchargement contient toujours la livrée affichée, mais elle n'entre dans la liste du pack que si vous cliquez sur **Ajouter à la liste et en créer une autre**. Pour ajouter un taxi après la voiture de police :

1. Cliquez sur **Ajouter à la liste et en créer une autre**. La voiture de police passe dans la liste et les noms se vident ; les images et accessoires restent (« Graphismes et accessoires précédents réutilisés. »). **Effacer graphismes et accessoires** les retire.
2. **Modèle** : choisissez `Tesla Model 3 Performance` et confirmez l'effacement des images. Choisissez une couleur.
3. **Ajouter des accessoires** : choisissez **Ajouter un lumineux de taxi sur le toit**.
4. **Nom affiché en jeu** : `City Taxi`. Dans **Personnaliser les ID et le nom du mod**, **Suffixe d'ID de la livrée** : `Taxi`. Le Mod ID reste `MyPoliceTesla`, donc l'ID du véhicule est `Base.MyPoliceTesla_Model3_Taxi`.
5. Cliquez sur **Télécharger 2 livrées (.zip)** : un seul zip contient les deux voitures.

Une nouvelle livrée sans nom n'est pas téléchargée : si vous avez changé la couleur, les images ou les accessoires sans les nommer, l'outil demande si vous voulez **Continuer à nommer** ou **Télécharger la liste seule**. Quand l'outil choisit lui-même le suffixe (`L01`, `L02`, etc.), il saute tout ID de véhicule déjà présent dans la liste, sans tenir compte des majuscules.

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

Un pack de livrées ne place pas ses véhicules tout seul dans le monde. Faites-en d'abord apparaître un avec l'ID de véhicule `Base.MyPoliceTesla_Cybertruck_Patrol` :

- En solo : lancez le jeu en mode debug et utilisez l'outil de spawn de véhicules.
- En multijoueur : demandez à un admin d'activer les deux mods sur le serveur et de faire apparaître la voiture avec cet ID.

![Le résultat sous quatre angles](tutorial/result.jpg)

C'est un Cybertruck en tout point : batterie, recharge, tableau de bord, application téléphone et améliorations fonctionnent comme sur le véhicule d'origine, seule l'apparence change. Appuyez sur V pour ouvrir le menu radial et commander les gyrophares et la sirène.

## Plus tard : ajouter des livrées au même pack

Gardez le fichier zip. L'outil ne conserve pas vos anciennes livrées ; pour ajouter d'autres véhicules au pack un autre jour, il vous faut ce zip :

![Ajout à un pack créé précédemment](tutorial/fr/step7.png)

1. Ouvrez l'outil. Il affiche le nom du dernier zip téléchargé ; ce n'est qu'un rappel. Cliquez sur **Ouvrir un .zip existant** et choisissez votre zip d'origine, ou déposez-le sur **Déposez ici votre .zip d'origine pour ajouter d'autres livrées.** Si vous avez déjà un brouillon ou une liste, l'outil vous demande de les télécharger d'abord ou de les abandonner.
2. Le Mod ID est verrouillé sur celui du pack afin que les voitures déjà présentes dans les sauvegardes conservent leur ID. Pour utiliser un autre ID, cliquez sur **Créer un nouveau pack**.
3. Les anciennes livrées passent en tête de liste, marquées « Chargé depuis » suivi du nom du zip, avec leurs ID en lecture seule. Vous ne pouvez pas les renommer ni les retirer une par une : leurs voitures dans les sauvegardes deviendraient d'autres voitures.
4. Créez la nouvelle livrée (étapes 1 à 4) et cliquez sur **Télécharger 2 livrées (.zip)** (le nombre compte les anciennes et les nouvelles livrées). Sauvegardez l'ancien dossier, puis décompressez le zip par-dessus dans `Zomboid\mods\`. Si vous avez modifié `mod.info` ou `README.txt` à la main, l'outil garde votre version et liste les lignes qu'il aurait ajoutées ; les autres fichiers ajoutés au pack reviennent intacts.

Ne commencez pas à la place un nouveau pack avec le même Mod ID : un zip sans les anciennes livrées remplacerait l'ancien dossier, et ces voitures disparaîtraient des sauvegardes.

## Décorer une semi-remorque

Les mêmes étapes servent pour les semi-remorques du Semi : dans **Modèle**, choisissez `Tesla Semi 53ft Dry Van Trailer`, `Tesla Semi 28ft Dry Van Trailer` ou `Tesla Semi 40ft Container Trailer`. Ce qui change par rapport à une voiture :

- La semi-remorque de 28 pieds et le conteneur de 40 pieds demandent Tesla Collection `42.23.0-0.28.0` ou plus récent. Les versions plus anciennes n'ont pas ces deux carrosseries et leurs livrées n'y fonctionnent pas : précisez-le là où vous publiez le pack.
- Une semi-remorque n'a qu'une finition, **Peinture de remorque**, et n'accepte aucun accessoire.
- **Semi-remorque de 28 pieds** : la peinture va sur les grands panneaux lisses des côtés, de l'avant, du toit et des portes arrière. Les bords métalliques, les longerons et tout ce qui se trouve sous le plancher restent d'origine, comme sur celle de 53 pieds.
- **Conteneur de 40 pieds** : toute la caisse se peint, y compris les quatre montants d'angle ; seul le châssis en dessous reste d'origine. Les nombreuses lignes verticales des gabarits de côté et de face sont les ondulations des parois : peignez par-dessus sans vous en soucier.
- Pour que votre semi-remorque apparaisse toute seule dans le monde, ajoutez-la à sa propre table : guide de l'auteur, « [Semi and trailer](README.md#semi-and-trailer) ».

## Suite

- Faire apparaître le véhicule tout seul dans le monde (sur le parking d'un commissariat, par exemple) : guide de l'auteur, « [4. Putting the cars in the world](README.md#4-putting-the-cars-in-the-world) ».
- À lire avant de publier sur le Workshop : « [5. Rules that keep saves safe](README.md#5-rules-that-keep-saves-safe) » et « [6. Licence](README.md#6-licence) ».
- La livrée ne s'affiche pas, ou le véhicule ne se comporte pas comme une Tesla : cherchez `livery <id> refused` dans `console.txt` ; les causes sont listées à la section 2 du guide de l'auteur.
