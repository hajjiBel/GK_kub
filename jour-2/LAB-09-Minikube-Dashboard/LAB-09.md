<h1 align="center">LAB 09 — Installer un cluster Minikube et découvrir le dashboard</h1>

<p align="center"><em>Un vrai cluster Kubernetes de trois nœuds dans votre VM : retrouvez chaque composant de l'architecture et voyez Kubernetes se réparer tout seul.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 50 min · Niveau ★☆☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- démarrer un cluster Kubernetes de **3 nœuds** avec Minikube ;
- relier chaque **composant de l'architecture** à ce que l'on observe dans le cluster ;
- utiliser le **dashboard** pour déployer une première application ;
- expliquer l'**auto-réparation** par la boucle de réconciliation.

---

## 1. Mise en situation

L'équipe a choisi Kubernetes (ATELIER). Avant d'y déployer TaskFlow, chaque membre doit disposer d'un cluster
d'entraînement et savoir **ce qui tourne où**. Votre mission : monter le cluster, en faire la visite guidée, et
démontrer au responsable produit ce que Compose ne savait pas faire : **recréer** automatiquement un conteneur supprimé.

| Limite de Compose (LAB 07) | Réponse de Kubernetes |
|---|---|
| un seul serveur | un cluster de plusieurs **nœuds** |
| un conteneur supprimé n'est pas recréé | **réconciliation** permanente avec l'état voulu |
| aucun placement automatique | le **scheduler** choisit le nœud |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

VM Ubuntu (4 vCPU, 8 Go) avec Docker, `kubectl`, `minikube` et `helm` installés (`setup/02-install-k8s-tools.sh`).

---

## 2. Notions théoriques

### 2.1 L'architecture d'un cluster

Un cluster comprend un **control plane**, qui décide, et des **workers**, qui exécutent les conteneurs. Tout passe par
l'**API server** ; l'état du cluster est conservé dans **etcd**.

