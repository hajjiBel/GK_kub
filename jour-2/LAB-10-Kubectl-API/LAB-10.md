<h1 align="center">LAB 10 — kubectl, l'API, les namespaces et RBAC</h1>

<p align="center"><em>Comprendre à qui parle kubectl, avec quelle identité, dans quel espace, et avec quels droits.</em></p>

<p align="center"><b>Jour 2</b> · ⏱ 60 min · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer comment `kubectl` trouve le cluster et s'y authentifie (**kubeconfig**, **contextes**) ;
- montrer que `kubectl` n'est qu'un **client de l'API REST** de Kubernetes ;
- découvrir les ressources (`api-resources`, `explain`) et choisir un **format de sortie** ;
- créer, inspecter et déboguer un premier Pod ;
- organiser le cluster en **namespaces** et contrôler les accès avec **RBAC**.

---

## 1. Mise en situation

Le cluster est prêt (LAB 09). Plusieurs équipes vont le partager : les développeurs de TaskFlow travailleront dans un
espace `dev`, la production dans un espace `prod`. Un stagiaire de l'équipe support doit pouvoir **consulter** les Pods
de `dev` pour aider au diagnostic, **sans** pouvoir rien modifier ni voir la production.

| Besoin | Mécanisme Kubernetes |
|---|---|
| Savoir à quel cluster on parle, et en tant que qui | kubeconfig et contextes |
| Séparer les équipes et les environnements | namespaces |
| Donner un accès en lecture seule, limité à `dev` | RBAC : ServiceAccount, Role, RoleBinding |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube du LAB 09 démarré. Travaillez dans `~/labs/lab10`. L'alias `k` = `kubectl` est disponible.

---

## 2. Notions théoriques

### 2.1 Le trajet d'une commande kubectl

`kubectl` lit son fichier de configuration, envoie une requête **HTTPS** à l'API server, qui **authentifie**
l'utilisateur, vérifie ses **droits** (RBAC), puis lit ou écrit dans etcd. La réponse JSON est mise en forme par kubectl.

