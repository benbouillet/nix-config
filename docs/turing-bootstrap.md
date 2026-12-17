# Turing Pi - 4 RK1 nodes - TalosOS bootstrap playbook

## Download the image

* Go to https://factory.talos.dev/
* Select the options:
  * Board: RK1
  * Extensions: Tailscale
* Copy the download link
* Run:
```
export SCHEMATIC_ID=3616c4c824f2540c0a14da0cc8e6fc46143f2ca0cc75c9c6376a66e562894950
export TALOS_VERSION=v1.14.8
curl -LO curl -LO "https://factory.talos.dev/image/${SCHEMATIC_ID}/${TALOS_VERSION}/metal-arm64.raw.xz"
xz -d metal-arm64.raw.xz
```

## Flash the node

Get the nodes status
```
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
```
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
```
tpi \
  --host=${TP_HOST} \
  --user=${TP_USER} \
  --port=443 \
  --password=${TP_PASSWD} \
  power on \
  -n ${NODE_NUMBER}
```

Monitor the boot:
```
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
```
export REV=$(jq -r '.nodes["nix-private"].locked.rev' flake.lock)
export CONTROL_PLANE_IP=$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-1.lan" | tr -d '"')
export WORKER_IP=(
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-2.lan" | tr -d '"')
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-3.lan" | tr -d '"')
$(nix eval "git+ssh://git@github.com/benbouillet/nix-private.git?rev=$REV#globals.shared.hosts.k8s-node-4.lan" | tr -d '"')
)
```

Generate config:
```
export CLUSTER_NAME=r4cloud
talosctl gen config "${CLUSTER_NAME}" "https://${CONTROL_PLANE_IP}:6443"
```

### Generate the Tailscale patch file
Generate a new Auth Key in the [Tailscale admin panel](https://console.tailscale.com/admin/settings/keys). It will be the same key for the 4 nodes, and can be deleted once they are all enrolled.
Make it "reusable" so it can be used for all 4 nodes.

Generate the Tailscale config:
```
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
By default Talos places the `EPHEMERAL` volume — the `/var` runtime holding etcd data, container images, kubelet state, and logs — on the system disk (eMMC). This [VolumeConfig](https://docs.siderolabs.com/talos/v1.14/reference/configuration/block/volumeconfig) document instead matches the non-system NVMe disk with a CEL `diskSelector` and caps the volume at 60 GiB with `maxSize` (without a cap the volume grows to the whole disk), leaving the remainder of the NVMe free for future volumes. Per the reference, volume placement and backing can only be chosen at cluster creation time and cannot be changed on an already-provisioned node, so this patch must be in place before the first `apply-config`.

Generate the NVMe config:
```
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

One metadata file per node: unique hostname plus the unattended-install target (the eMMC boot disk — `/dev/mmcblk0` on RK1; confirm each node's path with `talosctl get disks` before applying):
```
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
```
talosctl machineconfig patch controlplane.yaml \
  -p @volume-config.yaml -p @tailscale-config.yaml -p @node1-metadata.yaml \
  -o node1.yaml
```

### Patch the control plane node config file
```
for n in 2 3 4; do
  talosctl machineconfig patch worker.yaml \
    -p @volume-config.yaml -p @tailscale-config.yaml -p "node${n}-metadata.yaml" \
    -o "node${n}.yaml"
done
```

### Validate each config before applying
```
for n in 1 2 3 4; do
  talosctl validate --config "node${n}.yaml" --mode metal
done
```


## Apply the config to each node

### Control plane node

```
talosctl apply-config --insecure --nodes "${CONTROL_PLANE_IP}" -f node1.yaml
```

### Worker nodes

```
talosctl apply-config --insecure --nodes "$WORKER_IP[1]"  -f node2.yaml
talosctl apply-config --insecure --nodes "$WORKER_IP[2]"  -f node3.yaml
talosctl apply-config --insecure --nodes "$WORKER_IP[3]"  -f node4.yaml
```

## Bootstrapping the config

Copy your `talosconfig` to `~/.talos/config` and fill in the node field with the IP address of the node and endpoints:
```
cp talosconfig ~/.talos/config        # verified: identical to talosconfig.bak (cmp), 1559 bytes, full identity
talosctl config endpoint "https://${CONTROL_PLANE_IP}:6443"
talosctl config node "${CONTROL_PLANE_IP}" "${WORKER_IP[1]}" "${WORKER_IP[2]}" "${WORKER_IP[3]}"
talosctl config info
```

Bootstrap the control plane node ONCE:
```
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" bootstrap
```

## Health checks

```
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" get volumestatus EPHEMERAL
for n in 1 2 3; do
  ip=$(echo "${WORKER_IP[$n]}" | tr -d '"')
  talosctl --endpoints "$ip" --nodes "$ip" get volumestatus EPHEMERAL
done
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${WORKER_IP[1]} health
```

## Last actions
* Disable keys expiry in [Tailscale](https://console.tailscale.com/admin/machines)
* Add the cluser config to local kubectl config:
```
talosctl --endpoints "${CONTROL_PLANE_IP}" --nodes "${CONTROL_PLANE_IP}" kubeconfig
```
