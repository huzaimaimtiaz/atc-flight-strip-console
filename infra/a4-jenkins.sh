#!/bin/bash
# Assignment 4: runs Jenkins on the K3s master as a Docker container.
# It uses the host's Docker engine to build and push the web image, and the
# K3s kubeconfig (/etc/rancher/k3s/k3s.yaml) with kubectl to roll it out.
set -euxo pipefail
PUBLIC_IP="${1:?usage: a4-jenkins.sh <elastic-ip>}"
REPO_URL="https://github.com/huzaimaimtiaz/atc-flight-strip-console.git"

mkdir -p /opt/jenkins/secrets /var/jenkins_home
cd /opt/jenkins
[ -s secrets/ADMIN_PASSWORD ] || openssl rand -base64 18 | tr -d '/+=' > secrets/ADMIN_PASSWORD
chown -R 1000:1000 secrets && chmod 700 secrets && chmod 600 secrets/*

cat > plugins.txt <<'PLUGINS'
configuration-as-code
job-dsl
workflow-aggregator
pipeline-stage-view
git
github
timestamper
PLUGINS

cat > Dockerfile <<'DOCKERFILE'
FROM jenkins/jenkins:lts-jdk21
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
DOCKERFILE

cat > /var/jenkins_home/casc.yaml <<CASC
jenkins:
  systemMessage: "CSC418 Assignment 4: ATC Flight Strip Console on K3s (Huzaima Imtiaz, FA23-BDS-017)"
  numExecutors: 1
  securityRealm:
    local:
      allowsSignup: false
      users:
        - id: "huzaima"
          name: "Huzaima Imtiaz"
          password: "\${ADMIN_PASSWORD}"
  authorizationStrategy:
    loggedInUsersCanDoAnything:
      allowAnonymousRead: true
unclassified:
  location:
    url: "http://${PUBLIC_IP}:8080/"
jobs:
  - script: >
      pipelineJob('atc-k3s-pipeline') {
        description('Assignment 4: rebuild the web image with RESPONSE_DELAY, push it to Docker Hub and roll it out on K3s.')
        properties {
          pipelineTriggers {
            triggers {
              githubPush()
            }
          }
        }
        definition {
          cpsScm {
            scm {
              git {
                remote { url('${REPO_URL}') }
                branch('*/main')
              }
            }
            scriptPath('Jenkinsfile')
            lightweight(true)
          }
        }
      }
CASC
chown -R 1000:1000 /var/jenkins_home
docker build -t a4-jenkins:lts /opt/jenkins

DOCKER_GID=$(getent group docker | cut -d: -f3)
docker rm -f jenkins 2>/dev/null || true
docker run -d --name jenkins --restart unless-stopped \
  --network host \
  --group-add "$DOCKER_GID" \
  -e JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Xmx1024m" \
  -e CASC_JENKINS_CONFIG=/var/jenkins_home/casc.yaml \
  -v /var/jenkins_home:/var/jenkins_home \
  -v /opt/jenkins/secrets:/run/secrets:ro \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v /usr/bin/docker:/usr/bin/docker:ro \
  -v /usr/local/bin/k3s:/usr/local/bin/kubectl:ro \
  -v /etc/rancher/k3s/k3s.yaml:/etc/rancher/k3s/k3s.yaml:ro \
  a4-jenkins:lts
