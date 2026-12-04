<h1 align="center">LAB 12 — Maintenir TaskFlow disponible : sondes, ressources et arrêt propre</h1>

<p align="center"><em>Un Pod Running n'est pas forcément un Pod utile. Apprenez à Kubernetes quand envoyer du trafic, quand redémarrer, combien réserver et comment s'arrêter sans perdre de requêtes.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 80 min (parcours complet) ou 35 min (parcours court) · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer pourquoi un Pod `Running` peut ne recevoir **aucun** trafic, et le relier aux EndpointSlices du Service ;
- distinguer un **redémarrage de conteneur** (liveness, startup) d'une **recréation de Pod** ;
- expliquer pourquoi un Pod reste `Pending` ou se termine en `OOMKilled`, et lire sa classe **QoS** ;
- configurer un **arrêt gracieux** (preStop, SIGTERM, délai de grâce) ;
- diagnostiquer un incident avec `describe`, `logs --previous` et les EndpointSlices.

---

## 1. Mise en situation

TaskFlow tourne en production. Depuis la mise en ligne, le support a ouvert cinq tickets :

| Ticket | Symptôme signalé | Mécanisme en jeu |
|---|---|---|
| T1 | « L'API répond en erreur quand PostgreSQL redémarre. » | readiness |
| T2 | « L'API se fige parfois, il faut la relancer à la main. » | liveness |
| T3 | « Au démarrage, l'application est tuée avant d'avoir fini de charger. » | startup |
| T4 | « Un nouveau Pod reste `Pending` ; un autre est tué sans message. » | requests, limits, QoS |
| T5 | « Pendant les mises à jour, des requêtes sont perdues. » | preStop, SIGTERM |

Vous allez reproduire chaque ticket, comprendre le mécanisme, puis résoudre seul quatre incidents (exercice).

> [!TIP]
> 🔮 Avant chaque manipulation, un encadré **Prédiction** vous pose une question. **Écrivez votre
> réponse avant de lancer les commandes**, puis comparez avec le résultat. Une prédiction fausse est le moment où
> l'on apprend le plus.

### Environnement du lab

Le cluster Minikube de trois nœuds tourne dans la VM Ubuntu. L'image `taskflow-api:v1` construite au jour 1 doit
exister dans Docker (`docker images taskflow-api`). Les sorties « Résultat attendu » sont représentatives : IP,
heures et noms de Pods varient.

> [!NOTE]
> **Parcours court (35 min, planning de la formation 3 jours)** : étapes 1, 2, 3, 5 (Pod impossible) et 6, puis les
> incidents I1 et I3 de la mission ; l'étape 7 est faite en démonstration par le formateur.

---

## 2. Notions théoriques

### 2.1 Les trois sondes

`Running` signifie seulement que le processus existe. Le **kubelet** de chaque nœud exécute des **sondes** pour
savoir si l'application a fini de démarrer, si elle répond encore et si elle peut recevoir du trafic.

| Sonde | Question posée | Si elle échoue |
|---|---|---|
| `startupProbe` | Le démarrage est-il terminé ? | Conteneur redémarré une fois le budget épuisé |
| `livenessProbe` | L'application est-elle toujours vivante ? | Conteneur redémarré (même Pod, même IP) |
| `readinessProbe` | Peut-elle recevoir du trafic maintenant ? | Pod retiré du Service, **sans** redémarrage |

![Enchaînement des sondes startup, liveness et readiness](img/lab12-sondes.svg)

La readiness teste les **dépendances** (base, cache) ; la liveness teste **le processus seul** : sinon, une panne
de la base ferait redémarrer en boucle tous les Pods, sans rien réparer.

### 2.2 Readiness et Service

Un Service n'envoie des requêtes qu'aux adresses marquées `ready=true` dans ses **EndpointSlices**. Quand la
readiness échoue, l'adresse passe à `ready=false` : le Pod reste en vie, mais ne reçoit plus rien.

![Un Pod non prêt est retiré du Service](img/lab12-readiness-service.svg)

### 2.3 Requests, limits et QoS

Les **requests** sont une réservation lue par le **scheduler** pour placer le Pod ; les **limits** sont un plafond
appliqué par le **noyau** (cgroups). Leur combinaison donne la **classe QoS**, qui décide de l'ordre d'expulsion
quand un nœud manque de mémoire.

