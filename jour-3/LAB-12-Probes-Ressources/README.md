# LAB-12 — Santé et ressources des Pods : probes, requests/limits, QoS, cycle de vie

> **Jour 3 · ⏱ 35 min (+ 5 min ⭐ bonus) · Niveau ★★☆**

## 🎯 Objectifs

- Configurer une **readiness probe** (le pod peut-il recevoir du trafic ?) et une **liveness probe** (le pod est-il vivant ?).
- Réserver et plafonner les ressources avec **requests** et **limits**, et comprendre les classes **QoS**.
- Utiliser les **lifecycle hooks** et maîtriser l'**arrêt propre** d'un pod.

---

## 🧠 Le concept en 3 minutes

### Les sondes (probes)

Un processus peut **tourner** sans **fonctionner** (bloqué, en train de démarrer, base de données injoignable…).
Kubernetes interroge régulièrement le conteneur avec des **sondes** et réagit :

```mermaid
flowchart LR
    K["kubelet"] -->|"startup ?"| S["🚀 startupProbe<br/>a-t-il fini de démarrer ?<br/>(bloque les 2 autres)"]
    K -->|"liveness ?"| L["❤️ livenessProbe<br/>est-il vivant ?"]
    K -->|"readiness ?"| R["✅ readinessProbe<br/>peut-il servir des requêtes ?"]
    L -->|"échec"| L2["🔁 REDÉMARRE le conteneur"]
    R -->|"échec"| R2["🚫 RETIRE le pod du Service<br/>(plus de trafic, pas de redémarrage)"]
```

> 🏥 **Analogie** : à l'hôpital, la **liveness** vérifie que le patient a un **pouls** (sinon : réanimation = redémarrage).
> La **readiness** vérifie qu'il est **en état de recevoir des visites** (sinon : on ferme la porte, mais il reste là).

| Type de test | Exemple | Succès si… |
|---|---|---|
| `httpGet` | `GET /api/health` sur le port 5000 | code HTTP 200–399 |
| `tcpSocket` | port 5432 | la connexion TCP s'ouvre |
| `exec` | `cat /tmp/healthy` | code de retour 0 |

Rappel TaskFlow : `/api/health` = **liveness** (le processus répond), `/api/ready` = **readiness** (la base et le cache sont joignables).

### Requests, limits et QoS

```mermaid
flowchart LR
    subgraph N["Nœud : 2 CPU / 2 Go allouables"]
        direction TB
        R["requests = RÉSERVATION<br/>utilisée par le scheduler pour placer le pod"]
        L["limits = PLAFOND<br/>CPU : ralenti (throttling)<br/>Mémoire : tué (OOMKilled)"]
    end
```

> 🍽️ **Analogie** : la **request** est la **table réservée** au restaurant (garantie). La **limit** est le **nombre maximal
> de plats** que vous pouvez commander. Le scheduler place les clients selon les réservations, pas selon l'appétit.

| Classe QoS | Condition | En cas de manque de mémoire sur le nœud |
|---|---|---|
| **Guaranteed** | requests = limits (CPU **et** mémoire), pour tous les conteneurs | expulsé **en dernier** |
| **Burstable** | au moins une request ou une limit, sans être Guaranteed | expulsé ensuite |
| **BestEffort** | aucune request, aucune limit | expulsé **en premier** |

Unités : CPU en **millicores** (`250m` = ¼ de CPU), mémoire en **Mi/Gi** (`128Mi`).

---

## 01 · Readiness probe — ⏱ 8 min

Nginx ne sera « prêt » que lorsque le fichier `/usr/share/nginx/html/ready.html` existera.

