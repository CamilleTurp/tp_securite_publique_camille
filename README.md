# Mise en Place de l'Environnement

Nous allons utiliser **Docker** pour créer un environnement isolé contenant un serveur et un client vulnérables.

---

## Créer la structure du projet

**Ouvrez VDN!!!!**

Ouvrez un terminal et créez un répertoire pour le TP :

```bash
mkdir tp-crime
cd tp-crime
wget https://limewire.com/d/utht7#sfS2T6qB9Z
unzip tp_securiter_camille-main(1).zip
cd tp_securiter_camille
docker login https://codefirst.iut.uca.fr/gitlab -u gitlab+deploy-token-6 -p gldt-6vxnmDFsSzLJL6646ruh
docker-compose up -d
```
SI LE WGET MARCHE PAS FAIRE UN 
```bash
git clone https://codefirst.iut.uca.fr/gitlab/caturpinet/tp_securiter_camille.git
```

Dans le docker compose on monte deux conteneurs : un serveur TLS vulnérable (vieille OpenSSL avec compression activée) et un client/attaquant qui va interagir avec le serveur.

---

## Terminal 2 — Capture des paquets (tcpdump) — Linux

Dans un nouveau terminal (Linux) :

1. **Lister les interfaces** réseau (avec `tcpdump`) pour repérer l'interface loopback (`br`) ou celle qui capture le entre les conteneurs docker :

```bash
sudo tcpdump -D
```

Chercher le `br-*********` (la chaîne que vous avez).
Normalement c'est le 3ᵉ.
C'est sur cette interface que les échanges se font.

2. **Capturer le trafic** sur le port 4433 avec `tcpdump` et sauvegarder dans un fichier pcap :

```bash
touch capture.pcap
sudo tcpdump -i br-********** -nn -s0 'tcp port 4433' -w capture.pcap
```

Ce fichier `capture.pcap` contiendra tous les paquets observés.

Pour ouvrir le fichier pcap dans Wireshark :

Dans un nouveau terminal : 

```bash
wireshark capture.pcap
```

---

## Terminal 3 — Shell du conteneur attacker

Ouvrez un troisième terminal et connectez-vous au shell du conteneur `attacker` :

```bash
docker exec -it crime-attacker bash
```

Toutes les commandes d'attaque seront lancées depuis ce terminal.

---

# Partie 1

### Envoyer une requête de référence
### Contexte rapide (qui fait quoi)

* **Qui envoie** : le *conteneur attacker* (tu es dans `docker exec -it crime-attacker bash`).
* **À qui** : au *serveur vulnérable* du TP, accessible comme `crime-server:4433` depuis le conteneur attacker.
* **Pourquoi** : on veut mesurer la **taille du flux chiffré** (paquet TLS) quand le payload contrôlé par l'attaquant **ne** contient **aucune** correspondance avec le secret (cookie). Cette mesure servira de **baseline** (référence) pour détecter ensuite une amélioration de la compression quand on enverra un payload qui **correspond** partiellement au secret.
* **Remarque pédagogique** : dans ce TP on inclut volontairement l'en-tête `Cookie: session=supersecret_cookie` dans la requête envoyée par l'attaquant pour simuler la présence d'une donnée secrète dans la même unité compressée que le paramètre `p`. Dans la vraie vie, un attaquant exploite une interaction entre la donnée qu'il contrôle (paramètres) et la donnée secrète (cookie envoyé par le navigateur). Ici c'est simulé pour faire la démonstration.

---

### Décryptage de la commande fournie

```bash
printf 'GET /?p=ABCDEFG HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n' \
| openssl s_client -connect crime-server:4433 -servername localhost -CAfile /certs/server.crt -crlf -ign_eof
```

* `printf 'GET /?p=ABCDEFG... HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n'`

  * construit **manuellement** une requête HTTP GET.
  * `/?p=ABCDEFG...` : le paramètre `p` contient une suite de lettre — **aucune** de ces lettres ne correspond au cookie secret.
  * `Cookie: session=supersecret_cookie` : on place ici le secret pour qu'il soit **dans la même entité** que `p` lorsque la compression est appliquée (même objet à compresser côté serveur).
