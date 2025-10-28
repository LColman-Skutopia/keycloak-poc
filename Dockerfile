FROM quay.io/keycloak/keycloak:26.3.5

# Set environment variables
ENV KEYCLOAK_ADMIN=admin
ENV KEYCLOAK_ADMIN_PASSWORD=admin123
ENV KC_DB=dev-mem
ENV KC_HTTP_ENABLED=true
ENV KC_HOSTNAME_STRICT=false
ENV KC_HOSTNAME_STRICT_HTTPS=false
ENV KC_HEALTH_ENABLED=true
ENV KC_METRICS_ENABLED=true

# Copy configuration files (SKIPPED)
# COPY keycloak.conf /opt/keycloak/conf/keycloak.conf

# Build Keycloak with in-memory database support
RUN /opt/keycloak/bin/kc.sh build --db=dev-mem

# Expose port
EXPOSE 8080

# Start Keycloak with import
ENTRYPOINT ["/opt/keycloak/bin/kc.sh", "start", "--optimized"]
