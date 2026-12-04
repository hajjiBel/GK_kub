# LAB-02 — Sous le capot : namespaces et cgroups

> **Jour 1 · ⏱ 55 min · Niveau ★★☆**

## 🎯 Objectifs

- Constater qu'un conteneur n'est **qu'un processus Linux** de la machine hôte.
- Observer les **namespaces** (ce que le conteneur *voit*) et les **cgroups** (ce que le conteneur *consomme*).
- Recréer « à la main » un mini-conteneur avec `chroot` et `unshare`.
- Comprendre ce qu'apportent les limites de ressources (et ce qui se passe quand on les dépasse).

---

## 🧠 Le concept en 2 minutes

Un conteneur n'est **pas** une petite VM. C'est un processus normal, auquel le noyau Linux applique trois mécanismes :

```mermaid
flowchart LR
    P[Processus<br/>ex. nginx] --> NS["🙈 Namespaces<br/>ce qu'il VOIT<br/>(PID, réseau, nom d'hôte…)"]
    P --> CG["⚖️ Cgroups<br/>ce qu'il CONSOMME<br/>(CPU, mémoire, I/O)"]
    P --> FS["📁 Système de fichiers<br/>en couches<br/>(son propre /)"]
    NS & CG & FS --> C((= un conteneur))
```

> 🏢 **Analogie** : un immeuble de bureaux (le noyau Linux).
> - Les **namespaces** sont les *cloisons* : chaque équipe a l'impression d'avoir son propre étage, sa boîte aux lettres, son standard.
> - Les **cgroups** sont les *compteurs* : chaque équipe a un quota d'électricité et d'eau.
> - Tout le monde partage les mêmes *fondations* (le noyau).

| Namespace | Ce qu'il isole | Exemple visible |
|---|---|---|
| **PID** | les numéros de processus | le conteneur voit son processus comme PID 1 |
| **NET** | interfaces, IP, ports, routes | le conteneur a sa propre IP `172.17.0.x` |
| **MNT** | les points de montage | le conteneur a son propre `/` |
| **UTS** | le nom d'hôte | `hostname` différent |
| **IPC** | mémoire partagée, files de messages | pas de fuite entre conteneurs |
| **USER** | les identifiants utilisateurs | root dans le conteneur ≠ root sur l'hôte (si activé) |

### Un peu d'histoire

```mermaid
timeline
    1979 : chroot (Unix V7) — changer la racine d'un processus
    2000 : FreeBSD Jails
    2004 : Solaris Zones
    2006-2008 : cgroups (Google) puis LXC — conteneurs Linux
    2013 : Docker — images, registry, expérience développeur
    2014 : Kubernetes — orchestration
    2015 : OCI — standard ouvert des images et runtimes
```

> [!NOTE]
> **LXC vs Docker** : LXC fournit des « conteneurs système » (un mini-Linux complet avec `init`, plusieurs services).
> Docker popularise le « conteneur applicatif » : **un processus principal par conteneur**, packagé dans une image
> portable. Les deux utilisent les mêmes briques du noyau.

---

## 01 · Un conteneur est un processus de l'hôte — ⏱ 8 min

**🖥️ Terminal**

```bash
docker run -d --name web nginx:1.27-alpine
docker top web                    # processus vus par Docker
ps -ef | grep "nginx: master"     # processus vus par la VM
```

**✅ Résultat attendu** : le même processus `nginx: master process` apparaît **dans les deux listes**.

```text
UID    PID     PPID   ... CMD
root   12345   12320  ... nginx: master process nginx -g daemon off;
```

Comparez maintenant le **numéro** du processus vu de l'intérieur :

```bash
docker exec web ps
```

**✅ Résultat attendu**

