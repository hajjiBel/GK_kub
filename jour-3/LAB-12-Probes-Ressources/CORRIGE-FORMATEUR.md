# LAB 12 — Corrigé formateur

> Réservé au formateur : exclu de l'édition participant. Réponses aux prédictions, aux questions, résolution de la
> mission DevOps, solution du défi final et grille d'évaluation.

---

## 1. Réponses aux prédictions

| Étape | Prédiction | Réponse |
|---|---|---|
| 2 | Le Pod `api` redémarre-t-il quand PostgreSQL tombe ? | **Non**. `Running 0/1`, `RESTARTS 0`, adresse `ready=false` ; le client reçoit `Connection refused`. |
| 3 | Quand le conteneur `fige` redémarre-t-il ? Même nom, même IP ? | Vers **35–40 s** (blocage à 20 s + 2 échecs × 5 s + 5 s de délai de grâce). **Même nom, même IP** ; le message de blocage est dans `logs --previous`. |
| 4 | Redémarrages au bout de 90 s ? | `lent-avec-startup` : 0, `1/1`. `lent-sans-startup` : plusieurs, puis `CrashLoopBackOff`. |
| 5 | Pod à 10 Gi ? | Il **reste Pending** : l'objet est valide, c'est le scheduler qui ne trouve aucun nœud. |
| 5 | Ordre d'expulsion ? | BestEffort, Burstable, Guaranteed. |
| 6 | Dernier message de `gourmand` ? Code ? | **Moins** de 64 (≈ 50–55 Mo : l'interpréteur occupe déjà ~10 Mo). Code **137**. |
| 7 | Ordre des messages ? Durée ? | `[1]` → `[2]` → `[3]`, environ **8–9 s** (3 s de preStop + 5 s d'arrêt). |

## 2. Réponses aux questions

1. Le kubelet calcule la condition *Ready* du Pod à partir de la readiness ; le contrôleur d'EndpointSlices la recopie,
   et kube-proxy ne programme que les adresses prêtes. Avec deux réplicas, le trafic va au Pod sain, sans erreur visible.
2. Redémarrage de conteneur : décidé par le **kubelet**, dans le **même** Pod (nom, IP, nœud et volumes inchangés,
   `RESTARTS` augmente). Recréation : décidée par le **contrôleur ReplicaSet** quand un Pod disparaît ; c'est un
   **nouveau** Pod (nouveau nom, nouvelle IP, éventuellement un autre nœud).
3. La mémoire **réservée** : somme des requests des Pods du nœud, comparée à sa mémoire allouable. Pas la consommation.
4. Augmenter la limite si le besoin est légitime et **mesuré** (`kubectl top`, Prometheus), ou corriger l'application
   (fuite, traitement par lots ou en flux). Une limite qu'il faut sans cesse augmenter cache souvent une fuite.
5. **Oui**. Avec 4 s de délai et 3 s de preStop, il ne reste qu'1 s après SIGTERM : SIGKILL arrive avant `[3]`.

À faire verbaliser à l'étape 3 : le code 137 vient de ce que `sh`, processus n°1 du conteneur, ignore SIGTERM faute
de gestionnaire ; d'où l'importance de gérer SIGTERM (étape 7) et d'utiliser `exec` dans les scripts d'entrée.

---

## 3. Exercice — mission DevOps : résolution

| Incident | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| 1 `mission-api` | `Running 0/1`, Service sans endpoint prêt (`ep mission-api` → `ready=false`) | `describe` → *Readiness probe failed: … 503* ; `kubectl port-forward deploy/mission-api 5000:5000 &` puis `curl -s localhost:5000/api/ready` → *could not translate host name "postgresql"* ; `kubectl exec deploy/mission-api -- env \| grep DB_HOST` vs `kubectl get svc` | `DB_HOST=postgresql` alors que le Service s'appelle **`db`** | `kubectl set env deployment/mission-api DB_HOST=db` | pod `1/1`, `ep mission-api` → `ready=true`, `kubectl exec client -- wget -qO- http://mission-api:5000/api/ready` → `ready` |
| 2 `mission-web` | `RESTARTS` qui augmente puis `CrashLoopBackOff` | `describe` → *Liveness probe failed: … dial tcp …:8080: connect: connection refused* ; `logs --previous` : nginx démarre normalement puis reçoit un signal d'arrêt (il ne plante pas : il est **tué**) | liveness sur le port **8080**, nginx écoute sur **80** | `kubectl patch deployment mission-web --type=json -p '[{"op":"replace","path":"/spec/template/spec/containers/0/livenessProbe/httpGet/port","value":80}]'` | `RESTARTS` stable à 0 sur le nouveau pod pendant 1 min |
| 3 `mission-export` | `CrashLoopBackOff` | `describe` → *Last State: Terminated, Reason: OOMKilled, Exit Code: 137* ; `logs --previous` s'arrête après « Chargement des 100 Mo… » | l'application a besoin de ~110 Mi, limite à **64 Mi** | `kubectl set resources deployment/mission-export --requests=memory=128Mi --limits=memory=192Mi` | pod `Running`, logs : « Export prêt », `kubectl top pod` ≈ 110 Mi |
| 4 `mission-paiement` | lors d'un `rollout restart`, les logs de l'ancien pod s'arrêtent après « SIGTERM reçu… », jamais « transactions terminées » | `logs -f` pendant le restart ; `kubectl get deploy mission-paiement -o jsonpath='{.spec.template.spec.terminationGracePeriodSeconds}'` → `3` | il faut 8 s pour finir, le délai de grâce n'est que de 3 s → SIGKILL | `kubectl patch deployment mission-paiement -p '{"spec":{"template":{"spec":{"terminationGracePeriodSeconds":20}}}}'` (+ éventuellement un `preStop` `sleep 3` si le pod est derrière un Service) | nouveau `rollout restart` : l'ancien pod affiche « transactions terminées, arrêt propre » |

Points à faire verbaliser pendant la correction collective :
- incident 1 = **readiness** (retrait du trafic) ; incident 2 = **liveness** (redémarrages) : deux symptômes très différents ;
- incident 2 : `logs --previous` montre que l'application **n'a pas planté** → la cause est la sonde, pas le code ;
- incident 3 : la preuve est dans *Last State*, pas dans les logs ;
- incident 4 : un problème qui n'apparaît **que pendant les mises à jour** → regarder le cycle de terminaison.

---

## 4. Défi final — solution de référence

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: api-prod
spec:
  replicas: 2                                   # E1
  selector:
    matchLabels: { app: api-prod }
  template:
    metadata:
      labels: { app: api-prod }
    spec:
      terminationGracePeriodSeconds: 30         # E5 : 30 s au total
      containers:
        - name: api
          image: taskflow-api:v1
          imagePullPolicy: IfNotPresent
          ports:
            - containerPort: 5000
          env:
            - { name: DB_HOST, value: "db" }
            - { name: DB_NAME, value: "taskflow" }
            - { name: REDIS_HOST, value: "cache" }
            - name: DB_USER
              valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_USER } }
            - name: DB_PASSWORD
              valueFrom: { secretKeyRef: { name: db-secret, key: POSTGRES_PASSWORD } }
          resources:                            # E1 : Guaranteed
            requests: { cpu: 250m, memory: 256Mi }
            limits:   { cpu: 250m, memory: 256Mi }
          startupProbe:                         # E2 : jusqu'à 12 × 5 s = 60 s
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 5
            failureThreshold: 12
          livenessProbe:                        # E3
            httpGet: { path: /api/health, port: 5000 }
            periodSeconds: 10
            failureThreshold: 3
          readinessProbe:                       # E4
            httpGet: { path: /api/ready, port: 5000 }
            periodSeconds: 5
            timeoutSeconds: 3
          lifecycle:                            # E5 : 5 s pour se retirer du trafic
            preStop:
              exec: { command: ["sleep", "5"] }
