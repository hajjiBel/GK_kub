# 📝 Quiz — Jour 1 matin : conteneurs et isolation

> 8 questions · 10 minutes · une seule bonne réponse par question sauf mention contraire

**1.** Quelle est la principale différence entre une machine virtuelle et un conteneur ?
- A. Le conteneur embarque son propre noyau
- B. Le conteneur partage le noyau de l'hôte
- C. La VM démarre plus vite
- D. Il n'y a pas de différence technique

**2.** Que fait `docker run nginx` si l'image n'est pas présente localement ?
- A. Il renvoie une erreur
- B. Il la télécharge depuis le registry, puis crée et démarre le conteneur
- C. Il la construit depuis un Dockerfile
- D. Il démarre un conteneur vide

**3.** Un conteneur s'arrête dès que…
- A. on ferme le terminal
- B. son processus principal se termine
- C. on supprime l'image
- D. 24 heures se sont écoulées

**4.** Quel mécanisme du noyau limite la mémoire et la CPU d'un conteneur ?
- A. Les namespaces
- B. chroot
- C. Les cgroups
- D. iptables

**5.** Quel namespace permet au conteneur de voir son processus comme le PID 1 ?
- A. NET
- B. UTS
- C. PID
- D. IPC

**6.** Un conteneur limité à `--memory 64m` dépasse sa limite. Que se passe-t-il ?
- A. Il est ralenti
- B. Il est tué par l'OOM Killer (code de sortie 137)
- C. Il utilise le swap sans limite
- D. Docker augmente la limite automatiquement

**7.** Quelle commande ouvre un shell dans un conteneur **déjà démarré** ?
- A. `docker run -it web sh`
- B. `docker attach web sh`
- C. `docker exec -it web sh`
- D. `docker start -i web`

**8.** On supprime un conteneur dans lequel on avait modifié un fichier. On en relance un depuis la même image. Le fichier modifié…
- A. est conservé
- B. a disparu : la modification était dans la couche du conteneur
- C. est conservé seulement si l'image est `latest`
- D. est sauvegardé dans le registry

---

> 💬 *Corrigé — vu en correction collective avec le formateur.*
