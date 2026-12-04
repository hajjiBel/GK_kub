<h1 align="center">LAB 17 — Supervision et observabilité : logs, métriques, Prometheus et Grafana</h1>

<p align="center"><em>Savoir ce qui se passe dans le cluster avant que les utilisateurs ne s'en plaignent : journaux, métriques, tableaux de bord et alertes.</em></p>

<p align="center"><b>Jour 3</b> · ⏱ 40 min (+ 8 min ⭐ bonus) · Niveau ★★☆</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- collecter et filtrer les **journaux** applicatifs et système ;
- consulter la consommation des ressources avec **metrics-server** ;
- installer **Prometheus** et **Grafana** avec **Helm** ;
- superviser l'API TaskFlow (**ServiceMonitor**, **PromQL**), lire des tableaux de bord et déclencher une **alerte**.

---

## 1. Mise en situation

TaskFlow est en production. Le jour où un incident survient, l'équipe doit pouvoir répondre vite à trois questions :
*que s'est-il passé ?*, *depuis quand ?*, *qui est touché ?* Votre mission : mettre en place la supervision du cluster et
de l'API, et être **prévenu** automatiquement si l'API ne répond plus.

| Question | Outil |
|---|---|
| Que s'est-il passé ? | journaux (`kubectl logs`, événements) |
| Combien consomme-t-on maintenant ? | metrics-server (`kubectl top`) |
| Comment cela a-t-il évolué ? | Prometheus (historique) et Grafana (tableaux de bord) |
| Qui doit être prévenu ? | règles d'alerte et Alertmanager |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube avec metrics-server ; Deployment et Service `api-demo` du LAB 16 ; `helm` installé. L'installation
télécharge environ 1 Go d'images : **lancez l'étape 1 tout de suite**, puis faites les étapes 2 et 3 pendant l'attente.

---

## 2. Notions théoriques

### 2.1 Les piliers de l'observabilité

| Pilier | Question | Outils |
|---|---|---|
| 📜 Journaux (logs) | que s'est-il passé ? | `kubectl logs`, Loki, EFK |
| 📊 Métriques | combien ? à quelle vitesse ? | metrics-server, Prometheus, Grafana |
| 🧵 Traces | par où est passée cette requête ? | OpenTelemetry, Jaeger, Tempo |

### 2.2 Le fonctionnement de Prometheus

Prometheus **va chercher** (*scrape*) les métriques : à intervalle régulier, il appelle l'URL `/metrics` de chaque cible
et stocke les valeurs dans le temps. Il évalue aussi des **règles d'alerte**, qu'**Alertmanager** transforme en
notifications. **Grafana** interroge Prometheus en **PromQL** pour dessiner des tableaux de bord.

![Architecture de la supervision](img/lab17-prometheus.svg)

| Composant installé par le chart | Rôle |
|---|---|
| Prometheus Operator | gère Prometheus à partir d'objets Kubernetes (ServiceMonitor, PrometheusRule) |
| node-exporter (DaemonSet) | métriques des nœuds : CPU, mémoire, disque |
| kube-state-metrics | état des objets : replicas disponibles, redémarrages… |
| Grafana | tableaux de bord prêts à l'emploi |
| Alertmanager | envoi des alertes (mail, Slack, Teams…) |

### 2.3 Le ServiceMonitor

Un **ServiceMonitor** dit à Prometheus quels Services surveiller (par leurs **labels**) et sur quel **port nommé**.
Prometheus découvre alors automatiquement les Pods derrière ces Services, même ceux créés plus tard.

![Découverte des cibles par un ServiceMonitor](img/lab17-servicemonitor.svg)

### 2.4 Helm

**Helm** est le gestionnaire de paquets de Kubernetes : un **chart** regroupe des dizaines de manifestes paramétrables,
installés en une commande. Un fichier de **values** personnalise l'installation.

---

## 3. Énoncé

1. Installez Prometheus et Grafana avec Helm.
2. Consultez les journaux applicatifs et système.
3. Consultez la consommation instantanée avec metrics-server.
4. Explorez les métriques du cluster dans Prometheus.
5. Faites superviser l'API TaskFlow par Prometheus.
6. Consultez les tableaux de bord de Grafana et créez le vôtre.
7. (Bonus) Créez une règle d'alerte et déclenchez-la.

---

## 4. Réalisation pas à pas

