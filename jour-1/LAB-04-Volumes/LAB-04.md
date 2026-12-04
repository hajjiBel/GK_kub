<h1 align="center">LAB 04 — Gérer les données : volumes, bind mounts et tmpfs</h1>

<p align="center"><em>Un conteneur est jetable, pas les données de TaskFlow. Placez-les là où elles survivront aux conteneurs.</em></p>

<p align="center"><b>Jour 1</b> · ⏱ 50 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- constater et expliquer la **perte de données** d'un conteneur sans stockage persistant ;
- utiliser les trois types de stockage : **volume nommé**, **bind mount**, **tmpfs** ;
- partager des données entre conteneurs (pattern *Data-Only Container* et alternative moderne) ;
- **sauvegarder** et **restaurer** un volume.

---

## 1. Mise en situation

TaskFlow stocke ses tâches dans **PostgreSQL**. Lors d'un test de mise à jour, un collègue a supprimé puis recréé
le conteneur de la base… et toutes les tâches ont disparu. Vous devez rendre les données **persistantes**, proposer
une solution pratique aux développeurs qui modifient le site en direct, et mettre en place une **sauvegarde**.

| Besoin | Type de stockage |
|---|---|
| Données de la base, en production | volume nommé |
| Fichiers modifiés en direct par un développeur | bind mount |
| Fichiers temporaires ou sensibles, jamais écrits sur disque | tmpfs |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker. Travaillez dans `~/labs/lab04`. PostgreSQL met quelques secondes à démarrer : si une commande
`psql` répond `the database system is starting up`, relancez-la.

---

## 2. Notions théoriques

### 2.1 Pourquoi les données disparaissent

Tout ce qu'un conteneur écrit va dans sa **couche d'écriture** (LAB 03), supprimée avec lui. Pour conserver des
données, il faut écrire **en dehors** du conteneur, dans un espace **monté** à un chemin précis du conteneur.

### 2.2 Trois façons de monter un stockage

![Les trois types de stockage](img/lab04-stockage.svg)

| Type | Où sont les données ? | Survit à `docker rm` ? | Usage typique |
|---|---|---|---|
| **Volume nommé** | zone gérée par Docker (`/var/lib/docker/volumes`) | ✅ oui | bases de données, production |
| **Bind mount** | un dossier précis de l'hôte | ✅ oui | développement, fichiers de configuration |
| **tmpfs** | mémoire vive | ❌ non, ni même à l'arrêt | fichiers temporaires ou secrets |

| Syntaxe courte | Syntaxe longue équivalente |
|---|---|
| `-v pgdata:/var/lib/postgresql/data` | `--mount type=volume,source=pgdata,target=/var/lib/postgresql/data` |
| `-v ~/www:/usr/share/nginx/html:ro` | `--mount type=bind,source=$HOME/www,target=/usr/share/nginx/html,readonly` |
| `--tmpfs /cache:size=32m` | `--mount type=tmpfs,target=/cache,tmpfs-size=33554432` |

### 2.3 Sauvegarder un volume

Un volume n'est pas un fichier que l'on copie directement : on lance un **conteneur jetable** qui monte le volume et un
dossier de l'hôte, et qui fabrique une archive.

![Sauvegarde d'un volume](img/lab04-sauvegarde.svg)

---

## 3. Énoncé

1. Montrez que les données d'une base PostgreSQL sans volume sont perdues à la recréation du conteneur.
2. Rendez-les persistantes avec un volume nommé.
3. Servez un site dont les fichiers sont modifiés en direct depuis la VM, puis protégez-les en lecture seule.
4. Utilisez un tmpfs et vérifiez qu'il est effacé à l'arrêt.
5. Partagez des données entre deux conteneurs.
6. Sauvegardez le volume de la base et restaurez-le dans un nouveau volume.

---

## 4. Réalisation pas à pas

### Étape 1 — Le problème : une base sans volume

On lance PostgreSQL sans préciser de stockage, on crée une table, puis on simule une mise à jour : suppression et
recréation du conteneur. C'est exactement ce que fera un orchestrateur à chaque nouvelle version.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab04 && cd ~/labs/lab04
docker run -d --name pg -e POSTGRES_PASSWORD=secret postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "CREATE TABLE stagiaires (nom TEXT);"
docker exec pg psql -U postgres -c "INSERT INTO stagiaires VALUES ('Amine'), ('Sarra');"
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
  nom
-------
 Amine
 Sarra
(2 rows)
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On supprime le conteneur `pg` et on en recrée un identique. La table `stagiaires` existera-t-elle ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f pg
docker run -d --name pg -e POSTGRES_PASSWORD=secret postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
docker volume ls
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : données perdues (voulu)}}$

```text
ERROR:  relation "stagiaires" does not exist
DRIVER    VOLUME NAME
local     3f9a1c…e2           ← volumes anonymes, un par conteneur
local     b81d07…4c
```

