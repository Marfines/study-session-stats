# syntax=docker/dockerfile:1
FROM maven:3.9.11-eclipse-temurin-17 AS build
WORKDIR /build
COPY pom.xml .
COPY scripts/maven.sh scripts/mirror.xml ./scripts/
COPY src ./src
RUN bash scripts/maven.sh clean verify

FROM eclipse-temurin:17-jre-alpine@sha256:2b4113ae80e31f103b284dd3bc3e008add670cf8555417b5b289fa1128f2f0a3 AS runtime
# Apply Alpine security fixes released after the pinned Temurin image.
RUN apk --no-cache upgrade
WORKDIR /app
COPY --from=build /build/target/study-session-stats.jar ./app.jar
USER 10001:10001
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
CMD ["--serve"]
