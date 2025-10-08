FROM debian:jessie

# Corrige les dépôts pour utiliser l’archive Debian
RUN sed -i 's/deb.debian.org/archive.debian.org/g' /etc/apt/sources.list \
 && sed -i 's|security.debian.org|archive.debian.org|g' /etc/apt/sources.list \
 && sed -i '/jessie-updates/d' /etc/apt/sources.list \
 && echo "Acquire::Check-Valid-Until false;" > /etc/apt/apt.conf.d/99no-check-valid

# Installer les outils nécessaires à la compilation

RUN apt-get update && apt-get install -y --force-yes openssl \
    build-essential \
    wget \
    perl \
    zlib1g-dev \
    libssl-dev \
    && rm -rf /var/lib/apt/lists/*

# Variables pour OpenSSL
ENV OPENSSL_VERSION=1.0.2u
ENV OPENSSL_DIR=/usr/local/openssl

# Télécharger et compiler OpenSSL 1.0.2 avec zlib
RUN wget https://www.openssl.org/source/openssl-$OPENSSL_VERSION.tar.gz && \
    tar xzf openssl-$OPENSSL_VERSION.tar.gz && \
    cd openssl-$OPENSSL_VERSION && \
    ./config --prefix=$OPENSSL_DIR --openssldir=/etc/ssl shared enable-comp enable-zlib && \
    make && make install && \
    cd .. && rm -rf openssl-$OPENSSL_VERSION*

RUN apt-get update && apt-get install -y --force-yes tcpdump && rm -rf /var/lib/apt/lists/*
# Ajouter le binaire au PATH
ENV PATH=$OPENSSL_DIR/bin:$PATH

# Définir le dossier de certificats
WORKDIR /certs

# Commande par défaut : serveur OpenSSL
CMD ["openssl", "s_server", "-accept", "4433", "-cert", "/certs/cert.pem", "-key", "/certs/key.pem", "-www"]