### Étape 1 — Installer Prometheus et Grafana avec Helm

On installe le chart **kube-prometheus-stack**, avec des values allégées pour un petit cluster : services exposés en
NodePort, rétention courte, et composants du control plane non exposés par Minikube désactivés (ils provoqueraient
de fausses alertes). Les trois options `…NilUsesHelmValues: false` permettent à Prometheus de prendre en compte **nos**
ServiceMonitors et règles, et pas seulement ceux du chart.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`values-monitoring.yaml`](manifestes/values-monitoring.yaml)

```yaml
# Valeurs allégées de kube-prometheus-stack pour un cluster Minikube de formation
grafana:
  adminPassword: formation
  service:
    type: NodePort
    nodePort: 30300
prometheus:
  service:
    type: NodePort
    nodePort: 30090
  prometheusSpec:
    retention: 6h
    scrapeInterval: 15s
    serviceMonitorSelectorNilUsesHelmValues: false   # surveiller TOUS les ServiceMonitors
    podMonitorSelectorNilUsesHelmValues: false
    ruleSelectorNilUsesHelmValues: false             # et toutes les règles d'alerte
    resources:
      requests: { cpu: 100m, memory: 400Mi }
alertmanager:
  alertmanagerSpec:
    resources:
      requests: { cpu: 10m, memory: 32Mi }
kubeEtcd: { enabled: false }                         # non exposés par Minikube
kubeControllerManager: { enabled: false }
kubeScheduler: { enabled: false }
kubeProxy: { enabled: false }
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
mkdir -p ~/labs/lab17 && cd ~/labs/lab17
cp ~/k8s-debutant/jour-3/LAB-17-Supervision/manifestes/*.yaml .
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace -f values-monitoring.yaml
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME: monitoring
NAMESPACE: monitoring
STATUS: deployed
REVISION: 1
```

Les Pods démarrent en 2 à 5 minutes (`kubectl get pods -n monitoring`) : passez à l'étape 2 en attendant.

### Étape 2 — Les journaux

Une application bien conçue écrit ses journaux sur sa **sortie standard** : Kubernetes les récupère sans configuration.
On génère du trafic sur l'API, puis on lit les journaux de **tous** les Pods d'un label à la fois, préfixés par leur nom.
Les **événements** et le journal du **kubelet** complètent la vue côté système.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl run trafic --image=busybox:1.36 -- sh -c \
  'while true; do wget -qO- http://api-demo:5000/api/info >/dev/null; sleep 1; done'
kubectl logs -l app=api-demo --prefix --tail=2
kubectl get events -A --sort-by=.lastTimestamp | tail -5
minikube ssh -- sudo journalctl -u kubelet --no-pager -n 3
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
[pod/api-demo-84c9f6d7b8-2kx9q/api] [2026-12-04 10:20:01 +0000] [1] [INFO] Booting worker with pid: 7
[pod/api-demo-84c9f6d7b8-8kz7w/api] [2026-12-04 10:20:02 +0000] [1] [INFO] Listening at: http://0.0.0.0:5000 (1)
NAMESPACE    LAST SEEN   TYPE     REASON    OBJECT                MESSAGE
monitoring   5s          Normal   Pulled    pod/monitoring-…      Successfully pulled image …
…
Dec 04 10:21:15 minikube kubelet[1234]: I1204 10:21:15 … "SyncLoop UPDATE" …
```

🔍 **Lecture du résultat**

- ℹ️ Gunicorn ne journalise pas chaque requête par défaut : on voit surtout les messages de démarrage.
- ✅ Les événements du namespace `monitoring` montrent l'installation en cours.

> [!WARNING]
> `kubectl logs` ne lit que les journaux des conteneurs **encore présents**. Quand un Pod est supprimé, ses journaux
> disparaissent. En production, un agent en DaemonSet (Fluent Bit, Promtail) les envoie vers un stockage central.

### Étape 3 — Les métriques instantanées avec metrics-server

**metrics-server** interroge le kubelet de chaque nœud et ne garde que les **dernières** valeurs : c'est la source de
`kubectl top` et de l'autoscaling, pas un outil d'historique.

> [!IMPORTANT]
> 🔮 **Prédiction** — Quel Pod du cluster consomme selon vous le plus de mémoire ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl top nodes
kubectl top pods -A --sort-by=memory | head -6
kubectl top pods -l app=api-demo --containers
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME           CPU(cores)   CPU%   MEMORY(bytes)   MEMORY%
minikube       412m         20%    1180Mi          62%
minikube-m02   188m         9%     905Mi           47%
minikube-m03   167m         8%     812Mi           42%
NAMESPACE     NAME                                                  CPU(cores)   MEMORY(bytes)
monitoring    prometheus-monitoring-kube-prometheus-prometheus-0    35m          290Mi
kube-system   kube-apiserver-minikube                               60m          260Mi
…
```

