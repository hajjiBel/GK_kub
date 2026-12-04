# 📝 Quiz — Jour 3 matin : Pods, santé, configuration, Deployments

> 8 questions · 10 minutes

**1.** Les conteneurs d'un même Pod partagent… *(2 réponses)*
- A. la même adresse IP
- B. la même image
- C. les volumes déclarés dans le Pod
- D. le même nom

**2.** Un pod est en `CrashLoopBackOff`. Quelle commande donne le plus vite la cause ?
- A. `kubectl logs <pod> --previous`
- B. `kubectl get nodes`
- C. `kubectl delete pod <pod>`
- D. `kubectl top pod <pod>`

**3.** La **readiness probe** d'un pod échoue. Que fait Kubernetes ?
- A. Il redémarre le conteneur
- B. Il retire le pod des endpoints du Service (plus de trafic)
- C. Il supprime le Deployment
- D. Rien

**4.** Un pod sans `requests` ni `limits` est de classe QoS…
- A. Guaranteed
- B. Burstable
- C. BestEffort
- D. Critical

**5.** On modifie une ConfigMap utilisée via `envFrom`. Que faut-il faire pour que l'application voie la nouvelle valeur ?
- A. Rien, c'est automatique
- B. Redémarrer les pods (ex. `kubectl rollout restart`)
- C. Supprimer la ConfigMap
- D. Redémarrer le cluster

**6.** Les données d'un Secret sont stockées…
- A. chiffrées en AES par défaut
- B. encodées en base64 (ce n'est pas du chiffrement)
- C. hachées en SHA-256
- D. en clair dans l'image

**7.** Quel objet représente la **demande** de stockage faite par une application ?
- A. PersistentVolume
- B. StorageClass
- C. PersistentVolumeClaim
- D. emptyDir

**8.** Le HPA indique `cpu: <unknown>/50%`. Cause la plus probable ?
- A. Le pod n'a pas de `requests.cpu` (ou metrics-server absent)
- B. Trop de replicas
- C. Le Service n'existe pas
- D. L'image est trop grosse

---

> 💬 *Corrigé — vu en correction collective avec le formateur.*
