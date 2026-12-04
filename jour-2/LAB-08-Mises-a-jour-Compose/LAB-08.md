<h1 align="center">LAB 08 — Mettre à jour TaskFlow : versions, couches et stratégies de déploiement</h1>

<p align="center"><em>Livrer une nouvelle version sans tout casser, mesurer la coupure, et savoir revenir en arrière en quelques secondes.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 35 min (+ 20 min ⭐ bonus) · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- publier une **version v2** et mesurer son impact sur les **couches** de l'image ;
- **mesurer la coupure** provoquée par une mise à jour de type *Recreate* ;
- revenir à la version précédente (**rollback**) grâce aux tags ;
- expliquer les stratégies **Rolling update**, **Blue-Green** et **Canary**, et les mettre en œuvre avec un routeur (bonus).

---

## 1. Mise en situation

Les développeurs livrent la **v2** de l'API TaskFlow. Le responsable produit pose deux questions : « Les utilisateurs
verront-ils une coupure pendant la mise à jour ? » et « Si la v2 pose problème, en combien de temps peut-on revenir à
la v1 ? ». Vous allez répondre **mesures à l'appui**.

| Question | Ce que vous allez mesurer ou démontrer |
|---|---|
| Y a-t-il une coupure ? | une sonde qui interroge l'application 5 fois par seconde pendant la mise à jour |
| Combien coûte une nouvelle version ? | les couches réellement modifiées entre v1 et v2 |
| Peut-on revenir en arrière ? | un rollback piloté par le tag de version |
| Peut-on éviter la coupure ? | Blue-Green et Canary avec un routeur Nginx (bonus) |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

La stack complète du LAB 07 dans `~/labs/lab07`. Ouvrez **deux terminaux** : un pour les commandes, un pour la sonde.

---

## 2. Notions théoriques

### 2.1 Quatre stratégies de déploiement

Mettre à jour, c'est remplacer les conteneurs de la version N par ceux de la version N+1. La **façon** de les remplacer
détermine s'il y a une coupure et combien d'utilisateurs sont exposés en cas de problème.

![Les quatre stratégies de déploiement](img/lab08-strategies.svg)

| Stratégie | Coupure | Ressources en plus | Retour arrière | Risque |
|---|---|---|---|---|
| **Recreate** | ❌ oui | aucune | lent (redéploiement) | tous les utilisateurs touchés |
| **Rolling update** | ✅ non | ≈ une instance | moyen | v1 et v2 cohabitent un moment |
| **Blue-Green** | ✅ non | **×2** | **instantané** | faible |
| **Canary** | ✅ non | faible | rapide | minimal : quelques % des utilisateurs |

> [!NOTE]
> Docker Compose ne sait faire que du **Recreate**. Kubernetes fait du **Rolling update** par défaut, et permet
> Blue-Green et Canary avec des labels (LAB 16).

### 2.2 Versions et couches

Grâce aux couches (LAB 03), une nouvelle version ne contient de nouveau que les couches modifiées : construire, pousser
et télécharger la v2 est rapide. Un **rollback** n'est possible que si l'image de la version précédente existe encore.

| Bonne pratique | Pourquoi |
|---|---|
| un tag **immuable** par version (`1.4.2`, `v2`, hash Git) | savoir exactement ce qui tourne |
| ne jamais réécrire un tag existant | un rollback doit redonner *exactement* l'ancienne version |
| le tag piloté par **une variable** (`.env`, pipeline) | une seule description pour tous les environnements |
| des dépendances figées (`requirements.txt`, `FROM … :3.12-slim`) | un build d'aujourd'hui = un build de demain |

### 2.3 Blue-Green avec un routeur

On fait tourner **les deux versions en même temps** ; un routeur (ici Nginx) envoie le trafic vers l'une **ou** l'autre.
La bascule est un simple changement de configuration du routeur, et le retour arrière aussi.

![Blue-Green avec un routeur Nginx](img/lab08-bluegreen.svg)

---

## 3. Énoncé

1. Construisez la v2 de l'API et comparez ses couches avec la v1.
2. Déployez la v2 avec Compose pendant qu'une sonde mesure la disponibilité.
3. Revenez à la v1 sans rien reconstruire.
4. (Bonus) Mettez en place un Blue-Green avec un routeur Nginx, puis une variante Canary.

---

## 4. Réalisation pas à pas

### Étape 1 — Préparer la version v2

