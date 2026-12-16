#!/usr/bin/env bash
# Run only in a dedicated, disposable Linux job. No registry or SSH secrets persist.
set -euo pipefail
umask 077
cd "$RUNNER_TEMP"
mkdir -p study-vm
cd study-vm
base=https://cloud-images.ubuntu.com/noble/current
disk=noble-server-cloudimg-amd64.img
curl -fsSL --retry 4 --max-time 60 "$base/SHA256SUMS" -o sums
curl -fsSL --retry 3 --speed-limit 100000 --speed-time 45 --max-time 300 "$base/$disk" -o "$disk"
awk -v f="$disk" '$2 == f || $2 == "*" f { print $1, " " f }' sums | sha256sum -c -
qemu-img resize "$disk" 12G

# Only a public key enters cloud-init. The private key stays in a private tmpfs directory.
secrets=$(mktemp -d /dev/shm/study.XXXXXXXX)
echo "VM_SECRETS=$secrets" >> "$GITHUB_ENV"
ssh-keygen -q -t ed25519 -N '' -f "$secrets/key" -C study-ci
user="ci$(openssl rand -hex 6)"
echo "::add-mask::$user"
cat >user-data <<EOF
#cloud-config
ssh_pwauth: false
disable_root: true
users:
  - name: $user
    shell: /bin/bash
    sudo: ["ALL=(ALL) NOPASSWD:ALL"]
    ssh_authorized_keys:
      - $(cat "$secrets/key.pub")
runcmd:
  - printf '\\nSTUDY_HOST_KEY %s\\n' "\$(cat /etc/ssh/ssh_host_ed25519_key.pub)" > /dev/ttyS0
EOF
echo "instance-id: study-$GITHUB_RUN_ID" > meta-data
cloud-localds seed.img user-data meta-data
accel=(-accel tcg,thread=multi -cpu max)
if [[ -c /dev/kvm ]]; then
  sudo setfacl -m "u:$(id -un):rw" /dev/kvm
  accel=(-accel kvm -cpu host)
fi
# Forward two loopback sockets to the guest NIC, never mount the host Docker socket.
qemu-system-x86_64 "${accel[@]}" -m 3072 -smp 2 \
  -drive "file=$disk,if=virtio,format=qcow2" -drive file=seed.img,if=virtio,format=raw \
  -netdev user,id=nat,hostfwd=tcp:127.0.0.1:22022-:22,hostfwd=tcp:127.0.0.1:18080-:8080 \
  -device virtio-net-pci,netdev=nat -display none -serial file:console -monitor none \
  -daemonize -pidfile qemu.pid
echo "Waiting for Ubuntu cloud-init on the VM (${accel[1]})"
for i in {1..300}; do
  if grep -aq 'STUDY_HOST_KEY ssh-ed25519 ' console; then break; fi
  if (( i % 30 == 0 )); then
    echo "Boot progress: $(wc -c <console) console bytes, $(grep -ac 'Cloud-init' console) cloud-init events"
  fi
  sleep 2
done
# Trust only the key received via the local hypervisor console.
awk -F 'STUDY_HOST_KEY ' '/STUDY_HOST_KEY ssh-ed25519 / {
  split($2,key," "); print "[127.0.0.1]:22022", key[1], key[2]; exit
}' console > "$secrets/hosts"
test -s "$secrets/hosts" || { echo "Guest did not report its key"; exit 1; }
{
  echo "DEPLOY_HOST=127.0.0.1"
  echo "DEPLOY_PORT=22022"
  echo "DEPLOY_USER=$user"
  echo "DEPLOY_KEY_FILE=$secrets/key"
  echo "DEPLOY_KNOWN_HOSTS=$secrets/hosts"
} >> "$GITHUB_ENV"
ssh -i "$secrets/key" -p 22022 -o BatchMode=yes -o IdentitiesOnly=yes \
  -o StrictHostKeyChecking=yes -o "UserKnownHostsFile=$secrets/hosts" "$user@127.0.0.1" \
  'sudo bash -se' <<'GUEST'
export DEBIAN_FRONTEND=noninteractive
. /etc/os-release
echo "SSH target: $PRETTY_NAME, $(uname -r), $(systemd-detect-virt)"
apt-get -o Acquire::Retries=4 update -qq
apt-get -o Acquire::Retries=4 -o DPkg::Lock::Timeout=180 install -y --no-install-recommends \
  docker.io python3-requests >/dev/null
systemctl enable --now docker
docker version --format 'Guest Docker Engine {{.Server.Version}}'
GUEST
