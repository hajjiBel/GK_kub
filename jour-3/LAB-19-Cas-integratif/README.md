# LAB-19 — Cas pratique intégratif : TaskFlow en production sur Kubernetes

> **Jour 3 · ⏱ 40 min · Niveau ★★★ · Évalué (voir la grille dans `evaluations/`)**

## 🎯 Objectifs

Réunir **tout ce que vous avez appris** pour déployer, exposer, rendre résiliente et superviser l'application fil rouge complète :

| Besoin | Objet Kubernetes | Vu au |
|---|---|---|
| Isoler l'application | Namespace | LAB-10 |
| Configuration et mots de passe | ConfigMap, Secret | LAB-13 |
| Données persistantes de la base | PVC | LAB-13 |
| Faire tourner les 4 composants | Deployments | LAB-14 |
| Santé et ressources | probes, requests/limits | LAB-12 |
| Communication interne | Services ClusterIP + DNS | LAB-15 |
| Accès depuis l'extérieur | Ingress | LAB-15 |
| Segmentation | NetworkPolicy | LAB-15 |
| Montée en charge | HPA | LAB-14 |
| Mises à jour sans coupure | RollingUpdate | LAB-16 |
| Supervision (optionnel) | ServiceMonitor | LAB-17 |

---

## 🧠 L'architecture cible

```mermaid
flowchart LR
    U(["👤 http://taskflow.local"]) --> ING["🚪 Ingress taskflow"]
    subgraph NS["namespace taskflow"]
        ING --> SF["Service frontend :80"] --> F["🫛🫛 frontend<br/>×2"]
        F -->|"http://api:5000"| SA["Service api :5000"] --> A["🫛🫛 api<br/>×2…5 (HPA)"]
        A -->|"db:5432"| SD["Service db"] --> D["🫛 db<br/>PostgreSQL"]
        A -->|"cache:6379"| SC["Service cache"] --> C["🫛 cache<br/>Redis"]
        D --- PVC[("PVC db-data 1Gi")]
        CM["ConfigMap api-config"] -.-> A
        SEC["Secret db-secret"] -.-> A & D
        NP["🛡️ NetworkPolicy :<br/>seule l'API joint db et cache"] -.-> D & C
    end
```

Les manifestes sont fournis dans `manifestes/`, numérotés dans l'**ordre d'application**. Ils contiennent **7 trous** (`___TODO_n___`)
à compléter : chacun teste une notion clé.

---

