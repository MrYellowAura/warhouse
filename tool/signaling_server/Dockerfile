# Build from the repository root after `flutter build web`:
#   docker build -f tool/signaling_server/Dockerfile -t velvet-river .
FROM dart:stable AS build
WORKDIR /app
COPY tool/signaling_server/ .
RUN dart pub get && dart compile exe bin/server.dart -o server

FROM scratch
COPY --from=build /runtime/ /
COPY --from=build /app/server /app/server
COPY build/web /web
EXPOSE 9000
ENTRYPOINT ["/app/server", "--web", "/web"]
