# LAB-10 — Premières commandes kubectl, API, namespaces et RBAC

> **Jour 2 · ⏱ 60 min · Niveau ★★☆**

## 🎯 Objectifs

- Comprendre comment `kubectl` trouve et s'authentifie auprès du cluster (**kubeconfig**, **contextes**).
- Constater que `kubectl` n'est qu'un **client de l'API REST** de Kubernetes.
- Découvrir les ressources disponibles (`api-resources`, `explain`) et les **formats de sortie**.
- Créer, inspecter, déboguer et supprimer un premier pod.
- Organiser le cluster en **namespaces** et contrôler les accès avec **RBAC**.

---

## 🧠 Le concept en 3 minutes

### kubectl parle à l'API

```mermaid
flowchart LR
    K["⌨️ kubectl get pods"] -->|"lit"| CFG["📄 ~/.kube/config<br/>où ? qui ? quel namespace ?"]
    K -->|"HTTPS GET /api/v1/namespaces/default/pods"| API["kube-apiserver"]
    API -->|"1. authentification : qui es-tu ?"| A1{ }
    A1 -->|"2. autorisation RBAC : as-tu le droit ?"| A2{ }
    A2 -->|"3. lecture"| E[(etcd)]
    E --> API -->|"JSON"| K -->|"tableau lisible"| T["🖥️ écran"]
```

### Le fichier kubeconfig

```mermaid
flowchart TB
    subgraph KC["~/.kube/config"]
        CL["clusters:<br/>• minikube → https://192.168.49.2:8443"]
        US["users:<br/>• minikube (certificat)<br/>• lecteur (jeton)"]
        CT["contexts:<br/>• minikube = cluster minikube + user minikube + ns default<br/>• lecteur-dev = cluster minikube + user lecteur + ns dev"]
        CC["current-context: minikube"]
    end
    CT --> CL
    CT --> US
```

> 🔑 **Analogie** : le kubeconfig est votre **trousseau de clés**. Un *cluster* est un bâtiment, un *user* est un badge,
> un **contexte** est la combinaison « ce bâtiment + ce badge + cet étage (namespace) ». `use-context` = choisir la clé.

### Namespaces et RBAC

- Un **namespace** est un **dossier logique** dans le cluster : il sépare les équipes ou les environnements (`dev`, `prod`).
- **RBAC** (*Role-Based Access Control*) répond à la question : *qui* peut faire *quoi* sur *quelles ressources* ?

```mermaid
flowchart LR
    S["👤 Sujet<br/>User / Group /<br/>ServiceAccount"] --- RB["🔗 RoleBinding<br/>(le lien)"] --- R["📜 Role<br/>verbes : get, list, watch<br/>ressources : pods"]
```

---

## 01 · Le kubeconfig et les contextes — ⏱ 5 min

**🖥️ Terminal**

```bash
kubectl config view --minify
kubectl config get-contexts
kubectl config current-context
```

**✅ Résultat attendu**

```text
CURRENT   NAME       CLUSTER    AUTHINFO   NAMESPACE
*         minikube   minikube   minikube   default
```

> [!NOTE]
> `minikube start` a rempli ce fichier pour vous. Sur un cluster managé (AKS, EKS, GKE), c'est une commande comme
> `az aks get-credentials` qui ajoute un nouveau cluster, un user et un contexte.

---

## 02 · kubectl n'est qu'un client HTTP — ⏱ 8 min

Augmentez la verbosité pour voir les requêtes envoyées :

**🖥️ Terminal**

```bash
kubectl get nodes -v=6 2>&1 | grep -E "GET|Response"
```

**✅ Résultat attendu** : une ligne qui contient la méthode **`GET`**, l'URL **`https://192.168.49.2:8443/api/v1/nodes?limit=500`**
et le code **`200 OK`** (la mise en forme exacte varie selon la version de kubectl).

```text
... "Response" verb="GET" url="https://192.168.49.2:8443/api/v1/nodes?limit=500" status="200 OK" milliseconds=8
```

Interrogeons l'API **sans kubectl**, avec `curl`. `kubectl proxy` ouvre un accès local déjà authentifié :

**🖥️ Terminal 2**

```bash
kubectl proxy --port=8001
```

**🖥️ Terminal 1**

```bash
curl -s localhost:8001/version
curl -s localhost:8001/api/v1/namespaces/kube-system/pods | jq -r '.items[].metadata.name'
curl -s localhost:8001/apis | jq -r '.groups[].name' | head
```

**✅ Résultat attendu** : la version du cluster, la liste des pods système, puis des groupes d'API (`apps`, `batch`, `networking.k8s.io`…).

> [!TIP]
> Le dashboard, Helm, ArgoCD, Terraform… **tous** les outils Kubernetes utilisent cette même API.
> Apprendre l'API, c'est apprendre Kubernetes, quel que soit l'outil.

Arrêtez le proxy (`Ctrl+C` dans le terminal 2).

