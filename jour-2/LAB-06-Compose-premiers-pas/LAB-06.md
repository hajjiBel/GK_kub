<h1 align="center">LAB 06 — Docker Compose : premiers pas</h1>

<p align="center"><em>Remplacer une suite de longues commandes par un fichier qui décrit l'état voulu de l'application.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 45 min · Niveau ★☆☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer la différence entre une approche **impérative** et une approche **déclarative** ;
- écrire un fichier `compose.yaml` : **services**, **ports**, **variables**, **volumes** ;
- piloter une stack : `up`, `ps`, `logs`, `exec`, `stop`, `down` ;
- multiplier les instances d'un service avec `--scale`.

---

## 1. Mise en situation

Hier, assembler TaskFlow a demandé un réseau, un volume et trois longues commandes `docker run`, à taper dans le bon
ordre (LAB 05). Impossible de reproduire cela de façon fiable sur dix serveurs. L'équipe adopte **Docker Compose** :
toute l'application est décrite dans **un fichier** versionné avec le code. Vous commencez par l'API et son cache.

| Problème constaté | Réponse de Compose |
|---|---|
| Des commandes longues et oubliables | un fichier `compose.yaml` |
| Un ordre de création à respecter | Compose crée réseaux et volumes avant les conteneurs |
| Que faire si le fichier change ? | `up -d` n'applique que les différences |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker et le plugin Compose v2 ; image `taskflow-api:v1` (LAB 03). Travaillez dans `~/labs/lab06`.

---

## 2. Notions théoriques

### 2.1 Impératif ou déclaratif ?

En **impératif**, on donne la liste des actions à effectuer. En **déclaratif**, on décrit le **résultat voulu** et
l'outil calcule les actions nécessaires. C'est le principe de Compose… et celui de Kubernetes.

![Impératif et déclaratif](img/lab06-imperatif-declaratif.svg)

### 2.2 Anatomie d'un fichier Compose

```yaml
name: mon-projet          # nom du projet : préfixe des conteneurs, réseaux et volumes
services:                 # les conteneurs à lancer
  web:                    # nom du service = nom DNS sur le réseau du projet
    image: nginx:1.27-alpine
    ports: ["8080:80"]
    environment:
      CLE: valeur
    volumes: ["donnees:/data"]
volumes:                  # les volumes nommés
  donnees:
```

Compose crée automatiquement un **réseau par projet** (`<projet>_default`) : tous les services s'y retrouvent et se
joignent par leur **nom de service**.

![Le projet lab06](img/lab06-projet.svg)

### 2.3 Les commandes essentielles

| Commande | Rôle |
|---|---|
| `docker compose up -d` | crée ou met à jour la stack, puis la démarre |
| `docker compose ps` | état des services |
| `docker compose logs -f [service]` | journaux |
| `docker compose exec <service> sh` | shell dans un service |
| `docker compose stop` / `start` | arrêter / redémarrer sans supprimer |
| `docker compose down [-v]` | tout supprimer (`-v` : volumes compris) |
| `docker compose config` | afficher la configuration finale, après remplacement des variables |

---

## 3. Énoncé

1. Vérifiez la présence du plugin Compose.
2. Décrivez et lancez un premier service nginx ; vérifiez l'idempotence de `up`.
3. Décrivez l'API TaskFlow et son cache Redis, et faites-les communiquer par nom.
4. Modifiez une variable et observez ce que Compose recrée.
5. Lancez trois instances de l'API.
6. Arrêtez, redémarrez, puis supprimez la stack, avec et sans ses volumes.

---

## 4. Réalisation pas à pas

### Étape 1 — Vérifier Compose

Compose est aujourd'hui un **plugin** de la commande `docker` : on tape `docker compose` (avec un espace). L'ancienne
commande `docker-compose` (avec un tiret) est obsolète. Le fichier s'appelle de préférence `compose.yaml`.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose version
mkdir -p ~/labs/lab06 && cd ~/labs/lab06
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Docker Compose version v2.x.x
```

### Étape 2 — Un premier service

Le plus petit fichier Compose possible : un projet nommé `lab06` et un service `web`. `docker compose up -d` lit
`compose.yaml` dans le dossier courant, crée le réseau du projet puis le conteneur.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`compose.yaml` — version 1](manifestes/etape2/compose.yaml)

```yaml
name: lab06

