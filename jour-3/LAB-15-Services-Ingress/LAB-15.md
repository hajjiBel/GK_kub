<h1 align="center">LAB 15 — Services, DNS, Ingress et NetworkPolicy</h1>

<p align="center"><em>Les Pods naissent et meurent, leurs IP changent : donnez à TaskFlow une adresse stable, une entrée HTTP unique, et un réseau cloisonné.</em></p>

<p align="center"><b>Belgacem Hajji</b> · Consultant-formateur DevOps &amp; Cloud</p>

## 🎯 Objectifs

À la fin de ce lab, vous saurez :

- donner une **adresse stable** à un groupe de Pods avec un **Service ClusterIP** ;
- utiliser le **DNS** du cluster pour la découverte de services ;
- exposer une application à l'extérieur : **NodePort**, **LoadBalancer**, puis **Ingress** ;
- cloisonner le trafic entre Pods avec une **NetworkPolicy**.

---

## 1. Mise en situation

L'API TaskFlow tourne en plusieurs Pods (LAB 14), mais leurs IP changent à chaque recréation. Le frontend doit les
joindre par un **nom fixe**, les utilisateurs doivent accéder au site par **une seule adresse**, et l'équipe sécurité
exige que seuls les Pods autorisés puissent joindre un service.

| Besoin | Objet Kubernetes |
|---|---|
| Une adresse stable et répartie vers les Pods | Service (ClusterIP) |
| Trouver un service par son nom | DNS du cluster (CoreDNS) |
| Accéder depuis l'extérieur | NodePort, LoadBalancer, Ingress |
| Restreindre qui peut joindre qui | NetworkPolicy |

> [!TIP]
> 🔮 Les encadrés **Prédiction** vous demandent d'anticiper le résultat : écrivez votre réponse avant d'exécuter.

### Environnement du lab

Cluster Minikube avec les addons **ingress** et le CNI **Calico** (LAB 09) ; Deployment et Service `api-demo` du LAB 14.
Travaillez dans `~/labs/lab15`.

---

## 2. Notions théoriques

### 2.1 Le Service

Un **Service** fournit un **nom** et une **IP virtuelle** fixes, et répartit le trafic vers les Pods qui portent les
labels de son **sélecteur**. La liste des IP de ces Pods, tenue à jour automatiquement, est publiée dans des
**EndpointSlices**. Sur chaque nœud, **kube-proxy** programme les règles qui redirigent l'IP du Service vers ces Pods.

![Un Service répartit le trafic vers les Pods sélectionnés](img/lab15-service.svg)

### 2.2 Les types de Service

