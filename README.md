# podman-on-actions

Rootless podman from nixpkgs on GitHub's `ubuntu-latest` runner: what it needs there to build, run a container on a
network, and run a privileged container with `/dev/kvm`. Each job of `lab.yml` tries one set of settings; `lab.sh` is
what each runs.
