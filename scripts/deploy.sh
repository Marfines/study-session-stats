#!/usr/bin/env bash
set -euo pipefail
: "${DEPLOY_HOST:?}" "${DEPLOY_USER:?}" "${DEPLOY_KEY_FILE:?}" "${DEPLOY_KNOWN_HOSTS:?}" "${IMAGE_REF:?}"
mkdir -p reports
export ANSIBLE_NOCOLOR=1 ANSIBLE_HOST_KEY_CHECKING=True
for run in first repeat; do
  ansible-playbook -i ansible/inventory.yml ansible/deploy.yml | tee "reports/$run.log"
  grep -Eq '^study_vm +: .*unreachable=0 +failed=0' "reports/$run.log"
done
grep -Eq '^study_vm +: .*changed=0 ' reports/repeat.log
first=$(grep -oE 'Container ID = [0-9a-f]{64}' reports/first.log)
second=$(grep -oE 'Container ID = [0-9a-f]{64}' reports/repeat.log)
test "$first" = "$second"
echo "Idempotent: changed=0, same $first" | tee reports/idempotence.txt
