# LAB-04 — Gérer les données : volumes, bind mounts et tmpfs

> **Jour 1 · ⏱ 50 min · Niveau ★★☆**

## 🎯 Objectifs

- Constater la **perte de données** d'un conteneur sans stockage persistant.
- Utiliser les trois types de stockage : **volume nommé**, **bind mount**, **tmpfs**.
- Partager des données entre conteneurs (pattern *Data-Only Container* et alternative moderne).
- Sauvegarder et restaurer un volume.

---

## 🧠 Le concept en 2 minutes

Au LAB-01, on a vu que **tout ce qui est écrit dans un conteneur disparaît avec lui**.
Pour une base de données, c'est inacceptable. La solution : écrire **en dehors** de la couche du conteneur.

```mermaid
flowchart TB
    subgraph C["📦 Conteneur"]
        P1["/var/lib/postgresql/data"]
        P2["/usr/share/nginx/html"]
        P3["/cache"]
    end
    subgraph H["🖥️ Machine hôte"]
        V[("Volume Docker<br/>/var/lib/docker/volumes/…<br/>géré par Docker")]
        B["Dossier choisi<br/>~/labs/lab04/www"]
        R["Mémoire RAM"]
    end
    P1 -- volume nommé --> V
    P2 -- bind mount --> B
    P3 -- tmpfs --> R
```

