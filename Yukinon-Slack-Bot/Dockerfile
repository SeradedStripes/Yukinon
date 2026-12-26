FROM alpine:latest

RUN apk add --no-cache \
    ca-certificates \
    && Apk=glibc \
    && GLIBC_VER=2.38-r0 \
    && apk add --no-cache --virtual=.build-dependencies wget \
    && wget -q "https://alpine-pkgs.sgerrand.com/sgerrand.rsa.pub" -O /etc/apk/keys/sgerrand.rsa.pub \
    && wget -q "https://github.com/sgerrand/alpine-glibc/releases/download/${GLIBC_VER}/glibc-${GLIBC_VER}.apk" -O /tmp/glibc.apk \
    && apk add --no-cache /tmp/glibc.apk \
    && rm /tmp/glibc.apk \
    && addgroup -S yukinon \
    && adduser -S -G yukinon yukinon

WORKDIR /app

COPY yukinon_slack_bot ./yukinon_slack_bot

USER yukinon

ENTRYPOINT ["./yukinon_slack_bot"]