---

## 03 · Découvrir les ressources — ⏱ 7 min

**🖥️ Terminal**

```bash
kubectl api-resources | head -25
kubectl api-resources --namespaced=false | head
```

**✅ Résultat attendu** (extrait)

```text
NAME          SHORTNAMES   APIVERSION   NAMESPACED   KIND
configmaps    cm           v1           true         ConfigMap
namespaces    ns           v1           false        Namespace
nodes         no           v1           false        Node
pods          po           v1           true         Pod
services      svc          v1           true         Service
deployments   deploy       apps/v1      true         Deployment
```

> [!TIP]
> Les **noms courts** font gagner du temps : `kubectl get po`, `kubectl get svc`, `kubectl get deploy`, `kubectl get ns`.
> Avec l'alias installé, `k get po` suffit.

`kubectl explain` est la **documentation intégrée** :

```bash
kubectl explain pod
kubectl explain pod.spec.containers.image
kubectl explain deployment.spec --recursive | head -30
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Un *Node* appartient-il à un namespace ? Et un *Pod* ? Où trouvez-vous la réponse ?

---

## 04 · Un premier pod : créer, inspecter, déboguer — ⏱ 12 min

### Créer

**🖥️ Terminal**

```bash
kubectl run web --image=nginx:1.27-alpine --port=80
kubectl get pods
kubectl get pods -o wide
```

**✅ Résultat attendu** : `web   1/1   Running` sur un des nœuds, avec une IP du réseau Calico (`10.244.x.x`).

### Les formats de sortie

```bash
kubectl get pod web -o yaml | head -40          # la ressource complète (voulu + réel)
kubectl get pod web -o jsonpath='{.status.podIP}{"\n"}'
kubectl get pod web -o custom-columns=NOM:.metadata.name,NOEUD:.spec.nodeName,IP:.status.podIP
```

> [!NOTE]
> Dans le YAML, repérez les deux grandes parties : **`spec`** = ce que vous avez **demandé** (état voulu) ;
> **`status`** = ce que Kubernetes **constate** (état réel). On retrouvera cette structure dans **tous** les objets.

### Les 4 commandes de débogage

```bash
kubectl describe pod web          # ① détails + ÉVÉNEMENTS (en bas) : toujours commencer par là
kubectl logs web                  # ② journaux du conteneur
kubectl exec -it web -- sh        # ③ shell dans le conteneur (tapez exit pour sortir)
kubectl get events --sort-by=.lastTimestamp | tail   # ④ événements du namespace
```

**✅ Résultat attendu** pour `describe` (en bas) :

```text
Events:
  Type    Reason     Age   From               Message
  ----    ------     ----  ----               -------
  Normal  Scheduled  60s   default-scheduler  Successfully assigned default/web to minikube-m03
  Normal  Pulling    59s   kubelet            Pulling image "nginx:1.27-alpine"
  Normal  Pulled     55s   kubelet            Successfully pulled image ...
  Normal  Created    55s   kubelet            Created container web
  Normal  Started    55s   kubelet            Started container web
```

Lisez ces événements : ce sont **exactement** les étapes de l'architecture (scheduler → kubelet → runtime).

### Accéder au pod depuis la VM

```bash
kubectl port-forward pod/web 8080:80 &
sleep 1 && curl -s localhost:8080 | grep title
kill %1
```

**✅ Résultat attendu** : `<title>Welcome to nginx!</title>`

> [!WARNING]
> `port-forward` est un outil de **débogage** (un tunnel temporaire). Pour exposer réellement une application, on utilise
> un **Service** (LAB-15).

### Générer du YAML sans rien créer

```bash
kubectl run web2 --image=nginx:1.27-alpine --dry-run=client -o yaml
kubectl delete pod web
```

> [!TIP]
> `--dry-run=client -o yaml` est l'astuce n°1 pour **démarrer un fichier YAML** sans le taper entièrement. On s'en servira demain.

---

## 05 · Les namespaces — ⏱ 8 min

**🖥️ Terminal**

```bash
kubectl get namespaces
kubectl create namespace dev
kubectl create namespace prod

kubectl run app --image=nginx:1.27-alpine -n dev
kubectl run app --image=nginx:1.27-alpine -n prod     # même nom, autre namespace : aucun conflit
kubectl get pods                    # namespace "default" : rien
kubectl get pods -n dev
kubectl get pods -A                 # TOUS les namespaces
```

**✅ Résultat attendu** : deux pods `app`, l'un dans `dev`, l'autre dans `prod`.

Travailler par défaut dans `dev` :

```bash
kubectl config set-context --current --namespace=dev
kubectl get pods                    # affiche maintenant le pod de dev
kubectl config get-contexts         # la colonne NAMESPACE indique dev
kubectl config set-context --current --namespace=default    # on revient
```

> [!WARNING]
> Erreur classique : « mon pod a disparu ! » … alors qu'il est simplement dans un autre namespace.
> Réflexe : `kubectl get pods -A | grep <nom>`.

---

## 06 · RBAC : un compte en lecture seule — ⏱ 15 min

Objectif : créer une identité `lecteur` qui peut **lire** les pods du namespace `dev`, mais **rien modifier**, et **rien voir** dans `prod`.

**📄 Fichier : `rbac-lecteur.yaml`**

```yaml
# 1. L'identité : un compte de service dans le namespace dev
apiVersion: v1
kind: ServiceAccount
metadata:
  name: lecteur
  namespace: dev
