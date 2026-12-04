# LAB-05 — Réseaux Docker : communication entre conteneurs

> **Jour 1 · ⏱ 45 min · Niveau ★★☆**

## 🎯 Objectifs

- Connaître les pilotes réseau Docker : **bridge**, **host**, **none**, **overlay**.
- Comprendre pourquoi les conteneurs se trouvent **par leur nom** sur un réseau personnalisé.
- Publier des ports et isoler des groupes de conteneurs.
- Assembler **à la main** l'application TaskFlow (API + PostgreSQL + Redis) et diagnostiquer une panne réseau.

---

## 🧠 Le concept en 2 minutes

Chaque conteneur reçoit son propre namespace réseau (LAB-02) : sa carte `eth0`, son IP, ses ports.
Docker le relie à un **réseau virtuel** selon un *pilote* (driver).

```mermaid
flowchart TB
    subgraph HOST["🖥️ VM Ubuntu — eth0 : 192.168.x.x"]
        subgraph BR1["bridge 'taskflow-net' (172.20.0.0/16) + DNS intégré"]
            A[api<br/>172.20.0.4]
            D[db<br/>172.20.0.2]
            C[cache<br/>172.20.0.3]
        end
        subgraph BR0["bridge par défaut 'docker0' (172.17.0.0/16) — pas de DNS"]
            X[conteneur x<br/>172.17.0.2]
        end
    end
    Internet((🌍)) -->|"-p 8080:5000"| A
    A -->|"db:5432"| D
    A -->|"cache:6379"| C
```

| Pilote | Principe | Quand l'utiliser |
|---|---|---|
| **bridge** (défaut) | réseau privé sur l'hôte, NAT vers l'extérieur | cas général, un seul hôte |
| **bridge personnalisé** | idem + **résolution DNS par nom** + isolation | ✅ **toujours préférer** au bridge par défaut |
| **host** | le conteneur utilise directement le réseau de l'hôte | performances maximales, pas d'isolation |
| **none** | aucune interface réseau (sauf `lo`) | traitements isolés, sécurité |
| **overlay** | réseau virtuel **sur plusieurs hôtes** | Swarm (et, sur le même principe, les CNI de Kubernetes) |

> 🏘️ **Analogie** : un réseau bridge est un **lotissement privé** avec sa rue interne. Les maisons (conteneurs) se parlent
> librement. Le bridge **personnalisé** ajoute un **annuaire** à l'entrée : on peut demander « la maison *db* » sans connaître
> son numéro. Publier un port (`-p`), c'est ouvrir **une porte sur la rue principale**.

---

## 01 · Explorer les réseaux existants — ⏱ 5 min

**🖥️ Terminal**

```bash
docker network ls
ip -brief address show docker0
docker network inspect bridge --format '{{(index .IPAM.Config 0).Subnet}}'
```

**✅ Résultat attendu**

```text
NETWORK ID     NAME      DRIVER    SCOPE
3c1d...        bridge    bridge    local
8f2a...        host      host      local
b71e...        none      null      local

docker0   UP   172.17.0.1/16
172.17.0.0/16
```

> [!NOTE]
> `docker0` est un **commutateur virtuel** (bridge Linux) créé sur la VM. Chaque conteneur y est branché
> par un câble virtuel (une paire `veth`).

---

## 02 · Le bridge par défaut : pas de noms — ⏱ 6 min

**🖥️ Terminal**

```bash
docker run -d --name c1 alpine:3.20 sleep 3600
docker run -d --name c2 alpine:3.20 sleep 3600
IP_C2=$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' c2)
echo "IP de c2 : $IP_C2"

docker exec c1 ping -c 2 $IP_C2      # par IP
docker exec c1 ping -c 2 c2          # par nom
```

**✅ Résultat attendu** : le ping **par IP fonctionne**, le ping **par nom échoue** : `ping: bad address 'c2'`.

> [!WARNING]
> Les IP des conteneurs **changent** à chaque recréation. Coder une IP en dur dans une application est donc une très mauvaise idée.

---

## 03 · Un réseau personnalisé : DNS et isolation — ⏱ 8 min

**🖥️ Terminal**

```bash
docker network create lab-net
docker run -d --name n1 --network lab-net alpine:3.20 sleep 3600
docker run -d --name n2 --network lab-net alpine:3.20 sleep 3600

docker exec n1 ping -c 2 n2
docker exec n1 cat /etc/resolv.conf
```

