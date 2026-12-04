# LAB-09 — Installer un cluster Minikube et découvrir le dashboard

> **Jour 2 · ⏱ 50 min · Niveau ★☆☆**

## 🎯 Objectifs

- Démarrer un cluster Kubernetes de **3 nœuds** avec Minikube.
- Relier chaque **composant de l'architecture** Kubernetes à ce que l'on observe dans le cluster.
- Utiliser le **dashboard** web pour créer une première application.
- Constater l'**auto-réparation** (*self-healing*) de Kubernetes.

---

## 🧠 Le concept en 3 minutes

### Pourquoi un orchestrateur ?

Docker Compose gère **une machine**. En production, on a **plusieurs serveurs**, et on veut que quelqu'un décide
*où* lancer chaque conteneur, les **relance** s'ils meurent, les **déplace** si un serveur tombe, et les **multiplie** si la charge monte.
Ce « quelqu'un », c'est **Kubernetes** (abrégé **K8s** : K + 8 lettres + s).

> ⚓ **Analogie** : Kubernetes signifie *timonier* en grec. Le **control plane** est la **capitainerie du port** : elle tient le
> registre de tous les conteneurs et décide sur quel **navire** (nœud) chacun embarque. Les **workers** sont les navires
> qui transportent réellement les conteneurs.

### L'architecture d'un cluster

```mermaid
flowchart TB
    U["👤 kubectl / dashboard"] -->|HTTPS| API
    subgraph CP["🧠 Control plane (nœud minikube)"]
        API["kube-apiserver<br/>porte d'entrée unique"]
        ETCD[("etcd<br/>base de données<br/>de l'état du cluster")]
        SCH["kube-scheduler<br/>choisit le nœud"]
        CM["kube-controller-manager<br/>boucles de contrôle"]
        API <--> ETCD
        SCH <--> API
        CM <--> API
    end
    subgraph W1["💪 Worker minikube-m02"]
        K1["kubelet"] --> R1["runtime<br/>(conteneurs)"]
        P1["kube-proxy"]
    end
    subgraph W2["💪 Worker minikube-m03"]
        K2["kubelet"] --> R2["runtime<br/>(conteneurs)"]
        P2["kube-proxy"]
    end
    K1 & K2 <-->|"rapports / ordres"| API
```

| Composant | Rôle | Analogie |
|---|---|---|
| **kube-apiserver** | point d'entrée unique ; tout passe par lui | le guichet de la capitainerie |
| **etcd** | base clé-valeur qui stocke **l'état voulu et l'état réel** | le registre officiel |
| **kube-scheduler** | choisit sur quel nœud placer chaque nouveau pod | l'officier qui affecte les cargaisons |
| **kube-controller-manager** | compare en boucle « voulu » et « réel » et corrige | l'inspecteur qui vérifie sans arrêt |
| **kubelet** | agent sur chaque nœud : lance et surveille les conteneurs | le capitaine de chaque navire |
| **kube-proxy** | programme les règles réseau des Services | le service de navigation |
| **runtime** (containerd, Docker…) | exécute réellement les conteneurs | les grues et les cales |

### Minikube : un cluster dans votre VM

Avec le *driver* `docker`, **chaque nœud Kubernetes est un conteneur Docker** de votre VM. À l'intérieur de chaque nœud
tournent kubelet et les conteneurs de vos applications. C'est un vrai cluster, en miniature.

```mermaid
flowchart LR
    subgraph VM["🖥️ VM Ubuntu"]
        subgraph D["Docker"]
            N1["📦 conteneur 'minikube'<br/>= nœud control-plane"]
            N2["📦 conteneur 'minikube-m02'<br/>= nœud worker"]
            N3["📦 conteneur 'minikube-m03'<br/>= nœud worker"]
        end
    end
```

---

## 01 · Vérifier les outils — ⏱ 3 min

**🖥️ Terminal**

```bash
cd ~/k8s-debutant/setup
bash check-env.sh
kubectl version --client
minikube version
```

**✅ Résultat attendu** : tout est vert ; `Client Version: v1.3x.x` et `minikube version: v1.3x.x`.

---

## 02 · Démarrer le cluster — ⏱ 10 min

Lisez d'abord le script qui va être lancé : chaque option est commentée.

