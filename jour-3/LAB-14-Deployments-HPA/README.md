# LAB-14 — ReplicaSets, Deployments, scaling et autoscaling (HPA)

> **Jour 3 · ⏱ 50 min (+ 10 min ⭐ bonus) · Niveau ★★☆**

## 🎯 Objectifs

- Comprendre le rôle du **ReplicaSet** : maintenir **N copies** d'un pod.
- Déployer l'API TaskFlow avec un **Deployment** (l'objet que l'on utilise au quotidien).
- Mettre à l'échelle **manuellement** (`kubectl scale`, `apply`) puis **automatiquement** avec le **HorizontalPodAutoscaler**.
- ⭐ Découvrir les cousins du Deployment : **DaemonSet** et **StatefulSet**.

---

## 🧠 Le concept en 3 minutes

### Qui gère qui ?

```mermaid
flowchart TB
    D["📋 Deployment 'api-demo'<br/>gère les VERSIONS<br/>(mises à jour, rollback)"] --> RS1["🔁 ReplicaSet v1<br/>garantit le NOMBRE<br/>replicas: 3"]
    D -.-> RS0["🔁 ReplicaSet v0<br/>(ancienne version, 0 replica,<br/>gardé pour le rollback)"]
    RS1 --> P1["🫛 Pod"] & P2["🫛 Pod"] & P3["🫛 Pod"]
```

| Objet | Responsabilité | L'utilise-t-on directement ? |
|---|---|---|
| **Pod** | faire tourner des conteneurs | rarement (tests) |
| **ReplicaSet** | maintenir **N pods identiques** en vie | presque jamais |
| **Deployment** | gérer des ReplicaSets successifs = **versions** | ✅ **toujours**, pour les applications stateless |

> 👨‍🍳 **Analogie** : le **ReplicaSet** est un chef de rang qui veille à ce qu'il y ait **toujours 3 serveurs** en salle.
> Le **Deployment** est le **directeur** : quand on change d'uniforme (nouvelle version), il fait arriver une nouvelle équipe
> et repartir l'ancienne, progressivement.

### L'autoscaling horizontal (HPA)

```mermaid
flowchart LR
    MS["📊 metrics-server<br/>CPU des pods"] --> HPA{"🎚️ HPA<br/>cible : 50 % de la request CPU"}
    HPA -->|"moyenne > 50 %"| UP["➕ augmente replicas"]
    HPA -->|"moyenne < 50 %"| DOWN["➖ diminue replicas<br/>(après une fenêtre de stabilisation)"]
    UP & DOWN --> D["Deployment"]
```

Formule : `replicas souhaités = arrondi_sup( replicas actuels × utilisation actuelle / utilisation cible )`
Exemple : 2 pods à 150 % pour une cible de 50 % → 2 × 150 / 50 = **6 pods**.

> [!NOTE]
> Le HPA calcule le pourcentage **par rapport à la request CPU**. **Sans `requests.cpu`, pas d'autoscaling** sur la CPU.

---

## 01 · Le ReplicaSet : N copies, toujours — ⏱ 10 min

**📄 Fichier : `replicaset.yaml`**

```yaml
apiVersion: apps/v1
kind: ReplicaSet
metadata:
  name: web-rs
spec:
  replicas: 3
  selector:                 # QUELS pods je surveille…
    matchLabels:
      app: web-rs
  template:                 # …et le MODÈLE pour en créer
    metadata:
      labels:
        app: web-rs         # ⚠️ doit correspondre au selector
    spec:
      containers:
        - name: nginx
          image: nginx:1.27-alpine
```

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab14 && cd ~/labs/lab14
nano replicaset.yaml
kubectl apply -f replicaset.yaml
kubectl get rs,pods -l app=web-rs
```

**✅ Résultat attendu** : `DESIRED 3  CURRENT 3  READY 3` et 3 pods `web-rs-xxxxx`.

Supprimez un pod : il est remplacé.

```bash
kubectl delete $(kubectl get pods -l app=web-rs -o name | head -1)
kubectl get pods -l app=web-rs
```

### L'expérience du label

Le ReplicaSet compte les pods **par leur label**, pas par leur nom. Retirons un pod de son « troupeau » :

```bash
POD=$(kubectl get pods -l app=web-rs -o name | head -1)
kubectl label $POD app=orphelin --overwrite
kubectl get pods -L app
```

**✅ Résultat attendu** : **4 pods** — le pod relabellisé `orphelin` vit toujours, mais le ReplicaSet ne le compte plus,
alors il en a créé un nouveau pour revenir à 3.

```text
NAME           READY   STATUS    AGE   APP
web-rs-4hq2x   1/1     Running   2m    orphelin
web-rs-8kz7w   1/1     Running   2m    web-rs
web-rs-tn5v1   1/1     Running   2m    web-rs
web-rs-zp9q4   1/1     Running   3s    web-rs
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Que se passe-t-il si vous remettez le label `app=web-rs` sur le pod orphelin ? Essayez !