🔍 **Lecture du résultat**

- ❌ Les données ont disparu avec l'ancien conteneur.
- ℹ️ L'image `postgres` déclare un volume **anonyme** : chaque conteneur reçoit le sien, au nom aléatoire. Le nouveau
  conteneur a reçu un volume **vide** ; l'ancien reste orphelin.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f pg && docker volume prune -f
```

### Étape 2 — La solution : un volume nommé

Un **volume nommé** est créé et géré par Docker, indépendamment de tout conteneur. En le montant sur le dossier de
données de PostgreSQL, chaque nouveau conteneur retrouve les mêmes fichiers.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker volume create pgdata
docker run -d --name pg -e POSTGRES_PASSWORD=secret -v pgdata:/var/lib/postgresql/data postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "CREATE TABLE stagiaires (nom TEXT);"
docker exec pg psql -U postgres -c "INSERT INTO stagiaires VALUES ('Amine'), ('Sarra');"
docker rm -f pg                                            # « mise à jour »
docker run -d --name pg -e POSTGRES_PASSWORD=secret -v pgdata:/var/lib/postgresql/data postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
docker volume inspect pgdata --format '{{.Mountpoint}}'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
  nom
-------
 Amine
 Sarra
(2 rows)
/var/lib/docker/volumes/pgdata/_data
```

🔍 **Lecture du résultat**

- ✅ Les données ont survécu à la suppression du conteneur.
- ℹ️ Physiquement, elles sont dans `/var/lib/docker/volumes/pgdata/_data` sur la VM.

> [!CAUTION]
> `docker rm -f pg` ne touche pas au volume ; `docker volume rm pgdata` **efface** définitivement les données.

### Étape 3 — Bind mount : travailler en direct sur des fichiers

Un **bind mount** monte un dossier **choisi** de l'hôte dans le conteneur. Les deux voient les mêmes fichiers en temps
réel : idéal pour un développeur qui modifie son site sans reconstruire d'image. L'option `:ro` monte en lecture
seule pour protéger les fichiers de l'hôte.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab04/www
echo "<h1>Version de travail</h1>" > ~/labs/lab04/www/index.html
docker run -d --name dev -p 8080:80 -v ~/labs/lab04/www:/usr/share/nginx/html nginx:1.27-alpine
curl -s http://localhost:8080
echo "<h1>Modifié depuis la VM</h1>" > ~/labs/lab04/www/index.html
curl -s http://localhost:8080
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
<h1>Version de travail</h1>
<h1>Modifié depuis la VM</h1>
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On remonte le dossier avec `:ro`. Le conteneur pourra-t-il encore modifier `index.html` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f dev
docker run -d --name dev -p 8080:80 -v ~/labs/lab04/www:/usr/share/nginx/html:ro nginx:1.27-alpine
docker exec dev sh -c "echo pirate > /usr/share/nginx/html/index.html"
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : écriture refusée (voulu)}}$

```text
sh: can't create /usr/share/nginx/html/index.html: Read-only file system
```

