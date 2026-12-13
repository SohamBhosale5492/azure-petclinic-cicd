# Project guide

[← Back to project README](../README.md)

Detailed implementation notes, test evidence and operational instructions for the Azure DevOps project.

## Security controls

| Control | Purpose |
| --- | --- |
| Multi-stage Dockerfile | Keeps build tooling out of the final runtime image |
| Non-root application user | Reduces privileges inside the application container |
| `cap_drop: ALL`, `no-new-privileges` | Restricts application container privileges |
| Loopback-bound HTTP ports | Avoids directly exposing Jenkins and PetClinic to the internet |
| NSG-restricted SSH | Limits management and deployment network access |
| Dedicated SSH key and known-host verification | Authenticates Jenkins and verifies the destination server |
| Restricted sudo and root-owned deployment script | Limits the deployment account to the approved deployment entry point |
| ACR managed identities and RBAC | Avoids storing Azure client secrets in the automated pipeline |
| VM-local `.env`, mode `600` | Keeps database configuration outside source control |
| Trivy gate | Prevents publishing images with detected, fixable HIGH or CRITICAL findings |

These are development-environment controls. Docker access on the Jenkins VM is privileged; trusted repository contributors and a secured Jenkins instance are required. Deployment SSH credentials are still necessary. No claim of complete vulnerability absence or production-level isolation is made.

## Verified results

| Evidence | Observed result |
| --- | --- |
| Automated testing | 83 tests run, 0 failures, 0 errors, 0 skipped in verified Maven run |
| Successful automated pipeline | Build #7, triggered by an SCM change, completed in 2m 17s |
| Security policy | Build #2 detected three HIGH package findings and skipped ACR publishing |
| Security remediation | Targeted glibc package upgrades; Build #3 passed the security gate and published successfully |
| Image versioning | Published tags include `3-6faf741`, `5-efca624`, `6-20b8d08`, `7-d71c320` |
| Automated deployment | Build #5 succeeded; later automated Build #7 also succeeded |
| Rollback | A deliberately unhealthy image was rejected; previous image restored and health returned `UP` |

### Security remediation: a real failed build

Build #2 identified three HIGH findings associated with the same reported glibc CVE across `libc-bin`, `libc6` and `locales`. The scan showed installed version `2.35-0ubuntu3.18` and fixed version `2.35-0ubuntu3.19`. The security gate stopped publishing. I updated the Dockerfile to explicitly upgrade the affected runtime packages and rebuilt the image. Build #3 passed the existing gate without weakening the policy.

![Build 2 blocked by Trivy](evidence/security-gate.png)

### Automatic rollback: a controlled failure test

The test used a temporary image derived from a healthy application image, with a Docker health check intentionally configured to fail. It was published after scanning and deployed directly through the restricted deployment script.

| Test step | Result |
| --- | --- |
| Previous image | `5-efca624` |
| Deliberately unhealthy test image | `0-cf8b8539` |
| Unhealthy container detected | 11.5s Compose health wait |
| Previous image restored | 11.5s Compose health wait for restored container |
| HTTP health endpoint | `UP` |
| Deployment script exit status | `1` (correctly reports failed release) |
| Database | Existing MySQL container remained healthy; its older creation time supports that it was not recreated during the test; the pre-test container ID was not recorded |

The two health-wait durations are not a measured end-to-end outage duration. The rollback test exercised the deployment script directly, not a deliberately failing Jenkins build. The test image tag was subsequently removed from the registry.

## Running application

![Spring PetClinic homepage](evidence/petclinic-home.png)

The homepage and database-backed Owners page were verified through an SSH tunnel. The application uses upstream sample data and a persistent MySQL volume.

## Repository structure

```text
.
├── Jenkinsfile             # Build, test, scan, publish and deploy
├── Dockerfile              # Multi-stage application container
├── .dockerignore           # Build context exclusions
├── .gitignore              # Includes local secret-file exclusions
├── deploy/
│   ├── compose.yaml        # Application + MySQL services
│   ├── .env.example        # Configuration template (no real secrets)
│   └── deploy.sh           # Health-based deployment and rollback
├── docs/
│   ├── architecture.png    # Architecture diagram
│   ├── architecture.svg    # Editable vector source
│   ├── cicd-workflow.md    # SCM polling documentation
│   └── evidence/           # Selected implementation screenshots
├── pom.xml                 # Upstream Maven configuration
├── mvnw                    # Maven Wrapper
└── src/                    # Upstream Spring PetClinic application
```

