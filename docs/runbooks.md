# Runbooks

One section per alert. `<ns>` is the namespace in the alert (dev, staging or production).

Fixes go through Git: revert the bad commit on the environment branch and let Argo CD sync it. Production needs a manual Sync in Argo CD after the merge.

## ServiceDown

Prometheus cannot scrape the pod.

- `kubectl -n <ns> get pods` and `kubectl -n <ns> describe pod <pod>`
- `kubectl -n <ns> logs <pod> --previous` if it restarted
- If a recent deploy caused it, revert the commit on the branch

## DeploymentUnavailable

Every replica of a deployment is down.

- `kubectl -n <ns> get deploy,pods`
- `ImagePullBackOff`: the image tag in `k8s/overlays/<ns>` does not exist in ECR
- `CrashLoopBackOff`: see [PodCrashLooping](#podcrashlooping)
- Scaled to zero by hand: Sync the app in Argo CD to restore the replica count from Git

## DatabaseUnavailable

Postgres has no ready pod, so catalog and checkout fail.

- `kubectl -n <ns> get statefulset,pvc,pods`
- `kubectl -n <ns> logs <postgres-pod>`
- Password errors: `kubectl -n <ns> get externalsecret` must show `SecretSynced`

## HighErrorRate

More than 5% of requests return 5xx.

- Grafana → Explore → Loki: `{namespace="<ns>", app="<service>"} |= "error"`
- Grafana → Explore → Jaeger: find failing traces for the service
- Check whether a downstream service or Postgres is also alerting

## HighLatency

p95 latency above 500ms for 10 minutes.

- Jaeger: find the slowest span in a slow trace
- `kubectl -n <ns> top pods` for CPU throttling
- Check Postgres and Redis health

## ErrorBudgetFastBurn

The 99.5% SLO budget will be gone in about 2 days. Treat as an incident.

- Follow [HighErrorRate](#higherrorrate)
- If it started after a deploy, revert the commit straight away

## ErrorBudgetSlowBurn

The 99.5% SLO budget will be gone in about 5 days.

- Follow [HighErrorRate](#higherrorrate) during working hours
- Look for a steady trickle of errors rather than an outage

## PodCrashLooping

A container restarted more than twice in 15 minutes.

- `kubectl -n <ns> logs <pod> --previous`
- `kubectl -n <ns> describe pod <pod>`: `OOMKilled` means the memory limit is too low, see [ContainerMemoryNearLimit](#containermemorynearlimit)
- Missing config or secret: check the ConfigMap and ExternalSecret

## ContainerMemoryNearLimit

A container is using over 90% of its memory limit.

- `kubectl -n <ns> top pods`
- Raise the limit in `k8s/overlays/<ns>` if usage is normal growth, otherwise look for a leak

## ArgoCDAppUnhealthy

An Argo CD app is Degraded or Missing.

- Open the app in Argo CD and find the resource that is not healthy
- Follow the runbook for that resource above

## ArgoCDAppOutOfSync

An auto-synced app has not matched Git for 15 minutes, so its sync is failing.

- Argo CD → the app → Sync status shows the error
- Common causes: invalid manifest in the branch, a missing values file, or a resource changed by hand
