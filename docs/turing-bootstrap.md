# Turing Pi - 4 RK1 nodes - TalosOS bootstrap playbook

## Prerequisites

- `talosctl` — same minor version as `TALOS_VERSION` recommended (a v1.14.6 client worked against v1.14.8 nodes)
- `tpi` CLI (Turing Pi BMC client), `jq`, `curl`, `xz`
- zsh — the snippets use 1-indexed arrays (`${WORKER_IP[1]}`) and zsh-only array export
- SSH access to `benbouillet/nix-private` (node IPs are read from there at runtime)

## Download the image

* Go to https://factory.talos.dev/
* Select the options:
  * Board: RK1
  * Extensions: Tailscale
* Copy the download link
* Run:
```sh
export SCHEMATIC_ID=3616c4c824f2540c0a14da0cc8e6fc46143f2ca0cc75c9c6376a66e562894950
export TALOS_VERSION=v1.14.8
curl -LO "https://factory.talos.dev/image/${SCHEMATIC_ID}/${TALOS_VERSION}/metal-arm64.raw.xz"
xz -d metal-arm64.raw.xz
```

## Flash the node

Get the nodes status
```sh
export TP_HOST=<turing-bmc-url>
export TP_USER=<turing-bmc-user>
export TP_PASSWD=<turing-bmc-password>
tpi \
  --host=${TP_HOST} \
  --user=${TP_USER} \
  --port=443 \
  --password=${TP_PASSWD} \
  power status
```

Flash the node:
```sh
export NODE_NUMBER=<node-number>
tpi \
  --host=${TP_HOST} \
  --user=${TP_USER} \
  --port=443 \
  --password=${TP_PASSWD} \
  flash \
  -n ${NODE_NUMBER} \
  -i metal-arm64.raw
```

Start the node:
```sh
tpi \
  --host=${TP_HOST} \
  --user=${TP_USER} \
  --port=443 \
  --password=${TP_PASSWD} \
  power on \
  -n ${NODE_NUMBER}
```

Monitor the boot:
```sh
tpi \
  --host=${TP_HOST} \
  --user=${TP_USER} \
  --port=443 \
  --password=${TP_PASSWD} \
  uart \
  -n ${NODE_NUMBER} \
  get
```

## Generate cluster configuration

> Note: must be executed once at bootstrap. Can be recovered from secrets later.

Set nodes IPs:
```sh
export REV=$(jq -r '.nodes["nix-private"].locked.rev' flake.lock)
export CONTROL_PLANE_IP=$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-1.lan" | tr -d '"')
export WORKER_IP=(
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-2.lan" | tr -d '"')
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-3.lan" | tr -d '"')
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-4.lan" | tr -d '"')
)
```

> The nix-private keys still use the old `k8s-node-*` names while the nodes themselves register as `r4cloud-node-*` (set via `HostnameConfig` below). `WORKER_IP` is a 1-indexed zsh array.

Generate config:
```sh
export CLUSTER_NAME=r4cloud
talosctl gen config "${CLUSTER_NAME}" "https://${CONTROL_PLANE_IP}:6443"
```

### Generate the Tailscale patch file

