.PHONY: build run test

build:
	docker-compose build

run: build
	docker-compose up -d
	./setup-keycloak.sh

test: run
	./test-config.sh
	./test-users-attribute.sh
	./test-custom-claim.sh
