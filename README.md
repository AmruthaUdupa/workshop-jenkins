# Workshop Jenkins CI

```text
Jenkinsfile.ci          Scripted Pipeline
vars/mavenVerify.groovy       Shared Library step for Maven verification
vars/publishGitHubStatus.groovy Shared Library step for reporting to GitHub
```

## Set up Jenkins

1. Prepare an online Linux agent labeled `linux-ci` with Git, Maven, and a JDK compatible with the Canteen API's Java 17 target. Make Pipeline, Git, GitHub, Shared Groovy Libraries, and JUnit available in Jenkins.
2. Under **Manage Jenkins → System → Global Untrusted Pipeline Libraries**, register **workshop-jenkins-ci**. Select **Modern SCM** and **Git**, enter `https://github.com/Darshanbc/workshop-jenkins.git`, and set the default version to `ci`. Keep **Load implicitly** clear. If the repository requires authentication, select a read credential.
3. Create a **Pipeline** job. Select **Pipeline script from SCM**, choose **Git**, and give it the same repository URL and read credential if needed. Set the branch specifier to `*/ci` and the script path to `Jenkinsfile.ci`.
4. Run once with the defaults to register the parameters and build the upstream app's `main`. For the lab PR, choose **Build with Parameters**, set `APP_REPO` to your GitHub owner/repository and `APP_BRANCH` to your PR's source branch. The application and its branches must be readable by Jenkins. The stock example checks out public app forks.

## Follow the build

Jenkins first reads the pipeline definition from `workshop-jenkins:ci`. In **Checkout application**, it checks out the selected application branch into the agent's `app/` workspace and logs the commit. In **Build and test**, `mavenVerify()` runs `mvn -B clean verify` and Jenkins publishes the Surefire reports when present. Review the console and the test report for the logged revision.

## Enable the green status on GitHub

1. Create a GitHub fine-grained token with **Commit statuses: Read and write** for the application repositories this job will report to. For the Task 4 exercise, the selected fork also hosts the PR. Its owner must provide access to write commit statuses there.
2. Store the token in Jenkins as **Secret text**. Under **Manage Jenkins → System → GitHub → GitHub Servers**, add GitHub.com, select that credential, and test the connection. This job starts manually, so automatic hook management is unnecessary. The checkout credential for the private pipeline repository serves a separate purpose.
3. Run the job. Jenkins posts `ci/jenkins/workshop` to the application SHA shown in its console. Find that context on the latest commit in the Task 4 PR. It shows pending while the build runs, a green check after success, or a failed status when the build or tests fail. **Details** links to the Jenkins run.

If status publication fails, check the Jenkins console, token permissions, and whether the PR is displaying the same application SHA. Run only approved workshop forks on the build agent. The GitHub plugin uses the status credential on the Jenkins controller. [Jenkins GitHub plugin](https://plugins.jenkins.io/github/) · [GitHub commit status permissions](https://docs.github.com/en/rest/commits/statuses#create-a-commit-status)
