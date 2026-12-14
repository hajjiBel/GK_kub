<h1 align="center"> Les sondes en kubernetes</h1>

<p align="center"><em>Un Pod Running n'est pas forcément un Pod utile. Apprenez à Kubernetes quand envoyer du trafic, quand redémarrer, combien réserver et comment s'arrêter sans perdre de requêtes.</em></p>

<p align="center"><b>Belgacem Hajji</b> · Consultant-formateur DevOps &amp; Cloud</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- expliquer pourquoi un Pod `Running` peut ne recevoir **aucun** trafic, et le relier aux EndpointSlices du Service ;
- distinguer un **redémarrage de conteneur** (liveness, startup) d'une **recréation de Pod** ;
---

## 1. Mise en situation

TaskFlow tourne en production. Depuis la mise en ligne, le support a ouvert cinq tickets :

| Ticket | Symptôme signalé | Mécanisme en jeu |
|---|---|---|
| T1 | « L'API répond en erreur quand PostgreSQL redémarre. » | readiness |
| T2 | « L'API se fige parfois, il faut la relancer à la main. » | liveness |
| T3 | « Au démarrage, l'application est tuée avant d'avoir fini de charger. » | startup |

Vous allez reproduire chaque ticket, comprendre le mécanisme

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

---

## 3. Énoncé

Dans un namespace dédié lab12 :

Partie A — Observez une liveness probe redémarrer une application qui se bloque.

Partie B — Placez deux Pods derrière un Service et contrôlez, avec la readiness probe, lequel reçoit du trafic.

Partie C — Protégez une application lente à démarrer avec une startup probe, puis constatez ce qui se passe sans elle.

---

## 4. Réalisation pas à pas
 
### Préparation — Espace de travail et socle TaskFlow
 