![Trajet d'une requête kubectl](img/lab10-requete-api.svg)

### 2.2 Le kubeconfig et les contextes

Le fichier `~/.kube/config` contient des **clusters** (adresses), des **users** (certificats, jetons) et des
**contextes**. Un contexte associe un cluster, un user et un namespace par défaut ; le **contexte courant** est celui
qu'utilise kubectl.

![Structure du kubeconfig](img/lab10-kubeconfig.svg)

### 2.3 Spec et status

Tout objet Kubernetes a deux grandes parties : `spec`, ce que vous **demandez** (état voulu), et `status`, ce que
Kubernetes **constate** (état réel).

| Format de sortie | Usage |
|---|---|
| `-o wide` | colonnes supplémentaires (nœud, IP) |
| `-o yaml` / `-o json` | l'objet complet, `spec` et `status` |
| `-o jsonpath='{…}'` | extraire un champ précis, pour un script |
| `-o custom-columns=…` | composer son propre tableau |

### 2.4 Namespaces et RBAC

Un **namespace** est un dossier logique : deux objets de même nom peuvent coexister dans deux namespaces. **RBAC**
(*Role-Based Access Control*) définit **qui** peut faire **quoi** sur **quelles** ressources.

![Les trois objets RBAC](img/lab10-rbac.svg)

| Objet | Rôle | Portée |
|---|---|---|
| ServiceAccount | identité d'une application ou d'un outil | namespace |
| Role / ClusterRole | liste de permissions : verbes × ressources | namespace / cluster |
| RoleBinding / ClusterRoleBinding | attribue un rôle à un sujet | namespace / cluster |

---

## 3. Énoncé

1. Identifiez votre contexte courant.
2. Observez les requêtes HTTP envoyées par kubectl et interrogez l'API avec `curl`.
3. Découvrez les types de ressources et leur documentation intégrée.
4. Créez un Pod et affichez-le dans plusieurs formats.
5. Déboguez-le avec les quatre commandes de diagnostic et générez du YAML.
6. Créez les namespaces `dev` et `prod` et travaillez dans `dev` par défaut.
7. Créez une identité en lecture seule sur les Pods de `dev`, et testez-la.

---

## 4. Réalisation pas à pas

### Étape 1 — Le kubeconfig et les contextes

`minikube start` a rempli `~/.kube/config` avec un cluster, un user et un contexte nommés `minikube`. Avant toute
commande sensible, un réflexe professionnel : vérifier **où** l'on se trouve.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab10 && cd ~/labs/lab10
kubectl config get-contexts
kubectl config current-context
kubectl config view --minify | head -20
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
CURRENT   NAME       CLUSTER    AUTHINFO   NAMESPACE
*         minikube   minikube   minikube   default
minikube
apiVersion: v1
clusters:
- cluster:
    certificate-authority: /home/…/.minikube/ca.crt
    server: https://192.168.49.2:8443
…
```

> [!NOTE]
> Sur un cluster managé, une commande comme `az aks get-credentials` ajoute un cluster, un user et un contexte à ce même
> fichier.

### Étape 2 — kubectl n'est qu'un client HTTP

L'option `-v=6` affiche les requêtes HTTP envoyées par kubectl. `kubectl proxy` ouvre ensuite un accès local **déjà
authentifié** à l'API : on peut l'interroger avec `curl`, comme le font le dashboard, Helm ou Terraform.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl get nodes -v=6 2>&1 | grep -E "GET|Response" | head -2

# Terminal 2 : un accès local à l'API (laisser tourner)
kubectl proxy --port=8001

# Terminal 1
curl -s localhost:8001/version | grep gitVersion
curl -s localhost:8001/api/v1/namespaces/kube-system/pods | jq -r '.items[].metadata.name' | head -4
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
… "Response" verb="GET" url="https://192.168.49.2:8443/api/v1/nodes?limit=500" status="200 OK" milliseconds=8
  "gitVersion": "v1.3x.x",
calico-kube-controllers-…
calico-node-4kx2p
coredns-7db6d8ff4d-x2k9l
etcd-minikube
```

🔍 **Lecture du résultat**

- ✅ `kubectl get nodes` = `GET /api/v1/nodes` : toute commande est une requête REST.
- ℹ️ La mise en forme exacte du journal `-v=6` varie selon la version de kubectl.

Arrêtez le proxy (`Ctrl+C` dans le terminal 2).

### Étape 3 — Découvrir les ressources

`kubectl api-resources` liste tous les types d'objets connus du cluster, avec leur **nom court** et la colonne
`NAMESPACED` qui indique s'ils appartiennent à un namespace. `kubectl explain` est la documentation intégrée de chaque
champ.

> [!IMPORTANT]
> 🔮 **Prédiction** — Un **Node** appartient-il à un namespace ? Et un **Pod** ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl api-resources | grep -E "^NAME|^pods |^nodes |^namespaces |^services |^deployments "
kubectl explain pod.spec.containers.image
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME          SHORTNAMES   APIVERSION   NAMESPACED   KIND
namespaces    ns           v1           false        Namespace
nodes         no           v1           false        Node
pods          po           v1           true         Pod
services      svc          v1           true         Service
deployments   deploy       apps/v1      true         Deployment
KIND:       Pod
FIELD:      image <string>
DESCRIPTION:
    Container image name. More info: https://kubernetes.io/docs/concepts/containers/images …
```

> [!TIP]
> Les noms courts font gagner du temps : `kubectl get po`, `kubectl get svc`, `kubectl get deploy`, `kubectl get ns`.

### Étape 4 — Un premier Pod et les formats de sortie

Le **Pod** est la plus petite unité que Kubernetes exécute (LAB 11). `kubectl run` en crée un de façon impérative.
On l'affiche ensuite sous plusieurs formes : chacune répond à un besoin différent.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl run web --image=nginx:1.27-alpine --port=80
kubectl get pods -o wide
kubectl get pod web -o jsonpath='{.status.podIP}{"\n"}'
kubectl get pod web -o custom-columns=NOM:.metadata.name,NOEUD:.spec.nodeName,IP:.status.podIP
kubectl get pod web -o yaml | grep -E "^(spec|status):"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod/web created
NAME   READY   STATUS    RESTARTS   AGE   IP             NODE
web    1/1     Running   0          6s    10.244.2.5     minikube-m03
10.244.2.5
NOM   NOEUD          IP
web   minikube-m03   10.244.2.5
spec:
status:
```

🔍 **Lecture du résultat**

- ✅ Le Pod a une IP du réseau Calico (`10.244.x.x`) et tourne sur un nœud choisi par le scheduler.
- ℹ️ Le YAML complet contient `spec` (ce que vous avez demandé) et `status` (ce que Kubernetes constate).

### Étape 5 — Déboguer un Pod

Quatre commandes couvrent l'essentiel du diagnostic. `describe` affiche les **événements** de l'objet : on y lit les
étapes de l'architecture (scheduler, kubelet, runtime). `port-forward` ouvre un **tunnel temporaire** de débogage vers le
Pod. Enfin, `--dry-run=client -o yaml` génère un manifeste sans rien créer : le meilleur point de départ d'un fichier YAML.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl describe pod web | tail -7                   # ① événements
kubectl logs web | tail -2                           # ② journaux
kubectl exec web -- nginx -v                         # ③ commande dans le conteneur
kubectl get events --sort-by=.lastTimestamp | tail -3 # ④ événements du namespace
kubectl port-forward pod/web 8080:80 >/dev/null & sleep 1
curl -s localhost:8080 | grep title ; kill %1
kubectl run web2 --image=nginx:1.27-alpine --dry-run=client -o yaml
kubectl delete pod web
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
  Normal  Scheduled  60s  default-scheduler  Successfully assigned default/web to minikube-m03
  Normal  Pulled     58s  kubelet            Container image "nginx:1.27-alpine" already present on machine
  Normal  Created    58s  kubelet            Created container web
  Normal  Started    58s  kubelet            Started container web
nginx version: nginx/1.27.x
<title>Welcome to nginx!</title>
apiVersion: v1
kind: Pod
metadata:
  labels:
    run: web2
  name: web2
spec:
  containers:
  - image: nginx:1.27-alpine
    name: web2
```

🔍 **Lecture du résultat**

- ✅ Les événements racontent le cycle : `Scheduled` (scheduler) → `Pulled`, `Created`, `Started` (kubelet).

> [!WARNING]
> `port-forward` est un outil de **débogage**. Pour exposer réellement une application, on utilise un **Service** (LAB 15).

### Étape 6 — Les namespaces

Un namespace sépare des équipes ou des environnements. Les noms ne doivent être uniques **qu'à l'intérieur** d'un
namespace. Sans option `-n`, kubectl travaille dans le namespace du contexte courant (`default`).

> [!IMPORTANT]
> 🔮 **Prédiction** — On crée un Pod `app` dans `dev` et un autre `app` dans `prod`. Y aura-t-il un conflit de noms ?
> Que montrera `kubectl get pods` sans option ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl create namespace dev
kubectl create namespace prod
kubectl run app --image=nginx:1.27-alpine -n dev
kubectl run app --image=nginx:1.27-alpine -n prod
kubectl get pods
kubectl get pods -A | grep -E "NAMESPACE|app"
kubectl config set-context --current --namespace=dev
kubectl get pods
kubectl config set-context --current --namespace=default
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
No resources found in default namespace.
NAMESPACE   NAME   READY   STATUS    RESTARTS   AGE
dev         app    1/1     Running   0          10s
prod        app    1/1     Running   0          9s
NAME   READY   STATUS    RESTARTS   AGE
app    1/1     Running   0          15s
```

🔍 **Lecture du résultat**

- ✅ Deux Pods `app`, aucun conflit : ils vivent dans des namespaces différents.
- ⚠️ `default` est vide : « mon Pod a disparu ! » signifie souvent « il est dans un autre namespace ».

### Étape 7 — RBAC : un compte en lecture seule

On crée trois objets dans `dev` : l'**identité** (ServiceAccount `lecteur`), les **permissions** (Role `lecture-pods` :
lire les Pods et leurs journaux) et le **lien** entre les deux (RoleBinding). `kubectl auth can-i --as` teste les droits
d'une identité sans changer de contexte ; puis on crée un vrai contexte qui utilise cette identité.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`rbac-lecteur.yaml`](manifestes/rbac-lecteur.yaml)

