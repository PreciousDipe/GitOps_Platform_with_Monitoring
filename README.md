# GitOps Platform with Monitoring

[![Deploy to dev](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/dev-deployment.yaml/badge.svg)](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/dev-deployment.yaml)
[![Deploy to staging](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/staging-deployment.yaml/badge.svg)](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/staging-deployment.yaml)
[![Deploy to production](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/production-deployment.yaml/badge.svg)](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/workflows/production-deployment.yaml)

A microservice music store application deployed to Amazon EKS with GitOps. GitHub Actions handles CI/CD, Argo CD deploys the app to dev, staging and production, Terraform builds the infrastructure, and Prometheus, Grafana, Loki and Jaeger provide metrics, logs, traces and email alerts.

All pipeline runs: [GitHub Actions](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions)

---

## Architecture diagram

![Architecture](images/architecture.png)

---

## How it works

- A developer pushes code to the `dev` branch. GitHub Actions lints, tests, scans and builds every service, then pushes the images to Amazon ECR tagged with the commit SHA.
- The pipeline writes the new tag into the dev config. A webhook tells Argo CD, and Argo CD deploys dev automatically with self-heal.
- Dev is promoted to `staging`, and staging to `production`, through pull requests. The same image moves forward; nothing is rebuilt.
- Staging syncs automatically with self-heal. Production needs an approval in GitHub, then a manual sync in Argo CD which can only be done by a dev with permission to sync.
- A manual `kubectl edit` in production is not reverted; Argo CD marks it OutOfSync.
- Terraform runs from GitHub Actions and stores its state in Amazon S3, with a separate state for each environment and one for the shared platform.
- Vault stores the secrets, and External Secrets pulls them into each namespace, so no secret is kept in Git.
- Users reach the store through Route 53, a load balancer and the NGINX Gateway. cert-manager provides the TLS certificate.
- Each environment runs the music store with its own Postgres and Redis.
- Alloy sends logs to Loki, the services send traces to Jaeger, and Prometheus collects metrics. Grafana shows all three on dashboards and SLOs. Alertmanager sends alerts by email.

---

## URLs

- Dev: https://dev.platform.preciousdipe.name.ng
- Staging: https://staging.platform.preciousdipe.name.ng
- Production: https://production.platform.preciousdipe.name.ng
- Argo CD: https://argocd.platform.preciousdipe.name.ng
- Grafana: https://grafana.platform.preciousdipe.name.ng
- Vault: https://vault.platform.preciousdipe.name.ng

---

## Evidence

- Video walkthrough:

[https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/blob/production/images/capstone-video-upload.mp4](https://github.com/user-attachments/assets/b93be58d-efee-441e-9de7-fcf01b85f4f9)

- A successful CI pipeline run: [Deploy to dev](https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring/actions/runs/50295043176)

- Argo CD showing the synced applications:

![Argo CD apps](images/argocd-apps.png)

- Grafana dashboard with live metrics:

![Grafana dashboard](images/grafana-dashboard.png)

- An alert firing and its email notification, then the resolved email:

![Alert firing](images/alert-firing.png)
![Alert resolved](images/alert-resolved.png)

---

## Run it from scratch

**1. Build the infrastructure.** Export the variables listed in [terraform.yaml](.github/workflows/terraform.yaml), then:

```bash
git clone https://github.com/PreciousDipe/GitOps_Platform_with_Monitoring.git
cd GitOps_Platform_with_Monitoring
git checkout dev

bash infrastructure/script/tf-init.sh shared
terraform -chdir=infrastructure/environment/shared apply -target=module.networking -target=module.eks
terraform -chdir=infrastructure/environment/shared apply
terraform -chdir=infrastructure/environment/shared output
```

Add `AWS_ROLE_ARN`, `TERRAFORM_ROLE_ARN` and `ECR_REGISTRY` from the output as GitHub repository variables.

**2. Push code to the environment being worked on.** Each branch's pipeline applies that environment's Terraform state, then deploys it:

```bash
git push origin production
```

Merge each PR. For production, approve the deploy in GitHub Actions, then sync `music-store-production` in Argo CD.

**3. Platform changes are manual.** The shared platform state is not applied by the branch pipelines. To change it, run **Actions → Terraform → Run workflow**, choose `shared` and tick `apply`.

---

## Cleanup

```bash
for env in production staging dev shared; do
  terraform -chdir="infrastructure/environment/$env" destroy -auto-approve
done
```
