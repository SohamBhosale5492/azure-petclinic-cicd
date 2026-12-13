# DevOps on Azure — Spring PetClinic CI/CD

| File                                | Purpose                                |
| ----------------------------------- | -------------------------------------- |
| [Jenkinsfile](Jenkinsfile)          | Automated CI/CD pipeline               |
| [Dockerfile](Dockerfile)            | Multi-stage application image          |
| [compose.yaml](deploy/compose.yaml) | Application and MySQL services         |
| [deploy.sh](deploy/deploy.sh)       | Deployment, health checks and rollback |
| [.env.example](deploy/.env.example) | Configuration template                 |

An end-to-end CI/CD project on Microsoft Azure that automatically builds, tests, scans and deploys a Spring Boot application using Jenkins and Docker.

I used the open-source [Spring PetClinic](https://github.com/spring-projects/spring-petclinic) application to focus on the DevOps side of software delivery — cloud infrastructure, pipeline automation, security and deployment recovery.

## Project highlights

|           83/83 tests passed           |          2m 17s pipeline          |                  Automatic rollback                  |
| :------------------------------------: | :-------------------------------: | :--------------------------------------------------: |
| Zero failures in the verified test run | Successful SCM-triggered Build #7 | Previous healthy image restored in a controlled test |

## Architecture

![DevOps on Azure architecture](docs/architecture.png)

The environment uses two Ubuntu VMs in separate subnets of an Azure virtual network: one for Jenkins and one for the application. Azure Container Registry (ACR) stores versioned images. Jenkins deploys over private SSH, and the application runs alongside MySQL using Docker Compose.

## CI/CD workflow

1. **Trigger** — Jenkins detects changes on the GitHub `develop` branch through SCM polling every five minutes.
2. **Build & test** — Maven compiles the application, executes tests and archives the JAR.
3. **Containerize & scan** — Docker builds the image; Trivy blocks publishing if fixable HIGH or CRITICAL vulnerabilities are found.
4. **Publish** — Jenkins pushes the scanned image to ACR using its Azure managed identity.
5. **Deploy & verify** — The application VM pulls the image, updates the application container and checks its health. If deployment fails, the previous working image is restored.

![Successful automatically triggered Jenkins pipeline](docs/evidence/jenkins-success.png)

## Technology stack

| Area                     | Tools                                                |
| ------------------------ | ---------------------------------------------------- |
| Cloud                    | Azure VMs, ACR, VNet, NSGs, Managed Identities, RBAC |
| CI/CD                    | Jenkins, Git, GitHub                                 |
| Containers               | Docker, Docker Compose                               |
| Build & security         | Java 17, Maven, JUnit, Trivy                         |
| Application & automation | Spring Boot, MySQL 8.4, Ubuntu, Bash                 |

## Security and reliability

- Multi-stage Docker build with a non-root application user and restricted container privileges.
- Managed identity authentication to ACR (`AcrPush` for Jenkins, `AcrPull` for the application VM).
- Private SSH deployment with a dedicated credential, verified host key and restricted sudo permissions.
- Application health checks, persistent MySQL storage and automatic rollback.

### What I tested

| Scenario          | Actual result                                                                                                                         |
| ----------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| Automated build   | Build #7 triggered by an SCM change and completed successfully in 2m 17s.                                                             |
| Vulnerable image  | Build #2 detected three HIGH glibc package findings and blocked publishing. After patching, Build #3 passed the security gate.        |
| Failed deployment | A deliberately unhealthy image was rejected. The deployment script restored the previous image and the health endpoint returned `UP`. |

[View security gate evidence](docs/evidence/security-gate.png) · [View deployment and rollback details](docs/project-guide.md#automatic-rollback-a-controlled-failure-test)

## Running application

![Spring PetClinic application deployed on Azure](docs/evidence/petclinic-home.png)

The application and its database-backed Owners page were verified through an SSH tunnel.

## Explore the project

| File                  | Purpose                                             |
| --------------------- | --------------------------------------------------- |
| `Jenkinsfile`         | Automated build, test, scan, publish and deployment |
| `Dockerfile`          | Multi-stage application image                       |
| `deploy/compose.yaml` | Application and MySQL services                      |
| `deploy/deploy.sh`    | Health checks and rollback                          |
| `deploy/.env.example` | Configuration template without real secrets         |

**[Local setup, Azure operations and technical notes →](docs/project-guide.md)**

This is a development environment, not a highly available production deployment. VMs are deallocated when not in use; no permanent public demo is provided. The deployment replaces a single application container and may briefly interrupt service.

## Credits

**Soham Bhosale** — DevOps implementation and Azure deployment.

Application source: [Spring PetClinic](https://github.com/spring-projects/spring-petclinic). Original licensing and notices apply.