---
# 2. Les permissions : lire les pods et leurs logs, dans dev uniquement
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

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab10 && cd ~/labs/lab10
nano rbac-lecteur.yaml
kubectl apply -f rbac-lecteur.yaml
```

**✅ Résultat attendu**

```text
serviceaccount/lecteur created
role.rbac.authorization.k8s.io/lecture-pods created
rolebinding.rbac.authorization.k8s.io/lecteur-lit-les-pods created
```

### Tester les droits sans changer d'identité

```bash
SA=system:serviceaccount:dev:lecteur
kubectl auth can-i list pods   -n dev  --as $SA     # yes
kubectl auth can-i delete pods -n dev  --as $SA     # no
kubectl auth can-i list pods   -n prod --as $SA     # no
kubectl auth can-i list secrets -n dev --as $SA     # no
```

### Utiliser vraiment cette identité (nouveau contexte)

```bash
TOKEN=$(kubectl create token lecteur -n dev --duration=2h)
kubectl config set-credentials lecteur --token="$TOKEN"
kubectl config set-context lecteur-dev --cluster=minikube --user=lecteur --namespace=dev
kubectl config get-contexts
kubectl config use-context lecteur-dev

kubectl get pods                       # ✅ autorisé
kubectl delete pod app                 # ❌ interdit
kubectl get pods -n prod               # ❌ interdit
```

**✅ Résultat attendu**

```text
NAME   READY   STATUS    RESTARTS   AGE
app    1/1     Running   0          10m
Error from server (Forbidden): pods "app" is forbidden: User "system:serviceaccount:dev:lecteur" cannot delete resource "pods" in API group "" in the namespace "dev"
Error from server (Forbidden): pods is forbidden: User "system:serviceaccount:dev:lecteur" cannot list resource "pods" in API group "" in the namespace "prod"
```

**Revenez impérativement à votre contexte administrateur :**

```bash
kubectl config use-context minikube
kubectl get nodes
```

> [!NOTE]
> - **Role / RoleBinding** : valables dans **un** namespace. **ClusterRole / ClusterRoleBinding** : valables dans tout le cluster.
> - Kubernetes fournit des ClusterRoles prêts à l'emploi : `view`, `edit`, `admin`, `cluster-admin`.
> - Principe du **moindre privilège** : ne donner que les droits strictement nécessaires.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pour permettre à `lecteur` de **voir aussi les Services** de `dev`, quel objet modifiez-vous et comment ?

---

## ⭐ 07 · Bonus — Naviguer entre plusieurs clusters — ⏱ 5 min

> [!WARNING]
> Ce bonus démarre un 2ᵉ cluster (1 nœud, 1,5 Go). Ne le faites que si `free -h` indique au moins 2 Go disponibles.

```bash
minikube start -p cluster2 --nodes=1 --memory=1536 --driver=docker
kubectl config get-contexts                     # 2 clusters : minikube et cluster2
kubectl --context cluster2 get nodes            # interroger l'autre cluster sans basculer
kubectl config use-context minikube
minikube delete -p cluster2
```

---

## 🧹 Nettoyage

```bash
kubectl delete namespace prod       # supprime le namespace ET tout ce qu'il contient
kubectl delete pod app -n dev
kubectl config delete-context lecteur-dev
kubectl config delete-user lecteur
# On garde le namespace dev et le RBAC pour l'exercice 1
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Autorisez `lecteur` à **lister les Services** de `dev`, puis vérifiez avec `auth can-i`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Donnez au compte `lecteur` le ClusterRole prédéfini **`view`** dans le namespace `dev` (une seule commande).

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Affichez, pour chaque pod de `kube-system`, son nom et son image, avec `jsonpath` et une boucle `range`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 4** — Supprimez le namespace `dev` et vérifiez que le ServiceAccount, le Role et le RoleBinding ont disparu.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- `kubectl` lit le **kubeconfig** (clusters, users, **contextes**) et appelle l'**API REST** de Kubernetes.
- Découvrir : `api-resources`, `explain`. Afficher : `-o wide | yaml | jsonpath`.
- Déboguer : **`describe`** (événements) → **`logs`** → **`exec`** → **`get events`**.
- **Namespace** = séparation logique ; `-n`, `-A`, `set-context --current --namespace`.
- **RBAC** : Sujet ← **RoleBinding** → **Role** (verbes × ressources) ; tester avec `kubectl auth can-i --as`.