**✅ Résultat attendu** : le ping par nom fonctionne ; le serveur DNS est `nameserver 127.0.0.11` (le DNS intégré de Docker).

Vérifiez maintenant l'**isolation** entre réseaux :

```bash
docker exec n1 ping -c 2 -W 1 c1          # c1 est sur le bridge par défaut
```

**✅ Résultat attendu** : `bad address 'c1'` — les deux réseaux ne se voient pas.

On peut **brancher** un conteneur sur un réseau supplémentaire, à chaud :

```bash
docker network connect lab-net c1
docker exec n1 ping -c 2 c1               # fonctionne maintenant
docker inspect c1 --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}'
```

**✅ Résultat attendu** : `bridge lab-net` — c1 a maintenant **deux** interfaces réseau.

> [!IMPORTANT]
> **🏁 Checkpoint** — Citez les deux avantages d'un réseau personnalisé par rapport au bridge par défaut.

---

## 04 · Publier des ports — ⏱ 6 min

Un conteneur est invisible depuis l'extérieur tant qu'on ne publie pas de port.

**🖥️ Terminal**

```bash
docker run -d --name w1 -p 8080:80 nginx:1.27-alpine              # toutes les interfaces
docker run -d --name w2 -p 127.0.0.1:8081:80 nginx:1.27-alpine    # uniquement en local
docker run -d --name w3 -P nginx:1.27-alpine                      # port aléatoire
docker ps --format 'table {{.Names}}\t{{.Ports}}' --filter name=w
docker port w3
```

**✅ Résultat attendu**

```text
NAMES   PORTS
w3      0.0.0.0:32768->80/tcp
w2      127.0.0.1:8081->80/tcp
w1      0.0.0.0:8080->80/tcp
```