services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano compose.yaml                     # collez le contenu, Ctrl+O, Entrée, Ctrl+X
docker compose up -d
docker compose ps
curl -s localhost:8080 | grep title
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
[+] Running 2/2
 ✔ Network lab06_default  Created
 ✔ Container lab06-web-1  Started
NAME          IMAGE               SERVICE   STATUS         PORTS
lab06-web-1   nginx:1.27-alpine   web       Up 2 seconds   0.0.0.0:8080->80/tcp
<title>Welcome to nginx!</title>
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Vous relancez `docker compose up -d` sans rien changer. Compose va-t-il recréer le conteneur ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose up -d
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
[+] Running 1/0
 ✔ Container lab06-web-1  Running
```

🔍 **Lecture du résultat**

- ✅ `Running` : rien n'a été recréé. Compose compare l'état voulu et l'état réel ; s'ils sont identiques, il ne fait
  rien. C'est l'**idempotence**.
- ℹ️ Noms générés : réseau `lab06_default`, conteneur `lab06-web-1` (projet, service, numéro d'instance).

### Étape 3 — Deux services qui se parlent : API et cache

On remplace `web` par l'API TaskFlow et son cache Redis. L'API reçoit le **nom du service** `cache` dans la variable
`REDIS_HOST` : sur le réseau du projet, ce nom est résolu par le DNS. Redis stocke ses données dans un **volume
nommé** pour survivre aux recréations. La route `/api/info` n'a besoin que de Redis : elle compte les visites.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`compose.yaml` — version 2](manifestes/etape3/compose.yaml)

```yaml
name: lab06

services:
  api:
    image: taskflow-api:v1
    ports:
      - "8000:5000"
    environment:
      REDIS_HOST: cache          # le NOM du service ci-dessous
      APP_VERSION: v1-compose

  cache:
    image: redis:7-alpine
    command: ["redis-server", "--appendonly", "yes"]   # persistance sur disque
    volumes:
      - redis-data:/data

volumes:
  redis-data:
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
nano compose.yaml                     # remplacez tout le contenu
docker compose up -d --remove-orphans # supprime le service web, qui n'est plus décrit
for i in 1 2 3; do curl -s localhost:8000/api/info; echo; done
docker compose exec cache redis-cli GET visits
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":1}
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":2}
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":3}
"3"
```

🔍 **Lecture du résultat**

- ✅ Le compteur augmente : l'API joint bien `cache` par son nom.
- ✅ `redis-cli` confirme la valeur stockée dans Redis.

> [!TIP]
> Avec `docker compose exec`, on désigne un **service** (`cache`), pas un nom de conteneur (`lab06-cache-1`).

### Étape 4 — Modifier la stack

Le fichier décrit l'état voulu ; le modifier puis relancer `up -d` suffit pour mettre à jour. Compose compare service
par service et ne recrée **que** ceux dont la configuration a changé.

> [!IMPORTANT]
> 🔮 **Prédiction** — Vous changez `APP_VERSION` en `v1-modifiee`. Quels conteneurs seront recréés ? Le compteur de
> visites repartira-t-il de zéro ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/APP_VERSION: v1-compose/APP_VERSION: v1-modifiee/' compose.yaml
docker compose up -d
curl -s localhost:8000/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
 ✔ Container lab06-cache-1  Running
 ✔ Container lab06-api-1    Started
{"app":"taskflow-api",…,"version":"v1-modifiee","visits":4}
```

🔍 **Lecture du résultat**

- ✅ Seule l'API a été recréée ; le cache est intact et le compteur **continue** (4).

### Étape 5 — Mettre à l'échelle

