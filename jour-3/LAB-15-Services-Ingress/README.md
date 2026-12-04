# LAB-15 — Services, DNS, Ingress et NetworkPolicy

> **Jour 3 · ⏱ 45 min (+ 10 min ⭐ bonus) · Niveau ★★☆**

## 🎯 Objectifs

- Donner une **adresse stable** à un groupe de pods avec un **Service** (ClusterIP).
- Utiliser le **DNS interne** du cluster pour la découverte de services.
- Exposer une application à l'extérieur : **NodePort**, **LoadBalancer**, puis **Ingress** (routage HTTP par chemin).
- Segmenter le réseau avec une **NetworkPolicy**.

---

## 🧠 Le concept en 3 minutes

### Pourquoi un Service ?

Les pods sont **éphémères** : ils naissent, meurent, changent d'IP à chaque recréation, et sont plusieurs.
Un **Service** fournit **un nom et une IP fixes** et **répartit** le trafic vers les pods qui portent le bon **label**.

```mermaid
flowchart LR
    C["🫛 client"] -->|"http://whoami"| S["🔀 Service whoami<br/>ClusterIP 10.96.45.12<br/>selector: app=whoami"]
    S --> P1["🫛 whoami-1<br/>10.244.1.5"]
    S --> P2["🫛 whoami-2<br/>10.244.2.8"]
    S --> P3["🫛 whoami-3<br/>10.244.0.9"]
```

> ☎️ **Analogie** : le Service est le **standard téléphonique** d'une entreprise. Vous appelez toujours le même numéro,
> le standard vous passe un conseiller disponible. Les conseillers peuvent changer, le numéro reste.

### Les types de Service

```mermaid
flowchart TB
    EXT(["🌍 extérieur"])
    subgraph CL["Cluster"]
        LB["LoadBalancer<br/>IP publique (cloud)"] --> NP["NodePort<br/>port 30000-32767 sur CHAQUE nœud"] --> CIP["ClusterIP<br/>IP interne uniquement"] --> PODS["🫛🫛🫛 pods"]
        ING["Ingress<br/>routage HTTP : hôte + chemin"] --> CIP
    end
    EXT --> LB
    EXT --> NP
    EXT --> ING
```

| Type | Accessible depuis | Usage |
|---|---|---|
| **ClusterIP** (défaut) | l'intérieur du cluster | communication entre microservices (api → db) |
| **NodePort** | `IP-de-n'importe-quel-nœud:30xxx` | tests, environnements sans load balancer |
| **LoadBalancer** | une IP externe fournie par le cloud | exposer un service en production (AKS, EKS, GKE) |
| **ExternalName** | — (alias DNS) | donner un nom interne à un service **externe** (base managée…) |
| **Ingress** *(pas un Service)* | une seule entrée HTTP/HTTPS | plusieurs applications web derrière un même point d'entrée |

> [!NOTE]
> Qui fait le travail ? **kube-proxy** (sur chaque nœud) programme les règles réseau qui redirigent l'IP du Service vers les pods ;
> **CoreDNS** traduit les noms ; le **contrôleur Ingress** (ici NGINX) est un reverse-proxy qui lit les objets Ingress.

---

## 01 · Un Service ClusterIP — ⏱ 10 min

L'image `traefik/whoami` répond en affichant le **nom du pod** qui a traité la requête : idéal pour voir la répartition.

**📄 Fichier : `whoami.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: whoami
spec:
  replicas: 3
  selector:
    matchLabels: { app: whoami }
  template:
    metadata:
      labels: { app: whoami }
    spec:
      containers:
        - name: whoami
          image: traefik/whoami:v1.10.1
          ports:
            - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: whoami
spec:
  type: ClusterIP
  selector:
    app: whoami          # ← les pods ciblés
  ports:
    - port: 80           # port du Service
      targetPort: 80     # port du conteneur
```

**🖥️ Terminal**

```bash
mkdir -p ~/labs/lab15 && cd ~/labs/lab15
nano whoami.yaml
kubectl apply -f whoami.yaml
kubectl get svc whoami
kubectl get endpointslices -l kubernetes.io/service-name=whoami
kubectl get pods -l app=whoami -o wide
```

