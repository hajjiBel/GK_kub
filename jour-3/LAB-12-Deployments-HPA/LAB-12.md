<h1 align="center">LAB 12 — ReplicaSets, Deployments, scaling et autoscaling</h1>

<p align="center"><em>Ne plus gérer des Pods un par un : déclarer combien il en faut, et laisser Kubernetes les maintenir et les multiplier selon la charge.</em></p>

<p align="center"><b>Belgacem Hajji</b> · Consultant-formateur DevOps &amp; Cloud</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer le rôle du **ReplicaSet** et de son **sélecteur** ;
- déployer l'API TaskFlow avec un **Deployment** ;
- mettre à l'échelle **manuellement**, puis **automatiquement** avec un **HorizontalPodAutoscaler** ;
- citer les cousins du Deployment : **DaemonSet** et **StatefulSet**.

---

## 1. Mise en situation

L'API TaskFlow doit tourner en **plusieurs exemplaires** pour supporter la charge et survivre à la perte d'un Pod. Le
lundi matin, la charge triple ; la nuit, elle est quasi nulle. L'équipe veut que le nombre de Pods **suive la charge**
automatiquement, dans des limites raisonnables.

| Besoin | Objet Kubernetes |
|---|---|
| Toujours N exemplaires identiques | ReplicaSet (géré par un Deployment) |
| Décrire l'application et ses versions | Deployment |
| Adapter N à la charge | HorizontalPodAutoscaler (HPA) |


---

## 2. Notions théoriques

### 2.1 Qui gère qui ?

Un **ReplicaSet** maintient en vie un nombre de Pods identiques, qu'il reconnaît par leur **label**. Un **Deployment**
gère des ReplicaSets successifs : un par version de l'application, ce qui permet les mises à jour et les retours
arrière (LAB 16).

![Un Deployment, ses ReplicaSets et ses Pods](img/lab14-deploy-rs.svg)

| Objet | Responsabilité | L'utilise-t-on directement ? |
|---|---|---|
| Pod | faire tourner des conteneurs | rarement (tests) |
| ReplicaSet | maintenir N Pods identiques | presque jamais |
| Deployment | gérer les versions via des ReplicaSets | ✅ toujours, pour une application **stateless** |

La chaîne des noms trahit cette hiérarchie : `api-demo` (Deployment) → `api-demo-6d8f7b9c5d` (ReplicaSet) →
`api-demo-6d8f7b9c5d-x2k9l` (Pod). Le suffixe du ReplicaSet identifie la **version du modèle** de Pod.

### 2.2 L'autoscaling horizontal

Le **HPA** lit la consommation CPU des Pods (fournie par metrics-server) et ajuste le champ `replicas` du Deployment
pour atteindre un **pourcentage cible de la request CPU**. Sans `requests.cpu`, il n'a pas de base de calcul.

