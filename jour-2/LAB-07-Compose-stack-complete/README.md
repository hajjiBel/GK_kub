# LAB-07 — Stack complète TaskFlow avec Docker Compose

> **Jour 2 · ⏱ 75 min · Niveau ★★☆**

## 🎯 Objectifs

- Construire **pas à pas** le fichier Compose d'une application à 4 services : frontend, API, base de données, cache.
- Utiliser `build`, un fichier **`.env`**, des **volumes** et des **réseaux** séparés.
- Maîtriser l'**ordre de démarrage** avec `depends_on` et les **health checks**.
- Rendre la stack **résiliente** (politique de redémarrage) et **reproductible**.

---

## 🧠 Le concept en 2 minutes

### L'architecture cible

```mermaid
flowchart LR
    U([👤 Navigateur]) -->|":8080"| F
    subgraph FRONT["réseau front"]
        F[frontend<br/>Nginx]
        A[api<br/>Flask]
    end
    subgraph BACK["réseau back"]
        A2[api]:::same
        D[(db<br/>PostgreSQL)]
        C[(cache<br/>Redis)]
    end
    F -->|"/api/ → api:5000"| A
    A2 --> D
    A2 --> C
    D --- V[(volume db-data)]
    classDef same fill:#e8f0fe,stroke:#326ce5,stroke-dasharray: 4 4
```

> L'API est branchée sur **les deux réseaux** : le frontend ne peut **pas** joindre la base directement (segmentation).

### Le problème de l'ordre de démarrage

L'API a besoin de PostgreSQL. Mais **« conteneur démarré » ne veut pas dire « service prêt »** : PostgreSQL met quelques
secondes à initialiser sa base.

```mermaid
sequenceDiagram
    participant C as Compose
    participant DB as db
    participant API as api
    C->>DB: démarre
    loop toutes les 5 s
        C->>DB: healthcheck : pg_isready ?
        DB-->>C: ❌ pas encore… puis ✅ healthy
    end
    C->>API: démarre (condition: service_healthy)
    loop toutes les 10 s
        C->>API: healthcheck : /api/ready ?
        API-->>C: ✅ healthy
    end
    C->>C: démarre frontend
```

> ✈️ **Analogie** : `depends_on` seul, c'est « l'avion décolle quand le pilote est **arrivé** à l'aéroport ».
> Avec `condition: service_healthy`, c'est « l'avion décolle quand le pilote a **fini sa check-list** ».

---

## 01 · Préparer le projet — ⏱ 5 min

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab07 && cd ~/labs/lab07
cp -r ~/k8s-debutant/app-fil-rouge/api ~/k8s-debutant/app-fil-rouge/frontend .
tree
```

**✅ Résultat attendu**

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
```

Jetez un œil à `frontend/nginx.conf` : la ligne `proxy_pass http://api:5000;` utilise **le nom du service** `api`.

---

## 02 · Les secrets de configuration dans `.env` — ⏱ 5 min

On ne met pas les mots de passe en dur dans le fichier Compose : on les place dans un fichier **`.env`**,
lu automatiquement par Compose (et que l'on **n'enregistre pas** dans Git).

**📄 Fichier : `.env`**

```bash
POSTGRES_DB=taskflow
POSTGRES_USER=taskflow
POSTGRES_PASSWORD=taskflow
APP_VERSION=v1
```

**🖥️ Terminal**

```bash
nano .env
echo ".env" >> .gitignore
```

> [!NOTE]
> Dans `compose.yaml`, on écrira `${POSTGRES_PASSWORD}` : Compose remplace par la valeur du `.env`.
> Vérification à tout moment : `docker compose config`.

---

## 03 · Étape 1 : la base de données — ⏱ 10 min

**📄 Fichier : `compose.yaml`** *(étape 1)*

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

**🖥️ Terminal**

```bash
nano compose.yaml
docker compose up -d
watch -n 1 docker compose ps        # Ctrl+C pour quitter
```

