// Assignment 4 pipeline: triggered by a push to this repository (GitHub webhook).
// Rebuilds the web server image with the current RESPONSE_DELAY, pushes it to
// Docker Hub and rolls it out on the K3s cluster.
pipeline {
    agent any

    options {
        timestamps()
        disableConcurrentBuilds()
        timeout(time: 20, unit: 'MINUTES')
        buildDiscarder(logRotator(numToKeepStr: '30'))
    }

    triggers {
        githubPush()
    }

    environment {
        IMAGE      = 'huzaimaimtiaz/atc-flight-strip-console'
        DEPLOYMENT = 'web-server'
        CONTAINER  = 'web'
        // Jenkins runs on the K3s master and reaches the cluster through its kubeconfig.
        KUBECONFIG = '/etc/rancher/k3s/k3s.yaml'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
                script {
                    env.COMMIT = sh(script: 'git rev-parse --short HEAD', returnStdout: true).trim()
                    env.TAG    = "${env.BUILD_NUMBER}-${env.COMMIT}"
                    env.DELAY  = readFile('RESPONSE_DELAY').trim()
                }
                echo "Commit ${env.COMMIT}: RESPONSE_DELAY = ${env.DELAY} s, image tag ${env.TAG}"
            }
        }

        stage('Build image') {
            steps {
                sh 'docker build -t "$IMAGE:$TAG" -t "$IMAGE:latest" .'
            }
        }

        stage('Push to Docker Hub') {
            steps {
                sh '''
                    docker push "$IMAGE:$TAG"
                    docker push "$IMAGE:latest"
                '''
            }
        }

        stage('Deploy to K3s') {
            steps {
                sh '''
                    kubectl set image deployment/"$DEPLOYMENT" "$CONTAINER"="$IMAGE:$TAG"
                    kubectl rollout status deployment/"$DEPLOYMENT" --timeout=180s
                    kubectl get pods -o wide -l app=atc-web
                '''
            }
        }
    }

    post {
        success {
            echo "Deployed ${env.IMAGE}:${env.TAG} (RESPONSE_DELAY ${env.DELAY} s)."
        }
    }
}
