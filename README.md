# Workshop Jenkins CI

```text
Jenkinsfile.ci          Scripted Pipeline
vars/mavenVerify.groovy Shared Library step for Maven verification
```

## Set up Jenkins

1. Prepare an online Linux agent labeled `linux-ci` with Git, Maven, and a JDK compatible with the Canteen API's Java 17 target. Make Pipeline, Git, Shared Groovy Libraries, and JUnit available in Jenkins.
2. Under **Manage Jenkins → System → Global Untrusted Pipeline Libraries**, register **workshop-jenkins-ci**. Select **Modern SCM** and **Git**, enter `https://github.com/Darshanbc/workshop-jenkins.git`, and set the default version to `ci`. Keep **Load implicitly** clear. If the repository requires authentication, select a read credential.
3. Create a **Pipeline** job. Select **Pipeline script from SCM**, choose **Git**, and give it the same repository URL and read credential if needed. Set the branch specifier to `*/ci` and the script path to `Jenkinsfile.ci`.
4. Run once with the defaults to register the parameters and build the upstream app's `main`. For the lab PR, choose **Build with Parameters**, set `APP_REPO` to your GitHub owner/repository and `APP_BRANCH` to your PR's source branch. The application and its branches must be readable by Jenkins. The stock example checks out public app forks.

## Follow the build

Jenkins first reads the pipeline definition from `workshop-jenkins:ci`. In **Checkout application**, it checks out the selected application branch into the agent's `app/` workspace and logs the commit. In **Build and test**, `mavenVerify()` runs `mvn -B clean verify` and Jenkins publishes the Surefire reports when present. Review the console and the test report for the logged revision.

This manual workshop job reports its result in Jenkins. GitHub PR checks require a separate status integration. Run only approved workshop forks on the build agent and keep release credentials off that agent.
