<h1 align="center">LAB 03 — Images Docker : couches, Dockerfile, versions et registry</h1>

<p align="center"><em>Emballer TaskFlow dans une image reproductible, versionnée et partageable : c'est elle qui voyagera jusqu'à Kubernetes.</em></p>

<p align="center"><b>Jour 1</b> · ⏱ 70 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer qu'une image est un empilement de **couches** en lecture seule et ce qu'est le **Copy-on-Write** ;
- écrire un **Dockerfile** et ordonner ses instructions pour profiter du **cache** ;
- construire l'image de l'API **TaskFlow** ;
- **étiqueter** une image, la **pousser** dans un registry et la **récupérer** ;
- distinguer un service **stateless** d'un service **stateful**.

---

## 1. Mise en situation

Les développeurs de TaskFlow livrent le code de l'API (Python Flask) dans `~/k8s-debutant/app-fil-rouge/api`.
Votre mission : en faire une **image** que n'importe quel serveur pourra exécuter à l'identique, la **versionner**, et
la déposer dans le **registry privé** de l'équipe.

| Besoin | Réponse technique |
|---|---|
| Le même logiciel partout | une image construite depuis un Dockerfile |
| Des constructions rapides | un Dockerfile bien ordonné (cache des couches) |
| Savoir ce qui tourne en production | des **tags** de version explicites |
| Partager l'image | un **registry** |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker et le dépôt de la formation cloné dans `~/k8s-debutant`. Travaillez dans `~/labs/lab03`.

---

## 2. Notions théoriques

### 2.1 Une image = des couches

Chaque instruction d'un Dockerfile qui modifie des fichiers (`RUN`, `COPY`, `ADD`) crée une **couche**. Les couches
sont en **lecture seule** et **partagées** entre images. Au démarrage, le conteneur ajoute une couche d'écriture ;
modifier un fichier d'une couche inférieure le **copie** d'abord dans cette couche : c'est le **Copy-on-Write**.