![Les types de Service et l'Ingress](img/lab15-types.svg)

| Type | Accessible depuis | Usage |
|---|---|---|
| `ClusterIP` (défaut) | l'intérieur du cluster | communication entre microservices |
| `NodePort` | `IP-de-n'importe-quel-nœud:30000-32767` | tests, environnements sans load balancer |
| `LoadBalancer` | une IP externe fournie par le cloud | exposition en production (AKS, EKS, GKE) |
| `ExternalName` | — (alias DNS) | nommer un service **externe** (base managée…) |
| Ingress *(pas un Service)* | une entrée HTTP(S) unique | plusieurs applications web derrière une seule adresse |

### 2.3 Le DNS du cluster

**CoreDNS** donne à chaque Service un nom de la forme `service.namespace.svc.cluster.local`. Dans le **même** namespace,
le nom court suffit (`http://api`) ; depuis un autre namespace, on ajoute le namespace (`http://api.taskflow`).

### 2.4 Ingress et NetworkPolicy

Un **Ingress** décrit des règles de routage HTTP (hôte + chemin → Service) ; elles sont appliquées par un **contrôleur
Ingress** (ici NGINX, installé par l'addon). Une **NetworkPolicy** est un pare-feu entre Pods, appliqué par le plugin
réseau (Calico) : dès qu'une politique sélectionne un Pod, seul le trafic qu'elle autorise lui parvient.

![Routage HTTP par un Ingress](img/lab15-ingress.svg)

---

## 3. Énoncé

1. Exposez trois Pods `whoami` derrière un Service ClusterIP et observez la répartition.
2. Montrez que les EndpointSlices suivent les Pods.
3. Utilisez le DNS du cluster, y compris entre namespaces.
4. Exposez whoami avec un NodePort.
5. Créez un Service LoadBalancer et un ExternalName.
6. Routez `formation.local/api` vers l'API et `formation.local/` vers whoami avec un Ingress.
7. Restreignez l'accès à whoami avec une NetworkPolicy.
8. (Bonus) Sécurisez l'Ingress en HTTPS.

---

## 4. Réalisation pas à pas

### Étape 1 — Un Service ClusterIP

L'image `traefik/whoami` répond en affichant le **nom du Pod** qui a traité la requête : idéal pour voir la
répartition. Le Service `whoami` sélectionne les Pods `app=whoami` ; son `port` est celui qu'on appelle, son
`targetPort` celui du conteneur. On teste depuis un Pod `client`, car une ClusterIP n'est joignable que de l'intérieur.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`whoami.yaml`](manifestes/whoami.yaml)

```yaml
# Application de démonstration whoami : 3 Pods qui renvoient leur nom et leur adresse IP,
# et un Service ClusterIP qui sert de point d'accès unique devant eux.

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
      # Label utilisé par le Service pour trouver les Pods.
      labels: { app: whoami }
    spec:
      containers:
        - name: whoami
          image: traefik/whoami:v1.10.1
          ports:
            - containerPort: 80
---
# Service ClusterIP : joignable uniquement depuis l'intérieur du cluster,
# par son nom DNS (whoami) ou par son adresse virtuelle (ClusterIP).
apiVersion: v1
kind: Service

metadata:
  name: whoami

spec:
  type: ClusterIP
  # Les Pods ciblés : tous ceux qui portent le label app=whoami.
  selector:
    app: whoami
  ports:
    # port : celui du Service ; targetPort : celui du conteneur.
    - port: 80
      targetPort: 80
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Préparer le dossier du lab et copier les manifestes
mkdir -p ~/labs/lab15 && cd ~/labs/lab15
cp ~/Kub_participant/jour-3/LAB-15-Services-Ingress/manifestes/*.yaml .

# 2. Créer whoami et son Service, puis attendre la fin du déploiement
kubectl apply -f whoami.yaml
kubectl rollout status deployment whoami

# 3. Afficher le Service et ses adresses (EndpointSlice)
kubectl get svc whoami
kubectl get endpointslices -l kubernetes.io/service-name=whoami

# 4. Créer un Pod client et attendre qu'il soit prêt
kubectl run client --image=busybox:1.36 --labels=role=client -- sleep 3600
kubectl wait --for=condition=Ready pod/client

# 5. Appeler le Service six fois et afficher le Pod qui répond
kubectl exec client -- sh -c 'for i in 1 2 3 4 5 6; do wget -qO- http://whoami | grep Hostname; done'
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME     TYPE        CLUSTER-IP     EXTERNAL-IP   PORT(S)   AGE
whoami   ClusterIP   10.96.45.12    <none>        80/TCP    10s
NAME           ADDRESSTYPE   PORTS   ENDPOINTS
whoami-x7k2p   IPv4          80      10.244.1.5,10.244.2.8,10.244.0.9
Hostname: whoami-6f7c9d8b5-2kx9q
Hostname: whoami-6f7c9d8b5-p8zt4
Hostname: whoami-6f7c9d8b5-vh7mn
…
```

🔍 **Lecture du résultat**

- ✅ Une IP fixe pour le Service, trois IP de Pods dans l'EndpointSlice.
- ✅ Les noms des trois Pods alternent : le trafic est réparti.

### Étape 2 — Les EndpointSlices suivent les Pods

Le contrôleur d'EndpointSlices surveille les Pods qui correspondent au sélecteur : leur liste est mise à jour à chaque
création, suppression ou changement d'état. Le client, lui, continue d'appeler le même nom.

> [!IMPORTANT]
> 🔮 **Prédiction** — On passe whoami à 1 replica. Combien d'adresses contiendra l'EndpointSlice ? Le client devra-t-il
> changer d'adresse ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Passer whoami à 1 réplica, puis afficher les adresses du Service
kubectl scale deployment whoami --replicas=1 && sleep 5
kubectl get endpointslices -l kubernetes.io/service-name=whoami

# 2. Appeler le Service depuis le Pod client
kubectl exec client -- wget -qO- http://whoami | grep Hostname

# 3. Revenir à 3 réplicas
kubectl scale deployment whoami --replicas=3
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME           ADDRESSTYPE   PORTS   ENDPOINTS
whoami-x7k2p   IPv4          80      10.244.1.5
Hostname: whoami-6f7c9d8b5-2kx9q
```

### Étape 3 — La découverte de services par DNS

Chaque Pod reçoit un fichier `/etc/resolv.conf` qui pointe vers CoreDNS et liste des **domaines de recherche** : c'est
pourquoi le nom court `whoami` fonctionne dans le namespace `default`. Pour un Service d'un autre namespace, on ajoute
son namespace au nom.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Résoudre le nom court du Service
kubectl exec client -- nslookup whoami

# 2. Afficher la configuration DNS du Pod
kubectl exec client -- cat /etc/resolv.conf

# 3. Résoudre un Service d'un autre namespace (nom.namespace)
kubectl exec client -- nslookup kube-dns.kube-system

# 4. Appeler le Service api-demo par son nom
kubectl exec client -- wget -qO- http://api-demo:5000/api/info ; echo
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Name:   whoami.default.svc.cluster.local
Address: 10.96.45.12
search default.svc.cluster.local svc.cluster.local cluster.local
nameserver 10.96.0.10
Name:   kube-dns.kube-system.svc.cluster.local
Address: 10.96.0.10
{"app":"taskflow-api","hostname":"api-demo-6d8f7b9c5d-x2k9l",…}
```

🔍 **Lecture du résultat**

- ✅ `whoami` est résolu en `whoami.default.svc.cluster.local`, l'IP du Service.
- ✅ L'API du LAB 14 est joignable par son nom de Service, `api-demo`.

### Étape 4 — Exposer à l'extérieur : NodePort

Un Service **NodePort** ouvre le même port (entre 30000 et 32767) sur **tous les nœuds** : une requête reçue par
n'importe quel nœud est redirigée vers un Pod du Service, où qu'il se trouve.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`whoami-nodeport.yaml`](manifestes/whoami-nodeport.yaml)

