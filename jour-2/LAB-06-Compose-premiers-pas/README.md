# LAB-06 — Docker Compose : premiers pas

> **Jour 2 · ⏱ 45 min · Niveau ★☆☆**

## 🎯 Objectifs

- Comprendre l'intérêt d'une description **déclarative** d'une application multi-conteneurs.
- Lire et écrire un fichier `compose.yaml` : **services**, **ports**, **variables**, **volumes**.
- Piloter une stack : `up`, `ps`, `logs`, `exec`, `stop`, `down`.
- Mettre plusieurs instances d'un service à l'échelle (`--scale`).

---

## 🧠 Le concept en 2 minutes

Hier soir, pour lancer TaskFlow (3 conteneurs), il a fallu **un réseau, un volume, 3 longues commandes `docker run`** et
les taper dans le bon ordre. Docker Compose remplace tout cela par **un fichier** qui décrit l'état voulu.

```mermaid
flowchart LR
    subgraph AVANT["❌ Impératif : je dis COMMENT faire"]
        direction TB
        a1["docker network create …"] --> a2["docker volume create …"] --> a3["docker run db …"] --> a4["docker run cache …"] --> a5["docker run api …"]
    end
    subgraph APRES["✅ Déclaratif : je dis CE QUE je veux"]
        direction TB
        f["📄 compose.yaml"] --> u["docker compose up -d"]
    end
    AVANT --> APRES
```

> 🎼 **Analogie** : `docker run`, c'est demander à chaque musicien de jouer, un par un. Compose, c'est donner la
> **partition** au chef d'orchestre : il fait entrer tout le monde, dans l'ordre, et peut tout arrêter d'un geste.

### Anatomie d'un fichier Compose

```yaml
name: mon-projet          # nom du projet (préfixe des conteneurs, réseaux, volumes)

services:                 # ← la liste des conteneurs à lancer
  web:                    # ← nom du service = nom DNS sur le réseau
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
    environment:
      CLE: valeur
    volumes:
      - donnees:/data

volumes:                  # ← volumes nommés déclarés
  donnees:
```

> [!NOTE]
> Compose crée **automatiquement un réseau** par projet (`<projet>_default`) : tous les services s'y retrouvent et
> se joignent **par leur nom de service**. Plus besoin de `docker network create` !