## Run locally

Prerequisites: Git, Java 17, Docker Engine/Desktop with Compose, and a shell such as Bash or WSL. The Maven integration tests require a working Docker daemon.

```bash
git clone https://github.com/SohamBhosale5492/azure-petclinic-cicd.git
cd azure-petclinic-cicd
git switch develop
export JAVA_TOOL_OPTIONS='-Duser.timezone=UTC'
chmod +x mvnw
./mvnw -B -ntp clean verify
docker build --pull -t petclinic:local .
```

For a fresh local Compose environment, create `deploy/.env` from `deploy/.env.example` and set unique database passwords before starting. Do not overwrite an existing environment file or change passwords for an initialized database volume without coordinating the database account update.

```bash
cd deploy
# Only copy the template when .env does not exist.
test -f .env || cp .env.example .env
chmod 600 .env
# Edit .env and set PETCLINIC_IMAGE=petclinic:local,
# MYSQL_USER, MYSQL_PASSWORD and MYSQL_ROOT_PASSWORD.
nano .env
docker compose config --quiet
docker compose up -d --wait --wait-timeout 180
docker compose ps
curl -fsS http://127.0.0.1:8080/actuator/health
```

Open <http://localhost:8080/>. To stop the local environment without deleting its MySQL data volume:

```bash
docker compose down
```

Do not add `-v` unless you intentionally want to delete the local database volume.

## Azure deployment and operation

This repository documents the implemented environment; it is not a one-command Azure infrastructure provisioning package. The resources were provisioned through Azure Portal with supporting CLI commands. For a new environment, configure the VNet, subnets, VM sizes, SSH access, managed identities, ACR and deployment credentials before running the pipeline. Update environment-specific registry and host references in `Jenkinsfile` and `deploy/deploy.sh` to match that environment.

For the existing environment:

- Start the application VM first, confirm its Compose services are healthy, then start the Jenkins VM. This avoids deployments targeting a stopped application server.
- Connect to the Jenkins UI through its administrator SSH tunnel. The pipeline job tracks `develop` and uses the configured `JDK17` tool and `petclinic-deploy-ssh` credential.
- Install or update the reviewed `deploy/deploy.sh` as root at `/usr/local/sbin/petclinic-deploy`; keep the Compose directory and `.env` root-owned. The deployment account is authorized only for the approved script through sudoers. The installed script is not automatically overwritten by repository changes.
- Verify the deployment using the commands below on the application VM.

```bash
sudo docker compose --project-directory /opt/petclinic \
  -f /opt/petclinic/compose.yaml ps
sudo grep '^PETCLINIC_IMAGE=' /opt/petclinic/.env
curl -fsS http://127.0.0.1:8080/actuator/health
```

The application is accessed through a local SSH tunnel (local port `8081` to VM loopback port `8080`). The Jenkins UI similarly uses a tunnel to loopback port `9090`.

When finished, ensure no builds are running, deallocate Jenkins first and then the application VM. Azure VM compute charges stop upon deallocation; disks, static public IPs and ACR can continue to incur charges. Do not delete volumes or cloud resources merely to stop compute charges.

## Limitations and next improvements

- A single application container is replaced during deployment, so brief downtime is possible. This is not a blue-green or highly available deployment.
- Rollback covers ordinary deployment and health-check failures, not every host crash or interrupted execution scenario. Previous image availability is required.
- SCM polling is periodic rather than event-driven, and both VMs need to be running for automatic deployment.
- The pipeline scans the application container, not every infrastructure component or the separate MySQL image. More comprehensive scanning, monitoring and alerting are future improvements.
- Image tags provide traceability but are mutable unless registry protections are configured; digest-pinned deployment is a potential improvement.
- Reusable infrastructure provisioning, budget automation and credential lifecycle cleanup are follow-up work. This project does not claim Terraform, Ansible or Kubernetes implementation.