```bash
cat 03-start-cluster.sh
```

Les options importantes :

| Option | Signification |
|---|---|
| `--driver=docker` | chaque nœud est un conteneur Docker |
| `--nodes=3` | 1 control-plane + 2 workers |
| `--cpus=2 --memory=2048` | ressources **par nœud** |
| `--cni=calico` | le plugin réseau (permet les NetworkPolicies au LAB-15) |
| `addons enable metrics-server` | mesures CPU/RAM (`kubectl top`, autoscaling) |
| `addons enable ingress` | contrôleur Ingress (exposition HTTP, LAB-15) |
| `addons enable dashboard` | interface web |

**🖥️ Terminal**

```bash
bash 03-start-cluster.sh
```

> [!NOTE]
> Le premier démarrage télécharge les images de Kubernetes (~1 Go) : comptez 3 à 6 minutes.
> Profitez-en pour relire le schéma d'architecture ci-dessus.

**✅ Résultat attendu** (fin du script)

```text
NAME           STATUS   ROLES           AGE   VERSION   INTERNAL-IP    ...
minikube       Ready    control-plane   3m    v1.3x.x   192.168.49.2
minikube-m02   Ready    worker          2m    v1.3x.x   192.168.49.3
minikube-m03   Ready    worker          1m    v1.3x.x   192.168.49.4
✅ Cluster prêt.
```

> [!WARNING]
> Si un nœud reste `NotReady`, attendez une minute (le réseau Calico démarre). S'il manque de mémoire :
> `minikube delete` puis `NODES=1 bash 03-start-cluster.sh`.

---

## 03 · Les nœuds sont des conteneurs — ⏱ 5 min

**🖥️ Terminal**

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
minikube status
```

**✅ Résultat attendu** : trois conteneurs `minikube`, `minikube-m02`, `minikube-m03` (image `gcr.io/k8s-minikube/kicbase`).

Entrez **dans** le nœud control-plane, comme si vous vous connectiez en SSH à un serveur :

```bash
minikube ssh
```

Dans le nœud :

```bash
systemctl status kubelet --no-pager | head -5     # l'agent kubelet tourne en service
sudo crictl ps --name kube-apiserver               # l'API server est… un conteneur
ls /etc/kubernetes/manifests/                      # les composants du control plane
exit
```

**✅ Résultat attendu** : `kubelet` est `active (running)` ; `/etc/kubernetes/manifests/` contient
`etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml`.

> [!NOTE]
> Les composants du control plane sont eux-mêmes des **pods** lancés par le kubelet à partir de ces fichiers.
> Kubernetes se fait tourner… avec Kubernetes !

---

## 04 · Retrouver l'architecture dans le cluster — ⏱ 7 min

**🖥️ Terminal**

```bash
kubectl get pods -n kube-system -o wide
```

**✅ Résultat attendu** (extrait)

```text
NAME                               READY   STATUS    NODE
calico-node-4kx2p                  1/1     Running   minikube
calico-node-8wq9z                  1/1     Running   minikube-m02
coredns-7db6d8ff4d-x2k9l           1/1     Running   minikube
etcd-minikube                      1/1     Running   minikube
kube-apiserver-minikube            1/1     Running   minikube
kube-controller-manager-minikube   1/1     Running   minikube
kube-proxy-6tz4n                   1/1     Running   minikube-m02
kube-proxy-q8v7c                   1/1     Running   minikube-m03
kube-scheduler-minikube            1/1     Running   minikube
metrics-server-...                 1/1     Running   ...
```

Complétez ce tableau en vous aidant de la sortie :

| Composant | Sur quel(s) nœud(s) ? | Combien d'instances ? |
|---|---|---|
| etcd | | |
| kube-apiserver | | |
| kube-scheduler | | |
| kube-proxy | | |
| calico-node | | |
| coredns | | |

> 💬 *Réponse — vu en correction collective avec le formateur.*

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi `kube-proxy` tourne-t-il sur **tous** les nœuds alors que `kube-scheduler` n'est que sur le control-plane ?

---

## 05 · Le dashboard Kubernetes — ⏱ 10 min

**🖥️ Terminal**

```bash
minikube dashboard --url &
```

**✅ Résultat attendu** : une URL du type `http://127.0.0.1:41235/api/v1/namespaces/kubernetes-dashboard/services/http:kubernetes-dashboard:/proxy/`

