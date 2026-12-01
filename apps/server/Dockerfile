# 棋牌服务端 Docker 部署
#
# 构建：
#   docker build -t qipai-server:latest apps/server
#
# 运行：
#   docker run -d --name qipai-server -p 8080:8080 qipai-server:latest
#
# 生产建议加 TLS 反代（nginx）并持久化日志。

FROM dart:3.5 AS build

WORKDIR /app

# 先拉依赖，利用镜像层缓存
COPY pubspec.yaml ./
RUN dart pub get

COPY lib/ lib/
COPY tool/ tool/

# AOT 编译为原生可执行文件
RUN dart compile exe lib/server.dart -o /app/server

FROM debian:bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /app/server /app/server

ENV PORT=8080
EXPOSE 8080

# 健康检查
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD ["/app/server", "--health-check"] || exit 1

CMD ["/app/server"]