La v2 ajoute un champ `message` à la réponse de `/api/info`. On modifie le code, on passe la variable `APP_VERSION` à
`v2` dans `.env`, et on **construit** la nouvelle image sans la déployer. `docker history` montre ensuite quelles
couches diffèrent réellement entre les deux versions.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/labs/lab07 && docker compose up -d
sed -i 's/app="taskflow-api",/app="taskflow-api", message="Nouveauté de la v2 !",/' api/app.py
sed -i 's/^APP_VERSION=.*/APP_VERSION=v2/' .env
docker compose build api
docker images taskflow-api
docker history taskflow-api:v1 --format "{{.ID}}  {{.Size}}" | head -5
docker history taskflow-api:v2 --format "{{.ID}}  {{.Size}}" | head -5
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
REPOSITORY     TAG   IMAGE ID       SIZE
taskflow-api   v2    9c4e2b7a1d03   165MB
taskflow-api   v1    7d3f1a2b9c8e   165MB
…  (v1 et v2 : seules les premières lignes, à partir de COPY app.py, ont des ID différents)
```

🔍 **Lecture du résultat**

- ✅ Deux images distinctes, mais les couches lourdes (Python, `pip install` ≈ 150 Mo) sont **partagées**.
- ℹ️ La v2 ne coûte que quelques Ko de plus sur le disque et sur le réseau.

### Étape 2 — Mise à jour « Recreate » et mesure de la coupure

Avec Compose, mettre à jour un service consiste à **arrêter** l'ancien conteneur puis à **démarrer** le nouveau. Pendant
cet intervalle, le frontend n'a plus d'API derrière lui. Une sonde qui interroge l'application toutes les 0,2 s permet
de **mesurer** cet intervalle.

> [!IMPORTANT]
> 🔮 **Prédiction** — Pendant `docker compose up -d api`, la sonde affichera-t-elle uniquement des `200` ? Sinon,
> combien de temps durera la coupure ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Terminal 2 : la sonde (laisser tourner)
while true; do printf "%s " "$(curl -s -o /dev/null -w '%{http_code}' localhost:8080/api/info)"; sleep 0.2; done

# Terminal 1 : le déploiement de la v2
docker compose up -d api
curl -s localhost:8080/api/info ; echo
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : coupure de service (voulue)}}$

```text
200 200 200 200 502 502 502 502 502 502 502 502 200 200 200
                └─────────── coupure ───────────┘
{"app":"taskflow-api","message":"Nouveauté de la v2 !",…,"version":"v2","visits":42}
```

🔍 **Lecture du résultat**

- ❌ Une série de `502` : Nginx n'avait plus d'API à qui transmettre les requêtes. 1 code = 0,2 s.
- ✅ Après la coupure, la v2 répond avec son nouveau champ `message`.

### Étape 3 — Rollback : revenir à la v1

Une anomalie est signalée en v2. Revenir en arrière consiste simplement à redemander la v1 : comme l'image
`taskflow-api:v1` existe encore, **rien n'est reconstruit**.

> [!IMPORTANT]
> 🔮 **Prédiction** — Combien de temps prendra le retour à la v1 : le temps d'une construction d'image, ou quelques
> secondes ? Y aura-t-il une coupure ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/^APP_VERSION=.*/APP_VERSION=v1/' .env
time docker compose up -d api
curl -s localhost:8080/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
real    0m2.1s
{"app":"taskflow-api","hostname":"…","uptime_s":1,"version":"v1","visits":43}
```

🔍 **Lecture du résultat**

- ✅ Retour à la v1 en quelques secondes, sans champ `message`.

> [!WARNING]
> Ce rollback n'est possible **que** parce que l'image v1 existe toujours. Si l'on avait tout étiqueté `latest`, la v1
> aurait été écrasée. Et un rollback de **code** ne défait pas une modification du **schéma de la base** : les migrations
> doivent rester compatibles avec la version précédente.

Arrêtez la sonde (`Ctrl+C` dans le terminal 2).

### ⭐ Étape 4 — (Bonus) Blue-Green avec un routeur Nginx

Pour supprimer la coupure, on fait tourner **les deux versions** : `api-blue` (v1) et `api-green` (v2). Un routeur
Nginx définit un groupe de serveurs (`upstream`) qui pointe vers la couleur active. Basculer revient à modifier ce
groupe et à **recharger** Nginx, ce qui ne coupe aucune connexion.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`router/default.conf`](manifestes/bluegreen/router/default.conf)

```nginx
upstream actif {
    server api-blue:5000;      # la couleur active
}
server {
    listen 80;
    location / {
        proxy_pass http://actif;
    }
}
```