```yaml
# 1. L'identité : un compte de service dans le namespace dev
apiVersion: v1
kind: ServiceAccount
metadata:
  name: lecteur
  namespace: dev
---
# 2. Les permissions : lire les Pods et leurs journaux, dans dev uniquement
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: lecture-pods
  namespace: dev
rules:
  - apiGroups: [""]                 # "" = groupe principal (pods, services, configmaps…)
    resources: ["pods", "pods/log"]
    verbs: ["get", "list", "watch"]
---
# 3. Le lien entre l'identité et les permissions
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: lecteur-lit-les-pods
  namespace: dev
subjects:
  - kind: ServiceAccount
    name: lecteur
    namespace: dev
roleRef:
  kind: Role
  name: lecture-pods
  apiGroup: rbac.authorization.k8s.io
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Le compte `lecteur` pourra-t-il : lister les Pods de `dev` ? en supprimer un ? lister les Pods de
> `prod` ? lire les Secrets de `dev` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f rbac-lecteur.yaml
SA=system:serviceaccount:dev:lecteur
kubectl auth can-i list pods    -n dev  --as $SA
kubectl auth can-i delete pods  -n dev  --as $SA
kubectl auth can-i list pods    -n prod --as $SA
kubectl auth can-i list secrets -n dev  --as $SA
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
serviceaccount/lecteur created
role.rbac.authorization.k8s.io/lecture-pods created
rolebinding.rbac.authorization.k8s.io/lecteur-lit-les-pods created
yes
no
no
no
```

