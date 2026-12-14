# FRUIT RUN — NEXT GEN 3D

## Direction artistique validée
- 3D réaliste stylisée, avec une finition cinématographique.
- Personnage toujours debout, buste droit, regard vers l'avant et course en ligne droite.
- Commandes 100 % tactiles : balayages gauche/droite pour changer de voie, haut pour sauter, bas pour glisser.
- Fruits rares et légendaires très lisibles : silhouette distincte, halo, particules et animation d'attraction légère.
- Mondes tropicaux riches, mais optimisés pour les téléphones Android de milieu de gamme.
- MALIBOU reste un personnage légendaire ; conserver son apparence de référence (visage, tresses et casque audio) et ses trois pouvoirs déjà définis.

## Décision technique
Le prototype actuel HTML/Canvas + Capacitor reste disponible sur `main` comme version de test tactile. Pour la vraie version 3D, créer une application séparée avec **Godot 4.x** dans le dossier `godot/` et exporter un APK Android depuis GitHub Actions.

Pourquoi Godot :
- vrai moteur 3D avec caméra, éclairage, matériaux, animations, physique et scènes ;
- export Android natif, sans enfermer le jeu dans une page WebView ;
- moteur libre et adapté à un projet indépendant ;
- possibilité d'utiliser le rendu Mobile et de réduire les effets selon les capacités du téléphone.

## Règles de performance
- viser 60 FPS quand l'appareil le permet, avec mode qualité équilibré et mode performance ;
- limiter les lumières dynamiques, particules et ombres coûteuses sur les appareils modestes ;
- utiliser des modèles optimisés, textures compressées, niveaux de détail et regroupement des éléments répétés ;
- ne pas activer le ray tracing ni imposer des effets de bureau ;
- tester sur le TECNO de l'utilisateur avant de figer les réglages.

## Étapes de réalisation
1. Créer une scène 3D jouable avec personnage debout, course vers l'avant et gestes tactiles.
2. Ajouter une vraie animation de course, sauts et glissades, puis les fruits et obstacles 3D.
3. Construire le premier biome jungle et les effets des fruits rares.
4. Intégrer les personnages, dont MALIBOU, puis les pouvoirs et boss.
5. Reconnecter Supabase et les publicités récompensées avec validation serveur.
6. Construire et tester l'APK Android.

## Sécurité du projet
Le travail 3D commence sur la branche `next-gen-3d`. Ne pas remplacer ni casser la version testée sur `main` tant que le nouvel APK 3D n'a pas été construit et testé sur le téléphone.