**✅ Résultat attendu** : la colonne `STATUS` passe de `Up 2 seconds (health: starting)` à `Up 10 seconds (healthy)`.

> [!TIP]
> Le health check est une commande exécutée **dans** le conteneur. Code de retour `0` = sain, autre = malade.
> Testez-la vous-même : `docker compose exec db pg_isready -U taskflow -d taskflow`

---

## 04 · Étape 2 : le cache et l'API — ⏱ 15 min

Ajoutez les services `cache` et `api` **sous `services:`** (attention à l'indentation : 2 espaces) :

**➕ À ajouter dans `compose.yaml`** *(étape 2 — sous `services:`)*

```yaml
  cache:
    image: redis:7-alpine

  api:
    build: ./api                       # construit l'image depuis api/Dockerfile
    image: taskflow-api:${APP_VERSION} # … et lui donne ce nom
    environment:
      APP_VERSION: ${APP_VERSION}
      DB_HOST: db
      DB_NAME: ${POSTGRES_DB}
      DB_USER: ${POSTGRES_USER}
      DB_PASSWORD: ${POSTGRES_PASSWORD}
      REDIS_HOST: cache
    depends_on:
      db:
        condition: service_healthy     # attendre que la base soit PRÊTE
      cache:
        condition: service_started
    healthcheck:
      test: ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://localhost:5000/api/ready')"]
      interval: 10s
      timeout: 3s
      retries: 5
      start_period: 10s
```

> [!NOTE]
> L'image `python:3.12-slim` ne contient pas `curl` : on fait la requête HTTP… en Python.
> Si la réponse n'est pas un code 2xx, `urlopen` lève une erreur → code de retour ≠ 0 → *unhealthy*.

**🖥️ Terminal**

```bash
docker compose up -d --build
docker compose ps
```

**✅ Résultat attendu** : 3 services, `db` et `api` en `(healthy)` après ~20 s.

Testez l'API **depuis l'intérieur** du réseau (elle n'est pas publiée) :

```bash
docker compose exec api python -c "import urllib.request; print(urllib.request.urlopen('http://localhost:5000/api/ready').read())"
```

**✅ Résultat attendu** : `b'{"status":"ready"}\n'`

> [!IMPORTANT]
> **🏁 Checkpoint** — Lancez `docker compose down && docker compose up -d` et observez l'ordre des messages.
> Pourquoi `api` attend-il quelques secondes avant de démarrer ?

---

## 05 · Étape 3 : le frontend — ⏱ 8 min

**➕ À ajouter dans `compose.yaml`** *(étape 3 — sous `services:`)*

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

**🖥️ Terminal**

```bash
docker compose up -d --build
curl -s localhost:8080 | grep "<title>"
curl -s localhost:8080/api/info ; echo
curl -s -X POST localhost:8080/api/tasks -H "Content-Type: application/json" -d '{"title":"Déployer avec Compose"}' ; echo
curl -s localhost:8080/api/tasks ; echo
```

**✅ Résultat attendu** : `<title>TaskFlow</title>`, puis les réponses JSON de l'API **à travers** Nginx.

Ouvrez l'application dans un navigateur : `http://<IP-de-votre-VM>:8080` (IP obtenue avec `hostname -I`).
Ajoutez et supprimez quelques tâches.

> [!TIP]
> Si votre VM n'est pas joignable depuis votre poste, créez un tunnel SSH depuis votre poste :
> `ssh -L 8080:localhost:8080 utilisateur@IP-VM`, puis ouvrez `http://localhost:8080`.

---

## 06 · Étape 4 : séparer les réseaux — ⏱ 8 min

Pour l'instant, les 4 services sont sur le même réseau `taskflow_default` : le frontend peut joindre la base. Corrigeons.

Ajoutez une clé `networks:` à **chaque** service, et la déclaration des réseaux à la fin du fichier :

```yaml
  # dans frontend:
    networks: [front]
  # dans api:
    networks: [front, back]
  # dans db:
    networks: [back]
  # dans cache:
    networks: [back]

# à la fin du fichier, au même niveau que services: et volumes:
networks:
  front:
  back:
```

**🖥️ Terminal**

```bash
docker compose up -d
docker network ls | grep taskflow
docker compose exec frontend ping -c 1 -W 1 db          # doit échouer
docker compose exec frontend wget -qO- http://api:5000/api/health   # doit réussir
```

**✅ Résultat attendu** : `ping: bad address 'db'` puis `{"status":"ok"}`.

> [!NOTE]
> La version complète du fichier (avec réseaux et `restart`) se trouve dans `manifestes/compose.final.yaml` de ce lab,
> et la version de référence de l'application dans `~/k8s-debutant/app-fil-rouge/docker-compose.yml`.
> Comparez-la avec la vôtre : `diff compose.yaml ~/k8s-debutant/app-fil-rouge/docker-compose.yml`
> (l'ordre des services peut différer, c'est sans importance).

---

## 07 · Résilience : que se passe-t-il si un conteneur plante ? — ⏱ 8 min

Simulez un plantage brutal de l'API :

**🖥️ Terminal**

```bash
docker compose kill api
docker compose ps api
curl -s localhost:8080/api/info
```

**✅ Résultat attendu** : `api` est `exited` et le frontend renvoie une erreur `502 Bad Gateway`. Personne ne relance l'API !

Ajoutez une **politique de redémarrage** au service `api` (et aux autres) :

```yaml
    restart: unless-stopped
```

```bash
docker compose up -d
# on tue le processus principal DE L'INTÉRIEUR (simule un crash de l'application)
docker compose exec api kill 1
sleep 3
docker compose ps api
```

**✅ Résultat attendu** : l'API est revenue toute seule (`Up 2 seconds`).

| Politique `restart` | Comportement |
|---|---|
| `no` (défaut) | jamais relancé |
| `on-failure` | relancé seulement si code de sortie ≠ 0 |
| `always` | toujours relancé (même après reboot du démon) |
| `unless-stopped` | toujours, sauf si on l'a arrêté volontairement |

> [!WARNING]
> Compose relance un conteneur **planté**, mais ne déplace rien si **la machine** tombe. Il ne gère qu'**un seul hôte**.
> C'est l'une des limites qui justifient un orchestrateur comme Kubernetes (cet après-midi).

---

## 08 · Persistance et reproductibilité — ⏱ 6 min

**🖥️ Terminal**

```bash
docker compose down              # tout supprimer sauf les volumes
docker compose up -d
sleep 15
curl -s localhost:8080/api/tasks ; echo
```

**✅ Résultat attendu** : vos tâches sont toujours là (volume `taskflow_db-data`).

Sur n'importe quelle machine équipée de Docker, **deux fichiers** (`compose.yaml` + `.env`) et le code suffisent à
recréer exactement la même stack. C'est la **reproductibilité**.

> [!IMPORTANT]
> **🏁 Checkpoint** — Listez, pour chacun des 4 services : son image, ses réseaux, s'il est stateless ou stateful,
> et s'il est exposé à l'extérieur.

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Ajoutez un service **Adminer** (interface web d'administration de base de données) accessible sur le
port 8081, qui peut joindre `db` mais n'est pas sur le réseau `front`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Limitez l'API à **0,5 CPU** et **256 Mo** de RAM dans le fichier Compose.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Créez un fichier `compose.override.yaml` qui publie le port 5432 de la base **uniquement pour le développement**.
Vérifiez qu'il est fusionné automatiquement.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- `build:` construit l'image, `image:` lui donne un nom et une version.
- Les variables sensibles vont dans **`.env`** (jamais dans Git).
- **`depends_on` + `condition: service_healthy`** = attendre que la dépendance soit **prête**, pas seulement démarrée.
- **Plusieurs réseaux** = segmentation : chaque service ne voit que ce dont il a besoin.
- `restart: unless-stopped` relance un conteneur planté… mais Compose reste limité à **un seul hôte**.
