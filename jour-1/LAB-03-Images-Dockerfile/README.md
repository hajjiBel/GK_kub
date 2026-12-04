# LAB-03 — Images Docker : couches, Dockerfile, versions et registry

> **Jour 1 · ⏱ 70 min · Niveau ★★☆**

## 🎯 Objectifs

- Comprendre qu'une image est un **empilement de couches** en lecture seule.
- Observer le **Copy-on-Write** d'un conteneur.
- Écrire un **Dockerfile** et construire une image, en tirant parti du **cache**.
- Construire l'image de l'API **TaskFlow** (fil rouge).
- **Étiqueter** (tag) une image, la **pousser** et la **récupérer** depuis un registry privé.

---

## 🧠 Le concept en 2 minutes

### Une image = des couches empilées

Chaque instruction d'un Dockerfile qui modifie des fichiers crée une **couche**. Les couches sont **partagées** entre images :
si 10 images partent de `python:3.12-slim`, cette base n'est stockée **qu'une fois** sur le disque.

```mermaid
flowchart BT
    L1["Couche 1 : Debian slim (FROM)"] --> L2["Couche 2 : Python 3.12"]
    L2 --> L3["Couche 3 : pip install (dépendances)"]
    L3 --> L4["Couche 4 : COPY app.py"]
    L4 --> RW["✏️ Couche du conteneur (lecture/écriture)<br/>créée au docker run, supprimée au docker rm"]
    style RW fill:#fff3cd,stroke:#d4a106
```

> 📚 **Analogie** : des **calques transparents** posés les uns sur les autres. On voit le résultat final en regardant
> d'en haut. Le conteneur ajoute un dernier calque sur lequel il peut écrire ; les calques du dessous ne sont jamais modifiés.

**Copy-on-Write (CoW)** : quand un conteneur modifie un fichier d'une couche inférieure, le fichier est d'abord **copié**
dans la couche du conteneur, puis modifié. L'image reste intacte → on peut lancer 100 conteneurs de la même image.

### Le cycle de vie d'une image

```mermaid
flowchart LR
    DF[📄 Dockerfile] -- docker build --> IMG[🧱 Image locale]
    IMG -- docker tag --> TAG[🏷️ registry/nom:version]
    TAG -- docker push --> REG[(☁️ Registry)]
    REG -- docker pull --> IMG2[🧱 Image sur un autre serveur]
    IMG2 -- docker run --> CT[📦 Conteneur]
```

| Élément | Rôle |
|---|---|
| **Dockerfile** | la recette, en texte, versionnée avec le code |
| **Registry** | l'entrepôt d'images (Docker Hub, GitLab, Harbor, ACR, ECR…) |
| **Tag** | l'étiquette de version : `taskflow-api:1.0.0` |

---

## 01 · Explorer une image existante — ⏱ 8 min

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab03 && cd ~/labs/lab03
docker pull python:3.12-slim
docker images python
docker history python:3.12-slim
```

**✅ Résultat attendu** : `docker history` liste les couches, de la plus récente (en haut) à la base (en bas), avec leur taille.

```text
IMAGE          CREATED       CREATED BY                                      SIZE
a1b2c3d4e5f6   2 weeks ago   CMD ["python3"]                                 0B
<missing>      2 weeks ago   RUN /bin/sh -c set -eux; ...                    40MB
...
<missing>      3 weeks ago   # debian.sh --arch 'amd64' ...                  74.8MB
```

```bash
docker image inspect python:3.12-slim --format '{{len .RootFS.Layers}} couches'
```

> [!NOTE]
> Les instructions comme `CMD`, `ENV` ou `EXPOSE` ne créent que des **métadonnées** (taille `0B`).
> Seules `RUN`, `COPY` et `ADD` ajoutent réellement des fichiers.

---

## 02 · Observer le Copy-on-Write — ⏱ 6 min

**🖥️ Terminal**

```bash
docker run -d --name cow nginx:1.27-alpine
docker exec cow sh -c "echo test > /tmp/nouveau.txt && echo '# modif' >> /etc/nginx/nginx.conf"
docker diff cow
```

**✅ Résultat attendu**

```text
C /etc
C /etc/nginx
C /etc/nginx/nginx.conf      ← C = Changed (copié puis modifié)
C /tmp
A /tmp/nouveau.txt           ← A = Added
...
```

```bash
docker run --rm nginx:1.27-alpine tail -1 /etc/nginx/nginx.conf
docker rm -f cow
```

**✅ Résultat attendu** : un nouveau conteneur ne voit **pas** la ligne `# modif` : l'image n'a pas été modifiée.

