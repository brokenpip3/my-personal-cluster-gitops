#!/usr/bin/env bash

###
# FROM https://github.com/fluxcd/flux2-kustomize-helm-example/tree/main/scripts
###
# Changes
# - Added 'yq "del(.sops)"' to remove the sops struct from the schema so we can validate secret as well
#

set -o errexit
set -o pipefail

# mirror kustomize-controller build options
kustomize_flags=("--load-restrictor=LoadRestrictionsNone")
kustomize_config="kustomization.yaml"

# skip Kubernetes Secrets due to SOPS fields failing validation
kubeconform_flags=("-ignore-filename-pattern=.sops.yaml")
schema_dir=$(mktemp -d)
trap 'rm -rf "$schema_dir"' EXIT
mkdir -p "$schema_dir/master-standalone-strict" "$schema_dir/cache"
kubeconform_config=("-strict" "-ignore-missing-schemas" "-schema-location" "$schema_dir" "-schema-location" "default" "-cache" "$schema_dir/cache" "-verbose")

echo "INFO - Downloading Flux OpenAPI schemas"
curl -fsSL https://github.com/fluxcd/flux2/releases/latest/download/crd-schemas.tar.gz | tar zxf - -C "$schema_dir/master-standalone-strict"

find . -type f -name '*.yaml' -print0 | while IFS= read -r -d $'\0' file;
  do
    echo "INFO - Validating $file"
    yq e 'true' "$file" > /dev/null
done

echo "INFO - Validating clusters"
find ./clusters -maxdepth 2 -type f -name '*.yaml' -print0 | while IFS= read -r -d $'\0' file;
  do
    kubeconform "${kubeconform_flags[@]}" "${kubeconform_config[@]}" "${file}"
    if [[ ${PIPESTATUS[0]} != 0 ]]; then
      exit 1
    fi
done

echo "INFO - Validating kustomize overlays"
find . -type f -name $kustomize_config -print0 | while IFS= read -r -d $'\0' file;
  do
    echo "INFO - Validating kustomization ${file/%$kustomize_config}"
    kustomize build "${file/%$kustomize_config}" "${kustomize_flags[@]}" | \
      yq '(select(.kind == "GitRepository" and
                  .apiVersion == "source.toolkit.fluxcd.io/v1" and
                  .sops != null and
                  (.spec.url | test("^ENC\\[AES256_GCM,"))) | .spec.url) = "ssh://git@example.invalid/repository.git" | del(.sops)' | \
      kubeconform "${kubeconform_flags[@]}" "${kubeconform_config[@]}"
    if [[ ${PIPESTATUS[0]} != 0 ]]; then
      exit 1
    fi
done
