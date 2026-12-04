<h1 align="center">LAB 05 — Réseaux Docker : faire communiquer les conteneurs</h1>

<p align="center"><em>L'API de TaskFlow doit trouver sa base et son cache par leur nom, et seul ce qui doit être public doit l'être.</em></p>

<p align="center"><b>Jour 1</b> · ⏱ 45 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- citer les pilotes réseau Docker : **bridge**, **host**, **none**, **overlay** ;
- expliquer pourquoi les conteneurs se trouvent **par leur nom** sur un réseau personnalisé ;
- **publier** un port et **isoler** des groupes de conteneurs ;
- assembler TaskFlow (API, PostgreSQL, Redis) à la main et diagnostiquer une panne réseau.

---

## 1. Mise en situation

L'image de l'API est prête (LAB 03), mais seule, elle n'est pas « prête » : il lui manque PostgreSQL et Redis.
Vous devez relier les trois conteneurs pour que l'API joigne `db` et `cache` **par leur nom**, tout en n'exposant à
l'extérieur que l'API. Une fois l'assemblage fait, un incident réseau vous attend.

| Besoin | Réponse technique |
|---|---|
| Joindre un service par son nom | réseau personnalisé (DNS intégré) |
| Ne pas exposer la base | aucune publication de port pour `db` |
| Rendre l'API accessible | `-p HÔTE:CONTENEUR` |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu avec Docker ; l'image `taskflow-api:v1` du LAB 03 ; le registry du LAB 03 occupe le port 5000 de la VM.

---

## 2. Notions théoriques

### 2.1 Les pilotes réseau

Chaque conteneur a son propre namespace réseau (LAB 02) : son interface `eth0`, son IP, ses ports. Docker le
branche sur un **réseau virtuel** selon un **pilote** (*driver*).

| Pilote | Principe | Quand l'utiliser |
|---|---|---|
| `bridge` par défaut (`docker0`) | réseau privé sur l'hôte, **sans DNS** | jamais en pratique |
| `bridge` personnalisé | idem + **DNS par nom** + isolation | ✅ cas général sur un hôte |
| `host` | le conteneur utilise directement le réseau de l'hôte | performances maximales, sans isolation |
| `none` | aucune interface sauf `lo` | traitements isolés |
| `overlay` | réseau virtuel **sur plusieurs hôtes** | Swarm ; même principe que les CNI de Kubernetes |

### 2.2 Réseau personnalisé et DNS

Sur un réseau personnalisé, Docker fournit un **serveur DNS** (`127.0.0.11`) qui traduit le nom d'un conteneur en
son IP. C'est indispensable car les IP **changent** à chaque recréation. Deux réseaux distincts sont **isolés**.

![Réseau personnalisé et bridge par défaut](img/lab05-reseaux.svg)

### 2.3 Publier un port

Un conteneur est invisible depuis l'extérieur tant qu'on ne **publie** pas un de ses ports. `-p 8080:80` crée une règle
de traduction d'adresse (NAT) : le port 8080 de l'hôte est redirigé vers le port 80 du conteneur.