![Requests, limits et classes QoS](img/lab12-ressources.svg)

| Classe QoS | Condition |
|---|---|
| `Guaranteed` | requests = limits, en CPU **et** en mémoire, pour chaque conteneur |
| `Burstable` | au moins une request ou une limit, sans être Guaranteed |
| `BestEffort` | aucune request, aucune limit |

### 2.4 L'arrêt d'un Pod

À la suppression d'un Pod (mise à jour, scaling), le retrait du trafic et le hook `preStop` démarrent **en
parallèle** ; puis le conteneur reçoit **SIGTERM** ; s'il vit encore à la fin du délai de grâce, il reçoit **SIGKILL**.

![Séquence d'arrêt d'un Pod](img/lab12-arret.svg)

Rien ne garantit que tous les nœuds aient fini de retirer le Pod du trafic quand SIGTERM arrive : c'est pourquoi on
ajoute souvent un court `sleep` dans le `preStop`.

---

## 3. Énoncé

Dans un namespace dédié `lab12` :

1. Déployez le socle TaskFlow (PostgreSQL, Redis, un Pod client) et l'API avec une sonde readiness ; coupez
   PostgreSQL et constatez que l'API sort du Service **sans** redémarrer.
2. Simulez un blocage et observez le redémarrage du conteneur par la liveness.
3. Comparez une application lente avec et sans sonde startup.
4. Faites échouer le placement d'un Pod (`Pending`) et comparez les trois classes QoS.
5. Provoquez un `OOMKilled` et prouvez-le.
6. Observez la séquence d'arrêt d'un Pod, puis l'effet d'un délai de grâce trop court.

---

## 4. Réalisation pas à pas

### Étape 1 — Préparer l'espace de travail et le socle TaskFlow

