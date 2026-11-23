#!/usr/bin/env bash
set -euo pipefail

manifest=${1:?Pass the platform manifest path}
: "${AWS_REGION:?Configure AWS_REGION on the deployment agent}"
: "${WORKSHOP_ECR_REPOSITORY_URI:?Configure the workshop ECR repository URI}"
: "${WORKSHOP_EKS_CLUSTER:?Configure the EKS cluster name}"
: "${WORKSHOP_K8S_NAMESPACE:?Configure the target namespace}"
: "${WORKSHOP_ALB_CLIENT_CIDRS:?Configure the approved ALB client CIDRs}"

if [[ ! "$WORKSHOP_ECR_REPOSITORY_URI" =~ ^([0-9]{12})\.dkr\.ecr\.([a-z0-9-]+)\.amazonaws\.com/([a-z0-9][a-z0-9._/-]*)$ ]]; then
    echo 'Use a private ECR repository URI without a scheme, tag, or digest.' >&2
    exit 1
fi
registry_id=${BASH_REMATCH[1]}
ecr_region=${BASH_REMATCH[2]}
repository=${BASH_REMATCH[3]}

work_dir=$(mktemp -d)
trap 'rm -rf -- "$work_dir"' EXIT
export KUBECONFIG="$work_dir/kubeconfig"

image_tag=${CD_IMAGE_TAG:-}
if [[ -n "${CD_RELEASE_TAG:-}" ]]; then
    : "${CD_APP_REPO:?Missing release repository}"
    [[ "$CD_APP_REPO" =~ ^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$ ]]
    release_ref="refs/tags/$CD_RELEASE_TAG"
    git check-ref-format "$release_ref"
    git init --quiet "$work_dir/app"
    git -C "$work_dir/app" fetch --no-tags --depth=1 \
        "https://github.com/$CD_APP_REPO.git" "$release_ref"
    image_tag=$(git -C "$work_dir/app" rev-parse 'FETCH_HEAD^{commit}')
fi
if [[ ! "$image_tag" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$ ]]; then
    echo 'Missing or invalid ECR image tag.' >&2
    exit 1
fi

digest=$(aws ecr describe-images --region "$ecr_region" --registry-id "$registry_id" \
    --repository-name "$repository" --image-ids "imageTag=$image_tag" \
    --query 'imageDetails[0].imageDigest' --output text)
if [[ ! "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]; then
    echo "ECR did not return an image digest for tag $image_tag." >&2
    exit 1
fi
export IMAGE_URI="$WORKSHOP_ECR_REPOSITORY_URI@$digest"
printf 'Deploying ECR tag %s as %s\n' "$image_tag" "$IMAGE_URI"

aws eks update-kubeconfig --name "$WORKSHOP_EKS_CLUSTER" --region "$AWS_REGION"
ns=$WORKSHOP_K8S_NAMESPACE
rendered="$work_dir/canteen-api.yaml"
yq eval '
    (select(.kind == "Deployment").spec.template.spec.containers[] |
        select(.name == "canteen-api").image) = strenv(IMAGE_URI) |
    (select(.kind == "Ingress").metadata.annotations."alb.ingress.kubernetes.io/inbound-cidrs") =
        strenv(WORKSHOP_ALB_CLIENT_CIDRS)
' "$manifest" > "$rendered"

existing=$(kubectl -n "$ns" get deployment canteen-api --ignore-not-found -o name)
if [[ -n "$existing" ]]; then
    # Preserve the live Deployment configuration and HPA-managed replica count.
    yq eval 'select(.kind == "Service" or .kind == "Ingress")' "$rendered" |
        kubectl -n "$ns" apply -f -
    kubectl -n "$ns" set image deployment/canteen-api "canteen-api=$IMAGE_URI"
else
    kubectl -n "$ns" apply -f "$rendered"
fi

kubectl -n "$ns" rollout status deployment/canteen-api --timeout=5m
live_image=$(kubectl -n "$ns" get deployment canteen-api \
    -o 'jsonpath={.spec.template.spec.containers[?(@.name=="canteen-api")].image}')
[[ "$live_image" == "$IMAGE_URI" ]]

for ((attempt = 1; attempt <= 40; attempt++)); do
    address=$(kubectl -n "$ns" get ingress canteen-api \
        -o 'jsonpath={.status.loadBalancer.ingress[0].hostname}')
    # Only contact the AWS-managed ELB DNS name reported by this Ingress.
    if [[ "$address" =~ ^[a-zA-Z0-9.-]+\.elb\.amazonaws\.com$ ]] &&
        status=$(curl --fail --silent --max-time 5 --output /dev/null \
            --write-out '%{http_code}' "http://$address/api/menu") &&
        [[ "$status" == 200 ]]; then
        printf 'Verified GET http://%s/api/menu\n' "$address"
        exit 0
    fi
    sleep 10
done
echo 'The deployment rolled out, but the ALB menu check did not succeed.' >&2
kubectl -n "$ns" get ingress canteen-api
exit 1