* Le `| openssl s_client -connect crime-server:4433 ...` :

  * `openssl s_client` ouvre une **connexion TLS** vers le serveur (`crime-server` sur le port `4433`) et envoie la requête HTTP telle quelle **sur TLS** (simule un client HTTPS).
  * `-servername localhost` : indique le nom du serveur (SNI).
  * `-CAfile /certs/server.crt` : fichier de certificat pour valider la connexion TLS (ici pour l'environnement du TP).
  * `-crlf` : envoie `\r\n` correctement (retours chariot + saut de ligne) pour terminer la requête HTTP.
  * `-ign_eof` : empêche openssl de fermer la connexion si l'entrée standard se termine (utile ici).

---

### Analyse de la requête

Observer que la requête a bien fonctionné. Dans l'en-tête de la réponse, le code de réponse devrait être 200.

1. **Trouver l’algorithme de compression dans la réponse de la requête, dans la partie SSL-Session.**

  **Quel algorithme est utilisé ?**


### Ce que l'on observe et pourquoi c'est utile

1. **Pourquoi mesurer maintenant ?**

   * Le payload `p=ABCDEFG...` est *choisi pour ne contenir aucune sous-chaîne commune* avec le cookie `supersecret_cookie`.
   * Donc la compression **ne** trouvera **pas** de références entre `p` et le cookie → **pas** d'économie (ou très peu) produite par la compression.
   * La taille du paquet TLS résultant (après compression puis chiffrement) représente la **baseline** : c'est la taille qu'on obtiendra quand il n'y a **pas** d'alignement entre ce que l'attaquant contrôle et le secret.

2. **Que regarder exactement dans Wireshark ?**

  * Le fichier `capture.pcap` contient les paquets TLS échangés (chiffrés) entre `attacker` et `server`.
   * Ouvre `capture.pcap` dans Wireshark. S’il est déjà ouvert, cliquez sur « Recharger » en haut, au milieu.
   * Localise la trame TLS correspondant à ta requête (regarde le paquet `Application Data` envoyé par le client).
   * Regarde **`frame.len`** ou la longueur du **TLS Record → Application Data** (selon la vue Wireshark). `frame.len` donne la longueur totale de la trame sur le réseau ; il est préférable de vérifier le champ `TLS Record Layer: Application Data` pour mesurer la **taille utile chiffrée**.
   * Note précisément cette valeur : c'est ta **taille de référence** (ex. `104` octets). Garde-la pour comparer.

---

### Pourquoi cette taille sert de référence

* La taille réseau visible **n'est pas** la longueur du texte en clair : elle reflète la **taille après compression**, puis après chiffrement (la longueur du chiffré, plus overhead TLS).
* Si, plus tard, tu envoies un payload qui **partage** une sous-chaîne avec le cookie, la compression va **réutiliser** cette sous-chaîne (pointeur dans LZ77) → la portion compressée sera **plus petite** → la taille du paquet chiffré observée baissera par rapport à la baseline.
* Donc : **baseline = situation sans correspondance** ; toute baisse significative par rapport à la baseline indique une **correspondance** probable entre ton payload et le secret.

### Envoyer une requête avec une correspondance

Maintenant, envoyez une requête où le payload (`secret`) correspond à une partie du cookie :

```bash
printf 'GET /?p=ABCDEFGsecret HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n' \
| openssl s_client -connect crime-server:4433 -servername localhost -CAfile /certs/server.crt -crlf -ign_eof
```

Regardez à nouveau `capture.pcap`. Vous devriez voir une même taille pour plus de caractere  !s

**Question :** Pourquoi la deuxième trame est-elle de même taille alors que la quantité de texte envoyée est similaire ?

---

# Partie 2 : Exploitation Manuelle Guidée

Votre mission : retrouver le secret complet `supersecret_cookie` en utilisant la méthode observée.

### Dérouler l'attaque

Vous pouvez supprimer et recréer le fichier capture.pcap, puis relancer le dump et wireshark pour cet exercice.

```bash
rm capture.pcap
touch capture.pcap
sudo tcpdump -i br-********** -nn -s0 'tcp port 4433' -w capture.pcap
```

```bash
wireshark capture.pcap
```

Suivez la logique suivante : envoyez les requêtes depuis le terminal `attacker` et observez les tailles dans `capture.pcap`. L'astuce est de toujours envoyer un payload de **même longueur totale** en complétant avec un caractère neutre (ex. `A`).

#### 1. Obtenez la taille de référence (baseline)

Le secret à trouver est `supersecret_cookie`. Nous allons utiliser un payload de **7 caractères** pour nos tests. Lancez la commande suivante et notez la taille du paquet affichée dans `capture.pcap`. Ce sera notre référence.

Payload : `p=ABCDEFG` (7 Lettres)

Commande :

```bash
printf 'GET /?p=ABCDEFG HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n' \
| openssl s_client -connect crime-server:4433 -servername localhost -CAfile /certs/server.crt -crlf -ign_eof
```

Résultat (exemple) : `capture.pcap` affiche `106`. C'est notre baseline.

#### 2. Devinez le premier caractère

Testez chaque lettre en première position, en complétant avec 7 lettres

* Test avec `a` : `p=aABCDEFG`
* Test avec `b` : `p=bABCDEFG`
* ...
* Test avec `s` : `p=sABCDEFG`

Pour les lettres incorrectes, la taille restera probablement à `106`. Lorsque vous testez `s`, la **compression** sera plus efficace parce que `s` est le premier caractère du secret `supersecret_cookie` — !!!!!!!!!!!! la compression crée une référence entre le `s` de notre message et celui du cookie, la taille observée restera la même.

Commande pour `s` :

```bash
printf 'GET /?p=sABCDEFG HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n' \
| openssl s_client -connect crime-server:4433 -servername localhost -CAfile /certs/server.crt -crlf -ign_eof
```

#### 3. Devinez le deuxième caractère

Supposons que le secret connu est `s`. Maintenant testez des payloads commençant par `s` suivi d'une lettre, puis complétez avec les lettres

* Test avec `sa` : `p=saABCDEFG`
* Test avec `sb` : `p=sbABCDEFG`
* ...
* Test avec `su` : `p=suABCDEFG`

La taille de référence pour cette étape est la meilleure taille trouvée à l'étape précédente (ex. `105`). Le test avec `su` produira **la même** taille, elle n'augmente pas alors qu'on rajoute 1 caractére — donc le deuxième caractère est `u`.

Commande pour `su` :

```bash
printf 'GET /?p=suABCDEFG HTTP/1.1\r\nHost: localhost\r\nCookie: session=supersecret_cookie\r\n\r\n' \
| openssl s_client -connect crime-server:4433 -servername localhost -CAfile /certs/server.crt -crlf -ign_eof
```

#### 4. Continuez !

Répétez le processus : ajoutez le caractère trouvé au secret connu et testez toutes les possibilités pour le caractère suivant, toujours en complétant avec les lettres pour garder longueure de réference. Continuez jusqu'à retrouver tout `supersecret_cookie`.

---

## Conclusion et Contre-mesures

Félicitations — vous avez exfiltré une donnée secrète d'un flux chiffré **sans casser le chiffrement** ! Vous avez exploité une fuite d'information involontaire : un **canal auxiliaire** (ici la variation de taille après compression).

### Contre-mesures contre CRIME / BREACH / TIME

* **Désactiver la compression TLS** : Solution la plus radicale et efficace. TLS moderne (1.3+) atténue déjà ces risques en désactivant certains mécanismes de compression.
* **Ajouter du bruit / padding** : Insérer un remplissage aléatoire (padding) dans les requêtes pour masquer la taille réelle, rendant l'attaque moins fiable.
* **Séparer les contextes** : Ne pas compresser simultanément des données contrôlées par l'utilisateur (ex. paramètres d'URL) et des données secrètes (ex. en-têtes `Cookie`).

---

*Fin du TP.*