> [!WARNING]
> Le chemin d'un bind mount doit être **absolu** (`~` et `$(pwd)` sont développés par le shell). Un nom sans `/`,
> comme `-v www:/…`, crée un **volume nommé** `www` et non un bind mount (voir l'exercice).

### Étape 4 — tmpfs : des données en mémoire

Un **tmpfs** est un système de fichiers en mémoire vive : rien n'est écrit sur disque, et tout disparaît à l'arrêt du
conteneur. On l'utilise pour des fichiers temporaires très sollicités ou des secrets.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name temp --tmpfs /cache:size=32m alpine:3.20 sleep 3600
docker exec temp df -h /cache
docker exec temp sh -c "echo jeton-temporaire > /cache/token && cat /cache/token"
docker restart temp
docker exec temp ls -A /cache
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Filesystem    Size   Used  Available  Use%  Mounted on
tmpfs         32.0M     0      32.0M    0%  /cache
jeton-temporaire
                              ← vide après le redémarrage
```

🔍 **Lecture du résultat**

- ✅ `tmpfs` de 32 Mo ; le fichier existe puis **disparaît** au redémarrage.

### Étape 5 — Partager des données entre conteneurs

Avant les volumes nommés (2015), on créait un **Data-Only Container** : un conteneur qui ne tourne pas, juste pour
« porter » un volume, que d'autres conteneurs réutilisaient avec `--volumes-from`. Aujourd'hui, on monte simplement le
**même volume nommé** dans plusieurs conteneurs.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Ancien pattern : Data-Only Container
docker create -v /partage --name data-store alpine:3.20
docker run --rm --volumes-from data-store alpine:3.20 sh -c "echo 'écrit par A' > /partage/message.txt"
docker run --rm --volumes-from data-store alpine:3.20 cat /partage/message.txt
# Alternative moderne : un volume nommé partagé
docker run -d --name ecrivain -v journal:/data alpine:3.20 sh -c 'while true; do date >> /data/log.txt; sleep 2; done'
docker run -d --name lecteur -v journal:/data:ro alpine:3.20 tail -f /data/log.txt
sleep 6 && docker logs lecteur
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
écrit par A
Fri Dec  4 10:31:02 UTC 2026
Fri Dec  4 10:31:04 UTC 2026
Fri Dec  4 10:31:06 UTC 2026
```

🔍 **Lecture du résultat**

- ✅ Le lecteur affiche ce qu'écrit l'écrivain : les deux conteneurs partagent le volume `journal`.

> [!TIP]
> Préférez toujours les volumes nommés : explicites, gérés par `docker volume …`, indépendants de tout conteneur.
> On retrouvera ce partage de volume entre conteneurs dans les **Pods** Kubernetes (LAB 11).

### Étape 6 — Sauvegarder et restaurer un volume

Pour une sauvegarde cohérente, on **arrête** la base, puis un conteneur jetable monte le volume en lecture seule
(`/source:ro`) et un dossier de la VM (`/backup`), et crée une archive. La restauration suit le chemin inverse, vers un
nouveau volume.

> [!IMPORTANT]
> 🔮 **Prédiction** — Pourquoi monter le volume source en `:ro` pendant la sauvegarde ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker stop pg
docker run --rm -v pgdata:/source:ro -v ~/labs/lab04:/backup alpine:3.20 tar czf /backup/pgdata.tar.gz -C /source .
ls -lh ~/labs/lab04/pgdata.tar.gz
docker volume create pgdata-restore
docker run --rm -v pgdata-restore:/cible -v ~/labs/lab04:/backup:ro alpine:3.20 tar xzf /backup/pgdata.tar.gz -C /cible
docker run -d --name pg-restore -e POSTGRES_PASSWORD=secret -v pgdata-restore:/var/lib/postgresql/data postgres:16-alpine
sleep 5
docker exec pg-restore psql -U postgres -c "SELECT * FROM stagiaires;"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
-rw-r--r-- 1 root root 6.1M Dec  4 10:40 /home/…/labs/lab04/pgdata.tar.gz
  nom
-------
 Amine
 Sarra
(2 rows)
```

🔍 **Lecture du résultat**

- ✅ La base restaurée dans un **nouveau** volume contient les données d'origine.

---

## 5. Exercice

### 5.1 Mission de diagnostic

| Incident | Commande lancée par un collègue | Symptôme |
|---|---|---|
| I1 | `docker run -d --name pg2 -e POSTGRES_PASSWORD=secret -v pgdata2:/var/lib/postgres/data postgres:16-alpine` | après chaque recréation du conteneur, la base est vide |
| I2 | dans `~/labs/lab04` : `docker run -d --name dev2 -p 8090:80 -v www:/usr/share/nginx/html nginx:1.27-alpine` | le site affiche la page par défaut de nginx et non `www/index.html` |

Pour chaque incident : symptôme, commande décisive (`docker inspect <nom> --format '{{json .Mounts}}'` est votre
meilleur allié), cause, correction et preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Un Redis dont les données survivent à la suppression du conteneur (`redis-server --appendonly yes`, données dans `/data`) |
| E2 | nginx répondant « config montée » sur le port 8081 grâce à **un seul fichier** de configuration monté en lecture seule |
| E3 | La liste des volumes qui ne sont utilisés par **aucun** conteneur |

**Questions**

1. Que deviennent les données si vous tapez `docker rm -f pg` ? Et `docker volume rm pgdata` ?
2. Dans quel cas choisir un bind mount plutôt qu'un volume nommé ?
3. Pourquoi faut-il arrêter la base avant de sauvegarder son volume ?
4. Qu'est-ce qu'un volume anonyme, et pourquoi pose-t-il problème ?

---

## 6. Nettoyage

> [!CAUTION]
> Les commandes suivantes suppriment définitivement les volumes du lab.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f pg pg2 pg-restore dev dev2 temp ecrivain lecteur data-store redis conf 2>/dev/null
docker volume rm pgdata pgdata2 pgdata-restore journal www redisdata 2>/dev/null
docker volume prune -f
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Couche du conteneur | supprimée avec lui : jamais de données importantes dedans |
| Volume nommé `-v nom:/chemin` | géré par Docker, la solution de **production** |
| Bind mount `-v /chemin/hôte:/chemin` | dossier de l'hôte, idéal en **développement** ; `:ro` pour protéger |
| tmpfs `--tmpfs /chemin` | en mémoire, effacé à l'arrêt |
| Sauvegarde | conteneur jetable : volume en `:ro` + dossier hôte + `tar` |