```yaml
# Service NodePort : expose les Pods whoami sur un port des nœuds du cluster,
# pour les joindre depuis l'extérieur avec http://<IP-du-nœud>:30080.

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
      # Entre 30000 et 32767 ; sans cette ligne, le port est attribué automatiquement.
      nodePort: 30080
```

> [!IMPORTANT]
> 🔮 **Prédiction** — Le port 30080 répondra-t-il sur un nœud qui n'héberge aucun Pod whoami ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer le Service NodePort
kubectl apply -f whoami-nodeport.yaml

# 2. Appeler le port 30080 sur le premier nœud, puis sur le deuxième
curl -s http://$(minikube ip):30080 | grep Hostname
curl -s http://$(minikube ip -n minikube-m02):30080 | grep Hostname
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
Hostname: whoami-6f7c9d8b5-p8zt4
Hostname: whoami-6f7c9d8b5-vh7mn
```

🔍 **Lecture du résultat**

- ✅ Les deux nœuds répondent : kube-proxy redirige depuis **chaque** nœud.

### Étape 5 — LoadBalancer et ExternalName

Un Service **LoadBalancer** demande au fournisseur cloud une IP publique ; sans cloud, elle reste `<pending>`.
`minikube tunnel` simule ce fournisseur. Un **ExternalName**, lui, n'a ni IP ni Pods : c'est un **alias DNS** vers un
nom externe.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Créer un Service LoadBalancer, puis afficher son IP externe
kubectl expose deployment whoami --name=whoami-lb --type=LoadBalancer --port=80
kubectl get svc whoami-lb

# 2. Terminal 2 : simuler le load balancer du cloud (peut demander le mot de passe sudo)
minikube tunnel

# 3. Terminal 1 : afficher à nouveau l'IP externe, puis l'appeler
kubectl get svc whoami-lb
curl -s http://$(kubectl get svc whoami-lb -o jsonpath='{.status.loadBalancer.ingress[0].ip}') | grep Hostname

# 4. Créer un alias DNS vers un nom externe (ExternalName), puis le résoudre
kubectl create service externalname base-externe --external-name=db.exemple.com
kubectl exec client -- nslookup base-externe 2>/dev/null | grep -i canonical
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME        TYPE           CLUSTER-IP      EXTERNAL-IP   PORT(S)
whoami-lb   LoadBalancer   10.105.12.40    <pending>     80:31544/TCP
whoami-lb   LoadBalancer   10.105.12.40    10.105.12.40  80:31544/TCP     ← avec le tunnel
Hostname: whoami-6f7c9d8b5-2kx9q
base-externe.default.svc.cluster.local  canonical name = db.exemple.com
```