### Étape 4 — Explorer les métriques dans Prometheus

L'interface de Prometheus liste ses **cibles** (*targets*) et permet d'interroger les métriques en **PromQL**. La
fonction `rate()` transforme un compteur, qui ne fait qu'augmenter, en **vitesse par seconde** ; `sum by (…)` regroupe.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl get pods -n monitoring
echo "Prometheus : http://$(minikube ip):30090"
# Depuis VOTRE POSTE si besoin : ssh -L 30090:$(minikube ip):30090 utilisateur@IP-VM
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME                                                     READY   STATUS
alertmanager-monitoring-kube-prometheus-alertmanager-0   2/2     Running
monitoring-grafana-6b9c7d8f5-x2k9l                       3/3     Running
monitoring-kube-prometheus-operator-…                    1/1     Running
monitoring-kube-state-metrics-…                          1/1     Running
monitoring-prometheus-node-exporter-…                    1/1     Running   (×3)
prometheus-monitoring-kube-prometheus-prometheus-0       2/2     Running
```

Dans Prometheus, ouvrez **Status → Targets**, puis testez ces requêtes dans l'onglet **Graph** :

| Requête PromQL | Ce qu'elle montre |
|---|---|
| `up` | 1 = cible joignable, 0 = en panne |
| `kube_deployment_status_replicas_available` | Pods disponibles par Deployment |
| `sum by (namespace) (container_memory_working_set_bytes{container!=""})` | mémoire par namespace |
| `sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="default"}[2m]))` | CPU par Pod de `default` |
| `kube_pod_container_status_restarts_total > 0` | conteneurs qui ont redémarré |

### Étape 5 — Superviser l'API TaskFlow

L'API expose déjà ses métriques sur `/metrics` (compteur `taskflow_requests_total`, par route). Il suffit de créer un
Service portant un label reconnaissable et un **port nommé**, puis un ServiceMonitor qui le sélectionne : Prometheus
découvrira chaque Pod de l'API.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`monitoring-api.yaml`](manifestes/monitoring-api.yaml)

```yaml
apiVersion: v1
kind: Service
metadata:
  name: api-demo-metrics
  labels:
    monitoring: "oui"          # le label recherché par le ServiceMonitor
spec:
  selector:
    app: api-demo
  ports:
    - name: http               # le ServiceMonitor désigne le port par son NOM
      port: 5000
      targetPort: 5000
---
apiVersion: monitoring.coreos.com/v1
kind: ServiceMonitor
metadata:
  name: api-demo
spec:
  selector:
    matchLabels:
      monitoring: "oui"
  endpoints:
    - port: http
      path: /metrics
      interval: 15s
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f monitoring-api.yaml
kubectl run curl-metrics --rm -i --image=busybox:1.36 --restart=Never -- \
  wget -qO- http://api-demo-metrics:5000/metrics | grep taskflow
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
# HELP taskflow_requests_total Nombre de requêtes HTTP
# TYPE taskflow_requests_total counter
taskflow_requests_total{endpoint="info"} 152.0
```

Après ~30 s, **Status → Targets** montre `serviceMonitor/default/api-demo/0`, avec un endpoint par Pod. Dans **Graph** :
`sum by (pod) (rate(taskflow_requests_total[1m]))`.

> [!IMPORTANT]
> 🔮 **Prédiction** — On passe `api-demo` à 6 replicas. Combien de courbes apparaîtront après une minute ? Faudra-t-il
> modifier la configuration de Prometheus ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl scale deployment api-demo --replicas=6
```

🔍 **Lecture du résultat**

- ✅ Six courbes après environ une minute, **sans** toucher à Prometheus : le ServiceMonitor découvre les nouveaux Pods.

### Étape 6 — Grafana : les tableaux de bord

