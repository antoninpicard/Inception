*This project has been created as part of the 42 curriculum by anpicard.*

# Inception

## Description

Inception is a system administration project from the 42 curriculum. The goal is to build a small infrastructure composed of multiple services using Docker and Docker Compose, all running inside a virtual machine.

The stack includes:
- **NGINX** — the sole entry point, serving HTTPS on port 443 with TLSv1.2/TLSv1.3
- **WordPress + php-fpm** — the CMS, running without NGINX
- **MariaDB** — the relational database backend

All images are built from scratch using custom Dockerfiles based on `debian:bookworm`. No pre-built images from Docker Hub are used (except the base OS). Sensitive data (passwords, credentials) is handled through Docker secrets and never stored in Dockerfiles or committed to the repository.

### Virtual Machines vs Docker

A **Virtual Machine** emulates a full hardware stack and runs its own OS kernel. It is heavy, takes minutes to boot, and consumes significant resources. **Docker containers** share the host kernel and isolate only the process and its filesystem. They are lightweight, start in seconds, and are reproducible via Dockerfiles. VMs are better suited for full OS isolation; Docker is better suited for packaging and running individual services.

### Secrets vs Environment Variables

**Environment variables** are convenient for non-sensitive configuration (domain name, database name, usernames). They are visible in the process environment and can appear in logs. **Docker secrets** are mounted as in-memory files under `/run/secrets/` inside the container, never exposed via `docker inspect` or environment dumps. Passwords and credentials must use secrets; generic config uses env vars.

### Docker Network vs Host Network

With **host networking**, a container shares the host's network stack directly — no isolation, all ports are exposed on the host. With a **Docker bridge network** (used here: `inception`), containers communicate with each other via container names (DNS resolution) while remaining isolated from the host network. Only explicitly published ports (`443:443`) are accessible from outside.

### Docker Volumes vs Bind Mounts

**Bind mounts** map a specific host path into a container. They are simple but tightly couple the container to the host filesystem layout. **Named volumes** are managed by Docker and are the recommended approach for persistent data. In this project, named volumes (`mariadb_data`, `wp_data`) are used and their data is stored under `/home/anpicard/data/` on the host via `driver_opts`. This satisfies the requirement of using named volumes while controlling the storage location.

---

## Instructions

### Prerequisites

- Docker and Docker Compose installed
- A virtual machine running Linux
- Add `anpicard.42.fr` to `/etc/hosts` pointing to `127.0.0.1`

```
127.0.0.1 anpicard.42.fr
```

### Configuration

Create the `secrets/` directory at the root of the repository with the following files:

```
secrets/
├── credentials.txt     # line 1: WordPress admin password, line 2: WordPress user password
├── db_password.txt     # MariaDB user password
└── db_root_password.txt # MariaDB root password
```

Create `srcs/.env` with the following variables:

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

### Build and run

```bash
make        # builds images and starts containers
make down   # stops containers
make clean  # stops and removes all Docker resources
make fclean # full clean including volumes and host data
make re     # fclean + all
```

### Access

- Website: `https://anpicard.42.fr`
- WordPress admin panel: `https://anpicard.42.fr/wp-admin`

The TLS certificate is self-signed; your browser will show a security warning — this is expected.

---

## Resources

### Documentation

- [Docker official documentation](https://docs.docker.com/)
- [Docker Compose reference](https://docs.docker.com/compose/)
- [NGINX documentation](https://nginx.org/en/docs/)
- [MariaDB documentation](https://mariadb.com/kb/en/)
- [WordPress CLI (WP-CLI)](https://wp-cli.org/)
- [php-fpm documentation](https://www.php.net/manual/en/install.fpm.php)
- [Docker secrets documentation](https://docs.docker.com/engine/swarm/secrets/)
- [Best practices for writing Dockerfiles](https://docs.docker.com/develop/develop-images/dockerfile_best-practices/)
- [PID 1 and signal handling in containers](https://cloud.google.com/architecture/best-practices-for-building-containers#signal-handling)

### AI usage

AI (Claude) was used during this project for the following tasks:

- **Generating documentation**: the README.md, USER_DOC.md, and DEV_DOC.md files were drafted with AI assistance based on the actual project structure and files.
- **Clarifying concepts**: Docker networking, PID 1 behavior, secrets vs env vars, and TLS configuration were explained and cross-checked using AI.
- **Reviewing configuration**: NGINX TLS config and MariaDB bootstrap SQL were discussed with AI to validate correctness.

All AI-generated content was reviewed, tested, and understood before being included in the project. No code was blindly copy-pasted.