Le fichier [`socle.yaml`](manifestes/socle.yaml) crée le namespace `lab12`, le Secret `db-secret`, PostgreSQL
(Service `db`), Redis (Service `cache`) et un Pod `client` pour tester depuis l'intérieur du cluster.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab12 && cd ~/labs/lab12
cp ~/k8s-debutant/jour-3/LAB-12-Probes-Ressources/manifestes/*.yaml .
minikube image load taskflow-api:v1                  # copie l'image dans les nœuds
kubectl apply -f socle.yaml
kubectl config set-context --current --namespace=lab12
kubectl get pods
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                     READY   STATUS    RESTARTS   AGE
cache-6c9f7d8b5-k2x9q    1/1     Running   0          20s
client                   1/1     Running   0          20s
db-5d7c8f9b6-p8zt4       1/1     Running   0          20s
```

Définissez une fonction qui affiche les adresses d'un Service et leur état :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
ep() {
  kubectl get endpointslices -l kubernetes.io/service-name="$1" \
    -o jsonpath='{range .items[*].endpoints[*]}{.addresses[0]}  ready={.conditions.ready}  terminating={.conditions.terminating}{"\n"}{end}'
}
```

> [!NOTE]
> On lit les **EndpointSlices** : l'ancien objet `Endpoints` est déprécié depuis Kubernetes 1.33
> (`kubectl get endpoints` affiche un avertissement).

### Étape 2 — Readiness : l'API sort du Service quand PostgreSQL tombe (T1)

La **readinessProbe** de l'API interroge `/api/ready`, qui renvoie 503 dès que PostgreSQL ou Redis est injoignable. Le
Service `api` ne transmet le trafic qu'aux Pods prêts : en coupant la base, on doit voir le Pod sortir des
EndpointSlices **sans** être redémarré, puis y revenir seul quand la base revient.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`api-readiness.yaml`](manifestes/api-readiness.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: api
  labels:
    app: api                                  # label visé par le Service
spec:
  containers:
    - name: api
      image: taskflow-api:v1
      imagePullPolicy: IfNotPresent           # image chargée par minikube image load
      ports:
        - containerPort: 5000
      env:
        - { name: DB_HOST, value: "db" }      # nom du Service PostgreSQL
        - { name: DB_NAME, value: "taskflow" }
        - { name: REDIS_HOST, value: "cache" }   # nom du Service Redis
        - name: DB_USER
          valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_USER } }
        - name: DB_PASSWORD
          valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_PASSWORD } }
      readinessProbe:
        httpGet:
          path: /api/ready                    # 200 si PostgreSQL ET Redis répondent, 503 sinon
          port: 5000
        periodSeconds: 5                      # un test toutes les 5 s
        timeoutSeconds: 3                     # réponse attendue en moins de 3 s
        failureThreshold: 2                   # 2 échecs consécutifs → non prêt
---
apiVersion: v1
kind: Service
metadata:
  name: api
spec:
  selector:
    app: api
  ports:
    - port: 5000
      targetPort: 5000
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f api-readiness.yaml
kubectl wait --for=condition=Ready pod/api --timeout=60s
ep api
kubectl exec client -- wget -qO- -T 3 http://api:5000/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod/api condition met
10.244.2.14  ready=true  terminating=false
{"app":"taskflow-api","hostname":"api","uptime_s":9,"version":"v1","visits":1}
```

> [!IMPORTANT]
> 🔮 **Prédiction** — On arrête PostgreSQL. Le Pod `api` va-t-il redémarrer ? Que deviendra la colonne `READY` ?
> Le Pod `client` pourra-t-il encore joindre `http://api:5000` ?

Dans un second terminal, suivez le Pod : `kubectl get pod api -n lab12 -w`. Puis coupez la base :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl scale deployment db --replicas=0
sleep 15
ep api
kubectl exec client -- wget -qO- -T 3 http://api:5000/api/info ; echo
kubectl describe pod api | grep -E "Readiness probe failed" | tail -1
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : API retirée du trafic (voulu)}}$

```text
api    1/1     Running   0          2m           ← second terminal
api    0/1     Running   0          2m10s        ← non prêt, RESTARTS reste à 0
10.244.2.14  ready=false  terminating=false
wget: can't connect to remote host (10.96.183.20): Connection refused
Warning  Unhealthy  …  Readiness probe failed: HTTP probe failed with statuscode: 503
```

🔍 **Lecture du résultat**

- ⚠️ `READY 0/1` mais `RESTARTS 0` : le Pod est retiré du trafic, **pas** redémarré.
- ❌ L'adresse passe à `ready=false` : le Service n'a plus de destination, le client est refusé.
- ✅ La cause est lisible dans les événements : `/api/ready` répond 503.

Rétablissez la base : le Pod revient de lui-même dans le Service.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl scale deployment db --replicas=1
kubectl wait --for=condition=Ready pod/api --timeout=90s
ep api
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
pod/api condition met
10.244.2.14  ready=true  terminating=false
```

> [!NOTE]
> `Connection refused` vient de **kube-proxy** : le Service n'a plus aucune adresse prête, la connexion
> est rejetée sur le nœud ; le Pod `api` n'est même pas contacté. Avec deux réplicas, le trafic serait simplement
> allé vers l'autre Pod.

### Étape 3 — Liveness : redémarrer une application figée (T2)

Le script simule une application qui se bloque au bout de 20 s : le processus tourne, mais ne répond plus.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`liveness.yaml`](manifestes/liveness.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: fige
spec:
  terminationGracePeriodSeconds: 5            # accélère l'arrêt du conteneur bloqué
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) démarrage de l'application"
          touch /tmp/healthy
          sleep 20
          echo "$(date +%T) blocage simulé : l'application ne répond plus"
          rm /tmp/healthy
          sleep 3600
      livenessProbe:
        exec:
          command: ["cat", "/tmp/healthy"]    # réussit tant que le fichier existe
        initialDelaySeconds: 5
        periodSeconds: 5
        failureThreshold: 2                   # 2 échecs consécutifs → redémarrage
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Vers quelle seconde le conteneur sera-t-il redémarré ? Le Pod gardera-t-il son nom et son IP ?
> Où retrouver le message « blocage simulé » après le redémarrage ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f liveness.yaml
kubectl get pod fige -o wide                  # notez le nom et l'IP
kubectl get pod fige -w                       # attendez RESTARTS = 1 (~40 s), puis Ctrl+C
kubectl get pod fige -o wide
kubectl describe pod fige | grep -A4 "Last State"
kubectl describe pod fige | grep -E "Unhealthy|Killing" | tail -2
kubectl logs fige --previous                  # journal du conteneur qui a été tué
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME   READY   STATUS    RESTARTS      AGE   IP
fige   1/1     Running   1 (5s ago)    45s   10.244.1.9
    Last State:     Terminated
      Reason:       Error
      Exit Code:    137
Warning  Unhealthy  …  Liveness probe failed: cat: can't open '/tmp/healthy': No such file or directory
Normal   Killing    …  Container app failed liveness probe, will be restarted
10:40:31 démarrage de l'application
10:40:51 blocage simulé : l'application ne répond plus
```

> [!NOTE]
> C'est le **conteneur** qui redémarre, pas le Pod : le nom et l'IP ne changent pas, `RESTARTS`
> augmente. Un Deployment, lui, **recrée** un Pod (nouveau nom, nouvelle IP) quand un Pod disparaît. Le code 137
> (128 + 9) indique un SIGKILL : `sh`, processus n°1 sans gestionnaire de signal, a ignoré le SIGTERM.

### Étape 4 — Startup : protéger un démarrage lent (T3)

L'application met 30 s à charger son cache ; la liveness la juge morte au bout de 10 s. On compare deux Pods
identiques, l'un sans et l'autre avec sonde startup.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`startup.yaml`](manifestes/startup.yaml)

```yaml
# Version SANS sonde startup
apiVersion: v1
kind: Pod
metadata:
  name: lent-sans-startup
  labels: { demo: startup }
spec:
  terminationGracePeriodSeconds: 2
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) chargement du cache (30 s)"
          sleep 30
          touch /tmp/started
          echo "$(date +%T) application prête"
          sleep 3600
      livenessProbe:
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 2                   # morte au bout de 10 s
---
# Version AVEC sonde startup
apiVersion: v1
kind: Pod
metadata:
  name: lent-avec-startup
  labels: { demo: startup }
spec:
  terminationGracePeriodSeconds: 2
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          echo "$(date +%T) chargement du cache (30 s)"
          sleep 30
          touch /tmp/started
          echo "$(date +%T) application prête"
          sleep 3600
      startupProbe:                           # budget : 12 × 5 s = 60 s
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 12
      livenessProbe:                          # en pause tant que la startup n'a pas réussi
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 2
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Dans 90 s, combien de redémarrages pour chaque Pod ? Lequel sera `1/1` ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f startup.yaml
kubectl get pods -l demo=startup -w           # observez 90 s, puis Ctrl+C
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                READY   STATUS             RESTARTS      AGE
lent-avec-startup   1/1     Running            0             90s
lent-sans-startup   0/1     CrashLoopBackOff   4 (15s ago)   90s
```

🔍 **Lecture du résultat**

- ✅ Avec startupProbe : la liveness attend la fin du démarrage, aucun redémarrage.
- ❌ Sans startupProbe : tué toutes les ~10 s, il ne finit jamais de démarrer.

> [!WARNING]
> `CrashLoopBackOff` n'est pas forcément un bug de l'application : ici, c'est la sonde qui tue un
> conteneur trop lent. Kubernetes espace ensuite les tentatives (10 s, 20 s, 40 s… jusqu'à 5 min).

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete -f liveness.yaml -f startup.yaml
```

### Étape 5 — Requests et QoS : un Pod qui reste Pending (T4)

Les **requests** sont une réservation : le **scheduler** ne place un Pod que sur un nœud dont la mémoire et la CPU non
encore réservées suffisent. Un Pod qui demande plus que ce qu'offre n'importe quel nœud ne peut être placé nulle part.
On comparera ensuite les trois **classes QoS** que Kubernetes déduit des requests et des limits.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-impossible.yaml`](manifestes/pod-impossible.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: pod-impossible
spec:
  containers:
    - name: app
      image: nginx:1.27-alpine
      resources:
        requests:
          memory: 10Gi                        # chaque nœud Minikube n'a qu'environ 2 Gi
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Ce Pod va-t-il être refusé par `kubectl apply`, démarrer puis être tué, ou rester en attente ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f pod-impossible.yaml
kubectl get pod pod-impossible
kubectl describe pod pod-impossible | grep -A2 Events
kubectl get nodes -o custom-columns=NOEUD:.metadata.name,RAM_ALLOUABLE:.status.allocatable.memory
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : Pod non planifiable (voulu)}}$

```text
NAME             READY   STATUS    RESTARTS   AGE
pod-impossible   0/1     Pending   0          10s
  Warning  FailedScheduling  …  0/3 nodes are available: 3 Insufficient memory. preemption: 0/3 nodes are available: 3 No preemption victims found for incoming pod.
NOEUD          RAM_ALLOUABLE
minikube       1940036Ki
minikube-m02   1940036Ki
minikube-m03   1940036Ki
```

Le **scheduler** cherche un nœud dont la mémoire **réservée** (somme des requests) laisse 10 Gi libres : aucun.
Les ressources d'un Pod ne se modifient pas avec `apply` : on corrige le fichier, on supprime et on recrée.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/memory: 10Gi .*/memory: 128Mi/' pod-impossible.yaml
kubectl delete pod pod-impossible
kubectl apply -f pod-impossible.yaml
kubectl get pod pod-impossible                # Running
```

Comparez maintenant les trois classes QoS :

📄 $\color{#8250df}{\textsf{Fichier}}$ [`qos.yaml`](manifestes/qos.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: qos-besteffort
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine                # aucune ressource déclarée
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-burstable
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 100m, memory: 64Mi } # réservation
        limits:   { cpu: 500m, memory: 128Mi }   # plafond plus haut
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-guaranteed
  labels: { demo: qos }
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 200m, memory: 128Mi }
        limits:   { cpu: 200m, memory: 128Mi }   # requests = limits
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Si le nœud manque de mémoire, dans quel ordre ces trois Pods risquent-ils d'être expulsés ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f qos.yaml
kubectl get pods -l demo=qos -o custom-columns=NOM:.metadata.name,QOS:.status.qosClass
NODE=$(kubectl get pod qos-guaranteed -o jsonpath='{.spec.nodeName}')
kubectl describe node $NODE | grep -A6 "Allocated resources"
kubectl top pods -l demo=qos
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NOM              QOS
qos-besteffort   BestEffort
qos-burstable    Burstable
qos-guaranteed   Guaranteed
  Resource           Requests     Limits
  cpu                1050m (52%)  700m (35%)
  memory             398Mi (21%)  468Mi (24%)
NAME             CPU(cores)   MEMORY(bytes)
qos-besteffort   0m           3Mi
qos-burstable    0m           3Mi
qos-guaranteed   0m           3Mi
```