**✅ Résultat attendu** : le Service a une `CLUSTER-IP` (ex. `10.96.45.12`) ; l'EndpointSlice liste **les 3 IP des pods**.

```text
NAME     TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
whoami   ClusterIP   10.96.45.12    <none>        80/TCP    10s

NAME           ADDRESSTYPE   PORTS   ENDPOINTS
whoami-x7k2p   IPv4          80      10.244.1.5,10.244.2.8,10.244.0.9
```

Testez depuis un pod **client** :

```bash
kubectl run client --image=busybox:1.36 --labels=role=client -- sleep 3600
kubectl wait --for=condition=Ready pod/client
kubectl exec client -- sh -c 'for i in 1 2 3 4 5 6; do wget -qO- http://whoami | grep Hostname; done'
```

**✅ Résultat attendu** : les noms des 3 pods alternent.

```text
Hostname: whoami-6f7c9d8b5-2kx9q
Hostname: whoami-6f7c9d8b5-p8zt4
Hostname: whoami-6f7c9d8b5-2kx9q
Hostname: whoami-6f7c9d8b5-vh7mn
...
```

**Les endpoints suivent les pods** : réduisez à 1 replica et regardez la liste se mettre à jour.

```bash
kubectl scale deployment whoami --replicas=1
kubectl get endpointslices -l kubernetes.io/service-name=whoami
kubectl scale deployment whoami --replicas=3
```

> [!IMPORTANT]
> **🏁 Checkpoint** — Un Service dont le `selector` contient une faute de frappe (`app: whoamii`) : que contiennent ses endpoints ?
> Que reçoit le client ? *(Vous rencontrerez ce cas au LAB-18.)*

---

## 02 · La découverte de services par DNS — ⏱ 5 min

**🖥️ Terminal**

```bash
kubectl exec client -- nslookup whoami
kubectl exec client -- cat /etc/resolv.conf
```

**✅ Résultat attendu**

```text
Name:   whoami.default.svc.cluster.local
Address: 10.96.45.12

search default.svc.cluster.local svc.cluster.local cluster.local
nameserver 10.96.0.10
```

Le nom complet d'un Service suit toujours le même modèle :

```text
whoami . default . svc . cluster.local
└ nom ┘  └ namespace ┘     └ domaine du cluster ┘
```

```bash
kubectl exec client -- nslookup kube-dns.kube-system         # un service d'un autre namespace
kubectl exec client -- wget -qO- http://api-demo:5000/api/info ; echo   # l'API du LAB-14
```

> [!TIP]
> Dans le **même namespace**, le nom court suffit (`http://whoami`). Depuis **un autre namespace** : `http://whoami.default`.
> C'est pour cela que le frontend TaskFlow peut simplement appeler `http://api:5000`.

---

## 03 · Exposer à l'extérieur : NodePort — ⏱ 5 min

**📄 Fichier : `whoami-nodeport.yaml`**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: whoami-np
spec:
  type: NodePort
  selector:
    app: whoami
  ports:
    - port: 80
      targetPort: 80
      nodePort: 30080      # entre 30000 et 32767 (sinon attribué automatiquement)
