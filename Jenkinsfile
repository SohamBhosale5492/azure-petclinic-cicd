
pipeline {
    agent any

    tools {
        jdk 'JDK17'
    }

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 60, unit: 'MINUTES')
        buildDiscarder(logRotator(
            numToKeepStr: '10',
            artifactNumToKeepStr: '5'
        ))
    }

    triggers {
        pollSCM('H/5 * * * *')
    }

    environment {
        JAVA_TOOL_OPTIONS = '-Duser.timezone=UTC'
        ACR_NAME = 'acrpetclinicdevcin001'
        ACR_SUFFIX = 'g3g7gmcngxg0gycz'
        ACR_LOGIN_SERVER = 'acrpetclinicdevcin001-g3g7gmcngxg0gycz.azurecr.io'
        IMAGE_NAME = 'petclinic'
    }

    stages {
        stage('Checkout') {
            steps {
                deleteDir()
                checkout scm
            }
        }

        stage('Verify Environment') {
            steps {
                sh '''
                    whoami
                    java -version
                    git --version
                    docker --version
                    trivy --version
                    chmod +x mvnw
                    ./mvnw --version
                '''
            }
        }

        stage('Build and Test') {
            steps {
                sh './mvnw -B -ntp clean verify'
            }

            post {
                always {
                    junit(
                        testResults: '**/target/surefire-reports/TEST-*.xml',
                        allowEmptyResults: true
                    )
                }
            }
        }

        stage('Archive Artifact') {
            steps {
                archiveArtifacts(
                    artifacts: 'target/*.jar',
                    fingerprint: true
                )
            }
        }

        stage('Generate Image Version') {
            steps {
                script {
                    env.GIT_SHORT_COMMIT = sh(
                        script: 'git rev-parse --short=7 HEAD',
                        returnStdout: true
                    ).trim()

                    env.IMAGE_TAG = "${env.BUILD_NUMBER}-${env.GIT_SHORT_COMMIT}"

                    env.IMAGE_URI = "${env.ACR_LOGIN_SERVER}/${env.IMAGE_NAME}:${env.IMAGE_TAG}"
                }

                echo "Image version: ${env.IMAGE_TAG}"
                echo "Image URI: ${env.IMAGE_URI}"
            }
        }

        stage('Docker Build') {
            steps {
                sh '''
                    docker build --pull -t "$IMAGE_URI" .

                    docker image inspect \
                        --format '{{.Id}}' "$IMAGE_URI"
                '''
            }
        }

        stage('Security Scan') {
            steps {
                sh '''
                    trivy image \
                        --image-src docker \
                        --scanners vuln \
                        --severity HIGH,CRITICAL \
                        --timeout 15m \
                        --exit-code 0 \
                        --format table \
                        --output trivy-report.txt \
                        "$IMAGE_URI"

                    cat trivy-report.txt

                    trivy image \
                        --image-src docker \
                        --scanners vuln \
                        --severity HIGH,CRITICAL \
                        --ignore-unfixed \
                        --timeout 15m \
                        --exit-code 1 \
                        "$IMAGE_URI"
                '''
            }

            post {
                always {
                    archiveArtifacts(
                        artifacts: 'trivy-report.txt',
                        allowEmptyArchive: true
                    )
                }
            }
        }

        stage('Push to ACR') {
            steps {
                sh '''
                    az login --identity --output none

                    az acr login \
                        --name "$ACR_NAME" \
                        --suffix "$ACR_SUFFIX"

                    docker push "$IMAGE_URI"

                    printf '%s\\n' "$IMAGE_URI" > image-reference.txt
                '''

                archiveArtifacts(
                    artifacts: 'image-reference.txt',
                    fingerprint: true
                )
            }

            post {
                always {
                    sh 'docker logout "$ACR_LOGIN_SERVER" || true'
                }
            }
        }

        stage('Deploy to Azure VM') {
            steps {
                withCredentials([
                    sshUserPrivateKey(
                        credentialsId: 'petclinic-deploy-ssh',
                        keyFileVariable: 'SSH_KEY',
                        usernameVariable: 'SSH_USER'
                    )
                ]) {
                    sh '''
                        set +x

                        ssh -i "$SSH_KEY" \
                            -o BatchMode=yes \
                            -o IdentitiesOnly=yes \
                            -o ConnectTimeout=10 \
                            -o StrictHostKeyChecking=yes \
                            -o UserKnownHostsFile=/etc/ssh/petclinic_known_hosts \
                            "$SSH_USER@10.0.1.4" \
                            "sudo -n -H /usr/local/sbin/petclinic-deploy $IMAGE_TAG"
                    '''
                }
            }
        }
    }

    post {
        success {
            echo 'CI/CD pipeline completed successfully.'
        }

        failure {
            echo 'Pipeline failed. Check the console output.'
        }

        always {
            echo "Build number: ${env.BUILD_NUMBER}"
        }
    }
}
