# Stage 1: Compile Dart backend executable
FROM dart:stable AS build
WORKDIR /app

COPY pubspec.* ./
RUN dart pub get

COPY . .
RUN dart compile exe bin/server.dart -o /app/sihadir_server

# Stage 2: Minimal runtime with SQLite shared library
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    libsqlite3-0 \
    && ln -sf /usr/lib/$(uname -m)-linux-gnu/libsqlite3.so.0 /usr/lib/libsqlite3.so \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app/sihadir_server /app/sihadir_server

ENV PORT=10000
ENV SIHADIR_DATA=/app/data
EXPOSE 10000

CMD ["/app/sihadir_server"]
