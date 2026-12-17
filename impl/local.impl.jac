impl clusters -> list[str] {
    return ask(["kind", "get", "clusters"]).out.splitlines();
}

impl members -> list[str] {
    return ask(["kind", "get", "nodes", "--name", CLUSTER]).out.splitlines();
}

impl wake(shell: Shell) {
    asleep = [
        name
        for name in members()
        if ask(["docker", "container", "inspect", "-f", "{{.State.Running}}", name]).out != "true"
    ];
    if len(asleep) == 0 {
        shell.say(f"  {CLUSTER} is running already");
        return;
    }
    shell.run(["docker", "start"] + asleep, "the cluster's node could not be started");
    end = time.monotonic() + 120.0;
    ready = ["docker", "exec", asleep[0], "kubectl", "--kubeconfig=/etc/kubernetes/admin.conf"] + [
        "get",
        "--raw",
        "/readyz",
    ];
    while ask(ready).code != 0 {
        if time.monotonic() > end {
            raise DeployError(
                "the cluster did not come back: `neojac run deploy -- local --delete` and then "
                    + "`neojac run deploy -- local` make a new one",
            );
        }
        time.sleep(1.0);
    }
}

impl on_network(inspected: str) -> bool {
    try {
        held: any = json.loads(inspected);
    } except ValueError {
        return False;
    }
    return isinstance(held, dict) and "kind" in held;
}

impl make_local {
    need("docker", "run the local cluster and registry");
    need("kind", "make the local cluster");
    need("kubectl", "talk to the cluster");
    if ask(["docker", "info"]).code != 0 {
        raise DeployError("Docker is not running: start it, and run this again");
    }
    shell = Shell();
    shell.step(f"[1/3] The registry, at localhost:{REGISTRY_PORT}");
    state = ask(["docker", "container", "inspect", "-f", "{{.State.Running}}", REGISTRY]);
    if state.code == 0 and state.out == "true" {
        shell.say(f"  {REGISTRY} is running already");
    } elif state.code == 0 {
        shell.run(["docker", "start", REGISTRY], "the registry could not be started");
    } else {
        shell.run(
            [
                "docker",
                "run",
                "-d",
                "--restart=always",
                "-p",
                f"127.0.0.1:{REGISTRY_PORT}:5000",
                "--name",
                REGISTRY,
                "registry:3",
            ],
            f"the registry could not be started. If port {REGISTRY_PORT} is taken, free it, then "
            f"run "
                + f"`docker rm {REGISTRY}` and this again",
        );
    }
    shell.step(f"[2/3] The cluster, {CLUSTER}");
    if CLUSTER in clusters() {
        wake(shell);
        shell.run(
            ["kind", "export", "kubeconfig", "--name", CLUSTER, "--kubeconfig", KUBECONFIG],
            "kind could not write the cluster's kubeconfig",
        );
    } else {
        shell.run(
            [
                "kind",
                "create",
                "cluster",
                "--name",
                CLUSTER,
                "--kubeconfig",
                KUBECONFIG,
                "--wait",
                "120s",
            ],
            "kind could not make the cluster",
        );
    }
    shell.step("[3/3] The way from the cluster to the registry");
    nets = ask([
        "docker",
        "container",
        "inspect",
        "-f",
        "{{json .NetworkSettings.Networks}}",
        REGISTRY,
    ]);
    if not on_network(nets.out) {
        shell.run(
            ["docker", "network", "connect", "kind", REGISTRY],
            "the registry could not join the cluster's network",
        );
    }
    there = f"/etc/containerd/certs.d/localhost:{REGISTRY_PORT}";
    for `node in members() {
        shell.run(
            [
                "docker",
                "exec",
                `node,
                "sh",
                "-c",
                f"mkdir -p {there} && echo '[host.\"http://{REGISTRY}:5000\"]' > {there}/hosts.toml",
            ],
            "the cluster could not be told where the registry is",
        );
    }
    shell.say(f"""
Ready. A target for it in jac.toml:

[tool.deploy.local]
context = "kind-{CLUSTER}"
kubeconfig = "{KUBECONFIG}"
image = "localhost:{REGISTRY_PORT}/<name>"

Then: neojac run deploy -- up local""");
}

impl remove_local {
    need("docker", "remove the registry");
    need("kind", "remove the cluster");
    if ask(["docker", "info"]).code != 0 {
        raise DeployError("Docker is not running: start it, and run this again");
    }
    shell = Shell();
    if CLUSTER in clusters() {
        shell.run(
            ["kind", "delete", "cluster", "--name", CLUSTER, "--kubeconfig", KUBECONFIG],
            "kind could not delete the cluster",
        );
    } else {
        shell.say(f"There is no cluster {CLUSTER}");
    }
    if ask(["docker", "container", "inspect", REGISTRY]).code == 0 {
        shell.run(["docker", "rm", "-f", "-v", REGISTRY], "the registry could not be removed");
    } else {
        shell.say(f"There is no registry {REGISTRY}");
    }
}