```bash
kubectl delete rs web-rs
kubectl delete pods -l app=orphelin
```

---

## 02 · Charger les images TaskFlow dans le cluster — ⏱ 4 min

Les images `taskflow-api:v1` et `v2` existent dans le Docker **de la VM** (LAB-03 et LAB-08), mais pas dans les **nœuds** Minikube.
On les y copie :

```mermaid
flowchart LR
    V["🖥️ Docker de la VM<br/>taskflow-api:v1, v2"] -->|"minikube image load"| N1["nœud minikube"] & N2["nœud m02"] & N3["nœud m03"]
```

**🖥️ Terminal**

```bash
docker images taskflow-api
minikube image load taskflow-api:v1
minikube image load taskflow-api:v2
minikube image ls | grep taskflow
```

**✅ Résultat attendu** : `docker.io/library/taskflow-api:v1` et `:v2` apparaissent.

> [!TIP]
> Il vous manque la v2 ? Reconstruisez-la : `cd ~/labs/lab07 && sed -i 's/^APP_VERSION=.*/APP_VERSION=v2/' .env && docker compose build api`.
> En entreprise, on ne fait pas `image load` : les nœuds **tirent** les images d'un **registry** (Docker Hub, Harbor, ACR, ECR…).

---

## 03 · Le Deployment de l'API — ⏱ 8 min

**📄 Fichier : `deployment-api.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-demo
  labels:
    app: api-demo
spec:
  replicas: 2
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
          imagePullPolicy: IfNotPresent    # utiliser l'image chargée, ne pas la chercher sur Internet
          ports:
            - containerPort: 5000
          env:
            - name: APP_VERSION
              value: "v1"
          resources:
            requests:
              cpu: 100m                    # indispensable pour le HPA
              memory: 64Mi
            limits:
              cpu: 500m
              memory: 256Mi
          readinessProbe:
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 5
```

> [!NOTE]
> Ici, on n'a ni base de données ni cache : on utilise `/api/health` pour la readiness. Les routes `/api/info` et
> `/api/stress` fonctionnent sans dépendance. L'application complète sera déployée au LAB-19.

**🖥️ Terminal**

```bash
nano deployment-api.yaml
kubectl apply -f deployment-api.yaml
kubectl get deploy,rs,pods -l app=api-demo -o wide
```

**✅ Résultat attendu** : 1 Deployment, 1 ReplicaSet (`api-demo-<hash>`), 2 pods `api-demo-<hash>-<id>` sur des nœuds différents.

```text
NAME                       READY   UP-TO-DATE   AVAILABLE
deployment.apps/api-demo   2/2     2            2

NAME                                  DESIRED   CURRENT   READY
replicaset.apps/api-demo-6d8f7b9c5d   2         2         2
```

> [!TIP]
> Observez la **chaîne de noms** : `api-demo` (Deployment) → `api-demo-6d8f7b9c5d` (ReplicaSet) → `api-demo-6d8f7b9c5d-x2k9l` (Pod).
> Le hash identifie la **version du modèle** de pod.

Exposons ces pods derrière **une adresse stable**, pour pouvoir les appeler (les Services sont détaillés au LAB-15) :

```bash
kubectl expose deployment api-demo --port=5000
kubectl run client --rm -it --image=busybox:1.36 --restart=Never -- \
  sh -c 'for i in 1 2 3 4 5 6; do wget -qO- http://api-demo:5000/api/info; echo; done'
```

**✅ Résultat attendu** : les `hostname` alternent entre les 2 pods — le trafic est **réparti**.

---

## 04 · Scaling manuel — ⏱ 6 min

**Méthode impérative** (rapide, pour un test ou une urgence) :

```bash
kubectl scale deployment api-demo --replicas=5
kubectl get pods -l app=api-demo -o wide
```

**✅ Résultat attendu** : 5 pods, répartis sur les 3 nœuds.

**Méthode déclarative** (la bonne pratique : le fichier reste la source de vérité) :

```bash
sed -i 's/replicas: 2/replicas: 3/' deployment-api.yaml
kubectl apply -f deployment-api.yaml
kubectl get deploy api-demo
```

**✅ Résultat attendu** : `READY 3/3` — 2 pods ont été supprimés.

> [!WARNING]
> Mélanger les deux méthodes crée des surprises : un `kubectl scale` à 5 est **écrasé** au prochain `kubectl apply` du fichier.
> En équipe, le fichier (dans Git) fait foi.

---

## 05 · Autoscaling avec le HPA — ⏱ 15 min

Vérifiez que les métriques sont disponibles :

```bash
kubectl top pods -l app=api-demo
```

**📄 Fichier : `hpa-api.yaml`**

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: api-demo
spec:
  scaleTargetRef:                 # QUI mettre à l'échelle
    apiVersion: apps/v1
    kind: Deployment
    name: api-demo
  minReplicas: 2
  maxReplicas: 6
  metrics:                        # SUR QUEL critère
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 50  # 50 % de la request (100m) = 50m par pod
  behavior:
    scaleDown:
      stabilizationWindowSeconds: 30   # (défaut 300 s) raccourci pour la formation