```text
PID   USER     TIME  COMMAND
    1 root      0:00 nginx: master process nginx -g daemon off;
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Le processus nginx a **deux numéros** : `12345` (vu de la VM) et `1` (vu du conteneur).
> Quel namespace explique cela ?

---

## 02 · Observer les namespaces — ⏱ 10 min

Récupérez le PID « hôte » du conteneur et listez ses namespaces :

**🖥️ Terminal**

```bash
PID=$(docker inspect -f '{{.State.Pid}}' web)
echo "PID hôte du conteneur : $PID"
sudo ls -l /proc/$PID/ns
ls -l /proc/self/ns          # vos namespaces à vous (votre shell)
```

**✅ Résultat attendu** : les numéros entre crochets **diffèrent** pour `pid`, `net`, `mnt`, `uts`, `ipc`.

```text
lrwxrwxrwx 1 root root 0 ... net -> 'net:[4026532301]'     ← conteneur
lrwxrwxrwx 1 user user 0 ... net -> 'net:[4026531840]'     ← votre shell
```

Vue d'ensemble de tous les namespaces de la machine :

```bash
sudo lsns --type net
sudo lsns --type pid
```

**Entrer dans les namespaces** du conteneur avec `nsenter` (c'est ce que fait `docker exec` en interne) :

```bash
sudo nsenter -t $PID --uts hostname           # nom d'hôte du conteneur
sudo nsenter -t $PID --net ip -brief address  # réseau du conteneur
ip -brief address                             # réseau de la VM, pour comparer
```

**✅ Résultat attendu** : dans le namespace réseau du conteneur, il n'y a que `lo` et `eth0@…` avec une IP `172.17.0.x`.

> [!TIP]
> `nsenter` est très utile en dépannage : il permet d'utiliser les outils **de la VM** (ip, ss, tcpdump…)
> **dans** le réseau d'un conteneur qui ne les contient pas.

---

## 03 · Fabriquer un mini-conteneur à la main — ⏱ 12 min

On va reconstruire un conteneur **sans Docker**, avec deux outils Linux historiques.

### Étape A — `chroot` : un autre `/`

On récupère le système de fichiers d'Alpine (sans le lancer) :

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab02/rootfs && cd ~/labs/lab02
docker export $(docker create alpine:3.20) | tar -x -C rootfs
ls rootfs
```

**✅ Résultat attendu** : `bin  dev  etc  home  lib  media  mnt  opt  proc  root  run  sbin  srv  sys  tmp  usr  var`

```bash
sudo chroot rootfs /bin/sh
cat /etc/os-release      # → Alpine !
ls /home                 # vos fichiers de la VM ne sont plus visibles
hostname                 # → le nom de la VM : le hostname N'est PAS isolé
exit
```

> [!NOTE]
> `chroot` isole **seulement** le système de fichiers. Le nom d'hôte, le réseau et les processus restent partagés.
> C'est pour cela qu'on a ajouté les namespaces.

### Étape B — `unshare` : ajouter des namespaces

```bash
sudo unshare --uts --pid --fork --mount-proc chroot rootfs /bin/sh -c \
  "mount -t proc proc /proc; hostname mini-conteneur; exec /bin/sh"
```

Dans ce shell :

```bash
hostname          # → mini-conteneur
ps aux            # → seulement 2 processus, sh est le PID 1
exit
```

Vérifiez sur la VM que **son** nom d'hôte n'a pas changé :

```bash
hostname
```

**✅ Résultat attendu** : le nom de la VM est intact. Vous venez de créer un conteneur rudimentaire en une commande !

