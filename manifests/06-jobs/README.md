# 06 - Jobs and CronJobs

A Deployment keeps pods running forever. A **Job** runs pods until a task **finishes successfully**. A **CronJob** creates a Job on a schedule.

## Files

| File | Kind | What it does |
| --- | --- | --- |
| `job.yaml` | Job | A one-off "migration" that retries up to 3 times and is cleaned up after 1 hour |
| `cronjob.yaml` | CronJob | A "backup" every night at 02:00 Rome time; never two at once |

## Role in Kubernetes

| Use a Job for | Use a CronJob for |
| --- | --- |
| Database migrations before a release | Nightly backups |
| One-off data imports or fixes | Periodic reports, cleanups, cache warming |
| Batch processing (split across parallel pods) | Certificate or token rotation |

## How a Job is provisioned

1. The API server stores the Job.
2. The **Job controller** creates a pod from `spec.template`, which is then scheduled and run as usual.
3. Container exits with code `0` → the pod is `Succeeded`, and the Job is `Complete` when `completions` successes are reached (default 1).
4. Container exits non-zero:
   - `restartPolicy: OnFailure` → the kubelet restarts the container **in the same pod**;
   - `restartPolicy: Never` → the controller creates a **new pod** (failed pods stay around so you can read their logs).
   - Retries wait 10s, 20s, 40s ... up to 6 minutes. After `backoffLimit` failures the Job is marked `Failed`.
5. `activeDeadlineSeconds` fails the Job if it runs too long overall. `ttlSecondsAfterFinished` deletes the Job and its pods after it finishes.

A Job's pods must use `restartPolicy: Never` or `OnFailure`. The default for Pods, `Always`, is rejected.

**Parallel Jobs**

```yaml
spec:
  completions: 10        # 10 successful pods needed in total
  parallelism: 3         # at most 3 running at once
  completionMode: Indexed  # each pod gets JOB_COMPLETION_INDEX 0..9 to pick its share of the work
```

## How a CronJob is provisioned

1. The **CronJob controller** checks schedules about every 10 seconds.
2. When the schedule fires, it creates a **Job** from `jobTemplate`, and that Job creates pods as above.
3. It keeps the last `successfulJobsHistoryLimit` and `failedJobsHistoryLimit` Jobs and deletes older ones.

**Schedule format** (minute hour day-of-month month day-of-week):

| Schedule | Runs |
| --- | --- |
| `"*/5 * * * *"` | Every 5 minutes |
| `"0 2 * * *"` | Every day at 02:00 |
| `"0 9 * * 1-5"` | Weekdays at 09:00 |
| `"0 0 1 * *"` | First day of each month at midnight |

Without `timeZone`, times follow the kube-controller-manager's time zone, usually **UTC**. `timeZone: "Europe/Rome"` follows Italian time, including daylight saving.

**concurrencyPolicy**: `Allow` (default; runs can overlap), `Forbid` (skip the new run if the last is still going), `Replace` (stop the old run, start the new one).

## Try it

```bash
kubectl apply -f manifests/06-jobs/job.yaml
kubectl get job db-migrate --watch          # COMPLETIONS 0/1 → 1/1
kubectl logs job/db-migrate
kubectl wait --for=condition=complete job/db-migrate --timeout=120s

kubectl apply -f manifests/06-jobs/cronjob.yaml
kubectl get cronjob nightly-backup          # SCHEDULE, LAST SCHEDULE, ACTIVE

# Run it now instead of waiting for 02:00
kubectl create job backup-now --from=cronjob/nightly-backup
kubectl logs job/backup-now

# Pause and resume the schedule
kubectl patch cronjob nightly-backup -p '{"spec":{"suspend":true}}'
kubectl patch cronjob nightly-backup -p '{"spec":{"suspend":false}}'
```

## Common mistakes

- **Job doesn't run again after `kubectl apply`**: a finished Job is not re-run, and its pod template can't be changed. Delete it and create it again, or give each run a new name.
- **Tasks that are not idempotent**: a retry or a missed-then-caught-up CronJob run can do the work twice. Design tasks so running twice is safe.
- **Completed Jobs piling up**: set `ttlSecondsAfterFinished` on Jobs and history limits on CronJobs.
- **Wrong time zone**: without `timeZone` the schedule is usually UTC, two hours off Rome time in summer.
- **Sidecar keeps the Job running forever** (for example a service-mesh proxy): use a native sidecar (init container with `restartPolicy: Always`) so it stops when the main container finishes.

## Read more

- https://kubernetes.io/docs/concepts/workloads/controllers/job/
- https://kubernetes.io/docs/concepts/workloads/controllers/cron-jobs/
