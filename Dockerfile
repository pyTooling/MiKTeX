# check=skip=InvalidDefaultArgInFrom;error=true
# The MIT License (MIT)
#
# Copyright © 2026 The pyTooling Authors
#
# Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
# documentation files (the “Software”), to deal in the Software without restriction, including without limitation the
# rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit
# persons to whom the Software is furnished to do so, subject to the following conditions:
#
# The above copyright notice and this permission notice shall be included in all copies or substantial portions of the
# Software.
#
# THE SOFTWARE IS PROVIDED “AS IS”, WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE
# WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
# COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR
# OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
ARG IMAGE
ARG MIKTEX_SRC_REPO
# CTAN mirror for MiKTeX's Debian packages and its package repository; default: FAU Erlangen (Germany).
# Without it, miktex.org redirects apt and every MiKTeX process to a random mirror - an unreachable one broke builds
# and runs ('Unable to connect', 'Could not connect to server').
ARG CTAN_MIRROR=https://ftp.fau.de/ctan
# Mirrors used while the image is built, if the first one can't be reached; default: GWDG Goettingen and TU Chemnitz.
ARG CTAN_FALLBACK_MIRRORS="https://ftp.gwdg.de/pub/ctan https://ftp.tu-chemnitz.de/pub/tex"
# Fingerprint of the key signing MiKTeX's Debian packages (MiKTeX Packager).
ARG MIKTEX_SIGNER_FINGERPRINT=D6BC243565B2087BC3F897C9277A7293F59E4889

FROM ${IMAGE}
ARG MIKTEX_SRC_REPO
ARG CTAN_MIRROR
ARG CTAN_FALLBACK_MIRRORS
ARG MIKTEX_SIGNER_FINGERPRINT

# Install dependencies via apt-get
RUN --mount=type=bind,target=/context \
    apt-get update \
 && xargs --no-run-if-empty --exit --arg-file=/context/Debian.packages apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/* \
 && apt-get clean \
 && printf -- "\n[DONE]\n"
# TODO: rm and clean can be replaced by `apt-get dist-clean`, when supported by all OS versions.

# Switch Dash to Bash
RUN ln -sf /bin/bash /bin/sh

# Install MikTeX
# The key comes from the same mirrors, as https://miktex.org/download/key redirects to a random one. Its fingerprint is
# checked, so a mirror can't deliver another key.
RUN printf -- "%s\n" "${CTAN_MIRROR}" ${CTAN_FALLBACK_MIRRORS} > /etc/ctan.mirrors
RUN while read -r mirror; do \
      curl -fsSL --connect-timeout 15 --retry 2 --retry-all-errors -o /tmp/miktex.key \
        "${mirror}/systems/win32/miktex/setup/miktex.org.key" && break; \
    done < /etc/ctan.mirrors \
 && gpg --batch --show-keys --with-colons /tmp/miktex.key | grep -q "^fpr:::::::::${MIKTEX_SIGNER_FINGERPRINT}:" \
 && gpg --batch --dearmor -o /usr/share/keyrings/miktex.gpg /tmp/miktex.key \
 && rm /tmp/miktex.key
# apt takes the first mirror of the list which can be reached.
RUN priority=0; \
    while read -r mirror; do \
      priority=$((priority + 1)); \
      printf -- "%s\tpriority:%s\n" "${mirror}/systems/win32/miktex/setup/deb" "${priority}"; \
    done < /etc/ctan.mirrors | tee /etc/apt/miktex.mirrors \
 && echo "deb [signed-by=/usr/share/keyrings/miktex.gpg] mirror+file:/etc/apt/miktex.mirrors ${MIKTEX_SRC_REPO} universe" \
    | tee /etc/apt/sources.list.d/miktex.list
# Install dependencies via apt-get
RUN --mount=type=bind,target=/context \
    apt-get update \
 && xargs --no-run-if-empty --exit --arg-file=/context/Install.packages apt-get install -y --no-install-recommends \
 && rm -rf /var/lib/apt/lists/* \
 && apt-get clean
# TODO: rm and clean can be replaced by `apt-get dist-clean`, when supported by all OS versions.

# Install executables like lualatex into /usr/local/bin
RUN miktexsetup --shared=yes finish

# Enable automatic package installations
RUN initexmf --admin --set-config-value [MPM]AutoInstall=1
RUN initexmf --admin --set-config-value [MPM]RemoteRepository=${CTAN_MIRROR}/systems/win32/miktex/tm/packages/

# Change line length settings in 'texmfapp.ini'
RUN configFile="$(find /usr/local/share/miktex-texmf -name "texmfapp.ini" 2>/dev/null | head -n 1)"; \
    printf -- "Patching '${configFile}' ..."; \
    if [[ -f "${configFile}" ]]; then \
      sed -i \
        -e 's/^error_line = .*/error_line = 1000/' \
        -e 's/^half_error_line = .*/half_error_line = 200/' \
        -e 's/^max_print_line = .*/max_print_line = 1000/' \
      "${configFile}"; \
      printf -- "[DONE]\n"; \
    else \
      printf -- "[NOT FOUND]\n"; \
    fi

RUN groupadd --gid 1000 latex \
 && useradd --uid 1000 --gid 1000 -m -d /latex latex \
 && printf -- "latex ALL=(root) NOPASSWD:ALL" > /etc/sudoers.d/latex \
 && chmod 0440 /etc/sudoers.d/latex \
 && printf -- "\n[DONE]\n"

WORKDIR /latex
ENV HOME=/latex

# Install LaTeX packages
RUN --mount=type=bind,target=/context \
    install -m 755 /context/miktex.install.sh /usr/local/bin/miktex.install.sh \
 && miktex.install.sh /context/Packages.list \
 && mkdir -p /usr/local/share/miktex-texmf/tex/latex/pytooling \
 && cp /context/pytooling.sty /usr/local/share/miktex-texmf/tex/latex/pytooling/ \
 && initexmf --admin --update-fndb \
 && printf -- "\n[DONE]\n"

# Install STDOUT filter scripts for LaTeX
RUN --mount=type=bind,target=/context \
    install -m 755 /context/filter.latexmk.sh /usr/local/bin/filter.latexmk.sh

# Configure MiKTeX directories and create directories if mountpoint from host is missing.
ENV MIKTEX_USERCONFIG=/latex/.miktex/texmfs/config \
    MIKTEX_USERDATA=/latex/.miktex/texmfs/data \
    MIKTEX_USERINSTALL=/latex/.miktex/texmfs/install \
    MIKTEX_MAINT_GIVEUP_AFTER_DAYS=9999

RUN mkdir -p $MIKTEX_USERCONFIG $MIKTEX_USERDATA $MIKTEX_USERINSTALL \
 && chown -R latex:latex /latex
