<h1 align="center">LAB 01 — Premiers conteneurs avec Docker</h1>

<p align="center"><em>Lancer, observer, entrer dans un conteneur et l'arrêter : les gestes de base avant de conteneuriser TaskFlow.</em></p>

<p align="center"><b>Jour 1</b> · ⏱ 45 min · Niveau ★☆☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer la différence entre une **machine virtuelle** et un **conteneur** ;
- distinguer une **image** d'un **conteneur** ;
- lancer, lister, arrêter et supprimer un conteneur ;
- entrer dans un conteneur et lire ses journaux (logs).

---

## 1. Mise en situation

Vous rejoignez l'équipe DevOps qui développe **TaskFlow**, une application de gestion de tâches. Aujourd'hui, elle
tourne sur des machines virtuelles longues à préparer. L'équipe veut passer aux **conteneurs**. Avant de
conteneuriser TaskFlow (LAB 03), vous devez maîtriser les gestes de base sur des images toutes prêtes.

| Besoin de l'équipe | Ce que vous allez pratiquer |
|---|---|
| Vérifier qu'un poste est prêt | `docker version`, `docker info` |
| Démarrer un service en quelques secondes | `docker run -d -p` |
| Comprendre ce qui tourne | `docker ps`, `docker logs`, `docker inspect` |
| Intervenir dans un conteneur | `docker exec` |

> [!TIP]
> 🔮 Avant certaines manipulations, un encadré **Prédiction** vous pose une question. Écrivez votre réponse
> **avant** de lancer les commandes, puis comparez : une prédiction fausse est le meilleur moment pour apprendre.

### Environnement du lab

Toutes les commandes s'exécutent dans votre VM Ubuntu, où Docker est installé (`setup/01-install-docker.sh`).
Les sorties « Résultat attendu » sont représentatives : identifiants, dates et versions varient.

---

## 2. Notions théoriques

### 2.1 Machine virtuelle ou conteneur ?

Une **machine virtuelle** embarque un système d'exploitation complet (noyau compris) au-dessus d'un hyperviseur.
Un **conteneur** ne contient que l'application et ses bibliothèques : il **partage le noyau** de la machine hôte.

![Virtualisation classique et conteneurs](img/lab01-vm-conteneur.svg)

| Critère | Machine virtuelle | Conteneur |
|---|---|---|
| Démarrage | minutes | une seconde, souvent moins |
| Taille | plusieurs Go | quelques dizaines de Mo |
| Isolation | très forte : noyau séparé | bonne : noyau partagé |
| Densité | quelques VM par serveur | des dizaines de conteneurs |

### 2.2 Image ou conteneur ?

Une **image** est un modèle figé, en lecture seule : la *recette*. Un **conteneur** est une instance de cette image
qui s'exécute : le *plat*. Avec une seule image, on lance autant de conteneurs que l'on veut. Les images sont
stockées dans un **registry** (Docker Hub par défaut), d'où on les télécharge (`pull`).

![Une image, plusieurs conteneurs](img/lab01-image-conteneur.svg)

### 2.3 Les composants de Docker

| Composant | Rôle |
|---|---|
| `docker` (client) | la commande que vous tapez ; elle envoie des ordres à une API |
| `dockerd` (démon) | le service qui crée et surveille réellement les conteneurs |
| Registry | l'entrepôt d'images (Docker Hub, GitLab, Harbor…) |

### 2.4 Le cycle de vie d'un conteneur

Un conteneur vit **aussi longtemps que son processus principal**. Quand ce processus se termine, le conteneur passe
à l'état `Exited`, mais il existe toujours jusqu'à ce qu'on le supprime.