> [!NOTE]
> Sur AKS, EKS ou GKE, chaque Service LoadBalancer crée un vrai load balancer, facturé. Exposer 10 applications coûte
> 10 load balancers : d'où l'intérêt de l'Ingress.

Arrêtez `minikube tunnel` (`Ctrl+C`) puis : `kubectl delete svc whoami-lb whoami-np base-externe`.

### Étape 6 — Ingress : une entrée HTTP, plusieurs applications

L'Ingress `formation` déclare deux règles pour l'hôte `formation.local` : le chemin `/api` vers le Service `api-demo`,
tout le reste vers `whoami`. Le contrôleur NGINX (namespace `ingress-nginx`) lit cet objet et se reconfigure. Le nom
`formation.local` doit pointer vers l'IP de Minikube : on l'ajoute à `/etc/hosts`.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`ingress.yaml`](manifestes/ingress.yaml)

```yaml
# Ingress : un point d'entrée HTTP unique pour le nom formation.local.
# Les requêtes sont routées vers deux Services selon le chemin de l'URL.

apiVersion: networking.k8s.io/v1
kind: Ingress

metadata:
  name: formation

spec:
  # Le contrôleur qui applique ces règles (addon ingress de Minikube).
  ingressClassName: nginx
  rules:
    # Seules les requêtes adressées à ce nom d'hôte sont concernées.
    - host: formation.local
      http:
        paths:
          # /api et tout ce qui commence par /api : vers le Service de l'API (LAB-14).
          - path: /api
            pathType: Prefix
            backend:
              service:
                name: api-demo
                port:
                  number: 5000
          # Tout le reste : vers le Service whoami.
          - path: /
            pathType: Prefix
            backend:
              service:
                name: whoami
                port:
                  number: 80
```

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Vérifier que le contrôleur Ingress tourne
kubectl get pods -n ingress-nginx

# 2. Créer l'Ingress, puis attendre que ADDRESS soit rempli (~30 s)
kubectl apply -f ingress.yaml
kubectl get ingress formation

# 3. Associer formation.local à l'IP du cluster
echo "$(minikube ip) formation.local" | sudo tee -a /etc/hosts

# 4. Tester les deux routes de l'Ingress : /api, puis /
curl -s http://formation.local/api/info ; echo
curl -s http://formation.local/ | grep -E "Hostname|GET"
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
NAME        CLASS   HOSTS             ADDRESS        PORTS   AGE
formation   nginx   formation.local   192.168.49.2   80      30s
{"app":"taskflow-api","hostname":"api-demo-6d8f7b9c5d-x2k9l",…}
Hostname: whoami-6f7c9d8b5-p8zt4
GET / HTTP/1.1
```

🔍 **Lecture du résultat**

- ✅ Une seule adresse, deux applications, choisies selon le **chemin** de la requête.

> [!TIP]
> Sans modifier `/etc/hosts` : `curl -H "Host: formation.local" http://$(minikube ip)/api/info`.

### Étape 7 — NetworkPolicy : qui a le droit de parler à qui ?

