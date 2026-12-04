# LAB-17 — Supervision et observabilité : logs, métriques, Prometheus, Grafana

> **Jour 3 · ⏱ 40 min (+ 8 min ⭐ bonus) · Niveau ★★☆**

## 🎯 Objectifs

- Collecter et filtrer les **logs** applicatifs et système.
- Consulter la consommation des ressources avec **metrics-server** (`kubectl top`).
- Installer la pile **Prometheus + Grafana** avec **Helm**.
- Superviser l'API TaskFlow (**ServiceMonitor**, PromQL), lire des **dashboards** et déclencher une **alerte**.

---

## 🧠 Le concept en 3 minutes

### Les piliers de l'observabilité

| Pilier | Question | Outils |
|---|---|---|
| 📜 **Logs** | *que s'est-il passé ?* (événements détaillés) | `kubectl logs`, Loki, ELK/EFK |
| 📊 **Métriques** | *combien ? à quelle vitesse ?* (chiffres dans le temps) | metrics-server, **Prometheus**, **Grafana** |
| 🧵 **Traces** | *par où est passée cette requête ?* | Jaeger, Tempo, OpenTelemetry |

### Comment fonctionne Prometheus

Prometheus **va chercher** (*pull*) les métriques : toutes les 30 s, il appelle l'URL `/metrics` de chaque cible et stocke les valeurs.

```mermaid
flowchart LR
    subgraph CL["Cluster"]
        A["🫛 api-demo<br/>/metrics"]
        N["node-exporter<br/>(CPU, RAM des nœuds)"]
        KSM["kube-state-metrics<br/>(état des objets K8s)"]
        P["🔥 Prometheus<br/>collecte + stocke + évalue les règles"]
        SM["📋 ServiceMonitor<br/>« surveille ce Service »"]
        AM["🚨 Alertmanager<br/>notifie (mail, Slack…)"]
        G["📈 Grafana<br/>dashboards"]
    end
    SM -.->|configure| P
    P -->|"scrape /metrics"| A & N & KSM
    P -->|"alertes"| AM
    G -->|"requêtes PromQL"| P
```

> 🩺 **Analogie** : Prometheus est une **infirmière** qui passe dans chaque chambre toutes les 30 secondes relever la tension et la température.
> Grafana est le **tableau de bord** du médecin. Alertmanager est le **bip** qui sonne quand une valeur sort des limites.

> [!WARNING]
> L'installation télécharge plusieurs images (~1 Go). **Lancez l'étape 01 tout de suite**, puis faites les étapes 02 et 03 pendant l'installation.

---

## 01 · Installer Prometheus et Grafana avec Helm — ⏱ 5 min (+ attente)

**Helm** est le **gestionnaire de paquets** de Kubernetes : un *chart* regroupe des dizaines de manifestes paramétrables.
On personnalise l'installation avec un fichier de *values* (allégé pour notre petit cluster).

**📄 Fichier : `values-monitoring.yaml`**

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
    # Surveiller TOUS les ServiceMonitors / règles, pas seulement ceux du chart
    serviceMonitorSelectorNilUsesHelmValues: false
    podMonitorSelectorNilUsesHelmValues: false
    ruleSelectorNilUsesHelmValues: false
    resources:
      requests: { cpu: 100m, memory: 400Mi }
alertmanager:
  alertmanagerSpec:
    resources:
      requests: { cpu: 10m, memory: 32Mi }
# Composants du control plane non exposés par Minikube : on les ignore (sinon fausses alertes)
kubeEtcd: { enabled: false }
kubeControllerManager: { enabled: false }
kubeScheduler: { enabled: false }
kubeProxy: { enabled: false }
```

**🖥️ Terminal 1**

```bash
mkdir -p ~/labs/lab17 && cd ~/labs/lab17
nano values-monitoring.yaml
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update
helm install monitoring prometheus-community/kube-prometheus-stack \
  --namespace monitoring --create-namespace \
  -f values-monitoring.yaml
```

**✅ Résultat attendu**

```text
NAME: monitoring
NAMESPACE: monitoring
STATUS: deployed
REVISION: 1
```

Laissez les pods démarrer (2 à 5 minutes) et passez à l'étape suivante. Vous pourrez vérifier avec `kubectl get pods -n monitoring`.

---

## 02 · Les logs — ⏱ 8 min

Générons un peu de trafic sur l'API du LAB-16 (`api-demo`) :

**🖥️ Terminal 2**

```bash
kubectl run trafic --image=busybox:1.36 -- sh -c \
  'while true; do wget -qO- http://api-demo:5000/api/info >/dev/null; wget -qO- http://api-demo:5000/api/inexistant >/dev/null 2>&1; sleep 1; done'