> [!IMPORTANT]
> **🏁 Checkpoint** — Si 50 conteneurs tournent à partir de la même image de 150 Mo,
> combien d'espace disque occupent les couches de l'image ? *(Réponse : 150 Mo, une seule fois.)*

---

## 03 · Mon premier Dockerfile — ⏱ 12 min

On va emballer une page web personnelle dans une image nginx.

**📄 Fichier : `site/index.html`**

```html
<!DOCTYPE html>
<html lang="fr">
  <head><meta charset="UTF-8"><title>Mon site</title></head>
  <body>
    <h1>Mon premier site conteneurisé 🚀</h1>
    <p>Version 1</p>
  </body>
</html>
```

**📄 Fichier : `site/Dockerfile`**

```dockerfile
# Image de base : nginx sur Alpine (légère)
FROM nginx:1.27-alpine

# Métadonnées (facultatives mais utiles)
LABEL maintainer="stagiaire@formation.local"
LABEL description="Mon premier site"

# On remplace la page par défaut par la nôtre
COPY index.html /usr/share/nginx/html/index.html

# Documentation : le conteneur écoute sur le port 80
EXPOSE 80
```

**🖥️ Terminal**

```bash
mkdir -p site && cd site
nano index.html       # collez le contenu, Ctrl+O, Entrée, Ctrl+X
nano Dockerfile
docker build -t mon-site:1.0 .
```

> [!WARNING]
> N'oubliez pas le **point** à la fin de `docker build … .` : c'est le **contexte de build**,
> le dossier dont le contenu est envoyé au démon Docker.

**✅ Résultat attendu**

```text
[+] Building 2.1s (7/7) FINISHED
 => [1/2] FROM docker.io/library/nginx:1.27-alpine
 => [2/2] COPY index.html /usr/share/nginx/html/index.html
 => naming to docker.io/library/mon-site:1.0
```

```bash
docker run -d --name site -p 8080:80 mon-site:1.0
curl -s http://localhost:8080 | grep h1
```

**✅ Résultat attendu** : `<h1>Mon premier site conteneurisé 🚀</h1>`

### Les instructions essentielles

| Instruction | Rôle | Exemple |
|---|---|---|
| `FROM` | image de base (obligatoire, en premier) | `FROM python:3.12-slim` |
| `WORKDIR` | dossier courant pour la suite | `WORKDIR /app` |
| `COPY` | copier des fichiers du contexte vers l'image | `COPY app.py .` |
| `RUN` | exécuter une commande **pendant le build** | `RUN pip install flask` |
| `ENV` | variable d'environnement | `ENV APP_VERSION=v1` |
| `EXPOSE` | documenter le port d'écoute | `EXPOSE 5000` |
| `USER` | utilisateur qui exécute le processus | `USER appuser` |
| `CMD` | commande lancée **au démarrage du conteneur** | `CMD ["python", "app.py"]` |

> [!IMPORTANT]
> **🏁 Checkpoint** — Quelle est la différence entre `RUN` et `CMD` ?

---

## 04 · L'image de l'API TaskFlow (fil rouge) — ⏱ 15 min

Ouvrez le Dockerfile de l'API et lisez les commentaires :