```

**🖥️ Terminal**

```bash
kubectl apply -f whoami-nodeport.yaml
kubectl get nodes -o custom-columns=NOM:.metadata.name,IP:.status.addresses[0].address
curl -s http://$(minikube ip):30080 | grep Hostname                 # via le nœud control-plane
curl -s http://$(minikube ip -n minikube-m02):30080 | grep Hostname # via un worker
```

**✅ Résultat attendu** : les deux appels répondent — le port 30080 est ouvert **sur tous les nœuds**, même ceux qui n'hébergent pas le pod.

---

## 04 · LoadBalancer et ExternalName — ⏱ 5 min

**🖥️ Terminal**

```bash
kubectl expose deployment whoami --name=whoami-lb --type=LoadBalancer --port=80
kubectl get svc whoami-lb
```

**✅ Résultat attendu** : `EXTERNAL-IP <pending>` — il n'y a pas de cloud pour fournir une IP publique.

Minikube peut **simuler** le load balancer du cloud. Dans un **second terminal** :

```bash
minikube tunnel        # laissez tourner ; peut demander votre mot de passe sudo
```

```bash
kubectl get svc whoami-lb                      # EXTERNAL-IP attribuée
curl -s http://$(kubectl get svc whoami-lb -o jsonpath='{.status.loadBalancer.ingress[0].ip}') | grep Hostname
```

> [!NOTE]
> Sur AKS, EKS ou GKE, créer un Service `LoadBalancer` provisionne **automatiquement** un vrai load balancer du cloud
> (avec une IP publique facturée). Un par Service : c'est vite coûteux, d'où l'intérêt de l'**Ingress**.

Arrêtez `minikube tunnel` (`Ctrl+C`). Un **ExternalName** n'est qu'un alias DNS :

```bash
kubectl create service externalname base-externe --external-name=db.exemple.com
kubectl exec client -- nslookup base-externe 2>/dev/null | grep -i canonical
```

**✅ Résultat attendu** : `base-externe.default.svc.cluster.local  canonical name = db.exemple.com`

```bash
kubectl delete svc whoami-lb whoami-np base-externe
```

---

## 05 · Ingress : une entrée HTTP, plusieurs applications — ⏱ 10 min

On veut **une seule adresse** `formation.local` qui envoie `/api` vers l'API TaskFlow et `/` vers whoami.

```mermaid
flowchart LR
    U(["🌍 http://formation.local"]) --> IC["🚪 Contrôleur Ingress<br/>NGINX"]
    IC -->|"/api/…"| S1["Service api-demo:5000"] --> A["🫛🫛 api-demo"]
    IC -->|"/ (le reste)"| S2["Service whoami:80"] --> W["🫛🫛🫛 whoami"]
```

```bash
kubectl get pods -n ingress-nginx       # le contrôleur installé par l'addon (LAB-09)
```

**📄 Fichier : `ingress.yaml`**

```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  name: formation
spec:
  ingressClassName: nginx
  rules:
    - host: formation.local
      http:
        paths:
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: api-demo
                port:
                  number: 5000
          - path: /
            pathType: Prefix
            backend:
              service:
                name: whoami
                port:
                  number: 80
```

**🖥️ Terminal**

```bash
kubectl apply -f ingress.yaml
kubectl get ingress formation        # attendez que la colonne ADDRESS soit remplie (~30 s)
echo "$(minikube ip) formation.local" | sudo tee -a /etc/hosts
curl -s http://formation.local/api/info ; echo
curl -s http://formation.local/ | grep -E "Hostname|GET"
```

**✅ Résultat attendu** : `/api/info` est servi par l'API TaskFlow, `/` par whoami.

```text
{"app":"taskflow-api","hostname":"api-demo-6d8f7b9c5d-x2k9l","uptime_s":812,"version":"v1","visits":null}
Hostname: whoami-6f7c9d8b5-p8zt4
GET / HTTP/1.1
```

> [!TIP]
> Sans modifier `/etc/hosts`, on peut tester avec l'en-tête `Host` :
> `curl -H "Host: formation.local" http://$(minikube ip)/api/info`

> [!IMPORTANT]
> **🏁 Checkpoint** — Combien de load balancers cloud (payants) faudrait-il pour exposer 10 applications web :
> avec des Services `LoadBalancer` ? avec un Ingress ?

---

## 06 · NetworkPolicy : qui a le droit de parler à qui ? — ⏱ 10 min

Par défaut, **tous les pods peuvent joindre tous les pods**. Restreignons l'accès à whoami aux seuls pods étiquetés `role=client`.

```mermaid
flowchart LR
    C["🫛 client<br/>role=client"] -->|"✅ autorisé"| W["🫛 whoami"]
    I["🫛 intrus<br/>(sans label)"] -.->|"❌ bloqué"| W
```