## 00 · Préparation — ⏱ 4 min

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab19 && cd ~/labs/lab19
cp ~/k8s-debutant/jour-3/LAB-19-Cas-integratif/manifestes/*.yaml .
ls
# Les images de l'application doivent être présentes dans les nœuds :
minikube image load taskflow-frontend:v1
minikube image ls | grep taskflow
```

**✅ Résultat attendu** : `taskflow-api:v1`, `taskflow-api:v2` et `taskflow-frontend:v1` sont listées.

> [!TIP]
> Il manque `taskflow-frontend:v1` dans Docker ? `cd ~/labs/lab07 && docker compose build frontend`.

Libérez de la mémoire si besoin (on n'a plus besoin de `api-demo`) :

```bash
kubectl delete deployment api-demo --ignore-not-found
kubectl delete svc api-demo --ignore-not-found
```

---

## 01 · Namespace, configuration et secrets — ⏱ 4 min

Ouvrez `01-config.yaml` et complétez le **TODO 1**.

**🖥️ Terminal**

```bash
nano 01-config.yaml
kubectl apply -f 00-namespace.yaml -f 01-config.yaml
kubectl config set-context --current --namespace=taskflow     # on travaille dans taskflow
kubectl get configmap,secret
```

**✅ Résultat attendu** : `configmap/api-config` et `secret/db-secret` présents.

---

## 02 · La base de données — ⏱ 5 min

Complétez le **TODO 2** dans `02-db.yaml`, puis :

```bash
kubectl apply -f 02-db.yaml
kubectl get pvc,pods -l app=db -w      # Ctrl+C quand le pod db est 1/1
```

**✅ Résultat attendu** : PVC `db-data` en `Bound`, pod `db-…` en `1/1 Running`.

> [!IMPORTANT]
> **🏁 Checkpoint** — Pourquoi la stratégie du Deployment `db` est-elle `Recreate` et non `RollingUpdate` ?

---

## 03 · Le cache — ⏱ 2 min

```bash
kubectl apply -f 03-cache.yaml
kubectl get pods -l app=cache
```

---

## 04 · L'API — ⏱ 6 min

Complétez les **TODO 3, 4 et 5** dans `04-api.yaml`.

```bash
kubectl apply -f 04-api.yaml
kubectl rollout status deployment api
kubectl get endpointslices -l kubernetes.io/service-name=api
```

**✅ Résultat attendu** : 2 pods `api` en `1/1` ; l'EndpointSlice du Service `api` contient **2 adresses**.

Test interne :

```bash
kubectl run test --rm -i --image=busybox:1.36 --restart=Never -- wget -qO- http://api:5000/api/ready
```

**✅ Résultat attendu** : `{"status":"ready"}`

> [!WARNING]
> Pods `api` en `0/1` ? C'est la **readiness** : l'API ne joint pas la base ou le cache. Vérifiez TODO 1 (nom du Service),
> TODO 3 (clé du mot de passe) avec `kubectl logs` et `kubectl describe`. C'est exactement le LAB-18 !

---

## 05 · Le frontend et l'Ingress — ⏱ 5 min

Complétez le **TODO 6** dans `06-ingress.yaml`.

```bash
kubectl apply -f 05-frontend.yaml -f 06-ingress.yaml
kubectl get pods -l app=frontend
kubectl get ingress taskflow                       # attendre l'ADDRESS
grep -q taskflow.local /etc/hosts || echo "$(minikube ip) taskflow.local" | sudo tee -a /etc/hosts
curl -s http://taskflow.local | grep "<title>"
curl -s http://taskflow.local/api/info ; echo
```

**✅ Résultat attendu** : `<title>TaskFlow</title>` puis le JSON de l'API (`"version":"v1"`, `"visits":1`…).

Ouvrez `http://taskflow.local` dans un navigateur (ajoutez la ligne `IP-de-minikube taskflow.local` au fichier hosts **de votre poste**
si besoin, ou utilisez un tunnel SSH) et créez 3 tâches. 🎉

---

## 06 · Autoscaling et segmentation — ⏱ 4 min

Complétez le **TODO 7** dans `07-hpa.yaml`.

```bash
kubectl apply -f 07-hpa.yaml -f 08-networkpolicy.yaml
kubectl get hpa api
```

Vérifiez la NetworkPolicy : un pod quelconque ne doit **plus** joindre la base.

```bash
kubectl run intrus --rm -i --image=busybox:1.36 --restart=Never -- nc -zv -w 3 db 5432
curl -s http://taskflow.local/api/tasks | head -c 120 ; echo      # l'application, elle, fonctionne toujours
```

**✅ Résultat attendu** : `nc` échoue (`timed out`) ; l'application répond normalement.

---

## 07 · Les tests de résilience — ⏱ 8 min

Réalisez **chaque** test et notez le résultat — c'est ce que vérifiera le formateur.

| # | Test | Commande | Résultat attendu |
|---|---|---|---|
| T1 | Persistance | `kubectl delete pod -l app=db` puis, une fois le nouveau pod prêt, `curl -s http://taskflow.local/api/tasks` | les tâches sont **toujours là** |
| T2 | Auto-réparation | `kubectl delete pod -l app=api` | 2 nouveaux pods en quelques secondes |
| T3 | Répartition | `for i in 1 2 3 4 5 6; do curl -s http://taskflow.local/api/info; echo; done` | plusieurs `hostname` différents |
| T4 | Readiness | `kubectl scale deployment cache --replicas=0` puis `kubectl get pods -l app=api` | pods api en **0/1** (pas redémarrés) ; remettre `--replicas=1` |
| T5 | Mise à jour sans coupure | dans un 2ᵉ terminal : `while true; do curl -s -o /dev/null -w '%{http_code} ' http://taskflow.local/api/info; sleep 0.3; done` ; puis `kubectl set image deployment/api api=taskflow-api:v2` | uniquement des `200` ; ensuite `/api/info` contient `"message":"Nouveauté de la v2 !"` |
| T6 | Rollback | `kubectl rollout undo deployment/api` puis `curl -s http://taskflow.local/api/info` | le champ `message` a disparu (retour à l'image v1) |

> [!NOTE]
> Après T5, `"version"` affiche toujours `v1` : cette valeur vient de la **ConfigMap** `api-config`, pas de l'image.
> Pour la changer : `kubectl patch configmap api-config -p '{"data":{"APP_VERSION":"v2"}}'` **puis** `kubectl rollout restart deployment/api`.
> Pourquoi le redémarrage est-il nécessaire ? *(Indice : `envFrom`, LAB-13.)*

---

## ⭐ 08 · Supervision (si la pile du LAB-17 est installée) — ⏱ 2 min

```bash
kubectl apply -f 09-servicemonitor.yaml
```

Dans Prometheus : `sum by (pod) (rate(taskflow_requests_total{namespace="taskflow"}[1m]))`.
Dans Grafana : dashboard **Kubernetes / Compute Resources / Namespace (Pods)** → namespace `taskflow`.

---

## 09 · Analyse (en groupe) — ⏱ en fin de lab ou à l'oral

Répondez en 2–3 phrases à chaque question :

1. Quels composants sont **stateless** et peuvent être multipliés ? Lesquels sont **stateful** ? Quelle limite a notre base de données ?
2. Que faudrait-il changer pour passer en **production** sur AKS/EKS/GKE ? (pensez stockage, images, secrets, TLS, sauvegardes)
3. Comparez avec la version **Docker Compose** du LAB-07 : qu'apporte Kubernetes ? Qu'est-ce qui est plus complexe ?

> 💬 *Éléments de réponse — vu en correction collective avec le formateur.*

---

## 🔑 Correction des TODO

> 💬 *Ouvrir la correction — vu en correction collective avec le formateur.*

---

## 🧹 Nettoyage (fin de formation)

```bash
kubectl config set-context --current --namespace=default
kubectl delete namespace taskflow
# Tout supprimer : bash ~/k8s-debutant/setup/cleanup.sh
```

---

## 📝 À retenir

- Une application réelle = **un assemblage** d'objets simples, reliés par des **noms** (Services, ConfigMaps, Secrets, PVC) et des **labels**.
- Ordre logique : namespace → configuration → données → back-end → front-end → exposition → autoscaling / sécurité / supervision.
- Chaque propriété (persistance, auto-réparation, zéro coupure, scaling) se **teste** : un déploiement n'est fini que lorsqu'il est **vérifié**.