> [!NOTE]
> `Allocated resources` additionne les **réservations** ; `kubectl top` montre la **consommation**
> réelle. Sous pression mémoire, le kubelet expulse d'abord les Pods qui dépassent leurs requests, puis selon leur
> priorité : en pratique BestEffort, puis Burstable, Guaranteed en dernier.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete -f pod-impossible.yaml -f qos.yaml
```

### Étape 6 — Limits : prouver un OOMKilled (T4)

Un traitement d'export alloue de la mémoire mégaoctet par mégaoctet ; sa limite est de 64 Mi.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`pod-oom.yaml`](manifestes/pod-oom.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: gourmand
spec:
  restartPolicy: Never                        # un seul arrêt, pour l'observer
  containers:
    - name: app
      image: python:3.12-alpine
      command: ["python", "-u", "-c"]         # -u : affichage immédiat
      args:
        - |
          import time
          blocs = []
          while True:
              blocs.append(bytearray(1024 * 1024))   # +1 Mo réellement alloué
              print(f"{len(blocs)} Mo alloués")
              time.sleep(0.05)
      resources:
        requests: { memory: 32Mi }
        limits:   { memory: 64Mi }            # plafond appliqué par le noyau
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Le dernier message affichera-t-il 64 Mo, plus, ou moins ? Quel code de sortie attendez-vous ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f pod-oom.yaml
kubectl get pod gourmand -w                   # Ctrl+C quand le statut ne change plus
kubectl logs gourmand | tail -2
kubectl describe pod gourmand | grep -A3 "State:"
kubectl get pod gourmand -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}{"\n"}'
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : arrêt OOMKilled (voulu)}}$

```text
gourmand   0/1     OOMKilled   0          6s
53 Mo alloués
54 Mo alloués
    State:          Terminated
      Reason:       OOMKilled
      Exit Code:    137
