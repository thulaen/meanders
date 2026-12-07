# REQ: REQ-04-007
# REQ: REQ-34-004
# Application image: Gradle builds the layered boot jar from
# the pinned JDK toolchain, then a minimal Corretto runtime
# runs it as nobody. JVM heap flags ride on JAVA_OPTS per
# service (app vs worker); the entrypoint materializes the
# database password from the mounted secret file.
ARG GRADLE_A=d2f954187670397de6dd42c5c3a9d4535409b590059c6d
ARG GRADLE_B=ff24e59ba67cecc3
FROM gradle:9.1.0-jdk25@sha256:${GRADLE_A}${GRADLE_B} AS builder

WORKDIR /src
COPY backend/gradlew backend/settings.gradle.kts ./
COPY backend/gradle ./gradle
COPY backend/build.gradle.kts ./
COPY backend/src ./src
RUN ./gradlew bootJar --no-daemon -x test

ARG RUNTIME_A=ca5000ff757faaa44748b4fa89df65c62b97a1cc0ed98
ARG RUNTIME_B=56b39b6e1eda9d8abe
FROM amazoncorretto:25@sha256:${RUNTIME_A}${RUNTIME_B}

RUN mkdir -p /app && chown 65534:65534 /app
COPY --from=0 --chown=65534:65534 /src/build/libs/*.jar /app/app.jar
COPY --chown=65534:65534 compose/app/entrypoint.sh /app-entrypoint.sh
RUN chmod 755 /app-entrypoint.sh
USER 65534:65534
ENTRYPOINT ["/app-entrypoint.sh"]
