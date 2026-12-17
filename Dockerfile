FROM alpine:3.21

WORKDIR /redis-commander

# optional build arg to let the hardening process remove all package manager (apk, npm, yarn) too to not allow
# installation of packages anymore, default: do not remove "apk" to allow others to use this as a base image
# for own images
ARG REMOVE_APK=0

ENV SERVICE_USER=redis
ENV HOME=/redis-commander
ENV NODE_ENV=production

# only single copy command for most parts as other files are ignored via .dockerignore
# to create less layers
COPY . .

# Ship only non-secret templates: arbitrary runtime UIDs must be able to read them.
# Keep JSON root-owned, but let the default user create its connections file.
RUN  apk update \
  && apk upgrade \
  && apk add --no-cache ca-certificates dumb-init sed jq nodejs npm yarn icu-libs icu-data-en \
  && update-ca-certificates \
  && echo -e "\n---- Create runtime user and fix file access rights ----------" \
  && addgroup -S -g 10000 "${SERVICE_USER}" \
  && adduser "${SERVICE_USER}" -h "${HOME}" -G "${SERVICE_USER}" -S -u 10000 \
  && chown -R root:root "${HOME}" \
  && chown "${SERVICE_USER}:${SERVICE_USER}" "${HOME}/config" \
  && chmod 0755 "${HOME}/config" \
  && chmod 0644 "${HOME}"/config/*.json \
  && echo -e "\n---- Check config file syntax --------------------------------" \
  && for i in "${HOME}"/config/*.json; do echo "checking config file $i"; cat "$i" | jq empty; ret=$?; if [ $ret -ne 0 ]; then exit $ret; fi; done \
  && echo -e "\n---- Installing app ------------------------------------------" \
  && npm install --production -s \
  && echo -e "\n---- Cleanup and hardening -----------------------------------" \
  && rm -rf /tmp/* \
  && mkdir -m 0700 /tmp/redis-commander \
  && chown "${SERVICE_USER}:${SERVICE_USER}" /tmp/redis-commander \
  && "${HOME}/docker/harden.sh" \
  && rm -rf /root/.??* /root/cache /var/cache/apk/*

USER 10000:10000

HEALTHCHECK --interval=1m --timeout=2s CMD ["/redis-commander/bin/healthcheck.js"]

ENTRYPOINT ["/usr/bin/dumb-init", "--"]
CMD ["/redis-commander/docker/entrypoint.sh"]

EXPOSE 8081
