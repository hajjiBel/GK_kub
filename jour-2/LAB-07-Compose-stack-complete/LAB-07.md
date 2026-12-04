<h1 align="center">LAB 07 — Stack complète TaskFlow avec Docker Compose</h1>

<p align="center"><em>Frontend, API, base de données et cache : décrire, démarrer dans le bon ordre et isoler les quatre services de TaskFlow.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 75 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- construire **pas à pas** le fichier Compose d'une application à quatre services ;
- utiliser `build`, un fichier **`.env`**, des **volumes** et plusieurs **réseaux** ;
- maîtriser l'**ordre de démarrage** avec `depends_on` et les **health checks** ;
- rendre la stack **résiliente** (politique de redémarrage) et **reproductible**.

---

## 1. Mise en situation

L'équipe veut livrer TaskFlow complète en recette : une interface web, l'API, PostgreSQL et Redis. Trois exigences
ont été posées par l'architecte :

| Exigence | Mécanisme Compose |
|---|---|
| Aucun mot de passe dans le fichier versionné | fichier `.env` |
| L'API ne démarre que lorsque la base est **prête** | `depends_on` + `healthcheck` |
| Le frontend ne doit **jamais** joindre la base directement | deux réseaux : `front` et `back` |
| Un service qui plante redémarre seul | `restart: unless-stopped` |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker et Compose ; dépôt de la formation dans `~/k8s-debutant`. Travaillez dans `~/labs/lab07`.
Arrêtez les stacks des labs précédents pour libérer les ports (`docker ps`).

---

## 2. Notions théoriques

### 2.1 L'architecture cible

Le navigateur ne parle qu'au **frontend** (Nginx), qui sert la page web et relaie les appels `/api/` vers l'**API**.
L'API est branchée sur les **deux** réseaux : elle seule joint la base et le cache.

![Architecture de TaskFlow avec deux réseaux](img/lab07-architecture.svg)

### 2.2 Démarré n'est pas prêt

`depends_on` seul attend que le conteneur de la dépendance soit **démarré**. Or PostgreSQL met plusieurs secondes à
initialiser sa base. Un **health check** est une commande exécutée régulièrement **dans** le conteneur : code de
retour `0` = sain. Avec `condition: service_healthy`, Compose attend que la dépendance soit **saine**.

![Ordre de démarrage piloté par les health checks](img/lab07-demarrage.svg)

