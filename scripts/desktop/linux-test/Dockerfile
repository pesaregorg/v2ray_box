FROM debian:trixie-slim
RUN apt-get update && apt-get install -y --no-install-recommends \
  ca-certificates curl git unzip xz-utils iproute2 iptables nftables procps dash libcap2-bin sudo \
  dbus libglib2.0-bin gsettings-desktop-schemas libkf5config-bin libkf6config-bin \
  && rm -rf /var/lib/apt/lists/*
RUN git clone -q --depth 1 -b 3.50.2 https://github.com/flutter/flutter.git /flutter
ENV PATH=/flutter/bin:$PATH PUB_CACHE=/pub
RUN git config --system --add safe.directory '*' && flutter config --no-analytics >/dev/null && flutter precache --linux && flutter --version
RUN useradd -m tester && chmod -R a+rwX /flutter && mkdir -p /pub && chmod 777 /pub