Grafana est livré avec des dizaines de tableaux de bord Kubernetes prêts à l'emploi. On en consulte deux, puis on crée
un panneau à partir d'une requête PromQL sur l'API TaskFlow.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
echo "Grafana : http://$(minikube ip):30300   (admin / formation)"
```

1. Connectez-vous avec **admin / formation**.
2. **Dashboards** → **Kubernetes / Compute Resources / Namespace (Pods)** → namespace `default` : CPU et mémoire par Pod.
3. **Kubernetes / Compute Resources / Node (Pods)** : choisissez un nœud et observez la répartition.
4. **Dashboards → New → New dashboard → Add visualization** → source *Prometheus* → requête
   `sum(rate(taskflow_requests_total[1m]))`, titre « TaskFlow — requêtes/s » → **Save dashboard**.

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Une courbe autour de 1 requête/s (le Pod « trafic »).
```

> [!TIP]
> Des milliers de tableaux de bord sont publiés sur grafana.com/dashboards : on les importe par leur numéro
> (**Dashboards → New → Import**).

### ⭐ Étape 7 — (Bonus) Une règle d'alerte

Une **PrometheusRule** décrit une condition PromQL et une durée : si la condition reste vraie pendant cette durée,
l'alerte passe de **Pending** à **Firing**. Ici, on veut être prévenu si **aucune** instance de l'API ne répond.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`alerte-api.yaml`](manifestes/alerte-api.yaml)

```yaml
apiVersion: monitoring.coreos.com/v1
kind: PrometheusRule
metadata:
  name: taskflow-alertes
spec:
  groups:
    - name: taskflow
      rules:
        - alert: TaskflowApiIndisponible
          expr: absent(up{job="api-demo-metrics"} == 1)   # aucune cible « up »
          for: 30s                                        # pendant 30 s
          labels:
            severity: critical
          annotations:
            summary: "Aucune instance de l'API TaskFlow ne répond"
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Après `kubectl scale deployment api-demo --replicas=0`, l'alerte sera-t-elle immédiatement en
> *Firing* ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f alerte-api.yaml
kubectl scale deployment api-demo --replicas=0        # panne simulée
# Prometheus → Alerts : Inactive → Pending (30 s) → Firing
kubectl scale deployment api-demo --replicas=2        # rétablissement
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
TaskflowApiIndisponible   Pending → Firing (au bout de 30 s) → Inactive après le rétablissement
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Un collègue a voulu superviser l'API avec le fichier [`mission-monitoring.yaml`](manifestes/mission-monitoring.yaml),
mais « la cible n'apparaît jamais dans Prometheus ».

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl apply -f mission-monitoring.yaml
kubectl get svc,servicemonitor -l mission=lab17 --show-labels
```

Le fichier contient **deux** erreurs. Pour chacune : symptôme, commande décisive, cause, correction et preuve
(la cible `serviceMonitor/default/mission-api/0` apparaît dans **Status → Targets**).

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Une requête PromQL donnant le **nombre de Pods en cours d'exécution** par namespace |
| E2 | Une requête PromQL donnant le **pourcentage de mémoire utilisée** de chaque nœud |
| E3 | La liste des *releases* Helm installées et les values utilisées par `monitoring` |

**Questions**

1. Pourquoi `kubectl logs` ne suffit-il pas en production ?
2. Quelle différence entre `kubectl top` et Prometheus ?
3. Comment Prometheus a-t-il découvert les nouveaux Pods à l'étape 5 ?
4. Pourquoi une règle d'alerte a-t-elle presque toujours une durée `for` ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
kubectl delete pod trafic --ignore-not-found
kubectl delete -f monitoring-api.yaml -f alerte-api.yaml -f mission-monitoring.yaml --ignore-not-found
kubectl scale deployment api-demo --replicas=2
# Gardez la pile de supervision pour le LAB 19 si la mémoire le permet, sinon :
# helm uninstall monitoring -n monitoring
```

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Journaux | `kubectl logs -l … --prefix`, `--previous`, événements ; en production : collecte centralisée |
| metrics-server | l'instantané (`kubectl top`, HPA) |
| Prometheus | tire (*scrape*) les `/metrics`, garde l'historique, évalue les alertes |
| ServiceMonitor | désigne les Services à surveiller par **label** et **port nommé** |
| PromQL | `up`, `rate(…[1m])`, `sum by (…)` |
| Grafana · Alertmanager | tableaux de bord · notifications |
