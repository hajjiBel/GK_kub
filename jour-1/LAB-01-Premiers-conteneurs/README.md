# LAB-01 — Premiers conteneurs avec Docker

> **Jour 1 · ⏱ 45 min · Niveau ★☆☆**

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- vérifier que Docker fonctionne sur votre poste ;
- lancer, lister, arrêter et supprimer un conteneur ;
- distinguer une **image** d'un **conteneur** ;
- entrer dans un conteneur et lire ses logs.

---

## 🧠 Le concept en 2 minutes

### Machine virtuelle ou conteneur ?

Une **machine virtuelle** embarque *un système d'exploitation complet* (noyau + système + application).
Un **conteneur** ne contient *que l'application et ses dépendances* : il **partage le noyau** de la machine hôte.

```mermaid
flowchart TB
    subgraph VM["Virtualisation classique"]
        direction TB
        A1[App A] --> OS1[OS invité complet]
        A2[App B] --> OS2[OS invité complet]
        OS1 --> H[Hyperviseur]
        OS2 --> H
        H --> M1[Matériel]
    end
    subgraph CT["Conteneurs"]
        direction TB
        C1[App A + libs] --> E[Docker Engine]
        C2[App B + libs] --> E
        E --> K[Noyau Linux de l'hôte]
        K --> M2[Matériel]
    end
```

| | Machine virtuelle | Conteneur |
|---|---|---|
| Démarrage | minutes | **secondes, voire moins** |
| Taille | plusieurs Go | quelques dizaines de Mo |
| Isolation | très forte (noyau séparé) | bonne (noyau partagé) |
| Densité | quelques VM par serveur | des dizaines/centaines de conteneurs |

### Image ou conteneur ?

> 🍰 **Analogie** : l'**image** est la *recette* (figée, en lecture seule). Le **conteneur** est le *gâteau*
> fabriqué à partir de la recette. Avec une seule recette, on peut faire autant de gâteaux qu'on veut.

```mermaid
flowchart LR
    R[(Registry<br/>Docker Hub)] -- docker pull --> I[Image<br/>nginx:1.27]
    I -- docker run --> C1[Conteneur 1]
    I -- docker run --> C2[Conteneur 2]
    I -- docker run --> C3[Conteneur 3]
```

---

## 01 · Vérifier l'environnement — ⏱ 5 min

**🖥️ Terminal**

```bash
docker version
docker info | head -20
```

**✅ Résultat attendu** : deux blocs `Client` et `Server`. S'il manque le bloc `Server`, le démon Docker n'est pas démarré.

```text
Client: Docker Engine - Community
 Version:           2x.x.x
...
Server: Docker Engine - Community
 Engine:
  Version:          2x.x.x
```

> [!WARNING]
> Si vous obtenez `permission denied while trying to connect to the Docker daemon socket`,
> votre utilisateur n'est pas encore dans le groupe `docker`. Tapez `newgrp docker` ou reconnectez-vous.

> [!NOTE]
> Docker est en réalité **deux programmes** : le **client** (`docker`, la commande que vous tapez) et le
> **démon** (`dockerd`, le service qui fait le vrai travail). Le client envoie des ordres au démon par une API.

---

## 02 · Le tout premier conteneur — ⏱ 5 min

**🖥️ Terminal**

```bash
docker run hello-world
```

**✅ Résultat attendu**

```text
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
...
Hello from Docker!
This message shows that your installation appears to be working correctly.
```

Lisez le message affiché : il décrit **exactement les 4 étapes** que Docker vient de faire.

```mermaid
sequenceDiagram
    participant Vous as docker (client)
    participant D as dockerd (démon)
    participant H as Docker Hub
    Vous->>D: docker run hello-world
    D->>D: l'image existe-t-elle en local ? Non
    D->>H: téléchargement (pull)
    H-->>D: image hello-world
    D->>D: création + démarrage du conteneur
    D-->>Vous: affichage de la sortie
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Relancez `docker run hello-world`. Pourquoi la ligne `Unable to find image` n'apparaît-elle plus ?

---

## 03 · Un conteneur interactif — ⏱ 8 min

On lance un petit Linux (Alpine) et on **entre dedans** avec un terminal.

**🖥️ Terminal**

```bash
docker run -it --name mon-alpine alpine:3.20 sh
```

- `-i` : interactif (garde l'entrée clavier ouverte)
- `-t` : alloue un terminal
- `--name` : donne un nom lisible au conteneur
- `sh` : la commande à exécuter dans le conteneur

Vous êtes maintenant **dans** le conteneur. Tapez :

```bash
cat /etc/os-release     # quel système ?
hostname                # quel nom de machine ?
ps aux                  # quels processus ?
ls /                    # quels fichiers ?
exit
```

**✅ Résultat attendu** : le système est `Alpine Linux`, le hostname est un identifiant court (ex. `3f2a9c1b7d4e`)
et `ps aux` ne montre **que 2 processus** (`sh` et `ps`).

> [!NOTE]
> Le conteneur croit être seul au monde : il ne voit pas les processus de votre VM.
> C'est l'**isolation**, que l'on dissèque au LAB-02.

Le conteneur est-il encore là ?

```bash
docker ps        # conteneurs en cours d'exécution
docker ps -a     # TOUS les conteneurs, même arrêtés
```

**✅ Résultat attendu** : `mon-alpine` n'apparaît **que** dans `docker ps -a`, avec le statut `Exited (0)`.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi le conteneur s'est-il arrêté quand vous avez tapé `exit` ?
> *(Indice : un conteneur vit aussi longtemps que son processus principal.)*

---

## 04 · Un serveur web en arrière-plan — ⏱ 10 min

**🖥️ Terminal**

```bash
docker run -d --name web -p 8080:80 nginx:1.27-alpine
```

- `-d` : *detached*, le conteneur tourne en arrière-plan
- `-p 8080:80` : le port **8080 de la VM** est redirigé vers le port **80 du conteneur**

```mermaid
flowchart LR
    B([curl / navigateur]) -->|localhost:8080| VM[VM Ubuntu<br/>port 8080]
    VM -->|redirigé vers :80| N[conteneur web<br/>nginx :80]