![Architecture d'un cluster Kubernetes](img/lab09-architecture.svg)

| Composant | Rôle | Où ? |
|---|---|---|
| `kube-apiserver` | point d'entrée unique, en HTTPS | control plane |
| `etcd` | base clé-valeur : état voulu et état réel | control plane |
| `kube-scheduler` | choisit le nœud de chaque nouveau Pod | control plane |
| `kube-controller-manager` | boucles de contrôle : compare voulu et réel, et corrige | control plane |
| `kubelet` | agent du nœud : lance et surveille les conteneurs | chaque nœud |
| `kube-proxy` | programme les règles réseau des Services | chaque nœud |
| runtime (containerd, Docker…) | exécute réellement les conteneurs | chaque nœud |

### 2.2 Minikube : un cluster dans la VM

Avec le pilote `docker`, Minikube crée **un conteneur Docker par nœud**. Dans chacun tournent un kubelet et les
conteneurs des Pods. C'est un vrai cluster, en miniature.

![Les nœuds Minikube sont des conteneurs Docker](img/lab09-minikube.svg)

### 2.3 La boucle de réconciliation

Kubernetes ne reçoit pas d'ordres du type « lance un conteneur » : on lui déclare un **état voulu** (« 3 Pods »), et
des **contrôleurs** comparent sans arrêt cet état voulu avec l'état réel, puis agissent pour combler l'écart. C'est ce
qui rend le cluster **auto-réparateur**.

![La boucle de réconciliation](img/lab09-reconciliation.svg)

---

## 3. Énoncé

1. Vérifiez les outils installés.
2. Démarrez un cluster de 3 nœuds avec Calico et les modules metrics-server, ingress et dashboard.
3. Montrez que les nœuds sont des conteneurs et entrez dans le nœud control plane.
4. Retrouvez chaque composant de l'architecture dans le namespace `kube-system`.
5. Ouvrez le dashboard.
6. Déployez une application de 3 Pods depuis le dashboard.
7. Supprimez un Pod et observez l'auto-réparation.

---

## 4. Réalisation pas à pas

### Étape 1 — Vérifier les outils

Trois outils sont nécessaires : `kubectl`, le client qui parle à l'API de n'importe quel cluster ; `minikube`, qui crée
le cluster local ; et Docker, sur lequel reposent les nœuds. Le script `check-env.sh` vérifie aussi les ressources de
la VM.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cd ~/k8s-debutant/setup
bash check-env.sh
kubectl version --client
minikube version
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
  ✔ CPU : 4
  ✔ RAM : 7 Go
  ✔ docker présent
  …
✅ Poste prêt
Client Version: v1.3x.x
minikube version: v1.3x.x
```

### Étape 2 — Démarrer le cluster

Le script `03-start-cluster.sh` crée le cluster puis active des modules complémentaires (*addons*). Le **CNI Calico**
est le plugin réseau qui relie les Pods de tous les nœuds (et appliquera les NetworkPolicies au LAB 15). Lisez le
script avant de le lancer.

| Option | Signification |
|---|---|
| `--driver=docker` | chaque nœud est un conteneur Docker |
| `--nodes=3` | 1 control plane + 2 workers |
| `--cpus=2 --memory=2048` | ressources **par nœud** |
| `--cni=calico` | plugin réseau des Pods |
| `addons enable metrics-server` | mesures CPU/mémoire (`kubectl top`, autoscaling) |
| `addons enable ingress` | contrôleur Ingress NGINX (LAB 15) |
| `addons enable dashboard` | interface web |

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
cat 03-start-cluster.sh
bash 03-start-cluster.sh                # 3 à 6 minutes la première fois
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME           STATUS   ROLES           AGE   VERSION   INTERNAL-IP
minikube       Ready    control-plane   3m    v1.3x.x   192.168.49.2
minikube-m02   Ready    worker          2m    v1.3x.x   192.168.49.3
minikube-m03   Ready    worker          1m    v1.3x.x   192.168.49.4
✅ Cluster prêt.
```

> [!WARNING]
> Un nœud reste `NotReady` ? Attendez une minute : Calico démarre. Mémoire insuffisante ? `minikube delete` puis
> `NODES=1 bash 03-start-cluster.sh` : tous les labs fonctionnent sur un seul nœud.

### Étape 3 — Les nœuds sont des conteneurs

Puisque le pilote est `docker`, chaque nœud apparaît dans `docker ps`. `minikube ssh` ouvre un shell **dans** un nœud,
comme une connexion SSH à un serveur : on y trouve le service `kubelet` et les manifestes des composants du control
plane, que le kubelet lance lui-même sous forme de Pods dits **statiques**.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Status}}'
minikube ssh -- systemctl is-active kubelet
minikube ssh -- ls /etc/kubernetes/manifests
minikube ssh -- sudo crictl ps --name kube-apiserver -o table
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAMES          IMAGE                                 STATUS
minikube-m03   gcr.io/k8s-minikube/kicbase:v0.0.4x   Up 2 minutes
minikube-m02   gcr.io/k8s-minikube/kicbase:v0.0.4x   Up 3 minutes
minikube       gcr.io/k8s-minikube/kicbase:v0.0.4x   Up 4 minutes
active
etcd.yaml  kube-apiserver.yaml  kube-controller-manager.yaml  kube-scheduler.yaml
CONTAINER       IMAGE           STATE     NAME
3fa1c2…         a1b2c3…         Running   kube-apiserver
```

🔍 **Lecture du résultat**

- ✅ Trois conteneurs `kicbase` = trois nœuds.
- ℹ️ Les composants du control plane sont eux-mêmes des conteneurs : Kubernetes se fait tourner… avec Kubernetes.

### Étape 4 — Retrouver l'architecture dans le cluster

Les composants du cluster tournent comme des Pods dans le namespace **`kube-system`**. L'option `-o wide` affiche le
nœud de chaque Pod : on vérifie ainsi la répartition prévue par l'architecture.

> [!IMPORTANT]
> 🔮 **Prédiction** — Combien d'exemplaires de `kube-proxy` allez-vous trouver ? Et de `kube-scheduler` ? Pourquoi ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl get pods -n kube-system -o wide
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                               READY   STATUS    NODE
calico-node-4kx2p                  1/1     Running   minikube
calico-node-8wq9z                  1/1     Running   minikube-m02
calico-node-q2c7d                  1/1     Running   minikube-m03
coredns-7db6d8ff4d-x2k9l           1/1     Running   minikube
etcd-minikube                      1/1     Running   minikube
kube-apiserver-minikube            1/1     Running   minikube
kube-controller-manager-minikube   1/1     Running   minikube
kube-proxy-6tz4n                   1/1     Running   minikube-m02
kube-proxy-q8v7c                   1/1     Running   minikube-m03
kube-proxy-z5r2w                   1/1     Running   minikube
kube-scheduler-minikube            1/1     Running   minikube
metrics-server-…                   1/1     Running   minikube-m02
```

Complétez le tableau à partir de la sortie :

| Composant | Nœud(s) | Nombre d'exemplaires |
|---|---|---|
| etcd, apiserver, scheduler, controller-manager | | |
| kube-proxy | | |
| calico-node | | |
| coredns | | |

🔍 **Lecture du résultat**

- ✅ Le control plane (etcd, apiserver, scheduler, controller-manager) n'existe qu'une fois, sur `minikube`.
- ✅ `kube-proxy` et `calico-node` existent **sur chaque nœud** : ils configurent le réseau de leur propre nœud.

### Étape 5 — Le dashboard Kubernetes