Le fichier [`socle.yaml`](manifestes/socle.yaml) crée le namespace `lab12`, le Secret `db-secret`, PostgreSQL
(Service `db`), Redis (Service `cache`) et un Pod `client`. Les parties A à C n'en ont pas besoin, mais la mission et
le défi final (section 5) l'utilisent.
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# 1. Préparer le dossier du lab et copier les manifestes
mkdir -p ~/labs/lab12 && cd ~/labs/lab12
cp ~/Kub_participant/jour-3/LAB-12-Probes-Ressources/manifestes/*.yaml .
 
# 2. Copier l'image de l'API dans les nœuds du cluster
minikube image load taskflow-api:v1
 
# 3. Créer le socle, puis travailler dans le namespace lab12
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
 
### Partie A — Liveness probe
 
L'application est « saine » tant que le fichier `/tmp/sain` existe. Elle le supprime au bout de 30 secondes pour
simuler un blocage : le processus tourne toujours, mais la sonde échoue.
 
📄 $\color{#8250df}{\textsf{Fichier}}$ [`liveness.yaml`](manifestes/liveness.yaml)
 
```yaml
# L'application est « saine » tant que le fichier /tmp/sain existe.
# Elle le supprime au bout de 30 secondes pour simuler un blocage.
apiVersion: v1
kind: Pod
metadata:
  name: liveness-demo
spec:
  # Délai d'arrêt réduit à 5 s : sh ignore SIGTERM, on évite d'attendre les 30 s par défaut.
  terminationGracePeriodSeconds: 5
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - touch /tmp/sain; sleep 30; rm -f /tmp/sain; sleep 600
      livenessProbe:
        exec:
          command: ["cat", "/tmp/sain"]
        initialDelaySeconds: 5      # délai avant la première vérification
        periodSeconds: 5            # fréquence
        failureThreshold: 3         # échecs consécutifs avant redémarrage
```
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# 1. Créer le Pod, puis noter son nom, son IP et son nœud
kubectl apply -f liveness.yaml
kubectl get pod liveness-demo -o wide
 
# 2. Suivre le Pod pendant une minute, puis Ctrl+C
kubectl get pod liveness-demo -w
 
# 3. Lire les derniers événements du Pod
kubectl describe pod liveness-demo | tail -12
 
# 4. Comparer le nom, l'IP et le nœud avec ceux du départ
kubectl get pod liveness-demo -o wide
```
 
✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$
 
```text
NAME            READY   STATUS    RESTARTS     AGE   IP           NODE
liveness-demo   1/1     Running   1 (8s ago)   60s   10.244.1.9   minikube-m02
  Warning  Unhealthy  …  Liveness probe failed: cat: can't open '/tmp/sain': No such file or directory
  Normal   Killing    …  Container app failed liveness probe, will be restarted
```
 
**Questions**
 
1. Au bout de combien de temps le premier redémarrage a-t-il lieu ? Retrouvez ce délai à partir des paramètres de la probe.
2. Le Pod a-t-il changé de nom, d'adresse IP ou de nœud ?
 
### Partie B — Readiness probe
 
Deux Pods derrière un Service. Un Pod ne reçoit du trafic que lorsque sa readiness probe réussit, c'est-à-dire
quand `/pret.html` existe.
 
📄 $\color{#8250df}{\textsf{Fichier}}$ [`readiness.yaml`](manifestes/readiness.yaml)
 
```yaml
# Deux Pods derrière un Service. Un Pod ne reçoit du trafic que lorsque
# sa readiness probe réussit, c'est-à-dire quand /pret.html existe.
apiVersion: v1
kind: Pod
metadata:
  name: readiness-1
  labels:
    app: readiness-demo
spec:
  containers:
    - name: nginx
      image: nginx:1.28-alpine
      ports:
        - containerPort: 80
      readinessProbe:
        httpGet:
          path: /pret.html
          port: 80
        periodSeconds: 3
        failureThreshold: 1
---
apiVersion: v1
kind: Pod
metadata:
  name: readiness-2
  labels:
    app: readiness-demo
spec:
  containers:
    - name: nginx
      image: nginx:1.28-alpine
      ports:
        - containerPort: 80
      readinessProbe:
        httpGet:
          path: /pret.html
          port: 80
        periodSeconds: 3
        failureThreshold: 1
---
apiVersion: v1
kind: Service
metadata:
  name: readiness-demo
spec:
  selector:
    app: readiness-demo
  ports:
    - port: 80
      targetPort: 80
```
 
**1. Créer les deux Pods et le Service**
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# Créer les Pods et le Service, puis afficher les Pods et les adresses du Service
kubectl apply -f readiness.yaml
kubectl get pods -l app=readiness-demo
kubectl get endpointslices -l kubernetes.io/service-name=readiness-demo
```
 
✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$
 
```text
NAME          READY   STATUS    RESTARTS   AGE
readiness-1   0/1     Running   0          10s
readiness-2   0/1     Running   0          10s
```
 
Les deux Pods sont `Running` mais `0/1` : aucun n'est prêt, et le Service n'a aucune destination.
 
**2. Rendre le premier Pod prêt**
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# Créer /pret.html dans readiness-1, puis afficher les Pods et les adresses du Service
kubectl exec readiness-1 -- touch /usr/share/nginx/html/pret.html
kubectl get pods -l app=readiness-demo
kubectl get endpointslices -l kubernetes.io/service-name=readiness-demo -o yaml | grep -A3 "addresses"
```
 
✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$
 
```text
NAME          READY   STATUS    RESTARTS   AGE
readiness-1   1/1     Running   0          40s
readiness-2   0/1     Running   0          40s
- addresses:
  - 10.244.1.7
  conditions:
    ready: true
- addresses:
  - 10.244.2.8
  conditions:
    ready: false
```
 
**3. Rendre le second Pod prêt, puis retirer le premier**
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# Créer /pret.html dans readiness-2, le supprimer de readiness-1, puis afficher les Pods
kubectl exec readiness-2 -- touch /usr/share/nginx/html/pret.html
kubectl exec readiness-1 -- rm /usr/share/nginx/html/pret.html
kubectl get pods -l app=readiness-demo
```
 
✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$
 
```text
NAME          READY   STATUS    RESTARTS   AGE
readiness-1   0/1     Running   0          1m
readiness-2   1/1     Running   0          1m
```
 
**Question** : `readiness-1` a-t-il été redémarré ? Comparez avec la liveness probe.
 
### Partie C — Startup probe
 
Application lente à démarrer : 40 secondes avant d'être opérationnelle. La startup probe lui accorde jusqu'à
12 × 5 = 60 secondes. Pendant ce temps, la liveness probe est suspendue ; elle prend le relais ensuite.
 
📄 $\color{#8250df}{\textsf{Fichier}}$ [`startup.yaml`](manifestes/startup.yaml)
 
```yaml
# Application lente à démarrer : 40 secondes avant d'être opérationnelle.
# La startup probe lui accorde jusqu'à 12 x 5 = 60 secondes. Pendant ce temps,
# la liveness probe est suspendue ; elle prend le relais ensuite.
apiVersion: v1
kind: Pod
metadata:
  name: startup-demo
spec:
  # Délai d'arrêt réduit à 5 s : sh ignore SIGTERM, on évite d'attendre les 30 s par défaut.
  terminationGracePeriodSeconds: 5
  containers:
    - name: app
      image: busybox:1.36
      command: ["sh", "-c"]
      args:
        - echo "Chargement (40 s)..."; sleep 40; touch /tmp/demarre;
          echo "Application prête"; sleep 3600
      startupProbe:
        exec:
          command: ["cat", "/tmp/demarre"]
        periodSeconds: 5
        failureThreshold: 12
      livenessProbe:
        exec:
          command: ["cat", "/tmp/demarre"]
        periodSeconds: 5
        failureThreshold: 1
```
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# Créer le Pod, puis le suivre pendant une minute (Ctrl+C pour arrêter)
kubectl apply -f startup.yaml
kubectl get pod startup-demo -w
```
 
✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$
 
```text
NAME           READY   STATUS    RESTARTS   AGE
startup-demo   0/1     Running   0          5s
startup-demo   1/1     Running   0          45s
```
 
Le Pod reste `0/1` pendant 40 secondes, puis passe à `1/1` sans redémarrage.
 
**Expérience** : supprimez le Pod, retirez le bloc `startupProbe` du manifeste, puis appliquez de nouveau. Que se
passe-t-il, et pourquoi ? Remettez ensuite le fichier dans son état d'origine.
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# 1. Supprimer le Pod et sauvegarder le manifeste d'origine
kubectl delete pod startup-demo
cp startup.yaml startup.yaml.orig
 
# 2. Retirer le bloc startupProbe, puis vérifier
sed -i '/startupProbe:/,/failureThreshold: 12/d' startup.yaml
grep -c startupProbe startup.yaml
 
# 3. Appliquer de nouveau, puis suivre le Pod pendant une minute
kubectl apply -f startup.yaml
kubectl get pod startup-demo -w
 
# 4. Supprimer le Pod et remettre le fichier dans son état d'origine
kubectl delete pod startup-demo
mv startup.yaml.orig startup.yaml
```
 
🖥️ $\color{#0969da}{\textsf{Commandes}}$
 
```bash
# Supprimer les Pods et le Service des parties A, B et C
kubectl delete -f liveness.yaml -f readiness.yaml -f startup.yaml --ignore-not-found
```


## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer le namespace du lab et tout son contenu
kubectl delete namespace lab12

# Revenir au namespace default
kubectl config set-context --current --namespace=default
```

---

## 📌 À retenir

| Mécanisme | Rôle | En cas d'échec ou de dépassement |
|---|---|---|
| readiness | Contrôler le trafic | Retrait des EndpointSlices, sans redémarrage |
| liveness | Détecter un blocage | Redémarrage du conteneur (même Pod, même IP) |
| startup | Protéger le démarrage | Redémarrage une fois le budget épuisé |