---
apiVersion: v1
kind: Service
metadata:
  name: api-prod
spec:
  selector: { app: api-prod }
  ports:
    - port: 5000
      targetPort: 5000
```

> ⚠️ L'image `taskflow-api` est basée sur `python:3.12-slim`, qui contient `sleep` : le preStop `["sleep", "5"]` fonctionne.
> Accepter aussi un Service absent du rendu si le stagiaire prouve la readiness autrement (colonne READY).

**Commandes de preuve attendues**

| Exigence | Preuve |
|---|---|
| E1 | `kubectl get deploy api-prod` (2/2) et `kubectl get pods -l app=api-prod -o custom-columns=N:.metadata.name,QOS:.status.qosClass` → `Guaranteed` |
| E2–E4 | `kubectl describe pod <pod>` → lignes `Startup`, `Liveness`, `Readiness` avec les bons chemins et seuils |
| E4 | `kubectl scale deployment db --replicas=0` → pods `0/1`, `ep api-prod` → `ready=false`, **sans** redémarrage ; puis remettre à 1 |
| E5 | `kubectl get deploy api-prod -o jsonpath='{.spec.template.spec.terminationGracePeriodSeconds}'` → 30 ; `time kubectl delete pod <pod>` → ≥ 5 s |

**Barème du défi** (critère « Autonomie », 2 points) : 2 = les 5 exigences respectées et prouvées ; 1 = 3–4 exigences ; 0 = moins.

---

## 5. Grille d'évaluation du lab (/20)

| Critère | Où l'observer | Points |
|---|---|---|
| Compréhension des sondes (readiness, liveness, startup) | étapes 2 à 4 : prédictions, questions 1–2 | 3 |
| Configuration des ressources (requests, limits, Pending) | étape 5, question 3 | 3 |
| Compréhension QoS et OOMKilled | étapes 5–6, question 4 | 3 |
| Cycle de vie et arrêt gracieux | étape 7, question 5 | 2 |
| Diagnostic des incidents (démarche en 5 étapes) | exercice : tableau de la mission | 4 |
| Justification et interprétation des résultats | réponses écrites ou orales | 3 |
| Autonomie et bonnes pratiques | défi final | 2 |
| **Total** | | **20** |
