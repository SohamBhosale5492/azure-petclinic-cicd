
# syntax=docker/dockerfile:1

# Build stage
FROM eclipse-temurin:17-jdk-jammy AS build

WORKDIR /workspace

ENV JAVA_TOOL_OPTIONS="-Duser.timezone=UTC"

COPY .mvn/ .mvn/
COPY --chmod=0755 mvnw ./mvnw
COPY pom.xml .
COPY src/ src/

RUN --mount=type=cache,target=/root/.m2 \
    ./mvnw -B -ntp clean package -DskipTests

# Runtime stage
FROM eclipse-temurin:17-jre-jammy AS runtime

WORKDIR /app

# Patch vulnerable runtime packages and install health check dependency
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        --only-upgrade libc-bin libc6 locales && \
    apt-get install -y --no-install-recommends curl && \
    rm -rf /var/lib/apt/lists/*

# Create non-root application user
RUN groupadd --gid 10001 appgroup && \
    useradd --uid 10001 --gid appgroup \
    --no-create-home --shell /usr/sbin/nologin appuser

# Runtime configuration
ENV JAVA_TOOL_OPTIONS="-Duser.timezone=UTC" \
    MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE=health,info \
    MANAGEMENT_ENDPOINT_HEALTH_SHOW_DETAILS=never \
    MANAGEMENT_ENDPOINT_HEALTH_SHOW_COMPONENTS=never

# Copy application artifact
COPY --from=build --chmod=0444 \
    /workspace/target/spring-petclinic-*.jar /app/app.jar

# Run as non-root
USER 10001:10001

EXPOSE 8080

# Application health monitoring
HEALTHCHECK --interval=30s --timeout=5s \
    --start-period=60s --retries=3 \
    CMD ["curl", "--fail", "--silent", "--show-error", "--max-time", "4", "http://127.0.0.1:8080/actuator/health"]

ENTRYPOINT ["java", "-jar", "/app/app.jar"]
