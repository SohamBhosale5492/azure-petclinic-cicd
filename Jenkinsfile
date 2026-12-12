
pipeline {
    agent any

    tools {
        jdk 'JDK17'
    }

    options {
        skipDefaultCheckout()
        disableConcurrentBuilds()
        timestamps()
        timeout(time: 30, unit: 'MINUTES')
        buildDiscarder(logRotator(
            numToKeepStr: '10',
            artifactNumToKeepStr: '5'
        ))
    }

    environment {
        JAVA_TOOL_OPTIONS = '-Duser.timezone=UTC'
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
                    junit testResults: '**/target/surefire-reports/TEST-*.xml',
                          allowEmptyResults: true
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
    }

    post {
        success {
            echo 'Continuous Integration completed successfully.'
        }

        failure {
            echo 'CI failed. Check the console output.'
        }

        always {
            echo "Build number: ${env.BUILD_NUMBER}"
        }
    }
}
