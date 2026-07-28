# DEV_DOC — Documentation développeur

## Vue d'ensemble de l'architecture

Le projet est une infrastructure Docker composée de trois conteneurs qui communiquent entre eux sur un réseau bridge isolé (`inception`). L'unique point d'entrée depuis l'extérieur est NGINX sur le port 443.

```
Internet / Navigateur
        |
    port 443 (HTTPS)
        |
  [ nginx ]  ←── volume wp_data (fichiers statiques)
        |
    port 9000 (FastCGI)
        |
  [ wordpress ]  ←── volume wp_data (lecture/écriture fichiers PHP)
        |
    port 3306 (MySQL)
        |
  [ mariadb ]  ←── volume mariadb_data (base de données)
```

---

## Structure du projet

```
Inception/
├── Makefile                          # Commandes make (up/down/clean/fclean/re)
├── secrets/                          # Fichiers de secrets (ignorés par Git)
│   ├── credentials.txt               # Mots de passe WordPress (admin ligne 1, user ligne 2)
│   ├── db_password.txt               # Mot de passe utilisateur MariaDB
│   └── db_root_password.txt          # Mot de passe root MariaDB
└── srcs/
    ├── .env                          # Variables d'environnement (ignoré par Git)
    ├── docker-compose.yml            # Définition des services, volumes, réseau, secrets
    └── requirements/
        ├── mariadb/
        │   ├── Dockerfile
        │   ├── conf/50-server.cnf    # Configuration MariaDB
        │   └── tools/init.sh         # Script d'initialisation de la base de données
        ├── nginx/
        │   ├── Dockerfile
        │   └── conf/nginx.conf       # Configuration NGINX (TLS + FastCGI)
        └── wordpress/
            ├── Dockerfile
            ├── conf/www.conf         # Configuration du pool php-fpm
            └── tools/init.sh         # Script d'installation de WordPress via WP-CLI
```

---

## Mise en place de l'environnement depuis zéro

### 1. Cloner le dépôt

```bash
git clone <url-du-repo> Inception
cd Inception
```

### 2. Créer les fichiers ignorés par Git

Ces fichiers ne sont pas dans le dépôt pour des raisons de sécurité. Il faut les créer manuellement.

**`secrets/credentials.txt`** — mots de passe WordPress :
```
MonMotDePasseAdmin
MonMotDePasseUser
```
(ligne 1 = admin, ligne 2 = utilisateur standard)

**`secrets/db_password.txt`** — mot de passe de l'utilisateur MariaDB :
```
MotDePasseDB
```

**`secrets/db_root_password.txt`** — mot de passe root MariaDB :
```
MotDePasseRoot
```

**`srcs/.env`** — variables d'environnement :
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

### 3. Configurer `/etc/hosts`

```bash
sudo sh -c 'echo "127.0.0.1 anpicard.42.fr" >> /etc/hosts'
```

---

## Build et lancement

```bash
make        # équivalent à : mkdir -p /home/anpicard/data/{wordpress,mariadb} && docker compose up -d --build
```

Le Makefile exécute `docker compose -f srcs/docker-compose.yml up -d --build`.

### Ordre de démarrage

`depends_on` dans `docker-compose.yml` force l'ordre :

1. **mariadb** démarre en premier — `init.sh` exécute le SQL d'initialisation (création de la base, de l'utilisateur, attribution des droits)
2. **wordpress** attend mariadb — `init.sh` attend que MariaDB réponde, puis utilise WP-CLI pour installer WordPress, créer les deux comptes, configurer `wp-config.php`
3. **nginx** attend wordpress — commence à servir les requêtes HTTPS

---

## Commandes utiles pour gérer les conteneurs

### État des conteneurs

```bash
docker ps                                              # voir les conteneurs actifs
docker compose -f srcs/docker-compose.yml ps          # état via Compose
```

### Logs