Utilisons maintenant réellement cette identité, avec un jeton et un nouveau contexte :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
TOKEN=$(kubectl create token lecteur -n dev --duration=2h)
kubectl config set-credentials lecteur --token="$TOKEN"
kubectl config set-context lecteur-dev --cluster=minikube --user=lecteur --namespace=dev
kubectl config use-context lecteur-dev
kubectl get pods
kubectl delete pod app
kubectl config use-context minikube          # ⚠️ revenir au contexte administrateur
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Switched to context "lecteur-dev".
NAME   READY   STATUS    RESTARTS   AGE
app    1/1     Running   0          10m
Error from server (Forbidden): pods "app" is forbidden: User "system:serviceaccount:dev:lecteur" cannot delete resource "pods" in API group "" in the namespace "dev"
Switched to context "minikube".
```

🔍 **Lecture du résultat**

- ✅ Lecture autorisée, suppression refusée : le **moindre privilège** est respecté.

> [!NOTE]
> Kubernetes fournit des ClusterRoles prêts à l'emploi : `view`, `edit`, `admin`, `cluster-admin`. On peut les
> attribuer dans un seul namespace avec un RoleBinding.

### ⭐ Étape 8 — (Bonus) Naviguer entre plusieurs clusters

Un kubeconfig peut contenir plusieurs clusters : on bascule de l'un à l'autre en changeant de contexte, ou on vise un
cluster ponctuellement avec `--context`. Ne faites ce bonus que si `free -h` indique au moins 2 Go disponibles.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
minikube start -p cluster2 --nodes=1 --memory=1536 --driver=docker
kubectl config get-contexts
kubectl --context cluster2 get nodes
kubectl config use-context minikube && minikube delete -p cluster2
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

| Incident | Comment le reproduire | Symptôme signalé |
|---|---|---|
| I1 | `kubectl config set-context --current --namespace=prod`, puis `kubectl get pod app` et `kubectl get pods -n kube-system` | « mon Pod de dev a disparu » |
| I2 | `kubectl config use-context lecteur-dev`, puis `kubectl get nodes` | « kubectl me refuse tout, je ne comprends pas » |

Pour chaque incident : symptôme exact, commande décisive (`kubectl config get-contexts`, `kubectl auth whoami`),
cause, correction et preuve. Revenez ensuite au contexte `minikube`, namespace `default`.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Autorisez `lecteur` à lister aussi les **Services** de `dev`, et prouvez-le avec `auth can-i` |
| E2 | Donnez à `lecteur` le ClusterRole prédéfini `view` dans `dev`, en **une** commande |
| E3 | Affichez, pour chaque Pod de `kube-system`, son nom et son image avec `jsonpath` et `range` |

**Questions**

1. Que contient un contexte du kubeconfig ?
2. Que se passe-t-il, dans l'ordre, quand l'API server reçoit une requête ?
3. Quelle différence entre un Role et un ClusterRole ?
4. Pourquoi `kubectl delete namespace prod` est-il une commande dangereuse ?

---

## 6. Nettoyage

> [!CAUTION]
> Supprimer un namespace supprime **tout** ce qu'il contient.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl config use-context minikube
kubectl config set-context --current --namespace=default
kubectl delete namespace dev prod
kubectl config delete-context lecteur-dev && kubectl config delete-user lecteur
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| kubeconfig | clusters + users + **contextes** ; vérifier `current-context` avant d'agir |
| API | kubectl = client REST ; authentification → autorisation (RBAC) → etcd |
| Découverte | `api-resources`, `explain` ; sorties `-o wide / yaml / jsonpath / custom-columns` |
| Diagnostic | `describe` (événements) → `logs` → `exec` → `get events` |
| Namespace | séparation logique ; `-n`, `-A`, `set-context --current --namespace` |
| RBAC | sujet ← RoleBinding → Role (verbes × ressources) ; tester avec `auth can-i --as` |