```

**🖥️ Terminal 1**

```bash
kubectl logs deployment/api-demo                    # un pod du Deployment
kubectl logs -l app=api-demo --prefix --tail=3      # TOUS les pods, préfixés par leur nom
kubectl logs -l app=api-demo --since=1m | wc -l     # combien de lignes depuis 1 minute
kubectl logs -l app=api-demo -f --prefix            # en direct (Ctrl+C)
```

> [!NOTE]
> Gunicorn ne journalise pas chaque requête par défaut ; vous voyez surtout les messages de démarrage. Comparez avec un pod nginx
> (LAB-11) qui affiche chaque accès. Une application bien conçue écrit ses logs sur la **sortie standard** (stdout/stderr) :
> Kubernetes les récupère automatiquement.

Les logs « système » :

```bash
kubectl get events -A --sort-by=.lastTimestamp | tail -10      # événements du cluster
kubectl logs -n kube-system -l component=kube-apiserver --tail=5
minikube ssh -- sudo journalctl -u kubelet --no-pager -n 10     # logs du kubelet d'un nœud
```

> [!WARNING]
> `kubectl logs` ne lit que les logs **des conteneurs encore présents** sur les nœuds. Quand un pod est supprimé, ses logs disparaissent.
> En production, un agent (Fluent Bit, Promtail…) déployé en **DaemonSet** les envoie vers un stockage central (Loki, Elasticsearch).

---

## 03 · Les métriques en direct avec metrics-server — ⏱ 4 min

```bash
kubectl top nodes
kubectl top pods -A --sort-by=memory | head -10
kubectl top pods -l app=api-demo --containers
```

**✅ Résultat attendu** : consommation CPU (en millicores `m`) et mémoire (`Mi`) des nœuds et des pods.

> [!IMPORTANT]
> **🏁 Checkpoint** — Quel pod consomme le plus de mémoire dans le cluster ? Est-ce surprenant ?

---

## 04 · Prometheus : explorer les métriques — ⏱ 8 min

```bash
kubectl get pods -n monitoring
```

**✅ Résultat attendu** : tous les pods en `Running` (`prometheus-monitoring-kube-prometheus-prometheus-0` affiche `2/2`).

Ouvrez Prometheus : `http://$(minikube ip):30090` (tunnel SSH vers ce port si votre VM n'a pas d'interface graphique) :

```bash
echo "Prometheus : http://$(minikube ip):30090"
# depuis VOTRE POSTE, si besoin :  ssh -L 30090:$(minikube ip):30090 utilisateur@IP-VM
```

1. Menu **Status → Targets** (ou *Target health*) : toutes les cibles collectées, avec leur état `UP`.
2. Onglet **Graph** : testez ces requêtes **PromQL** (bouton *Execute*, puis onglet *Graph*).

| Requête | Ce qu'elle montre |
|---|---|
| `up` | 1 = cible joignable, 0 = en panne |
| `kube_deployment_status_replicas_available` | pods disponibles par Deployment |
| `sum by (namespace) (container_memory_working_set_bytes{container!=""})` | mémoire consommée par namespace |
| `sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="default"}[2m]))` | CPU par pod du namespace default |
| `kube_pod_container_status_restarts_total > 0` | conteneurs qui ont redémarré |

> [!TIP]
> `rate(compteur[2m])` transforme un compteur qui ne fait qu'augmenter en **vitesse par seconde** (moyennée sur 2 minutes).
> C'est la fonction PromQL la plus utilisée.

---

## 05 · Superviser l'API TaskFlow — ⏱ 8 min

L'API expose déjà ses métriques sur **`/metrics`** (compteur `taskflow_requests_total`). Il suffit de dire à Prometheus de les collecter.

```mermaid
flowchart LR
    SM["ServiceMonitor<br/>selector: monitoring=oui<br/>port: http"] -->|"trouve"| S["Service api-demo-metrics<br/>label monitoring=oui<br/>port nommé 'http'"] --> P1["🫛"] & P2["🫛"]
    PR["Prometheus"] -->|"scrape /metrics de chaque pod"| P1 & P2
```

**📄 Fichier : `monitoring-api.yaml`**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: api-demo-metrics
  labels:
    monitoring: "oui"
spec:
  selector:
    app: api-demo
  ports:
    - name: http          # ⚠️ le ServiceMonitor désigne le port par son NOM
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

**🖥️ Terminal 1**