| Commande | Rôle |
|---|---|
| `docker compose up -d` | crée/met à jour et démarre toute la stack |
| `docker compose ps` | état des services |
| `docker compose logs -f [service]` | journaux (de tous ou d'un service) |
| `docker compose exec <service> sh` | shell dans un service |
| `docker compose stop / start` | arrêter / redémarrer sans supprimer |
| `docker compose down [-v]` | tout supprimer (`-v` : volumes compris) |

---

## 01 · Vérifier Compose — ⏱ 2 min

**🖥️ Terminal**

```bash
docker compose version
mkdir -p ~/labs/lab06 && cd ~/labs/lab06
```

**✅ Résultat attendu** : `Docker Compose version v2.x.x`

> [!WARNING]
> On utilise **`docker compose`** (avec un espace, plugin v2). L'ancienne commande `docker-compose` (avec un tiret)
> est obsolète. Le fichier peut s'appeler `compose.yaml` (recommandé) ou `docker-compose.yml`.

---

## 02 · Un premier service — ⏱ 8 min

**📄 Fichier : `compose.yaml`** *(version 1)*

```yaml
name: lab06

services:
  web:
    image: nginx:1.27-alpine
    ports:
      - "8080:80"
```

**🖥️ Terminal**

```bash
nano compose.yaml
docker compose up -d
```

**✅ Résultat attendu**

```text
[+] Running 2/2
 ✔ Network lab06_default  Created
 ✔ Container lab06-web-1  Started
```

```bash
docker compose ps
curl -s localhost:8080 | grep title
docker compose logs web
```

Observez les noms créés : réseau `lab06_default`, conteneur `lab06-web-1` (projet + service + numéro d'instance).

> [!IMPORTANT]
> **🏁 Checkpoint** — Relancez `docker compose up -d` une deuxième fois. Que se passe-t-il ? Pourquoi ?
> *(Réponse : rien — « Running ». Compose compare l'état voulu et l'état réel : rien n'a changé, il ne fait rien.
> C'est l'**idempotence**.)*

---

## 03 · Deux services qui se parlent : API + cache — ⏱ 12 min

On réutilise l'image `taskflow-api:v1` construite au LAB-03. Pour l'instant **sans base de données** : la route
`/api/info` n'a besoin que de Redis pour compter les visites.

```mermaid
flowchart LR
    U([curl]) -->|localhost:8000| A[api]
    subgraph NET["réseau lab06_default"]
        A -->|"cache:6379"| C[(cache<br/>Redis)]
    end
```

**📄 Fichier : `compose.yaml`** *(version 2 — remplacez tout le contenu)*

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
    volumes:
      - redis-data:/data
    command: ["redis-server", "--appendonly", "yes"]

volumes:
  redis-data:
```

**🖥️ Terminal**

```bash
docker compose up -d --remove-orphans
docker compose ps
for i in 1 2 3; do curl -s localhost:8000/api/info; echo; done
```

> [!NOTE]
> `--remove-orphans` supprime le service `web` qui n'est plus décrit dans le fichier.

**✅ Résultat attendu** : le compteur `visits` augmente à chaque appel.

```text
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":1}
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":2}
{"app":"taskflow-api","hostname":"4f1c2a…","uptime_s":3,"version":"v1-compose","visits":3}
```

Interrogez Redis directement :

```bash
docker compose exec cache redis-cli GET visits
```

**✅ Résultat attendu** : `"3"`

> [!TIP]
> Dans `docker compose exec`, on désigne un **service** (`cache`), pas un nom de conteneur (`lab06-cache-1`).

---

## 04 · Modifier la stack : Compose ne recrée que ce qui change — ⏱ 6 min

Changez la version affichée dans `compose.yaml` : `APP_VERSION: v1-modifiee`, puis :

**🖥️ Terminal**

```bash
docker compose up -d
```

**✅ Résultat attendu**

```text
 ✔ Container lab06-cache-1  Running      ← intact
 ✔ Container lab06-api-1    Started      ← recréé
```

```bash
curl -s localhost:8000/api/info ; echo
```

**✅ Résultat attendu** : `"version":"v1-modifiee"` et le compteur `visits` **continue** (le cache n'a pas été touché).

---

## 05 · Mettre à l'échelle — ⏱ 8 min

On veut 3 instances de l'API. Problème : 3 conteneurs ne peuvent pas tous publier le port 8000.
On donne donc une **plage de ports** :

Dans `compose.yaml`, remplacez `- "8000:5000"` par :

```yaml
    ports:
      - "8001-8003:5000"
```

**🖥️ Terminal**

```bash
docker compose up -d --scale api=3
docker compose ps api
for p in 8001 8002 8003; do curl -s localhost:$p/api/info; echo; done
```

**✅ Résultat attendu** : 3 conteneurs `lab06-api-1/2/3`, 3 `hostname` différents, mais **un seul compteur partagé** dans Redis.

```text
{"hostname":"4f1c2a…","visits":7, …}
{"hostname":"9b8e1d…","visits":8, …}
{"hostname":"c2d7a0…","visits":9, …}
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi le compteur est-il cohérent alors que 3 API différentes répondent ?
> Qu'est-ce que cela dit de l'API : *stateless* ou *stateful* ?

> [!NOTE]
> Ici, c'est **vous** qui choisissez le port à appeler. Il manque un **répartiteur de charge** devant les API :
> ce sera le rôle du frontend Nginx au LAB-07… et des **Services** Kubernetes au jour 3.

---

## 06 · Arrêter, redémarrer, supprimer — ⏱ 6 min

**🖥️ Terminal**

```bash
docker compose stop              # conteneurs arrêtés, mais conservés
docker compose ps -a
docker compose start
docker compose down              # conteneurs et réseau supprimés, volumes conservés
docker volume ls | grep lab06
docker compose up -d --scale api=1
docker compose exec cache redis-cli GET visits     # le compteur a survécu
docker compose down -v           # tout supprimer, volumes compris
docker volume ls | grep lab06    # plus rien
```

**✅ Résultat attendu** : après `down` (sans `-v`), le volume `lab06_redis-data` existe toujours et le compteur est conservé ;
après `down -v`, il a disparu.

> [!WARNING]
> `docker compose down -v` **efface les données**. En production, réfléchissez à deux fois !

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Ajoutez au fichier un service `web` (nginx) publié sur le port 8080. Démarrez **uniquement** ce service.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Affichez la configuration **finale** calculée par Compose (variables remplacées, valeurs par défaut ajoutées).

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Introduisez volontairement une erreur d'indentation dans `compose.yaml` et lisez le message d'erreur.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Compose décrit une application multi-conteneurs dans **un fichier déclaratif** versionnable.
- Un **service** = un modèle de conteneur ; son nom est son **nom DNS** sur le réseau du projet.
- `up -d` est **idempotent** : il ne change que ce qui diffère de l'état voulu.
- `--scale service=N` multiplie les instances d'un service stateless.
- `down` garde les volumes, `down -v` les supprime.