![Cycle de vie d'un conteneur](img/lab01-cycle-vie.svg)

---

## 3. Énoncé

1. Vérifiez que le client et le démon Docker fonctionnent.
2. Lancez un premier conteneur et identifiez les étapes réalisées par Docker.
3. Entrez dans un conteneur interactif et observez son isolation.
4. Démarrez un serveur web en arrière-plan, accessible depuis la VM, et lisez ses journaux.
5. Modifiez un fichier dans un conteneur, recréez-le et constatez la perte de la modification.
6. Parcourez le cycle de vie d'un conteneur et inspectez-le.

---

## 4. Réalisation pas à pas

### Étape 1 — Vérifier l'installation

Docker est composé de deux programmes : le **client** `docker`, que vous utilisez, et le **démon** `dockerd`, qui fait
le vrai travail. `docker version` interroge les deux : si le démon ne répond pas, aucune commande ne fonctionnera.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker version
docker info | head -15
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Client: Docker Engine - Community
 Version:           2x.x.x
...
Server: Docker Engine - Community
 Engine:
  Version:          2x.x.x
```

🔍 **Lecture du résultat**

- ✅ Deux blocs `Client` et `Server` : le client parle bien au démon.
- ❌ Bloc `Server` absent : le démon n'est pas démarré (`sudo systemctl start docker`).

> [!WARNING]
> `permission denied while trying to connect to the Docker daemon socket` : votre utilisateur n'est pas encore dans
> le groupe `docker`. Tapez `newgrp docker` ou reconnectez-vous.

### Étape 2 — Le tout premier conteneur

`docker run` est la commande centrale : si l'image n'est pas présente sur la machine, Docker la **télécharge**
(`pull`), puis **crée** le conteneur et le **démarre**. L'image `hello-world` affiche un message qui décrit exactement
ces étapes, puis se termine.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run hello-world
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Unable to find image 'hello-world:latest' locally
latest: Pulling from library/hello-world
...
Hello from Docker!
This message shows that your installation appears to be working correctly.
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Vous relancez exactement la même commande. La ligne `Unable to find image` va-t-elle
> réapparaître ? Pourquoi ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run hello-world
docker images hello-world
```

🔍 **Lecture du résultat**

- ✅ Le message s'affiche directement, sans téléchargement : l'image est maintenant **en cache local**.
- ℹ️ `docker images` montre l'image (quelques Ko) : c'est elle qui sert de modèle à chaque nouveau conteneur.

### Étape 3 — Un conteneur interactif

Avec `-i` (garder l'entrée clavier) et `-t` (allouer un terminal), on obtient un shell **dans** le conteneur.
On y observe l'**isolation** : le conteneur a son propre système de fichiers, son propre nom d'hôte et ne voit que
ses propres processus. `--name` lui donne un nom lisible au lieu d'un nom aléatoire.

> [!IMPORTANT]
> 🔮 **Prédiction** — Dans le conteneur, combien de processus `ps aux` va-t-il afficher : quelques-uns, ou tous ceux
> de la VM ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -it --name mon-alpine alpine:3.20 sh
# --- vous êtes maintenant DANS le conteneur ---
cat /etc/os-release | head -2      # quel système ?
hostname                           # quel nom de machine ?
ps aux                             # quels processus ?
exit
# --- retour dans la VM ---
docker ps                          # conteneurs en cours d'exécution
docker ps -a                       # tous les conteneurs, même arrêtés
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME="Alpine Linux"
ID=alpine
3f2a9c1b7d4e
PID   USER     TIME  COMMAND
    1 root      0:00 sh
    7 root      0:00 ps aux
CONTAINER ID   IMAGE         COMMAND   CREATED         STATUS                     NAMES
3f2a9c1b7d4e   alpine:3.20   "sh"      2 minutes ago   Exited (0) 5 seconds ago   mon-alpine
```

🔍 **Lecture du résultat**

- ✅ Seulement **2 processus**, et `sh` porte le numéro 1 : le conteneur ne voit pas ceux de la VM (LAB 02).
- ⚠️ Après `exit`, le conteneur est `Exited (0)` : son processus principal (`sh`) s'est terminé, donc le conteneur
  s'est arrêté. Il n'apparaît plus dans `docker ps`, mais existe encore dans `docker ps -a`.

### Étape 4 — Un serveur web en arrière-plan

Un service doit tourner **en arrière-plan** : c'est l'option `-d` (*detached*). Pour le joindre depuis la VM, on
**publie un port** avec `-p HÔTE:CONTENEUR` : ici le port 8080 de la VM est redirigé vers le port 80 du conteneur.
Le conteneur écrit ses journaux sur sa sortie standard, que Docker conserve : `docker logs` les affiche.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name web -p 8080:80 nginx:1.27-alpine
docker ps
curl -s http://localhost:8080 | grep title
docker logs web
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
a1b2c3d4e5f6...   (identifiant complet du conteneur)
CONTAINER ID   IMAGE               STATUS         PORTS                  NAMES
a1b2c3d4e5f6   nginx:1.27-alpine   Up 3 seconds   0.0.0.0:8080->80/tcp   web
<title>Welcome to nginx!</title>
... "GET / HTTP/1.1" 200 615 "-" "curl/8.5.0" "-"
```

🔍 **Lecture du résultat**

- ✅ `Up 3 seconds` et `0.0.0.0:8080->80/tcp` : le serveur tourne et le port est publié.
- ✅ La dernière ligne de `docker logs` est **votre** requête `curl`.

> [!TIP]
> `docker logs -f web` suit les journaux en direct (`Ctrl+C` pour arrêter). Lancez quelques `curl` depuis un
> second terminal pour voir les lignes arriver. Un identifiant partiel suffit : `docker logs a1b`.

### Étape 5 — Entrer dans un conteneur qui tourne

`docker exec` lance une **commande supplémentaire** dans un conteneur déjà démarré, sans l'arrêter. C'est l'outil
de dépannage n°1. Mais attention : tout ce qui est écrit dans un conteneur vit dans **sa** couche d'écriture, qui
disparaît avec lui.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker exec web sh -c 'echo "<h1>Bonjour depuis mon conteneur</h1>" > /usr/share/nginx/html/index.html'
curl -s http://localhost:8080
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
<h1>Bonjour depuis mon conteneur</h1>
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On supprime le conteneur `web` et on en relance un identique. Quelle page s'affichera ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f web
docker run -d --name web -p 8080:80 nginx:1.27-alpine
curl -s http://localhost:8080 | grep title
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
<title>Welcome to nginx!</title>
```

🔍 **Lecture du résultat**

- ❌ La page modifiée a disparu : le nouveau conteneur repart de l'**image**, qui n'a jamais été modifiée.

> [!CAUTION]
> Un conteneur est **jetable**. Ne stockez jamais de données importantes dans un conteneur : on utilisera des
> **volumes** (LAB 04).

### Étape 6 — Cycle de vie et inspection

`docker stop` envoie un signal d'arrêt propre (SIGTERM, puis SIGKILL après 10 s) : le conteneur passe à `Exited`
mais **conserve** sa couche d'écriture. `docker start` le relance tel quel. `docker inspect` affiche toute sa
configuration au format JSON ; `--format` permet d'en extraire un champ. `docker stats` mesure sa consommation.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker stop web
docker ps -a --filter name=web
docker start web
docker inspect web --format '{{.State.Status}} — IP : {{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}'
docker stats --no-stream web
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
web
CONTAINER ID   IMAGE               STATUS                     NAMES
a1b2c3d4e5f6   nginx:1.27-alpine   Exited (0) 1 second ago    web
web
running — IP : 172.17.0.2
CONTAINER ID   NAME   CPU %     MEM USAGE / LIMIT    MEM %
a1b2c3d4e5f6   web    0.00%     7.3MiB / 7.7GiB      0.09%
```

🔍 **Lecture du résultat**

- ✅ `stop` puis `start` : même conteneur, même identifiant.
- ℹ️ Le conteneur a une IP privée `172.17.0.x`, sur le réseau Docker par défaut (LAB 05).
- ℹ️ nginx consomme quelques Mo de mémoire : un conteneur est léger.

---

## 5. Exercice

### 5.1 Mission de diagnostic

Deux collègues vous appellent. Reproduisez chaque situation, trouvez la cause et corrigez.

| Incident | Commande lancée par le collègue | Symptôme |
|---|---|---|
| I1 | `docker run -d --name web2 -p 8080:80 nginx:1.27-alpine` | une erreur s'affiche, le site ne répond pas sur 8080 |
| I2 | `docker run -d --name tache alpine:3.20` | « le conteneur ne reste jamais démarré » |

Pour chaque incident, notez : le **symptôme** exact, la **commande** qui vous a donné la cause, la **cause**, la
**correction** et la **preuve** que c'est réparé.

> [!TIP]
> Commandes utiles : `docker ps -a`, `docker logs <nom>`, `docker inspect <nom> --format '{{.State.ExitCode}}'`.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Un conteneur `apache` (image `httpd:2.4-alpine`) accessible sur le port **8081** de la VM |
| E2 | Trois conteneurs nginx sur les ports 9001, 9002 et 9003, créés par **une seule boucle** shell |
| E3 | Afficher la date avec un conteneur Alpine qui **se supprime tout seul** à la fin |
| E4 | Supprimer en une commande tous les conteneurs **arrêtés** |

**Questions**

1. Quelle est la différence entre `docker stop` puis `docker start`, et `docker rm` puis `docker run` ?
2. Pourquoi un conteneur s'arrête-t-il quand on tape `exit` dans son shell ?
3. Que fait exactement `docker run` lorsque l'image n'est pas présente localement ?
4. Pourquoi un conteneur démarre-t-il beaucoup plus vite qu'une machine virtuelle ?

---

## 6. Nettoyage

> [!CAUTION]
> Ces commandes suppriment les conteneurs du lab. Les images restent en cache pour la suite.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f web web2 mon-alpine tache apache 2>/dev/null
docker container prune -f            # supprime tous les conteneurs arrêtés
docker ps -a
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Image | modèle en lecture seule, téléchargé depuis un registry |
| Conteneur | instance d'une image ; vit tant que son processus principal vit |
| Données | tout ce qui est écrit dans un conteneur disparaît avec lui |

| Commande | Rôle |
|---|---|
| `docker run [-d] [-it] [-p H:C] [--name n] [--rm] image` | créer et démarrer un conteneur |
| `docker ps [-a]` | lister les conteneurs (actifs / tous) |
| `docker logs [-f] n` | lire les journaux |
| `docker exec -it n sh` | ouvrir un shell dans un conteneur actif |
| `docker stop / start / rm [-f] n` | arrêter / redémarrer / supprimer |
| `docker inspect n` · `docker stats n` | configuration détaillée · consommation |
