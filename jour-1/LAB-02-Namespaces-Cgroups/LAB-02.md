<h1 align="center">LAB 02 — Sous le capot : namespaces et cgroups</h1>

<p align="center"><em>Un conteneur n'est pas une petite machine virtuelle : c'est un processus Linux à qui le noyau cache le reste du système et rationne les ressources.</em></p>

<p align="center"><b>Jour 1</b> · ⏱ 55 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- montrer qu'un conteneur est un **processus** de la machine hôte ;
- expliquer le rôle des **namespaces** (ce que le conteneur voit) et des **cgroups** (ce qu'il consomme) ;
- recréer un mini-conteneur avec `chroot` et `unshare` ;
- limiter la CPU et la mémoire d'un conteneur, et reconnaître un arrêt **OOMKilled** (code 137).

---

## 1. Mise en situation

Lors d'une réunion, le responsable sécurité de TaskFlow s'inquiète : « Si les conteneurs partagent le noyau, qu'est-ce
qui empêche l'un d'eux de voir ou d'épuiser les autres ? ». Vous devez lui **démontrer** comment Linux isole un
conteneur, quelles ressources on peut limiter, et quelles précautions de sécurité restent nécessaires.

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker. Certaines commandes demandent `sudo` car elles touchent au noyau. Travaillez dans
`~/labs/lab02`.

---

## 2. Notions théoriques

### 2.1 Les trois ingrédients d'un conteneur

Le noyau Linux applique trois mécanismes à un processus ordinaire ; leur combinaison est ce que l'on appelle un
conteneur.

![Les ingrédients d'un conteneur](img/lab02-conteneur.svg)

| Mécanisme | Question à laquelle il répond | Exemple |
|---|---|---|
| **Namespaces** | Que peut **voir** le processus ? | son propre PID 1, sa propre IP |
| **Cgroups** | Combien peut-il **consommer** ? | 0,5 CPU, 64 Mo de RAM |
| **Système de fichiers** | Quel est son `/` ? | celui de l'image (LAB 03) |

### 2.2 Les namespaces

Chaque namespace isole une catégorie de ressources. Un même processus porte donc **deux** numéros : celui que voit
la VM et celui que voit le conteneur.

| Namespace | Ce qu'il isole |
|---|---|
| `pid` | la numérotation des processus |
| `net` | interfaces, adresses IP, ports, routes |
| `mnt` | les points de montage (le système de fichiers) |
| `uts` | le nom d'hôte |
| `ipc` | la mémoire partagée entre processus |
| `user` | les identifiants d'utilisateurs (root du conteneur ≠ root de l'hôte, si activé) |

![Un même processus vu de la VM et du conteneur](img/lab02-deux-vues.svg)

### 2.3 Les cgroups

Les **control groups** comptent et plafonnent les ressources d'un groupe de processus. Docker en crée un par
conteneur : `--cpus` y écrit un quota de temps CPU, `--memory` un plafond de mémoire. Au-delà du plafond mémoire,
le noyau tue le processus : c'est l'**OOM Killer** (*Out Of Memory*), et le code de sortie vaut **137** (128 + 9, le
signal SIGKILL).

### 2.4 D'où viennent les conteneurs ?

Docker n'a pas inventé l'isolation : il l'a rendue simple, avec des **images** portables et un **registry**.

![Historique des conteneurs](img/lab02-historique.svg)

| | Conteneur LXC | Conteneur Docker |
|---|---|---|
| Philosophie | « conteneur système » : un mini-Linux complet | « conteneur applicatif » : un processus principal |
| Contenu | `init`, plusieurs services | une application et ses dépendances |
| Distribution | modèles locaux | images en couches, registry |

---

## 3. Énoncé

1. Montrez qu'un processus de conteneur est visible depuis la VM, avec deux numéros différents.
2. Observez les namespaces d'un conteneur et entrez dans son réseau avec `nsenter`.
3. Fabriquez un mini-conteneur sans Docker avec `chroot` puis `unshare`.
4. Limitez la CPU d'un conteneur et retrouvez la limite dans son cgroup.
5. Limitez sa mémoire et provoquez un arrêt `OOMKilled`.
6. Démontrez un risque de sécurité lié au partage du noyau.

---

## 4. Réalisation pas à pas

### Étape 1 — Un conteneur est un processus de l'hôte

Lançons nginx dans un conteneur et cherchons-le **depuis la VM**. Si un conteneur était une machine virtuelle, son
processus serait invisible ; s'il s'agit d'un simple processus isolé, `ps` sur la VM doit le montrer.

> [!IMPORTANT]
> 🔮 **Prédiction** — `ps -ef` exécuté sur la VM affichera-t-il le processus nginx du conteneur ? Avec quel numéro ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab02 && cd ~/labs/lab02
docker run -d --name web nginx:1.27-alpine
docker top web                         # processus vus par Docker
ps -ef | grep "nginx: master"          # processus vus par la VM
docker exec web ps                     # processus vus par le conteneur
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
UID    PID     PPID    CMD
root   12345   12320   nginx: master process nginx -g daemon off;
root     12345   12320  0 10:12 ?  00:00:00 nginx: master process nginx -g daemon off;
PID   USER     TIME  COMMAND
    1 root      0:00 nginx: master process nginx -g daemon off;
```

🔍 **Lecture du résultat**

- ✅ Le même processus apparaît sur la VM (PID `12345`) et dans le conteneur (PID `1`).
- ℹ️ C'est le namespace **PID** qui renumérote les processus du conteneur à partir de 1.

### Étape 2 — Observer les namespaces

Le noyau expose les namespaces d'un processus dans `/proc/<PID>/ns`. Comparer ceux du conteneur avec ceux de votre
shell montre lesquels sont isolés. `nsenter` permet ensuite d'**entrer** dans un namespace : c'est ce que fait
`docker exec`, et c'est très utile pour dépanner le réseau d'un conteneur avec les outils de la VM.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
PID=$(docker inspect -f '{{.State.Pid}}' web)
sudo ls -l /proc/$PID/ns | awk '{print $9, $10, $11}'
ls -l /proc/self/ns | awk '{print $9, $10, $11}'
sudo nsenter -t $PID --uts hostname                  # nom d'hôte du conteneur
sudo nsenter -t $PID --net ip -brief address         # réseau du conteneur
ip -brief address | head -3                          # réseau de la VM
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
net -> net:[4026532301]          ← conteneur
net -> net:[4026531840]          ← votre shell
a1b2c3d4e5f6
lo               UNKNOWN        127.0.0.1/8
eth0@if7         UP             172.17.0.2/16
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24
docker0          UP             172.17.0.1/16
```

🔍 **Lecture du résultat**

- ✅ Les identifiants `net:[…]`, `pid:[…]`, `uts:[…]`, `mnt:[…]` **diffèrent** : ces vues sont isolées.
- ✅ Dans le namespace réseau du conteneur, il n'y a que `lo` et `eth0` avec une IP `172.17.0.x`.

> [!TIP]
> `nsenter -t <PID> --net` permet d'utiliser `ip`, `ss` ou `tcpdump` de la VM **dans** le réseau d'un conteneur qui
> ne contient pas ces outils.

### Étape 3 — Fabriquer un mini-conteneur sans Docker

Pour comprendre ce que fait Docker, reconstruisons un conteneur avec deux outils Linux. `chroot` (1979) change la
racine `/` d'un processus : il isole le **système de fichiers**, mais rien d'autre. `unshare` crée ensuite de
**nouveaux namespaces** (ici UTS et PID) pour le processus.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab02/rootfs && cd ~/labs/lab02
docker export $(docker create alpine:3.20) | tar -x -C rootfs      # récupère le / d'Alpine
sudo chroot rootfs /bin/sh -c "cat /etc/os-release | head -1; hostname"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME="Alpine Linux"
k8s-vm                         ← le nom de la VM : le nom d'hôte n'est PAS isolé
```

> [!IMPORTANT]
> 🔮 **Prédiction** — En ajoutant des namespaces UTS et PID avec `unshare`, que vont afficher `hostname` et `ps aux` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sudo unshare --uts --pid --fork --mount-proc chroot rootfs /bin/sh -c \
  "mount -t proc proc /proc; hostname mini-conteneur; hostname; ps aux"
hostname                       # sur la VM, après coup
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
mini-conteneur
PID   USER     TIME  COMMAND
    1 root      0:00 /bin/sh -c mount -t proc proc /proc; ...
    4 root      0:00 ps aux
k8s-vm                         ← la VM a gardé son nom
```

🔍 **Lecture du résultat**

- ✅ Nom d'hôte et processus isolés : vous venez de créer un conteneur rudimentaire.
- ℹ️ Il manque encore la **limitation des ressources** : ce sont les cgroups (étapes 4 et 5).

### Étape 4 — Limiter la CPU avec les cgroups

Sans limite, un conteneur peut monopoliser tous les processeurs et pénaliser ses voisins. `--cpus 0.5` demande au
cgroup du conteneur de ne lui accorder que la moitié d'un processeur. On le vérifie avec une boucle infinie, qui
consommerait sinon 100 % d'un cœur.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name cpu-hog --cpus 0.5 alpine:3.20 sh -c "while :; do :; done"
sleep 5
docker stats --no-stream cpu-hog
docker exec cpu-hog cat /sys/fs/cgroup/cpu.max
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME      CPU %     MEM USAGE / LIMIT
cpu-hog   50.12%    500KiB / 7.7GiB
50000 100000
```

🔍 **Lecture du résultat**

- ✅ La consommation plafonne à **50 %** d'un processeur.
- ℹ️ `50000 100000` : 50 000 µs de CPU autorisées par période de 100 000 µs (cgroups v2).

### Étape 5 — Limiter la mémoire et provoquer un OOM

La mémoire ne se « ralentit » pas comme la CPU : quand un processus dépasse son plafond, le noyau le **tue**.
`tail /dev/zero` lit un flux sans fin de zéros sans jamais trouver de fin de ligne : il garde tout en mémoire et
grossit sans arrêt.

> [!IMPORTANT]
> 🔮 **Prédiction** — Avec `--memory 64m`, le conteneur sera-t-il ralenti, mis en pause, ou arrêté ? Avec quel code ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name mem-hog --memory 64m alpine:3.20 sh -c "tail /dev/zero"
sleep 5
docker ps -a --filter name=mem-hog --format '{{.Names}}  {{.Status}}'
docker inspect mem-hog --format 'OOMKilled={{.State.OOMKilled}}  ExitCode={{.State.ExitCode}}'
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : arrêt forcé (voulu)}}$

```text
mem-hog  Exited (137) 3 seconds ago
OOMKilled=true  ExitCode=137
```

🔍 **Lecture du résultat**

- ❌ `Exited (137)` : le processus a été tué par SIGKILL.
- ✅ `OOMKilled=true` prouve que la cause est le dépassement mémoire. Vous retrouverez ce statut dans Kubernetes.

> [!CAUTION]
> Ne lancez jamais `tail /dev/zero` **sans** `--memory` : vous satureriez la mémoire de toute la VM.

### Étape 6 — Isolation et sécurité

Le noyau étant partagé, l'isolation dépend de la configuration. Par défaut, le processus d'un conteneur tourne en
**root**, et un dossier de l'hôte monté dans le conteneur lui est accessible avec ces droits.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run --rm alpine:3.20 id
docker run --rm -v /etc:/host-etc alpine:3.20 sh -c "tail -1 /host-etc/shadow"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
uid=0(root) gid=0(root) groups=0(root),...
vagrant:$6$X1y...:19700:0:99999:7:::
```

🔍 **Lecture du résultat**

- ⚠️ Le conteneur lit le fichier des mots de passe **de la VM** : root dans le conteneur = root sur les fichiers montés.

| Avantage du noyau partagé | Contrepartie |
|---|---|
| ✅ performances quasi natives | ⚠️ une faille du noyau touche tous les conteneurs |
| ✅ démarrage instantané | ⚠️ un conteneur Linux a besoin d'un noyau Linux |

> [!WARNING]
> Bonnes pratiques : application exécutée par un utilisateur non-root (`USER` dans le Dockerfile, LAB 03), montages
> réduits au strict nécessaire, jamais `--privileged` sans raison.

---

## 5. Exercice

### 5.1 Mission de diagnostic

Le service de rapports de TaskFlow « s'arrête au bout de quelques secondes, sans message d'erreur ». Reproduisez :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name rapport --memory 32m python:3.12-alpine \
  python -c "import time; donnees = bytearray(80 * 1024 * 1024); time.sleep(3600)"
```

Observez, trouvez la cause, corrigez, puis prouvez que le service reste démarré. Notez le symptôme, la commande
décisive, la cause, la correction et la preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Deux conteneurs Alpine qui **partagent le même namespace réseau** (même IP) — indice : `--network container:<nom>` |
| E2 | Un conteneur limité à 128 Mo ; retrouvez la valeur exacte dans `/sys/fs/cgroup/memory.max` |
| E3 | Un conteneur lancé avec `--pid host` : que montre `ps aux` ? Pourquoi est-ce risqué ? |

**Questions**

1. Citez les trois ingrédients d'un conteneur et le rôle de chacun.
2. Pourquoi `chroot` seul ne suffit-il pas à faire un conteneur ?
3. Que se passe-t-il quand un conteneur dépasse sa limite CPU ? Et sa limite mémoire ?
4. Pourquoi l'exercice E1 annonce-t-il le fonctionnement d'un Pod Kubernetes ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f web cpu-hog mem-hog rapport a1 a2 2>/dev/null
sudo rm -rf ~/labs/lab02/rootfs
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Conteneur | un **processus Linux** + namespaces + cgroups + son propre système de fichiers |
| Namespaces | `pid`, `net`, `mnt`, `uts`, `ipc`, `user` : ce que le processus **voit** |
| Cgroups | `--cpus` (ralentit), `--memory` (au-delà : **OOMKilled**, code 137) |
| Sécurité | noyau partagé : non-root, montages minimaux, pas de `--privileged` |
| Histoire | chroot (1979) → LXC (2008) → Docker (2013) → Kubernetes (2014) |