> [!NOTE]
> Derrière `-p`, Docker crée des règles **NAT** dans le pare-feu Linux. Curieux ? `sudo iptables -t nat -L DOCKER -n`
> (ou `sudo nft list ruleset | grep dnat` selon votre version d'Ubuntu).

> [!TIP]
> Les conteneurs d'un **même réseau** n'ont **pas besoin** de `-p` pour se parler : `-p` ne sert qu'à exposer vers
> l'extérieur. Une base de données ne devrait presque jamais avoir de `-p` !

---

## 05 · Les réseaux `host` et `none` — ⏱ 4 min

```bash
docker run --rm --network host alpine:3.20 ip -brief address     # les interfaces de la VM
docker run --rm --network none alpine:3.20 ip -brief address     # seulement lo
```

**✅ Résultat attendu** : avec `host`, vous voyez `eth0`, `docker0`… de la VM ; avec `none`, uniquement `lo`.

```bash
docker rm -f c1 c2 n1 n2 w1 w2 w3
```

---

## 06 · Assembler TaskFlow à la main — ⏱ 10 min

On relie l'API (image du LAB-03), PostgreSQL et Redis sur un réseau dédié.

```mermaid
flowchart LR
    U([curl]) -->|localhost:8000| A[api]
    subgraph NET["réseau taskflow-net"]
        A -->|db:5432| D[(db)]
        A -->|cache:6379| C[(cache)]
    end
```

**🖥️ Terminal**

```bash
docker network create taskflow-net

docker run -d --name db --network taskflow-net \
  -e POSTGRES_DB=taskflow -e POSTGRES_USER=taskflow -e POSTGRES_PASSWORD=taskflow \
  -v taskflow-db:/var/lib/postgresql/data \
  postgres:16-alpine

docker run -d --name cache --network taskflow-net redis:7-alpine

docker run -d --name api --network taskflow-net -p 8000:5000 \
  -e DB_HOST=db -e REDIS_HOST=cache \
  taskflow-api:v1
```

> [!NOTE]
> L'API utilise **les noms** `db` et `cache` : c'est le DNS du réseau personnalisé qui les traduit en IP.
> On publie le port 8000 car le registry du LAB-03 occupe déjà le 5000.

Testez (attendez ~5 s que PostgreSQL démarre) :

```bash
curl -s localhost:8000/api/ready ; echo
curl -s -X POST localhost:8000/api/tasks -H "Content-Type: application/json" -d '{"title":"Réviser les réseaux Docker"}' ; echo
curl -s localhost:8000/api/tasks ; echo
curl -s localhost:8000/api/info ; echo
```

**✅ Résultat attendu**

```text
{"status":"ready"}
{"id":1,"title":"Réviser les réseaux Docker"}
{"served_by":"a1b2c3d4e5f6","tasks":[{"created_at":"...","id":1,"title":"Réviser les réseaux Docker"}]}
{"app":"taskflow-api","hostname":"a1b2c3d4e5f6","uptime_s":42,"version":"v1","visits":1}
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Comptez les commandes et les options nécessaires pour lancer ces 3 conteneurs.
> Imaginez 10 services… C'est exactement le problème que résout **Docker Compose** (jour 2).

---

## 07 · Diagnostic : une panne réseau — ⏱ 6 min

Le formateur a « oublié » de mettre le cache sur le bon réseau. Reproduisez la panne :

**🖥️ Terminal**

```bash
docker rm -f cache
docker run -d --name cache redis:7-alpine          # ⚠️ sans --network
curl -s localhost:8000/api/ready ; echo
```

**✅ Résultat attendu** : `{"error":"Error -2 connecting to cache:6379. Name or service not known.","status":"not-ready"}`

Menez l'enquête méthodiquement :

```bash
# 1. Le conteneur tourne-t-il ?
docker ps --filter name=cache
# 2. Sur quel(s) réseau(x) est-il ?
docker inspect cache --format '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}'
# 3. Le nom est-il résolu depuis l'API ?
docker exec api python -c "import socket; print(socket.gethostbyname('cache'))"
# 4. Qui est sur le réseau taskflow-net ?
docker network inspect taskflow-net --format '{{range .Containers}}{{.Name}} {{end}}'
```

**✅ Résultat attendu** : `cache` tourne, mais seulement sur `bridge` ; l'étape 3 échoue avec `socket.gaierror` ;
l'étape 4 liste `api db` — **cache est absent du réseau**. Coupable trouvé !

Corrigez **sans recréer** le conteneur :

```bash
docker network connect taskflow-net cache
curl -s localhost:8000/api/ready ; echo
```

**✅ Résultat attendu** : `{"status":"ready"}`

> [!TIP]
> **Méthode de diagnostic réseau** à retenir : *le conteneur tourne-t-il ?* → *est-il sur le bon réseau ?*
> → *le nom est-il résolu ?* → *le port répond-il ?* On appliquera la même démarche dans Kubernetes.

---

## ⭐ 08 · Bonus — Le réseau overlay (multi-hôtes) — lecture, 5 min

Sur **un seul** hôte, un bridge suffit. Quand les conteneurs sont répartis sur **plusieurs serveurs**, il faut un réseau
qui « enjambe » les machines : c'est l'**overlay**. Les paquets entre conteneurs sont encapsulés (VXLAN) dans le réseau physique.

```mermaid
flowchart LR
    subgraph S1[Serveur 1]
        A[api]
    end
    subgraph S2[Serveur 2]
        D[(db)]
    end
    A <-. "réseau overlay 10.0.1.0/24<br/>(tunnel VXLAN)" .-> D
```

```bash
docker swarm init                                     # active le mode Swarm (nécessaire pour overlay)
docker network create -d overlay --attachable mon-overlay
docker network ls --filter driver=overlay
docker network rm mon-overlay && docker swarm leave --force
```

> [!NOTE]
> Kubernetes n'utilise pas les réseaux Docker : il délègue le réseau à un **plugin CNI** (Calico, Flannel, Cilium…)
> qui réalise le même travail que l'overlay. Vous l'installerez au LAB-09 (Calico).

---

## 🧹 Nettoyage

```bash
docker rm -f api db cache
docker network rm taskflow-net lab-net
docker volume rm taskflow-db
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Créez deux réseaux `front` et `back`. Placez `web` (nginx) sur `front`, `bdd` (redis) sur `back`,
et `app` (alpine) sur **les deux**. Vérifiez que `web` ne peut pas joindre `bdd`, mais que `app` joint les deux.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Créez un réseau avec un sous-réseau imposé `10.10.0.0/24` et lancez un conteneur avec l'IP fixe `10.10.0.50`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Donnez à un conteneur un **alias** DNS supplémentaire `base-de-donnees` et vérifiez qu'il répond aux deux noms.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Pilotes : **bridge** (défaut), **host**, **none**, **overlay** (multi-hôtes).
- Toujours créer un **réseau personnalisé** : DNS par nom de conteneur + isolation.
- `-p hôte:conteneur` expose vers l'extérieur ; entre conteneurs d'un même réseau, **pas besoin de `-p`**.
- Une base de données ne doit pas être publiée.
- Diagnostic : *tourne ?* → *bon réseau ?* → *nom résolu ?* → *port ouvert ?*