OOMKilled
```

🔍 **Lecture du résultat**

- ❌ Le processus est tué **avant** 64 Mo de données : la limite compte aussi l'interpréteur Python.
- ✅ La preuve est dans l'état du conteneur : `Reason: OOMKilled`, `Exit Code: 137`.

> [!WARNING]
> Le processus est tué par le noyau sans avoir le temps d'écrire : les **logs** ne disent rien de
> l'OOM. La preuve est dans le **statut** du conteneur. Dans un Deployment, on verrait `CrashLoopBackOff` avec
> `Last State: OOMKilled`.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete -f pod-oom.yaml
```

### Étape 7 — Arrêt gracieux : ne plus perdre de requêtes (T5)

L'application intercepte SIGTERM et met 5 s à finir ses requêtes ; le hook `preStop` écrit dans la sortie du
processus principal pour être visible dans `kubectl logs`.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`arret-gracieux.yaml`](manifestes/arret-gracieux.yaml)

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: gracieux
  labels: { app: gracieux }
spec:
  terminationGracePeriodSeconds: 20           # délai total avant SIGKILL, preStop compris
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - |
          trap 'echo "$(date +%T) [2] SIGTERM reçu : fin des requêtes en cours (5 s)"; sleep 5; echo "$(date +%T) [3] arrêt propre"; exit 0' TERM
          echo "$(date +%T) application démarrée"
          while true; do sleep 1; done
      lifecycle:
        preStop:                              # exécuté avant l'envoi de SIGTERM
          exec:
            command: ["sh", "-c", "echo \"$(date +%T) [1] preStop : pause de 3 s\" > /proc/1/fd/1; sleep 3"]
      readinessProbe:
        exec: { command: ["true"] }           # toujours prêt : on observera l'endpoint
        periodSeconds: 2