📄 $\color{#8250df}{\textsf{Fichier}}$ [`compose.yaml`](manifestes/bluegreen/compose.yaml)

```yaml
name: bluegreen

x-api-env: &api-env              # bloc réutilisable (ancre YAML)
  DB_HOST: db
  DB_NAME: taskflow
  DB_USER: taskflow
  DB_PASSWORD: taskflow
  REDIS_HOST: cache

services:
  router:
    image: nginx:1.27-alpine
    ports:
      - "8090:80"
    volumes:
      - ./router:/etc/nginx/conf.d:ro   # on monte le DOSSIER (voir l'alerte ci-dessous)
    depends_on: [api-blue, api-green]

  api-blue:
    image: taskflow-api:v1
    environment:
      <<: *api-env
      APP_VERSION: v1-blue

  api-green:
    image: taskflow-api:v2
    environment:
      <<: *api-env
      APP_VERSION: v2-green

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: taskflow
      POSTGRES_USER: taskflow
      POSTGRES_PASSWORD: taskflow

  cache:
    image: redis:7-alpine
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/labs/lab07 && docker compose down
mkdir -p ~/labs/lab08 && cd ~/labs/lab08
cp -r ~/k8s-debutant/jour-2/LAB-08-Mises-a-jour-Compose/manifestes/bluegreen/* .
docker compose up -d && sleep 8

# Terminal 2 : sonde qui affiche la version
while true; do printf "%s " "$(curl -s localhost:8090/api/info | grep -o 'v[12]-[a-z]*')"; sleep 0.3; done

# Terminal 1 : bascule vers green
sed -i 's/api-blue:5000/api-green:5000/' router/default.conf
docker compose exec router nginx -s reload
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
v1-blue v1-blue v1-blue v1-blue v2-green v2-green v2-green v2-green
```

🔍 **Lecture du résultat**

- ✅ Bascule instantanée, **sans aucune erreur** : les deux versions tournaient déjà.
- ✅ Le retour arrière est symétrique : `sed` inverse puis `nginx -s reload`.

> [!WARNING]
> On monte le **dossier** `router/` et non le **fichier** : `sed -i` remplace le fichier par un nouveau, qu'un montage de
> fichier unique ne verrait pas.

### ⭐ Étape 5 — (Bonus) Variante Canary

Un Canary envoie une **petite part** du trafic vers la nouvelle version, pour la tester sur peu d'utilisateurs. Nginx
le permet avec des **poids** : ici 4 requêtes sur 5 vers blue, 1 sur 5 vers green.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cat > router/default.conf <<'EOF'
upstream actif {
    server api-blue:5000  weight=4;
    server api-green:5000 weight=1;
}
server { listen 80; location / { proxy_pass http://actif; } }
EOF
docker compose exec router nginx -s reload
for i in $(seq 20); do curl -s localhost:8090/api/info | grep -o 'v[12]-[a-z]*'; done | sort | uniq -c
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
     16 v1-blue
      4 v2-green
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

| Incident | Situation | Symptôme signalé |
|---|---|---|
| I1 | Dans `~/labs/lab07`, un collègue veut « revenir à la version d'avant la v1 » : `APP_VERSION=v0` dans `.env`, puis `docker compose up -d api` | « le rollback échoue » |
| I2 | Dans `~/labs/lab08`, un collègue remet `api-blue:5000` dans `router/default.conf` pour revenir en arrière | « la bascule ne fonctionne pas : on reste en v2 » |

Pour chaque incident : symptôme exact, commande décisive (`docker images taskflow-api`, `docker compose exec router
cat /etc/nginx/conf.d/default.conf`, `docker compose exec router nginx -T`), cause, correction et preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Construisez une v3 (message modifié), déployez-la, puis revenez à la v2 |
| E2 | Poussez `taskflow-api:v2` dans le registry local du LAB 03 ; combien de couches sont réellement envoyées ? |

**Questions**

1. Pourquoi Compose provoque-t-il une coupure à chaque mise à jour ?
2. Quelles sont les trois conditions qui ont permis un rollback en quelques secondes ?
3. Quel est le principal coût d'un Blue-Green ? et son principal avantage ?
4. Dans quelle situation préférer un Canary à un Blue-Green ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/labs/lab08 && docker compose down 2>/dev/null
cd ~/labs/lab07 && sed -i 's/^APP_VERSION=.*/APP_VERSION=v1/' .env
# Les images taskflow-api:v1 et v2 servent encore au jour 3 : ne les supprimez pas
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Mise à jour | changer le **tag** de l'image ; grâce aux couches, seule la partie modifiée est nouvelle |
| Recreate (Compose) | coupure pendant le remplacement |
| Rollback | exige des **tags immuables** et la conservation des anciennes images |
| Blue-Green | deux versions + bascule du routeur : instantané, mais ressources ×2 |
| Canary | une petite part du trafic vers la nouvelle version : risque minimal |
