FROM debian:trixie-slim

#Install dependencies
RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        bash \
        fortune-mod \
        fortunes-min \
        cowsay \
        netcat-openbsd && \
    rm -rf /var/lib/apt/lists/*

# fortune and cowsay available in the path 
ENV PATH="/usr/games:${PATH}"

# create a non-root user
RUN groupadd --gid 10001 wisecow && \
    useradd --uid 10001 --gid 10001 \
        --no-create-home --shell /usr/sbin/nologin wisecow

COPY --chmod=755 wisecow.sh /usr/local/bin/wisecow.sh

WORKDIR /app

RUN chown 10001:10001 /app

# run as non-root user
USER 10001:10001

EXPOSE 4499

CMD ["/usr/local/bin/wisecow.sh"]