L'API ne stocke rien elle-même (*stateless*) : on peut en lancer plusieurs exemplaires. Mais trois conteneurs ne
peuvent pas publier le **même** port de la VM : on donne une **plage** de ports, un par instance.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/- "8000:5000"/- "8001-8003:5000"/' compose.yaml
docker compose up -d --scale api=3
docker compose ps api
for p in 8001 8002 8003; do curl -s localhost:$p/api/info; echo; done
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME          SERVICE   STATUS         PORTS
lab06-api-1   api       Up 5 seconds   0.0.0.0:8001->5000/tcp
lab06-api-2   api       Up 4 seconds   0.0.0.0:8002->5000/tcp
lab06-api-3   api       Up 4 seconds   0.0.0.0:8003->5000/tcp
{"hostname":"4f1c2a…","visits":5, …}
{"hostname":"9b8e1d…","visits":6, …}
{"hostname":"c2d7a0…","visits":7, …}
```

🔍 **Lecture du résultat**

- ✅ Trois `hostname` différents, mais **un seul** compteur : l'état est dans Redis, pas dans l'API.
- ⚠️ C'est vous qui choisissez le port à appeler : il manque un **répartiteur de charge** (le frontend Nginx au LAB 07,
  les Services Kubernetes au LAB 15).

### Étape 6 — Arrêter, redémarrer, supprimer

`stop` arrête les conteneurs sans les supprimer ; `down` supprime conteneurs et réseau mais **garde** les volumes ;
`down -v` supprime aussi les volumes, donc les données.

> [!IMPORTANT]
> 🔮 **Prédiction** — Après `docker compose down` puis `up`, le compteur de visites sera-t-il conservé ? Et après
> `docker compose down -v` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker compose stop && docker compose ps -a
docker compose start
docker compose down
docker volume ls | grep lab06
docker compose up -d --scale api=1
docker compose exec cache redis-cli GET visits
docker compose down -v
docker volume ls | grep lab06 || echo "aucun volume lab06"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
local     lab06_redis-data
"7"
aucun volume lab06
```

🔍 **Lecture du résultat**

- ✅ Après `down`, le volume `lab06_redis-data` existe toujours : le compteur est conservé.
- ❌ Après `down -v`, le volume a disparu avec les données.

> [!CAUTION]
> `docker compose down -v` **efface les données** des volumes du projet. En production, réfléchissez à deux fois.

---

## 5. Exercice

### 5.1 Mission de diagnostic

Repartez du fichier version 2 (`cp ~/k8s-debutant/jour-2/LAB-06-Compose-premiers-pas/manifestes/etape3/compose.yaml .`)
et introduisez successivement les deux erreurs suivantes, commises par un collègue.

| Incident | Modification du collègue | Symptôme |
|---|---|---|
| I1 | la ligne `image: taskflow-api:v1` est décalée de deux espaces vers la gauche | `docker compose up -d` refuse de démarrer |
| I2 | `REDIS_HOST: cache` devient `REDIS_HOST: redis` | l'API répond, mais `visits` vaut `null` |

Pour chaque incident : symptôme, commande décisive (`docker compose config`, `docker compose logs`, `docker compose
exec api …`), cause, correction et preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Ajoutez un service `web` (nginx, port 8080) et démarrez **uniquement** ce service |
| E2 | Affichez la configuration finale calculée par Compose |
| E3 | Suivez en direct les journaux du seul service `api` |

**Questions**

1. Pourquoi `docker compose up -d` lancé deux fois de suite ne fait-il rien la seconde fois ?
2. Comment l'API trouve-t-elle l'adresse du cache ?
3. Pourquoi le compteur reste-t-il cohérent avec trois instances de l'API ?
4. Quelle différence entre `down` et `down -v` ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/labs/lab06 && docker compose down -v
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Déclaratif | on décrit l'état voulu, Compose calcule les actions |
| Service | modèle de conteneur ; son nom est son **nom DNS** sur le réseau du projet |
| Idempotence | `up -d` n'applique que les différences |
| Scaling | `--scale service=N` pour un service **stateless** |
| `down` / `down -v` | supprime la stack / supprime aussi les données |