**🖥️ Terminal**

```bash
cd ~/k8s-debutant/app-fil-rouge/api
cat Dockerfile
```

```dockerfile
FROM python:3.12-slim
WORKDIR /app
COPY requirements.txt .                                # ① dépendances d'abord
RUN pip install --no-cache-dir -r requirements.txt     # ② couche lourde, rarement modifiée
COPY app.py .                                          # ③ code ensuite (change souvent)
RUN useradd --create-home appuser
USER appuser                                           # ④ pas de root
EXPOSE 5000
ENV APP_VERSION=v1
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "app:app"]
```

Construisez l'image **en mesurant le temps** :

```bash
time docker build -t taskflow-api:v1 .
```

**✅ Résultat attendu** : le premier build prend 20 à 60 s (téléchargement de Python et `pip install`).

### Le cache des couches

Modifiez une ligne du code (par exemple un commentaire) puis reconstruisez :

```bash
echo "# modification de test" >> app.py
time docker build -t taskflow-api:v1 .
```

**✅ Résultat attendu** : le build prend **1 à 2 secondes**. Observez les lignes `CACHED` :

```text
 => CACHED [2/6] WORKDIR /app
 => CACHED [3/6] COPY requirements.txt .
 => CACHED [4/6] RUN pip install --no-cache-dir -r requirements.txt
 => [5/6] COPY app.py .
```

```mermaid
flowchart LR
    A[FROM ✅ cache] --> B[COPY requirements ✅ cache] --> C[RUN pip install ✅ cache] --> D[COPY app.py 🔄 reconstruit] --> E[suivantes 🔄 reconstruites]
```

> [!TIP]
> **Règle d'or** : placez ce qui change **rarement** en haut du Dockerfile et ce qui change **souvent** en bas.
> Dès qu'une couche change, toutes les couches suivantes sont reconstruites.

Annulez la modification et testez l'API **seule** :

```bash
git checkout app.py 2>/dev/null || sed -i '$ d' app.py
docker build -t taskflow-api:v1 .
docker run -d --name api -p 5000:5000 taskflow-api:v1
sleep 2
curl -s http://localhost:5000/api/health ; echo
curl -s http://localhost:5000/api/ready ; echo
```

**✅ Résultat attendu**

```text
{"status":"ok"}
{"error":"could not translate host name \"db\" ...","status":"not-ready"}
```

> [!NOTE]
> L'API **vit** (`health` = ok) mais n'est **pas prête** (`ready` = 503) : elle n'a ni base de données ni cache.
> Cette distinction *vivant / prêt* sera essentielle dans Kubernetes (LAB-12). On assemblera les 4 services au LAB-07.

```bash
docker exec api whoami       # → appuser (et non root)
docker rm -f api
```

---

## 05 · Étiqueter (tag) et versionner — ⏱ 8 min

Une image peut porter **plusieurs étiquettes**. Une étiquette est un simple *alias* vers un identifiant d'image.

**🖥️ Terminal**

```bash
docker tag taskflow-api:v1 taskflow-api:1.0.0
docker tag taskflow-api:v1 taskflow-api:latest
docker images taskflow-api
```

**✅ Résultat attendu** : trois lignes avec **le même IMAGE ID**.

```text
REPOSITORY     TAG      IMAGE ID       SIZE
taskflow-api   1.0.0    7d3f1a2b9c8e   165MB
taskflow-api   latest   7d3f1a2b9c8e   165MB
taskflow-api   v1       7d3f1a2b9c8e   165MB
```

> [!WARNING]
> **Le piège de `latest`** : ce n'est **pas** « la dernière version », c'est juste l'étiquette par défaut quand on n'en précise pas.
> En production, utilisez toujours une version explicite (`1.0.0`, `v1`, ou le hash du commit Git) :
> c'est la seule façon de savoir *exactement* ce qui tourne et de pouvoir revenir en arrière.