```

**🖥️ Terminal 1**

```bash
nano hpa-api.yaml
kubectl apply -f hpa-api.yaml
kubectl get hpa api-demo
```

**✅ Résultat attendu** (après ~30 s) : `TARGETS cpu: 1%/50%`, `REPLICAS 3` puis `2` (le minimum, puisqu'il n'y a pas de charge).

**🖥️ Terminal 2** — surveillance

```bash
kubectl get hpa api-demo -w
```

**🖥️ Terminal 3** — générateur de charge (la route `/api/stress` consomme de la CPU)

```bash
kubectl run charge --image=busybox:1.36 --restart=Never -- \
  sh -c 'while true; do wget -qO- http://api-demo:5000/api/stress > /dev/null; done'
```

**✅ Résultat attendu** dans le terminal 2, en 1 à 2 minutes :

```text
NAME       REFERENCE             TARGETS          MINPODS   MAXPODS   REPLICAS
api-demo   Deployment/api-demo   cpu: 2%/50%      2         6         2
api-demo   Deployment/api-demo   cpu: 248%/50%    2         6         2
api-demo   Deployment/api-demo   cpu: 248%/50%    2         6         6
api-demo   Deployment/api-demo   cpu: 85%/50%     2         6         6
```

```bash
kubectl get pods -l app=api-demo          # 6 pods
kubectl describe hpa api-demo | tail -5   # les décisions du HPA
```

Arrêtez la charge et observez la **redescente** (≈ 1 minute grâce à la fenêtre de 30 s) :

```bash
kubectl delete pod charge
```

**✅ Résultat attendu** : `REPLICAS` redescend à `2`.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi le HPA ne descend-il pas **immédiatement** quand la charge s'arrête ?
> Qu'arriverait-il avec un trafic en « dents de scie » sans cette fenêtre de stabilisation ?

> [!TIP]
> Optimiser l'autoscaling : des **requests réalistes** (mesurées avec `kubectl top`), une **readiness probe** (les nouveaux pods ne
> reçoivent du trafic qu'une fois prêts), un **maxReplicas** compatible avec la capacité du cluster.

---

## ⭐ 06 · Bonus — DaemonSet et StatefulSet — ⏱ 10 min

### DaemonSet : un pod par nœud

```bash
kubectl get daemonsets -n kube-system
```

**✅ Résultat attendu** : `kube-proxy` et `calico-node` avec `DESIRED 3` — un par nœud. Usage typique : agents de logs, de supervision, réseau.

### StatefulSet : des pods avec une identité stable

**📄 Fichier : `statefulset.yaml`**

```yaml
apiVersion: apps/v1
kind: StatefulSet
metadata:
  name: bdd
spec:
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
          command: ["sh", "-c", "echo \"Je suis $(hostname)\"; sleep 3600"]
```

```bash
kubectl apply -f statefulset.yaml
kubectl get pods -l app=bdd -w        # Ctrl+C quand les 3 sont Running
kubectl delete pod bdd-1
kubectl get pods -l app=bdd
kubectl delete -f statefulset.yaml
```

**✅ Résultat attendu** : les pods s'appellent `bdd-0`, `bdd-1`, `bdd-2`, créés **dans l'ordre** ; `bdd-1` supprimé revient avec **le même nom**.

| | Deployment | StatefulSet | DaemonSet |
|---|---|---|---|
| Noms des pods | aléatoires | **ordonnés et stables** (`-0`, `-1`…) | un par nœud |
| Stockage | partagé ou aucun | **un volume par pod** (volumeClaimTemplates) | souvent hostPath |
| Usage | API, web (stateless) | bases de données, Kafka, Elasticsearch | agents système |

---

## 🧹 Nettoyage

```bash
kubectl delete hpa api-demo
# On GARDE le Deployment et le Service api-demo pour le LAB-15 et le LAB-16
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Créez le HPA en **une seule commande impérative** (cible 60 %, de 2 à 8 pods).

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Supprimez les `resources.requests` du Deployment, réappliquez, recréez le HPA : que montre la colonne `TARGETS` ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Calculez : 3 pods consomment en moyenne 180m de CPU, request = 100m, cible = 60 %. Combien de pods le HPA va-t-il demander ?

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **ReplicaSet** = N pods identiques, comptés **par label** ; **Deployment** = gère les ReplicaSets successifs (versions).
- Chaîne de noms : `deploy` → `deploy-<hash>` (RS) → `deploy-<hash>-<id>` (Pod).
- Scaling : `kubectl scale` (impératif) ou `replicas:` + `apply` (déclaratif, **recommandé**).
- **HPA** : besoin de **metrics-server** et de **requests CPU** ; fenêtre de stabilisation pour éviter le yo-yo.
- **DaemonSet** = un pod par nœud ; **StatefulSet** = identité et stockage stables.