> [!IMPORTANT]
> **🏁 Checkpoint** — Citez les deux briques que vous venez d'utiliser et ce que chacune isole.
> Laquelle manque encore pour avoir un « vrai » conteneur ? *(→ réponse à l'étape suivante)*

---

## 04 · Les cgroups : limiter les ressources — ⏱ 15 min

Sans limite, un conteneur peut consommer **toute** la CPU et **toute** la RAM de la machine et pénaliser ses voisins.

### Limiter la CPU

**🖥️ Terminal** — lancez un conteneur qui fait tourner une boucle infinie, limité à **une demi-CPU** :

```bash
docker run -d --name cpu-hog --cpus 0.5 alpine:3.20 sh -c "while :; do :; done"
docker stats --no-stream cpu-hog
```

**✅ Résultat attendu** : `CPU %` plafonne autour de **50 %**.

```text
NAME      CPU %     MEM USAGE / LIMIT
cpu-hog   50.12%    500KiB / 7.7GiB
```

Où est stockée cette limite ? Dans le **cgroup** du conteneur (cgroups v2) :

```bash
docker exec cpu-hog cat /sys/fs/cgroup/cpu.max
```

**✅ Résultat attendu** : `50000 100000` → le conteneur a droit à 50 000 µs de CPU toutes les 100 000 µs, soit 50 %.

### Limiter la mémoire… et la dépasser

```bash
docker run -d --name mem-hog --memory 64m alpine:3.20 sh -c "tail /dev/zero"
sleep 5
docker ps -a --filter name=mem-hog
docker inspect mem-hog --format 'OOMKilled={{.State.OOMKilled}}  ExitCode={{.State.ExitCode}}'
```

**✅ Résultat attendu**

```text
STATUS
Exited (137) 3 seconds ago
OOMKilled=true  ExitCode=137
```

> [!NOTE]
> `tail /dev/zero` remplit la mémoire sans fin. Arrivé à 64 Mo, le noyau tue le processus :
> c'est l'**OOM Killer** (*Out Of Memory*). Le code de sortie **137** = 128 + 9 (signal `SIGKILL`).
> Retenez-le : vous le reverrez dans Kubernetes avec le statut **`OOMKilled`**.

> [!WARNING]
> Ne lancez **jamais** `tail /dev/zero` sans `--memory` : vous saturez la RAM de votre VM.

---

## 05 · Isolation et sécurité — ⏱ 5 min

Le noyau étant partagé, un conteneur mal configuré peut être dangereux.

**🖥️ Terminal**

```bash
docker run --rm alpine:3.20 id                   # root dans le conteneur
docker run --rm -v /etc:/host-etc alpine:3.20 sh -c "tail -2 /host-etc/shadow"
```

**✅ Résultat attendu** : le conteneur lit le fichier des mots de passe **de la VM** !

> [!WARNING]
> Par défaut, **root dans le conteneur = root sur l'hôte** pour les fichiers montés.
> Bonnes pratiques : faire tourner les applications avec un utilisateur non-root (`USER` dans le Dockerfile — LAB-03),
> ne monter que le strict nécessaire, ne jamais utiliser `--privileged` sans raison.

| Impact de l'isolation | Conséquence |
|---|---|
| ✅ Performances | quasi natives : pas d'OS invité, pas d'émulation |
| ✅ Démarrage | instantané : on lance juste un processus |
| ⚠️ Sécurité | une faille du noyau touche tous les conteneurs |
| ⚠️ Compatibilité | un conteneur Linux a besoin d'un noyau Linux |

---

## 06 · Nettoyage — ⏱ 2 min

```bash
docker rm -f web cpu-hog mem-hog
sudo rm -rf ~/labs/lab02/rootfs
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Lancez deux conteneurs Alpine qui **partagent le même namespace réseau** et vérifiez qu'ils ont la même IP.
*(Indice : option `--network container:<nom>`.)*

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Lancez un conteneur limité à `--memory 128m` et retrouvez cette limite dans `/sys/fs/cgroup/memory.max`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Avec `docker run --pid host`, que voit `ps aux` ? Pourquoi est-ce risqué ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Un conteneur = **un processus Linux** + **namespaces** (vue isolée) + **cgroups** (ressources limitées) + **son propre système de fichiers**.
- Namespaces : **PID, NET, MNT, UTS, IPC, USER**.
- Cgroups : `--cpus`, `--memory` ; dépassement mémoire → **OOMKilled, code 137**.
- Le noyau est **partagé** : performances excellentes, mais vigilance sur la sécurité (non-root, montages minimaux).
- `chroot` (1979) → LXC (2008) → Docker (2013) : Docker n'a pas inventé l'isolation, il l'a rendue simple.