---
apiVersion: v1
kind: Service
metadata:
  name: gracieux
spec:
  selector: { app: gracieux }
  ports:
    - port: 80
      targetPort: 80
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Dans quel ordre apparaîtront les messages `[1]`, `[2]` et `[3]` ? La suppression prendra-t-elle
> environ 0 s, 8 s ou 20 s ?

Ouvrez trois terminaux.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Terminal 1 : déployer
kubectl apply -f arret-gracieux.yaml
kubectl wait --for=condition=Ready pod/gracieux

# Terminal 2 : suivre les journaux
kubectl logs -f gracieux -n lab12

# Terminal 3 : suivre l'endpoint
kubectl get endpointslices -n lab12 -l kubernetes.io/service-name=gracieux -w \
  -o jsonpath='{range .endpoints[*]}{.addresses[0]} ready={.conditions.ready} terminating={.conditions.terminating}{"\n"}{end}'

# Terminal 1 : supprimer, comme lors d'une mise à jour
time kubectl delete pod gracieux
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
10:52:00 application démarrée                                   ← terminal 2
10:52:31 [1] preStop : pause de 3 s
10:52:34 [2] SIGTERM reçu : fin des requêtes en cours (5 s)
10:52:39 [3] arrêt propre
10.244.1.12 ready=true terminating=false                        ← terminal 3
10.244.1.12 ready=false terminating=true
real    0m9.4s                                                  ← terminal 1
```

🔍 **Lecture du résultat**

- ✅ Ordre respecté : preStop `[1]`, SIGTERM `[2]`, arrêt propre `[3]`, en ~9 s (3 s + 5 s).
- ✅ L'adresse passe à `terminating=true` dès le début de la suppression : plus de nouveau trafic.

Recommencez avec un délai de grâce trop court :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
sed -i 's/terminationGracePeriodSeconds: 20 .*/terminationGracePeriodSeconds: 4/' arret-gracieux.yaml
kubectl apply -f arret-gracieux.yaml
kubectl wait --for=condition=Ready pod/gracieux
# Terminal 2 : kubectl logs -f gracieux -n lab12
time kubectl delete pod gracieux
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : arrêt brutal (voulu)}}$

```text
10:55:02 [1] preStop : pause de 3 s
10:55:05 [2] SIGTERM reçu : fin des requêtes en cours (5 s)
real    0m4.3s
```

Le message `[3]` n'apparaît jamais : le délai de 4 s **inclut** les 3 s du preStop, le conteneur a été tué par
SIGKILL au milieu de ses requêtes.

> [!TIP]
> Règle pratique : `terminationGracePeriodSeconds` ≥ durée du preStop + temps d'arrêt de
> l'application + une marge. Et l'application doit **gérer SIGTERM** : sans gestionnaire, elle est tuée net.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete -f arret-gracieux.yaml --ignore-not-found
```

---

## 5. Exercice

### 5.1 Mission DevOps

L'équipe de développement a livré quatre composants dans `lab12`. Le support signale :

