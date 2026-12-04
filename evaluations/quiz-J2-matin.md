# 📝 Quiz — Jour 2 matin : Docker Compose et déploiements

> 8 questions · 10 minutes

**1.** Dans un fichier Compose, comment le service `api` joint-il le service `db` ?
- A. Par l'IP du conteneur `db`
- B. Par le nom `db`, grâce au réseau créé par Compose
- C. Par `localhost`
- D. Il faut publier le port de `db` avec `ports:`

**2.** Que fait `docker compose up -d` lancé une deuxième fois sans modification ?
- A. Recrée tous les conteneurs
- B. Rien : l'état réel correspond déjà à l'état voulu
- C. Supprime les volumes
- D. Renvoie une erreur

**3.** `depends_on` avec `condition: service_healthy` garantit que…
- A. le conteneur dépendant est démarré
- B. le health check du service dépendant a réussi
- C. les deux services sont sur le même réseau
- D. le service redémarre en cas de panne

**4.** Quelle commande supprime aussi les volumes de la stack ?
- A. `docker compose stop`
- B. `docker compose down`
- C. `docker compose down -v`
- D. `docker compose rm`

**5.** Où placer les mots de passe utilisés par un fichier Compose ?
- A. En dur dans `compose.yaml`
- B. Dans un fichier `.env` non versionné dans Git
- C. Dans le Dockerfile
- D. Dans le nom de l'image

**6.** Quelle stratégie de déploiement provoque une **coupure de service** ?
- A. Rolling update
- B. Blue-Green
- C. Canary
- D. Recreate

**7.** Quelle stratégie envoie **un petit pourcentage** du trafic vers la nouvelle version ?
- A. Recreate
- B. Canary
- C. Blue-Green
- D. Rolling update

**8.** Pourquoi la v2 de l'API ne pèse-t-elle que quelques Ko de plus que la v1 sur le disque ?
- A. Elle est compressée
- B. Elle partage toutes les couches inchangées avec la v1
- C. Docker supprime la v1
- D. Le code Python ne prend pas de place

---

> 💬 *Corrigé — vu en correction collective avec le formateur.*