**📄 Fichier : `netpol-whoami.yaml`**

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: whoami-acces-restreint
spec:
  podSelector:
    matchLabels:
      app: whoami              # la politique PROTÈGE ces pods
  policyTypes: ["Ingress"]     # elle filtre le trafic ENTRANT
  ingress:
    - from:
        - podSelector:
            matchLabels:
              role: client     # seuls ces pods peuvent entrer
      ports:
        - protocol: TCP
          port: 80
```

**🖥️ Terminal** — avant la politique, un intrus peut joindre whoami :

```bash
kubectl run intrus --rm -it --image=busybox:1.36 --restart=Never -- wget -qO- -T 3 http://whoami | grep Hostname
```

Appliquez la politique et refaites le test :

```bash
kubectl apply -f netpol-whoami.yaml
kubectl run intrus --rm -it --image=busybox:1.36 --restart=Never -- wget -qO- -T 3 http://whoami
kubectl exec client -- wget -qO- -T 3 http://whoami | grep Hostname
```

**✅ Résultat attendu** : l'intrus obtient `wget: download timed out` ; le client, lui, reçoit toujours sa réponse.

Et l'Ingress ?

```bash
curl -s -m 5 http://formation.local/ | grep Hostname || echo "❌ plus de réponse via l'Ingress"
```

> 💬 *Pourquoi l'Ingress ne fonctionne-t-il plus ? Comment corriger ? — vu en correction collective avec le formateur.*

> [!NOTE]
> Les NetworkPolicies sont appliquées par le **plugin CNI**. Calico les applique ; certains CNI basiques (ex. kindnet) les **ignorent** silencieusement.

---

## ⭐ 07 · Bonus — Ingress sécurisé en HTTPS — ⏱ 10 min

```bash
openssl req -x509 -nodes -days 30 -newkey rsa:2048 \
  -keyout tls.key -out tls.crt -subj "/CN=formation.local"
kubectl create secret tls formation-tls --cert=tls.crt --key=tls.key
```

Ajoutez dans `ingress.yaml`, sous `spec:` (au même niveau que `rules:`) :

```yaml
  tls:
    - hosts: ["formation.local"]
      secretName: formation-tls
```

```bash
kubectl apply -f ingress.yaml
curl -k -s https://formation.local/api/info ; echo        # -k : certificat auto-signé accepté
curl -s -o /dev/null -w "%{http_code} → %{redirect_url}\n" http://formation.local/
```

**✅ Résultat attendu** : réponse en HTTPS ; l'appel HTTP est **redirigé** (`308`) vers HTTPS. En production, le certificat est
délivré automatiquement par **cert-manager** + Let's Encrypt.

---

## 🧹 Nettoyage

```bash
kubectl delete networkpolicy whoami-acces-restreint
kubectl delete pod client
# On GARDE whoami, api-demo et l'Ingress pour le LAB-16
```

---

## 🏋️ Exercices pour aller plus loin

**Exercice 1** — Créez le Service ClusterIP de whoami en **une commande** impérative, sous le nom `whoami2`.

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 2** — Ajoutez une règle d'Ingress : `/whoami` → service whoami. Que renvoie whoami dans la ligne `GET` ?

> 💬 *Solution — vu en correction collective avec le formateur.*

**Exercice 3** — Écrivez une NetworkPolicy « **tout interdire** » en entrée pour tout le namespace `default`.

> 💬 *Solution — vu en correction collective avec le formateur.*

---

## 📝 À retenir

- Un **Service** = nom + IP stables + répartition vers les pods sélectionnés par **label** (endpoints mis à jour automatiquement).
- **DNS** : `service.namespace.svc.cluster.local` ; nom court dans le même namespace.
- **ClusterIP** (interne) ⊂ **NodePort** (port sur chaque nœud) ⊂ **LoadBalancer** (IP du cloud) ; **ExternalName** = alias DNS.
- **Ingress** = une entrée HTTP(S) unique, routage par **hôte** et **chemin**, TLS ; nécessite un **contrôleur**.
- **NetworkPolicy** = pare-feu entre pods (appliqué par le CNI) ; penser à **tous** les flux légitimes.