| Option de `depends_on` | Compose attend que la dépendance soit… |
|---|---|
| `service_started` (défaut) | démarrée |
| `service_healthy` | saine (health check réussi) |
| `service_completed_successfully` | terminée avec succès (tâche d'initialisation) |

### 2.3 Variables et fichier `.env`

Compose lit automatiquement le fichier `.env` du dossier et remplace `${VARIABLE}` dans `compose.yaml`. On y met ce
qui change d'un environnement à l'autre (versions, mots de passe), et on ne l'enregistre **pas** dans Git.

### 2.4 Politiques de redémarrage

| `restart` | Comportement |
|---|---|
| `no` (défaut) | jamais relancé |
| `on-failure` | relancé si le code de sortie est différent de 0 |
| `always` | toujours relancé, même après un redémarrage du démon |
| `unless-stopped` | toujours, sauf s'il a été arrêté volontairement |

---

## 3. Énoncé

1. Préparez le projet avec le code de l'API et du frontend.
2. Placez la configuration sensible dans un fichier `.env`.
3. Décrivez la base de données avec un volume et un health check.
4. Ajoutez le cache et l'API, qui attend une base **prête**.
5. Ajoutez le frontend, exposé sur le port 8080.
6. Séparez les réseaux `front` et `back` et vérifiez la segmentation.
7. Rendez la stack résiliente aux plantages.
8. Vérifiez la persistance et la reproductibilité.

---

## 4. Réalisation pas à pas

### Étape 1 — Préparer le projet

Compose peut **construire** les images à partir du code (`build:`). On copie donc le code de l'API et du frontend dans
le dossier du projet. Le frontend contient une configuration Nginx qui relaie `/api/` vers `http://api:5000` : le nom
`api` sera le nom du **service** Compose.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab07 && cd ~/labs/lab07
cp -r ~/k8s-debutant/app-fil-rouge/api ~/k8s-debutant/app-fil-rouge/frontend .
tree
grep proxy_pass frontend/nginx.conf
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
.
├── api
│   ├── Dockerfile
│   ├── app.py
│   └── requirements.txt
└── frontend
    ├── Dockerfile
    ├── index.html
    └── nginx.conf
        proxy_pass http://api:5000;
```

### Étape 2 — La configuration dans `.env`

Les identifiants de la base et la version de l'application vont dans `.env`. Dans `compose.yaml`, on écrira
`${POSTGRES_PASSWORD}` : la même description servira pour la recette et la production, avec des `.env` différents.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`.env`](manifestes/.env)

```bash
POSTGRES_DB=taskflow
POSTGRES_USER=taskflow
POSTGRES_PASSWORD=taskflow
APP_VERSION=v1
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano .env
echo ".env" >> .gitignore             # ne jamais versionner les secrets
```

### Étape 3 — La base de données

PostgreSQL reçoit ses identifiants depuis `.env`, range ses données dans le volume `db-data`, et déclare un **health
check** : `pg_isready` répond 0 quand la base accepte des connexions. Toutes les 5 s, Compose exécute ce test.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`compose.yaml` — étape 3](manifestes/etape3/compose.yaml)

```yaml
name: taskflow

services:
  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: ${POSTGRES_DB}
      POSTGRES_USER: ${POSTGRES_USER}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
    volumes:
      - db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER} -d ${POSTGRES_DB}"]
      interval: 5s
      timeout: 3s
      retries: 10

volumes:
  db-data:
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano compose.yaml
docker compose up -d
watch -n 1 docker compose ps          # Ctrl+C quand la base est (healthy)
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME            SERVICE   STATUS
taskflow-db-1   db        Up 2 seconds (health: starting)
taskflow-db-1   db        Up 9 seconds (healthy)
```

> [!TIP]
> Testez le health check vous-même : `docker compose exec db pg_isready -U taskflow -d taskflow`.

### Étape 4 — Le cache et l'API

L'API est **construite** depuis `./api` et nommée `taskflow-api:${APP_VERSION}`. Elle attend que `db` soit **saine** et
que `cache` soit démarré. Elle a elle-même un health check : la route `/api/ready`, qui vérifie la base et le cache.
L'image Python n'a pas `curl` : la requête de test est faite… en Python.

➕ **À ajouter dans `compose.yaml`, sous `services:`** (2 espaces d'indentation)

```yaml
  cache:
    image: redis:7-alpine

  api:
    build: ./api                          # construit l'image depuis api/Dockerfile
    image: taskflow-api:${APP_VERSION}    # … et lui donne ce nom
    environment:
      APP_VERSION: ${APP_VERSION}
      DB_HOST: db
      DB_NAME: ${POSTGRES_DB}
      DB_USER: ${POSTGRES_USER}
      DB_PASSWORD: ${POSTGRES_PASSWORD}
      REDIS_HOST: cache
    depends_on:
      db:
        condition: service_healthy        # attendre une base PRÊTE
      cache:
        condition: service_started
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:5000/api/ready')"]
      interval: 10s
      timeout: 3s
      retries: 5
      start_period: 10s
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Après `docker compose down` puis `up -d`, dans quel ordre les conteneurs démarreront-ils ?
> L'API démarrera-t-elle en même temps que la base ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose up -d --build
docker compose down && docker compose up -d
docker compose ps
docker compose exec api python -c "import urllib.request as u; print(u.urlopen('http://localhost:5000/api/ready').read())"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
 ✔ Container taskflow-cache-1  Started
 ✔ Container taskflow-db-1     Healthy        ← l'API attend ce moment
 ✔ Container taskflow-api-1    Started