```bash
nano monitoring-api.yaml
kubectl apply -f monitoring-api.yaml
kubectl run curl-metrics --rm -i --image=busybox:1.36 --restart=Never -- wget -qO- http://api-demo-metrics:5000/metrics | grep taskflow
```

**✅ Résultat attendu**

```text
# HELP taskflow_requests_total Nombre de requêtes HTTP
# TYPE taskflow_requests_total counter
taskflow_requests_total{endpoint="info"} 152.0
```

Après ~30 secondes, dans Prometheus → **Status → Targets** : une nouvelle cible `serviceMonitor/default/api-demo/0` avec **un endpoint par pod**.
Dans **Graph**, exécutez :

```promql
sum by (pod) (rate(taskflow_requests_total[1m]))
```

**✅ Résultat attendu** : une courbe par pod, autour de 0,25 requête/s chacun (le trafic de l'étape 02 réparti sur les 4 pods).

> [!IMPORTANT]
> **🏁 Checkpoint** — Lancez `kubectl scale deployment api-demo --replicas=6`. Combien de courbes après une minute ? Comment Prometheus
> a-t-il découvert les nouveaux pods sans que vous ne touchiez à sa configuration ?

---

## 06 · Grafana : les dashboards — ⏱ 7 min

```bash
echo "Grafana : http://$(minikube ip):30300   (admin / formation)"
```

1. Connectez-vous avec **admin / formation**.
2. **Dashboards** → dossier *General* → **Kubernetes / Compute Resources / Namespace (Pods)** → namespace `default` :
   CPU et mémoire de chaque pod.
3. Ouvrez **Kubernetes / Compute Resources / Node (Pods)** : choisissez un nœud, observez la répartition.
4. Créez **votre** panneau : **Dashboards → New → New dashboard → Add visualization** → source *Prometheus* → requête :

```promql
sum(rate(taskflow_requests_total[1m]))
```

   Titre : « TaskFlow — requêtes/s ». **Save dashboard** sous le nom *TaskFlow*.

**✅ Résultat attendu** : une courbe autour de 1 requête/s (le pod `trafic`).

> [!TIP]
> Des milliers de dashboards prêts à l'emploi existent sur grafana.com/dashboards : on les importe par leur numéro
> (**Dashboards → New → Import**).

---

## ⭐ 07 · Bonus — Une règle d'alerte — ⏱ 8 min

On veut être prévenu si **plus aucune instance** de l'API ne répond.

**📄 Fichier : `alerte-api.yaml`**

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
          expr: absent(up{job="api-demo-metrics"} == 1)
          for: 30s
          labels:
            severity: critical
          annotations:
            summary: "Aucune instance de l'API TaskFlow ne répond"
            description: "Vérifier le Deployment api-demo (kubectl get pods -l app=api-demo)."
```

```bash
kubectl apply -f alerte-api.yaml
kubectl scale deployment api-demo --replicas=0          # 💥 panne simulée
```

Dans Prometheus → **Alerts** : l'alerte passe **Inactive → Pending** (en attente des 30 s) **→ Firing** 🔴.

```bash
kubectl scale deployment api-demo --replicas=4          # rétablissement
```

**✅ Résultat attendu** : l'alerte redevient `Inactive`. Dans une vraie installation, Alertmanager aurait envoyé un message (mail, Slack, Teams…).

---

## 🧹 Nettoyage

```bash
kubectl delete pod trafic
kubectl delete -f monitoring-api.yaml -f alerte-api.yaml --ignore-not-found
kubectl scale deployment api-demo --replicas=2
# Gardez la pile de supervision pour le LAB-19 si la mémoire le permet (sinon : helm uninstall monitoring -n monitoring)
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Écrivez une requête PromQL donnant le **nombre de pods en cours d'exécution** par namespace.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Trouvez le pourcentage de mémoire utilisée par chaque **nœud**.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Listez les ressources installées par Helm et les *releases* présentes.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Trois piliers : **logs** (`kubectl logs -l … --prefix`, `--previous`, events), **métriques**, **traces**.
- `kubectl top` (metrics-server) = l'instantané ; **Prometheus** = l'historique et les alertes.
- Prometheus **tire** (`scrape`) les `/metrics` ; un **ServiceMonitor** lui indique quoi surveiller (via labels et nom de port).
- **PromQL** : `up`, `rate(…[1m])`, `sum by (…)` ; **Grafana** affiche, **Alertmanager** notifie.
- **Helm** installe des applications complexes en une commande, paramétrées par un fichier de *values*.