Le dashboard est une interface web qui interroge l'API, comme `kubectl`. `minikube dashboard --url` le rend
accessible sur un port local de la VM. Si votre VM n'a pas d'interface graphique, un tunnel SSH depuis votre poste
amène ce port jusqu'à votre navigateur.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
minikube dashboard --url &
# Depuis VOTRE POSTE si la VM n'a pas de navigateur (remplacez le port) :
# ssh -L 41235:127.0.0.1:41235 utilisateur@IP-VM
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
http://127.0.0.1:41235/api/v1/namespaces/kubernetes-dashboard/services/http:kubernetes-dashboard:/proxy/
```

Explorez : le sélecteur de **namespace** (choisissez `kube-system`), le menu **Nodes** (capacité de `minikube-m02`), puis
revenez au namespace `default`.

### Étape 6 — Première application à la souris

Un **Deployment** est l'objet qui décrit une application : quelle image, combien d'exemplaires. On le crée ici depuis
le formulaire du dashboard ; il sera détaillé au LAB 14.

Dans le dashboard : **➕** (en haut à droite) → **Créer à partir d'un formulaire**.

| Champ | Valeur |
|---|---|
| App name | `hello` |
| Container image | `nginx:1.27-alpine` |
| Number of pods | `3` |
| Service | `None` |

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl get deployments
kubectl get pods -o wide
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME    READY   UP-TO-DATE   AVAILABLE   AGE
hello   3/3     3            3           20s
NAME                     READY   STATUS    NODE
hello-7c9d8b6f5d-4hq2x   1/1     Running   minikube-m02
hello-7c9d8b6f5d-8kz7w   1/1     Running   minikube-m03
hello-7c9d8b6f5d-tn5v1   1/1     Running   minikube
```

🔍 **Lecture du résultat**

- ✅ Les 3 Pods sont **répartis** sur plusieurs nœuds : c'est le scheduler qui a choisi.

### Étape 7 — L'auto-réparation

Supprimer un Pod crée un écart entre l'état voulu (3 Pods) et l'état réel (2 Pods). Le contrôleur du Deployment le
détecte immédiatement et crée un remplaçant. Observez-le en direct dans un second terminal.

> [!IMPORTANT]
> 🔮 **Prédiction** — Après la suppression d'un Pod, combien de Pods `hello` compterez-vous dans 10 secondes ? Le
> remplaçant aura-t-il le même nom ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Terminal 2 : observation en direct
kubectl get pods -w

# Terminal 1 : suppression d'un Pod
kubectl delete $(kubectl get pods -o name | grep hello | head -1)
kubectl get pods
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
hello-7c9d8b6f5d-4hq2x   1/1     Terminating         0     2m
hello-7c9d8b6f5d-p2m8r   0/1     ContainerCreating   0     0s
hello-7c9d8b6f5d-p2m8r   1/1     Running             0     2s
```

🔍 **Lecture du résultat**

- ✅ Un nouveau Pod, au **nom différent**, remplace aussitôt celui supprimé : toujours 3 Pods.
- ℹ️ Avec Compose, un conteneur **supprimé** n'était jamais recréé.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete deployment hello
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

| Incident | Comment le reproduire | Symptôme signalé |
|---|---|---|
| I1 | `minikube stop` | « kubectl ne répond plus » |
| I2 | après avoir redémarré le cluster : `kubectl cordon minikube-m02` puis `kubectl create deployment test --image=nginx:1.27-alpine --replicas=6` | « aucun Pod ne va jamais sur minikube-m02 » |

Pour chaque incident : symptôme exact, commande décisive (`minikube status`, `kubectl get nodes`, `kubectl get pods -o
wide`), cause, correction et preuve.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Listez les addons Minikube activés |
| E2 | Affichez, pour chaque nœud, le CPU et la mémoire **allouables** (une seule commande) |
| E3 | Affichez le nom de l'image de chaque Pod du namespace `kube-system` |

**Questions**

1. Pourquoi `kube-proxy` tourne-t-il sur tous les nœuds, et `kube-scheduler` sur un seul ?
2. Que contient etcd ?
3. Avec Compose et `restart: unless-stopped`, que se serait-il passé si l'on avait **supprimé** le conteneur ?
4. Qui décide sur quel nœud tourne un nouveau Pod ? Qui le démarre réellement ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete deployment hello test --ignore-not-found
kubectl uncordon minikube-m02
# Le cluster reste démarré pour la suite
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Control plane | apiserver (entrée unique), etcd (état), scheduler (placement), controllers (réconciliation) |
| Worker | kubelet (lance les conteneurs), kube-proxy (réseau des Services), runtime |
| Minikube (pilote docker) | un conteneur Docker par nœud |
| Réconciliation | état voulu comparé en permanence à l'état réel → **auto-réparation** |
| Dashboard | pratique pour **voir** ; au quotidien : `kubectl` et des fichiers YAML |
