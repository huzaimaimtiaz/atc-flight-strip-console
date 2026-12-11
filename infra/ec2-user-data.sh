#!/bin/bash
# EC2 user data for the Assignment 3 Jenkins server (Ubuntu 24.04, t3.small).
#
# Installs Docker, then runs Jenkins (LTS, JDK 21) as a container that drives
# the host's Docker engine. Jenkins is configured as code (JCasC): admin user,
# anonymous read-only access, Jenkins URL, Gmail SMTP and the pipeline job,
# which a GitHub webhook triggers on every push to the application repository.
set -euxo pipefail
exec > >(tee -a /var/log/a3-setup.log) 2>&1

APP_REPO_URL="https://github.com/huzaimaimtiaz/atc-flight-strip-console.git"

# 2 GB swap: Jenkins, MySQL, Apache and headless Chrome share 2 GB of RAM.
if [ ! -f /swapfile ]; then
  fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
  echo '/swapfile none swap sw 0 0' >> /etc/fstab
fi

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y docker.io docker-compose-v2 git curl openssl
systemctl enable --now docker
usermod -aG docker ubuntu

TOKEN=$(curl -sX PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 300')
PUBLIC_IP=$(curl -s -H "X-aws-ec2-metadata-token: $TOKEN" http://169.254.169.254/latest/meta-data/public-ipv4)

mkdir -p /opt/jenkins/secrets /var/jenkins_home
cd /opt/jenkins

# Secrets read by JCasC from /run/secrets. The admin password is random and
# stays on this server (sudo cat /opt/jenkins/secrets/ADMIN_PASSWORD).
# The Gmail app password is set by the owner with set-smtp-password.sh.
[ -s secrets/ADMIN_PASSWORD ] || openssl rand -base64 18 | tr -d '/+=' > secrets/ADMIN_PASSWORD
[ -s secrets/SMTP_USER ] || printf 'huzaimaimtiaz2@gmail.com' > secrets/SMTP_USER
[ -s secrets/SMTP_PASSWORD ] || printf 'not-set-yet' > secrets/SMTP_PASSWORD
chown -R 1000:1000 secrets && chmod 700 secrets && chmod 600 secrets/*

cat > set-smtp-password.sh <<'SCRIPT'
#!/bin/bash
# Stores the Gmail address and app password Jenkins sends results from, then
# restarts Jenkins so the mail settings are applied. Input is not echoed.
set -euo pipefail
cd /opt/jenkins/secrets
read -rp "Gmail address that sends the test results: " SMTP_USER
read -rsp "Gmail app password (input hidden): " SMTP_PASSWORD; echo
printf '%s' "$SMTP_USER" > SMTP_USER
printf '%s' "${SMTP_PASSWORD// /}" > SMTP_PASSWORD
chown 1000:1000 SMTP_USER SMTP_PASSWORD && chmod 600 SMTP_USER SMTP_PASSWORD
docker restart jenkins >/dev/null
echo "Saved. Jenkins is restarting and will send mail as $SMTP_USER."
SCRIPT
chmod 755 set-smtp-password.sh

cat > plugins.txt <<'PLUGINS'
configuration-as-code
job-dsl
workflow-aggregator
pipeline-stage-view
git
github
docker-workflow
junit
mailer
timestamper
PLUGINS

cat > Dockerfile <<'DOCKERFILE'
FROM jenkins/jenkins:lts-jdk21
COPY plugins.txt /usr/share/jenkins/ref/plugins.txt
RUN jenkins-plugin-cli --plugin-file /usr/share/jenkins/ref/plugins.txt
DOCKERFILE

cat > /var/jenkins_home/casc.yaml <<CASC
jenkins:
  systemMessage: "CSC418 Assignment 3: ATC Flight Strip Console CI/CD (Huzaima Imtiaz, FA23-BDS-017)"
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
    adminAddress: "Jenkins A3 <\${SMTP_USER}>"
  mailer:
    smtpHost: "smtp.gmail.com"
    smtpPort: "465"
    useSsl: true
    charset: "UTF-8"
    authentication:
      username: "\${SMTP_USER}"
      password: "\${SMTP_PASSWORD}"
jobs:
  - script: >
      pipelineJob('atc-flight-strip-pipeline') {
        description('Assignment 3: build and deploy the ATC Flight Strip Console, run the Selenium suite in Docker, email the results to the pusher.')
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
                remote { url('${APP_REPO_URL}') }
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
docker build -t a3-jenkins:lts /opt/jenkins

DOCKER_GID=$(getent group docker | cut -d: -f3)

# Jenkins shares the host network (port 8080) and the host Docker engine.
# jenkins_home is mounted at the same path on the host, so workspace paths
# used by docker run -v and docker compose resolve to the same files.
docker rm -f jenkins 2>/dev/null || true
docker run -d --name jenkins --restart unless-stopped \
  --network host \
  --group-add "$DOCKER_GID" \
  -e JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Xmx768m" \
  -e CASC_JENKINS_CONFIG=/var/jenkins_home/casc.yaml \
  -v /var/jenkins_home:/var/jenkins_home \
  -v /opt/jenkins/secrets:/run/secrets:ro \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -v /usr/bin/docker:/usr/bin/docker:ro \
  -v /usr/libexec/docker/cli-plugins:/usr/libexec/docker/cli-plugins:ro \
  a3-jenkins:lts

# Warm the image cache so the first pipeline run is quicker.
docker pull mysql:8.0 || true
docker pull php:8.2-apache || true
docker pull selenium/standalone-chrome:158.0-20261124 || true

echo "A3 setup finished at $(date -u)"
