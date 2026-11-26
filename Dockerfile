# syntax=docker/dockerfile:1
FROM maven:3.9.11-eclipse-temurin-17 AS build
WORKDIR /build
COPY pom.xml .
COPY src ./src
RUN mvn --batch-mode --no-transfer-progress clean verify

FROM eclipse-temurin:17-jre-jammy AS runtime
WORKDIR /app
COPY --from=build /build/target/study-session-stats.jar ./app.jar
COPY examples/sessions.json ./sessions.json
USER 10001:10001
ENTRYPOINT ["java", "-jar", "/app/app.jar"]
CMD ["/app/sessions.json"]