| Incident | Composant | Signalement |
|---|---|---|
| I1 | `mission-api` | « L'API ne répond à aucune requête, pourtant le Pod est Running. » |
| I2 | `mission-web` | « Le site redémarre sans arrêt. » |
| I3 | `mission-export` | « L'export plante systématiquement. » |
| I4 | `mission-paiement` | « À chaque mise à jour, des transactions en cours sont perdues. » |

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f mission.yaml                 # n'ouvrez pas ce fichier avant d'avoir observé
kubectl get pods,svc
```

Pour **chaque** incident, appliquez la démarche et remplissez une ligne du tableau :

| Étape | Question |
|---|---|
| 1. Observer | Quel est le symptôme exact (`STATUS`, `READY`, `RESTARTS`, EndpointSlices) ? |
| 2. Diagnostiquer | Que disent `describe` (Events, Last State), `logs --previous`, `get events` ? |
| 3. Expliquer | Quelle est la cause ? |
| 4. Corriger | Quel champ modifiez-vous, avec quelle commande ? |
| 5. Vérifier | Quelle commande prouve que le symptôme a disparu ? |

| Incident | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| I1 | | | | | |
| I2 | | | | | |
| I3 | | | | | |
| I4 | | | | | |

> [!TIP]
> Pour I4, suivez les journaux de l'ancien Pod (`kubectl logs -f deployment/mission-paiement`) pendant
> que vous simulez une mise à jour dans un autre terminal (`kubectl rollout restart deployment/mission-paiement`).
> `export KUBE_EDITOR=nano` rend `kubectl edit` plus confortable.

### 5.2 Défi final en autonomie

Écrivez seul `api-prod.yaml` : un Deployment `api-prod` de l'image `taskflow-api:v1` (même environnement qu'à
l'étape 2) et son Service, puis prouvez chaque exigence par une commande.

| N° | Exigence |
|---|---|
| E1 | 2 réplicas, classe QoS `Guaranteed` avec 250m de CPU et 256 Mi de mémoire |
| E2 | Jusqu'à 60 s pour démarrer sans être tué |
| E3 | Redémarré si `/api/health` ne répond plus |
| E4 | Retiré du trafic si `/api/ready` échoue |
| E5 | 5 s pour sortir du trafic avant SIGTERM, 30 s au total pour s'arrêter |

**Questions**

1. Pourquoi l'adresse d'un Pod n'est-elle `ready=true` dans l'EndpointSlice que lorsque la readiness réussit ?
2. Quelle différence entre un redémarrage de conteneur et la recréation d'un Pod par un Deployment ?
3. Que signifie `Insufficient memory` : mémoire consommée ou mémoire réservée ?
4. Pour l'OOM de l'étape 6, quelles sont les deux corrections possibles, et comment choisir ?
5. Le délai de grâce inclut-il le preStop ? Justifiez avec l'étape 7.

> [!TIP]
> Validez votre manifeste sans rien créer avec `kubectl apply -f api-prod.yaml --dry-run=server`.

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete namespace lab12                       # supprime tout le contenu du lab
kubectl config set-context --current --namespace=default
```

---

## 📌 À retenir

| Mécanisme | Rôle | En cas d'échec ou de dépassement |
|---|---|---|
| readiness | Contrôler le trafic | Retrait des EndpointSlices, sans redémarrage |
| liveness | Détecter un blocage | Redémarrage du conteneur (même Pod, même IP) |
| startup | Protéger le démarrage | Redémarrage une fois le budget épuisé |
| requests | Réserver pour le placement | `Pending` + `Insufficient …` |
| limits | Plafonner la consommation | CPU ralentie, mémoire `OOMKilled` (137) |
| preStop + délai de grâce | Arrêter proprement | SIGKILL à la fin du délai (137) |

| Symptôme | Première commande |
|---|---|
| `Running` mais `0/1` | `kubectl describe pod` → *Readiness probe failed* |
| `RESTARTS` qui augmente | `kubectl describe pod` → *Last State*, puis `kubectl logs --previous` |
| `Pending` | `kubectl describe pod` → *FailedScheduling* |
| `OOMKilled` | `kubectl describe pod` → *Reason* et *Exit Code* |
| Service sans réponse | `kubectl get endpointslices -l kubernetes.io/service-name=<svc>` |
