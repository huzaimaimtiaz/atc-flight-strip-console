# ATC Flight Strip Console

CSC418 DevOps for Cloud Computing, Assignment 3 (Huzaima Imtiaz, FA23-BDS-017).

A small PHP 8.2 + Apache web app where air traffic controllers sign in and file
flight strips, stored in a MySQL 8.0 database server. Both run as containers
with Docker Compose.

## CI/CD

`Jenkinsfile` is the pipeline Jenkins runs on AWS EC2 whenever someone pushes
to this repository (GitHub webhook):

1. **Checkout**: reads the pusher's name and email from the latest commit.
2. **Build & Deploy**: builds the web image and brings the app up on port 8300.
3. **Health check**: waits until the app answers and reaches the database.
4. **Fetch tests**: clones the [Selenium test repo](https://github.com/huzaimaimtiaz/atc-selenium-tests).
5. **Test**: runs the 20 tests in a headless Chrome container on the app's network.
6. **Email**: sends the results to the email address of the commit author.

`infra/ec2-user-data.sh` sets up the EC2 server (Docker, Jenkins as code).

Jenkins: http://13.204.67.60:8080/job/atc-flight-strip-pipeline/  
Application (after a push triggers the pipeline): http://13.204.67.60:8300/

## Run locally

```bash
docker compose up -d --build   # http://localhost:8300
docker compose down
```
