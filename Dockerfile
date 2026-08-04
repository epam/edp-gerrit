FROM eclipse-temurin:21.0.11_10-jre-alpine-3.23

LABEL maintainer="SupportEPMD-EDP@epam.com"

# Overridable defaults
ENV GERRIT_HOME /var/gerrit
ENV GERRIT_SITE ${GERRIT_HOME}/review_site
ENV GERRIT_WAR ${GERRIT_HOME}/gerrit.war
ENV GERRIT_VERSION 3.14.2
ENV GERRIT_USER gerrit2
ENV GERRIT_INIT_ARGS "--install-all-plugins"

# Add our user and group first to make sure their IDs get assigned consistently, regardless of whatever dependencies get added
RUN adduser -D -h "${GERRIT_HOME}" -g "Gerrit User" -s /sbin/nologin "${GERRIT_USER}"

# Package versions belong to the Alpine release of the base tag; bump them
# together with the FROM line.
RUN set -x \
    && apk add --update --no-cache \
        bash=5.3.3-r1 \
        curl=8.20.0-r0 \
        git=2.52.0-r0 \
        git-gitweb=2.52.0-r0 \
        openssh-client-default=10.2_p1-r0 \
        openssl=3.5.7-r0 \
        perl=5.42.2-r0 \
        perl-cgi=4.71-r0 \
        su-exec=0.3-r0

# The gerrit-operator configures the site by exec-ing git commands as root
# against gerrit2-owned repositories; git >= 2.35.2 refuses that without a
# safe.directory exception. Single-purpose container, so allow all paths.
RUN git config --system --add safe.directory '*'

RUN mkdir /docker-entrypoint-init.d && \
    curl -fSsL https://gerrit-releases.storage.googleapis.com/gerrit-${GERRIT_VERSION}.war -o ${GERRIT_WAR}

#Download Plugins
ENV PLUGIN_VERSION=3.14
ENV GERRITFORGE_URL=https://gerrit-ci.gerritforge.com
ENV GERRITFORGE_ARTIFACT_DIR=lastSuccessfulBuild/artifact/bazel-bin/plugins

# CI job names differ per plugin: some branches build under
# plugin-<name>-bazel-master-stable-<v>, others under plugin-<name>-bazel-stable-<v>.
RUN for plugin in events-log oauth metrics-reporter-prometheus; do \
        curl -fSsL "${GERRITFORGE_URL}/job/plugin-${plugin}-bazel-master-stable-${PLUGIN_VERSION}/${GERRITFORGE_ARTIFACT_DIR}/${plugin}/${plugin}.jar" \
            -o "${GERRIT_HOME}/${plugin}.jar" \
        || curl -fSsL "${GERRITFORGE_URL}/job/plugin-${plugin}-bazel-stable-${PLUGIN_VERSION}/${GERRITFORGE_ARTIFACT_DIR}/${plugin}/${plugin}.jar" \
            -o "${GERRIT_HOME}/${plugin}.jar"; \
    done

# Ensure the entrypoint scripts are in a fixed location
COPY gerrit-entrypoint.sh /
COPY gerrit-start.sh /
RUN chmod +x /gerrit*.sh && \
    su-exec ${GERRIT_USER} mkdir -p $GERRIT_SITE

#Gerrit site directory is a volume, so configuration and repositories
#can be persisted and survive image upgrades.
VOLUME $GERRIT_SITE

ENTRYPOINT ["/gerrit-entrypoint.sh"]

EXPOSE 8080 29418

CMD ["/gerrit-start.sh"]