**📄 Fichier : `pod-readiness.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: lecture-prete
  labels:
    app: lecture-prete
spec:
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      readinessProbe:
        httpGet:
          path: /ready.html
          port: 80
        initialDelaySeconds: 2   # attendre 2 s avant le premier test
        periodSeconds: 3         # tester toutes les 3 s
        failureThreshold: 1
```

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab12 && cd ~/labs/lab12
nano pod-readiness.yaml
kubectl apply -f pod-readiness.yaml
sleep 10
kubectl get pod lecture-prete
kubectl describe pod lecture-prete | grep -A3 -E "Readiness|Events" | tail -6
```

**✅ Résultat attendu** : `READY 0/1` et `STATUS Running` — le conteneur tourne, mais il n'est **pas prêt**.

```text
Warning  Unhealthy  2s (x4 over 11s)  kubelet  Readiness probe failed: HTTP probe failed with statuscode: 404
```

Rendons-le prêt :

```bash
kubectl exec lecture-prete -- sh -c "echo OK > /usr/share/nginx/html/ready.html"
sleep 4
kubectl get pod lecture-prete
```

**✅ Résultat attendu** : `READY 1/1`. Supprimez le fichier : le pod redevient `0/1` **sans redémarrer** (`RESTARTS` reste à 0).

```bash
kubectl exec lecture-prete -- rm /usr/share/nginx/html/ready.html
sleep 4 && kubectl get pod lecture-prete
```

---

## 02 · Liveness probe — ⏱ 8 min

Ce conteneur est « en bonne santé » pendant 20 secondes, puis il « se bloque » (le fichier témoin disparaît).

**📄 Fichier : `pod-liveness.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: vivant
spec:
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "touch /tmp/healthy; sleep 20; rm /tmp/healthy; sleep 3600"]
      livenessProbe:
        exec:
          command: ["cat", "/tmp/healthy"]
        initialDelaySeconds: 5
        periodSeconds: 5
        failureThreshold: 2      # 2 échecs consécutifs → redémarrage
```

**🖥️ Terminal**

```bash
kubectl apply -f pod-liveness.yaml
kubectl get pod vivant -w        # observez ~1 minute, puis Ctrl+C
```

**✅ Résultat attendu** : vers 30 secondes, la colonne `RESTARTS` passe à `1`, puis `2` une trentaine de secondes plus tard…

```text
NAME     READY   STATUS    RESTARTS      AGE
vivant   1/1     Running   0             10s
vivant   1/1     Running   1 (1s ago)    36s
vivant   1/1     Running   2 (1s ago)    72s
```

```bash
kubectl describe pod vivant | grep -E "Liveness|Killing" | tail -3
```

```text
Warning  Unhealthy  …  Liveness probe failed: cat: can't open '/tmp/healthy': No such file or directory
Normal   Killing    …  Container app failed liveness probe, will be restarted
```

> [!WARNING]
> Une liveness probe trop **agressive** (délai trop court, test trop lourd) peut **tuer en boucle** une application simplement
> lente à démarrer. Règles : la liveness teste **le processus seul** (jamais la base de données !), et pour les démarrages lents,
> on ajoute une **startupProbe** (⭐ bonus).

> [!IMPORTANT]
> **🏁 Checkpoint** — L'API TaskFlow perd sa connexion à PostgreSQL. Quelle sonde doit échouer : liveness ou readiness ?
> Que se passerait-il si l'on se trompait ?

---

## 03 · Requests, limits et QoS — ⏱ 12 min

**📄 Fichier : `pods-qos.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: qos-besteffort
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-burstable
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 100m, memory: 64Mi }
        limits:   { cpu: 500m, memory: 128Mi }
---
apiVersion: v1
kind: Pod
metadata:
  name: qos-guaranteed
spec:
  containers:
    - name: c
      image: nginx:1.27-alpine
      resources:
        requests: { cpu: 200m, memory: 128Mi }
        limits:   { cpu: 200m, memory: 128Mi }
```

**🖥️ Terminal**

```bash
kubectl apply -f pods-qos.yaml
kubectl get pods -o custom-columns=NOM:.metadata.name,QOS:.status.qosClass
```

**✅ Résultat attendu**

```text
NOM              QOS
qos-besteffort   BestEffort
qos-burstable    Burstable
qos-guaranteed   Guaranteed
```

Voyez l'impact des **requests** sur le nœud :

```bash
NODE=$(kubectl get pod qos-guaranteed -o jsonpath='{.spec.nodeName}')
kubectl describe node $NODE | grep -A 8 "Allocated resources"
kubectl top pods
```

> [!NOTE]
> `Allocated resources` additionne les **requests** (réservations) des pods du nœud, pas leur consommation réelle.
> `kubectl top` montre la consommation **réelle** (grâce à metrics-server).

### Dépasser la limite mémoire

**📄 Fichier : `pod-oom.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: gourmand
spec:
  restartPolicy: Never
  containers:
    - name: c
      image: busybox:1.36
      command: ["sh", "-c", "tail /dev/zero"]   # consomme de la mémoire sans fin
      resources:
        requests: { memory: 32Mi }
        limits:   { memory: 64Mi }
