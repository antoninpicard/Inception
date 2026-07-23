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
	-docker volume rm -f srcs_mariadb_data srcs_wp_data
	sudo rm -rf $(DATA)

re: fclean all

.PHONY: all up down clean fclean re