```

**🖥️ Terminal**

```bash
docker ps
curl http://localhost:8080
```

**✅ Résultat attendu**

```text
CONTAINER ID   IMAGE               COMMAND                  STATUS         PORTS                  NAMES
a1b2c3d4e5f6   nginx:1.27-alpine   "/docker-entrypoint.…"   Up 5 seconds   0.0.0.0:8080->80/tcp   web
...
<h1>Welcome to nginx!</h1>
```

Lisez les journaux (logs) du conteneur, puis suivez-les en direct :

```bash
docker logs web
docker logs -f web        # Ctrl+C pour arrêter de suivre
```

Dans un **deuxième terminal**, faites quelques `curl http://localhost:8080` : les lignes d'accès s'affichent en direct dans le premier.

> [!TIP]
> Vous n'êtes pas obligé de taper l'identifiant complet : `docker logs a1b` suffit si ces 3 caractères sont uniques.

---

## 05 · Entrer dans un conteneur qui tourne — ⏱ 7 min

`docker exec` lance une **commande supplémentaire** dans un conteneur déjà démarré.

**🖥️ Terminal**

```bash
docker exec -it web sh
```

Dans le conteneur, modifiez la page d'accueil :

```bash
echo "<h1>Bonjour depuis mon conteneur !</h1>" > /usr/share/nginx/html/index.html
exit
```

```bash
curl http://localhost:8080
```

**✅ Résultat attendu** : `<h1>Bonjour depuis mon conteneur !</h1>`

Maintenant, supprimez et recréez le conteneur :

```bash
docker rm -f web
docker run -d --name web -p 8080:80 nginx:1.27-alpine
curl http://localhost:8080
```

**✅ Résultat attendu** : la page d'origine « Welcome to nginx! » est revenue.

> [!WARNING]
> **Tout ce qui est écrit dans un conteneur disparaît quand on le supprime.** Un conteneur est
> *jetable* (« éphémère »). Pour conserver des données, on utilise des **volumes** (LAB-04).

---

## 06 · Cycle de vie et inspection — ⏱ 5 min

```mermaid
stateDiagram-v2
    [*] --> Created: docker create
    Created --> Running: docker start
    Running --> Paused: docker pause
    Paused --> Running: docker unpause
    Running --> Exited: docker stop
    Exited --> Running: docker start
    Exited --> [*]: docker rm
```

**🖥️ Terminal**

```bash
docker stop web          # arrêt propre (signal SIGTERM, puis SIGKILL après 10 s)
docker ps -a --filter name=web
docker start web
docker inspect web --format '{{.State.Status}} — IP : {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}'
docker stats --no-stream web     # CPU / mémoire consommés
```

**✅ Résultat attendu** : `running — IP : 172.17.0.x` puis une ligne de statistiques avec quelques Mo de mémoire.

> [!IMPORTANT]
> **🏁 Checkpoint** — Quelle est la différence entre `docker stop` puis `docker start`, et `docker rm` puis `docker run` ?

---

## 07 · Ménage — ⏱ 5 min

```bash
docker images                      # les images téléchargées
docker rm -f web mon-alpine        # supprimer des conteneurs
docker container prune -f          # supprimer tous les conteneurs arrêtés
docker image rm hello-world        # supprimer une image
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Lancez un conteneur `httpd:2.4-alpine` (serveur Apache) accessible sur le port **8081**,
nommé `apache`. Vérifiez avec `curl`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Lancez **trois** conteneurs nginx sur les ports 9001, 9002 et 9003 en une seule boucle shell,
puis supprimez-les tous en une commande.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Exécutez `date` dans un conteneur Alpine **qui se supprime tout seul** à la fin.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Une **image** est un modèle en lecture seule ; un **conteneur** est une instance qui s'exécute.
- `docker run` = `pull` (si besoin) + `create` + `start`.
- `-d` arrière-plan · `-it` interactif · `-p hôte:conteneur` publication de port · `--name` nom · `--rm` auto-suppression.
- Un conteneur vit tant que son **processus principal** vit.
- Les données écrites dans un conteneur sont **perdues** à sa suppression.

| Commande | Rôle |
|---|---|
| `docker run` | créer et démarrer un conteneur |
| `docker ps [-a]` | lister les conteneurs |
| `docker logs [-f]` | lire les journaux |
| `docker exec -it … sh` | ouvrir un shell dans un conteneur actif |
| `docker stop / start / rm` | arrêter / redémarrer / supprimer |
| `docker images` | lister les images |
