# 📝 Quiz — Jour 2 après-midi : orchestrateurs et premiers pas Kubernetes

> 8 questions · 10 minutes

**1.** Dans le modèle **CaaS**, qui gère l'orchestrateur ?
- A. Le client
- B. Le fournisseur cloud
- C. Personne
- D. Le développeur de l'application

**2.** Quel composant stocke l'état du cluster ?
- A. kubelet
- B. kube-proxy
- C. etcd
- D. kube-scheduler

**3.** Quel composant choisit le nœud sur lequel un nouveau pod sera placé ?
- A. kube-apiserver
- B. kube-scheduler
- C. kubelet
- D. CoreDNS

**4.** Quel agent tourne sur **chaque** nœud et lance réellement les conteneurs ?
- A. kubelet
- B. etcd
- C. kube-controller-manager
- D. Le dashboard

**5.** On supprime un pod géré par un Deployment de 3 replicas. Que se passe-t-il ?
- A. Il reste 2 pods
- B. Le cluster passe en erreur
- C. Un nouveau pod est créé pour revenir à 3 (réconciliation)
- D. Le Deployment est supprimé

**6.** Quel fichier `kubectl` lit-il pour savoir à quel cluster se connecter ?
- A. `/etc/kubernetes/kubelet.conf`
- B. `~/.kube/config`
- C. `/etc/hosts`
- D. `~/.docker/config.json`

**7.** Quelle commande montre les **événements** d'un pod (idéale pour un premier diagnostic) ?
- A. `kubectl logs pod/x`
- B. `kubectl describe pod x`
- C. `kubectl get pod x`
- D. `kubectl top pod x`

**8.** En RBAC, quel objet **relie** un compte de service à un ensemble de permissions ?
- A. Role
- B. ServiceAccount
- C. RoleBinding
- D. Namespace

---

> 💬 *Corrigé — vu en correction collective avec le formateur.*
