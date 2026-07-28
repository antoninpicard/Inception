# USER_DOC — Documentation utilisateur

## Qu'est-ce que ce projet ?

Inception est une infrastructure web complète qui tourne entièrement dans des conteneurs Docker. Concrètement, quand tu lances le projet, tu obtiens un site WordPress accessible en HTTPS sur ton navigateur, avec une base de données qui tourne derrière, le tout géré automatiquement.

Trois services tournent en parallèle :

| Service | Rôle |
|---|---|
| **NGINX** | Serveur web, unique porte d'entrée. Reçoit les connexions HTTPS et les transmet à WordPress |
| **WordPress** | Le CMS (système de gestion de contenu). Génère les pages du site |
| **MariaDB** | La base de données. Stocke les articles, utilisateurs, réglages de WordPress |

---

## Prérequis

- Docker et Docker Compose installés
- Droits sudo (pour écrire dans `/home/anpicard/data/` et modifier `/etc/hosts`)

---

## Configuration avant le premier lancement

### 1. Configurer le nom de domaine local

Le site est accessible via `anpicard.42.fr`. Ce nom de domaine doit pointer vers ta machine locale. Ajoute cette ligne à `/etc/hosts` :

```bash
sudo sh -c 'echo "127.0.0.1 anpicard.42.fr" >> /etc/hosts'
```

### 2. Créer les fichiers de secrets

Les mots de passe ne sont jamais stockés dans le code. Ils sont dans des fichiers locaux que Git ignore. Crée le dossier `secrets/` à la racine du projet avec trois fichiers :

```
secrets/
├── credentials.txt       # ligne 1 : mot de passe admin WordPress, ligne 2 : mot de passe utilisateur WordPress
├── db_password.txt       # mot de passe de l'utilisateur MariaDB (utilisé par WordPress)
└── db_root_password.txt  # mot de passe root MariaDB
```

Exemple :

```bash
mkdir -p secrets
echo -e "MonMotDePasseAdmin\nMonMotDePasseUser" > secrets/credentials.txt
echo "MotDePasseDB" > secrets/db_password.txt
echo "MotDePasseRoot" > secrets/db_root_password.txt
```

### 3. Créer le fichier de configuration

Crée le fichier `srcs/.env` avec ce contenu (adapte selon tes besoins) :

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

> **Important :** `WP_ADMIN_USER` ne doit pas contenir `admin` ou `administrator` (exigence du projet).

---

## Lancer le projet

```bash
make
```

Cette commande :
1. Crée les dossiers de données sur l'hôte (`/home/anpicard/data/wordpress` et `/home/anpicard/data/mariadb`)
2. Construit les images Docker depuis les Dockerfiles
3. Démarre les trois conteneurs dans le bon ordre (MariaDB → WordPress → NGINX)

Le premier lancement prend environ une minute (construction des images + installation de WordPress).

---

## Accéder au site

| URL | Description |
|---|---|
| `https://anpicard.42.fr` | Site WordPress |
| `https://anpicard.42.fr/wp-admin` | Panneau d'administration WordPress |

> Le certificat TLS est auto-signé. Le navigateur affichera un avertissement de sécurité — c'est normal, clique sur "Continuer quand même" (ou "Advanced > Proceed").

**Identifiants administrateur :**
- Login : `anpicard_admin` (ou ce que tu as mis dans `WP_ADMIN_USER`)
- Mot de passe : ligne 1 du fichier `secrets/credentials.txt`

---

## Arrêter et gérer le projet

| Commande | Effet |
|---|---|
| `make down` | Arrête les conteneurs (les données sont conservées) |
| `make clean` | Arrête et supprime toutes les ressources Docker (images, conteneurs, réseaux) |
| `make fclean` | Comme `clean`, plus supprime les volumes et les données sur l'hôte |
| `make re` | Repart complètement de zéro (fclean + rebuild) |

> `make fclean` et `make re` **suppriment la base de données et les fichiers WordPress**. Tout sera réinitialisé au prochain `make`.

---

## Vérifier que tout fonctionne

### Voir l'état des conteneurs

```bash
docker ps
```

Tu dois voir trois conteneurs avec le statut `Up` : `nginx`, `wordpress`, `mariadb`.

### Voir les logs en temps réel

```bash
docker compose -f srcs/docker-compose.yml logs -f
```

Ou par service :

```bash
docker compose -f srcs/docker-compose.yml logs -f nginx
docker compose -f srcs/docker-compose.yml logs -f wordpress
docker compose -f srcs/docker-compose.yml logs -f mariadb
```

### Vérifier que NGINX répond

```bash
curl -k https://anpicard.42.fr
```

L'option `-k` ignore l'avertissement du certificat auto-signé. Tu dois voir du HTML en retour.

---

## Où sont stockées les données ?

Les données persistent sur l'hôte même si les conteneurs sont supprimés :

| Données | Chemin sur l'hôte |
|---|---|
| Fichiers WordPress (thèmes, plugins, uploads) | `/home/anpicard/data/wordpress` |
| Base de données MariaDB | `/home/anpicard/data/mariadb` |

Ces dossiers sont créés automatiquement par `make`.

---

## Localiser et gérer les identifiants

| Identifiant | Où le trouver |
|---|---|
| Mot de passe admin WordPress | `secrets/credentials.txt` (ligne 1) |
| Mot de passe utilisateur WordPress | `secrets/credentials.txt` (ligne 2) |
| Mot de passe utilisateur MariaDB | `secrets/db_password.txt` |
| Mot de passe root MariaDB | `secrets/db_root_password.txt` |
| Login admin WordPress | Valeur de `WP_ADMIN_USER` dans `srcs/.env` |

> Ces fichiers sont ignorés par Git (`.gitignore`). Ne les commite jamais.
