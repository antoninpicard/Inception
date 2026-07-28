# Inception — Guide complet (Français)

Ce document explique le projet Inception de A à Z, comme si tu ne connaissais rien à Docker, aux serveurs web, ni aux bases de données. Chaque notion est introduite avant d'être utilisée.

---

## Sommaire

1. [But du projet](#1-but-du-projet)
2. [Ce qui se passe quand tu tapes une URL](#2-ce-qui-se-passe-quand-tu-tapes-une-url)
3. [Les trois services du projet](#3-les-trois-services-du-projet)
4. [Machine Virtuelle vs Docker](#4-machine-virtuelle-vs-docker)
5. [Image, conteneur, Dockerfile](#5-image-conteneur-dockerfile)
6. [Docker Compose](#6-docker-compose)
7. [Le réseau Docker](#7-le-réseau-docker)
8. [Les volumes Docker](#8-les-volumes-docker)
9. [Secrets et variables d'environnement](#9-secrets-et-variables-denvironnement)
10. [Architecture complète du projet](#10-architecture-complète-du-projet)
11. [Ordre de démarrage](#11-ordre-de-démarrage)
12. [PID 1 et les daemons](#12-pid-1-et-les-daemons)
13. [Le Makefile](#13-le-makefile)

---

## 1. But du projet

Inception est un projet du cursus 42 dont l'objectif est d'apprendre l'**administration système** en construisant une infrastructure web complète à partir de zéro, en utilisant Docker.

Résultat concret : tu as un site WordPress fonctionnel, accessible en HTTPS dans un navigateur, avec une vraie base de données qui tourne derrière, le tout dans des conteneurs Docker sur une machine virtuelle.

### Pourquoi c'est important ?

Aujourd'hui, la quasi-totalité des applications web en production ne tournent plus directement sur un serveur nu. Elles sont **conteneurisées** — emballées dans des environnements isolés et reproductibles. Docker est l'outil standard pour faire ça. Savoir construire cette infrastructure, comprendre comment les services se parlent, gérer les secrets, la persistance des données — c'est une compétence de base pour tout développeur ou administrateur système.

### Les règles imposées par le sujet

Le sujet impose des contraintes qui correspondent aux bonnes pratiques du monde réel :
- Tu construis tes propres images Docker depuis une image Debian de base — pas d'images toutes faites sur Docker Hub
- Aucun mot de passe dans le code ni dans Git — tout passe par des secrets Docker
- Chaque service tourne comme le processus principal de son conteneur (on verra pourquoi ça compte)
- HTTPS uniquement, avec TLSv1.2 ou TLSv1.3

---

## 2. Ce qui se passe quand tu tapes une URL

Avant de parler de Docker, il faut comprendre ce que fait concrètement l'infrastructure qu'on construit. Voici ce qui se passe quand quelqu'un ouvre `https://anpicard.42.fr` dans son navigateur :

```
1. Le navigateur veut accéder à "anpicard.42.fr"
   → Il regarde dans /etc/hosts : "127.0.0.1 anpicard.42.fr"
   → Il envoie une requête HTTPS vers 127.0.0.1, port 443

2. NGINX reçoit la requête sur le port 443
   → Il vérifie le certificat TLS (chiffrement de la connexion)
   → La requête demande une page PHP (WordPress)
   → Il la transmet à WordPress via le protocole FastCGI, sur le port 9000

3. WordPress (php-fpm) traite la requête
   → Il exécute le code PHP de WordPress
   → WordPress a besoin de données (articles, config...) → il interroge MariaDB sur le port 3306
   → MariaDB répond avec les données
   → WordPress génère une page HTML et la renvoie à NGINX

4. NGINX renvoie la page HTML au navigateur
   → Le navigateur affiche le site
```

Chacun de ces trois acteurs (NGINX, WordPress, MariaDB) tourne dans son propre conteneur Docker. C'est ça, Inception.

---

## 3. Les trois services du projet

### NGINX — le serveur web et point d'entrée

Un **serveur web** est un programme qui écoute sur un port réseau et répond aux requêtes HTTP/HTTPS. Il sert de "portier" : il reçoit les connexions extérieures et décide quoi en faire.

NGINX est l'un des serveurs web les plus utilisés au monde. Dans ce projet, son rôle est précis :
- Il écoute sur le **port 443** (le port standard pour HTTPS)
- Il **chiffre la connexion** grâce à TLS (voir ci-dessous)
- Il **transmet les requêtes PHP** à WordPress via FastCGI
- C'est le **seul service accessible depuis l'extérieur** — MariaDB et WordPress ne sont joignables que depuis l'intérieur du réseau Docker

#### C'est quoi HTTPS et TLS ?

HTTP est le protocole de communication entre un navigateur et un serveur. Le problème : tout passe en clair sur le réseau. N'importe qui qui intercepte le trafic peut lire les données.

**HTTPS** = HTTP + chiffrement. Le chiffrement est assuré par **TLS** (Transport Layer Security). TLS utilise un **certificat** pour prouver l'identité du serveur et chiffrer la communication. Dans ce projet, on utilise un certificat **auto-signé** — c'est-à-dire qu'on l'a généré nous-mêmes, sans autorité de certification externe. Le navigateur affichera un avertissement ("connexion non sécurisée"), ce qui est normal dans un contexte de développement.

TLSv1.2 et TLSv1.3 sont les deux versions modernes du protocole. Les versions antérieures (TLSv1.0, TLSv1.1) sont considérées comme non sécurisées et interdites dans ce projet.

#### C'est quoi un port ?

Un port est un numéro qui identifie un service sur une machine. Pense à l'adresse IP comme l'adresse d'un immeuble, et au port comme le numéro d'appartement. La machine a une seule adresse IP, mais des centaines de services peuvent tourner dessus, chacun écoutant sur un port différent.

Ports importants dans ce projet :
- **443** — HTTPS (port standard, exposé vers l'extérieur)
- **9000** — FastCGI (communication interne NGINX → WordPress)
- **3306** — MySQL/MariaDB (communication interne WordPress → base de données)

#### C'est quoi FastCGI ?

NGINX est un serveur web, pas un interpréteur PHP. Quand une requête concerne une page PHP (comme WordPress), NGINX ne peut pas l'exécuter lui-même. Il la délègue à php-fpm via le protocole **FastCGI**, qui est simplement un protocole de communication entre un serveur web et un interpréteur de langage (PHP dans notre cas).

### WordPress + php-fpm — le CMS

**WordPress** est un CMS (Content Management System) — un système de gestion de contenu. C'est lui qui fait "tourner" le site : il génère les pages HTML, gère les articles, les utilisateurs, les thèmes, les plugins. WordPress est écrit en PHP.

**php-fpm** (PHP FastCGI Process Manager) est le gestionnaire de processus PHP. C'est lui qui exécute concrètement le code PHP de WordPress. Il écoute sur le port 9000 et répond aux requêtes que NGINX lui envoie via FastCGI.

Dans ce projet, le conteneur WordPress fait tourner **uniquement php-fpm** — pas de serveur web dedans. NGINX s'en charge.

**WP-CLI** est un outil en ligne de commande pour gérer WordPress sans passer par l'interface graphique. Le script d'initialisation du conteneur WordPress l'utilise pour : télécharger WordPress, créer la configuration, installer le site, créer les deux comptes utilisateurs — tout ça automatiquement au premier démarrage.

### MariaDB — la base de données

Une **base de données relationnelle** stocke des données structurées en tables (comme des feuilles Excel reliées entre elles). WordPress y stocke tout : les articles, les pages, les utilisateurs, les réglages, les commentaires.

**MariaDB** est un fork open source de MySQL (ils sont compatibles — même langage SQL, même protocole réseau). C'est le moteur de base de données utilisé dans ce projet.

Le conteneur MariaDB initialise la base de données au premier démarrage : il crée la base `wordpress`, crée l'utilisateur que WordPress utilisera pour se connecter, et lui donne les droits nécessaires.

---

## 4. Machine Virtuelle vs Docker

Avant Docker, pour isoler un service, on utilisait des **machines virtuelles** (VMs). Voici la différence :

| | Machine Virtuelle | Conteneur Docker |
|---|---|---|
| Noyau OS | Chaque VM a le sien | Partagé avec l'hôte |
| Démarrage | Quelques minutes | Quelques secondes |
| Poids | Plusieurs Go | Quelques Mo |
| Isolation | Totale (matériel + OS) | Processus + filesystem |
| Overhead | Élevé | Minimal |

Une **VM** émule un ordinateur complet, avec son propre matériel virtuel et son propre noyau de système d'exploitation. C'est très isolé, mais très lourd.

Un **conteneur Docker** n'émule rien. C'est un **processus Linux isolé** qui tourne sur le même noyau que la machine hôte, mais dans son propre environnement (système de fichiers, réseau, utilisateurs). L'isolation est assurée par deux mécanismes du noyau Linux : les **namespaces** (isolent ce que le processus voit) et les **cgroups** (limitent les ressources qu'il consomme).

Résultat : un conteneur démarre en quelques secondes, consomme peu de mémoire et de CPU, et est totalement reproductible. C'est pour ça que Docker a révolutionné le déploiement d'applications.

> Dans ce projet, Docker tourne lui-même dans une machine virtuelle — c'est une exigence du sujet. On a donc les deux : une VM pour l'environnement global, et des conteneurs Docker pour chaque service.

---

## 5. Image, conteneur, Dockerfile

### Image

Une **image Docker** est un modèle en lecture seule qui contient tout ce dont un service a besoin pour tourner : le système de fichiers de base, les outils installés, les fichiers de configuration, etc.

Analogie : l'image est une **recette de cuisine**. Le conteneur est le **plat cuisiné** à partir de cette recette.

### Conteneur

Un **conteneur** est une instance en cours d'exécution d'une image. À partir d'une même image, on peut lancer plusieurs conteneurs identiques. Chaque conteneur :
- a son propre système de fichiers isolé
- a sa propre interface réseau
- tourne un seul processus principal (le PID 1)
- s'arrête quand ce processus se termine

### Dockerfile

Un `Dockerfile` est le fichier texte qui décrit comment construire une image. C'est une suite d'instructions exécutées couche par couche — chaque instruction crée une nouvelle couche dans l'image. Les couches sont mises en cache : si une instruction n'a pas changé, Docker réutilise la couche existante.

Exemple du Dockerfile NGINX de ce projet (simplifié) :

```dockerfile
FROM debian:bookworm
# "Pars d'une image Debian (version bookworm = Debian 12)"
# Le sujet interdit d'utiliser une image NGINX toute faite —
# on part d'un Debian vierge et on installe NGINX dessus.

RUN apt-get update && apt-get install -y nginx openssl
# "Installe NGINX et OpenSSL (pour générer le certificat TLS)"

RUN openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/ssl/private/nginx.key \
    -out /etc/ssl/certs/nginx.crt \
    -subj "/CN=anpicard.42.fr"
# "Génère un certificat TLS auto-signé"

COPY conf/nginx.conf /etc/nginx/nginx.conf
# "Copie notre fichier de configuration dans l'image"

EXPOSE 443
# "Documente que ce conteneur utilise le port 443"
# (informatif seulement, n'ouvre pas le port tout seul)

CMD ["nginx", "-g", "daemon off;"]
# "Commande lancée au démarrage du conteneur"
# "daemon off;" = lance NGINX en premier plan (voir section PID 1)
```

La règle absolue : **aucun mot de passe dans un Dockerfile**. Les Dockerfiles vont dans Git, donc tout ce qui y est écrit est visible. Les mots de passe passent par les secrets (voir section 9).

---

## 6. Docker Compose

Lancer trois conteneurs à la main avec des `docker run` séparés, c'est fastidieux et source d'erreurs. **Docker Compose** permet de définir toute l'infrastructure dans un seul fichier `docker-compose.yml` et de la lancer en une commande.

Voici la structure du `docker-compose.yml` de ce projet avec des explications :

```yaml
services:

  mariadb:
    build: ./requirements/mariadb   # construire l'image depuis ce Dockerfile
    image: mariadb                  # nommer l'image résultante "mariadb"
    container_name: mariadb         # nommer le conteneur "mariadb" (utilisé comme nom DNS)
    env_file: .env                  # charger les variables d'environnement depuis .env
    secrets:                        # secrets disponibles dans /run/secrets/ du conteneur
      - db_password
      - db_root_password
    volumes:
      - mariadb_data:/var/lib/mysql # volume persistant pour les données de la base
    networks:
      - inception                   # connecté au réseau "inception"
    restart: always                 # redémarre automatiquement si le conteneur plante

  wordpress:
    build: ./requirements/wordpress
    image: wordpress
    container_name: wordpress
    env_file: .env
    secrets:
      - db_password
      - credentials
    volumes:
      - wp_data:/var/www/html       # volume partagé avec NGINX pour les fichiers PHP
    networks:
      - inception
    depends_on:
      - mariadb                     # ne démarre qu'après mariadb
    restart: always

  nginx:
    build: ./requirements/nginx
    image: nginx
    container_name: nginx
    ports:
      - "443:443"                   # seul port exposé vers l'extérieur
    volumes:
      - wp_data:/var/www/html       # accès en lecture aux fichiers PHP de WordPress
    networks:
      - inception
    depends_on:
      - wordpress                   # ne démarre qu'après wordpress
    restart: always

volumes:
  mariadb_data:                     # volume nommé pour la base de données
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/anpicard/data/mariadb   # stocké ici sur l'hôte

  wp_data:                          # volume nommé pour les fichiers WordPress
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/anpicard/data/wordpress

networks:
  inception:
    driver: bridge                  # réseau isolé de type bridge (voir section 7)

secrets:
  db_password:
    file: ../secrets/db_password.txt
  db_root_password:
    file: ../secrets/db_root_password.txt
  credentials:
    file: ../secrets/credentials.txt
```

On lance tout avec :
```bash
docker compose up -d --build
```
- `up` : démarre les services
- `-d` : en arrière-plan (detached)
- `--build` : reconstruit les images avant de démarrer

---

## 7. Le réseau Docker

### Pourquoi les conteneurs ont besoin d'un réseau ?

Par défaut, les conteneurs sont complètement isolés. Ils ne peuvent pas se parler. Pour que NGINX puisse joindre WordPress, et que WordPress puisse joindre MariaDB, il faut un réseau commun.

### Le réseau bridge

Dans ce projet, on utilise un réseau de type **bridge** nommé `inception` :

```yaml
networks:
  inception:
    driver: bridge
```

Un réseau bridge crée un sous-réseau privé virtuel. Tous les conteneurs qui y sont connectés peuvent se joindre **par leur nom de conteneur** — Docker intègre un DNS interne qui fait la résolution automatiquement.

Concrètement :
- NGINX contacte WordPress en écrivant `wordpress:9000` dans sa config — Docker résout `wordpress` en l'adresse IP du conteneur WordPress
- WordPress contacte MariaDB en écrivant `mariadb:3306` dans sa config

Depuis l'extérieur du réseau Docker, **seul ce qui est explicitement publié est accessible** :
```yaml
ports:
  - "443:443"   # port 443 de l'hôte → port 443 du conteneur nginx
```
MariaDB (port 3306) et WordPress (port 9000) ne sont jamais exposés vers l'extérieur.

### Bridge vs Host

Il existe un autre mode réseau : **host**. Avec ce mode, le conteneur partage directement l'interface réseau de la machine hôte — aucune isolation réseau. Tous les ports du conteneur deviennent des ports de l'hôte.

C'est plus simple à configurer mais beaucoup moins sécurisé : n'importe quel port du conteneur est directement accessible depuis l'extérieur. C'est pour ça que le sujet l'interdit.

---

## 8. Les volumes Docker

### Le problème : les données éphémères

Par défaut, le système de fichiers d'un conteneur est **temporaire**. Tout ce qui est écrit dans un conteneur (fichiers, base de données) est perdu quand le conteneur s'arrête.

C'est un problème pour une base de données ou pour les fichiers uploadés sur un site. On a besoin que ces données **survivent aux redémarrages**.

C'est le rôle des volumes.

### Named volumes (volumes nommés) — utilisés dans ce projet

```yaml
volumes:
  mariadb_data:
  wp_data:
```

Docker gère ces volumes. Ils ont un nom, et Docker sait où les stocker sur l'hôte. Les données survivent même à `docker compose down` — elles ne sont supprimées que si on supprime explicitement le volume.

Dans ce projet, on utilise des volumes nommés avec une configuration qui force le stockage dans un chemin précis sur l'hôte :

```yaml
volumes:
  mariadb_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/anpicard/data/mariadb
```

Cela permet à la fois d'avoir la gestion propre des named volumes ET de contrôler exactement où les données sont sur la machine (exigence du sujet : `/home/anpicard/data/`).

### Bind mounts — interdits dans ce projet

```yaml
volumes:
  - /chemin/exact/sur/hote:/chemin/dans/le/conteneur
```

Un bind mount lie directement un dossier de l'hôte dans le conteneur. C'est simple, mais ça couple le conteneur à la structure de fichiers de la machine hôte — si le chemin n'existe pas, ça échoue. Le sujet impose les named volumes, qui sont plus portables et mieux gérés par Docker.

### Volumes partagés entre conteneurs

Le volume `wp_data` est monté à la fois dans le conteneur `wordpress` ET dans le conteneur `nginx` :
- `wordpress` y écrit les fichiers PHP et les uploads
- `nginx` y accède en lecture pour servir les fichiers statiques (images, CSS, JS) directement sans passer par php-fpm

---

## 9. Secrets et variables d'environnement

Il y a deux façons de passer de la configuration à un conteneur. Elles ne s'utilisent pas pour les mêmes choses.

### Variables d'environnement — pour la config non sensible

Le fichier `srcs/.env` contient des variables d'environnement :

```env
DOMAIN_NAME=anpicard.42.fr
MYSQL_DATABASE=wordpress
MYSQL_USER=wpuser
WP_TITLE=Inception
WP_ADMIN_USER=anpicard_admin
WP_ADMIN_EMAIL=admin@anpicard.42.fr
WP_USER=anpicard_user
WP_USER_EMAIL=user@anpicard.42.fr
```

Ces variables sont chargées dans les conteneurs via `env_file: .env`. Elles sont accessibles dans les scripts shell avec `$MYSQL_DATABASE`, `$WP_TITLE`, etc.

**Pourquoi ne pas mettre les mots de passe ici ?**

Les variables d'environnement ont deux problèmes de sécurité :
1. Elles sont visibles via `docker inspect <conteneur>` — n'importe qui avec accès au daemon Docker peut les lire
2. Elles apparaissent dans `/proc/<pid>/environ` sur la machine hôte — lisible par d'autres processus

Ce n'est pas acceptable pour des mots de passe.

### Docker secrets — pour les mots de passe

Les secrets sont des fichiers stockés sur l'hôte, **ignorés par Git**, et montés en mémoire à l'intérieur du conteneur sous `/run/secrets/` :

```
secrets/
├── credentials.txt       # ligne 1 : mdp admin WordPress, ligne 2 : mdp utilisateur
├── db_password.txt       # mdp de l'utilisateur MariaDB
└── db_root_password.txt  # mdp root MariaDB
```

Ces fichiers sont déclarés dans `docker-compose.yml` :
```yaml
secrets:
  db_password:
    file: ../secrets/db_password.txt
```

À l'intérieur du conteneur, le secret est disponible en lecture seule à :
```
/run/secrets/db_password
```

Le script `init.sh` le lit ainsi :
```bash
DB_PASS=$(cat /run/secrets/db_password)
```

Le mot de passe ne passe jamais par une variable d'environnement, n'apparaît jamais dans les logs, n'est jamais dans Git. C'est la bonne pratique.

**Récapitulatif :**

| | Variables d'environnement | Docker secrets |
|---|---|---|
| Utilisation | Config non sensible (noms, URLs) | Mots de passe, tokens |
| Visibilité | `docker inspect`, `/proc` | Uniquement dans `/run/secrets/` |
| Dans Git | Fichier `.env` ignoré par `.gitignore` | Dossier `secrets/` ignoré par `.gitignore` |

---

## 10. Architecture complète du projet

```
╔══════════════════════════════════════════════════════════════════╗
║                     MACHINE VIRTUELLE (hôte)                     ║
║                                                                  ║
║  /home/anpicard/data/mariadb   ← données de la base de données   ║
║  /home/anpicard/data/wordpress ← fichiers WordPress              ║
║                                                                  ║
║  ┌────────────────────────────────────────────────────────────┐  ║
║  │              Réseau Docker "inception" (bridge)            │  ║
║  │                                                            │  ║
║  │  ┌──────────────┐    FastCGI    ┌──────────────────────┐  │  ║
║  │  │    nginx     │ ─────9000───► │      wordpress       │  │  ║
║  │  │              │               │      (php-fpm)       │  │  ║
║  │  │  TLSv1.2/1.3 │               │                      │  │  ║
║  │  │  port 443    │               └──────────┬───────────┘  │  ║
║  │  └──────┬───────┘                          │              │  ║
║  │         │                              MySQL 3306         │  ║
║  │         │ wp_data                          │              │  ║
║  │         │ (lecture)                        ▼              │  ║
║  │         │                      ┌───────────────────────┐  │  ║
║  │         └──────────────────────►       mariadb         │  │  ║
║  │                   wp_data      │   (base de données)   │  │  ║
║  │                   (écriture)   └───────────────────────┘  │  ║
║  └────────────────────────────────────────────────────────────┘  ║
║                              ▲                                   ║
╚══════════════════════════════╪═══════════════════════════════════╝
                               │
                         port 443 (HTTPS)
                               │
                         Navigateur web
```

**Règles d'isolation :**
- NGINX est le seul point d'entrée depuis l'extérieur (port 443 uniquement)
- WordPress et MariaDB ne sont accessibles que depuis le réseau interne `inception`
- Les trois conteneurs redémarrent automatiquement en cas de crash (`restart: always`)

---

## 11. Ordre de démarrage

`depends_on` dans `docker-compose.yml` garantit l'ordre :

**Étape 1 — MariaDB démarre en premier**

Le script `tools/init.sh` de MariaDB :
1. Initialise le répertoire de données avec `mysql_install_db`
2. Démarre MariaDB temporairement
3. Crée la base de données `wordpress`
4. Crée l'utilisateur `wpuser` avec le mot de passe lu depuis `/run/secrets/db_password`
5. Donne les droits à cet utilisateur sur la base `wordpress`
6. Définit le mot de passe root depuis `/run/secrets/db_root_password`
7. Arrête le serveur temporaire et relance MariaDB en tant que PID 1

**Étape 2 — WordPress démarre ensuite**

Le script `tools/init.sh` de WordPress :
1. Attend que MariaDB soit joignable (boucle de retry sur `mariadb:3306`)
2. Télécharge WordPress via WP-CLI si les fichiers ne sont pas déjà là
3. Crée `wp-config.php` avec les identifiants de la base de données
4. Installe WordPress (titre du site, création du compte admin)
5. Crée le compte utilisateur standard
6. Lance php-fpm en tant que PID 1

**Étape 3 — NGINX démarre en dernier**

NGINX charge sa configuration, génère la réponse TLS, et commence à accepter les connexions HTTPS sur le port 443.

---

## 12. PID 1 et les daemons

C'est un concept fondamental pour écrire de bons Dockerfiles.

### C'est quoi un daemon ?

Un **daemon** est un programme qui tourne en arrière-plan, sans interface utilisateur. Sur un serveur Linux, les services (NGINX, MariaDB, php-fpm) sont des daemons — ils tournent en permanence, attendent des connexions, et traitent des requêtes.

Par défaut, ces programmes se lancent "en mode daemon" : ils forken un processus fils pour faire le vrai travail, et le processus parent se termine immédiatement. Cela pose un problème avec Docker.

### C'est quoi le PID 1 ?

Sur un système Linux, le **PID 1** est le premier processus lancé par le noyau. Tous les autres processus en descendent. Quand le PID 1 s'arrête, le noyau tue tous les autres processus et éteint le système.

Dans un conteneur Docker, **le PID 1 est la commande lancée par le conteneur**. Si ce processus se termine, le conteneur s'arrête.

### Le problème avec le mode daemon par défaut

Si on lance NGINX normalement :
```bash
nginx
```
NGINX se fork en arrière-plan et le processus shell qui l'a lancé se termine. Ce shell était le PID 1. Docker voit le PID 1 se terminer et stoppe le conteneur — même si NGINX tourne en arrière-plan.

### La solution : lancer en premier plan

```bash
nginx -g "daemon off;"
```
`daemon off;` dit à NGINX de ne **pas** se mettre en arrière-plan. Il reste en premier plan, devient le PID 1, et Docker le surveille correctement. Si NGINX plante, le PID 1 s'arrête, Docker voit le crash et redémarre le conteneur grâce à `restart: always`.

C'est pareil pour tous les services de ce projet :
- NGINX : `nginx -g "daemon off;"`
- MariaDB : `exec mariadbd --user=mysql`
- php-fpm : `exec php-fpm8.2 -F` (`-F` = foreground)

### C'est quoi `exec` dans les scripts shell ?

Dans un script shell, normalement chaque commande crée un processus fils :
```bash
# Le shell (PID 1) lance un fils qui exécute php-fpm
php-fpm8.2 -F    # php-fpm est le fils, le shell reste le PID 1
```

Avec `exec` :
```bash
# Le shell se remplace lui-même par php-fpm
exec php-fpm8.2 -F    # php-fpm DEVIENT le PID 1
```

`exec` est crucial : il fait que le vrai service devient le PID 1 et reçoit directement les signaux système (comme `SIGTERM` pour s'arrêter proprement).

### Pourquoi `tail -f` et `sleep infinity` sont interdits

Ces commandes maintiennent un conteneur en vie artificiellement :
```bash
tail -f /dev/null   # lit indéfiniment la fin d'un fichier vide — ne fait rien d'utile
sleep infinity      # dort indéfiniment
```

Le problème : si le vrai service (NGINX, MariaDB) plante à l'intérieur, ces commandes continuent à tourner. Le conteneur reste "en vie" selon Docker, mais le service ne répond plus. C'est exactement le comportement qu'on veut éviter — on veut que Docker sache quand un service est mort pour le redémarrer.

---

## 13. Le Makefile

Le `Makefile` à la racine automatise les commandes Docker Compose. Un Makefile définit des **cibles** (targets) qui sont des raccourcis pour des commandes plus longues.

```makefile
COMPOSE = docker compose -f srcs/docker-compose.yml
DATA    = /home/anpicard/data

all: up

up:
    mkdir -p $(DATA)/wordpress $(DATA)/mariadb
    $(COMPOSE) up -d --build

down:
    $(COMPOSE) down

clean: down
    docker system prune -af

fclean: clean
    docker volume rm -f srcs_mariadb_data srcs_wp_data
    sudo rm -rf $(DATA)

re: fclean all
```

| Commande | Ce qu'elle fait |
|---|---|
| `make` ou `make up` | Crée les dossiers de données sur l'hôte, construit les images, démarre les conteneurs |
| `make down` | Arrête et supprime les conteneurs (les volumes et les données sont conservés) |
| `make clean` | `down` + supprime toutes les ressources Docker (images, cache réseau) |
| `make fclean` | `clean` + supprime les volumes Docker et les données sur l'hôte |
| `make re` | `fclean` + `up` — repart complètement de zéro |

> `make fclean` et `make re` **suppriment toutes les données** : la base de données est vidée, WordPress est réinstallé au prochain démarrage. À utiliser avec précaution.