```bash
docker compose -f srcs/docker-compose.yml logs -f             # tous les logs en temps réel
docker compose -f srcs/docker-compose.yml logs -f mariadb     # logs MariaDB uniquement
docker compose -f srcs/docker-compose.yml logs -f wordpress   # logs WordPress uniquement
docker compose -f srcs/docker-compose.yml logs -f nginx       # logs NGINX uniquement
```

### Entrer dans un conteneur

```bash
docker exec -it nginx bash
docker exec -it wordpress bash
docker exec -it mariadb bash
```

### Redémarrer un seul service

```bash
docker compose -f srcs/docker-compose.yml restart wordpress
```

### Rebuild d'un seul service

```bash
docker compose -f srcs/docker-compose.yml up -d --build wordpress
```

---

## Volumes — où sont les données

Les deux volumes nommés sont configurés dans `docker-compose.yml` avec `driver: local` et `driver_opts` pour forcer le stockage dans `/home/anpicard/data/` sur l'hôte :

```yaml
volumes:
  mariadb_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/anpicard/data/mariadb
  wp_data:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: /home/anpicard/data/wordpress
```

| Volume Docker | Chemin hôte | Monté dans le conteneur |
|---|---|---|
| `srcs_mariadb_data` | `/home/anpicard/data/mariadb` | `/var/lib/mysql` (mariadb) |
| `srcs_wp_data` | `/home/anpicard/data/wordpress` | `/var/www/html` (wordpress + nginx) |

Ces dossiers sont créés par `make` (`mkdir -p`) avant le lancement de Compose.

### Vérifier les volumes Docker

```bash
docker volume ls
docker volume inspect srcs_mariadb_data
docker volume inspect srcs_wp_data
```

### Accéder aux données directement sur l'hôte

```bash
ls /home/anpicard/data/wordpress    # fichiers WordPress
ls /home/anpicard/data/mariadb      # fichiers base de données MariaDB
```

---

## Secrets Docker

Les secrets sont déclarés dans `docker-compose.yml` :

```yaml
secrets:
  db_password:
    file: ../secrets/db_password.txt
  db_root_password:
    file: ../secrets/db_root_password.txt
  credentials:
    file: ../secrets/credentials.txt
```

À l'intérieur des conteneurs, ils sont accessibles en lecture seule sous `/run/secrets/` :

```
/run/secrets/db_password
/run/secrets/db_root_password
/run/secrets/credentials
```

Les scripts `init.sh` les lisent avec `cat /run/secrets/<nom>`. Les mots de passe ne passent jamais par des variables d'environnement ni par des arguments de commande.

---

## Reset complet

Pour repartir de zéro (reconstruire toutes les images, vider la base de données, réinstaller WordPress) :

```bash
make re
```

Cela exécute dans l'ordre :
1. `make fclean` → arrêt des conteneurs, suppression des images/réseaux/volumes Docker, suppression de `/home/anpicard/data/`
2. `make all` → recréation des dossiers + rebuild + restart

---

## Points d'attention pour la défense

- **Pas de `tail -f`, `sleep infinity`, ou `while true`** dans les Dockerfiles ni les scripts : chaque conteneur lance son daemon directement en premier plan (PID 1) avec `exec`
- **`restart: always`** dans `docker-compose.yml` : les conteneurs redémarrent automatiquement en cas de crash
- **Port 443 uniquement** : seul NGINX expose un port, les autres services ne sont accessibles que via le réseau interne `inception`
- **TLSv1.2 et TLSv1.3 uniquement** : configuré dans `srcs/requirements/nginx/conf/nginx.conf` (`ssl_protocols TLSv1.2 TLSv1.3`)
- **Tag `latest` interdit** : les Dockerfiles utilisent `debian:bookworm` (version fixe)
- **Deux utilisateurs WordPress** : un administrateur (`WP_ADMIN_USER`) et un utilisateur standard (`WP_USER`), tous deux créés par le script `init.sh` de WordPress
