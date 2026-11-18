def call(String repositoryUrl, String commitSha, String state, String message) {
    step([
        $class: 'GitHubCommitStatusSetter',
        reposSource: [$class: 'ManuallyEnteredRepositorySource', url: repositoryUrl],
        commitShaSource: [$class: 'ManuallyEnteredShaSource', sha: commitSha],
        contextSource: [$class: 'ManuallyEnteredCommitContextSource', context: 'ci/jenkins/workshop'],
        errorHandlers: [[$class: 'ChangingBuildStatusErrorHandler', result: 'FAILURE']],
        statusResultSource: [
            $class: 'ConditionalStatusResultSource',
            results: [[$class: 'AnyBuildResult', state: state, message: message]]
        ]
    ])
}