![Publication d'un port](img/lab05-publication.svg)

### 2.4 Le réseau overlay

Sur **plusieurs** serveurs, un bridge ne suffit plus : un réseau **overlay** encapsule les paquets entre conteneurs
dans un tunnel (VXLAN) qui traverse le réseau physique. Kubernetes délègue ce travail à un **plugin CNI** (Calico, au
LAB 09).

![Réseau overlay entre deux serveurs](img/lab05-overlay.svg)

---

## 3. Énoncé

1. Explorez les réseaux existants et le pont `docker0`.
2. Montrez que le bridge par défaut ne résout pas les noms.
3. Créez un réseau personnalisé, vérifiez le DNS et l'isolation, puis branchez un conteneur sur deux réseaux.
4. Publiez des ports de trois façons.
5. Comparez les réseaux `host` et `none`.
6. Assemblez TaskFlow (API, PostgreSQL, Redis) sur un réseau dédié.
7. (Bonus) Créez un réseau overlay.

---

## 4. Réalisation pas à pas

### Étape 1 — Explorer les réseaux existants

Docker crée trois réseaux à l'installation : `bridge`, `host` et `none`. Le réseau `bridge` correspond à `docker0`, un
**commutateur virtuel** de la VM : chaque conteneur y est relié par un câble virtuel (paire `veth`).

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker network ls
ip -brief address show docker0
docker network inspect bridge --format '{{(index .IPAM.Config 0).Subnet}}'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NETWORK ID     NAME      DRIVER    SCOPE
3c1d…          bridge    bridge    local
8f2a…          host      host      local
b71e…          none      null      local
docker0          UP             172.17.0.1/16
172.17.0.0/16
```

### Étape 2 — Le bridge par défaut ne connaît pas les noms

Deux conteneurs lancés sans option `--network` arrivent sur le bridge par défaut. Ils peuvent se joindre par **IP**,
mais ce réseau historique n'a pas de DNS.

> [!IMPORTANT]
> 🔮 **Prédiction** — `c1` pourra-t-il joindre `c2` par son IP ? Par son nom ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name c1 alpine:3.20 sleep 3600
docker run -d --name c2 alpine:3.20 sleep 3600
IP_C2=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' c2)
docker exec c1 ping -c 1 $IP_C2
docker exec c1 ping -c 1 c2
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
64 bytes from 172.17.0.3: seq=0 ttl=64 time=0.112 ms
ping: bad address 'c2'
```

🔍 **Lecture du résultat**

- ✅ Par IP : ça fonctionne.
- ❌ Par nom : `bad address`. Or les IP changent à chaque recréation : impossible de les écrire dans une configuration.

### Étape 3 — Un réseau personnalisé : DNS et isolation

On crée un réseau `lab-net`. Les conteneurs qui y sont branchés se trouvent **par leur nom** grâce au DNS intégré de
Docker, et ne voient pas ceux des autres réseaux. `docker network connect` branche à chaud un conteneur sur un
réseau supplémentaire : il a alors deux interfaces.

> [!IMPORTANT]
> 🔮 **Prédiction** — Sur `lab-net`, `n1` joindra-t-il `n2` par son nom ? Et `c1`, resté sur le bridge par défaut ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker network create lab-net
docker run -d --name n1 --network lab-net alpine:3.20 sleep 3600
docker run -d --name n2 --network lab-net alpine:3.20 sleep 3600
docker exec n1 ping -c 1 n2
docker exec n1 cat /etc/resolv.conf | grep nameserver
docker exec n1 ping -c 1 -W 1 c1                       # c1 est sur l'autre réseau
docker network connect lab-net c1
docker exec n1 ping -c 1 c1
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
64 bytes from 172.18.0.3: seq=0 ttl=64 time=0.095 ms
nameserver 127.0.0.11
ping: bad address 'c1'
64 bytes from 172.18.0.4: seq=0 ttl=64 time=0.101 ms
```

🔍 **Lecture du résultat**

- ✅ `n2` est joint par son nom, grâce au DNS `127.0.0.11`.
- ❌ `c1` est invisible tant qu'il n'est pas sur `lab-net` : les réseaux sont **isolés**.
- ✅ Après `network connect`, `c1` est joignable : il est maintenant sur deux réseaux.

### Étape 4 — Publier des ports

Trois variantes de publication : sur toutes les interfaces, uniquement en local (`127.0.0.1`), ou sur un port
**aléatoire** choisi par Docker (`-P`). Seuls les services qui doivent être joints de l'extérieur sont publiés.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run -d --name w1 -p 8080:80 nginx:1.27-alpine
docker run -d --name w2 -p 127.0.0.1:8081:80 nginx:1.27-alpine
docker run -d --name w3 -P nginx:1.27-alpine
docker ps --format 'table {{.Names}}\t{{.Ports}}' --filter name=w
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAMES   PORTS
w3      0.0.0.0:32768->80/tcp
w2      127.0.0.1:8081->80/tcp
w1      0.0.0.0:8080->80/tcp
```

> [!TIP]
> Des conteneurs du **même réseau** n'ont pas besoin de `-p` pour se parler : `-p` ne sert qu'à exposer vers
> l'extérieur. Une base de données ne devrait presque jamais être publiée.

### Étape 5 — Les réseaux host et none

Avec `--network host`, le conteneur partage le réseau de la VM (pas d'isolation, pas de NAT). Avec `--network none`,
il n'a aucune interface réseau à part `lo` : utile pour un traitement qui ne doit rien contacter.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker run --rm --network host alpine:3.20 ip -brief address | head -3
docker run --rm --network none alpine:3.20 ip -brief address
docker rm -f c1 c2 n1 n2 w1 w2 w3
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
lo               UNKNOWN        127.0.0.1/8 ::1/128
enp0s3           UP             10.0.2.15/24
docker0          UP             172.17.0.1/16
lo               UNKNOWN        127.0.0.1/8
```

### Étape 6 — Assembler TaskFlow à la main

On applique tout cela à TaskFlow : un réseau `taskflow-net`, PostgreSQL (avec un volume, LAB 04) et Redis **non
publiés**, et l'API publiée sur le port 8000 (le 5000 est pris par le registry). L'API trouve ses dépendances par les
noms `db` et `cache`, passés en variables d'environnement.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker network create taskflow-net
docker run -d --name db --network taskflow-net \
  -e POSTGRES_DB=taskflow -e POSTGRES_USER=taskflow -e POSTGRES_PASSWORD=taskflow \
  -v taskflow-db:/var/lib/postgresql/data postgres:16-alpine
docker run -d --name cache --network taskflow-net redis:7-alpine
docker run -d --name api --network taskflow-net -p 8000:5000 -e DB_HOST=db -e REDIS_HOST=cache taskflow-api:v1
sleep 6
curl -s localhost:8000/api/ready ; echo
curl -s -X POST localhost:8000/api/tasks -H "Content-Type: application/json" -d '{"title":"Réviser les réseaux"}' ; echo
curl -s localhost:8000/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
{"status":"ready"}
{"id":1,"title":"Réviser les réseaux"}
{"app":"taskflow-api","hostname":"a1b2c3d4e5f6","uptime_s":8,"version":"v1","visits":1}
```

🔍 **Lecture du résultat**

- ✅ `ready` : l'API joint `db` et `cache` par leur nom.
- ℹ️ Comptez les commandes et les options : avec 10 services, ce serait ingérable. C'est le problème que résout
  **Docker Compose** (LAB 06).

> [!NOTE]
> Gardez cette stack démarrée : elle sert à la mission de diagnostic (5.1).

### ⭐ Étape 7 — (Bonus) Un réseau overlay

Un réseau overlay nécessite le mode **Swarm** de Docker, qui gère plusieurs hôtes. Sur une seule VM, on peut tout de
même le créer et l'observer ; il ne prend son intérêt qu'avec plusieurs machines.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker swarm init
docker network create -d overlay --attachable mon-overlay
docker network ls --filter driver=overlay
docker network rm mon-overlay && docker swarm leave --force
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NETWORK ID     NAME          DRIVER    SCOPE
k2x9…          ingress       overlay   swarm
p8zt…          mon-overlay   overlay   swarm
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Reproduisez les deux incidents suivants (la stack de l'étape 6 doit tourner), puis enquêtez.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Incident I1 : un collègue a recréé le cache « à la main »
docker rm -f cache && docker run -d --name cache redis:7-alpine
curl -s localhost:8000/api/ready ; echo
# Incident I2 : un second exemplaire de l'API pour des tests
docker run -d --name api2 --network taskflow-net -p 8001:8000 -e DB_HOST=db -e REDIS_HOST=cache taskflow-api:v1
curl -s localhost:8001/api/health ; echo
```

| Incident | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| I1 | | | | | |
| I2 | | | | | |

> [!TIP]
> Méthode : *le conteneur tourne-t-il ?* → *sur quel(s) réseau(x) ?* → *le nom est-il résolu ?* → *le bon port
> répond-il ?* Outils : `docker ps`, `docker inspect`, `docker network inspect`, `docker port`.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Deux réseaux `front` et `back` : `web` (nginx) sur `front`, `bdd` (redis) sur `back`, `app` (alpine) sur les deux ; prouvez que `web` ne joint pas `bdd` |
| E2 | Un réseau en `10.10.0.0/24` et un conteneur à l'IP fixe `10.10.0.50` |
| E3 | Un conteneur joignable sous un **alias** DNS supplémentaire `base-de-donnees` |

**Questions**

1. Citez deux avantages d'un réseau personnalisé sur le bridge par défaut.
2. Pourquoi ne jamais écrire l'IP d'un conteneur dans une configuration ?
3. Que signifie exactement `-p 8001:8000` ?
4. Pourquoi Kubernetes a-t-il besoin d'un plugin réseau (CNI) ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker rm -f api api2 db cache web bdd app 2>/dev/null
docker network rm taskflow-net lab-net front back 2>/dev/null
docker volume rm taskflow-db
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Pilotes | `bridge` (défaut), `host`, `none`, `overlay` (multi-hôtes) |
| Réseau personnalisé | DNS par nom de conteneur + isolation : **toujours** l'utiliser |
| Publication `-p H:C` | uniquement pour ce qui doit être joint de l'extérieur |
| Diagnostic | tourne ? → bon réseau ? → nom résolu ? → bon port ? |