- **VM avec interface graphique** : ouvrez cette URL dans le navigateur de la VM.
- **VM sans interface graphique** : depuis **votre poste**, ouvrez un tunnel SSH vers le port affiché, puis ouvrez l'URL en local :

```bash
# sur VOTRE POSTE (remplacez 41235 par le port affiché)
ssh -L 41235:127.0.0.1:41235 utilisateur@IP-VM
```

Explorez :

1. Sélecteur de **namespace** en haut → choisissez `kube-system` : vous retrouvez les pods de l'étape 04.
2. Menu **Nodes** : cliquez sur `minikube-m02` → capacité CPU/RAM, pods qui y tournent.
3. Revenez au namespace `default`.

---

## 06 · Première application… à la souris — ⏱ 8 min

Dans le dashboard, cliquez sur **➕** (en haut à droite) → onglet **Créer à partir d'un formulaire** (*Create from form*) :

| Champ | Valeur |
|---|---|
| App name | `hello` |
| Container image | `nginx:1.27-alpine` |
| Number of pods | `3` |
| Service | `None` |

Cliquez sur **Deploy**. Les 3 pods passent au vert en quelques secondes.

Vérifiez en ligne de commande :

**🖥️ Terminal**

```bash
kubectl get deployments
kubectl get pods -o wide
```

**✅ Résultat attendu** : 3 pods `hello-xxxxx` en `Running`, **répartis sur plusieurs nœuds** par le scheduler.

```text
NAME                     READY   STATUS    NODE
hello-7c9d8b6f5d-4hq2x   1/1     Running   minikube-m02
hello-7c9d8b6f5d-8kz7w   1/1     Running   minikube-m03
hello-7c9d8b6f5d-tn5v1   1/1     Running   minikube
```

---

## 07 · L'auto-réparation (self-healing) — ⏱ 5 min

Supprimons un pod « par accident » :

**🖥️ Terminal 2 — surveillance en direct**

```bash
kubectl get pods -w
```

**🖥️ Terminal 1 — suppression d'un pod**

```bash
kubectl delete $(kubectl get pods -o name | grep hello | head -1)
```

**✅ Résultat attendu** : un pod passe en `Terminating` et **immédiatement** un nouveau pod `ContainerCreating` → `Running` apparaît.

```mermaid
flowchart LR
    V["📝 État voulu (etcd)<br/>hello : 3 pods"] --> C{"controller-manager<br/>compare"}
    R["👀 État réel<br/>hello : 2 pods"] --> C
    C -->|"il en manque 1"| A["➕ crée un pod"]
    A --> S["scheduler<br/>choisit un nœud"] --> K["kubelet<br/>lance le conteneur"]
```

> [!NOTE]
> C'est le cœur de Kubernetes : la **boucle de réconciliation**. Vous déclarez un **état voulu** (« 3 pods »),
> et des contrôleurs travaillent en permanence pour que **l'état réel** y corresponde.

> [!IMPORTANT]
> **🏁 Checkpoint** — Avec Docker Compose et `restart: unless-stopped`, que se serait-il passé si l'on avait **supprimé**
> le conteneur (et non simplement fait planter son processus) ?

Arrêtez la surveillance (`Ctrl+C` dans le terminal 2), puis supprimez l'application :

```bash
kubectl delete deployment hello
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Arrêtez le cluster, vérifiez que les conteneurs Docker des nœuds sont arrêtés, puis redémarrez-le.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Listez les addons Minikube activés et désactivés.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Quelle quantité de CPU et de mémoire chaque nœud déclare-t-il comme **allouable** ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Un cluster = un **control plane** (apiserver, etcd, scheduler, controller-manager) + des **workers** (kubelet, kube-proxy, runtime).
- Tout passe par l'**API server** ; l'état du cluster est stocké dans **etcd**.
- Minikube (driver docker) : chaque nœud est un **conteneur** de la VM.
- Kubernetes compare en permanence **état voulu** et **état réel** : c'est la **réconciliation** → auto-réparation.
- Le dashboard est pratique pour **voir** ; en pratique on travaille avec **kubectl** et des fichiers YAML.
