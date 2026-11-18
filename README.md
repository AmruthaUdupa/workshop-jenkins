# Workshop Jenkins CI

```text
Jenkinsfile.ci          Scripted Pipeline
vars/publishGitHubStatus.groovy Shared Library step for reporting to GitHub
```

## Set up Jenkins

1. Prepare an online Linux agent labeled `linux-ci` with Git and Docker with BuildKit. Verify the Jenkins agent user can run `docker info`. Make Pipeline, Git, GitHub, and Shared Groovy Libraries available in Jenkins.
2. Under **Manage Jenkins → System → Global Untrusted Pipeline Libraries**, register **workshop-jenkins-ci**. Select **Modern SCM** and **Git**, enter `https://github.com/Darshanbc/workshop-jenkins.git`, and set the default version to `docker-only-ci`. Keep **Load implicitly** clear. If the repository requires authentication, select a read credential.
3. Create a **Pipeline** job. Select **Pipeline script from SCM**, choose **Git**, and give it the repository URL and read credential if needed. Set the branch specifier to `*/docker-only-ci` and the script path to `Jenkinsfile.ci`.
4. Run once with the defaults to register the parameters and build the upstream app's `main`. For the lab PR, choose **Build with Parameters**, set `APP_REPO` to your GitHub owner/repository and `APP_BRANCH` to your PR's source branch. The application and its branches must be readable by Jenkins. The stock example checks out public app forks.

## Follow the build

Jenkins reads the pipeline definition from `workshop-jenkins:docker-only-ci`, checks out the selected application branch into the agent's `app/` workspace, and logs its commit. In **Build Docker image**, Jenkins runs `docker build` with that branch's Dockerfile and tags the image as `canteen-api:<git-commit-sha>`. The Dockerfile controls the Java version and whether tests run. For the PR quality gate, use an application branch whose Dockerfile runs tests during the build. Review any test output in the Jenkins console. The image is available on the build agent for the later ECR publishing exercise.

## Enable the green status on GitHub

1. Create a GitHub fine-grained token with **Commit statuses: Read and write** for the application repositories this job will report to. For the Task 4 exercise, the selected fork also hosts the PR. Its owner must provide access to write commit statuses there.
2. Store the token in Jenkins as **Secret text**. Under **Manage Jenkins → System → GitHub → GitHub Servers**, add GitHub.com, select that credential, and test the connection. This job starts manually, so automatic hook management is unnecessary. The checkout credential for the private pipeline repository serves a separate purpose.
3. Run the job. Jenkins posts `ci/jenkins/workshop` to the application SHA shown in its console. Find that context on the latest commit in the Task 4 PR. It shows pending while the build runs and then reports whether `docker build` succeeded. **Details** links to the Jenkins run.

If status publication fails, check the Jenkins console, token permissions, and whether the PR is displaying the same application SHA. Run only approved workshop forks on the build agent. The GitHub plugin uses the status credential on the Jenkins controller. [Jenkins GitHub plugin](https://plugins.jenkins.io/github/) · [GitHub commit status permissions](https://docs.github.com/en/rest/commits/statuses#create-a-commit-status)

## Run the GitHub webhook pipeline

This exercise uses a separate Pipeline job. The manual `Jenkinsfile.ci` remains available for Task 9.

1. Install the [Generic Webhook Trigger plugin](https://plugins.jenkins.io/generic-webhook-trigger/). Create a Jenkins **Secret text** credential with ID `workshop-pr-webhook-token` and a unique random token.
2. Configure two separate Linux agents. The `linux-ci` agent needs Git, Docker and Buildx, and has no AWS credentials or access to the release agent's Docker daemon. The `linux-ecr-release` agent needs Git, Docker and the AWS CLI. Give only the release agent an AWS role with ECR authorization and image push and lookup permissions scoped to the workshop repository where supported. Protect the application repository's `main` branch with required review.
3. Set `WORKSHOP_APP_REPO` in Jenkins global environment properties to the application fork's GitHub `owner/repository`. The pipeline defaults to `Darshanbc/canteen-api-demo`. On the release agent, configure `AWS_REGION` and `WORKSHOP_ECR_REPOSITORY_URI` as node environment variables. Use the repository URI from Terraform, such as `123456789012.dkr.ecr.us-east-1.amazonaws.com/canteen-api`, without a tag or URL scheme. The repository must already exist.
4. Create a Pipeline job named `canteen-api-webhook`. Use **Pipeline script from SCM**, Git repository `https://github.com/Darshanbc/workshop-jenkins.git`, branch `*/webhook-ecr-ci` and script path `Jenkinsfile.webhook`. Run **Build Now** once to register the trigger. This initialization run exits without building.
5. Make only the webhook route reachable from GitHub over HTTPS, using the workshop's ingress or relay. In the Generic Webhook Trigger global host allowlist, enable HMAC verification for that ingress using header `X-Hub-Signature-256`, algorithm `HmacSHA256`, and the same secret you will set on the GitHub webhook. Alternatively, let the ingress validate the GitHub signature before it forwards to Jenkins. Forward only verified deliveries to `/generic-webhook-trigger/invoke` with the Jenkins token in the `token` header. If the ingress cannot set a header, use `/generic-webhook-trigger/invoke?token=JENKINS_TOKEN` and keep the query string out of access logs. The Jenkins trigger token and the GitHub signing secret are separate. An SSH tunnel to localhost only provides browser access for the student. [GitHub webhook signature validation](https://docs.github.com/en/webhooks/using-webhooks/validating-webhook-deliveries)
6. In the **application** GitHub repository, open **Settings → Webhooks → Add webhook**. Enter the HTTPS webhook URL, select `application/json`, set the signing secret, and subscribe to **Pull requests**.

| Event targeting `main` | Expected action |
| --- | --- |
| PR opened, reopened, or updated | Build the PR head with Buildx. The result stays in the build cache without a local image export or registry push. |
| PR closed without merging | Ignore the event. |
| PR merged | Build the exact merged commit from `main`, tag it with its full SHA, and push it to ECR. If the SHA is already published, report the existing image. |

Check the GitHub webhook delivery and the Jenkins console for each event. After a merge, confirm that the full commit SHA appears as the image tag in ECR. The application Dockerfile determines which tests run in both builds. [Docker Buildx exporters](https://docs.docker.com/build/exporters/) · [Push an image to ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/docker-push-ecr-image.html)
