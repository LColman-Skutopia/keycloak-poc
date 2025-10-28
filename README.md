# Keycloak Custom Claims POC

This is a proof of concept (POC) for spinning up a Keycloak OAuth/OIDC service and configuring it to include custom claims in JWT access tokens.

## Overview

This project demonstrates how to:

- Deploy Keycloak using Docker Compose with an in-memory database
- Automatically configure Keycloak with realms, clients, and users
- Set up custom user attributes and protocol mappers
- Generate JWT access tokens with custom claims
- Test the complete OAuth/OIDC flow

## Prerequisites

- Docker and Docker Compose
- Make
- curl (for testing)
- jq (for JSON processing in test scripts)

## Quick Start

The project includes a Makefile with three main targets that handle the complete workflow:

### Build

```bash
make build
```

Builds the Keycloak Docker image with the necessary configuration.

### Run

```bash
make run
```

- Builds the Docker image (if not already built)
- Starts the Keycloak service using Docker Compose
- Runs the setup script to configure realms, clients, and users

### Test

```bash
make test
```

- Ensures the service is built and running
- Executes the complete test suite in order:
  1. `test-config.sh` - Validates basic Keycloak configuration
  2. `test-users-attribute.sh` - Tests user attribute functionality
  3. `test-custom-claim.sh` - Verifies custom claims in JWT tokens

## Project Structure

- `Dockerfile` - Keycloak container configuration
- `docker-compose.yml` - Service orchestration
- `setup-keycloak.sh` - Automated Keycloak configuration script
- `test-*.sh` - Test scripts for validation
- `cmd/` - Helper scripts for Keycloak API operations
- `_OLD-CONF/` - Configuration file archives
- `_OLD-SH/` - Legacy script archives

## Custom Claims Configuration

This POC demonstrates adding custom claims to JWT access tokens by:

1. Creating user attributes in Keycloak
2. Setting up protocol mappers to include these attributes in tokens
3. Configuring client scopes for proper claim inclusion

## Database Configuration

### In-Memory Database (Current Setup)

This POC uses Keycloak's in-memory database (`dev-mem`) for simplicity and quick testing. However, this configuration has important limitations:

- **Data Loss**: All data is lost when the container restarts
- **Single Instance**: Cannot scale to multiple Keycloak instances
- **Development Only**: Not suitable for production environments
- **No Persistence**: User accounts, realms, and configurations must be recreated on each restart

### Production Database Setup

For production deployments, Keycloak should be configured with a persistent database like PostgreSQL. This can be achieved by:

1. **Adding PostgreSQL service** to the docker-compose.yml:

   ```yaml
   services:
     postgres:
       image: postgres:15
       environment:
         POSTGRES_DB: keycloak
         POSTGRES_USER: keycloak
         POSTGRES_PASSWORD: password
       volumes:
         - postgres-data:/var/lib/postgresql/data
   ```

2. **Updating Keycloak configuration** to use PostgreSQL:

   ```yaml
   environment:
     KC_DB: postgres
     KC_DB_URL: jdbc:postgresql://postgres:5432/keycloak
     KC_DB_USERNAME: keycloak
     KC_DB_PASSWORD: password
   ```

3. **Rebuilding the image** with PostgreSQL support:

   ```bash
   RUN /opt/keycloak/bin/kc.sh build --db=postgres
   ```

## Access Information

Once running, Keycloak will be available at:

- **URL**: <http://localhost:8080>
- **Admin Console**: <http://localhost:8080/admin>
- **Admin Username**: admin
- **Admin Password**: admin123

## Cleanup

To stop and remove the containers:

```bash
docker-compose down
```

To remove the Docker image:

```bash
docker-compose down --rmi all
```
