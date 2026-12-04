# 📝 QCM final — Kubernetes : orchestrer et déployer des conteneurs

> 25 questions · 15 minutes · individuel · une seule bonne réponse par question
> **Seuil de validation conseillé : 15/25**

Nom : ………………………………… Date : …………………

### Conteneurs et Docker

**1.** Un conteneur est avant tout :
A. une petite machine virtuelle · B. un processus Linux isolé par namespaces et limité par cgroups · C. un fichier ZIP · D. un hyperviseur

**2.** L'option `-v donnees:/var/lib/postgresql/data` crée :
A. un bind mount · B. un tmpfs · C. un volume nommé · D. une image

**3.** Dans un Dockerfile, l'instruction qui fixe l'utilisateur d'exécution est :
A. `RUN` · B. `USER` · C. `WORKDIR` · D. `ENTRYPOINT`

**4.** Pourquoi éviter `latest` en production ?
A. Il est plus lent · B. On ne sait plus exactement quelle version tourne et le rollback devient incertain · C. Il est payant · D. Kubernetes le refuse

**5.** Dans Docker Compose, le nom d'un service est aussi :
A. le nom de l'image · B. son nom DNS sur le réseau du projet · C. le nom du volume · D. le port exposé

### Architecture Kubernetes

**6.** Le point d'entrée unique de toutes les requêtes vers le cluster est :
A. etcd · B. kubelet · C. kube-apiserver · D. kube-proxy

**7.** Le principe de fonctionnement fondamental de Kubernetes est :
A. l'exécution de scripts dans l'ordre · B. la réconciliation entre état voulu et état réel · C. la virtualisation matérielle · D. la réplication d'etcd

**8.** Avec Minikube et le driver docker, un nœud du cluster est :
A. une VM VirtualBox · B. un conteneur Docker de la machine hôte · C. un pod · D. un processus kubectl

**9.** Quelle commande change le namespace par défaut du contexte courant ?
A. `kubectl namespace dev` · B. `kubectl config set-context --current --namespace=dev` · C. `kubectl use dev` · D. `kubectl get ns dev`

**10.** `kubectl auth can-i delete pods --as system:serviceaccount:dev:lecteur` sert à :
A. supprimer des pods · B. tester les droits RBAC d'une identité · C. créer un compte · D. afficher des logs

### Objets et exploitation

**11.** Quels champs se retrouvent dans tout manifeste Kubernetes ?
A. `name, image, port, replicas` · B. `apiVersion, kind, metadata, spec` · C. `from, run, cmd, expose` · D. `services, volumes, networks`

**12.** Un Service retrouve ses pods grâce :
A. à leur nom · B. à leur IP · C. à son sélecteur de labels · D. à leur nœud

**13.** Un pod reste en `Pending`. Première commande à taper :
A. `kubectl logs` · B. `kubectl describe pod` · C. `kubectl exec` · D. `kubectl delete`

**14.** `ImagePullBackOff` signifie le plus souvent :
A. l'application plante · B. le nom ou le tag de l'image est incorrect (ou registry inaccessible) · C. pas assez de mémoire · D. un problème DNS interne

**15.** Une liveness probe qui échoue entraîne :
A. le retrait du pod du Service · B. le redémarrage du conteneur · C. la suppression du nœud · D. un rollback automatique

**16.** La classe QoS `Guaranteed` est obtenue quand :
A. il n'y a aucune ressource déclarée · B. requests = limits pour CPU et mémoire · C. limits > requests · D. le pod a 3 replicas

**17.** Le Secret Kubernetes protège les données :
A. par chiffrement AES systématique · B. par encodage base64, à compléter par RBAC et chiffrement d'etcd · C. par un mot de passe · D. il ne les protège pas du tout et n'est pas recommandé

**18.** Le provisionnement dynamique de volumes est assuré par :
A. le PVC · B. la StorageClass · C. le kubelet · D. le Service

### Déploiement, exposition, supervision

**19.** L'objet utilisé au quotidien pour une application stateless est :
A. Pod · B. ReplicaSet · C. Deployment · D. DaemonSet

**20.** Avec `maxSurge: 1` et `maxUnavailable: 0` sur 4 replicas, pendant la mise à jour il y a au plus :
A. 3 pods · B. 4 pods · C. 5 pods · D. 8 pods

**21.** La commande pour revenir à la version précédente d'un Deployment est :
A. `kubectl rollout undo deployment/api` · B. `kubectl rollback api` · C. `kubectl delete deployment api` · D. `kubectl apply --previous`

**22.** Un Blue-Green sur Kubernetes se réalise en :
A. changeant le sélecteur du Service d'une version à l'autre · B. supprimant le namespace · C. augmentant maxSurge · D. redémarrant le cluster

**23.** Pour exposer 10 applications web derrière une seule adresse, avec routage par chemin, on utilise :
A. 10 Services LoadBalancer · B. un Ingress · C. des NodePort · D. un DaemonSet

**24.** Le HPA a absolument besoin :
A. d'un Ingress · B. de metrics-server et de `requests.cpu` sur les pods · C. d'un PVC · D. de Prometheus

**25.** Prometheus collecte les métriques d'une application :
A. en recevant des e-mails · B. en allant lire (scrape) régulièrement son endpoint `/metrics` · C. en lisant etcd · D. via `kubectl logs`

---

> 💬 *Corrigé (formateur) — vu en correction collective avec le formateur.*