NAME               SERVICE   STATUS
taskflow-api-1     api       Up 15 seconds (healthy)
taskflow-cache-1   cache     Up 25 seconds
taskflow-db-1      db        Up 25 seconds (healthy)
b'{"status":"ready"}\n'
```

🔍 **Lecture du résultat**

- ✅ `db` passe `Healthy` **avant** que l'API ne démarre : c'est `condition: service_healthy`.
- ✅ L'API est `(healthy)` : sa route `/api/ready` répond.

### Étape 5 — Le frontend

Le frontend est le **seul** service publié : il sert la page et relaie `/api/` vers l'API. Il attend que l'API soit
saine, sinon les premiers visiteurs recevraient une erreur `502 Bad Gateway`.

➕ **À ajouter dans `compose.yaml`, sous `services:`**

```yaml
  frontend:
    build: ./frontend
    image: taskflow-frontend:v1
    ports:
      - "8080:80"
    depends_on:
      api:
        condition: service_healthy
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose up -d --build
curl -s localhost:8080 | grep "<title>"
curl -s -X POST localhost:8080/api/tasks -H "Content-Type: application/json" -d '{"title":"Déployer avec Compose"}' ; echo
curl -s localhost:8080/api/tasks ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
<title>TaskFlow</title>
{"id":1,"title":"Déployer avec Compose"}
{"served_by":"a1b2c3…","tasks":[{"created_at":"…","id":1,"title":"Déployer avec Compose"}]}
```

> [!TIP]
> Ouvrez `http://<IP-de-la-VM>:8080` dans un navigateur (IP : `hostname -I`) et ajoutez quelques tâches. Sans accès
> direct, créez un tunnel depuis votre poste : `ssh -L 8080:localhost:8080 utilisateur@IP-VM`.

### Étape 6 — Séparer les réseaux

Pour l'instant, les quatre services partagent le réseau `taskflow_default` : le frontend peut joindre la base, ce qui
élargit inutilement la surface d'attaque. On déclare deux réseaux et on branche chaque service sur le strict
nécessaire : c'est la **segmentation**. Voici le fichier complet obtenu.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`compose.yaml` — version complète](manifestes/compose.yaml)

```yaml
name: taskflow

services:
  frontend:
    build: ./frontend
    image: taskflow-frontend:v1
    ports:
      - "8080:80"
    depends_on:
      api:
        condition: service_healthy
    networks: [front]

  api:
    build: ./api
    image: taskflow-api:${APP_VERSION}
    environment:
      APP_VERSION: ${APP_VERSION}
      DB_HOST: db
      DB_NAME: ${POSTGRES_DB}
      DB_USER: ${POSTGRES_USER}
      DB_PASSWORD: ${POSTGRES_PASSWORD}
      REDIS_HOST: cache
    depends_on:
      db:
        condition: service_healthy
      cache:
        condition: service_started
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:5000/api/ready')"]
      interval: 10s
      timeout: 3s
      retries: 5
      start_period: 10s
    networks: [front, back]               # le seul service sur les deux réseaux

  db:
    image: postgres:16-alpine
    environment:
      POSTGRES_DB: ${POSTGRES_DB}
      POSTGRES_USER: ${POSTGRES_USER}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD}
    volumes:
      - db-data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U ${POSTGRES_USER} -d ${POSTGRES_DB}"]
      interval: 5s
      timeout: 3s
      retries: 10
    networks: [back]

  cache:
    image: redis:7-alpine
    networks: [back]

networks:
  front:
  back:

volumes:
  db-data:
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Depuis le conteneur `frontend`, `ping db` va-t-il fonctionner ? Et l'appel à `http://api:5000` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cp ~/k8s-debutant/jour-2/LAB-07-Compose-stack-complete/manifestes/compose.yaml .   # ou complétez le vôtre
docker compose up -d
docker network ls | grep taskflow
docker compose exec frontend ping -c 1 -W 1 db
docker compose exec frontend wget -qO- http://api:5000/api/health
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
… taskflow_back    bridge    local
… taskflow_front   bridge    local
ping: bad address 'db'
{"status":"ok"}
```

🔍 **Lecture du résultat**

- ✅ Le frontend ne peut **pas** résoudre `db` : il n'est pas sur le réseau `back`.
- ✅ Il joint toujours l'API, présente sur les deux réseaux.

### Étape 7 — Résilience : que se passe-t-il si un service plante ?

Sans politique de redémarrage, un conteneur dont le processus s'arrête reste arrêté, et l'application est en panne
jusqu'à une intervention humaine. `restart: unless-stopped` demande au démon Docker de le relancer automatiquement.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose kill api
docker compose ps api
curl -s -o /dev/null -w "%{http_code}\n" localhost:8080/api/info
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : panne (voulue)}}$

```text
NAME             SERVICE   STATUS
taskflow-api-1   api       Exited (137) 2 seconds ago
502
```

Ajoutez `restart: unless-stopped` à **chaque** service (au même niveau que `image:`), puis simulez un plantage de
l'application de l'intérieur :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/^    image: \(.*\)$/    image: \1\n    restart: unless-stopped/' compose.yaml
docker compose up -d
docker compose exec api kill 1            # arrête le processus principal de l'API
sleep 5 && docker compose ps api
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME             SERVICE   STATUS
taskflow-api-1   api       Up 3 seconds (health: starting)
```

