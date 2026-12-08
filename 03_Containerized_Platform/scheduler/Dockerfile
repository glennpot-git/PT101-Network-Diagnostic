# CPU Scheduling Simulator service
# Multi-stage build: compile with the JDK, run on the smaller JRE image.
FROM eclipse-temurin:21-jdk-alpine AS build
WORKDIR /src
COPY 02_CPU_Scheduling/CpuSimulator.java .
RUN javac CpuSimulator.java

FROM eclipse-temurin:21-jre-alpine
WORKDIR /app
COPY --from=build /src/*.class ./
CMD ["java", "CpuSimulator"]
