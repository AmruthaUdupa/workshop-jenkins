# Workshop Jenkins

This repository contains the Jenkins automation for the DevOps University Workshop. See the [`ci` branch](https://github.com/Darshanbc/workshop-jenkins/tree/ci) for the Scripted Pipeline, reusable Maven step, and job setup. The [Canteen API](https://github.com/Darshanbc/canteen-api-demo) lives in its own repository.

## Canteen API continuous delivery on EKS

This branch contains `Jenkinsfile.cd`. The job checks out
[`alb-with-lbc-deployment`](https://github.com/Darshanbc/devops-workshop-platform/tree/alb-with-lbc-deployment)
from `devops-workshop-platform` and uses its Deployment, Service, and Ingress
manifest. Install the AWS Load Balancer Controller once using that branch’s
instructions, and make sure the team namespace and ALB subnets are ready.

### Configure the job

1. Prepare a trusted Linux agent labeled `linux-eks-deploy` with Bash, Git, AWS
   CLI v2, kubectl, curl, and **Mike Farah yq v4**. The agent must reach ECR,
   the EKS API, GitHub, and the public ALB. Its external egress IP must be in
   the approved ALB CIDRs for the smoke test.
2. Configure the agent's AWS identity with `ecr:DescribeImages` for the ECR
   repository and `eks:DescribeCluster` for the cluster. Grant the identity
   EKS access and namespace-scoped Kubernetes permission to get, list, watch,
   create, and patch Deployments, Services, and Ingresses. Worker nodes use
   their own ECR pull permissions.
3. Set these Jenkins node environment variables. Set `WORKSHOP_APP_REPO` in
   Jenkins global environment properties, or use the default
   `Darshanbc/canteen-api-demo`.

   | Variable | Value |
   | --- | --- |
   | `AWS_REGION` | Region of the EKS cluster |
   | `WORKSHOP_ECR_REPOSITORY_URI` | Private ECR repository URI without a scheme or tag |
   | `WORKSHOP_EKS_CLUSTER` | Team cluster name |
   | `WORKSHOP_K8S_NAMESPACE` | Existing deployment namespace |
   | `WORKSHOP_ALB_CLIENT_CIDRS` | Approved public client IPv4 CIDRs, comma-separated, including the agent’s egress IP |

4. Install Jenkins Pipeline, Git, and the
   [Generic Webhook Trigger plugin](https://plugins.jenkins.io/generic-webhook-trigger/).
   Create a separate **Secret text** credential named
   `workshop-release-webhook-token` with a random token. Create a Pipeline job
   named `canteen-api-cd` from
   `https://github.com/Darshanbc/workshop-jenkins.git`, branch
   `*/cd-with-release-webhook`, Script Path `Jenkinsfile.cd`. Run it once
   with no image tag to register the parameter and trigger.

### Publish a release or enter an image tag

- **GitHub release.** In the application repository, add a webhook, select
  `application/json`, and subscribe to **Releases**. Use your HTTPS workshop
  relay to verify the GitHub `X-Hub-Signature-256` signature before forwarding
  to Jenkins at `/generic-webhook-trigger/invoke` with the Jenkins trigger
  credential in the `token` header. Keep the GitHub signing secret and
  Jenkins trigger token separate. Preserve the `X-GitHub-Event` header and
  payload. Publish a full release from a protected Git tag pointing to a commit
  whose image the upstream CI job already pushed. The Jenkins agent must be
  able to read the app repo through Git. The pipeline resolves the release
  tag to its commit SHA, then looks up that SHA as the ECR tag.
  [GitHub webhook signature validation](https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries)
- **Manual.** Use **Build with Parameters** and enter an existing ECR tag in
  `IMAGE_TAG`, such as the full Git SHA published by the CI job.

Both paths resolve the ECR tag to a digest before touching Kubernetes. The
first deploy applies all three resources. Later runs reconcile the Service
and Ingress and update the Deployment image, preserving its live replica count
and settings. The job waits for rollout, checks the deployed digest, and
verifies `GET /api/menu` through the ALB. If ECR has no image for the release
commit, wait for CI to publish it, then rerun manually with that commit SHA.