```

```bash
kubectl apply -f pod-oom.yaml
sleep 10
kubectl get pod gourmand
kubectl get pod gourmand -o jsonpath='{.status.containerStatuses[0].state.terminated.reason}{"\n"}'
```

**✅ Résultat attendu** : `STATUS OOMKilled` — comme au LAB-02 avec `docker run --memory`, mais orchestré.

> [!TIP]
> Bonnes pratiques : **toujours** définir des requests (sinon le scheduler place les pods « à l'aveugle ») et une limite
> mémoire. Pour la CPU, une limite trop basse ralentit l'application : beaucoup d'équipes ne fixent que la request CPU.

```bash
kubectl delete -f pods-qos.yaml -f pod-oom.yaml
```

---

## 04 · Cycle de vie : hooks et arrêt propre — ⏱ 7 min

Quand Kubernetes arrête un pod (mise à jour, scaling…), il suit toujours la même séquence :

```mermaid
sequenceDiagram
    participant K as Kubernetes
    participant C as Conteneur
    K->>K: pod retiré des Services (plus de nouveau trafic)
    K->>C: exécute le hook preStop (s'il existe)
    K->>C: envoie SIGTERM (« termine proprement »)
    Note over C: l'application finit ses requêtes en cours…
    K-->>C: après terminationGracePeriodSeconds (30 s par défaut) : SIGKILL
```

**📄 Fichier : `pod-lifecycle.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: cycle-de-vie
spec:
  terminationGracePeriodSeconds: 20
  containers:
    - name: nginx
      image: nginx:1.27-alpine
      lifecycle:
        postStart:                    # juste après le démarrage
          exec:
            command: ["sh", "-c", "echo \"Démarré le $(date)\" > /usr/share/nginx/html/start.txt"]
        preStop:                      # juste avant l'arrêt
          exec:
            command: ["sh", "-c", "sleep 5; nginx -s quit"]
```

**🖥️ Terminal**

```bash
kubectl apply -f pod-lifecycle.yaml
sleep 5
kubectl exec cycle-de-vie -- cat /usr/share/nginx/html/start.txt
time kubectl delete pod cycle-de-vie
```

**✅ Résultat attendu** : le fichier `start.txt` a été créé par le hook `postStart` ; la suppression prend **environ 5 secondes**
(le `sleep 5` du `preStop`, puis nginx s'arrête proprement avec `nginx -s quit`).

> [!NOTE]
> Le `sleep` dans `preStop` est une astuce courante en production : il laisse le temps aux répartiteurs de charge de
> retirer le pod de leur liste **avant** que l'application ne s'arrête → zéro requête perdue pendant les mises à jour.

---

## ⭐ 05 · Bonus — Startup probe pour une application lente — ⏱ 5 min

Cette application met **40 secondes** à démarrer. Sans startupProbe, la liveness (5 s × 2) la tuerait en boucle.

**📄 Fichier : `pod-startup.yaml`**

```yaml
apiVersion: v1
kind: Pod
metadata:
  name: demarrage-lent
spec:
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c", "sleep 40; touch /tmp/started; sleep 3600"]
      startupProbe:                   # jusqu'à 12 × 5 s = 60 s pour démarrer
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 12
      livenessProbe:                  # ne commence qu'APRÈS la réussite de la startupProbe
        exec: { command: ["cat", "/tmp/started"] }
        periodSeconds: 5
        failureThreshold: 2
```

```bash
kubectl apply -f pod-startup.yaml
kubectl get pod demarrage-lent -w     # 0/1 pendant ~40 s, puis 1/1, RESTARTS = 0
kubectl delete -f pod-startup.yaml
```

Essayez de retirer le bloc `startupProbe` : que se passe-t-il ?

---

## 🧹 Nettoyage

```bash
kubectl delete pod lecture-prete vivant --ignore-not-found
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Transformez la readiness probe du pod `lecture-prete` en sonde **tcpSocket** sur le port 80. Le pod devient-il prêt sans `ready.html` ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Créez un pod qui demande `requests.memory: 10Gi`. Quel statut ? Quel message dans `describe` ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Écrivez les sondes de l'API TaskFlow (port 5000) : liveness sur `/api/health`, readiness sur `/api/ready`.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- **readinessProbe** échoue → le pod est **retiré du trafic** ; **livenessProbe** échoue → le conteneur est **redémarré** ;
  **startupProbe** protège les démarrages lents.
- La liveness ne teste **jamais** les dépendances externes.
- **requests** = réservation (placement) ; **limits** = plafond (CPU ralentie, mémoire → **OOMKilled**).
- QoS : **Guaranteed** > **Burstable** > **BestEffort** (ordre de protection).
- Arrêt : retrait du Service → **preStop** → **SIGTERM** → délai de grâce → **SIGKILL**.
