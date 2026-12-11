// CSC418 DevOps for Cloud Computing, Assignment 3
// Huzaima Imtiaz, FA23-BDS-017, BDS-7
//
// Pipeline for the ATC Flight Strip Console.
//
//   1. Checkout        fetch the application code that was just pushed and
//                      read the commit author's email address from it
//   2. Build & Deploy  build the web image and bring the containerized
//                      deployment up with docker compose (it is down before
//                      the first push)
//   3. Health check    wait until the app answers with the database connected
//   4. Fetch tests     clone the Selenium test repository from GitHub
//   5. Test            build the test image (Python, Selenium, headless
//                      Chrome) and run the test suite inside a container
//   post               publish the JUnit results and email them to the
//                      collaborator who made the push
//
// The pipeline is triggered by a GitHub webhook on every push to the
// application repository. No email address is written in this file: the
// recipient is always taken from the commit that triggered the build.

pipeline {
    agent any

    options {
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '30'))
        disableConcurrentBuilds()
    }

    triggers {
        githubPush()
    }

    environment {
        COMPOSE_PROJECT = 'atc-a3'
        APP_PORT        = '8300'
        APP_NETWORK     = 'atc-a3-net'
        TEST_REPO_URL   = 'https://github.com/huzaimaimtiaz/atc-selenium-tests.git'
        TEST_BRANCH     = 'main'
        TEST_IMAGE      = 'atc-selenium-tests:latest'
        RESULTS_DIR     = 'test-results'
    }

    stages {

        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.COMMIT_SHA   = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.COMMIT_MSG   = sh(script: 'git log -1 --pretty=format:%s', returnStdout: true).trim()
                    env.AUTHOR_NAME  = sh(script: 'git log -1 --pretty=format:%an', returnStdout: true).trim()
                    // The person who made the push, as recorded in the commit.
                    env.AUTHOR_EMAIL = sh(script: 'git log -1 --pretty=format:%ae', returnStdout: true).trim()
                    echo "Commit ${env.COMMIT_SHA} by ${env.AUTHOR_NAME} <${env.AUTHOR_EMAIL}>: ${env.COMMIT_MSG}"
                }
            }
        }

        stage('Build & Deploy') {
            steps {
                sh '''
                    set -eux
                    docker compose -p "$COMPOSE_PROJECT" down --remove-orphans || true
                    docker compose -p "$COMPOSE_PROJECT" build web
                    docker compose -p "$COMPOSE_PROJECT" up -d
                    docker compose -p "$COMPOSE_PROJECT" ps
                '''
            }
        }

        stage('Health check') {
            steps {
                sh '''
                    set -eu
                    for attempt in $(seq 1 40); do
                        if curl -fs "http://localhost:${APP_PORT}/index.php" | grep -q 'DB_OK'; then
                            echo "Application is up on port ${APP_PORT} with the database connected."
                            exit 0
                        fi
                        echo "attempt ${attempt}: not ready yet"
                        sleep 5
                    done
                    echo "Application did not become healthy in time."
                    docker compose -p "$COMPOSE_PROJECT" logs --tail 50
                    exit 1
                '''
            }
        }

        stage('Fetch tests') {
            steps {
                dir('selenium-tests') {
                    git url: env.TEST_REPO_URL, branch: env.TEST_BRANCH
                }
            }
        }

        stage('Test (Selenium, headless Chrome in Docker)') {
            steps {
                sh '''
                    set -eux
                    rm -rf "$RESULTS_DIR" && mkdir -p "$RESULTS_DIR" && chmod 777 "$RESULTS_DIR"
                    docker build -t "$TEST_IMAGE" selenium-tests

                    # The test container joins the deployment's network and
                    # reaches the web container by its service name.
                    docker run --rm \
                        --network "$APP_NETWORK" \
                        --shm-size=1g \
                        -e BASE_URL=http://web \
                        -v "$WORKSPACE/$RESULTS_DIR:/results" \
                        "$TEST_IMAGE" || echo "Some tests failed, see the report."
                '''
            }
        }
    }

    post {
        always {
            script {
                def summary = null
                if (fileExists("${env.RESULTS_DIR}/junit.xml")) {
                    summary = junit(testResults: "${env.RESULTS_DIR}/junit.xml", allowEmptyResults: true)
                    archiveArtifacts artifacts: "${env.RESULTS_DIR}/**", allowEmptyArchive: true
                }

                def total   = summary ? summary.totalCount : 0
                def failed  = summary ? summary.failCount  : 0
                def skipped = summary ? summary.skipCount  : 0
                def passed  = summary ? summary.passCount  : 0
                def result  = currentBuild.currentResult

                def recipient = env.AUTHOR_EMAIL ?: ''
                if (!recipient) {
                    echo 'No author email found in the commit, so no email was sent.'
                    return
                }
                echo "Emailing test results to the author of the push: ${recipient}"

                def body = """ATC Flight Strip Console: Selenium test results

CSC418 DevOps for Cloud Computing, Assignment 3
Huzaima Imtiaz, FA23-BDS-017

Hello ${env.AUTHOR_NAME ?: ''},

Your push to the application repository triggered this Jenkins pipeline.

Commit       : ${env.COMMIT_SHA ?: 'unknown'} - ${env.COMMIT_MSG ?: ''}
Pushed by    : ${env.AUTHOR_NAME ?: 'unknown'} <${recipient}>
Build        : ${env.JOB_NAME} #${env.BUILD_NUMBER}
Build result : ${result}

Selenium test results (headless Chrome, run in a Docker container)
  Total   : ${total}
  Passed  : ${passed}
  Failed  : ${failed}
  Skipped : ${skipped}

Test report  : ${env.BUILD_URL}testReport/
HTML report  : ${env.BUILD_URL}artifact/${env.RESULTS_DIR}/report.html
Console log  : ${env.BUILD_URL}console

The application is running at http://<EC2-public-IP>:${env.APP_PORT}/
"""
                mail to: recipient,
                     subject: "ATC Flight Strip Console tests: ${passed}/${total} passed (${result}, build #${env.BUILD_NUMBER})",
                     body: body
            }
        }
    }
}
