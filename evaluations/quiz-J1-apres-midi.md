# 📝 Quiz — Jour 1 après-midi : images, données, réseaux

> 8 questions · 10 minutes

**1.** Dans un Dockerfile, pourquoi copie-t-on `requirements.txt` et fait-on `pip install` **avant** `COPY app.py` ?
- A. C'est obligatoire syntaxiquement
- B. Pour profiter du cache : la couche lourde n'est reconstruite que si les dépendances changent
- C. Pour réduire le nombre de couches
- D. Pour des raisons de sécurité

**2.** Quelle instruction est exécutée **au démarrage du conteneur** (et non pendant le build) ?
- A. `RUN`
- B. `COPY`
- C. `CMD`
- D. `FROM`

**3.** Que désigne le tag `latest` ?
- A. Toujours la version la plus récente publiée
- B. L'étiquette par défaut quand aucune n'est précisée
- C. Une version stable validée par Docker
- D. La version en production

**4.** Pour pousser une image dans le registry `localhost:5000`, il faut d'abord…
- A. la renommer (tag) avec le préfixe `localhost:5000/`
- B. la compresser
- C. la convertir en tar
- D. rien, `docker push` détecte le registry

**5.** Quel type de stockage est recommandé pour les données d'une base en production ?
- A. La couche du conteneur
- B. Un tmpfs
- C. Un volume nommé
- D. Un bind mount vers `/tmp`

**6.** Sur le **bridge par défaut**, deux conteneurs…
- A. se joignent par leur nom
- B. se joignent par leur IP mais pas par leur nom
- C. ne peuvent pas communiquer
- D. partagent la même IP

**7.** Pourquoi créer un réseau Docker personnalisé ? *(2 réponses)*
- A. Résolution DNS par nom de conteneur
- B. Il est plus rapide
- C. Isolation des groupes de conteneurs
- D. Il expose automatiquement les ports

**8.** `-p 8080:80` signifie :
- A. le port 8080 du conteneur est redirigé vers le port 80 de l'hôte
- B. le port 8080 de l'hôte est redirigé vers le port 80 du conteneur
- C. le conteneur écoute sur 8080 et 80
- D. les ports 8080 à 80 sont ouverts

---

> 💬 *Corrigé — vu en correction collective avec le formateur.*