Format complet d'un nom d'image :

```text
registry.exemple.com:5000 / equipe / taskflow-api : 1.0.0
└──── registry ─────────┘  └ dépôt ┘ └── nom ───┘  └ tag ┘
(par défaut : docker.io)
```

---

## 06 · Pousser vers un registry privé — ⏱ 12 min

On démarre un **registry local** (c'est lui-même… un conteneur !).

```mermaid
flowchart LR
    V[VM : docker] -- push --> R[(registry :5000<br/>conteneur)]
    R -- pull --> V
```

**🖥️ Terminal**

```bash
docker run -d --name registry -p 5000:5000 --restart always registry:2
```

> [!NOTE]
> L'API TaskFlow utilise aussi le port 5000 : c'est pour ça qu'on l'a arrêtée à l'étape 04.

Pour pousser vers ce registry, l'image doit porter **son adresse dans son nom** :

```bash
docker tag taskflow-api:v1 localhost:5000/taskflow-api:v1
docker push localhost:5000/taskflow-api:v1
```

**✅ Résultat attendu**

```text
The push refers to repository [localhost:5000/taskflow-api]
5f70bf18a086: Pushed
...
v1: digest: sha256:3b2c... size: 1785
```

Interrogez le registry via son API :

```bash
curl -s http://localhost:5000/v2/_catalog
curl -s http://localhost:5000/v2/taskflow-api/tags/list
```

**✅ Résultat attendu** : `{"repositories":["taskflow-api"]}` puis `{"name":"taskflow-api","tags":["v1"]}`

Prouvez que l'image peut être **récupérée** : supprimez-la localement puis tirez-la du registry.

```bash
docker image rm localhost:5000/taskflow-api:v1
docker pull localhost:5000/taskflow-api:v1
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Pendant le `push`, certaines couches affichent `Mounted from` ou `Layer already exists`. Pourquoi ?

---

## 07 · Stateless ou stateful ? — ⏱ 4 min

| | **Stateless** (sans état) | **Stateful** (avec état) |
|---|---|---|
| Définition | ne garde aucune donnée entre deux requêtes | conserve des données (fichiers, base…) |
| Exemples TaskFlow | `frontend`, `api` | `db` (PostgreSQL), `cache` (Redis) |
| Si on le supprime | on en relance un autre, aucune perte | **perte de données** sans volume |
| Mise à l'échelle | facile : on en lance 10 | délicate : réplication, cohérence |

> [!TIP]
> Concevez vos applications **stateless** autant que possible : l'état part dans une base de données ou un cache.
> C'est ce qui rend le scaling et les mises à jour de Kubernetes si simples.

---

## 🧹 Nettoyage

```bash
docker rm -f site
# On GARDE le registry et l'image taskflow-api:v1 pour la suite
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Créez la version `2.0` de `mon-site` (texte « Version 2 »), lancez la 1.0 sur le port 8081
et la 2.0 sur le port 8082 en même temps.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Comparez la taille de `python:3.12` et `python:3.12-slim`. Que concluez-vous ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Poussez `mon-site:1.0` dans le registry local sous le nom `localhost:5000/formation/mon-site:1.0`
et vérifiez avec `_catalog`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**⭐ Exercice 4 (bonus)** — Écrivez un **build multi-étapes** : une première étape `alpine` génère un fichier
`build.txt` avec la date, la seconde (nginx) ne récupère que ce fichier.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Une image = des **couches en lecture seule**, partagées ; le conteneur ajoute une **couche d'écriture** (Copy-on-Write).
- Dockerfile : `FROM` → `WORKDIR` → `COPY`/`RUN` → `USER` → `CMD`. Ce qui change souvent **en bas**.
- `docker build -t nom:tag .` · `docker tag` · `docker push` · `docker pull`.
- **Jamais `latest` en production** : des versions explicites.
- Applications **stateless** = faciles à multiplier et à remplacer.
