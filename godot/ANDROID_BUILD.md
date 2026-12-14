# Export Android de test

Le preset `Android Debug` produit un APK de test en 64 bits (arm64-v8a), avec un identifiant d'application distinct de l'ancien prototype web : `com.majestyklao.fruitrun3d`.

Le workflow GitHub Actions :
1. importe le projet Godot ;
2. lance la scène principale en mode headless ;
3. exporte `FRUIT-RUN-3D-debug.apk` ;
4. publie l'APK comme artefact téléchargeable pendant 14 jours.

Cette version est une build de développement, pas une version destinée au Play Store.