![Couches d'une image et couche du conteneur](img/lab03-couches.svg)

### 2.2 Le Dockerfile

| Instruction | Rôle | Exemple |
|---|---|---|
| `FROM` | image de base (en premier) | `FROM python:3.12-slim` |
| `WORKDIR` | dossier courant pour la suite | `WORKDIR /app` |
| `COPY` | copier des fichiers dans l'image | `COPY app.py .` |
| `RUN` | exécuter une commande **pendant la construction** | `RUN pip install flask` |
| `ENV` | variable d'environnement | `ENV APP_VERSION=v1` |
| `EXPOSE` | documenter le port d'écoute | `EXPOSE 5000` |
| `USER` | utilisateur qui exécutera l'application | `USER appuser` |
| `CMD` | commande lancée **au démarrage du conteneur** | `CMD ["python", "app.py"]` |

### 2.3 Le cache des couches

Lors d'une reconstruction, Docker réutilise chaque couche tant que l'instruction et ses fichiers n'ont pas changé.
Dès qu'une couche change, **toutes les suivantes** sont reconstruites. D'où la règle : ce qui change rarement en
haut, ce qui change souvent en bas.

![Effet d'une modification sur le cache](img/lab03-cache.svg)

### 2.4 Tags, registry et cycle de vie

Une image se construit (`build`), s'étiquette (`tag`), se pousse dans un registry (`push`), se récupère ailleurs
(`pull`) et s'exécute (`run`). Le **tag** désigne une version ; `latest` n'est qu'une étiquette par défaut.

![Cycle de vie d'une image](img/lab03-cycle-image.svg)

### 2.5 Stateless ou stateful ?

| | Stateless (sans état) | Stateful (avec état) |
|---|---|---|
| Définition | ne garde aucune donnée entre deux requêtes | conserve des données |
| Dans TaskFlow | `frontend`, `api` | `db` (PostgreSQL), `cache` (Redis) |
| Supprimer une instance | aucune perte | perte de données sans volume |
| Multiplier les instances | facile | délicat (réplication) |

---

## 3. Énoncé

1. Explorez les couches d'une image officielle.
2. Observez le Copy-on-Write d'un conteneur.
3. Écrivez votre premier Dockerfile et construisez une image `mon-site:1.0`.
4. Construisez l'image `taskflow-api:v1` et mesurez l'effet du cache.
5. Testez l'API seule et interprétez ses deux routes de santé.
6. Donnez plusieurs étiquettes à l'image.
7. Poussez l'image dans un registry privé et récupérez-la.

---

## 4. Réalisation pas à pas

### Étape 1 — Explorer une image existante

Une image officielle comme `python:3.12-slim` est elle-même construite par un Dockerfile. `docker history` affiche
ses couches, de la plus récente à la plus ancienne, avec leur taille : on voit quelles instructions pèsent.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab03 && cd ~/labs/lab03
docker pull python:3.12-slim
docker history python:3.12-slim --format "{{.Size}}\t{{.CreatedBy}}" | head -6
docker image inspect python:3.12-slim --format '{{len .RootFS.Layers}} couches'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
0B      CMD ["python3"]
0B      ENV PYTHON_SHA256=...
36.5MB  RUN /bin/sh -c set -eux; ...
...
4 couches
```

🔍 **Lecture du résultat**

- ℹ️ Les lignes à `0B` (`CMD`, `ENV`) ne sont que des **métadonnées**.
- ✅ Seules `RUN`, `COPY` et `ADD` ajoutent réellement des fichiers.

### Étape 2 — Observer le Copy-on-Write

Un conteneur peut modifier des fichiers de son image… sans modifier l'image. `docker diff` liste ce que le conteneur
a ajouté (`A`) ou modifié (`C`) dans **sa** couche d'écriture.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name cow nginx:1.27-alpine
docker exec cow sh -c "echo test > /tmp/nouveau.txt && echo '# modif' >> /etc/nginx/nginx.conf"
docker diff cow
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
C /etc
C /etc/nginx
C /etc/nginx/nginx.conf
C /tmp
A /tmp/nouveau.txt
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Un **nouveau** conteneur lancé depuis `nginx:1.27-alpine` verra-t-il la ligne `# modif` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run --rm nginx:1.27-alpine tail -1 /etc/nginx/nginx.conf
docker rm -f cow
```

🔍 **Lecture du résultat**

- ✅ La ligne `# modif` est absente : l'image n'a pas changé. C'est ce qui permet de lancer 100 conteneurs
  depuis la même image, chacun avec sa propre couche d'écriture.

### Étape 3 — Mon premier Dockerfile

On emballe une page web dans une image nginx. Le Dockerfile part de l'image officielle (`FROM`) et y **copie** notre
page (`COPY`). La commande `docker build` reçoit un **contexte de build** (le `.` final) : le dossier dont le contenu
est envoyé au démon pour la construction.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`site/index.html`](manifestes/site/index.html)

```html
<!DOCTYPE html>
<html lang="fr">
  <head><meta charset="UTF-8"><title>Mon site</title></head>
  <body>
    <h1>Mon premier site conteneurisé</h1>
    <p>Version 1</p>
  </body>
</html>
```

📄 $\color{#8250df}{\textsf{Fichier}}$ [`site/Dockerfile`](manifestes/site/Dockerfile)

```dockerfile
# Image de base : nginx sur Alpine (légère)
FROM nginx:1.27-alpine

# Métadonnées facultatives
LABEL description="Mon premier site"

# On remplace la page par défaut par la nôtre
COPY index.html /usr/share/nginx/html/index.html

# Documentation : le conteneur écoute sur le port 80
EXPOSE 80
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cp -r ~/k8s-debutant/jour-1/LAB-03-Images-Dockerfile/manifestes/site . && cd site
docker build -t mon-site:1.0 .
docker run -d --name site -p 8080:80 mon-site:1.0
curl -s http://localhost:8080 | grep h1
cd ..
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
 => [1/2] FROM docker.io/library/nginx:1.27-alpine
 => [2/2] COPY index.html /usr/share/nginx/html/index.html
 => naming to docker.io/library/mon-site:1.0
<h1>Mon premier site conteneurisé</h1>
```

> [!WARNING]
> Oublier le `.` final de `docker build` est l'erreur la plus fréquente : `docker build` exige un contexte.

### Étape 4 — L'image de l'API TaskFlow et le cache

Le Dockerfile de l'API copie d'abord `requirements.txt` et installe les dépendances (couche lourde, rarement
modifiée), **puis** copie le code (couche légère, souvent modifiée). Il fait tourner l'application avec un
utilisateur non-root. Lisez-le avant de construire.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`app-fil-rouge/api/Dockerfile`](../../app-fil-rouge/api/Dockerfile)

```dockerfile
# ---- Image de l'API TaskFlow ----
# 1) On part d'une image Python officielle, légère
FROM python:3.12-slim

# 2) Dossier de travail dans le conteneur
WORKDIR /app

# 3) On copie d'abord les dépendances (meilleure utilisation du cache des couches)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# 4) Puis le code (change souvent -> couche placée en dernier)
COPY app.py .

# 5) On ne tourne pas en root (bonne pratique de sécurité)
RUN useradd --create-home appuser
USER appuser

# 6) Documentation du port + version par défaut
EXPOSE 5000
ENV APP_VERSION=v1

# 7) Lancement avec un serveur de production (1 processus, 4 threads)
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "1", "--threads", "4", "app:app"]
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/k8s-debutant/app-fil-rouge/api
time docker build -t taskflow-api:v1 .
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On ajoute une ligne de commentaire à `app.py` et on reconstruit. Combien de temps prendra la
> construction : autant, ou beaucoup moins ? Quelles étapes seront marquées `CACHED` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
echo "# modification de test" >> app.py
time docker build -t taskflow-api:v1 .
sed -i '$ d' app.py                    # on retire la ligne ajoutée
docker build -q -t taskflow-api:v1 .
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
 => CACHED [2/6] WORKDIR /app
 => CACHED [3/6] COPY requirements.txt .
 => CACHED [4/6] RUN pip install --no-cache-dir -r requirements.txt
 => [5/6] COPY app.py .
real    0m1.8s
```

🔍 **Lecture du résultat**

- ✅ Premier build : 20 à 60 s. Deuxième : **1 à 2 s**, car le `pip install` vient du cache.
- ℹ️ Si `COPY app.py` était placé **avant** `pip install`, chaque modification du code relancerait l'installation.

### Étape 5 — Tester l'API seule : vivante mais pas prête

L'API expose deux routes de santé : `/api/health` répond si le **processus** fonctionne ; `/api/ready` vérifie aussi
que ses **dépendances** (PostgreSQL, Redis) sont joignables. Lancée seule, sans base ni cache, elle doit être
« vivante » mais « pas prête ». Cette distinction sera essentielle dans Kubernetes (LAB 12).

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name api -p 5000:5000 taskflow-api:v1
sleep 2
curl -s http://localhost:5000/api/health ; echo
curl -s http://localhost:5000/api/ready ; echo
docker exec api whoami
docker rm -f api
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
{"status":"ok"}
{"error":"could not translate host name \"db\" to address: Name or service not known\n","status":"not-ready"}
appuser
```

🔍 **Lecture du résultat**

- ✅ `health` : le processus répond.
- ❌ `ready` : la base `db` est introuvable — normal, on l'ajoutera au LAB 05 et au LAB 07.
- ✅ `appuser` : l'application ne tourne pas en root.

### Étape 6 — Étiqueter et versionner

Une image peut porter **plusieurs étiquettes** : un tag n'est qu'un alias vers un identifiant d'image. En production,
on utilise des tags **explicites et immuables** (`1.0.0`, `v1`, hash du commit) : c'est la seule façon de savoir ce qui
tourne et de revenir en arrière.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker tag taskflow-api:v1 taskflow-api:1.0.0
docker tag taskflow-api:v1 taskflow-api:latest
docker images taskflow-api
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
REPOSITORY     TAG      IMAGE ID       SIZE
taskflow-api   1.0.0    7d3f1a2b9c8e   165MB
taskflow-api   latest   7d3f1a2b9c8e   165MB
taskflow-api   v1       7d3f1a2b9c8e   165MB
```

🔍 **Lecture du résultat**

- ✅ Trois lignes, **un seul** `IMAGE ID` : aucune copie, juste trois noms.

> [!WARNING]
> `latest` ne signifie **pas** « la dernière version » : c'est le tag utilisé quand on n'en précise aucun. Il peut
> désigner n'importe quelle version. À proscrire en production.

### Étape 7 — Pousser vers un registry privé

Un **registry** stocke et distribue les images. On en démarre un en local — c'est lui-même un conteneur. Pour pousser
vers ce registry, l'image doit porter **son adresse dans son nom** : `localhost:5000/taskflow-api:v1`.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name registry -p 5000:5000 --restart always registry:2
docker tag taskflow-api:v1 localhost:5000/taskflow-api:v1
docker push localhost:5000/taskflow-api:v1
curl -s http://localhost:5000/v2/_catalog ; echo
curl -s http://localhost:5000/v2/taskflow-api/tags/list ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
The push refers to repository [localhost:5000/taskflow-api]
5f70bf18a086: Pushed
...
v1: digest: sha256:3b2c... size: 1785
{"repositories":["taskflow-api"]}
{"name":"taskflow-api","tags":["v1"]}
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On supprime l'image locale `localhost:5000/taskflow-api:v1`. Peut-on la récupérer ? D'où ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker image rm localhost:5000/taskflow-api:v1
docker pull localhost:5000/taskflow-api:v1
```

🔍 **Lecture du résultat**

- ✅ `docker pull` récupère l'image depuis le registry : n'importe quel serveur ayant accès au registry peut le faire.

> [!NOTE]
> Le registry occupe le port 5000 : c'est pour cela que l'API a été arrêtée à l'étape 5. Gardez le registry et
> l'image `taskflow-api:v1` : ils servent dans les labs suivants.

---

## 5. Exercice

### 5.1 Mission de diagnostic

Un stagiaire vous transmet deux erreurs. Reproduisez-les, expliquez-les et corrigez-les.

| Incident | Commande | Message obtenu |
|---|---|---|
| I1 | dans `~/labs/lab03/site`, remplacez `COPY index.html` par `COPY index.htm` puis `docker build -t mon-site:1.1 .` | `failed to compute cache key … not found` |
| I2 | `docker push localhost:5000/mon-site:1.0` | `An image does not exist locally with the tag` |

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Une image `mon-site:2.0` (texte « Version 2 ») ; les versions 1.0 et 2.0 tournent en même temps sur 8081 et 8082 |
| E2 | Comparez la taille de `python:3.12` et `python:3.12-slim` et justifiez le choix de la seconde |
| E3 | `mon-site:1.0` poussée dans le registry sous le nom `formation/mon-site:1.0`, visible dans `_catalog` |
| E4 | Un **build multi-étapes** : une étape `alpine` génère `build.txt`, l'image finale nginx ne contient que ce fichier en plus |

**Questions**

1. Quelle est la différence entre `RUN` et `CMD` ?
2. 50 conteneurs tournent à partir d'une image de 150 Mo : combien de disque occupent les couches de l'image ?
3. Pourquoi certaines couches affichent-elles `Layer already exists` lors d'un `push` ?
4. Pourquoi faut-il préférer des applications stateless ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f site s1 s2 2>/dev/null
# On GARDE le registry et l'image taskflow-api:v1 pour la suite
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Image | couches en lecture seule, partagées ; le conteneur ajoute une couche d'écriture (Copy-on-Write) |
| Dockerfile | `FROM` → `WORKDIR` → `COPY`/`RUN` → `USER` → `CMD` ; ce qui change souvent **en bas** |
| Tag | version explicite et immuable ; jamais `latest` en production |
| Registry | `docker tag registry/nom:version` puis `docker push` / `docker pull` |
| Stateless | facile à multiplier et à remplacer : l'état va dans une base ou un cache |