🔍 **Lecture du résultat**

- ✅ L'API est revenue seule.
- ⚠️ Compose relance un conteneur planté, mais ne fait **rien** si la **machine** tombe : il ne gère qu'un hôte. C'est
  l'une des raisons de passer à un orchestrateur (LAB 09).

### Étape 8 — Persistance et reproductibilité

Les tâches sont dans le volume `taskflow_db-data`, qui survit à `docker compose down`. Et sur toute machine équipée de
Docker, le code, `compose.yaml` et `.env` suffisent à recréer **exactement** la même stack.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose down
docker compose up -d
sleep 20
curl -s localhost:8080/api/tasks ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
{"served_by":"…","tasks":[{"created_at":"…","id":1,"title":"Déployer avec Compose"}]}
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Un collègue a modifié votre `compose.yaml` complet. Appliquez chaque modification, observez, puis corrigez.

| Incident | Modification | Symptôme signalé |
|---|---|---|
| I1 | dans le health check de l'API, `localhost:5000` devient `localhost:8000` | « le site ne démarre plus du tout » |
| I2 | le service `db` reçoit `networks: [front, back]` | « tout fonctionne », mais l'audit de sécurité échoue |

Pour chaque incident : symptôme exact, commande décisive (`docker compose ps`, `docker inspect --format
'{{json .State.Health}}' <conteneur>`, `docker compose exec frontend ping db`), cause, correction et preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Un service `adminer` (image `adminer:4`) sur le port 8081, qui joint `db` mais n'est pas sur le réseau `front` |
| E2 | L'API limitée à 0,5 CPU et 256 Mo de mémoire dans le fichier Compose |
| E3 | Un fichier `compose.override.yaml` qui publie le port 5432 de la base, **fusionné automatiquement** |

**Questions**

1. Pourquoi `depends_on` sans condition ne suffit-il pas pour l'API ?
2. Pourquoi l'API est-elle le seul service branché sur les deux réseaux ?
3. Quelle différence entre `restart: on-failure` et `restart: unless-stopped` ?
4. Pour chacun des quatre services : stateless ou stateful ? exposé à l'extérieur ou non ?

---

## 6. Nettoyage

> [!CAUTION]
> `down -v` supprime aussi les tâches enregistrées. Gardez la stack si vous enchaînez avec le LAB 08.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/labs/lab07 && docker compose down        # ajoutez -v pour effacer les données
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| `build:` + `image:` | construire l'image depuis le code et lui donner un nom versionné |
| `.env` | variables et secrets hors du fichier versionné |
| `depends_on` + `service_healthy` | attendre que la dépendance soit **prête**, pas seulement démarrée |
| Réseaux multiples | segmentation : chaque service ne voit que ce dont il a besoin |
| `restart: unless-stopped` | relance d'un conteneur planté, sur **un seul** hôte |