Generate a new Auth Key in the [Tailscale admin panel](https://console.tailscale.com/admin/settings/keys).
Make it "reusable" so it can be used for all 4 nodes. It will be the same key for the 4 nodes; delete it once they are all enrolled (see Last actions).

Generate the Tailscale config:
```sh
TS_AUTHKEY=<tailscale-auth-key>
cat > tailscale-config.yaml <<EOF
apiVersion: v1alpha1
kind: ExtensionServiceConfig
name: tailscale
environment:
  - TS_AUTHKEY=${TS_AUTHKEY}
EOF
```

### Generate the NVMe config file

By default Talos places the `EPHEMERAL` volume — the `/var` runtime holding etcd data, container images, kubelet state, and logs — on the system disk (eMMC). This [VolumeConfig](https://docs.siderolabs.com/talos/v1.14/reference/configuration/block/volumeconfig) document instead matches the non-system NVMe disk with a CEL `diskSelector` and caps the volume at 60 GiB with `maxSize` (without a cap the volume grows to the whole disk), leaving the remainder of the NVMe free for future volumes. Per the reference, volume placement and backing can only be chosen at cluster creation time and cannot be changed on an already-provisioned node, so this patch must be in place before the first `apply-config`. The matched NVMe must be empty or already Talos-formatted for provisioning to succeed — see *Verify storage provisioning* under Apply the config.

Generate the NVMe config:
```sh
cat > volume-config.yaml <<EOF
apiVersion: v1alpha1
kind: VolumeConfig
name: EPHEMERAL
provisioning:
  diskSelector:
    match: disk.transport == 'nvme' && !system_disk
  maxSize: 60GiB
EOF
```

### Generate nodes metadata

One metadata file per node: unique hostname plus the unattended-install target (the eMMC boot disk — `/dev/mmcblk0` on RK1; confirm each node's path with `talosctl get disks` before applying). `auto: off` disables platform-based hostname discovery so the explicit hostname sticks:
```sh
for n in 1 2 3 4; do
  cat > "node${n}-metadata.yaml" <<EOF
apiVersion: v1alpha1
kind: HostnameConfig
hostname: r4cloud-node-${n}
auto: off
---
apiVersion: v1alpha1
kind: UnattendedInstallConfig
installer:
  image: factory.talos.dev/metal-installer/${SCHEMATIC_ID}:${TALOS_VERSION}
provisioning:
  diskSelector:
    match: disk.dev_path == "/dev/mmcblk0"
EOF
done
```

### Patch the control plane node config file
```sh
talosctl machineconfig patch controlplane.yaml \
  -p @volume-config.yaml -p @tailscale-config.yaml -p @node1-metadata.yaml \
  -o node1.yaml
```

### Patch the worker node config files
```sh
for n in 2 3 4; do
  talosctl machineconfig patch worker.yaml \
    -p @volume-config.yaml -p @tailscale-config.yaml -p "node${n}-metadata.yaml" \
    -o "node${n}.yaml"
done
```

### Validate each config before applying
```sh
for n in 1 2 3 4; do
  talosctl validate --config "node${n}.yaml" --mode metal
done
```

## Apply the config to each node

### Control plane node

```sh
talosctl apply-config --insecure --nodes "${CONTROL_PLANE_IP}" -f node1.yaml
```

### Worker nodes

```sh
talosctl apply-config --insecure --nodes "${WORKER_IP[1]}" -f node2.yaml
talosctl apply-config --insecure --nodes "${WORKER_IP[2]}" -f node3.yaml
talosctl apply-config --insecure --nodes "${WORKER_IP[3]}" -f node4.yaml
```

Each node answers `Applied configuration ...`. In the default `auto` mode Talos reboots the node itself if the change requires it — a manual reboot is never needed (the `... without a reboot` message means everything applied live).

### Verify storage provisioning (gate before bootstrap)

`EPHEMERAL` only provisions on an NVMe that is empty or already Talos-formatted. A disk with a foreign partition table fails with `no disks matched for volume ... wrong format` and Talos retries forever: `/var` never mounts, the node stays in `stage: booting` with zero services and no etcd, and `bootstrap` later answers `bootstrap is not available yet`.

After applying the config, per node:

```sh
talosctl --endpoints "<node-ip>" --nodes "<node-ip>" get volumestatus EPHEMERAL
```

Proceed only when every node reports `ready`. If one is stuck on `failed`, confirm the cause and wipe the disk (destructive, one-time; verify the device name for that node with `get disks` first — `nvme0n1` below):

```sh
talosctl --endpoints "<node-ip>" --nodes "<node-ip>" dmesg | grep -i volume
talosctl --endpoints "<node-ip>" --nodes "<node-ip>" wipe disk nvme0n1
```

The volume manager retries every ~30 s — after the wipe, `get volumestatus EPHEMERAL` turns `ready` without any reboot or re-apply.

## Bootstrapping the config

talosctl only reads its client config from `$TALOSCONFIG`, then `~/.talos/config`, then the in-cluster path — never from a `talosconfig` file in the current directory. A missing config file gets silently replaced by an empty stub (`context: ""`), which fails confusingly. Copy the generated client config and fill in endpoint + nodes:

```sh
mkdir -p ~/.talos
cp talosconfig ~/.talos/config
talosctl config endpoint "https://${CONTROL_PLANE_IP}:6443"
talosctl config node "${CONTROL_PLANE_IP}" "${WORKER_IP[1]}" "${WORKER_IP[2]}" "${WORKER_IP[3]}"
talosctl config info
```

The context endpoint is the TCP dial target for every secure (non-`--insecure`) talosctl command — `--nodes` only tags the request, it never changes where the connection goes. With the `:6443` URL in place, those commands silently dial kube-apiserver instead of the Talos API on 50000: pre-bootstrap that fails with `connection refused` (nothing listening yet), post-bootstrap with `x509: certificate signed by unknown authority` (the API-server cert is signed by the Kubernetes CA, which the Talos client config does not trust). Until the tailnet switch in *Last actions*, always pass `--endpoints <bare-ip>` (no port → auto-filled to 50000) for node-level commands (`get`, `health`, `bootstrap`, `etcd`, …). The endpoint plays no role in minting the kubeconfig: `talosctl kubeconfig` downloads it from the node, where the server URL is baked from the machine config's `controlPlaneEndpoint`.

Also: the RK1 has no RTC — right after a boot, until the clock NTS-syncs, you may see `certificate has expired ... is after 1970-01-02` errors. They self-heal; just retry.

Bootstrap the control plane node ONCE, after the storage gate above is green:

```sh
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" bootstrap
```

If it answers `bootstrap is not available yet`, etcd is not in the waiting-for-bootstrap state — usually a failed volume provisioning halting the boot sequence. Diagnose with:

```sh
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" get machinestatus
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" get volumestatus EPHEMERAL
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" dmesg | grep -i volume
```

Fix the underlying issue (see the storage gate) instead of retrying — `bootstrap` is a one-time operation, never re-run it once it succeeded.

## Health checks

```sh
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" get volumestatus EPHEMERAL
for n in 1 2 3; do
  ip=$(echo "${WORKER_IP[$n]}" | tr -d '"')
  talosctl --endpoints "$ip" --nodes "$ip" get volumestatus EPHEMERAL
done
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP},${WORKER_IP[1]},${WORKER_IP[2]},${WORKER_IP[3]}" health
```

## Last actions

* Verify all 4 nodes are enrolled in the tailnet (`tailscale status | grep r4cloud`), then **delete the reusable auth key** in the [Tailscale admin panel](https://console.tailscale.com/admin/settings/keys)
* Disable keys expiry in [Tailscale](https://console.tailscale.com/admin/machines)
* Back up the cluster identity to your secret vault: `controlplane.yaml`, `worker.yaml`, `node1.yaml`–`node4.yaml` (contain the CA private keys), `talosconfig` (client cert expires 2027-12-17), plus an etcd snapshot:
```sh
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" etcd snapshot .
```
* Keep the rendered `nodeN.yaml` / `talosconfig` files out of git — they hold CA keys and the (now-spent) TS auth key (`git check-ignore <file>` to verify coverage)
* Add the cluster config to your local kubectl config — this merges into `~/.kube/config` as context `admin@r4cloud` and switches your current-context to it:
```sh
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" kubeconfig
```
* Adapt `~/.talos/config` and `~/.kube/config` to Tailscale names instead of local IPs. Both the Talos API (apid) and kube-apiserver serving certs already carry the short MagicDNS name (`r4cloud-node-1`) and the nodes' Tailscale IPs in their SANs — nothing needs re-issuing.
  * Talos client — the endpoint must be **bare: no scheme, no port**, so talosctl auto-fills the Talos API port 50000 (a `https://…:6443` endpoint reintroduces the silent kube-apiserver dial from the Bootstrapping section):
  ```sh
  talosctl config endpoint r4cloud-node-1
  talosctl config node r4cloud-node-1 r4cloud-node-2 r4cloud-node-3 r4cloud-node-4
  ```
  From then on plain `talosctl health`, `get …`, `etcd …` work with no `--endpoints` flag.
  * kubectl — repoint the merged context's cluster at the short MagicDNS name (it is in the API-server cert SAN; the full `r4cloud-node-1.<tailnet>.ts.net` FQDN is **not**):
  ```sh
  kubectl config set-cluster r4cloud --server=https://r4cloud-node-1:6443
  ```
  Caveat: this URL is not persisted anywhere on the cluster — `talosctl kubeconfig` always regenerates it from `controlPlaneEndpoint` (the LAN IP from `gen config` time), so re-run the `set-cluster` line after any kubeconfig regeneration.

Finally, make sure that everything is running properly:
```
talosctl health --context r4cloud -n r4cloud-node-1
```