![Boucle de l'autoscaling horizontal](img/lab14-hpa.svg)

| Réglage | Rôle |
|---|---|
| `minReplicas` / `maxReplicas` | bornes du nombre de Pods |
| `averageUtilization` | cible, en % de la request CPU |
| `behavior.scaleDown.stabilizationWindowSeconds` | délai avant de réduire (évite l'effet « yo-yo ») |

---

## 3. Énoncé

1. Créez un ReplicaSet de 3 Pods et observez son auto-réparation.
2. Montrez que le ReplicaSet compte les Pods par leur label.
3. Construisez la v2 de l'API, puis chargez les images TaskFlow dans les nœuds.
4. Déployez l'API avec un Deployment de 2 replicas, et observez la répartition des requêtes.
5. Mettez à l'échelle de façon impérative puis déclarative.
6. Configurez un HPA et provoquez une montée en charge.
7. (Bonus) Observez un DaemonSet et un StatefulSet.

---

## 4. Réalisation pas à pas

### Étape 1 — Le ReplicaSet : N copies, toujours

Un ReplicaSet contient un **sélecteur** (quels Pods je surveille) et un **modèle** (`template`, comment en créer).
Le label du modèle doit correspondre au sélecteur ; sinon l'API refuse l'objet. Dès qu'un Pod manque, le ReplicaSet en
crée un nouveau à partir du modèle.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`replicaset.yaml`](manifestes/replicaset.yaml)

```yaml
# ReplicaSet : maintient en permanence 3 Pods Nginx identiques.
# Il compare sans cesse le nombre de Pods voulus au nombre de Pods qu'il trouve.

apiVersion: apps/v1
kind: ReplicaSet

metadata:
  name: web-rs

spec:
  # État voulu : le nombre de Pods à maintenir.
  replicas: 3
  # QUELS Pods le ReplicaSet compte : ceux qui portent le label app=web-rs.
  selector:
    matchLabels:
      app: web-rs
  # Le MODÈLE utilisé pour créer les Pods manquants.
  template:
    metadata:
      # Doit correspondre au sélecteur, sinon les Pods créés ne seraient pas comptés.
      labels:
        app: web-rs
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Préparer le dossier du lab et copier les manifestes
mkdir -p ~/labs/lab14 && cd ~/labs/lab14
cp ~/Kub_participant/jour-3/LAB-14-Deployments-HPA/manifestes/*.yaml .

# 2. Créer le ReplicaSet, puis lister ses Pods
kubectl apply -f replicaset.yaml
kubectl get rs,pods -l app=web-rs

# 3. Supprimer un Pod, puis lister à nouveau
kubectl delete $(kubectl get pods -l app=web-rs -o name | head -1)
kubectl get pods -l app=web-rs
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                     DESIRED   CURRENT   READY   AGE
replicaset.apps/web-rs   3         3         3       6s
pod "web-rs-4hq2x" deleted
NAME           READY   STATUS    RESTARTS   AGE
web-rs-8kz7w   1/1     Running   0          20s
web-rs-tn5v1   1/1     Running   0          20s
web-rs-zp9q4   1/1     Running   0          2s       ← remplaçant
```

### Étape 2 — Le sélecteur commande

Le ReplicaSet ne connaît pas ses Pods par leur nom : il **compte** les Pods qui correspondent à son sélecteur. Changer
le label d'un Pod le fait donc sortir du « troupeau ». Les équipes s'en servent pour isoler un Pod défaillant et
l'étudier, pendant qu'un remplaçant prend le relais.

> [!IMPORTANT]
> 🔮 **Prédiction** — On remplace le label `app=web-rs` d'un Pod par `app=orphelin`. Combien de Pods existeront ensuite ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Choisir un Pod du ReplicaSet
POD=$(kubectl get pods -l app=web-rs -o name | head -1)

# Remplacer son label app par orphelin, puis lister les Pods
kubectl label $POD app=orphelin --overwrite
kubectl get pods -L app
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME           READY   STATUS    RESTARTS   AGE   APP
web-rs-8kz7w   1/1     Running   0          2m    orphelin
web-rs-tn5v1   1/1     Running   0          2m    web-rs
web-rs-zp9q4   1/1     Running   0          1m    web-rs
web-rs-m4n8b   1/1     Running   0          3s    web-rs
```

🔍 **Lecture du résultat**

- ✅ 4 Pods : l'orphelin vit toujours, mais le ReplicaSet ne le compte plus et en a créé un nouveau.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer le ReplicaSet et le Pod orphelin
kubectl delete rs web-rs && kubectl delete pods -l app=orphelin
```

### Étape 3 — Construire la v2 et charger les images dans le cluster

La v1 de l'API a été construite au LAB 03. Construisez d'abord la **v2** : le même code, avec un champ `message`
en plus dans `/api/info`. Elle servira aux mises à jour des LAB 14, 16 et 19.

Les images `taskflow-api` existent dans le Docker **de la VM**, pas dans les **nœuds** Minikube, qui ont chacun leur
propre runtime. `minikube image load` les copie dans tous les nœuds. En entreprise, les nœuds **tirent** les images d'un
registry (Docker Hub, Harbor, ACR, ECR…).

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Construire la v2 de l'API : même code, avec un champ message en plus
cp -rT ~/Kub_participant/app-fil-rouge/api ~/labs/lab14/api-v2
sed -i 's/app="taskflow-api",/app="taskflow-api", message="Nouveauté de la v2 !",/' ~/labs/lab14/api-v2/app.py
docker build -q -t taskflow-api:v2 ~/labs/lab14/api-v2

# 2. Lister les images taskflow-api de la VM
docker images taskflow-api

# 3. Copier les versions v1 et v2 dans les nœuds
minikube image load taskflow-api:v1
minikube image load taskflow-api:v2

# 4. Vérifier les images présentes dans le cluster
minikube image ls | grep taskflow
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
docker.io/library/taskflow-api:v2
docker.io/library/taskflow-api:v1
```

### Étape 4 — Le Deployment de l'API

Le Deployment décrit l'API : 2 replicas, l'image v1 (`imagePullPolicy: IfNotPresent` : utiliser l'image chargée), des
**requests** et **limits** (LAB 12) et une readiness probe. Sans base ni cache, on utilise `/api/health`. On l'expose
ensuite derrière un **Service**, une adresse stable qui répartit le trafic entre les Pods (détaillé au LAB 15).

📄 $\color{#8250df}{\textsf{Fichier}}$ [`deployment-api.yaml`](manifestes/deployment-api.yaml)

```yaml
# Deployment de l'API : 2 Pods identiques, mis à jour progressivement à chaque changement.
# Le Deployment crée un ReplicaSet, qui crée à son tour les Pods.

apiVersion: apps/v1
kind: Deployment

metadata:
  name: api-demo
  labels:
    app: api-demo

spec:
  replicas: 2
  # Les Pods gérés sont ceux du modèle : même label des deux côtés.
  selector:
    matchLabels:
      app: api-demo
  template:
    metadata:
      labels:
        app: api-demo
    spec:
      containers:
        - name: api
          image: taskflow-api:v1
          # Utiliser l'image déjà chargée dans les nœuds (minikube image load).
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 5000
          env:
            - name: APP_VERSION
              value: "v1"
          # requests.cpu est indispensable pour le HPA : il calcule l'utilisation
          # en pourcentage de cette réservation.
          resources:
            requests:
              cpu: 100m
              memory: 64Mi
            limits:
              cpu: 500m
              memory: 256Mi
          # Un Pod ne reçoit du trafic qu'une fois que /api/health répond.
          readinessProbe:
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 5
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Deployment et attendre la fin du déploiement
kubectl apply -f deployment-api.yaml
kubectl rollout status deployment api-demo

# 2. Afficher le Deployment, son ReplicaSet et ses Pods
kubectl get deploy,rs,pods -l app=api-demo -o wide

# 3. Exposer le Deployment par un Service sur le port 5000
kubectl expose deployment api-demo --port=5000

# 4. Appeler le Service quatre fois depuis un Pod temporaire
kubectl run client --rm -i --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4; do wget -qO- http://api-demo:5000/api/info; echo; done'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
deployment "api-demo" successfully rolled out
NAME                       READY   UP-TO-DATE   AVAILABLE
deployment.apps/api-demo   2/2     2            2
NAME                                  DESIRED   CURRENT   READY
replicaset.apps/api-demo-6d8f7b9c5d   2         2         2
NAME                            READY   STATUS    NODE
pod/api-demo-6d8f7b9c5d-x2k9l   1/1     Running   minikube-m02
pod/api-demo-6d8f7b9c5d-p8zt4   1/1     Running   minikube-m03
{"app":"taskflow-api","hostname":"api-demo-6d8f7b9c5d-x2k9l",…}
{"app":"taskflow-api","hostname":"api-demo-6d8f7b9c5d-p8zt4",…}
…
```

🔍 **Lecture du résultat**

- ✅ Les `hostname` alternent : le Service **répartit** le trafic entre les deux Pods.
- ℹ️ `visits` vaut `null` : pas de Redis ici. L'application complète sera déployée au LAB 19.

### Étape 5 — Scaling manuel

On peut changer le nombre de replicas de façon **impérative** (`kubectl scale`, pratique en urgence) ou **déclarative**
(modifier `replicas` dans le fichier puis `apply`). En équipe, le fichier versionné dans Git **fait foi**.

> [!IMPORTANT]
> 🔮 **Prédiction** — Après `kubectl scale --replicas=5`, on applique le fichier qui contient `replicas: 3`. Combien de
> Pods restera-t-il ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Passer à 5 réplicas en impératif, puis lister les Pods
kubectl scale deployment api-demo --replicas=5
kubectl get pods -l app=api-demo -o wide

# 2. Mettre replicas: 3 dans le manifeste, puis l'appliquer
sed -i 's/replicas: 2/replicas: 3/' deployment-api.yaml
kubectl apply -f deployment-api.yaml

# 3. Afficher le nombre de réplicas du Deployment
kubectl get deploy api-demo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
(5 Pods répartis sur les 3 nœuds)
deployment.apps/api-demo configured
NAME       READY   UP-TO-DATE   AVAILABLE
api-demo   3/3     3            3
```

🔍 **Lecture du résultat**

- ⚠️ Le `scale` à 5 a été **écrasé** par le fichier : mélanger les deux méthodes crée des surprises.

### Étape 6 — Autoscaling avec le HPA

Le HPA vise ici 50 % de la request CPU (100m), soit 50m par Pod en moyenne, entre 2 et 6 Pods. La route
`/api/stress` consomme de la CPU pendant 0,5 s : un Pod qui la reçoit en boucle dépasse largement la cible. La fenêtre
de stabilisation est raccourcie à 30 s pour la formation (300 s par défaut).

📄 $\color{#8250df}{\textsf{Fichier}}$ [`hpa-api.yaml`](manifestes/hpa-api.yaml)

```yaml
# HorizontalPodAutoscaler : ajuste le nombre de réplicas de l'API selon sa charge CPU.
# Les mesures viennent de metrics-server, toutes les 15 secondes environ.

apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler

metadata:
  name: api-demo

spec:
  # QUI mettre à l'échelle : le Deployment api-demo.
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: api-demo
  # Bornes : jamais moins de 2 Pods, jamais plus de 6.
  minReplicas: 2
  maxReplicas: 6
  # SUR QUEL critère : 50 % d'utilisation CPU en moyenne, par rapport à la request (100m).
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50
  # Délai d'observation avant de réduire : 30 s pour le lab (5 min par défaut).
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Sous charge, jusqu'à combien de Pods le HPA montera-t-il ? Après l'arrêt de la charge, redescendra-t-il
> immédiatement ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer l'autoscaler, puis afficher la consommation des Pods
kubectl apply -f hpa-api.yaml
kubectl top pods -l app=api-demo

# 2. Terminal 2 : surveiller l'autoscaler (laisser tourner)
kubectl get hpa api-demo -w

# 3. Terminal 1 : générer de la charge sur l'API
kubectl run charge --image=busybox:1.36 --restart=Never -- \
  sh -c 'while true; do wget -qO- http://api-demo:5000/api/stress > /dev/null; done'

# 4. Compter les Pods après 2 minutes de charge
sleep 120 && kubectl get pods -l app=api-demo

# 5. Arrêter la charge, puis observer la redescente dans le terminal 2
kubectl delete pod charge
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME       REFERENCE             TARGETS         MINPODS   MAXPODS   REPLICAS
api-demo   Deployment/api-demo   cpu: 2%/50%     2         6         2
api-demo   Deployment/api-demo   cpu: 248%/50%   2         6         2
api-demo   Deployment/api-demo   cpu: 248%/50%   2         6         6
api-demo   Deployment/api-demo   cpu: 85%/50%    2         6         6
api-demo   Deployment/api-demo   cpu: 1%/50%     2         6         2     ← ≈ 1 min après l'arrêt
```

🔍 **Lecture du résultat**

- ✅ Le HPA monte jusqu'à **6** (son maximum), puis redescend à **2** après la fenêtre de stabilisation.
- ℹ️ Au départ, le HPA réduit de 3 à 2 Pods : son minimum suffit sans charge.

> [!WARNING]
> Le HPA ajoute des **Pods**, pas des **nœuds** : au-delà de la capacité du cluster, les nouveaux Pods restent
> `Pending`. Sur un cloud, c'est le rôle du *Cluster Autoscaler*.

### ⭐ Étape 7 — (Bonus) DaemonSet et StatefulSet

Deux autres contrôleurs reposent sur la même réconciliation. Un **DaemonSet** place **un Pod par nœud** (agents réseau,
journaux, supervision). Un **StatefulSet** donne à ses Pods une **identité stable** : noms ordonnés (`-0`, `-1`…) et un
volume par Pod, pour les bases de données.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`statefulset.yaml`](manifestes/statefulset.yaml)

```yaml
# StatefulSet : 3 Pods qui ont chacun une identité stable (bdd-0, bdd-1, bdd-2).
# Ils sont créés dans l'ordre et gardent leur nom s'ils sont recréés.

apiVersion: apps/v1
kind: StatefulSet

metadata:
  name: bdd

spec:
  # Service « headless » qui donne un nom DNS stable à chaque Pod.
  serviceName: bdd
  replicas: 3
  selector:
    matchLabels: { app: bdd }
  template:
    metadata:
      labels: { app: bdd }
    spec:
      containers:
        - name: c
          image: busybox:1.36
          # Chaque Pod affiche son nom d'hôte, qui est aussi son identité.
          command: ["sh", "-c", "echo \"Je suis $(hostname)\"; sleep 3600"]
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Lister les DaemonSets du système
kubectl get daemonsets -n kube-system

# 2. Créer le StatefulSet et suivre ses Pods (Ctrl+C quand les 3 sont Running)
kubectl apply -f statefulset.yaml
kubectl get pods -l app=bdd -w

# 3. Supprimer bdd-1, puis lister les Pods
kubectl delete pod bdd-1 && kubectl get pods -l app=bdd

# 4. Supprimer le StatefulSet
kubectl delete -f statefulset.yaml
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME          DESIRED   CURRENT   READY   NODE SELECTOR
calico-node   3         3         3       kubernetes.io/os=linux
kube-proxy    3         3         3       kubernetes.io/os=linux
bdd-0   1/1   Running   …      ← créés dans l'ordre : 0, puis 1, puis 2
bdd-1   1/1   Running   …      ← recréé avec le MÊME nom
bdd-2   1/1   Running   …
```

| | Deployment | StatefulSet | DaemonSet |
|---|---|---|---|
| Noms des Pods | aléatoires | ordonnés et stables | un par nœud |
| Stockage | partagé ou aucun | un volume par Pod | souvent `hostPath` |
| Usage | API, web (stateless) | bases de données, Kafka | agents système |

---

## 5. Exercice

### 5.1 Mission de diagnostic

Le fichier [`mission-deploy.yaml`](manifestes/mission-deploy.yaml) contient trois objets livrés par un collègue.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Déployer les objets de la mission, puis observer les symptômes
kubectl apply -f mission-deploy.yaml
kubectl get deploy,hpa -l mission=lab14
```

| Objet | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| Deployment `mission-front` | | | | | |
| Deployment `mission-back` | | | | | |
| HPA `mission-back` | | | | | |

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Recréez le HPA de `api-demo` en **une commande** impérative : cible 60 %, de 2 à 8 Pods |
| E2 | Calculez : 3 Pods consomment en moyenne 180m, request = 100m, cible = 60 %. Combien de Pods le HPA demande-t-il ? |
| E3 | Passez `api-demo` en image `taskflow-api:v2` avec `kubectl set image` : combien de ReplicaSets voyez-vous ensuite ? |

**Questions**

1. Pourquoi le label du modèle doit-il correspondre au sélecteur ?
2. Pourquoi n'utilise-t-on presque jamais un ReplicaSet directement ?
3. Que se passe-t-il si un Deployment n'a pas de `requests.cpu` et qu'on lui associe un HPA ?
4. À quoi sert la fenêtre de stabilisation ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer l'autoscaler et les objets de la mission
kubectl delete hpa api-demo --ignore-not-found
kubectl delete -f mission-deploy.yaml --ignore-not-found
```

> [!NOTE]
> Gardez le Deployment et le Service `api-demo` : ils servent aux LAB 15 et 16.

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| ReplicaSet | N Pods identiques, comptés **par label** |
| Deployment | gère des ReplicaSets successifs (versions) ; l'objet du quotidien |
| Scaling | `kubectl scale` (impératif) ou `replicas:` + `apply` (déclaratif, recommandé) |
| HPA | besoin de **metrics-server** et de **requests CPU** ; fenêtre de stabilisation contre le yo-yo |
| DaemonSet · StatefulSet | un Pod par nœud · identité et stockage stables |