Par défaut, tous les Pods peuvent joindre tous les Pods. La politique ci-dessous **protège** les Pods `app=whoami` : en
entrée, seuls les Pods étiquetés `role=client` sont autorisés, sur le port 80. Tout autre trafic entrant vers whoami
est bloqué par Calico.

📄 $\color{#8250df}{\textsf{Fichier}}$ [`netpol-whoami.yaml`](manifestes/netpol-whoami.yaml)

```yaml
# NetworkPolicy : un pare-feu au niveau des Pods, appliqué par le CNI (Calico).
# Elle limite le trafic entrant vers les Pods whoami à une liste de sources autorisées.

apiVersion: networking.k8s.io/v1
kind: NetworkPolicy

metadata:
  name: whoami-acces-restreint

spec:
  # Les Pods PROTÉGÉS par cette politique.
  podSelector:
    matchLabels:
      app: whoami
  # Le sens du trafic filtré : ENTRANT.
  policyTypes: ["Ingress"]
  ingress:
    # Un flux autorisé : le port TCP 80…
    - ports:
        - protocol: TCP
          port: 80
      # … depuis ces sources (liste complétée plus bas).
      from:
        - podSelector:
            matchLabels:
              role: client
```

![Effet de la NetworkPolicy](img/lab15-netpol.svg)

> [!IMPORTANT]
> 🔮 **Prédiction** — Une fois la politique appliquée, qui pourra encore joindre whoami : le Pod `client` ? un Pod
> `intrus` sans label ? le contrôleur Ingress ?

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Appliquer la NetworkPolicy
kubectl apply -f netpol-whoami.yaml

# 2. Tester l'accès depuis le Pod client
kubectl exec client -- wget -qO- -T 3 http://whoami | grep Hostname

# 3. Tester l'accès depuis un Pod intrus, sans label
kubectl run intrus --rm -i --image=busybox:1.36 --restart=Never -- wget -qO- -T 3 http://whoami

# 4. Tester l'accès à travers l'Ingress
curl -s -m 5 http://formation.local/ | grep Hostname || echo "❌ plus de réponse via l'Ingress"
```

❌ $\color{#cf222e}{\textsf{Résultat attendu : accès bloqués (voulu)}}$

```text
Hostname: whoami-6f7c9d8b5-vh7mn
wget: download timed out
❌ plus de réponse via l'Ingress
```

🔍 **Lecture du résultat**

- ✅ Le client autorisé passe ; l'intrus est bloqué.
- ⚠️ Le contrôleur Ingress est **lui aussi** un Pod, sans le label `role=client` : il est bloqué. Une politique doit
  lister **tous** les flux légitimes. Autorisons son namespace :

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Autoriser aussi le namespace du contrôleur Ingress
cat >> netpol-whoami.yaml <<'EOF'
        # Deuxième source autorisée : les Pods du namespace du contrôleur Ingress.
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: ingress-nginx
EOF

# 2. Appliquer la politique modifiée, puis tester à travers l'Ingress
kubectl apply -f netpol-whoami.yaml
curl -s http://formation.local/ | grep Hostname
```

> [!WARNING]
> Les lignes ajoutées complètent la liste `from:` (elles sont au même niveau que `- podSelector:`) : c'est pour cela que
> `from:` a été placé en dernier dans le fichier. Vérifiez avec `kubectl get networkpolicy whoami-acces-restreint -o yaml`.

> [!NOTE]
> Les NetworkPolicies sont appliquées par le **plugin CNI** : Calico les applique, certains CNI basiques les ignorent
> silencieusement.

### ⭐ Étape 8 — (Bonus) Ingress sécurisé en HTTPS

Un Ingress peut terminer le **TLS** : le certificat est stocké dans un Secret de type `tls`, et la section `tls` de
l'Ingress l'associe à un nom d'hôte. Le contrôleur redirige alors HTTP vers HTTPS. En production, le certificat est
délivré automatiquement par **cert-manager** et Let's Encrypt.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Générer un certificat autosigné pour formation.local
openssl req -x509 -nodes -days 30 -newkey rsa:2048 -keyout tls.key -out tls.crt -subj "/CN=formation.local"

# 2. Stocker le certificat dans un Secret de type tls
kubectl create secret tls formation-tls --cert=tls.crt --key=tls.key

# 3. Activer le TLS sur l'Ingress
kubectl patch ingress formation --type merge -p '{"spec":{"tls":[{"hosts":["formation.local"],"secretName":"formation-tls"}]}}'

# 4. Tester en HTTPS, puis afficher le code de réponse en HTTP
curl -k -s https://formation.local/api/info ; echo
curl -s -o /dev/null -w "%{http_code}\n" http://formation.local/
```

✅ $\color{#1a7f37}{\textsf{Résultat attendu}}$

```text
{"app":"taskflow-api",…}
308
```

---

## 5. Exercice

### 5.1 Mission de diagnostic

Le fichier [`mission-services.yaml`](manifestes/mission-services.yaml) déploie une application `catalogue` exposée de
trois façons défectueuses.

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# 1. Déployer l'application de la mission, puis lister ses objets
kubectl apply -f mission-services.yaml
kubectl get deploy,svc,ingress -l mission=lab15

# 2. Appeler les Services catalogue-a et catalogue-b depuis le Pod client
kubectl exec client -- wget -qO- -T 3 http://catalogue-a ; kubectl exec client -- wget -qO- -T 3 http://catalogue-b

# 3. Appeler l'application à travers l'Ingress
curl -s -H "Host: catalogue.local" http://$(minikube ip)/ | head -3
```

| Objet | Symptôme | Commande décisive | Cause | Correction | Preuve |
|---|---|---|---|---|---|
| Service `catalogue-a` | | | | | |
| Service `catalogue-b` | | | | | |
| Ingress `catalogue` | | | | | |

> [!TIP]
> Comparez toujours trois choses : le **sélecteur** du Service et les **labels** des Pods ; le **targetPort** et le
> **port du conteneur** ; le **port** visé par l'Ingress et le **port** du Service.

### 5.2 Défi en autonomie

| N° | Exigence |
|---|---|
| E1 | Créez en une commande impérative un Service ClusterIP `whoami2` pour le Deployment whoami |
| E2 | Ajoutez à l'Ingress une règle `/whoami` → Service whoami ; quel chemin whoami reçoit-il ? |
| E3 | Écrivez une NetworkPolicy « tout interdire en entrée » pour le namespace, testez-la, puis supprimez-la |

**Questions**

1. Que contient un EndpointSlice et qui le met à jour ?
2. Quel est le nom DNS complet du Service `api` du namespace `taskflow` ?
3. Combien de load balancers cloud faut-il pour exposer 10 applications web : avec des Services LoadBalancer ? avec un Ingress ?
4. Pourquoi la NetworkPolicy a-t-elle bloqué le contrôleur Ingress ?

---

## 6. Nettoyage

🖥️ $\color{#0969da}{\textsf{Commandes}}$

```bash
# Supprimer la NetworkPolicy, les objets de la mission, le Pod client et le Secret TLS
kubectl delete networkpolicy whoami-acces-restreint --ignore-not-found
kubectl delete -f mission-services.yaml --ignore-not-found
kubectl delete pod client --ignore-not-found
kubectl delete secret formation-tls --ignore-not-found
```

> [!NOTE]
> Gardez `whoami`, `api-demo` et l'Ingress `formation` : ils servent au LAB 16.

---

## 📌 À retenir

| Notion | L'essentiel |
|---|---|
| Service | nom + IP stables, répartition vers les Pods sélectionnés par **label** |
| EndpointSlice | les IP des Pods prêts, mises à jour automatiquement |
| DNS | `service.namespace.svc.cluster.local` ; nom court dans le même namespace |
| Exposition | ClusterIP (interne) ⊂ NodePort (port sur chaque nœud) ⊂ LoadBalancer (IP du cloud) |
| Ingress | une entrée HTTP(S), routage par hôte et chemin ; nécessite un contrôleur |
| NetworkPolicy | pare-feu entre Pods, appliqué par le CNI ; lister **tous** les flux légitimes |