| Type | Où sont les données ? | Survit à `docker rm` ? | Usage typique |
|---|---|---|---|
| **Volume nommé** | zone gérée par Docker | ✅ oui | bases de données, **production** |
| **Bind mount** | un dossier précis de l'hôte | ✅ oui | développement (code modifié en direct), fichiers de config |
| **tmpfs** | en mémoire vive | ❌ non (ni à l'arrêt) | données temporaires ou sensibles |

> 🔌 **Analogie** : le conteneur est un ordinateur portable **prêté** qu'on rend chaque soir (et qui est effacé).
> Le **volume** est une **clé USB** à votre nom gardée au coffre ; le **bind mount** est un **dossier partagé** de votre bureau ;
> le **tmpfs** est un **tableau blanc** effacé à la fin de la réunion.

---

## 01 · Le problème : une base de données sans volume — ⏱ 8 min

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab04 && cd ~/labs/lab04
docker run -d --name pg -e POSTGRES_PASSWORD=secret postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "CREATE TABLE stagiaires (nom TEXT);"
docker exec pg psql -U postgres -c "INSERT INTO stagiaires VALUES ('Amine'), ('Sarra');"
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
```

**✅ Résultat attendu**

```text
  nom
-------
 Amine
 Sarra
(2 rows)
```

> [!TIP]
> Si vous obtenez `the database system is starting up` ou `could not connect`, PostgreSQL n'a pas fini de démarrer :
> attendez quelques secondes et relancez la commande. C'est valable pour tout le lab.

Simulez maintenant une mise à jour : on supprime le conteneur et on en recrée un.

```bash
docker rm -f pg
docker run -d --name pg -e POSTGRES_PASSWORD=secret postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
```

**✅ Résultat attendu** : `ERROR:  relation "stagiaires" does not exist` 😱 — les données sont perdues.

```bash
docker rm -f pg
```

> [!NOTE]
> En réalité, l'image `postgres` déclare un volume *anonyme* : Docker en a créé un avec un nom aléatoire,
> mais le nouveau conteneur en a reçu un **autre**, vide. Voyez-les avec `docker volume ls` : ce sont des « orphelins ».
> Nettoyez-les : `docker volume prune -f`.

---

## 02 · La solution : un volume nommé — ⏱ 10 min

**🖥️ Terminal**

```bash
docker volume create pgdata
docker run -d --name pg -e POSTGRES_PASSWORD=secret \
  -v pgdata:/var/lib/postgresql/data \
  postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "CREATE TABLE stagiaires (nom TEXT);"
docker exec pg psql -U postgres -c "INSERT INTO stagiaires VALUES ('Amine'), ('Sarra');"
```

Même scénario de « mise à jour » :

```bash
docker rm -f pg
docker run -d --name pg -e POSTGRES_PASSWORD=secret \
  -v pgdata:/var/lib/postgresql/data \
  postgres:16-alpine
sleep 5
docker exec pg psql -U postgres -c "SELECT * FROM stagiaires;"
```

**✅ Résultat attendu** : `Amine` et `Sarra` sont toujours là 🎉

Où sont stockées ces données physiquement ?

```bash
docker volume ls
docker volume inspect pgdata --format '{{.Mountpoint}}'
sudo ls $(docker volume inspect pgdata --format '{{.Mountpoint}}') | head
```

**✅ Résultat attendu** : `/var/lib/docker/volumes/pgdata/_data` contenant `base`, `global`, `pg_wal`, `PG_VERSION`…

> [!TIP]
> `-v pgdata:/chemin` crée le volume automatiquement s'il n'existe pas. La syntaxe longue, plus lisible, est :
> `--mount type=volume,source=pgdata,target=/var/lib/postgresql/data`

> [!IMPORTANT]
> **🏁 Checkpoint** — Que se passe-t-il pour les données si vous tapez `docker rm -f pg` ? Et `docker volume rm pgdata` ?

---

## 03 · Bind mount : travailler en direct sur des fichiers — ⏱ 10 min

Cas d'usage : un développeur modifie son site et veut voir le résultat **sans reconstruire l'image**.

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab04/www
echo "<h1>Version de travail</h1>" > ~/labs/lab04/www/index.html

docker run -d --name dev -p 8080:80 \
  -v ~/labs/lab04/www:/usr/share/nginx/html \
  nginx:1.27-alpine
curl -s http://localhost:8080
```

**✅ Résultat attendu** : `<h1>Version de travail</h1>`

Modifiez le fichier **sur la VM** (pas dans le conteneur) :

```bash
echo "<h1>Modifié en direct depuis la VM ✏️</h1>" > ~/labs/lab04/www/index.html
curl -s http://localhost:8080
```

**✅ Résultat attendu** : la nouvelle page s'affiche immédiatement.

Le montage fonctionne dans les deux sens. Pour **protéger** les fichiers de l'hôte, montez-les en **lecture seule** (`:ro`) :

```bash
docker rm -f dev
docker run -d --name dev -p 8080:80 \
  -v ~/labs/lab04/www:/usr/share/nginx/html:ro \
  nginx:1.27-alpine
docker exec dev sh -c "echo pirate > /usr/share/nginx/html/index.html"
```

**✅ Résultat attendu** : `sh: can't create /usr/share/nginx/html/index.html: Read-only file system`

> [!WARNING]
> Le chemin d'un bind mount doit être **absolu** (`~/` est développé par le shell, `./` aussi avec `$(pwd)`).
> Si le dossier n'existe pas, Docker le crée… vide, et appartenant à root.

---

## 04 · tmpfs : des données en mémoire — ⏱ 5 min

**🖥️ Terminal**

```bash
docker run -d --name temp --tmpfs /cache:size=32m alpine:3.20 sleep 3600
docker exec temp df -h /cache
docker exec temp sh -c "echo 'jeton-temporaire' > /cache/token && cat /cache/token"
docker restart temp
docker exec temp ls /cache
```

**✅ Résultat attendu** : `df` montre un système `tmpfs` de 32 Mo ; après le redémarrage, `/cache` est **vide**.

> [!NOTE]
> Le tmpfs n'écrit jamais sur disque : c'est idéal pour des fichiers temporaires très sollicités ou des secrets
> qu'on ne veut pas voir traîner sur le disque.

---

## 05 · Partager des données entre conteneurs — ⏱ 8 min

### L'ancien pattern : le *Data-Only Container*

Avant l'arrivée des volumes nommés (2015), on créait un conteneur **qui ne tourne pas**, juste pour « porter » un volume,
et les autres conteneurs y accédaient avec `--volumes-from`.

```bash
docker create -v /partage --name data-store alpine:3.20
docker run --rm --volumes-from data-store alpine:3.20 sh -c "echo 'écrit par A' > /partage/message.txt"
docker run --rm --volumes-from data-store alpine:3.20 cat /partage/message.txt
```

**✅ Résultat attendu** : `écrit par A`

### L'alternative moderne : un volume nommé partagé

```mermaid
flowchart LR
    W[écrivain<br/>ajoute une ligne / 2 s] -->|/data| V[(volume<br/>journal)]
    L[lecteur<br/>tail -f] -->|/data :ro| V
```

```bash
docker run -d --name ecrivain -v journal:/data alpine:3.20 \
  sh -c 'while true; do date >> /data/log.txt; sleep 2; done'
docker run -d --name lecteur -v journal:/data:ro alpine:3.20 tail -f /data/log.txt
sleep 6
docker logs lecteur
```

**✅ Résultat attendu** : le lecteur affiche les dates écrites par l'écrivain.

> [!TIP]
> Préférez toujours les **volumes nommés** : ils sont explicites, se gèrent avec `docker volume …`
> et ne dépendent pas de l'existence d'un autre conteneur. On retrouvera ce principe dans les **Pods** Kubernetes.

---

## 06 · Sauvegarder et restaurer un volume — ⏱ 7 min

On utilise un conteneur jetable qui monte **le volume** et **un dossier de la VM**, puis fait une archive.

```mermaid
flowchart LR
    V[(volume pgdata)] -->|/source :ro| T[conteneur alpine<br/>tar czf]
    T -->|/backup| D[~/labs/lab04<br/>pgdata.tar.gz]
```

**🖥️ Terminal**

```bash
docker stop pg            # on arrête la base pour une sauvegarde cohérente
docker run --rm \
  -v pgdata:/source:ro \
  -v ~/labs/lab04:/backup \
  alpine:3.20 tar czf /backup/pgdata.tar.gz -C /source .
ls -lh ~/labs/lab04/pgdata.tar.gz
```

Restauration dans un **nouveau** volume :

```bash
docker volume create pgdata-restore
docker run --rm \
  -v pgdata-restore:/cible \
  -v ~/labs/lab04:/backup:ro \
  alpine:3.20 tar xzf /backup/pgdata.tar.gz -C /cible

docker run -d --name pg-restore -e POSTGRES_PASSWORD=secret \
  -v pgdata-restore:/var/lib/postgresql/data postgres:16-alpine
sleep 5
docker exec pg-restore psql -U postgres -c "SELECT * FROM stagiaires;"
```

**✅ Résultat attendu** : `Amine` et `Sarra` dans la base restaurée.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi monter le volume source en `:ro` pendant la sauvegarde ?

---

## 🧹 Nettoyage

```bash
docker rm -f pg pg-restore dev temp ecrivain lecteur data-store
docker volume rm pgdata pgdata-restore journal
docker volume prune -f
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Lancez un conteneur **Redis** dont les données survivent à la suppression du conteneur.
*(Indice : Redis écrit dans `/data` ; la commande `redis-server --appendonly yes` active la persistance.)*

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Montez **un seul fichier** de configuration nginx en lecture seule pour changer le port d'écoute en 8081.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Listez uniquement les volumes **non utilisés** par un conteneur.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Sans stockage externe, les données d'un conteneur **meurent avec lui**.
- **Volume nommé** (`-v nom:/chemin`) : géré par Docker, la solution de **production**.
- **Bind mount** (`-v /chemin/hote:/chemin`) : un dossier de l'hôte, idéal en **développement** ; `:ro` pour protéger.
- **tmpfs** (`--tmpfs /chemin`) : en RAM, effacé à l'arrêt.
- Sauvegarde = un conteneur jetable qui archive le volume dans un dossier de l'hôte.
