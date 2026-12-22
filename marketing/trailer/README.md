# Last Station · Bande-annonce Steam

Le master Last_Station_Steam_Trailer.mp4 dure 68,40 s. Il contient 4 104 images en 1920 × 1080 à 60 i/s, H.264 YUV 4:2:0 et AAC stéréo 48 kHz. Les accroches sont en anglais et les menus filmés conservent le français du jeu.

## Régénération

Sous Windows avec une session graphique, utiliser Python 3.10+ sans dépendance, Godot 4.7.1 et FFmpeg avec FFprobe. Les exécutables portables de Gyan Essentials 9.1 sont dans tools. Pour une nouvelle installation, décompresser la distribution dans tools en conservant bin. Ouvrir le projet une première fois dans Godot pour disposer des imports à jour. Prévoir environ 6 Go libres.

Depuis marketing/trailer, lancer la commande suivante avec Python 3.

    python build.py

La commande refait toutes les prises et remplace les sorties de montage. Archiver une version à conserver avant de relancer. Sur ce poste, la commande PowerShell complète est

    & "$env:USERPROFILE/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe" build.py

Le chemin par défaut de Godot est celui du poste de création. Sur un autre poste, définir $env:GODOT avec le chemin absolu de la version console. Pour encoder sans NVIDIA, définir $env:CPU="1" avant la génération complète. La capture nécessite toujours un affichage graphique.

## Organisation

- shoot.py copie les ressources et les scripts dans work/project, règle la résolution de cette copie et lance quatre prises simultanées en Movie Maker à pas fixe. Chaque prise a son propre APPDATA dans work. La balise .gdignore isole le dossier du jeu.
- capture.gd prépare les situations, les routes et les équipements en mémoire puis appelle les actions du jeu. Les prises sont indépendantes. Les valeurs de départ sont scénarisées, sans modifier les règles du projet. Les succès et la musique sont neutralisés pour le tournage. Les graines et les instants sont fixés, mais les particules et le rendu GPU peuvent varier.
- branding.gd rend le logo SVG et les textes avec la police intégrée de Godot. Le fond final est terminal.png. Les droits promotionnels des médias du jeu ont été confirmés par le propriétaire du projet.
- assets/previews contient les AVI et leur son direct, les PNG de titrage et les plans montés MOV. Les journaux sont dans work. Le montage suit la liste timeline de edit.py. Chaque entrée donne le plan, sa durée en temps musicaux, la première image, le cadrage et le texte. Les coupes suivent environ 140,34 BPM à partir de 79,64 s de music_boss.wav. Le son original est mélangé à la musique avec un limiteur.
- Pour refaire uniquement le montage, exécuter python edit.py. Pour reprendre une prise, utiliser par exemple python shoot.py snow puis python edit.py snow avec les autres MOV déjà présents et le même encodeur.
- edit.txt donne l’ordre des plans. report.json contient les données FFprobe. Le script vérifie les codecs, les dimensions et le nombre d’images puis décode entièrement le master avec arrêt sur erreur.
